import SwiftUI

struct AuthView: View {
    @Environment(AuthStore.self) private var authStore

    enum AuthMode: String, CaseIterable {
        case login = "Accedi"
        case register = "Registrati"
        case reset = "Recupero"
    }

    @State private var mode: AuthMode = .login
    @State private var email: String = ""
    @State private var password: String = ""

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

                        // Selettore Modalità
                        Picker("Modalità", selection: $mode) {
                            ForEach(AuthMode.allCases, id: \.self) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: mode) { _, _ in
                            authStore.errorMessage = nil
                            authStore.infoMessage = nil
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
                                    .padding(14)
                                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .foregroundStyle(.white)
                            }

                            if mode != .reset {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Password")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.subtleText)
                                    SecureField("Almeno 6 caratteri", text: $password)
                                        .textContentType(mode == .login ? .password : .newPassword)
                                        .padding(14)
                                        .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .foregroundStyle(.white)
                                }
                            }

                            if let errorMessage = authStore.errorMessage {
                                Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }

                            if let infoMessage = authStore.infoMessage {
                                Label(infoMessage, systemImage: "checkmark.circle.fill")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(.green)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                                .padding(.vertical, 16)
                                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .foregroundStyle(.black)
                            }
                            .disabled(authStore.isSubmitting)
                            .padding(.top, 4)
                        }
                        .padding(20)
                        .fitnessCard()
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    private var submitButtonTitle: String {
        switch mode {
        case .login: return "Accedi"
        case .register: return "Crea Account"
        case .reset: return "Invia Link di Recupero"
        }
    }

    private func submit() async {
        switch mode {
        case .login:
            await authStore.signIn(email: email, password: password)
        case .register:
            await authStore.signUp(email: email, password: password)
        case .reset:
            await authStore.sendPasswordReset(email: email)
        }
    }
}
