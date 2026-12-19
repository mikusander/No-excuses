import Foundation
import Supabase

final class SupabaseManager: @unchecked Sendable {
    static let shared = SupabaseManager()

    let client: SupabaseClient?
    let configError: String?

    private init() {
        if let error = AppConfiguration.configurationError {
            self.configError = error
            self.client = nil
        } else if let url = AppConfiguration.supabaseURL {
            self.configError = nil
            self.client = SupabaseClient(
                supabaseURL: url,
                supabaseKey: AppConfiguration.supabaseAnonKey
            )
        } else {
            self.configError = "URL Supabase non valido."
            self.client = nil
        }
    }

    func requireClient() throws -> SupabaseClient {
        if let client {
            return client
        }
        throw AppDataError.configurationMissing(
            configError ?? "Configurazione Supabase non valida."
        )
    }
}

enum AppDataError: LocalizedError {
    case configurationMissing(String)
    case unauthenticated
    case invalidData(String)

    var errorDescription: String? {
        switch self {
        case .configurationMissing(let msg):
            return msg
        case .unauthenticated:
            return "Sessione scaduta. Effettua di nuovo l'accesso."
        case .invalidData(let msg):
            return msg
        }
    }
}
