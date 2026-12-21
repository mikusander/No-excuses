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
            url.host != nil
        else {
            return nil
        }
        return url
    }

    static var configurationError: String? {
        let rawURL = supabaseURLString
        if rawURL.isEmpty {
            return "Configurazione Supabase mancante: SUPABASE_URL non è presente nel bundle. Verifica i GitHub Secrets e rigenera l'IPA."
        }
        if supabaseURL == nil {
            return
                "Configurazione Supabase non valida: SUPABASE_URL è malformato. Controlla il valore di SUPABASE_URL nei GitHub Secrets (deve iniziare con https://)."
        }
        if supabaseAnonKey.isEmpty {
            return
                "Configurazione Supabase mancante: SUPABASE_ANON_KEY non è presente nel bundle. Verifica i GitHub Secrets e rigenera l'IPA."
        }
        return nil
    }

    private static func cleanedValue(forInfoKey key: String) -> String {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return ""
        }
        let trimmed =
            raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        // Ignora variabili xcconfig non espanse
        if trimmed.hasPrefix("$(") && trimmed.hasSuffix(")") {
            return ""
        }
        return trimmed
    }
}
