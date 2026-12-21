import Foundation

struct SmartParseResult: Equatable, Sendable {
    var suggestedTitle: String?
    var exercises: [Exercise]
    var unparsedLines: [String]
    var sources: [String: String] = [:]

    func selected(excluding ids: Set<String>) -> [Exercise] {
        exercises.filter { !ids.contains($0.id) }
    }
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

    static let cardioKeywords = [
        "corsa", "run", "running", "sprint", "bike", "cyclette", "vogatore", "rowing",
        "corda", "jump rope", "tapis", "treadmill", "camminata", "ellittica", "cardio", "hiit", "assault bike",
    ]

    static func parse(_ rawText: String, corrections: [String: Exercise] = [:]) -> SmartParseResult {
        let rawLines =
            rawText
            .components(separatedBy: .newlines)
            .map { cleanLine($0) }
            .filter { !$0.isEmpty }

        guard !rawLines.isEmpty else {
            return SmartParseResult(suggestedTitle: nil, exercises: [], unparsedLines: [])
        }

        var suggestedTitle: String?
        // Evita overflow nelle conversioni minuti/secondi anche con OCR corrotto.
        var unparsed: [String] = []
        var workingLines = rawLines.filter { line in
            guard line.range(of: #"\d{8,}"#, options: .regularExpression) == nil else {
                unparsed.append(line)
                return false
            }
            return true
        }

        // Se la prima riga non sembra un esercizio strutturato né un header gruppo, la usa come titolo scheda
        if let first = workingLines.first,
            looksLikeWorkoutTitle(first)
        {
            suggestedTitle = first
            workingLines.removeFirst()
        }

        var exercises: [Exercise] = []

        var sources: [String: String] = [:]
        var i = 0
        while i < workingLines.count {
            let start = i
            let count = exercises.count
            defer {
                if exercises.count > count {
                    let key = workingLines[start..<i].joined(separator: "\n").lowercased()
                    let id = exercises[count].id
                    sources[id] = key
                    if var corrected = corrections[key] {
                        corrected.id = id
                        corrected.autoCountType = nil
                        exercises[count] = corrected
                    }
                }
            }
            let line = workingLines[i]

            // 1. Gruppo A1/A2, B1/B2 consecutivo -> Superset
            if let (prefix, _) = parseAlphaGroupTag(line) {
                var groupLines: [String] = [stripAlphaGroupTag(line)]
                var j = i + 1
                while j < workingLines.count,
                    let (nextPrefix, _) = parseAlphaGroupTag(workingLines[j]),
                    nextPrefix == prefix
                {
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

        exercises.removeAll { exercise in
            guard !WorkoutLimits.validForImport(exercise) else { return false }
            unparsed.append("\(exercise.name) — parametri oltre i limiti dell’editor")
            return true
        }

        // Assegna indici ordinati sequenziali
        for idx in exercises.indices {
            exercises[idx].orderIndex = idx
        }

        return SmartParseResult(
            suggestedTitle: suggestedTitle,
            exercises: exercises,
            unparsedLines: unparsed, sources: sources
        )
    }

    // MARK: - Pulizia Riga & Titolo

    private static func cleanLine(_ raw: String) -> String {
        var line =
            raw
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
                rawSubTokens.count < 6
            {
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
                rawSubTokens.count < 8
            {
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
                let s = Int(setCapture)
            {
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
        let repNumbers =
            seqMatch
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
            let parsedWeights =
                weightSeq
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

        line =
            line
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
            let dur = parseDurationSeconds(durMatch)
        {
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
            let dur = parseDurationSeconds(durToken)
        {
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
            let reps = Int(leading[0])
        {
            let name = cleanExerciseName(leading[1])
            guard !name.isEmpty else { return nil }
            return SubExercise(name: name, type: .reps, reps: reps, weightKg: weight, instructionNote: note)
        }

        // Numero reps finale: "Croci 12" o "Burpees x10"
        if let trailing = firstGroups(pattern: #"^(.+?)\s+x?(\d{1,3})$"#, in: line),
            let reps = Int(trailing[1])
        {
            let name = cleanExerciseName(trailing[0])
            guard !name.isEmpty else { return nil }
            return SubExercise(name: name, type: .reps, reps: reps, weightKg: weight, instructionNote: note)
        }

        let name = cleanExerciseName(line)
        guard !name.isEmpty else { return nil }
        return SubExercise(name: name, type: .reps, reps: 10, weightKg: weight, instructionNote: note)
    }

}
