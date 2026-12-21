import Foundation

/// Parser e builder per le note `note_workout` compatibile al 100% con la web app.
/// Formati supportati (anche multiriga):
/// - `[Scheda] <testo>` / `[Generale] <testo>` / testo senza tag → nota generale
/// - `[<N>. <Nome Esercizio>] <testo>` → nota associata all'esercizio N (1-based)
enum WorkoutNoteParser {
    static func parse(notes: [WorkoutRunNote], exercises: [Exercise]) -> ParsedWorkoutNotes {
        var generalParts: [String] = []
        var exerciseParts: [Int: [String]] = [:]

        let normalizedExerciseNames = exercises.map { normalizeName($0.name) }

        for note in notes {
            let trimmed = note.testo.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            guard trimmed.hasPrefix("["),
                let closingBracket = trimmed.firstIndex(of: "]")
            else {
                generalParts.append(trimmed)
                continue
            }

            let tagStart = trimmed.index(after: trimmed.startIndex)
            let tag = String(trimmed[tagStart..<closingBracket]).trimmingCharacters(in: .whitespacesAndNewlines)
            let bodyStart = trimmed.index(after: closingBracket)
            let body = String(trimmed[bodyStart...]).trimmingCharacters(in: .whitespacesAndNewlines)

            guard !body.isEmpty else { continue }

            let lowerTag = tag.lowercased()
            if lowerTag == "scheda" || lowerTag == "generale" {
                generalParts.append(body)
                continue
            }

            if let parsed = parseIndexedTag(tag) {
                let zeroBasedIndex = parsed.oneBasedIndex - 1
                if exercises.indices.contains(zeroBasedIndex) {
                    exerciseParts[zeroBasedIndex, default: []].append(body)
                } else {
                    let normalizedTagName = normalizeName(parsed.exerciseName)
                    if !normalizedTagName.isEmpty,
                        let matchIdx = normalizedExerciseNames.firstIndex(where: { $0 == normalizedTagName })
                    {
                        exerciseParts[matchIdx, default: []].append(body)
                    } else if zeroBasedIndex >= 0 {
                        exerciseParts[zeroBasedIndex, default: []].append(body)
                    } else {
                        generalParts.append(trimmed)
                    }
                }
                continue
            }

            // Fallback: tag non riconosciuto → cerca match per nome esercizio esatto o tratta come generale
            let normalizedTag = normalizeName(tag)
            if !normalizedTag.isEmpty,
                let matchIdx = normalizedExerciseNames.firstIndex(where: { $0 == normalizedTag })
            {
                exerciseParts[matchIdx, default: []].append(body)
            } else {
                generalParts.append(trimmed)
            }
        }

        let mergedGeneral = generalParts.joined(separator: "\n")
        var mergedExercises: [Int: String] = [:]
        for (idx, parts) in exerciseParts {
            mergedExercises[idx] = parts.joined(separator: "\n")
        }

        return ParsedWorkoutNotes(
            generalNote: mergedGeneral,
            exerciseNotesByIndex: mergedExercises
        )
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

    static func normalizeName(_ raw: String) -> String {
        let folded =
            raw
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT"))
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return
            folded
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func parseIndexedTag(_ tag: String) -> (oneBasedIndex: Int, exerciseName: String)? {
        guard let dotIndex = tag.firstIndex(of: ".") else { return nil }
        let numberPart = String(tag[..<dotIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let oneBased = Int(numberPart), oneBased > 0 else { return nil }
        let nameStart = tag.index(after: dotIndex)
        let namePart = String(tag[nameStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (oneBasedIndex: oneBased, exerciseName: namePart)
    }
}

extension WorkoutRunDetail {
    var parsedNotes: ParsedWorkoutNotes {
        WorkoutNoteParser.parse(notes: notes, exercises: exercisesSnapshot)
    }
}
