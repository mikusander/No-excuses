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

    func deleteScheda(_ scheda: Scheda, userId: String) async {
        errorMessage = nil
        do {
            try await WorkoutSaveRepository.deleteScheda(schedaId: scheda.idScheda)
            OfflineSchedeStore.remove(schedaId: scheda.idScheda, userId: userId)
            schede.removeAll { $0.idScheda == scheda.idScheda }
            folderState = FolderRepository.cleanupDeletedScheda(schedaId: scheda.idScheda, userId: userId)
            await FolderRepository.pushToCloud(userId: userId)
            Haptics.warning()
        } catch {
            Haptics.error()
            errorMessage = "Impossibile eliminare la scheda: \(error.localizedDescription)"
        }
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
