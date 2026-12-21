import Foundation
import Supabase

/// Repository offline-first per lo storico completo delle sessioni (`workout_run` + `note_workout`).
enum WorkoutHistoryRepository {
    private static func cacheFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "history_runs_full_\(safe.isEmpty ? "guest" : safe).json"
    }

    // MARK: - DTO PostgREST

    private struct DiscardedValue: Decodable {
        init(from decoder: Decoder) {}
    }

    /// Decodifica resilientemente `exercises_snapshot`: se un singolo elemento legacy è malformato viene saltato.
    struct LossyExerciseList: Decodable, Sendable {
        let exercises: [Exercise]

        init(from decoder: Decoder) throws {
            let single = try decoder.singleValueContainer()
            if single.decodeNil() {
                self.exercises = []
                return
            }
            guard var container = try? decoder.unkeyedContainer() else {
                self.exercises = []
                return
            }
            var items: [Exercise] = []
            while !container.isAtEnd {
                if let decoded = try? container.decode(Exercise.self) {
                    items.append(decoded)
                } else {
                    if try !container.decodeNil() { _ = try container.decode(DiscardedValue.self) }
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
        let idNota: Int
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

    static let cache = Cache()

    actor Cache {
        private func cloudRuns(_ userId: String) -> [WorkoutRunDetail] {
            AppGroupStore.load([WorkoutRunDetail].self, fileName: cacheFileName(userId: userId)) ?? []
        }

        func load(userId: String) -> [WorkoutRunDetail] {
            mergeWithOfflineQueue(cloudRuns: cloudRuns(userId), userId: userId)
        }

        func replace(_ runs: [WorkoutRunDetail], userId: String) -> (runs: [WorkoutRunDetail], saved: Bool) {
            let saved = AppGroupStore.save(runs, fileName: cacheFileName(userId: userId))
            return (mergeWithOfflineQueue(cloudRuns: runs, userId: userId), saved)
        }

        func update(id: Int, run: WorkoutRunDetail?, userId: String) {
            var cached = cloudRuns(userId)
            guard let index = cached.firstIndex(where: { $0.idWorkout == id }) else { return }
            if let run { cached[index] = run } else { cached.remove(at: index) }
            AppGroupStore.save(cached, fileName: cacheFileName(userId: userId))
        }
    }

    static func fetchRuns(userId: String) async throws -> [WorkoutRunDetail] {
        let client = try SupabaseManager.shared.requireClient()
        let pageSize = 300
        var runs: [WorkoutRunDetail] = []
        var cursor: Int?
        repeat {
            try Task.checkCancellation()
            let query = client.from("workout_run")
                .select(
                    "id_workout, id_scheda, workout_name_snapshot, exercises_snapshot, durata_totale_secondi, data_esecuzione, schede(id_scheda, nome), note_workout(id_nota, testo, created_at)"
                )
                .eq("id_utente", value: userId)
            if let cursor { _ = query.lt("id_workout", value: cursor) }
            let rows: [DbHistoryRunRow] = try await query.order("id_workout", ascending: false)
                .limit(pageSize).execute().value
            runs += rows.map { $0.toDomain() }
            cursor = rows.count == pageSize ? rows.last?.idWorkout : nil
        } while cursor != nil
        return runs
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
            try await WorkoutRunRepository.updateQueuedNotes(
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

        let insertedNotes = try await replaceNotes(workoutId: idWorkout, texts: taggedTexts)

        var updatedRun = run
        updatedRun.notes = insertedNotes

        await cache.update(id: idWorkout, run: updatedRun, userId: userId)
        return updatedRun
    }

    /// Inserisce prima i testi mancanti e cancella solo gli ID superati.
    /// Un nuovo tentativo riconcilia anche un inserimento riuscito con risposta persa.
    static func replaceNotes(workoutId: Int, texts: [String]) async throws -> [WorkoutRunNote] {
        let client = try SupabaseManager.shared.requireClient()
        let columns = "id_nota, testo, created_at"
        var old: [DbNoteRow] = try await client.from("note_workout").select(columns)
            .eq("id_workout", value: workoutId).execute().value
        var kept: [DbNoteRow] = []
        var missing: [DbNoteInsert] = []
        for text in texts {
            if let index = old.firstIndex(where: { $0.testo == text }) {
                kept.append(old.remove(at: index))
            } else {
                missing.append(DbNoteInsert(idWorkout: workoutId, testo: text))
            }
        }
        if !missing.isEmpty {
            let added: [DbNoteRow] = try await client.from("note_workout")
                .insert(missing).select(columns).execute().value
            kept += added
        }
        if !old.isEmpty {
            try await client.from("note_workout").delete().eq("id_workout", value: workoutId)
                .in("id_nota", values: old.map(\.idNota)).execute()
        }
        return kept.map { WorkoutRunNote(idNota: $0.idNota, testo: $0.testo, createdAt: $0.createdAt) }
    }

    static func deleteWorkoutRun(userId: String, run: WorkoutRunDetail) async throws {
        if run.isPendingOfflineSync, let queuedId = run.offlineUuid {
            try await WorkoutRunRepository.removeQueuedWorkout(userId: userId, queuedId: queuedId)
            return
        }

        guard let idWorkout = run.idWorkout else { return }

        let client = try SupabaseManager.shared.requireClient()
        try await client
            .from("workout_run")
            .delete()
            .eq("id_workout", value: idWorkout)
            .execute()

        await cache.update(id: idWorkout, run: nil, userId: userId)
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

        let pendingIds = Set(queue.compactMap(\.remoteWorkoutId))
        let visible = cloudRuns.filter { run in
            guard let id = run.idWorkout else { return true }
            return !pendingIds.contains(id)
        }
        return (pendingRuns + visible)
            .map { ($0, $0.executionDate ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }
}
