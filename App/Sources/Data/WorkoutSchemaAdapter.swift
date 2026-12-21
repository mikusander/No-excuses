import Foundation

/// Adattatore 100% compatibile con lo schema Postgres Supabase e il formato `@@@meta:` di `workoutSchemaAdapter.ts`.
enum WorkoutSchemaAdapter {
    static let schedaFullSelectQuery = """
        id_scheda,
        nome,
        data_creazione,
        esecuzioni (
          id_esecuzione,
          ordine,
          set_num,
          rest_secondi,
          rest_tra_esercizi,
          peso_kg,
          note_esercizio,
          tipo,
          reps,
          durata_secondi,
          id_superset,
          id_piramide,
          stepindex_piramide,
          id_emom,
          stepindex_emom,
          superset ( round_totali ),
          emom ( round_totali, durata_round_secondi ),
          esercizi ( nome )
        )
        """

    // MARK: - DTO PostgREST

    struct DbSchedaRow: Decodable, Sendable {
        let idScheda: Int
        let nome: String
        let dataCreazione: String
        let esecuzioni: [DbEsecuzioneRow]?

        enum CodingKeys: String, CodingKey {
            case idScheda = "id_scheda"
            case nome
            case dataCreazione = "data_creazione"
            case esecuzioni
        }
    }

    struct DbSupersetRef: Decodable, Sendable {
        let roundTotali: Int?

        enum CodingKeys: String, CodingKey {
            case roundTotali = "round_totali"
        }
    }

    struct DbEmomRef: Decodable, Sendable {
        let roundTotali: Int?
        let durataRoundSecondi: Int?

        enum CodingKeys: String, CodingKey {
            case roundTotali = "round_totali"
            case durataRoundSecondi = "durata_round_secondi"
        }
    }

    struct DbEsercizioRef: Decodable, Sendable {
        let nome: String?
    }

    /// Gestisce relazioni embedded PostgREST sia come oggetto singolo sia come array di 1 elemento.
    struct SingleOrArray<T: Decodable & Sendable>: Decodable, Sendable {
        let value: T?

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                self.value = nil
                return
            }
            if let single = try? container.decode(T.self) {
                self.value = single
                return
            }
            if let array = try? container.decode([T].self) {
                self.value = array.first
                return
            }
            self.value = nil
        }
    }

    struct DbEsecuzioneRow: Decodable, Sendable {
        let idEsecuzione: Int
        let ordine: Int?
        let setNum: Int?
        let restSecondi: Int?
        let restTraEsercizi: Int?
        let pesoKg: Double?
        let noteEsercizio: String?
        let tipo: String?
        let reps: Int?
        let durataSecondi: Int?
        let idSuperset: Int?
        let idPiramide: Int?
        let stepindexPiramide: Int?
        let idEmom: Int?
        let stepindexEmom: Int?
        let superset: SingleOrArray<DbSupersetRef>?
        let emom: SingleOrArray<DbEmomRef>?
        let esercizi: SingleOrArray<DbEsercizioRef>?

        enum CodingKeys: String, CodingKey {
            case idEsecuzione = "id_esecuzione"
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
            case superset
            case emom
            case esercizi
        }
    }

    // MARK: - Metadati @@@meta:

    static func extractNoteMeta(_ rawNote: String?) -> (note: String?, meta: [String: Any]?) {
        let trimmed = (rawNote ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let range = trimmed.range(of: "@@@meta:") else {
            return (trimmed.isEmpty ? nil : trimmed, nil)
        }
        let notePart = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let metaPart = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        var parsedMeta: [String: Any]?
        if let data = metaPart.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            parsedMeta = json
        }
        return (notePart.isEmpty ? nil : notePart, parsedMeta)
    }

    static func encodeNoteWithMeta(note: String?, meta: [String: Any]) -> String? {
        var cleanNote = (note ?? "")
        if let range = cleanNote.range(of: "@@@meta:") {
            cleanNote = String(cleanNote[..<range.lowerBound])
        }
        cleanNote = cleanNote.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !meta.isEmpty,
            let jsonData = try? JSONSerialization.data(withJSONObject: meta, options: [.sortedKeys]),
            let jsonString = String(data: jsonData, encoding: .utf8)
        else {
            return cleanNote.isEmpty ? nil : cleanNote
        }

        let suffix = "@@@meta:\(jsonString)"
        return cleanNote.isEmpty ? suffix : "\(cleanNote) \(suffix)"
    }

    private static func stripStorageMeta(_ name: String) -> String {
        if let range = name.range(of: "@@@meta:") {
            return String(name[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func roundWeight(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return (value * 100).rounded() / 100
    }

    // MARK: - Conversione Scheda & Righe

    static func toScheda(from row: DbSchedaRow) -> Scheda {
        let exercises = parseDbExerciseRows(row.esecuzioni ?? [])
        return Scheda(
            idScheda: row.idScheda,
            nome: row.nome,
            dataCreazione: row.dataCreazione,
            exercises: exercises
        )
    }

    private struct GroupBuilder {
        var exercise: Exercise
        var order: Int
        var zeroRest: Bool = false
        var subs: [(idx: Int, item: SubExercise)] = []
        var steps: [(idx: Int, item: PyramidStep)] = []
    }

    static func parseDbExerciseRows(_ rows: [DbEsecuzioneRow]) -> [Exercise] {
        let ordered = rows.sorted { ($0.ordine ?? 1) < ($1.ordine ?? 1) }
        var grouped: [String: GroupBuilder] = [:]
        var output: [Exercise] = []

        for (idx, row) in ordered.enumerated() {
            let dictNameRaw = row.esercizi?.value?.nome ?? ""
            let dictName = stripStorageMeta(dictNameRaw)
            let orderIndex = max(0, (row.ordine ?? 1) - 1)
            let sets = max(1, row.setNum ?? 1)
            let restSeconds = max(0, row.restSecondi ?? 0)
            let transitionRestSeconds = max(0, row.restTraEsercizi ?? 0)
            let (cleanNote, meta) = extractNoteMeta(row.noteEsercizio)

            let tipoUpper = (row.tipo ?? "").uppercased()
            let metaExerciseType = (meta?["exerciseType"] as? String)?.lowercased()
            let isExplicitCardio = tipoUpper == "CARDIO" || metaExerciseType == "cardio"
            let isExplicitIso = tipoUpper == "ISOMETRIA"
            let rowSubType: SubExerciseType = isExplicitCardio ? .cardio : (isExplicitIso ? .isometry : .reps)
            let rowExerciseType: ExerciseType = isExplicitCardio ? .cardio : (isExplicitIso ? .isometry : .reps)

            let metaBlockName = (meta?["blockName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let metaParentNote = (meta?["parentNote"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

            // 1. SUPERSET / CIRCUITO
            if let supersetId = row.idSuperset {
                let key = "superset:\(supersetId)"
                let supersetSets = max(1, row.superset?.value?.roundTotali ?? sets)
                let isCircuit = ((meta?["groupCategory"] as? String)?.lowercased() == "circuit")

                if grouped[key] == nil {
                    let blockType: ExerciseType = isCircuit ? .circuit : .superset
                    let defaultName = isCircuit ? "Circuito" : "Superset"
                    let blockName = metaBlockName.flatMap { $0.isEmpty ? nil : $0 } ?? defaultName
                    let ex = Exercise(
                        id: key,
                        type: blockType,
                        name: blockName,
                        sets: supersetSets,
                        reps: 0,
                        durationSeconds: 0,
                        restSeconds: restSeconds,
                        transitionRestSeconds: transitionRestSeconds,
                        weightKg: roundWeight(row.pesoKg),
                        orderIndex: orderIndex,
                        groupCategory: isCircuit ? .circuit : .superset,
                        trackingMode: isCircuit ? .stopwatch : .repsLoad,
                        subExercises: [],
                        instructionNote: (metaParentNote?.isEmpty == false) ? metaParentNote : nil
                    )
                    grouped[key] = GroupBuilder(
                        exercise: ex,
                        order: orderIndex,
                        zeroRest: (meta?["zeroRest"] as? Bool) == true
                    )
                }

                if var group = grouped[key] {
                    if let rt = row.superset?.value?.roundTotali, rt > 0 {
                        group.exercise.sets = max(group.exercise.sets, rt)
                    }
                    if (meta?["zeroRest"] as? Bool) == true {
                        group.zeroRest = true
                    }
                    if let metaBlockName, !metaBlockName.isEmpty {
                        group.exercise.name = metaBlockName
                    }
                    if let metaParentNote, !metaParentNote.isEmpty {
                        group.exercise.instructionNote = metaParentNote
                    }
                    if isCircuit {
                        group.exercise.type = .circuit
                        group.exercise.groupCategory = .circuit
                        group.exercise.trackingMode = .stopwatch
                        if group.exercise.name == "Superset" {
                            group.exercise.name = "Circuito"
                        }
                    }
                    group.order = min(group.order, orderIndex)
                    group.exercise.orderIndex = group.order
                    group.exercise.transitionRestSeconds = max(group.exercise.transitionRestSeconds, transitionRestSeconds)
                    if restSeconds > 0 {
                        group.exercise.restSeconds = max(group.exercise.restSeconds, restSeconds)
                    }

                    let sub = SubExercise(
                        id: "sub-\(row.idEsecuzione)",
                        name: dictName,
                        type: rowSubType,
                        reps: rowSubType == .reps ? max(0, row.reps ?? 0) : 0,
                        durationSeconds: rowSubType.isDurationBased ? max(0, row.durataSecondi ?? 0) : 0,
                        weightKg: roundWeight(row.pesoKg),
                        instructionNote: cleanNote
                    )
                    group.subs.append((idx: idx, item: sub))
                    grouped[key] = group
                }
                continue
            }

            // 2. EMOM (set_num e round_totali separati!)
            if let emomId = row.idEmom {
                let key = "emom:\(emomId)"
                let totalRounds = max(1, row.emom?.value?.roundTotali ?? 1)
                let roundDuration = max(1, row.emom?.value?.durataRoundSecondi ?? 60)

                if grouped[key] == nil {
                    let blockName = metaBlockName.flatMap { $0.isEmpty ? nil : $0 } ?? "EMOM"
                    let ex = Exercise(
                        id: key,
                        type: .emom,
                        name: blockName,
                        sets: sets,
                        reps: 0,
                        durationSeconds: roundDuration,
                        restSeconds: restSeconds,
                        transitionRestSeconds: transitionRestSeconds,
                        weightKg: roundWeight(row.pesoKg),
                        orderIndex: orderIndex,
                        emomRounds: totalRounds,
                        emomRoundDuration: roundDuration,
                        subExercises: [],
                        instructionNote: (metaParentNote?.isEmpty == false) ? metaParentNote : nil
                    )
                    grouped[key] = GroupBuilder(exercise: ex, order: orderIndex)
                }

                if var group = grouped[key] {
                    if let rt = row.emom?.value?.roundTotali, rt > 0 {
                        group.exercise.emomRounds = max(group.exercise.emomRounds ?? 1, rt)
                    }
                    if let rd = row.emom?.value?.durataRoundSecondi, rd > 0 {
                        group.exercise.emomRoundDuration = max(group.exercise.emomRoundDuration ?? 60, rd)
                        group.exercise.durationSeconds = group.exercise.emomRoundDuration ?? 60
                    }
                    if let metaBlockName, !metaBlockName.isEmpty {
                        group.exercise.name = metaBlockName
                    }
                    if let metaParentNote, !metaParentNote.isEmpty {
                        group.exercise.instructionNote = metaParentNote
                    }
                    if restSeconds > 0 {
                        group.exercise.restSeconds = max(group.exercise.restSeconds, restSeconds)
                    }
                    group.order = min(group.order, orderIndex)
                    group.exercise.orderIndex = group.order
                    group.exercise.transitionRestSeconds = max(group.exercise.transitionRestSeconds, transitionRestSeconds)

                    let stepIndex = max(0, row.stepindexEmom ?? (idx + 1))
                    let sub = SubExercise(
                        id: "emom-sub-\(row.idEsecuzione)",
                        name: dictName,
                        type: rowSubType,
                        reps: rowSubType == .reps ? max(0, row.reps ?? 0) : 0,
                        durationSeconds: rowSubType.isDurationBased ? max(0, row.durataSecondi ?? 0) : 0,
                        weightKg: roundWeight(row.pesoKg),
                        instructionNote: cleanNote
                    )
                    group.subs.append((idx: stepIndex, item: sub))
                    grouped[key] = group
                }
                continue
            }

            // 3. PIRAMIDE
            if let piramideId = row.idPiramide {
                let key = "pyramid:\(piramideId)"

                if grouped[key] == nil {
                    let ex = Exercise(
                        id: key,
                        type: .pyramid,
                        name: dictName.isEmpty ? "Piramidale" : dictName,
                        sets: 1,
                        reps: 0,
                        durationSeconds: 0,
                        restSeconds: 0,
                        transitionRestSeconds: transitionRestSeconds,
                        weightKg: roundWeight(row.pesoKg),
                        orderIndex: orderIndex,
                        pyramidSteps: [],
                        instructionNote: (metaParentNote?.isEmpty == false) ? metaParentNote : nil
                    )
                    grouped[key] = GroupBuilder(exercise: ex, order: orderIndex)
                }

                if var group = grouped[key] {
                    group.order = min(group.order, orderIndex)
                    group.exercise.orderIndex = group.order
                    group.exercise.transitionRestSeconds = max(group.exercise.transitionRestSeconds, transitionRestSeconds)
                    if let metaParentNote, !metaParentNote.isEmpty {
                        group.exercise.instructionNote = metaParentNote
                    }
                    if group.exercise.name.isEmpty && !dictName.isEmpty {
                        group.exercise.name = dictName
                    }
                    let stepIdx = max(0, row.stepindexPiramide ?? (group.steps.count + 1))
                    let step = PyramidStep(
                        id: "pyr-step-\(row.idEsecuzione)",
                        type: rowSubType,
                        reps: max(0, row.reps ?? 0),
                        durationSeconds: max(0, row.durataSecondi ?? 0),
                        restSeconds: max(0, row.restSecondi ?? 0),
                        weightKg: roundWeight(row.pesoKg),
                        instructionNote: cleanNote
                    )
                    group.steps.append((idx: stepIdx, item: step))
                    grouped[key] = group
                }
                continue
            }

            // 4. ESERCIZIO SEMPLICE (reps / isometry / cardio)
            let autoCount = meta?["autoCountType"] as? String
            output.append(
                Exercise(
                    id: "exercise:\(row.idEsecuzione)",
                    type: rowExerciseType,
                    name: dictName,
                    sets: sets,
                    reps: rowExerciseType == .reps ? max(0, row.reps ?? 0) : 0,
                    durationSeconds: rowExerciseType != .reps ? max(0, row.durataSecondi ?? 0) : 0,
                    restSeconds: restSeconds,
                    transitionRestSeconds: transitionRestSeconds,
                    weightKg: roundWeight(row.pesoKg),
                    orderIndex: orderIndex,
                    instructionNote: cleanNote,
                    autoCountType: autoCount
                )
            )
        }

        for (_, var group) in grouped {
            if group.exercise.type == .circuit && !group.zeroRest && group.exercise.restSeconds <= 0 {
                group.exercise.restSeconds = 60
            }
            if !group.subs.isEmpty {
                group.exercise.subExercises = group.subs.sorted { $0.idx < $1.idx }.map(\.item)
            }
            if !group.steps.isEmpty {
                group.exercise.pyramidSteps = group.steps.sorted { $0.idx < $1.idx }.map(\.item)
            }
            output.append(group.exercise)
        }

        return output.sorted { $0.orderIndex < $1.orderIndex }
    }
}
