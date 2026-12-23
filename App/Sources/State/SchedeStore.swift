import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class SchedeStore {
    enum FolderFilter: Equatable {
        case all
        case folder(String)
        case uncategorized
    }

    enum SortOrder: String, CaseIterable, Identifiable, Sendable {
        case recent
        case lastExecuted
        case alphabetical

        var id: String { rawValue }

        var title: String {
            switch self {
            case .recent: return "Più recenti"
            case .lastExecuted: return "Ultima eseguita"
            case .alphabetical: return "Alfabetico A-Z"
            }
        }
    }

    @ObservationIgnored private var revision: UInt = 0
    var schede: [Scheda] = [] {
        didSet { revision &+= 1 }
    }
    var folderState: FolderLocalState = .empty
    var searchText: String = ""
    var folderFilter: FolderFilter = .all
    var sortOrder: SortOrder = .recent
    var selectedFolderId: String? {
        get {
            if case .folder(let id) = folderFilter { return id }
            return nil
        }
        set {
            if let newValue {
                folderFilter = .folder(newValue)
            } else {
                folderFilter = .all
            }
        }
    }
    var isLoading: Bool = false
    var isSyncing: Bool = false
    var errorMessage: String?

    var folders: [WorkoutFolder] {
        folderState.folders
    }

    var filteredSchede: [Scheda] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let baseList: [Scheda]
        switch folderFilter {
        case .all:
            baseList = schede
        case .folder(let id):
            baseList = FolderRepository.orderedSchede(folderId: id, schede: schede, state: folderState)
        case .uncategorized:
            baseList = uncategorizedSchede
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

    func sortedSchede(
        from list: [Scheda],
        lastExecutionDates: [Int: Date],
        sortOrder override: SortOrder? = nil
    ) -> [Scheda] {
        let mode = override ?? sortOrder
        switch mode {
        case .recent:
            return list
        case .lastExecuted:
            return list.sorted { lhs, rhs in
                let ld = lastExecutionDates[lhs.idScheda] ?? .distantPast
                let rd = lastExecutionDates[rhs.idScheda] ?? .distantPast
                if ld != rd { return ld > rd }
                return lhs.nome.localizedCaseInsensitiveCompare(rhs.nome) == .orderedAscending
            }
        case .alphabetical:
            return list.sorted { lhs, rhs in
                lhs.nome.localizedCaseInsensitiveCompare(rhs.nome) == .orderedAscending
            }
        }
    }

    func folderName(for schedaId: Int) -> String? {
        guard let fId = FolderRepository.folderForScheda(schedaId: schedaId, state: folderState) else {
            return nil
        }
        return folderState.folders.first(where: { $0.id == fId })?.name
    }

    func loadLocalFirst(userId: String) {
        let cached = OfflineSchedeStore.load(userId: userId)
        do { schede = try WorkoutSyncManager.pending(userId).applying(to: cached) } catch {
            schede = cached
            errorMessage = "Impossibile leggere le modifiche locali."
        }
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

        let baseline = revision
        async let foldersTask = FolderRepository.syncWithCloud(userId: userId)
        do {
            let remoteSchede = try await WorkoutSaveRepository.fetchAllSchede(userId: userId)
            if baseline == revision {
                let pending = try WorkoutSyncManager.pending(userId)
                OfflineSchedeStore.saveAll(remoteSchede, userId: userId)
                self.schede = pending.applying(to: remoteSchede)
            }
        } catch {
            errorMessage = "Aggiornamento delle schede non riuscito. Verifica la connessione."
        }
        if await !foldersTask {
            errorMessage = errorMessage ?? "Sincronizzazione delle cartelle incompleta."
        }
        folderState = FolderRepository.loadState(userId: userId)
    }

    // MARK: - Cartelle

    func reorderFolder(from offsets: IndexSet, to destination: Int, userId: String) {
        guard let id = selectedFolderId, searchText.isEmpty,
            let index = folderState.folders.firstIndex(where: { $0.id == id })
        else { return }
        var order = filteredSchede.map { String($0.idScheda) }
        order.move(fromOffsets: offsets, toOffset: destination)
        folderState.folders[index].schedeOrder = order
        folderState.folders[index].updatedAt = ISO8601DateFormatter.supabase.string(from: Date())
        FolderRepository.saveState(folderState, userId: userId)
        Task {
            if !(await FolderRepository.pushToCloud(userId: userId)) {
                errorMessage = "Ordine salvato sul dispositivo. Sincronizzazione delle cartelle incompleta."
            }
        }
    }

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

    func updateFolder(folderId: String, name: String, color: String, userId: String) async {
        folderState = FolderRepository.updateFolder(folderId: folderId, newName: name, color: color, userId: userId)
        Haptics.success()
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

    func moveSchede(schedaIds: [Int], to folderId: String?, userId: String) async {
        guard !schedaIds.isEmpty else { return }
        folderState = FolderRepository.assignSchede(schedaIds: schedaIds, to: folderId, userId: userId)
        Haptics.success()
        await FolderRepository.pushToCloud(userId: userId)
    }

    // MARK: - Schede

    func duplicateScheda(_ source: Scheda, userId: String, syncManager: WorkoutSyncManager) async {
        let folder = FolderRepository.folderForScheda(schedaId: source.idScheda, state: folderState)
        do {
            _ = try await createScheda(
                name: "\(source.nome) (Copia)", exercises: source.exercises,
                folderId: folder, userId: userId, syncManager: syncManager)
        } catch { errorMessage = error.localizedDescription }
    }

    func createScheda(
        name: String, exercises: [Exercise], folderId: String?, userId: String, syncManager: WorkoutSyncManager
    ) async throws -> (scheda: Scheda, syncedOnline: Bool) {
        let draft = Scheda(
            idScheda: -Int.random(in: 1...Int.max), nome: name,
            dataCreazione: ISO8601DateFormatter.supabase.string(from: Date()), exercises: exercises)
        return try await saveEditedScheda(draft, folderId: folderId, userId: userId, syncManager: syncManager)
    }

    func saveEditedScheda(
        _ updated: Scheda, folderId: String?, userId: String, syncManager: WorkoutSyncManager
    ) async throws -> (scheda: Scheda, syncedOnline: Bool) {
        errorMessage = nil
        var draft = updated
        draft.nome = draft.nome.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...100).contains(draft.nome.count), !draft.exercises.isEmpty else {
            throw AppDataError.invalidData("Inserisci un nome di massimo 100 caratteri e almeno un esercizio.")
        }
        for index in draft.exercises.indices { draft.exercises[index].orderIndex = index }
        let mutation = PendingSchedaMutation(
            userId: userId,
            operation: draft.idScheda < 0 ? .create : .update, localSchedaId: draft.idScheda,
            scheda: draft, folderId: folderId)
        let result = try await syncManager.submit(mutation)
        let saved = result.scheda ?? draft
        let place = schede.firstIndex(where: { $0.idScheda == draft.idScheda }) ?? 0
        schede.removeAll { $0.idScheda == draft.idScheda || $0.idScheda == saved.idScheda }
        schede.insert(saved, at: min(place, schede.count))
        folderState = FolderRepository.loadState(userId: userId)
        Haptics.success()
        return (saved, result.synced)
    }

    func deleteScheda(_ scheda: Scheda, userId: String, syncManager: WorkoutSyncManager) async {
        errorMessage = nil
        do {
            let mutation = PendingSchedaMutation(userId: userId, operation: .delete, localSchedaId: scheda.idScheda)
            _ = try await syncManager.submit(mutation)
            schede.removeAll { $0.idScheda == scheda.idScheda }
            folderState = FolderRepository.loadState(userId: userId)
            Haptics.warning()
        } catch {
            errorMessage = error.localizedDescription
            Haptics.error()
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
}
