import Foundation
import Supabase

/// Repository offline-first per lo storico completo delle sessioni (`workout_run` + `note_workout`).
enum WorkoutHistoryRepository {
    private static func cacheFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "history_runs_full_\(safe.isEmpty ? "guest" : safe).json"
    }

    // MARK: - DTO PostgREST

    private struct EmptyDecodable: Decodable {}

    /// Decodifica resilientemente `exercises_snapshot`: se un singolo elemento legacy è malformato viene saltato.
    private struct LossyExerciseList: Decodable, Sendable {
        let exercises: [Exercise]

        init(from decoder: Decoder) throws {
            let single = try decoder.singleValueContainer()
            if single.decodeNil() {
                self.exercises = []
                return
            }
            var container = try decoder.unkeyedContainer()
            var items: [Exercise] = []
            while !container.isAtEnd {
                if let decoded = try? container.decode(Exercise.self) {
                    items.append(decoded)
                } else {
                    _ = try? container.decode(EmptyDecodable.self)
                }
            }
            self.exercises = items
        }
    }

    private struct DbSchedaRef: Decodable, Sendable {
        let idScheda: Int?
        let nome: String?

        enum CodingKeys: String, CodingKey {
            case idScheda = "id_scheda"
            case nome
        }
    }

    private struct DbNoteRow: Decodable, Sendable {
        let idNota: Int?
        let testo: String
        let createdAt: String?

        enum CodingKeys: String, CodingKey {
            case idNota = "id_nota"
            case testo
            case createdAt = "created_at"
        }
    }

    private struct DbHistoryRunRow: Decodable, Sendable {
        let idWorkout: Int
        let idScheda: Int?
        let workoutNameSnapshot: String?
        let exercisesSnapshot: LossyExerciseList?
        let durataTotaleSecondi: Int?
        let dataEsecuzione: String
        let schede: WorkoutSchemaAdapter.SingleOrArray<DbSchedaRef>?
        let noteWorkout: [DbNoteRow]?

        enum CodingKeys: String, CodingKey {
            case idWorkout = "id_workout"
            case idScheda = "id_scheda"
            case workoutNameSnapshot = "workout_name_snapshot"
            case exercisesSnapshot = "exercises_snapshot"
            case durataTotaleSecondi = "durata_totale_secondi"
            case dataEsecuzione = "data_esecuzione"
            case schede
            case noteWorkout = "note_workout"
        }

        func toDomain() -> WorkoutRunDetail {
            let notes = (noteWorkout ?? []).map { row in
                WorkoutRunNote(
                    idNota: row.idNota,
                    testo: row.testo,
                    createdAt: row.createdAt
                )
            }
            return WorkoutRunDetail(
                idWorkout: idWorkout,
                idScheda: idScheda,
                workoutNameSnapshot: workoutNameSnapshot,
                schedaNome: schede?.value?.nome,
                exercisesSnapshot: exercisesSnapshot?.exercises ?? [],
                durataTotaleSecondi: durataTotaleSecondi,
                dataEsecuzione: dataEsecuzione,
                notes: notes,
                isPendingOfflineSync: false
            )
        }
    }

    private struct DbNoteInsert: Encodable {
        let idWorkout: Int
        let testo: String

        enum CodingKeys: String, CodingKey {
            case idWorkout = "id_workout"
            case testo
        }
    }

    // MARK: - API Pubblica

    static func loadCachedCloudRuns(userId: String) -> [WorkoutRunDetail] {
        AppGroupStore.load([WorkoutRunDetail].self, fileName: cacheFileName(userId: userId)) ?? []
    }

    static func loadCachedRuns(userId: String) -> [WorkoutRunDetail] {
        let cloud = loadCachedCloudRuns(userId: userId)
        return mergeWithOfflineQueue(cloudRuns: cloud, userId: userId)
    }

    static func fetchAndCacheRuns(userId: String, limit: Int = 300) async throws -> [WorkoutRunDetail] {
        let client = try SupabaseManager.shared.requireClient()
        let rows: [DbHistoryRunRow] = try await client
            .from("workout_run")
            .select("id_workout, id_scheda, workout_name_snapshot, exercises_snapshot, durata_totale_secondi, data_esecuzione, schede(id_scheda, nome), note_workout(id_nota, testo, created_at)")
            .eq("id_utente", value: userId)
            .order("data_esecuzione", ascending: false)
            .limit(limit)
            .execute()
            .value

        let cloudRuns = rows.map { $0.toDomain() }
        AppGroupStore.save(cloudRuns, fileName: cacheFileName(userId: userId))
        return mergeWithOfflineQueue(cloudRuns: cloudRuns, userId: userId)
    }

    static func updateWorkoutNotes(
        userId: String,
        run: WorkoutRunDetail,
        generalNote: String,
        exerciseNotesByIndex: [Int: String]
    ) async throws -> WorkoutRunDetail {
        let taggedTexts = WorkoutNoteParser.buildTaggedNotes(
            exercises: run.exercisesSnapshot,
            generalNote: generalNote,
            exerciseNotesByIndex: exerciseNotesByIndex
        )

        if run.isPendingOfflineSync, let queuedId = run.offlineUuid {
            _ = WorkoutRunRepository.updateQueuedNotes(
                userId: userId,
                queuedId: queuedId,
                notes: taggedTexts
            )
            var updated = run
            updated.notes = taggedTexts.enumerated().map { idx, text in
                WorkoutRunNote(
                    id: "offline-\(queuedId)-note-\(idx)",
                    idNota: nil,
                    testo: text,
                    createdAt: nil
                )
            }
            return updated
        }

        guard let idWorkout = run.idWorkout else {
            throw NSError(
                domain: "NoExcuses.History",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "ID sessione non valido."]
            )
        }

        let client = try SupabaseManager.shared.requireClient()

        try await client
            .from("note_workout")
            .delete()
            .eq("id_workout", value: idWorkout)
            .execute()

        var insertedNotes: [WorkoutRunNote] = []
        if !taggedTexts.isEmpty {
            let payload = taggedTexts.map { DbNoteInsert(idWorkout: idWorkout, testo: $0) }
            let rows: [DbNoteRow] = try await client
                .from("note_workout")
                .insert(payload)
                .select("id_nota, testo, created_at")
                .execute()
                .value
            insertedNotes = rows.map { row in
                WorkoutRunNote(idNota: row.idNota, testo: row.testo, createdAt: row.createdAt)
            }
        }

        var updatedRun = run
        updatedRun.notes = insertedNotes

        var cached = loadCachedCloudRuns(userId: userId)
        if let idx = cached.firstIndex(where: { $0.idWorkout == idWorkout }) {
            cached[idx] = updatedRun
            AppGroupStore.save(cached, fileName: cacheFileName(userId: userId))
        }

        return updatedRun
    }

    static func deleteWorkoutRun(userId: String, run: WorkoutRunDetail) async throws {
        if run.isPendingOfflineSync, let queuedId = run.offlineUuid {
            WorkoutRunRepository.removeQueuedWorkout(userId: userId, queuedId: queuedId)
            return
        }

        guard let idWorkout = run.idWorkout else { return }

        let client = try SupabaseManager.shared.requireClient()
        try await client
            .from("workout_run")
            .delete()
            .eq("id_workout", value: idWorkout)
            .execute()

        var cached = loadCachedCloudRuns(userId: userId)
        cached.removeAll { $0.idWorkout == idWorkout }
        AppGroupStore.save(cached, fileName: cacheFileName(userId: userId))
    }

    // MARK: - Helpers

    private static func mergeWithOfflineQueue(
        cloudRuns: [WorkoutRunDetail],
        userId: String
    ) -> [WorkoutRunDetail] {
        let queue = WorkoutRunRepository.loadQueue(userId: userId)
        let pendingRuns: [WorkoutRunDetail] = queue.map { item in
            let notes = item.notes.enumerated().map { idx, text in
                WorkoutRunNote(
                    id: "offline-\(item.id)-note-\(idx)",
                    idNota: nil,
                    testo: text,
                    createdAt: ISO8601DateFormatter.supabase.string(from: item.executedAt)
                )
            }
            return WorkoutRunDetail(
                offlineUuid: item.id,
                idScheda: item.schedaId,
                workoutNameSnapshot: item.workoutNameSnapshot,
                schedaNome: nil,
                exercisesSnapshot: item.exercisesSnapshot,
                durataTotaleSecondi: item.durataTotaleSecondi,
                dataEsecuzione: ISO8601DateFormatter.supabase.string(from: item.executedAt),
                notes: notes,
                isPendingOfflineSync: true
            )
        }

        // Evita duplicati se un workout offline è stato appena caricato ma non ancora rimosso
        let existingIds = Set(cloudRuns.map(\.id))
        let filteredPending = pendingRuns.filter { !existingIds.contains($0.id) }

        return (filteredPending + cloudRuns).sorted { lhs, rhs in
            let leftDate = lhs.executionDate ?? .distantPast
            let rightDate = rhs.executionDate ?? .distantPast
            return leftDate > rightDate
        }
    }
}
