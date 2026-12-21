import Foundation
import Supabase

/// Repository Supabase per schede ed esercizi, 100% compatibile con `workoutSaveHelper.ts` e `docs/database-schema.sql`.
enum WorkoutSaveRepository {
    private static let defaultBlockNames: Set<String> = [
        "superset", "circuito", "circuit", "emom", "emom circuit",
    ]

    // MARK: - DTO Inserimento

    private struct DbEsercizioLookup: Decodable {
        let idEsercizio: Int

        enum CodingKeys: String, CodingKey {
            case idEsercizio = "id_esercizio"
        }
    }

    private struct DbEsercizioInsert: Encodable {
        let nome: String
    }

    private struct DbSupersetInsert: Encodable {
        let roundTotali: Int

        enum CodingKeys: String, CodingKey {
            case roundTotali = "round_totali"
        }
    }

    private struct DbSupersetId: Decodable {
        let idSuperset: Int

        enum CodingKeys: String, CodingKey {
            case idSuperset = "id_superset"
        }
    }

    private struct DbEmomInsert: Encodable {
        let roundTotali: Int
        let durataRoundSecondi: Int

        enum CodingKeys: String, CodingKey {
            case roundTotali = "round_totali"
            case durataRoundSecondi = "durata_round_secondi"
        }
    }

    private struct DbEmomId: Decodable {
        let idEmom: Int

        enum CodingKeys: String, CodingKey {
            case idEmom = "id_emom"
        }
    }

    private struct DbPiramideId: Decodable {
        let idPiramide: Int

        enum CodingKeys: String, CodingKey {
            case idPiramide = "id_piramide"
        }
    }

    private struct DbExistingContainerIds: Decodable {
        let idSuperset: Int?
        let idEmom: Int?
        let idPiramide: Int?

        enum CodingKeys: String, CodingKey {
            case idSuperset = "id_superset"
            case idEmom = "id_emom"
            case idPiramide = "id_piramide"
        }
    }

    private struct DbSchedaInsert: Encodable {
        let nome: String
        let idUtente: String

        enum CodingKeys: String, CodingKey {
            case nome
            case idUtente = "id_utente"
        }
    }

    private struct DbSchedaId: Decodable {
        let idScheda: Int

        enum CodingKeys: String, CodingKey {
            case idScheda = "id_scheda"
        }
    }

    private struct DbSchedaNameUpdate: Encodable {
        let nome: String
    }

    /// Riga `esecuzioni` con encoding esplicito dei `null` per garantire chiavi uniformi nei bulk insert PostgREST.
    private struct DbEsecuzioneInsert: Encodable {
        let idScheda: Int
        let idEsercizio: Int
        let ordine: Int
        let setNum: Int?
        let restSecondi: Int?
        let restTraEsercizi: Int?
        let pesoKg: Double?
        let noteEsercizio: String?
        let tipo: String
        let reps: Int?
        let durataSecondi: Int?
        let idSuperset: Int?
        let idPiramide: Int?
        let stepindexPiramide: Int?
        let idEmom: Int?
        let stepindexEmom: Int?

        enum CodingKeys: String, CodingKey {
            case idScheda = "id_scheda"
            case idEsercizio = "id_esercizio"
            case ordine
            case setNum = "set_num"
            case restSecondi = "rest_secondi"
            case restTraEsercizi = "rest_tra_esercizi"
            case pesoKg = "peso_kg"
            case noteEsercizio = "note_esercizio"
            case tipo
            case reps
            case durataSecondi = "durata_secondi"
            case idSuperset = "id_superset"
            case idPiramide = "id_piramide"
            case stepindexPiramide = "stepindex_piramide"
            case idEmom = "id_emom"
            case stepindexEmom = "stepindex_emom"
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(idScheda, forKey: .idScheda)
            try container.encode(idEsercizio, forKey: .idEsercizio)
            try container.encode(ordine, forKey: .ordine)
            try container.encode(setNum, forKey: .setNum)
            try container.encode(restSecondi, forKey: .restSecondi)
            try container.encode(restTraEsercizi, forKey: .restTraEsercizi)
            try container.encode(pesoKg, forKey: .pesoKg)
            try container.encode(noteEsercizio, forKey: .noteEsercizio)
            try container.encode(tipo, forKey: .tipo)
            try container.encode(reps, forKey: .reps)
            try container.encode(durataSecondi, forKey: .durataSecondi)
            try container.encode(idSuperset, forKey: .idSuperset)
            try container.encode(idPiramide, forKey: .idPiramide)
            try container.encode(stepindexPiramide, forKey: .stepindexPiramide)
            try container.encode(idEmom, forKey: .idEmom)
            try container.encode(stepindexEmom, forKey: .stepindexEmom)
        }
    }

    private struct EmptyInsert: Encodable {}

    // MARK: - Operazioni Pubbliche

    static func fetchAllSchede(userId: String) async throws -> [Scheda] {
        let client = try SupabaseManager.shared.requireClient()
        let rows: [WorkoutSchemaAdapter.DbSchedaRow] =
            try await client
            .from("schede")
            .select(WorkoutSchemaAdapter.schedaFullSelectQuery)
            .eq("id_utente", value: userId)
            .order("data_creazione", ascending: false)
            .execute()
            .value
        return rows.map(WorkoutSchemaAdapter.toScheda)
    }

    static func fetchScheda(schedaId: Int) async throws -> Scheda {
        let client = try SupabaseManager.shared.requireClient()
        let row: WorkoutSchemaAdapter.DbSchedaRow =
            try await client
            .from("schede")
            .select(WorkoutSchemaAdapter.schedaFullSelectQuery)
            .eq("id_scheda", value: schedaId)
            .single()
            .execute()
            .value
        return WorkoutSchemaAdapter.toScheda(from: row)
    }

    static func createHeader(userId: String, name: String) async throws -> Int {
        let client = try SupabaseManager.shared.requireClient()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw AppDataError.invalidData("Inserisci un nome per la scheda.")
        }

        let created: DbSchedaId =
            try await client
            .from("schede")
            .insert(DbSchedaInsert(nome: trimmedName, idUtente: userId))
            .select("id_scheda")
            .single()
            .execute()
            .value

        return created.idScheda
    }

    static func updateSchedaName(schedaId: Int, name: String) async throws {
        let client = try SupabaseManager.shared.requireClient()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw AppDataError.invalidData("Il nome della scheda non può essere vuoto.")
        }
        try await client
            .from("schede")
            .update(DbSchedaNameUpdate(nome: trimmedName))
            .eq("id_scheda", value: schedaId)
            .execute()
    }

    static func deleteScheda(schedaId: Int) async throws {
        let client = try SupabaseManager.shared.requireClient()
        try await client
            .from("schede")
            .delete()
            .eq("id_scheda", value: schedaId)
            .execute()
    }

    static func saveExercises(schedaId: Int, exercises: [Exercise]) async throws {
        let client = try SupabaseManager.shared.requireClient()

        // Raccoglie i container esistenti prima della sostituzione per pulizia orfani best-effort
        let existingContainers: [DbExistingContainerIds] =
            (try? await client
                .from("esecuzioni")
                .select("id_superset, id_emom, id_piramide")
                .eq("id_scheda", value: schedaId)
                .execute()
                .value) ?? []

        let oldSupersetIds = Set(existingContainers.compactMap(\.idSuperset))
        let oldEmomIds = Set(existingContainers.compactMap(\.idEmom))
        let oldPiramideIds = Set(existingContainers.compactMap(\.idPiramide))

        var ids: [String: Int] = [:]
        func dictionaryId(_ name: String) async throws -> Int {
            if let id = ids[name] { return id }
            let id = try await ensureExerciseDictionaryId(name: name)
            ids[name] = id
            return id
        }

        var rowsToInsert: [DbEsecuzioneInsert] = []
        var orderCounter = 1

        for (idx, rawEx) in exercises.enumerated() {
            let cleanName = normalizeExerciseName(rawEx.name)
            let fallbackName: String
            switch rawEx.type {
            case .circuit: fallbackName = "Circuito"
            case .superset: fallbackName = "Superset"
            case .emom: fallbackName = "EMOM"
            default: fallbackName = "Esercizio \(idx + 1)"
            }
            let effectiveName = cleanName.isEmpty ? fallbackName : cleanName
            let customBlockName: String? = defaultBlockNames.contains(effectiveName.lowercased()) ? nil : effectiveName
            let parentNote = trimmedOptional(rawEx.instructionNote)
            let transitionRest: Int? =
                (idx < exercises.count - 1 && rawEx.transitionRestSeconds > 0)
                ? rawEx.transitionRestSeconds
                : nil

            switch rawEx.type {
            case .superset, .circuit:
                let isCircuit = rawEx.type == .circuit
                let safeRounds = max(1, rawEx.sets)
                let restSeconds = max(0, rawEx.restSeconds)

                let superset: DbSupersetId =
                    try await client
                    .from("superset")
                    .insert(DbSupersetInsert(roundTotali: safeRounds))
                    .select("id_superset")
                    .single()
                    .execute()
                    .value

                let subs = rawEx.subExercises ?? []
                for (subIdx, sub) in subs.enumerated() {
                    let subClean = normalizeExerciseName(sub.name)
                    let subName =
                        subClean.isEmpty
                        ? (isCircuit ? "Stazione \(subIdx + 1)" : "Esercizio \(subIdx + 1)")
                        : subClean
                    let idEsercizio = try await dictionaryId(subName)
                    let isDuration = sub.type.isDurationBased

                    var meta: [String: Any] = [:]
                    if sub.type == .cardio {
                        meta["exerciseType"] = "cardio"
                    }
                    if subIdx == 0 {
                        if isCircuit {
                            meta["groupCategory"] = "circuit"
                            meta["trackingMode"] = "stopwatch"
                            if restSeconds == 0 {
                                meta["zeroRest"] = true
                            }
                        }
                        if let customBlockName {
                            meta["blockName"] = customBlockName
                        }
                        if let parentNote {
                            meta["parentNote"] = parentNote
                        }
                    }

                    rowsToInsert.append(
                        DbEsecuzioneInsert(
                            idScheda: schedaId,
                            idEsercizio: idEsercizio,
                            ordine: orderCounter,
                            setNum: safeRounds,
                            restSecondi: restSeconds > 0 ? restSeconds : nil,
                            restTraEsercizi: transitionRest,
                            pesoKg: toDbWeight(sub.weightKg),
                            noteEsercizio: WorkoutSchemaAdapter.encodeNoteWithMeta(note: sub.instructionNote, meta: meta),
                            tipo: isDuration ? "ISOMETRIA" : "REPS",
                            reps: isDuration ? nil : max(0, sub.reps),
                            durataSecondi: isDuration ? max(0, sub.durationSeconds) : nil,
                            idSuperset: superset.idSuperset,
                            idPiramide: nil,
                            stepindexPiramide: nil,
                            idEmom: nil,
                            stepindexEmom: nil
                        )
                    )
                    orderCounter += 1
                }

            case .emom:
                // Set e Round restano rigorosamente separati!
                let safeEmomSets = max(1, rawEx.sets)
                let safeEmomRounds = max(1, rawEx.emomRounds ?? 10)
                let safeEmomDuration = max(1, rawEx.emomRoundDuration ?? 60)
                let restSeconds = max(0, rawEx.restSeconds)

                let emom: DbEmomId =
                    try await client
                    .from("emom")
                    .insert(DbEmomInsert(roundTotali: safeEmomRounds, durataRoundSecondi: safeEmomDuration))
                    .select("id_emom")
                    .single()
                    .execute()
                    .value

                let subs = rawEx.subExercises ?? []
                for (subIdx, sub) in subs.enumerated() {
                    let subClean = normalizeExerciseName(sub.name)
                    let subName = subClean.isEmpty ? "Esercizio \(subIdx + 1)" : subClean
                    let idEsercizio = try await dictionaryId(subName)
                    let isDuration = sub.type.isDurationBased

                    var meta: [String: Any] = [:]
                    if sub.type == .cardio {
                        meta["exerciseType"] = "cardio"
                    }
                    if subIdx == 0 {
                        if let customBlockName {
                            meta["blockName"] = customBlockName
                        }
                        if let parentNote {
                            meta["parentNote"] = parentNote
                        }
                    }

                    rowsToInsert.append(
                        DbEsecuzioneInsert(
                            idScheda: schedaId,
                            idEsercizio: idEsercizio,
                            ordine: orderCounter,
                            setNum: safeEmomSets,
                            restSecondi: restSeconds > 0 ? restSeconds : nil,
                            restTraEsercizi: transitionRest,
                            pesoKg: toDbWeight(sub.weightKg),
                            noteEsercizio: WorkoutSchemaAdapter.encodeNoteWithMeta(note: sub.instructionNote, meta: meta),
                            tipo: isDuration ? "ISOMETRIA" : "REPS",
                            reps: isDuration ? nil : max(0, sub.reps),
                            durataSecondi: isDuration ? max(0, sub.durationSeconds) : nil,
                            idSuperset: nil,
                            idPiramide: nil,
                            stepindexPiramide: nil,
                            idEmom: emom.idEmom,
                            stepindexEmom: subIdx + 1
                        )
                    )
                    orderCounter += 1
                }

            case .pyramid:
                let piramide: DbPiramideId =
                    try await client
                    .from("piramide")
                    .insert(EmptyInsert())
                    .select("id_piramide")
                    .single()
                    .execute()
                    .value

                let idEsercizio = try await dictionaryId(effectiveName)
                let steps = rawEx.pyramidSteps ?? []
                for (stepIdx, step) in steps.enumerated() {
                    var stepMeta: [String: Any] = [:]
                    if step.type == .cardio { stepMeta["exerciseType"] = "cardio" }
                    let timed = step.type.isDurationBased
                    if stepIdx == 0, let parentNote {
                        stepMeta["parentNote"] = parentNote
                    }
                    let stepRest = max(0, step.restSeconds)

                    rowsToInsert.append(
                        DbEsecuzioneInsert(
                            idScheda: schedaId,
                            idEsercizio: idEsercizio,
                            ordine: orderCounter,
                            setNum: 1,
                            restSecondi: stepRest > 0 ? stepRest : nil,
                            restTraEsercizi: transitionRest,
                            pesoKg: toDbWeight(step.weightKg),
                            noteEsercizio: WorkoutSchemaAdapter.encodeNoteWithMeta(note: step.instructionNote, meta: stepMeta),
                            tipo: timed ? "ISOMETRIA" : "REPS",
                            reps: timed ? nil : max(0, step.reps),
                            durataSecondi: timed ? max(0, step.durationSeconds) : nil,
                            idSuperset: nil,
                            idPiramide: piramide.idPiramide,
                            stepindexPiramide: stepIdx + 1,
                            idEmom: nil,
                            stepindexEmom: nil
                        )
                    )
                    orderCounter += 1
                }

            case .reps, .isometry, .cardio:
                let idEsercizio = try await dictionaryId(effectiveName)
                let isDuration = rawEx.type == .isometry || rawEx.type == .cardio
                let restSeconds = max(0, rawEx.restSeconds)

                var meta: [String: Any] = [:]
                if rawEx.type == .reps, let autoCount = rawEx.autoCountType, !autoCount.isEmpty {
                    meta["autoCountType"] = autoCount
                }
                if rawEx.type == .cardio {
                    meta["exerciseType"] = "cardio"
                }

                rowsToInsert.append(
                    DbEsecuzioneInsert(
                        idScheda: schedaId,
                        idEsercizio: idEsercizio,
                        ordine: orderCounter,
                        setNum: max(1, rawEx.sets),
                        restSecondi: restSeconds > 0 ? restSeconds : nil,
                        restTraEsercizi: transitionRest,
                        pesoKg: toDbWeight(rawEx.weightKg),
                        noteEsercizio: WorkoutSchemaAdapter.encodeNoteWithMeta(note: rawEx.instructionNote, meta: meta),
                        tipo: isDuration ? "ISOMETRIA" : "REPS",
                        reps: isDuration ? nil : max(0, rawEx.reps),
                        durataSecondi: isDuration ? max(0, rawEx.durationSeconds) : nil,
                        idSuperset: nil,
                        idPiramide: nil,
                        stepindexPiramide: nil,
                        idEmom: nil,
                        stepindexEmom: nil
                    )
                )
                orderCounter += 1
            }
        }

        guard !rowsToInsert.isEmpty else {
            throw AppDataError.invalidData("La scheda deve contenere almeno un esercizio valido.")
        }
        // L'indice univoco ux_esecuzioni_scheda_ordine consente di aggiornare
        // il blocco in un'unica richiesta prima di rimuovere l'eventuale coda.
        try await client.from("esecuzioni")
            .upsert(rowsToInsert, onConflict: "id_scheda,ordine")
            .execute()
        try await client.from("esecuzioni").delete()
            .eq("id_scheda", value: schedaId)
            .gt("ordine", value: rowsToInsert.count)
            .execute()

        // Cleanup best-effort dei container orfani precedenti
        if !oldSupersetIds.isEmpty {
            _ = try? await client.from("superset").delete().in("id_superset", values: Array(oldSupersetIds)).execute()
        }
        if !oldEmomIds.isEmpty {
            _ = try? await client.from("emom").delete().in("id_emom", values: Array(oldEmomIds)).execute()
        }
        if !oldPiramideIds.isEmpty {
            _ = try? await client.from("piramide").delete().in("id_piramide", values: Array(oldPiramideIds)).execute()
        }
    }

    // MARK: - Helper Interni

    private static func ensureExerciseDictionaryId(name: String) async throws -> Int {
        let client = try SupabaseManager.shared.requireClient()
        let normalized = normalizeExerciseName(name)

        let existing: [DbEsercizioLookup] =
            try await client
            .from("esercizi")
            .select("id_esercizio")
            .eq("nome", value: normalized)
            .order("id_esercizio", ascending: true)
            .limit(1)
            .execute()
            .value
        if let first = existing.first {
            return first.idEsercizio
        }

        do {
            let inserted: DbEsercizioLookup =
                try await client
                .from("esercizi")
                .insert(DbEsercizioInsert(nome: normalized))
                .select("id_esercizio")
                .single()
                .execute()
                .value
            return inserted.idEsercizio
        } catch {
            // Gestisce eventuale race condition tra client
            let afterRace: [DbEsercizioLookup] =
                try await client
                .from("esercizi")
                .select("id_esercizio")
                .eq("nome", value: normalized)
                .order("id_esercizio", ascending: true)
                .limit(1)
                .execute()
                .value
            if let first = afterRace.first {
                return first.idEsercizio
            }
            throw error
        }
    }

    private static func normalizeExerciseName(_ raw: String) -> String {
        var result = raw
        if let range = result.range(of: "@@@meta:") {
            result = String(result[..<range.lowerBound])
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func trimmedOptional(_ value: String?) -> String? {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func toDbWeight(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return (value * 100).rounded() / 100
    }
}
