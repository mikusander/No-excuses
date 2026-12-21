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

    static func loadQueue(userId: String) -> [QueuedCompletedWorkout] {
        AppGroupStore.load([QueuedCompletedWorkout].self, fileName: queueFileName(userId: userId)) ?? []
    }

    static func pendingQueueCount(userId: String) -> Int {
        loadQueue(userId: userId).count
    }

    static func saveCompletedWorkout(
        userId: String,
        schedaId: Int?,
        workoutName: String,
        exercises: [Exercise],
        durationSeconds: Int,
        generalNote: String,
        exerciseNotesByIndex: [Int: String]
    ) async throws -> WorkoutSaveResult {
        let notes = WorkoutNoteParser.buildTaggedNotes(
            exercises: exercises,
            generalNote: generalNote,
            exerciseNotesByIndex: exerciseNotesByIndex
        )
        let now = Date()
        let queuedItem = QueuedCompletedWorkout(
            id: UUID().uuidString.lowercased(),
            userId: userId,
            schedaId: schedaId,
            workoutNameSnapshot: workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Allenamento"
                : workoutName.trimmingCharacters(in: .whitespacesAndNewlines),
            exercisesSnapshot: exercises,
            durataTotaleSecondi: max(0, durationSeconds),
            executedAt: now,
            notes: notes,
            executionTimestamp: ISO8601DateFormatter.supabase.string(from: now)
        )
        let online = await NetworkMonitor.shared.isOnline
        return try await uploads.save(queuedItem, online: online)
    }

    private static let uploads = Uploads(
        insert: { try await uploadRun($0, retry: $1) },
        saveNotes: { _ = try await WorkoutHistoryRepository.replaceNotes(workoutId: $0, texts: $1) }
    )

    static func flushOfflineQueue(userId: String) async throws {
        try await uploads.flush(userId: userId)
    }

    static func updateQueuedNotes(userId: String, queuedId: String, notes: [String]) async throws {
        try await uploads.edit(userId: userId, id: queuedId, notes: notes)
    }

    static func removeQueuedWorkout(userId: String, queuedId: String) async throws {
        try await uploads.edit(userId: userId, id: queuedId, notes: nil)
    }

    // Ogni modifica rilegge l'ultima coda. Nessuna copia attraversa un await per poi
    // sostituire le operazioni aggiunte nel frattempo.
    actor Uploads {
        private var inFlight = Set<String>()
        private let insert: @Sendable (QueuedCompletedWorkout, Bool) async throws -> Int
        private let saveNotes: @Sendable (Int, [String]) async throws -> Void

        init(
            insert: @escaping @Sendable (QueuedCompletedWorkout, Bool) async throws -> Int,
            saveNotes: @escaping @Sendable (Int, [String]) async throws -> Void
        ) {
            self.insert = insert
            self.saveNotes = saveNotes
        }

        func save(_ item: QueuedCompletedWorkout, online: Bool = true) async throws -> WorkoutSaveResult {
            try change(item.userId) { $0.append(item) }
            guard online else { return .queuedOffline }
            do {
                return .synced(workoutId: try await send(item, retry: false))
            } catch {
                return .queuedOffline
            }
        }

        func flush(userId: String) async throws {
            let ids = try read(userId).map(\.id)
            var failure: Error?
            for id in ids where !inFlight.contains(id) {
                try Task.checkCancellation()
                guard let item = try read(userId).first(where: { $0.id == id && $0.userId == userId }) else { continue }
                do { _ = try await send(item, retry: true) } catch { failure = error }
            }
            if let failure { throw failure }
        }

        private func read(_ userId: String) throws -> [QueuedCompletedWorkout] {
            try AppGroupStore.read([QueuedCompletedWorkout].self, fileName: queueFileName(userId: userId)) ?? []
        }

        private func change(_ userId: String, _ body: (inout [QueuedCompletedWorkout]) throws -> Void) throws {
            var queue = try read(userId)
            try body(&queue)
            try AppGroupStore.write(queue, fileName: queueFileName(userId: userId))
        }

        func edit(userId: String, id: String, notes: [String]?) async throws {
            guard !inFlight.contains(id), let item = try read(userId).first(where: { $0.id == id }) else {
                throw AppDataError.invalidData("Sessione in aggiornamento. Riapri lo storico e riprova.")
            }
            inFlight.insert(id)
            defer { inFlight.remove(id) }
            if notes == nil, let remote = item.remoteWorkoutId {
                let client = try SupabaseManager.shared.requireClient()
                try await client.from("workout_run").delete().eq("id_utente", value: userId)
                    .eq("id_workout", value: remote).execute()
            }
            try change(userId) { queue in
                guard let index = queue.firstIndex(where: { $0.id == id }) else { return }
                if let notes { queue[index].notes = notes } else { queue.remove(at: index) }
            }
        }

        private func send(_ item: QueuedCompletedWorkout, retry: Bool) async throws -> Int {
            inFlight.insert(item.id)
            defer { inFlight.remove(item.id) }
            let remote: Int
            if let existing = item.remoteWorkoutId {
                remote = existing
            } else {
                remote = try await insert(item, retry)
                try change(item.userId) { queue in
                    if let index = queue.firstIndex(where: { $0.id == item.id }) {
                        queue[index].remoteWorkoutId = remote
                    }
                }
            }
            if !item.notes.isEmpty || item.remoteWorkoutId != nil {
                try await saveNotes(remote, item.notes)
            }
            try change(item.userId) { $0.removeAll { $0.id == item.id } }
            return remote
        }
    }

    private static func uploadRun(_ item: QueuedCompletedWorkout, retry: Bool) async throws -> Int {
        let client = try SupabaseManager.shared.requireClient()
        let timestamp = item.executionTimestamp ?? ISO8601DateFormatter.supabase.string(from: item.executedAt)
        if retry, item.executionTimestamp != nil {
            // Recupera l'ID anche se la risposta dell'inserimento precedente è andata persa.
            let matches: [DbWorkoutRunId] = try await client.from("workout_run").select("id_workout")
                .eq("id_utente", value: item.userId)
                .eq("data_esecuzione", value: timestamp)
                .eq("workout_name_snapshot", value: item.workoutNameSnapshot)
                .eq("durata_totale_secondi", value: item.durataTotaleSecondi)
                .limit(2).execute().value
            if matches.count == 1, let match = matches.first { return match.idWorkout }
        }
        // Un'esecuzione offline può precedere la creazione della scheda sul server.
        // Il trigger temporale consente lo snapshot storico con id_scheda nullo.
        var linkedId = item.schedaId.flatMap { $0 > 0 ? $0 : nil }
        if let id = linkedId, retry {
            struct Reference: Decodable {
                let idScheda: Int
                enum CodingKeys: String, CodingKey { case idScheda = "id_scheda" }
            }
            let refs: [Reference] = try await client.from("schede").select("id_scheda")
                .eq("id_scheda", value: id).eq("id_utente", value: item.userId)
                .lte("data_creazione", value: timestamp).limit(1).execute().value
            linkedId = refs.first?.idScheda
        }
        let payload = DbWorkoutRunInsert(
            idUtente: item.userId,
            idScheda: linkedId,
            workoutNameSnapshot: item.workoutNameSnapshot,
            exercisesSnapshot: item.exercisesSnapshot,
            durataTotaleSecondi: max(0, item.durataTotaleSecondi),
            dataEsecuzione: timestamp
        )

        let created: DbWorkoutRunId =
            try await client
            .from("workout_run")
            .insert(payload)
            .select("id_workout")
            .single()
            .execute()
            .value

        return created.idWorkout
    }
}
