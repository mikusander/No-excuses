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

    private func mutationsFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "pending_scheda_mutations_\(safe.isEmpty ? "guest" : safe).json"
    }

    func loadMutations(userId: String) -> [PendingSchedaMutation] {
        AppGroupStore.load([PendingSchedaMutation].self, fileName: mutationsFileName(userId: userId)) ?? []
    }

    private func saveMutations(_ mutations: [PendingSchedaMutation], userId: String) {
        if mutations.isEmpty {
            AppGroupStore.delete(fileName: mutationsFileName(userId: userId))
        } else {
            AppGroupStore.save(mutations, fileName: mutationsFileName(userId: userId))
        }
        pendingSchedeMutationsCount = mutations.count
    }

    func refreshCounts(userId: String) {
        pendingWorkoutsCount = WorkoutRunRepository.pendingQueueCount(userId: userId)
        pendingSchedeMutationsCount = loadMutations(userId: userId).count
    }

    /// Accoda una mutazione offline con coalescing intelligente su schede create localmente (ID negativo).
    func enqueueSchedaMutation(_ mutation: PendingSchedaMutation) {
        var queue = loadMutations(userId: mutation.userId)

        switch mutation.operation {
        case .create:
            queue.removeAll { $0.localSchedaId == mutation.localSchedaId }
            queue.append(mutation)

        case .update:
            if let createIdx = queue.firstIndex(where: { $0.operation == .create && $0.localSchedaId == mutation.localSchedaId }) {
                queue[createIdx].scheda = mutation.scheda
                queue[createIdx].folderId = mutation.folderId
            } else if let updateIdx = queue.firstIndex(where: { $0.operation == .update && $0.localSchedaId == mutation.localSchedaId }) {
                queue[updateIdx].scheda = mutation.scheda
                queue[updateIdx].folderId = mutation.folderId
            } else {
                queue.append(mutation)
            }

        case .delete:
            if let createIdx = queue.firstIndex(where: { $0.operation == .create && $0.localSchedaId == mutation.localSchedaId }) {
                // Scheda mai salita sul cloud: rimuove direttamente la creazione pendente
                queue.remove(at: createIdx)
            } else {
                queue.removeAll { $0.localSchedaId == mutation.localSchedaId }
                queue.append(mutation)
            }
        }

        saveMutations(queue, userId: mutation.userId)
    }

    func syncAll(
        userId: String,
        schedeStore: SchedeStore,
        homeStore: HomeStore,
        historyStore: HistoryStore? = nil
    ) async {
        refreshCounts(userId: userId)
        guard !isSyncing else { return }
        guard NetworkMonitor.shared.isOnline else {
            lastSyncError = nil
            return
        }

        isSyncing = true
        lastSyncError = nil
        defer {
            isSyncing = false
            refreshCounts(userId: userId)
        }

        // 1. Esegue mutazioni schede pendenti in ordine cronologico
        let pending = loadMutations(userId: userId).sorted { $0.createdAt < $1.createdAt }
        var remaining: [PendingSchedaMutation] = []
        var firstError: String?

        for var mutation in pending {
            do {
                switch mutation.operation {
                case .create:
                    guard let draftScheda = mutation.scheda else { continue }
                    let created = try await WorkoutSaveRepository.createScheda(
                        userId: userId,
                        name: draftScheda.nome,
                        exercises: draftScheda.exercises
                    )
                    OfflineSchedeStore.remove(schedaId: mutation.localSchedaId, userId: userId)
                    OfflineSchedeStore.upsert(created, userId: userId)

                    // Migra assegnazione cartella dall'ID locale negativo all'ID reale
                    let state = FolderRepository.loadState(userId: userId)
                    let targetFolder = mutation.folderId ?? FolderRepository.folderForScheda(schedaId: mutation.localSchedaId, state: state)
                    _ = FolderRepository.cleanupDeletedScheda(schedaId: mutation.localSchedaId, userId: userId)
                    if let targetFolder {
                        _ = FolderRepository.assignScheda(schedaId: created.idScheda, to: targetFolder, userId: userId)
                        await FolderRepository.pushToCloud(userId: userId)
                    }

                case .update:
                    guard let updatedScheda = mutation.scheda else { continue }
                    guard updatedScheda.idScheda > 0 else { continue }
                    try await WorkoutSaveRepository.updateSchedaName(schedaId: updatedScheda.idScheda, name: updatedScheda.nome)
                    try await WorkoutSaveRepository.saveExercises(schedaId: updatedScheda.idScheda, exercises: updatedScheda.exercises)
                    if let refreshed = try? await WorkoutSaveRepository.fetchScheda(schedaId: updatedScheda.idScheda) {
                        OfflineSchedeStore.upsert(refreshed, userId: userId)
                    } else {
                        OfflineSchedeStore.upsert(updatedScheda, userId: userId)
                    }

                case .delete:
                    if mutation.localSchedaId > 0 {
                        do {
                            try await WorkoutSaveRepository.deleteScheda(schedaId: mutation.localSchedaId)
                        } catch {
                            let msg = error.localizedDescription.lowercased()
                            if !msg.contains("not found") && !msg.contains("0 rows") {
                                throw error
                            }
                        }
                    }
                    OfflineSchedeStore.remove(schedaId: mutation.localSchedaId, userId: userId)
                }
            } catch {
                mutation.retryCount += 1
                remaining.append(mutation)
                if firstError == nil {
                    firstError = error.localizedDescription
                }
            }
        }

        saveMutations(remaining, userId: userId)

        // 2. Scarica/invia eventuali workout completati offline
        _ = await WorkoutRunRepository.flushOfflineQueue(userId: userId)

        // 3. Aggiorna cache schede, cartelle e dashboard (solo se non ci sono mutazioni create/update pendenti che verrebbero sovrascritte)
        if remaining.isEmpty {
            await schedeStore.loadAndSync(userId: userId)
        } else {
            schedeStore.loadLocalFirst(userId: userId)
        }

        await homeStore.loadDashboard(
            userId: userId,
            schede: schedeStore.schede,
            folderState: schedeStore.folderState
        )

        if let historyStore {
            await historyStore.loadAndSync(userId: userId)
        }

        lastSyncDate = Date()
        lastSyncError = firstError
    }
}
