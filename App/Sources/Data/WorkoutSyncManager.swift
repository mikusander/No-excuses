import Foundation
import Observation

/// Gestore centralizzato della sincronizzazione offline (allenamenti completati + mutazioni schede).
@MainActor
@Observable
final class WorkoutSyncManager {
    var pendingWorkoutsCount: Int = 0
    var pendingSchedeMutationsCount: Int = 0
    var isSyncing: Bool = false
    var lastSyncDate: Date?
    var lastSyncError: String?

    var totalPendingCount: Int {
        pendingWorkoutsCount + pendingSchedeMutationsCount
    }

    @ObservationIgnored private var inFlight = Set<Int>()

    private static func file(_ userId: String) -> String {
        "pending_scheda_mutations_\(userId).json"
    }

    static func pending(_ userId: String) throws -> [PendingSchedaMutation] {
        try AppGroupStore.read([PendingSchedaMutation].self, fileName: file(userId)) ?? []
    }

    private func change(_ userId: String, _ body: (inout [PendingSchedaMutation]) -> Void) throws {
        var queue = try Self.pending(userId)
        body(&queue)
        try AppGroupStore.write(queue, fileName: Self.file(userId))
        pendingSchedeMutationsCount = queue.count
    }

    func refreshCounts(userId: String) {
        pendingWorkoutsCount = WorkoutRunRepository.pendingQueueCount(userId: userId)
        do { pendingWorkoutsCount += try WorkoutHistoryRepository.pendingDeletions(userId).count } catch {
            lastSyncError = "Coda delle eliminazioni non leggibile."
        }
        do { pendingWorkoutsCount += try WorkoutHistoryRepository.pendingNotes(userId).count } catch {
            lastSyncError = "Coda delle note non leggibile."
        }
        do { pendingSchedeMutationsCount = try Self.pending(userId).count } catch { lastSyncError = "Coda delle schede non leggibile." }
    }

    /// Registra l'intenzione prima di qualsiasi richiesta remota.
    func submit(_ mutation: PendingSchedaMutation) async throws -> (scheda: Scheda?, synced: Bool) {
        let userId = mutation.userId
        guard !inFlight.contains(mutation.localSchedaId) else {
            throw AppDataError.invalidData("Scheda in sincronizzazione. Riprova tra poco.")
        }
        try change(userId) { $0.enqueue(mutation) }
        guard let queued = try Self.pending(userId).first(where: { $0.id == mutation.id }) else {
            OfflineSchedeStore.remove(schedaId: mutation.localSchedaId, userId: userId)
            _ = FolderRepository.cleanupDeletedScheda(schedaId: mutation.localSchedaId, userId: userId)
            return (nil, true)
        }
        if let scheda = queued.scheda {
            _ = FolderRepository.assignScheda(schedaId: scheda.idScheda, to: queued.folderId, userId: userId)
        } else {
            _ = FolderRepository.cleanupDeletedScheda(schedaId: queued.localSchedaId, userId: userId)
        }
        guard NetworkMonitor.shared.isOnline else { return (queued.scheda, false) }
        do { return (try await send(queued), true) } catch {
            lastSyncError = error.localizedDescription
            return (queued.scheda, false)
        }
    }

    private func send(_ mutation: PendingSchedaMutation) async throws -> Scheda? {
        let local = mutation.localSchedaId
        let userId = mutation.userId
        guard inFlight.insert(local).inserted else {
            throw AppDataError.invalidData("Sincronizzazione in corso.")
        }
        defer { inFlight.remove(local) }
        var result: Scheda?
        if mutation.operation == .delete {
            let remote = mutation.remoteSchedaId ?? local
            if remote > 0 { try await WorkoutSaveRepository.deleteScheda(schedaId: remote) }
            OfflineSchedeStore.remove(schedaId: local, userId: userId)
            _ = FolderRepository.cleanupDeletedScheda(schedaId: local, userId: userId)
        } else {
            guard var draft = mutation.scheda, !draft.exercises.isEmpty else {
                throw AppDataError.invalidData("Scheda in coda incompleta.")
            }
            let remote: Int
            if mutation.operation == .create && mutation.remoteSchedaId == nil {
                remote = try await WorkoutSaveRepository.createHeader(userId: userId, name: draft.nome)
                try change(userId) { queue in
                    if let index = queue.firstIndex(where: { $0.id == mutation.id }) {
                        queue[index].remoteSchedaId = remote
                    }
                }
            } else {
                remote = mutation.remoteSchedaId ?? local
                guard remote > 0 else { throw AppDataError.invalidData("Identificativo scheda non valido.") }
                try await WorkoutSaveRepository.updateSchedaName(schedaId: remote, name: draft.nome)
            }
            try await WorkoutSaveRepository.saveExercises(schedaId: remote, exercises: draft.exercises)
            draft.idScheda = remote
            let saved = (try? await WorkoutSaveRepository.fetchScheda(schedaId: remote)) ?? draft
            if remote != local {
                let state = FolderRepository.loadState(userId: userId)
                let folder = FolderRepository.folderForScheda(schedaId: local, state: state)
                _ = FolderRepository.cleanupDeletedScheda(schedaId: local, userId: userId)
                var assigned = FolderRepository.assignScheda(schedaId: remote, to: folder, userId: userId)
                if let folder, let idx = assigned.folders.firstIndex(where: { $0.id == folder }),
                    let order = state.folders.first(where: { $0.id == folder })?.schedeOrder, order.contains(String(local))
                {
                    assigned.folders[idx].schedeOrder = order.map { $0 == String(local) ? String(remote) : $0 }
                    assigned.folders[idx].updatedAt = ISO8601DateFormatter.supabase.string(from: Date())
                    FolderRepository.saveState(assigned, userId: userId)
                }
                OfflineSchedeStore.remove(schedaId: local, userId: userId)
            }
            OfflineSchedeStore.upsert(saved, userId: userId)
            result = saved
        }
        try change(userId) { $0.removeAll { $0.id == mutation.id } }
        if !(await FolderRepository.pushToCloud(userId: userId)) {
            lastSyncError = "Cartelle in attesa di sincronizzazione."
        }
        return result
    }

    func syncAll(
        userId: String,
        schedeStore: SchedeStore,
        homeStore: HomeStore,
        historyStore: HistoryStore
    ) async {
        refreshCounts(userId: userId)
        guard !isSyncing else { return }
        guard NetworkMonitor.shared.isOnline else {
            lastSyncError = "Connessione assente. Riproveremo al ritorno della rete."
            return
        }
        isSyncing = true
        lastSyncError = nil
        defer {
            isSyncing = false
            refreshCounts(userId: userId)
            if totalPendingCount > 0 && lastSyncError == nil {
                lastSyncError = "Alcuni elementi sono ancora in coda."
            }
            if lastSyncError == nil { lastSyncDate = Date() }
        }

        do {
            let ids = try Self.pending(userId).map(\.id)
            for id in ids {
                try Task.checkCancellation()
                guard let mutation = try Self.pending(userId).first(where: { $0.id == id && $0.userId == userId }),
                    !inFlight.contains(mutation.localSchedaId)
                else { continue }
                do { _ = try await send(mutation) } catch {
                    lastSyncError = error.localizedDescription
                    try change(userId) { queue in
                        if let index = queue.firstIndex(where: { $0.id == id }) {
                            queue[index].retryCount += 1
                        }
                    }
                }
            }
        } catch { lastSyncError = error.localizedDescription }
        do { try await WorkoutHistoryRepository.flushDeletions(userId: userId) } catch { lastSyncError = error.localizedDescription }
        do { try await WorkoutHistoryRepository.flushNotes(userId: userId) } catch { lastSyncError = error.localizedDescription }
        do { try await WorkoutRunRepository.flushOfflineQueue(userId: userId) } catch { lastSyncError = error.localizedDescription }
        guard !Task.isCancelled else { return }
        await schedeStore.loadAndSync(userId: userId)
        await historyStore.loadAndSync(userId: userId)
        homeStore.updateDashboard(
            userId: userId, history: historyStore.runs, schede: schedeStore.schede, folderState: schedeStore.folderState)
        lastSyncError = lastSyncError ?? schedeStore.errorMessage ?? historyStore.errorMessage
    }
}
