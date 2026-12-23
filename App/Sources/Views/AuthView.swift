import SwiftUI

struct AuthView: View {
    @Environment(AuthStore.self) private var authStore

    enum AuthMode: String, CaseIterable {
        case login = "Accedi"
        case register = "Registrati"
    }

    private enum AuthField: Hashable {
        case email
        case password
        case confirmPassword
    }

    @State private var mode: AuthMode = .login
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var isForgotPasswordPresented = false
    @FocusState private var focusedField: AuthField?

    private var canSubmit: Bool {
        guard !authStore.isSubmitting else { return false }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEmail.isEmpty, !password.isEmpty else { return false }
        if mode == .register {
            return password.count >= 6 && !confirmPassword.isEmpty
        }
        return true
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 28) {
                        // Brand Header
                        VStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(AppTheme.accent.opacity(0.18))
                                    .frame(width: 80, height: 80)
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 38, weight: .bold))
                                    .foregroundStyle(AppTheme.accent)
                            }
                            Text("NO EXCUSES")
                                .font(.largeTitle.weight(.black))
                                .tracking(1.5)
                                .foregroundStyle(.white)
                            Text("Allenati con precisione, ovunque tu sia.")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.subtleText)
                        }
                        .padding(.top, 28)

                        // Selettore Modalità (Accedi / Registrati)
                        Picker("Modalità", selection: $mode) {
                            ForEach(AuthMode.allCases, id: \.self) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: mode) { _, newMode in
                            authStore.errorMessage = nil
                            authStore.infoMessage = nil
                            if newMode != .register {
                                confirmPassword = ""
                                if focusedField == .confirmPassword {
                                    focusedField = .password
                                }
                            }
                        }

                        // Form
                        VStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Email")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.subtleText)
                                TextField("nome@esempio.it", text: $email)
                                    .textContentType(.emailAddress)
                                    .keyboardType(.emailAddress)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .submitLabel(.next)
                                    .focused($focusedField, equals: .email)
                                    .onSubmit { focusedField = .password }
                                    .padding(14)
                                    .background(
                                        AppTheme.secondarySurface,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(
                                                focusedField == .email ? AppTheme.accent : Color.clear,
                                                lineWidth: 1.25
                                            )
                                    )
                                    .foregroundStyle(.white)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Password")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.subtleText)
                                SecureInputField(
                                    placeholder: "Almeno 6 caratteri",
                                    text: $password,
                                    contentType: mode == .login ? .password : .newPassword,
                                    submitLabel: mode == .login ? .go : .next,
                                    isFocused: focusedField == .password,
                                    onSubmit: {
                                        if mode == .login {
                                            Task { await submit() }
                                        } else {
                                            focusedField = .confirmPassword
                                        }
                                    }
                                )
                                .focused($focusedField, equals: .password)
                            }

                            if mode == .register {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Conferma Password")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.subtleText)
                                    SecureInputField(
                                        placeholder: "Ripeti la password",
                                        text: $confirmPassword,
                                        contentType: .newPassword,
                                        submitLabel: .go,
                                        isFocused: focusedField == .confirmPassword,
                                        onSubmit: { Task { await submit() } }
                                    )
                                    .focused($focusedField, equals: .confirmPassword)
                                }

                                PasswordRequirementsView(password: password, confirmPassword: confirmPassword)
                            }

                            if mode == .login {
                                HStack {
                                    Spacer()
                                    Button("Password dimenticata?") {
                                        Haptics.light()
                                        authStore.errorMessage = nil
                                        authStore.infoMessage = nil
                                        isForgotPasswordPresented = true
                                    }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.accentLight)
                                }
                            }

                            if let errorMessage = authStore.errorMessage {
                                Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppTheme.Semantic.danger)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(
                                        AppTheme.Semantic.danger.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                            }

                            if let infoMessage = authStore.infoMessage {
                                Label(infoMessage, systemImage: "checkmark.circle.fill")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppTheme.Semantic.success)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(
                                        AppTheme.Semantic.success.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                            }

                            Button {
                                Task { await submit() }
                            } label: {
                                HStack(spacing: 8) {
                                    if authStore.isSubmitting {
                                        ProgressView()
                                            .tint(.black)
                                    }
                                    Text(submitButtonTitle)
                                        .font(.headline.weight(.bold))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                            }
                            .applePrimaryButtonStyle()
                            .disabled(!canSubmit)
                            .padding(.top, 4)
                        }
                        .padding(20)
                        .fitnessCard()
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") {
                        focusedField = nil
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $isForgotPasswordPresented) {
                ForgotPasswordSheet(initialEmail: email)
                    .environment(authStore)
            }
        }
    }

    private var submitButtonTitle: String {
        mode == .login ? "Accedi" : "Crea Account"
    }

    private func submit() async {
        focusedField = nil
        switch mode {
        case .login:
            await authStore.signIn(email: email, password: password)
        case .register:
            guard password == confirmPassword else {
                authStore.errorMessage = "I campi Password e Conferma Password devono combaciare."
                Haptics.error()
                return
            }
            await authStore.signUp(email: email, password: password)
        }
    }
}

/// Campo password con toggle mostra/nascondi e bordo accento quando focalizzato.
struct SecureInputField: View {
    let placeholder: String
    @Binding var text: String
    var contentType: UITextContentType = .password
    var submitLabel: SubmitLabel = .done
    var isFocused: Bool = false
    var onSubmit: () -> Void = {}

    @State private var isRevealed = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if isRevealed {
                    TextField(placeholder, text: $text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textContentType(contentType)
            .submitLabel(submitLabel)
            .onSubmit(onSubmit)
            .foregroundStyle(.white)

            Button {
                Haptics.selection()
                isRevealed.toggle()
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.subtleText)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isRevealed ? "Nascondi password" : "Mostra password")
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 11)
        .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isFocused ? AppTheme.accent : Color.clear, lineWidth: 1.25)
        )
    }
}

/// Indicatori live dei requisiti password usati in registrazione e reset password.
private struct PasswordRequirementsView: View {
    let password: String
    let confirmPassword: String

    private var hasMinLength: Bool { password.count >= 6 }
    private var hasConfirmInput: Bool { !confirmPassword.isEmpty }
    private var passwordsMatch: Bool { hasConfirmInput && password == confirmPassword }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: hasMinLength ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(hasMinLength ? AppTheme.Semantic.success : AppTheme.subtleText)
                Text("Almeno 6 caratteri")
                    .font(.caption)
                    .foregroundStyle(hasMinLength ? .white : AppTheme.subtleText)
            }

            HStack(spacing: 6) {
                if passwordsMatch {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(AppTheme.Semantic.success)
                } else if hasConfirmInput {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(AppTheme.Semantic.danger)
                } else {
                    Image(systemName: "circle")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }
                Text("Le password coincidono")
                    .font(.caption)
                    .foregroundStyle(passwordsMatch ? .white : (hasConfirmInput ? AppTheme.Semantic.danger : AppTheme.subtleText))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }
}

/// Sheet dedicato per richiedere il link di recupero password.
struct ForgotPasswordSheet: View {
    @Environment(AuthStore.self) private var authStore
    @Environment(\.dismiss) private var dismiss

    @State private var email: String
    @FocusState private var isEmailFocused: Bool

    init(initialEmail: String = "") {
        self._email = State(initialValue: initialEmail)
    }

    private var canSubmit: Bool {
        !authStore.isSubmitting && !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        Image(systemName: "envelope.badge.shield.half.filled")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(AppTheme.accent)
                            .padding(.top, 12)

                        Text("Inserisci l'email del tuo account: ti invieremo un link per impostare una nuova password.")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.subtleText)
                            .multilineTextAlignment(.center)

                        VStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Email")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.subtleText)
                                TextField("nome@esempio.it", text: $email)
                                    .textContentType(.emailAddress)
                                    .keyboardType(.emailAddress)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .submitLabel(.go)
                                    .focused($isEmailFocused)
                                    .onSubmit {
                                        if canSubmit {
                                            Task { await sendReset() }
                                        }
                                    }
                                    .padding(14)
                                    .background(
                                        AppTheme.secondarySurface,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(isEmailFocused ? AppTheme.accent : Color.clear, lineWidth: 1.25)
                                    )
                                    .foregroundStyle(.white)
                            }

                            if let errorMessage = authStore.errorMessage {
                                Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppTheme.Semantic.danger)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(
                                        AppTheme.Semantic.danger.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                            }

                            if let infoMessage = authStore.infoMessage {
                                Label(infoMessage, systemImage: "checkmark.circle.fill")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppTheme.Semantic.success)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(
                                        AppTheme.Semantic.success.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                            }

                            Button {
                                Task { await sendReset() }
                            } label: {
                                HStack(spacing: 8) {
                                    if authStore.isSubmitting {
                                        ProgressView().tint(.black)
                                    }
                                    Text(authStore.isSubmitting ? "Invio..." : "Invia Link di Recupero")
                                        .font(.headline.weight(.bold))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                            }
                            .applePrimaryButtonStyle()
                            .disabled(!canSubmit)
                        }
                        .padding(20)
                        .fitnessCard()
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Recupero Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                        .disabled(authStore.isSubmitting)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { isEmailFocused = false }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                isEmailFocused = email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .onDisappear {
                authStore.errorMessage = nil
                authStore.infoMessage = nil
            }
        }
        .interactiveDismissDisabled(authStore.isSubmitting)
        .presentationDetents([.medium, .large])
    }

    private func sendReset() async {
        isEmailFocused = false
        await authStore.sendPasswordReset(email: email)
    }
}

/// Sheet presentato automaticamente quando l'utente apre un link email di recupero password (`PASSWORD_RECOVERY`)
/// o dal pulsante "Cambia password" nelle Impostazioni.
struct ResetPasswordSheet: View {
    @Environment(AuthStore.self) private var authStore
    @Environment(\.dismiss) private var dismiss

    private enum ResetField: Hashable {
        case newPassword
        case confirmPassword
    }

    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var focusedField: ResetField?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        Image(systemName: "lock.rotation")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundStyle(AppTheme.accent)
                            .padding(.top, 12)

                        Text("Inserisci la nuova password per tornare ad accedere al tuo account.")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.subtleText)
                            .multilineTextAlignment(.center)

                        VStack(spacing: 16) {
                            if let errorMessage {
                                Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppTheme.Semantic.danger)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(
                                        AppTheme.Semantic.danger.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Nuova Password")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.subtleText)
                                SecureInputField(
                                    placeholder: "Almeno 6 caratteri",
                                    text: $newPassword,
                                    contentType: .newPassword,
                                    submitLabel: .next,
                                    isFocused: focusedField == .newPassword,
                                    onSubmit: { focusedField = .confirmPassword }
                                )
                                .focused($focusedField, equals: .newPassword)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Conferma Password")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.subtleText)
                                SecureInputField(
                                    placeholder: "Ripeti la nuova password",
                                    text: $confirmPassword,
                                    contentType: .newPassword,
                                    submitLabel: .go,
                                    isFocused: focusedField == .confirmPassword,
                                    onSubmit: { Task { await saveNewPassword() } }
                                )
                                .focused($focusedField, equals: .confirmPassword)
                            }

                            PasswordRequirementsView(password: newPassword, confirmPassword: confirmPassword)

                            Button {
                                Task { await saveNewPassword() }
                            } label: {
                                HStack(spacing: 8) {
                                    if isSubmitting {
                                        ProgressView().tint(.black)
                                    }
                                    Text(isSubmitting ? "Aggiornamento..." : "Aggiorna Password")
                                        .font(.headline.weight(.bold))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                            }
                            .applePrimaryButtonStyle()
                            .disabled(isSubmitting || newPassword.count < 6 || confirmPassword.isEmpty)
                        }
                        .padding(20)
                        .fitnessCard()
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Nuova Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") {
                        authStore.isPasswordRecoveryPresented = false
                        dismiss()
                    }
                    .disabled(isSubmitting)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { focusedField = nil }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                focusedField = .newPassword
            }
        }
        .interactiveDismissDisabled(isSubmitting)
        .presentationDetents([.medium, .large])
    }

    private func saveNewPassword() async {
        focusedField = nil
        errorMessage = nil
        guard newPassword.count >= 6 else {
            errorMessage = "La password deve contenere almeno 6 caratteri."
            Haptics.error()
            return
        }
        guard newPassword == confirmPassword else {
            errorMessage = "I campi Password e Conferma Password devono combaciare."
            Haptics.error()
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await authStore.updatePassword(newPassword)
            dismiss()
        } catch {
            Haptics.error()
            errorMessage = error.localizedDescription
        }
    }
}
