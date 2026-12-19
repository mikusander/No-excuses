import Foundation
import Supabase

/// Salvataggio di `workout_run` e `note_workout` 100% compatibile con il database Supabase esistente,
/// con coda locale offline automatica in App Group.
enum WorkoutRunRepository {
    private static func queueFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "offline_workout_queue_\(safe.isEmpty ? "guest" : safe).json"
    }

    private struct DbWorkoutRunInsert: Encodable {
        let idUtente: String
        let idScheda: Int?
        let workoutNameSnapshot: String
        let exercisesSnapshot: [Exercise]
        let durataTotaleSecondi: Int
        let dataEsecuzione: String

        enum CodingKeys: String, CodingKey {
            case idUtente = "id_utente"
            case idScheda = "id_scheda"
            case workoutNameSnapshot = "workout_name_snapshot"
            case exercisesSnapshot = "exercises_snapshot"
            case durataTotaleSecondi = "durata_totale_secondi"
            case dataEsecuzione = "data_esecuzione"
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(idUtente, forKey: .idUtente)
            try container.encode(idScheda, forKey: .idScheda)
            try container.encode(workoutNameSnapshot, forKey: .workoutNameSnapshot)
            try container.encode(exercisesSnapshot, forKey: .exercisesSnapshot)
            try container.encode(durataTotaleSecondi, forKey: .durataTotaleSecondi)
            try container.encode(dataEsecuzione, forKey: .dataEsecuzione)
        }
    }

    private struct DbWorkoutRunId: Decodable {
        let idWorkout: Int

        enum CodingKeys: String, CodingKey {
            case idWorkout = "id_workout"
        }
    }

    private struct DbNoteWorkoutInsert: Encodable {
        let idWorkout: Int
        let testo: String

        enum CodingKeys: String, CodingKey {
            case idWorkout = "id_workout"
            case testo
        }
    }

    static func loadQueue(userId: String) -> [QueuedCompletedWorkout] {
        AppGroupStore.load([QueuedCompletedWorkout].self, fileName: queueFileName(userId: userId)) ?? []
    }

    static func pendingQueueCount(userId: String) -> Int {
        loadQueue(userId: userId).count
    }

    @discardableResult
    static func updateQueuedNotes(userId: String, queuedId: String, notes: [String]) -> Bool {
        var queue = loadQueue(userId: userId)
        guard let idx = queue.firstIndex(where: { $0.id == queuedId }) else {
            return false
        }
        queue[idx].notes = notes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        AppGroupStore.save(queue, fileName: queueFileName(userId: userId))
        return true
    }

    static func removeQueuedWorkout(userId: String, queuedId: String) {
        var queue = loadQueue(userId: userId)
        queue.removeAll { $0.id == queuedId }
        if queue.isEmpty {
            AppGroupStore.delete(fileName: queueFileName(userId: userId))
        } else {
            AppGroupStore.save(queue, fileName: queueFileName(userId: userId))
        }
    }

    static func buildTaggedNotes(
        exercises: [Exercise],
        generalNote: String,
        exerciseNotesByIndex: [Int: String]
    ) -> [String] {
        var result: [String] = []
        let trimmedGeneral = generalNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedGeneral.isEmpty {
            result.append("[Scheda] \(trimmedGeneral)")
        }
        for idx in exerciseNotesByIndex.keys.sorted() {
            guard let raw = exerciseNotesByIndex[idx] else { continue }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let exerciseName: String
            if exercises.indices.contains(idx) {
                let candidate = exercises[idx].name.trimmingCharacters(in: .whitespacesAndNewlines)
                exerciseName = candidate.isEmpty ? "Esercizio \(idx + 1)" : candidate
            } else {
                exerciseName = "Esercizio \(idx + 1)"
            }
            result.append("[\(idx + 1). \(exerciseName)] \(trimmed)")
        }
        return result
    }

    static func saveCompletedWorkout(
        userId: String,
        schedaId: Int?,
        workoutName: String,
        exercises: [Exercise],
        durationSeconds: Int,
        generalNote: String,
        exerciseNotesByIndex: [Int: String]
    ) async -> WorkoutSaveResult {
        let notes = buildTaggedNotes(
            exercises: exercises,
            generalNote: generalNote,
            exerciseNotesByIndex: exerciseNotesByIndex
        )
        let queuedItem = QueuedCompletedWorkout(
            id: UUID().uuidString.lowercased(),
            userId: userId,
            schedaId: schedaId,
            workoutNameSnapshot: workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Allenamento"
                : workoutName.trimmingCharacters(in: .whitespacesAndNewlines),
            exercisesSnapshot: exercises,
            durataTotaleSecondi: max(0, durationSeconds),
            executedAt: Date(),
            notes: notes
        )

        do {
            let workoutId = try await upload(item: queuedItem)
            return .synced(workoutId: workoutId)
        } catch {
            var queue = loadQueue(userId: userId)
            queue.append(queuedItem)
            AppGroupStore.save(queue, fileName: queueFileName(userId: userId))
            return .queuedOffline
        }
    }

    @discardableResult
    static func flushOfflineQueue(userId: String) async -> Int {
        let queue = loadQueue(userId: userId)
        guard !queue.isEmpty, SupabaseManager.shared.client != nil else { return 0 }

        var remaining: [QueuedCompletedWorkout] = []
        var syncedCount = 0

        for item in queue {
            do {
                _ = try await upload(item: item)
                syncedCount += 1
            } catch {
                remaining.append(item)
            }
        }

        if remaining.isEmpty {
            AppGroupStore.delete(fileName: queueFileName(userId: userId))
        } else {
            AppGroupStore.save(remaining, fileName: queueFileName(userId: userId))
        }
        return syncedCount
    }

    private static func upload(item: QueuedCompletedWorkout) async throws -> Int {
        let client = try SupabaseManager.shared.requireClient()
        let payload = DbWorkoutRunInsert(
            idUtente: item.userId,
            idScheda: item.schedaId,
            workoutNameSnapshot: item.workoutNameSnapshot,
            exercisesSnapshot: item.exercisesSnapshot,
            durataTotaleSecondi: max(0, item.durataTotaleSecondi),
            dataEsecuzione: ISO8601DateFormatter.supabase.string(from: item.executedAt)
        )

        let created: DbWorkoutRunId = try await client
            .from("workout_run")
            .insert(payload)
            .select("id_workout")
            .single()
            .execute()
            .value

        if !item.notes.isEmpty {
            let noteRows = item.notes
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .map { DbNoteWorkoutInsert(idWorkout: created.idWorkout, testo: $0) }
            if !noteRows.isEmpty {
                try await client
                    .from("note_workout")
                    .insert(noteRows)
                    .execute()
            }
        }

        return created.idWorkout
    }
}
