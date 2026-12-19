import Foundation

enum AppConfiguration {
    static var supabaseURLString: String {
        cleanedValue(forInfoKey: "SUPABASE_URL")
    }

    static var supabaseAnonKey: String {
        cleanedValue(forInfoKey: "SUPABASE_ANON_KEY")
    }

    static var supabaseURL: URL? {
        let raw = supabaseURLString
        guard !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return nil
        }
        return url
    }

    static var configurationError: String? {
        if supabaseURL == nil || supabaseAnonKey.isEmpty {
            return "Configurazione Supabase mancante o non valida. Imposta SUPABASE_URL e SUPABASE_ANON_KEY in Config/Secrets.xcconfig (o nei GitHub Secrets per la build CI)."
        }
        return nil
    }

    private static func cleanedValue(forInfoKey key: String) -> String {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return ""
        }
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        // Ignora variabili xcconfig non espanse
        if trimmed.hasPrefix("$(") && trimmed.hasSuffix(")") {
            return ""
        }
        return trimmed
    }
}
