import Foundation
import Supabase

/// Gestione offline-first delle cartelle con sincronizzazione bidirezionale su `user_metadata` di Supabase
/// (100% compatibile con `src/utils/folderManager.ts`).
enum FolderRepository {
    private static func fileName(for userId: String) -> String {
        let clean = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "folders_\(clean.isEmpty ? "guest" : clean).json"
    }

    static func loadState(userId: String) -> FolderLocalState {
        AppGroupStore.load(FolderLocalState.self, fileName: fileName(for: userId)) ?? .empty
    }

    static func saveState(_ state: FolderLocalState, userId: String) {
        AppGroupStore.save(state, fileName: fileName(for: userId))
    }

    static func folderForScheda(schedaId: Int, state: FolderLocalState) -> String? {
        guard let folderId = state.assignments[String(schedaId)] else { return nil }
        return state.folders.contains(where: { $0.id == folderId }) ? folderId : nil
    }

    static func orderedSchede(folderId: String, schede: [Scheda], state: FolderLocalState) -> [Scheda] {
        let members = schede.filter { state.assignments[String($0.idScheda)] == folderId }
        guard let order = state.folders.first(where: { $0.id == folderId })?.schedeOrder else { return members }
        var remaining = Dictionary(members.map { (String($0.idScheda), $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = order.compactMap { remaining.removeValue(forKey: $0) }
        return ordered + members.filter { remaining[String($0.idScheda)] != nil }
    }

    /// Restituisce la prossima scheda in sequenza ciclica nella cartella dopo `lastSchedaId`.
    static func nextSchedaInFolder(
        folderId: String,
        after lastSchedaId: Int,
        schede: [Scheda],
        state: FolderLocalState
    ) -> Scheda? {
        let ordered = orderedSchede(folderId: folderId, schede: schede, state: state)
        if let idx = ordered.firstIndex(where: { $0.idScheda == lastSchedaId }) {
            let nextIdx = (idx + 1) % ordered.count
            return ordered[nextIdx]
        }
        return ordered.first
    }

    // MARK: - Mutazioni Locali

    static func createFolder(name: String, color: String = "#FF5E00", userId: String) -> FolderLocalState {
        var state = loadState(userId: userId)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return state }
        state.folders.append(WorkoutFolder(name: trimmed, color: color))
        saveState(state, userId: userId)
        return state
    }

    static func renameFolder(folderId: String, newName: String, userId: String) -> FolderLocalState {
        updateFolder(folderId: folderId, newName: newName, color: nil, userId: userId)
    }

    static func updateFolder(folderId: String, newName: String, color: String?, userId: String) -> FolderLocalState {
        var state = loadState(userId: userId)
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            let idx = state.folders.firstIndex(where: { $0.id == folderId })
        else {
            return state
        }
        state.folders[idx].name = trimmed
        if let color, !color.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            state.folders[idx].color = color
        }
        state.folders[idx].updatedAt = ISO8601DateFormatter.supabase.string(from: Date())
        saveState(state, userId: userId)
        return state
    }

    static func deleteFolder(folderId: String, userId: String) -> FolderLocalState {
        var state = loadState(userId: userId)
        if !state.deletedFolderIds.contains(folderId) {
            state.deletedFolderIds.append(folderId)
            if state.deletedFolderIds.count > 100 {
                state.deletedFolderIds = Array(state.deletedFolderIds.suffix(100))
            }
        }
        state.folders.removeAll { $0.id == folderId }

        let now = ISO8601DateFormatter.supabase.string(from: Date())
        let affectedIds = state.assignments.filter { $0.value == folderId }.map(\.key)
        for schedaId in affectedIds {
            state.assignments.removeValue(forKey: schedaId)
            state.assignmentMeta[schedaId] = FolderAssignmentMetaEntry(folderId: nil, updatedAt: now)
        }
        saveState(state, userId: userId)
        return state
    }

    static func assignScheda(schedaId: Int, to folderId: String?, userId: String) -> FolderLocalState {
        assignSchede(schedaIds: [schedaId], to: folderId, userId: userId)
    }

    static func assignSchede(schedaIds: [Int], to folderId: String?, userId: String) -> FolderLocalState {
        var state = loadState(userId: userId)
        guard !schedaIds.isEmpty else { return state }
        let target = (folderId?.isEmpty == false) ? folderId : nil
        let now = ISO8601DateFormatter.supabase.string(from: Date())
        let idKeys = Set(schedaIds.map(String.init))

        // Rimuovi gli ID dalle altre cartelle in cui potevano trovarsi
        for idx in state.folders.indices {
            guard state.folders[idx].id != target,
                var order = state.folders[idx].schedeOrder,
                order.contains(where: { idKeys.contains($0) })
            else { continue }
            order.removeAll { idKeys.contains($0) }
            state.folders[idx].schedeOrder = order
            state.folders[idx].updatedAt = now
        }

        // Aggiorna assegnazioni e meta LWW
        for key in idKeys {
            if let target {
                state.assignments[key] = target
                state.assignmentMeta[key] = FolderAssignmentMetaEntry(folderId: target, updatedAt: now)
            } else {
                state.assignments.removeValue(forKey: key)
                state.assignmentMeta[key] = FolderAssignmentMetaEntry(folderId: nil, updatedAt: now)
            }
        }

        // Accoda eventuali nuovi ID alla cartella target mantenendo l'ordine esistente
        if let target, let idx = state.folders.firstIndex(where: { $0.id == target }) {
            var order = state.folders[idx].schedeOrder ?? []
            var changed = false
            for schedaId in schedaIds {
                let key = String(schedaId)
                if !order.contains(key) {
                    order.append(key)
                    changed = true
                }
            }
            if changed {
                state.folders[idx].schedeOrder = order
                state.folders[idx].updatedAt = now
            }
        }

        saveState(state, userId: userId)
        return state
    }

    static func cleanupDeletedScheda(schedaId: Int, userId: String) -> FolderLocalState {
        var state = loadState(userId: userId)
        let key = String(schedaId)
        let now = ISO8601DateFormatter.supabase.string(from: Date())
        if state.assignments.removeValue(forKey: key) != nil {
            state.assignmentMeta[key] = FolderAssignmentMetaEntry(folderId: nil, updatedAt: now)
        }
        for idx in state.folders.indices {
            if var order = state.folders[idx].schedeOrder, order.contains(key) {
                order.removeAll { $0 == key }
                state.folders[idx].schedeOrder = order
                state.folders[idx].updatedAt = now
            }
        }
        saveState(state, userId: userId)
        return state
    }

    // MARK: - Sincronizzazione Cloud (user_metadata)

    @discardableResult
    static func pushToCloud(userId: String) async -> Bool {
        guard let client = SupabaseManager.shared.client else { return false }
        let state = loadState(userId: userId)
        do {
            let metadata: [String: AnyJSON] = [
                "workout_folders": try encodeToAnyJSON(state.folders),
                "workout_folder_assignments": try encodeToAnyJSON(state.assignments),
                "workout_deleted_folders": try encodeToAnyJSON(state.deletedFolderIds),
                "workout_folder_assignment_meta": try encodeToAnyJSON(state.assignmentMeta),
            ]
            guard client.auth.currentUser?.id.uuidString.lowercased() == userId else { return false }
            try await client.auth.update(user: UserAttributes(data: metadata))
            return true
        } catch {
            #if DEBUG
                print("[FolderRepository] Errore push su Supabase: \(error)")
            #endif
            return false
        }
    }

    @MainActor
    static func syncWithCloud(userId: String) async -> Bool {
        guard let client = SupabaseManager.shared.client else { return false }

        do {
            let user = try await client.auth.user()
            guard user.id.uuidString.lowercased() == userId else { return false }
            let local = try AppGroupStore.read(FolderLocalState.self, fileName: fileName(for: userId)) ?? .empty
            let metadata = user.userMetadata

            let cloudFolders: [WorkoutFolder] = decodeFromAnyJSON(metadata["workout_folders"]) ?? []
            let cloudAssignments: [String: String] = decodeFromAnyJSON(metadata["workout_folder_assignments"]) ?? [:]
            let cloudDeleted: [String] = decodeFromAnyJSON(metadata["workout_deleted_folders"]) ?? []
            let cloudMeta: [String: FolderAssignmentMetaEntry] = decodeFromAnyJSON(metadata["workout_folder_assignment_meta"]) ?? [:]

            let allDeleted = Array(Set(cloudDeleted).union(local.deletedFolderIds))
            let deletedSet = Set(allDeleted)

            // Merge LWW cartelle
            var folderMap: [String: WorkoutFolder] = [:]
            for folder in cloudFolders + local.folders {
                guard !deletedSet.contains(folder.id) else { continue }
                if let existing = folderMap[folder.id] {
                    let existingTs = timestampMs(existing.updatedAt ?? existing.createdAt)
                    let incomingTs = timestampMs(folder.updatedAt ?? folder.createdAt)
                    if incomingTs >= existingTs {
                        folderMap[folder.id] = folder
                    }
                } else {
                    folderMap[folder.id] = folder
                }
            }
            let mergedFolders = Array(folderMap.values).sorted { $0.createdAt < $1.createdAt }
            let validFolderIds = Set(mergedFolders.map(\.id))

            // Merge LWW assegnazioni per scheda
            let allSchedaIds = Set(cloudAssignments.keys)
                .union(local.assignments.keys)
                .union(cloudMeta.keys)
                .union(local.assignmentMeta.keys)

            var mergedAssignments: [String: String] = [:]
            var mergedMeta: [String: FolderAssignmentMetaEntry] = [:]

            for schedaId in allSchedaIds {
                let localEntry =
                    local.assignmentMeta[schedaId]
                    ?? local.assignments[schedaId].map {
                        FolderAssignmentMetaEntry(folderId: $0, updatedAt: "")
                    }
                let cloudEntry =
                    cloudMeta[schedaId]
                    ?? cloudAssignments[schedaId].map {
                        FolderAssignmentMetaEntry(folderId: $0, updatedAt: "")
                    }

                let winner: FolderAssignmentMetaEntry?
                if let l = localEntry, let c = cloudEntry {
                    let lt = timestampMs(l.updatedAt)
                    let ct = timestampMs(c.updatedAt)
                    if lt > 0 && ct > 0 {
                        winner = lt >= ct ? l : c
                    } else if lt > 0 {
                        winner = l
                    } else if ct > 0 {
                        winner = c
                    } else {
                        winner = local.assignments[schedaId] != nil ? l : c
                    }
                } else {
                    winner = localEntry ?? cloudEntry
                }

                guard let winner else { continue }
                if let folderId = winner.folderId,
                    !deletedSet.contains(folderId),
                    validFolderIds.contains(folderId)
                {
                    mergedAssignments[schedaId] = folderId
                    if !winner.updatedAt.isEmpty {
                        mergedMeta[schedaId] = FolderAssignmentMetaEntry(folderId: folderId, updatedAt: winner.updatedAt)
                    }
                } else if !winner.updatedAt.isEmpty {
                    mergedMeta[schedaId] = FolderAssignmentMetaEntry(folderId: nil, updatedAt: winner.updatedAt)
                }
            }

            let merged = FolderLocalState(
                folders: mergedFolders,
                assignments: mergedAssignments,
                assignmentMeta: mergedMeta,
                deletedFolderIds: allDeleted
            )

            try AppGroupStore.write(merged, fileName: fileName(for: userId))

            let cloudNeedsPush =
                cloudFolders != mergedFolders || cloudAssignments != mergedAssignments || Set(cloudDeleted) != Set(allDeleted)
                || cloudMeta != mergedMeta

            if cloudNeedsPush && (!mergedFolders.isEmpty || !allDeleted.isEmpty || !mergedMeta.isEmpty) {
                return await pushToCloud(userId: userId)
            }

            return true
        } catch {
            #if DEBUG
                print("[FolderRepository] Errore sync con Supabase: \(error)")
            #endif
            return false
        }
    }

    // MARK: - Helpers AnyJSON

    private static func timestampMs(_ iso: String) -> TimeInterval {
        SupabaseDateParser.parse(iso)?.timeIntervalSince1970 ?? 0
    }

    private static func encodeToAnyJSON<T: Encodable>(_ value: T) throws -> AnyJSON {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(AnyJSON.self, from: data)
    }

    private static func decodeFromAnyJSON<T: Decodable>(_ json: AnyJSON?) -> T? {
        guard let json else { return nil }
        guard let data = try? JSONEncoder().encode(json) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
