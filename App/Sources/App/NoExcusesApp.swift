import SwiftUI

@main
struct NoExcusesApp: App {
    @State private var authStore = AuthStore()
    @State private var homeStore = HomeStore()
    @State private var schedeStore = SchedeStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if let configError = authStore.configError {
                    ConfigurationErrorView(message: configError)
                } else if authStore.isLoading {
                    SplashLoadingView()
                } else if authStore.isAuthenticated, let userId = authStore.userId {
                    MainTabView(userId: userId)
                        .environment(authStore)
                        .environment(homeStore)
                        .environment(schedeStore)
                        .task(id: userId) {
                            await schedeStore.loadAndSync(userId: userId)
                            await homeStore.loadDashboard(
                                userId: userId,
                                schede: schedeStore.schede,
                                folderState: schedeStore.folderState
                            )
                        }
                } else {
                    AuthView()
                        .environment(authStore)
                }
            }
            .preferredColorScheme(.dark)
            .tint(AppTheme.accent)
        }
    }
}

private struct SplashLoadingView: View {
    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundStyle(AppTheme.accent)
                Text("NO EXCUSES")
                    .font(.title2.weight(.black))
                    .tracking(2)
                    .foregroundStyle(.white)
                ProgressView()
                    .tint(AppTheme.accent)
                    .padding(.top, 8)
            }
        }
    }
}

private struct ConfigurationErrorView: View {
    let message: String

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(AppTheme.accent)
                Text("Configurazione Mancante")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.subtleText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .padding(24)
            .fitnessCard()
            .padding(24)
        }
    }
}
