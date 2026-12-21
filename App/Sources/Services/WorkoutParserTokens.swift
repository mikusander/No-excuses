import Foundation

extension SmartWorkoutParser {
    // MARK: - Estrattori Token (Peso / Recupero / Durata / Note)

    static func extractWeightKg(from text: String) -> Double? {
        if let raw = firstCapture(pattern: #"(?:@\s*)?(\d+(?:[.,]\d+)?)\s*kg\b"#, in: text.lowercased()) {
            return parseDoubleIT(raw)
        }
        if let raw = firstCapture(pattern: #"@\s*(\d+(?:[.,]\d+)?)\b"#, in: text.lowercased()) {
            return parseDoubleIT(raw)
        }
        return nil
    }

    static func removeWeightToken(from text: String) -> String {
        var s = stripPattern(pattern: #"(?:@\s*)?\d+(?:[.,]\d+)?\s*kg\b"#, from: text)
        s = stripPattern(pattern: #"@\s*\d+(?:[.,]\d+)?\b"#, from: s)
        return s
    }

    static func extractRestSeconds(from text: String) -> Int? {
        let lower = text.lowercased()
        if let raw = firstCapture(
            pattern: #"(?:rec\.?|rest|pausa|recupero)\s*(\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|m\b|'|\" ))"#, in: lower)
        {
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

    static func removeRestToken(from text: String) -> String {
        var s = stripPattern(
            pattern: #"(?:rec\.?|rest|pausa|recupero)\s*(?:\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s\b|min|m\b|'|\" )|\d{1,3}\b)"#, from: text)
        s = stripPattern(pattern: #"\(\s*(?:\d{1,2}'\d{0,2}\"?|\d+\s*(?:sec|s|min|'))\s*\)"#, from: s)
        return s
    }

    static func parseDurationSeconds(_ rawToken: String) -> Int? {
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // Formato "1'30\"" o "2'"
        if token.contains("'") {
            let comps =
                token
                .replacingOccurrences(of: "\"", with: "")
                .components(separatedBy: "'")
            guard let mins = Int(comps[0].trimmingCharacters(in: .whitespaces)) else { return nil }
            let secs = comps.count > 1 ? (Int(comps[1].trimmingCharacters(in: .whitespaces)) ?? 0) : 0
            guard (0...Int.max / 60 - 1).contains(mins), (0...59).contains(secs) else { return nil }
            return mins * 60 + secs
        }

        if let numStr = firstCapture(pattern: #"(\d+)"#, in: token), let num = Int(numStr) {
            if token.contains("min") || (token.hasSuffix("m") && !token.hasSuffix("ms")) {
                guard num <= Int.max / 60 else { return nil }
                return num * 60
            }
            return max(0, num)
        }
        return nil
    }

    static func extractParenNote(from text: String) -> String? {
        guard let raw = firstCapture(pattern: #"\(([^)]+)\)"#, in: text) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Ignora parentesi che contengono solo tempo/recupero
        if firstMatch(pattern: #"^\d{1,2}'\d{0,2}\"?$|^\d+\s*(sec|s|min|'|\"|kg)$"#, in: trimmed.lowercased()) != nil {
            return nil
        }
        return trimmed
    }

    static func removeParenNote(from text: String) -> String {
        stripPattern(pattern: #"\([^)]*\)"#, from: text)
    }

    static func removeMetaTokens(from text: String) -> String {
        var s = removeRestToken(from: text)
        s = removeParenNote(from: s)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func cleanExerciseName(_ raw: String) -> String {
        var s =
            raw
            .replacingOccurrences(of: ":", with: " ")
            .replacingOccurrences(of: "|", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("-") || s.hasSuffix(",") || s.hasSuffix(".") {
            s.removeLast()
            s = s.trimmingCharacters(in: .whitespaces)
        }
        return
            s
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func parseDoubleIT(_ raw: String) -> Double? {
        let normalized = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    static func isCardioName(_ name: String) -> Bool {
        let lower = name.lowercased()
        return cardioKeywords.contains { lower.contains($0) }
    }

    static func isIsometryName(_ name: String) -> Bool {
        let lower = name.lowercased()
        let keys = ["plank", "hold", "wall sit", "isometr", "hollow", "l-sit", "dead hang", "sedia", "ponte"]
        return keys.contains { lower.contains($0) }
    }

    // MARK: - Alpha Group Tag (A1, A2, B1, B2)

    static func parseAlphaGroupTag(_ line: String) -> (String, Int)? {
        guard let groups = firstGroups(pattern: #"^([A-Za-z])(\d)[\.\)\-\s]"#, in: line),
            let index = Int(groups[1])
        else {
            return nil
        }
        return (groups[0].uppercased(), index)
    }

    static func stripAlphaGroupTag(_ line: String) -> String {
        stripLeadingRegex(pattern: #"^[A-Za-z]\d[\.\)\-\s]+\s*"#, from: line)
    }

    // MARK: - Regex Helpers

    static func firstMatch(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
            let swiftRange = Range(match.range, in: text)
        else { return nil }
        return String(text[swiftRange])
    }

    static func firstCapture(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
            match.numberOfRanges > 1,
            let swiftRange = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[swiftRange])
    }

    static func firstGroups(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
            match.numberOfRanges > 1
        else { return nil }
        var result: [String] = []
        for idx in 1..<match.numberOfRanges {
            if let r = Range(match.range(at: idx), in: text) {
                result.append(String(text[r]))
            }
        }
        return result
    }

    static func stripPattern(pattern: String, from text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
    }

    static func stripLeadingRegex(pattern: String, from text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
    }
}
