import Foundation
import Observation

@MainActor
@Observable
final class SchedeStore {
    var schede: [Scheda] = []
    var folderState: FolderLocalState = .empty
    var searchText: String = ""
    var selectedFolderId: String?
    var isLoading: Bool = false
    var isSyncing: Bool = false
    var errorMessage: String?

    var folders: [WorkoutFolder] {
        folderState.folders
    }

    var filteredSchede: [Scheda] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let baseList: [Scheda]
        if let selectedFolderId {
            baseList = schede.filter { folderState.assignments[String($0.idScheda)] == selectedFolderId }
        } else {
            baseList = schede
        }

        guard !query.isEmpty else { return baseList }
        return baseList.filter { scheda in
            if scheda.nome.lowercased().contains(query) { return true }
            return scheda.exercises.contains { ex in
                if ex.name.lowercased().contains(query) { return true }
                return ex.subExercises?.contains { $0.name.lowercased().contains(query) } ?? false
            }
        }
    }

    var uncategorizedSchede: [Scheda] {
        let validIds = Set(folderState.folders.map(\.id))
        return schede.filter { scheda in
            guard let fId = folderState.assignments[String(scheda.idScheda)] else { return true }
            return !validIds.contains(fId)
        }
    }

    func schedaCount(in folderId: String) -> Int {
        schede.filter { folderState.assignments[String($0.idScheda)] == folderId }.count
    }

    func folderName(for schedaId: Int) -> String? {
        guard let fId = FolderRepository.folderForScheda(schedaId: schedaId, state: folderState) else {
            return nil
        }
        return folderState.folders.first(where: { $0.id == fId })?.name
    }

    func loadLocalFirst(userId: String) {
        self.schede = OfflineSchedeStore.load(userId: userId)
        self.folderState = FolderRepository.loadState(userId: userId)
    }

    func loadAndSync(userId: String) async {
        loadLocalFirst(userId: userId)
        errorMessage = nil

        if schede.isEmpty {
            isLoading = true
        }
        isSyncing = true
        defer {
            isLoading = false
            isSyncing = false
        }

        async let foldersTask = FolderRepository.syncWithCloud(userId: userId)
        do {
            let remoteSchede = try await WorkoutSaveRepository.fetchAllSchede(userId: userId)
            OfflineSchedeStore.saveAll(remoteSchede, userId: userId)
            self.schede = remoteSchede
        } catch {
            if schede.isEmpty {
                errorMessage = "Impossibile scaricare le schede dal cloud. Verifica la connessione."
            }
        }
        self.folderState = await foldersTask
    }

    // MARK: - Cartelle

    func createFolder(name: String, color: String = "#FF5E00", userId: String) async {
        folderState = FolderRepository.createFolder(name: name, color: color, userId: userId)
        Haptics.success()
        await FolderRepository.pushToCloud(userId: userId)
    }

    func renameFolder(folderId: String, newName: String, userId: String) async {
        folderState = FolderRepository.renameFolder(folderId: folderId, newName: newName, userId: userId)
        Haptics.light()
        await FolderRepository.pushToCloud(userId: userId)
    }

    func deleteFolder(folderId: String, userId: String) async {
        if selectedFolderId == folderId {
            selectedFolderId = nil
        }
        folderState = FolderRepository.deleteFolder(folderId: folderId, userId: userId)
        Haptics.warning()
        await FolderRepository.pushToCloud(userId: userId)
    }

    func moveScheda(schedaId: Int, to folderId: String?, userId: String) async {
        folderState = FolderRepository.assignScheda(schedaId: schedaId, to: folderId, userId: userId)
        Haptics.light()
        await FolderRepository.pushToCloud(userId: userId)
    }

    // MARK: - Schede

    func duplicateScheda(_ source: Scheda, userId: String) async {
        errorMessage = nil
        do {
            let copy = try await WorkoutSaveRepository.duplicateScheda(userId: userId, source: source)
            if let folderId = FolderRepository.folderForScheda(schedaId: source.idScheda, state: folderState) {
                folderState = FolderRepository.assignScheda(schedaId: copy.idScheda, to: folderId, userId: userId)
                await FolderRepository.pushToCloud(userId: userId)
            }
            OfflineSchedeStore.upsert(copy, userId: userId)
            schede.insert(copy, at: 0)
            Haptics.success()
        } catch {
            Haptics.error()
            errorMessage = "Errore durante la duplicazione: \(error.localizedDescription)"
        }
    }

    func createScheda(
        name: String,
        exercises: [Exercise],
        folderId: String?,
        userId: String,
        syncManager: WorkoutSyncManager
    ) async -> (scheda: Scheda, syncedOnline: Bool) {
        errorMessage = nil
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let indexedExercises = exercises.enumerated().map { idx, ex -> Exercise in
            var copy = ex
            copy.orderIndex = idx
            return copy
        }

        if NetworkMonitor.shared.isOnline {
            do {
                let created = try await WorkoutSaveRepository.createScheda(
                    userId: userId,
                    name: trimmedName,
                    exercises: indexedExercises
                )
                OfflineSchedeStore.upsert(created, userId: userId)
                schede.insert(created, at: 0)
                if let folderId, !folderId.isEmpty {
                    folderState = FolderRepository.assignScheda(schedaId: created.idScheda, to: folderId, userId: userId)
                    await FolderRepository.pushToCloud(userId: userId)
                }
                Haptics.success()
                return (created, true)
            } catch {
                // Fallback offline se la chiamata cloud fallisce
            }
        }

        let tempId = -max(1, Int(Date().timeIntervalSince1970 * 100) % 1_000_000_000)
        let localScheda = Scheda(
            idScheda: tempId,
            nome: trimmedName,
            dataCreazione: ISO8601DateFormatter.supabase.string(from: Date()),
            exercises: indexedExercises
        )
        OfflineSchedeStore.upsert(localScheda, userId: userId)
        schede.insert(localScheda, at: 0)
        folderState = FolderRepository.assignScheda(schedaId: tempId, to: folderId, userId: userId)
        syncManager.enqueueSchedaMutation(
            PendingSchedaMutation(
                userId: userId,
                operation: .create,
                localSchedaId: tempId,
                scheda: localScheda,
                folderId: folderId
            )
        )
        Haptics.success()
        return (localScheda, false)
    }

    func saveEditedScheda(
        _ updated: Scheda,
        folderId: String?,
        userId: String,
        syncManager: WorkoutSyncManager
    ) async -> (scheda: Scheda, syncedOnline: Bool) {
        errorMessage = nil
        var normalized = updated
        normalized.nome = updated.nome.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.exercises = updated.exercises.enumerated().map { idx, ex -> Exercise in
            var copy = ex
            copy.orderIndex = idx
            return copy
        }

        folderState = FolderRepository.assignScheda(schedaId: normalized.idScheda, to: folderId, userId: userId)

        if normalized.idScheda > 0 && NetworkMonitor.shared.isOnline {
            do {
                let refreshed = try await saveUpdatedScheda(normalized, userId: userId)
                await FolderRepository.pushToCloud(userId: userId)
                return (refreshed, true)
            } catch {
                // Fallback offline
            }
        }

        OfflineSchedeStore.upsert(normalized, userId: userId)
        if let idx = schede.firstIndex(where: { $0.idScheda == normalized.idScheda }) {
            schede[idx] = normalized
        } else {
            schede.insert(normalized, at: 0)
        }
        syncManager.enqueueSchedaMutation(
            PendingSchedaMutation(
                userId: userId,
                operation: normalized.idScheda < 0 ? .create : .update,
                localSchedaId: normalized.idScheda,
                scheda: normalized,
                folderId: folderId
            )
        )
        Haptics.success()
        return (normalized, false)
    }

    func deleteScheda(_ scheda: Scheda, userId: String, syncManager: WorkoutSyncManager? = nil) async {
        errorMessage = nil

        if scheda.idScheda < 0 {
            OfflineSchedeStore.remove(schedaId: scheda.idScheda, userId: userId)
            schede.removeAll { $0.idScheda == scheda.idScheda }
            folderState = FolderRepository.cleanupDeletedScheda(schedaId: scheda.idScheda, userId: userId)
            syncManager?.enqueueSchedaMutation(
                PendingSchedaMutation(
                    userId: userId,
                    operation: .delete,
                    localSchedaId: scheda.idScheda
                )
            )
            Haptics.warning()
            return
        }

        if NetworkMonitor.shared.isOnline {
            do {
                try await WorkoutSaveRepository.deleteScheda(schedaId: scheda.idScheda)
                OfflineSchedeStore.remove(schedaId: scheda.idScheda, userId: userId)
                schede.removeAll { $0.idScheda == scheda.idScheda }
                folderState = FolderRepository.cleanupDeletedScheda(schedaId: scheda.idScheda, userId: userId)
                await FolderRepository.pushToCloud(userId: userId)
                Haptics.warning()
                return
            } catch {
                if let syncManager {
                    OfflineSchedeStore.remove(schedaId: scheda.idScheda, userId: userId)
                    schede.removeAll { $0.idScheda == scheda.idScheda }
                    folderState = FolderRepository.cleanupDeletedScheda(schedaId: scheda.idScheda, userId: userId)
                    syncManager.enqueueSchedaMutation(
                        PendingSchedaMutation(
                            userId: userId,
                            operation: .delete,
                            localSchedaId: scheda.idScheda
                        )
                    )
                    Haptics.warning()
                    return
                }
                Haptics.error()
                errorMessage = "Impossibile eliminare la scheda: \(error.localizedDescription)"
                return
            }
        } else if let syncManager {
            OfflineSchedeStore.remove(schedaId: scheda.idScheda, userId: userId)
            schede.removeAll { $0.idScheda == scheda.idScheda }
            folderState = FolderRepository.cleanupDeletedScheda(schedaId: scheda.idScheda, userId: userId)
            syncManager.enqueueSchedaMutation(
                PendingSchedaMutation(
                    userId: userId,
                    operation: .delete,
                    localSchedaId: scheda.idScheda
                )
            )
            Haptics.warning()
        }
    }

    func exerciseHistorySuggestions(matching query: String) -> [Exercise] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard q.count >= 2 else { return [] }

        var seen: Set<String> = []
        var matches: [Exercise] = []

        for scheda in schede {
            for ex in scheda.exercises where !ex.type.isComplex {
                let clean = ex.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let lower = clean.lowercased()
                guard !clean.isEmpty, lower.contains(q), !seen.contains(lower) else { continue }
                seen.insert(lower)
                matches.append(ex)
                if matches.count >= 5 { return matches }
            }
        }
        return matches
    }

    func saveUpdatedScheda(_ updated: Scheda, userId: String) async throws -> Scheda {
        try await WorkoutSaveRepository.updateSchedaName(schedaId: updated.idScheda, name: updated.nome)
        try await WorkoutSaveRepository.saveExercises(schedaId: updated.idScheda, exercises: updated.exercises)
        let refreshed = try await WorkoutSaveRepository.fetchScheda(schedaId: updated.idScheda)
        OfflineSchedeStore.upsert(refreshed, userId: userId)
        if let idx = schede.firstIndex(where: { $0.idScheda == refreshed.idScheda }) {
            schede[idx] = refreshed
        } else {
            schede.insert(refreshed, at: 0)
        }
        Haptics.success()
        return refreshed
    }
}
