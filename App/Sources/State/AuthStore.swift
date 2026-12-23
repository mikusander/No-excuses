import Foundation
import Observation
import Supabase

private struct CachedAuthUser: Codable, Sendable {
    let id: String
    let email: String?
    let username: String?

    static let fileName = "cached_auth_user_v1.json"
}

private struct ProfileRow: Decodable {
    let username: String?
}

@MainActor
@Observable
final class AuthStore {
    var userId: String? {
        didSet {
            if oldValue != userId {
                username = nil
                HomeStore.changeAccount(to: userId)
            }
        }
    }
    var email: String?
    var username: String?
    var isLoading: Bool = true
    var isSubmitting: Bool = false
    var errorMessage: String?
    var infoMessage: String?
    var configError: String?
    var isPasswordRecoveryPresented: Bool = false

    var isAuthenticated: Bool {
        userId != nil
    }

    var displayName: String {
        if let username, !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return username
        }
        if let email, let prefix = email.split(separator: "@").first {
            return String(prefix).capitalized
        }
        return "Atleta"
    }

    @ObservationIgnored
    private var authListenerTask: Task<Void, Never>?

    init() {
        self.configError = SupabaseManager.shared.configError
        if configError != nil {
            self.isLoading = false
            return
        }
        startListening()
    }

    deinit {
        authListenerTask?.cancel()
    }

    private func startListening() {
        guard let client = SupabaseManager.shared.client else {
            isLoading = false
            return
        }

        authListenerTask = Task { [weak self] in
            // Caricamento iniziale sessione (con fallback offline)
            do {
                let session = try await client.auth.session
                guard let self else { return }
                await self.applySignedInUser(id: session.user.id.uuidString.lowercased(), email: session.user.email)
                self.isLoading = false
            } catch {
                guard let self else { return }
                if let cached = AppGroupStore.load(CachedAuthUser.self, fileName: CachedAuthUser.fileName) {
                    self.userId = cached.id
                    self.email = cached.email
                    self.username = cached.username
                }
                self.isLoading = false
            }

            // Ascolto continuo eventi auth
            for await (event, session) in client.auth.authStateChanges {
                guard let self, !Task.isCancelled else { break }
                switch event {
                case .signedOut:
                    self.clearLocalUser()
                    self.isPasswordRecoveryPresented = false
                    self.isLoading = false
                case .passwordRecovery:
                    if let session {
                        await self.applySignedInUser(
                            id: session.user.id.uuidString.lowercased(),
                            email: session.user.email
                        )
                    }
                    self.isPasswordRecoveryPresented = true
                    self.isLoading = false
                case .signedIn, .initialSession, .tokenRefreshed, .userUpdated:
                    if let session {
                        await self.applySignedInUser(
                            id: session.user.id.uuidString.lowercased(),
                            email: session.user.email
                        )
                    }
                    self.isLoading = false
                default:
                    break
                }
            }
        }
    }

    private func applySignedInUser(id: String, email: String?) async {
        self.userId = id
        self.email = email
        let existingCached = AppGroupStore.load(CachedAuthUser.self, fileName: CachedAuthUser.fileName)
        if existingCached?.id == id, let cachedName = existingCached?.username {
            self.username = cachedName
        }
        await refreshProfileUsername(userId: id)
        guard self.userId == id else { return }
        AppGroupStore.save(
            CachedAuthUser(id: id, email: email, username: self.username),
            fileName: CachedAuthUser.fileName
        )
    }

    func refreshProfileUsername(userId: String) async {
        guard let client = SupabaseManager.shared.client else { return }
        do {
            let rows: [ProfileRow] =
                try await client
                .from("profili")
                .select("username")
                .eq("id_utente", value: userId)
                .limit(1)
                .execute()
                .value
            if self.userId == userId, let name = rows.first?.username, !name.isEmpty {
                self.username = name
            }
        } catch {
            // Fallback silenzioso su cache/email
        }
    }

    private struct ProfileUpsertPayload: Encodable {
        let idUtente: String
        let username: String
        let mail: String
        let updatedAt: String

        enum CodingKeys: String, CodingKey {
            case idUtente = "id_utente"
            case username
            case mail
            case updatedAt = "updated_at"
        }
    }

    private struct ProfileIdRow: Decodable {
        let idUtente: String

        enum CodingKeys: String, CodingKey {
            case idUtente = "id_utente"
        }
    }

    private func ensureProfileExists(userId: String, email: String?) async {
        guard let client = SupabaseManager.shared.client else { return }
        do {
            let existing: [ProfileIdRow] = try await client
                .from("profili")
                .select("id_utente")
                .eq("id_utente", value: userId)
                .limit(1)
                .execute()
                .value
            if !existing.isEmpty { return }
        } catch {
            return
        }

        let mailValue = (email?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? "\(userId)@local.invalid"
        let rawBase = String(mailValue.split(separator: "@").first ?? "atleta")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = String((rawBase.isEmpty ? "atleta" : rawBase).prefix(40))
        let now = ISO8601DateFormatter.supabase.string(from: Date())

        for attempt in 0..<6 {
            let candidate = attempt == 0 ? base : "\(base)_\(Int.random(in: 100...9999))"
            let payload = ProfileUpsertPayload(
                idUtente: userId,
                username: candidate,
                mail: mailValue,
                updatedAt: now
            )
            do {
                try await client.from("profili").insert(payload).execute()
                return
            } catch {
                let text = error.localizedDescription.lowercased()
                let isDuplicate = text.contains("23505") || text.contains("duplicate") || text.contains("unique")
                if !isDuplicate { return }
            }
        }
    }

    func updateUsername(_ rawName: String) async throws {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let userId else { return }
        guard (2...50).contains(trimmed.count) else {
            throw NSError(
                domain: "NoExcuses.Auth",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Inserisci un nome tra 2 e 50 caratteri."]
            )
        }
        let client = try SupabaseManager.shared.requireClient()
        let mailValue = (email?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? "\(userId)@local.invalid"
        let payload = ProfileUpsertPayload(
            idUtente: userId,
            username: trimmed,
            mail: mailValue,
            updatedAt: ISO8601DateFormatter.supabase.string(from: Date())
        )
        do {
            try await client
                .from("profili")
                .upsert(payload)
                .execute()
        } catch {
            let text = error.localizedDescription.lowercased()
            if text.contains("23505") || text.contains("duplicate") || text.contains("unique") {
                throw NSError(
                    domain: "NoExcuses.Auth",
                    code: 23505,
                    userInfo: [NSLocalizedDescriptionKey: "Questo username è già in uso. Scegline un altro."]
                )
            }
            throw error
        }
        guard self.userId == userId else { throw AppDataError.unauthenticated }
        self.username = trimmed
        AppGroupStore.save(
            CachedAuthUser(id: userId, email: email, username: trimmed),
            fileName: CachedAuthUser.fileName
        )
    }

    func updatePassword(_ newPassword: String) async throws {
        guard newPassword.count >= 6 else {
            throw NSError(
                domain: "NoExcuses.Auth",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "La password deve contenere almeno 6 caratteri."]
            )
        }
        let client = try SupabaseManager.shared.requireClient()
        try await client.auth.update(user: UserAttributes(password: newPassword))
        isPasswordRecoveryPresented = false
        Haptics.success()
    }

    func signIn(email: String, password: String) async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            errorMessage = "Inserisci email e password."
            return
        }
        errorMessage = nil
        infoMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let client = try SupabaseManager.shared.requireClient()
            let session = try await client.auth.signIn(email: trimmedEmail, password: password)
            await applySignedInUser(id: session.user.id.uuidString.lowercased(), email: session.user.email)
            Haptics.success()
        } catch {
            Haptics.error()
            errorMessage = localizedAuthError(error)
        }
    }

    func signUp(email: String, password: String) async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, password.count >= 6 else {
            errorMessage = "Inserisci un'email valida e una password di almeno 6 caratteri."
            return
        }
        errorMessage = nil
        infoMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let client = try SupabaseManager.shared.requireClient()
            let response = try await client.auth.signUp(email: trimmedEmail, password: password)
            if let session = response.session {
                let id = session.user.id.uuidString.lowercased()
                await ensureProfileExists(userId: id, email: session.user.email)
                await applySignedInUser(id: id, email: session.user.email)
                Haptics.success()
            } else {
                infoMessage = "Controlla la tua email per confermare l'account prima di accedere."
                Haptics.success()
            }
        } catch {
            Haptics.error()
            errorMessage = localizedAuthError(error)
        }
    }

    func sendPasswordReset(email: String) async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty else {
            errorMessage = "Inserisci l'email associata al tuo account."
            return
        }
        errorMessage = nil
        infoMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let client = try SupabaseManager.shared.requireClient()
            try await client.auth.resetPasswordForEmail(
                trimmedEmail,
                redirectTo: URL(string: "noexcuses://auth-callback")
            )
            infoMessage = "Ti abbiamo inviato un'email con le istruzioni per reimpostare la password."
            Haptics.success()
        } catch {
            Haptics.error()
            errorMessage = localizedAuthError(error)
        }
    }

    func signOut() async {
        clearLocalUser()
        guard let client = SupabaseManager.shared.client else { return }
        try? await client.auth.signOut()
    }

    private func clearLocalUser() {
        userId = nil
        email = nil
        username = nil
        AppGroupStore.delete(fileName: CachedAuthUser.fileName)
    }

    private func localizedAuthError(_ error: Error) -> String {
        let text = error.localizedDescription.lowercased()
        if text.contains("invalid login credentials") {
            return "Email o password non corretti."
        }
        if text.contains("already registered") {
            return "Esiste già un account con questa email."
        }
        if text.contains("network") || text.contains("offline") || text.contains("internet") {
            return "Connessione assente. Riprova quando sei online."
        }
        return error.localizedDescription
    }
}
