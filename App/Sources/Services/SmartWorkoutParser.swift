import Foundation

struct SmartParseResult: Equatable, Sendable {
    var suggestedTitle: String?
    var exercises: [Exercise]
    var unparsedLines: [String]
}

/// Parser deterministico italiano/inglese per convertire testo libero o OCR in `[Exercise]`.
enum SmartWorkoutParser {
    static let exampleText = """
        Scheda Push - Petto e Spalle
        1. Panca Piana 4x8 80kg rec 90s (fermo al petto 2s)
        2. Panca Inclinata Manubri 12-10-8-6 24-28-30-32kg rec 90s
        3. Superset 4x rec 90s: Croci Manubri 12 14kg + Piegamenti MAX
        4. Plank 3x60s rec 45s
        5. EMOM 2 set x 6 round 60s: 10 Burpees + 12 Pushup
        6. Circuito 3 giri rec 90s: Squat 15 + Affondi 12 + Hollow Hold 30s
        """

    private static let cardioKeywords = [
        "corsa", "run", "running", "sprint", "bike", "cyclette", "vogatore", "rowing",
        "corda", "jump rope", "tapis", "treadmill", "camminata", "ellittica", "cardio", "hiit", "assault bike"
    ]

    static func parse(_ rawText: String) -> SmartParseResult {
        let rawLines = rawText
            .components(separatedBy: .newlines)
            .map { cleanLine($0) }
            .filter { !$0.isEmpty }

        guard !rawLines.isEmpty else {
            return SmartParseResult(suggestedTitle: nil, exercises: [], unparsedLines: [])
        }

        var suggestedTitle: String?
        var workingLines = rawLines

        // Se la prima riga non sembra un esercizio strutturato né un header gruppo, la usa come titolo scheda
        if let first = workingLines.first,
           looksLikeWorkoutTitle(first) {
            suggestedTitle = first
            workingLines.removeFirst()
        }

        var exercises: [Exercise] = []
        var unparsed: [String] = []

        var i = 0
        while i < workingLines.count {
            let line = workingLines[i]

            // 1. Gruppo A1/A2, B1/B2 consecutivo -> Superset
            if let (prefix, _) = parseAlphaGroupTag(line) {
                var groupLines: [String] = [stripAlphaGroupTag(line)]
                var j = i + 1
                while j < workingLines.count,
                      let (nextPrefix, _) = parseAlphaGroupTag(workingLines[j]),
                      nextPrefix == prefix {
                    groupLines.append(stripAlphaGroupTag(workingLines[j]))
                    j += 1
                }
                if groupLines.count >= 2, let ss = parseAlphaSuperset(groupLines) {
                    exercises.append(ss)
                    i = j
                    continue
                }
            }

            // 2. EMOM
            if isEmomHeader(line) {
                let (emom, consumed) = parseEmom(lines: workingLines, startIndex: i)
                if let emom {
                    exercises.append(emom)
                    i += consumed
                    continue
                }
            }

            // 3. Circuito
            if isCircuitHeader(line) {
                let (circuit, consumed) = parseCircuitOrSuperset(lines: workingLines, startIndex: i, category: .circuit)
                if let circuit {
                    exercises.append(circuit)
                    i += consumed
                    continue
                }
            }

            // 4. Superset
            if isSupersetHeader(line) {
                let (superset, consumed) = parseCircuitOrSuperset(lines: workingLines, startIndex: i, category: .superset)
                if let superset {
                    exercises.append(superset)
                    i += consumed
                    continue
                }
            }

            // 5. Piramidale
            if let pyramid = parsePyramid(line) {
                exercises.append(pyramid)
                i += 1
                continue
            }

            // 6. Esercizio singolo (Isometria / Cardio / Reps)
            if let single = parseSingleExercise(line) {
                exercises.append(single)
                i += 1
                continue
            }

            unparsed.append(line)
            i += 1
        }

        // Assegna indici ordinati sequenziali
        for idx in exercises.indices {
            exercises[idx].orderIndex = idx
        }

        return SmartParseResult(
            suggestedTitle: suggestedTitle,
            exercises: exercises,
            unparsedLines: unparsed
        )
    }

    // MARK: - Pulizia Riga & Titolo

    private static func cleanLine(_ raw: String) -> String {
        var line = raw
            .replacingOccurrences(of: "×", with: "x")
            .replacingOccurrences(of: "′", with: "'")
            .replacingOccurrences(of: "″", with: "\"")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Rimuove bullet iniziali (•, -, *, ·)
        while let first = line.first, ["•", "-", "*", "·"].contains(first) {
            line.removeFirst()
            line = line.trimmingCharacters(in: .whitespaces)
        }

        // Rimuove numerazione iniziale tipo "1. " o "12) " (ma non "A1.")
        line = stripLeadingRegex(pattern: #"^\d{1,2}[\.\)]\s+"#, from: line)
        return line.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func looksLikeWorkoutTitle(_ line: String) -> Bool {
        let lower = line.lowercased()
        if isEmomHeader(line) || isCircuitHeader(line) || isSupersetHeader(line) || parseAlphaGroupTag(line) != nil {
            return false
        }
        if lower.contains("piramid") || lower.contains("pyramid") {
            return false
        }
        if firstMatch(pattern: #"\d+\s*x\s*(\d+|max)"#, in: lower) != nil {
            return false
        }
        if firstMatch(pattern: #"\d+\s*[-/]\s*\d+\s*[-/]\s*\d+"#, in: lower) != nil {
            return false
        }
        if firstMatch(pattern: #"\d+\s*(min|sec|s\b|'|\"|kg)"#, in: lower) != nil {
            return false
        }
        return line.count >= 3 && line.count <= 60
    }

    // MARK: - Header Complex Types

    private static func isEmomHeader(_ line: String) -> Bool {
        firstMatch(pattern: #"^emom\b"#, in: line.lowercased()) != nil
    }

    private static func isCircuitHeader(_ line: String) -> Bool {
        firstMatch(pattern: #"^(circuito|circuit)\b"#, in: line.lowercased()) != nil
    }

    private static func isSupersetHeader(_ line: String) -> Bool {
        firstMatch(pattern: #"^(superset|super\s*set|ss)\b"#, in: line.lowercased()) != nil
    }

    // MARK: - EMOM

    private static func parseEmom(lines: [String], startIndex: Int) -> (Exercise?, Int) {
        let headerLine = lines[startIndex]
        let parts = headerLine.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let header = parts[0]
        let inlineBody = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""

        let lowerHeader = header.lowercased()

        // Separa rigorosamente set e round (MAI confonderli!)
        var sets = 1
        var rounds = 10
        var roundDuration = 60

        if let setMatch = firstCapture(pattern: #"(\d+)\s*set\b"#, in: lowerHeader), let v = Int(setMatch) {
            sets = max(1, v)
        }
        if let roundMatch = firstCapture(pattern: #"(\d+)\s*(round|rd|giri|giro)\b"#, in: lowerHeader), let v = Int(roundMatch) {
            rounds = max(1, v)
        } else if let minMatch = firstCapture(pattern: #"(\d+)\s*(min|'|m\b)"#, in: lowerHeader), let v = Int(minMatch) {
            rounds = max(1, v)
        } else if let bareMatch = firstCapture(pattern: #"^emom\s+(\d+)\b"#, in: lowerHeader), let v = Int(bareMatch) {
            rounds = max(1, v)
        }

        if let durMatch = firstCapture(pattern: #"(\d+)\s*(sec|s\b|\")"#, in: lowerHeader), let v = Int(durMatch) {
            roundDuration = max(10, v)
        }

        let rest = extractRestSeconds(from: header) ?? 60
        let cleanHeader = removeMetaTokens(from: header)
        let emomName = cleanHeader.isEmpty ? "EMOM" : cleanHeader

        var rawSubTokens: [String] = []
        var consumed = 1

        if !inlineBody.isEmpty {
            rawSubTokens = splitSubItems(inlineBody)
        } else {
            // Raccoglie eventuali righe successive brevi finché non si incontra un altro header
            var j = startIndex + 1
            while j < lines.count,
                  !isEmomHeader(lines[j]),
                  !isCircuitHeader(lines[j]),
                  !isSupersetHeader(lines[j]),
                  parseAlphaGroupTag(lines[j]) == nil,
                  firstMatch(pattern: #"\d+\s*x\s*\d+"#, in: lines[j].lowercased()) == nil,
                  rawSubTokens.count < 6 {
                rawSubTokens.append(lines[j])
                j += 1
                consumed += 1
                if j < lines.count && lines[j].lowercased().contains("rec ") {
                    break
                }
            }
        }

        let subExercises = rawSubTokens.compactMap { parseSubExercise($0) }
        guard !subExercises.isEmpty else {
            let ex = Exercise(
                type: .emom,
                name: emomName,
                sets: sets,
                reps: 0,
                durationSeconds: roundDuration,
                restSeconds: rest,
                emomRounds: rounds,
                emomRoundDuration: roundDuration,
                subExercises: []
            )
            return (ex, consumed)
        }

        let ex = Exercise(
            type: .emom,
            name: emomName,
            sets: sets,
            reps: subExercises.first?.reps ?? 0,
            durationSeconds: roundDuration,
            restSeconds: rest,
            emomRounds: rounds,
            emomRoundDuration: roundDuration,
            subExercises: subExercises
        )
        return (ex, consumed)
    }

    // MARK: - Superset & Circuito

    private static func parseCircuitOrSuperset(
        lines: [String],
        startIndex: Int,
        category: GroupCategory
    ) -> (Exercise?, Int) {
        let headerLine = lines[startIndex]
        let parts = headerLine.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let header = parts[0]
        let inlineBody = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""

        let lowerHeader = header.lowercased()
        var sets = 3
        if let m = firstCapture(pattern: #"(\d+)\s*(giri|giro|round|rd|set|x)\b"#, in: lowerHeader), let v = Int(m) {
            sets = max(1, v)
        } else if let m = firstCapture(pattern: #"(\d+)\s*x\b"#, in: lowerHeader), let v = Int(m) {
            sets = max(1, v)
        }

        let rest = extractRestSeconds(from: headerLine) ?? 90
        var rawSubTokens: [String] = []
        var consumed = 1

        if !inlineBody.isEmpty {
            rawSubTokens = splitSubItems(inlineBody)
        } else {
            var j = startIndex + 1
            while j < lines.count,
                  !isEmomHeader(lines[j]),
                  !isCircuitHeader(lines[j]),
                  !isSupersetHeader(lines[j]),
                  rawSubTokens.count < 8 {
                if firstMatch(pattern: #"\d+\s*x\s*\d+"#, in: lines[j].lowercased()) != nil && !rawSubTokens.isEmpty {
                    break
                }
                rawSubTokens.append(lines[j])
                j += 1
                consumed += 1
            }
        }

        let subs = rawSubTokens.compactMap { parseSubExercise($0) }
        guard !subs.isEmpty else { return (nil, 1) }

        let type: ExerciseType = category == .superset ? .superset : .circuit
        let defaultName = category == .superset ? "Superset" : "Circuito"
        let combinedName = subs.count <= 2 ? subs.map(\.name).joined(separator: " + ") : defaultName

        let ex = Exercise(
            type: type,
            name: combinedName,
            sets: sets,
            reps: 0,
            durationSeconds: 0,
            restSeconds: rest,
            groupCategory: category,
            trackingMode: category == .circuit ? .repsLoad : nil,
            subExercises: subs
        )
        return (ex, consumed)
    }

    private static func parseAlphaSuperset(_ groupLines: [String]) -> Exercise? {
        var detectedSets: Int?
        var detectedRest: Int?
        var subs: [SubExercise] = []

        for line in groupLines {
            if let rest = extractRestSeconds(from: line) {
                detectedRest = rest
            }
            if detectedSets == nil,
               let setCapture = firstCapture(pattern: #"(\d+)\s*x\s*(\d+|max)"#, in: line.lowercased()),
               let s = Int(setCapture) {
                detectedSets = max(1, s)
            }
            if let sub = parseSubExercise(line) {
                subs.append(sub)
            }
        }

        guard subs.count >= 2 else { return nil }
        return Exercise(
            type: .superset,
            name: subs.map(\.name).joined(separator: " + "),
            sets: detectedSets ?? 3,
            reps: 0,
            durationSeconds: 0,
            restSeconds: detectedRest ?? 90,
            groupCategory: .superset,
            subExercises: subs
        )
    }

    // MARK: - Piramidale

    private static func parsePyramid(_ rawLine: String) -> Exercise? {
        var line = rawLine
        let lower = line.lowercased()
        let isExplicitPyramid = lower.contains("piramid") || lower.contains("pyramid")

        guard let seqMatch = firstMatch(pattern: #"\b\d{1,3}(?:\s*[-/]\s*\d{1,3}){2,}\b"#, in: lower) else {
            return nil
        }

        // Evita falsi positivi quando la riga non ha almeno 3 step numerici
        let repNumbers = seqMatch
            .components(separatedBy: CharacterSet(charactersIn: "-/"))
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard repNumbers.count >= 3 else { return nil }

        // Esclude sequenze puramente di peso tipo "60-70-80kg" come sequenza reps
        if !isExplicitPyramid && repNumbers.allSatisfy({ $0 >= 30 }) {
            return nil
        }

        let rest = extractRestSeconds(from: line) ?? 90
        let note = extractParenNote(from: line)
        line = removeParenNote(from: line)
        line = removeRestToken(from: line)

        // Estrae sequenza pesi opzionale es. "60-70-80-85kg"
        var stepWeights: [Double?] = Array(repeating: nil, count: repNumbers.count)
        if let weightSeq = firstCapture(pattern: #"(\d+(?:[.,]\d+)?(?:\s*[-/]\s*\d+(?:[.,]\d+)?){2,})\s*kg\b"#, in: line.lowercased()) {
            let parsedWeights = weightSeq
                .components(separatedBy: CharacterSet(charactersIn: "-/"))
                .compactMap { parseDoubleIT($0) }
            for idx in 0..<min(repNumbers.count, parsedWeights.count) {
                stepWeights[idx] = parsedWeights[idx]
            }
            line = stripPattern(pattern: #"\d+(?:[.,]\d+)?(?:\s*[-/]\s*\d+(?:[.,]\d+)?){2,}\s*kg\b"#, from: line)
        } else if let singleWeight = extractWeightKg(from: line) {
            stepWeights = Array(repeating: singleWeight, count: repNumbers.count)
            line = removeWeightToken(from: line)
        }

        line = line
            .replacingOccurrences(of: seqMatch, with: " ")
            .replacingOccurrences(of: #"(?i)\b(piramidale|piramide|pyramid)\b"#, with: " ", options: .regularExpression)
        let name = cleanExerciseName(line)
        guard !name.isEmpty else { return nil }

        let steps = repNumbers.enumerated().map { idx, reps in
            PyramidStep(
                reps: max(0, reps),
                restSeconds: idx < repNumbers.count - 1 ? rest : 0,
                weightKg: stepWeights[idx]
            )
        }

        return Exercise(
            type: .pyramid,
            name: name,
            sets: steps.count,
            reps: 0,
            durationSeconds: 0,
            restSeconds: rest,
            weightKg: stepWeights.compactMap({ $0 }).max(),
            pyramidSteps: steps,
            instructionNote: note
        )
    }

    // MARK: - Esercizio Singolo (Reps / Isometria / Cardio)

    private static func parseSingleExercise(_ rawLine: String) -> Exercise? {
        var line = rawLine
        let rest = extractRestSeconds(from: line)
        let note = extractParenNote(from: line)
        line = removeParenNote(from: line)
        line = removeRestToken(from: line)

        let weight = extractWeightKg(from: line)
        line = removeWeightToken(from: line)

        let lower = line.lowercased()

        // 1. Pattern "4x1'30\"", "3x60s", "4x45\"" -> Isometria / Cardio
        if let match = firstGroups(pattern: #"(\d+)\s*x\s*(\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|m\b|'|\" ))"#, in: lower) {
            let sets = max(1, Int(match[0]) ?? 3)
            let dur = parseDurationSeconds(match[1]) ?? 30
            let namePart = stripPattern(pattern: #"\d+\s*x\s*(?:\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|m\b|\"))"#, from: line)
            let name = cleanExerciseName(namePart)
            guard !name.isEmpty else { return nil }
            let type: ExerciseType = isCardioName(name) ? .cardio : .isometry
            return Exercise(
                type: type,
                name: name,
                sets: sets,
                reps: 0,
                durationSeconds: dur,
                restSeconds: rest ?? 60,
                weightKg: weight,
                instructionNote: note
            )
        }

        // 2. Pattern "Plank 3xMAX", "Piegamenti 4x10", "Squat 4x10-12"
        if let match = firstGroups(pattern: #"(\d+)\s*x\s*(max|\d+(?:\s*-\s*\d+)?)"#, in: lower) {
            let sets = max(1, Int(match[0]) ?? 3)
            let targetToken = match[1].trimmingCharacters(in: .whitespaces)
            let namePart = stripPattern(pattern: #"\d+\s*x\s*(?:max|\d+(?:\s*-\s*\d+)?)"#, from: line)
            let name = cleanExerciseName(namePart)
            guard !name.isEmpty else { return nil }

            let isMax = targetToken == "max"
            let parsedReps: Int
            if isMax {
                parsedReps = 0
            } else if targetToken.contains("-") {
                parsedReps = targetToken.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.first ?? 10
            } else {
                parsedReps = Int(targetToken) ?? 10
            }

            let isIso = isIsometryName(name)
            if isMax && isIso {
                return Exercise(
                    type: .isometry,
                    name: name,
                    sets: sets,
                    reps: 0,
                    durationSeconds: 0,
                    restSeconds: rest ?? 60,
                    weightKg: weight,
                    instructionNote: note
                )
            }

            return Exercise(
                type: .reps,
                name: name,
                sets: sets,
                reps: parsedReps,
                durationSeconds: 0,
                restSeconds: rest ?? 60,
                weightKg: weight,
                instructionNote: note
            )
        }

        // 3. Pattern "4 serie da 10"
        if let match = firstGroups(pattern: #"(\d+)\s*serie\s*(?:da|x)?\s*(\d+|max)"#, in: lower) {
            let sets = max(1, Int(match[0]) ?? 3)
            let reps = match[1] == "max" ? 0 : (Int(match[1]) ?? 10)
            let namePart = stripPattern(pattern: #"\d+\s*serie\s*(?:da|x)?\s*(?:\d+|max)"#, from: line)
            let name = cleanExerciseName(namePart)
            guard !name.isEmpty else { return nil }
            return Exercise(
                type: .reps,
                name: name,
                sets: sets,
                reps: reps,
                durationSeconds: 0,
                restSeconds: rest ?? 60,
                weightKg: weight,
                instructionNote: note
            )
        }

        // 4. Durata singola senza "x": "Corsa 20 min", "Plank 90s", "Cyclette 15'"
        if let durMatch = firstMatch(pattern: #"\b(\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|'))\b"#, in: lower),
           let dur = parseDurationSeconds(durMatch) {
            let namePart = stripPattern(pattern: #"\b(?:\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|'))\b"#, from: line)
            let name = cleanExerciseName(namePart)
            guard !name.isEmpty else { return nil }
            let type: ExerciseType = isCardioName(name) ? .cardio : .isometry
            return Exercise(
                type: type,
                name: name,
                sets: 1,
                reps: 0,
                durationSeconds: dur,
                restSeconds: rest ?? 60,
                weightKg: weight,
                instructionNote: note
            )
        }

        // 5. Fallback "Esercizio MAX"
        if lower.hasSuffix(" max") {
            let name = cleanExerciseName(stripPattern(pattern: #"\bmax$"#, from: line))
            if !name.isEmpty {
                return Exercise(
                    type: isIsometryName(name) ? .isometry : .reps,
                    name: name,
                    sets: 3,
                    reps: 0,
                    durationSeconds: 0,
                    restSeconds: rest ?? 60,
                    weightKg: weight,
                    instructionNote: note
                )
            }
        }

        return nil
    }

    // MARK: - Sub-Esercizio

    private static func splitSubItems(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "+/;"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func parseSubExercise(_ raw: String) -> SubExercise? {
        var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }

        let weight = extractWeightKg(from: line)
        line = removeWeightToken(from: line)
        line = removeRestToken(from: line)
        let note = extractParenNote(from: line)
        line = removeParenNote(from: line)

        // Rimuove eventuale prefisso "4x" davanti al sub-esercizio in superset A1/A2
        line = stripLeadingRegex(pattern: #"^\d+\s*x\s*"#, from: line)

        let lower = line.lowercased()

        // Durata: "Plank 45s", "45s Plank", "Hollow Hold 1'00\""
        if let durToken = firstMatch(pattern: #"\b(\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|\"|'))\b"#, in: lower),
           let dur = parseDurationSeconds(durToken) {
            let namePart = stripPattern(pattern: #"\b(?:\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|\"|'))\b"#, from: line)
            let name = cleanExerciseName(namePart)
            guard !name.isEmpty else { return nil }
            let subType: SubExerciseType = isCardioName(name) ? .cardio : .isometry
            return SubExercise(
                name: name,
                type: subType,
                reps: 0,
                durationSeconds: dur,
                weightKg: weight,
                instructionNote: note
            )
        }

        // MAX: "Piegamenti MAX"
        if lower.contains("max") {
            let name = cleanExerciseName(stripPattern(pattern: #"\bmax\b"#, from: line))
            guard !name.isEmpty else { return nil }
            let subType: SubExerciseType = isIsometryName(name) ? .isometry : .reps
            return SubExercise(
                name: name,
                type: subType,
                reps: 0,
                durationSeconds: 0,
                weightKg: weight,
                instructionNote: note
            )
        }

        // Numero reps iniziale: "10 Burpees"
        if let leading = firstGroups(pattern: #"^(\d{1,3})\s+(.+)$"#, in: line),
           let reps = Int(leading[0]) {
            let name = cleanExerciseName(leading[1])
            guard !name.isEmpty else { return nil }
            return SubExercise(name: name, type: .reps, reps: reps, weightKg: weight, instructionNote: note)
        }

        // Numero reps finale: "Croci 12" o "Burpees x10"
        if let trailing = firstGroups(pattern: #"^(.+?)\s+x?(\d{1,3})$"#, in: line),
           let reps = Int(trailing[1]) {
            let name = cleanExerciseName(trailing[0])
            guard !name.isEmpty else { return nil }
            return SubExercise(name: name, type: .reps, reps: reps, weightKg: weight, instructionNote: note)
        }

        let name = cleanExerciseName(line)
        guard !name.isEmpty else { return nil }
        return SubExercise(name: name, type: .reps, reps: 10, weightKg: weight, instructionNote: note)
    }

    // MARK: - Estrattori Token (Peso / Recupero / Durata / Note)

    private static func extractWeightKg(from text: String) -> Double? {
        if let raw = firstCapture(pattern: #"(?:@\s*)?(\d+(?:[.,]\d+)?)\s*kg\b"#, in: text.lowercased()) {
            return parseDoubleIT(raw)
        }
        if let raw = firstCapture(pattern: #"@\s*(\d+(?:[.,]\d+)?)\b"#, in: text.lowercased()) {
            return parseDoubleIT(raw)
        }
        return nil
    }

    private static func removeWeightToken(from text: String) -> String {
        var s = stripPattern(pattern: #"(?:@\s*)?\d+(?:[.,]\d+)?\s*kg\b"#, from: text)
        s = stripPattern(pattern: #"@\s*\d+(?:[.,]\d+)?\b"#, from: s)
        return s
    }

    private static func extractRestSeconds(from text: String) -> Int? {
        let lower = text.lowercased()
        if let raw = firstCapture(pattern: #"(?:rec\.?|rest|pausa|recupero)\s*(\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|m\b|'|\" ))"#, in: lower) {
            return parseDurationSeconds(raw)
        }
        if let raw = firstCapture(pattern: #"(?:rec\.?|rest|pausa|recupero)\s*(\d{1,3})\b"#, in: lower), let v = Int(raw) {
            return v <= 10 ? v * 60 : v
        }
        if let raw = firstCapture(pattern: #"\((\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s|min|'))\)"#, in: lower) {
            return parseDurationSeconds(raw)
        }
        return nil
    }

    private static func removeRestToken(from text: String) -> String {
        var s = stripPattern(pattern: #"(?:rec\.?|rest|pausa|recupero)\s*(?:\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|m\b|'|\" )|\d{1,3}\b)"#, from: text)
        s = stripPattern(pattern: #"\(\s*(?:\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s|min|'))\s*\)"#, from: s)
        return s
    }

    private static func parseDurationSeconds(_ rawToken: String) -> Int? {
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // Formato "1'30\"" o "2'"
        if token.contains("'") {
            let comps = token
                .replacingOccurrences(of: "\"", with: "")
                .components(separatedBy: "'")
            guard let mins = Int(comps[0].trimmingCharacters(in: .whitespaces)) else { return nil }
            let secs = comps.count > 1 ? (Int(comps[1].trimmingCharacters(in: .whitespaces)) ?? 0) : 0
            return max(0, mins * 60 + secs)
        }

        if let numStr = firstCapture(pattern: #"(\d+)"#, in: token), let num = Int(numStr) {
            if token.contains("min") || (token.hasSuffix("m") && !token.hasSuffix("ms")) {
                return max(0, num * 60)
            }
            return max(0, num)
        }
        return nil
    }

    private static func extractParenNote(from text: String) -> String? {
        guard let raw = firstCapture(pattern: #"\(([^)]+)\)"#, in: text) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Ignora parentesi che contengono solo tempo/recupero
        if firstMatch(pattern: #"^\d{1,2}'\d{0,2}\"?$|^\d+\s*(sec|s|min|'|\"|kg)$"#, in: trimmed.lowercased()) != nil {
            return nil
        }
        return trimmed
    }

    private static func removeParenNote(from text: String) -> String {
        stripPattern(pattern: #"\([^)]*\)"#, from: text)
    }

    private static func removeMetaTokens(from text: String) -> String {
        var s = removeRestToken(from: text)
        s = removeParenNote(from: s)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanExerciseName(_ raw: String) -> String {
        var s = raw
            .replacingOccurrences(of: ":", with: " ")
            .replacingOccurrences(of: "|", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("-") || s.hasSuffix(",") || s.hasSuffix(".") {
            s.removeLast()
            s = s.trimmingCharacters(in: .whitespaces)
        }
        return s
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func parseDoubleIT(_ raw: String) -> Double? {
        let normalized = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    private static func isCardioName(_ name: String) -> Bool {
        let lower = name.lowercased()
        return cardioKeywords.contains { lower.contains($0) }
    }

    private static func isIsometryName(_ name: String) -> Bool {
        let lower = name.lowercased()
        let keys = ["plank", "hold", "wall sit", "isometr", "hollow", "l-sit", "dead hang", "sedia", "ponte"]
        return keys.contains { lower.contains($0) }
    }

    // MARK: - Alpha Group Tag (A1, A2, B1, B2)

    private static func parseAlphaGroupTag(_ line: String) -> (String, Int)? {
        guard let groups = firstGroups(pattern: #"^([A-Za-z])(\d)[\.\)\-\s]"#, in: line),
              let index = Int(groups[1]) else {
            return nil
        }
        return (groups[0].uppercased(), index)
    }

    private static func stripAlphaGroupTag(_ line: String) -> String {
        stripLeadingRegex(pattern: #"^[A-Za-z]\d[\.\)\-\s]+\s*"#, from: line)
    }

    // MARK: - Regex Helpers

    private static func firstMatch(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let swiftRange = Range(match.range, in: text) else { return nil }
        return String(text[swiftRange])
    }

    private static func firstCapture(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let swiftRange = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[swiftRange])
    }

    private static func firstGroups(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1 else { return nil }
        var result: [String] = []
        for idx in 1..<match.numberOfRanges {
            if let r = Range(match.range(at: idx), in: text) {
                result.append(String(text[r]))
            }
        }
        return result
    }

    private static func stripPattern(pattern: String, from text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
    }

    private static func stripLeadingRegex(pattern: String, from text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
    }
}
