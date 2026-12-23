import SwiftUI
import UIKit

@main
struct NoExcusesApp: App {
    @UIApplicationDelegateAdaptor(PhoneOrientationDelegate.self) private var orientationDelegate
    @State private var authStore = AuthStore()
    @State private var deepLinkRouter = AppDeepLinkRouter()
    @State private var preferences = AppPreferences.shared

    var body: some Scene {
        WindowGroup {
            RootContentView()
                .environment(authStore)
                .environment(deepLinkRouter)
                .environment(preferences)
                .preferredColorScheme(.dark)
                .tint(AppTheme.accent)
                .onOpenURL { url in
                    deepLinkRouter.handle(url)
                }
                .sheet(isPresented: $authStore.isPasswordRecoveryPresented) {
                    ResetPasswordSheet()
                        .environment(authStore)
                }
        }
    }
}

private struct RootContentView: View {
    @Environment(AuthStore.self) private var authStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var transitionKey: String {
        if authStore.configError != nil { return "config-error" }
        if authStore.isLoading { return "loading" }
        if let userId = authStore.userId, authStore.isAuthenticated { return "user-\(userId)" }
        return "auth"
    }

    var body: some View {
        Group {
            if let configError = authStore.configError {
                ConfigurationErrorView(message: configError)
                    .transition(.opacity)
            } else if authStore.isLoading {
                SplashLoadingView()
                    .transition(.opacity)
            } else if authStore.isAuthenticated, let userId = authStore.userId {
                AccountView(userId: userId)
                    .id(userId)
                    .transition(.opacity)
            } else {
                AuthView()
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: transitionKey)
    }
}

// Tutti gli store con dati personali hanno la durata della sessione.
private struct AccountView: View {
    let userId: String
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AuthStore.self) private var authStore
    @State private var homeStore = HomeStore()
    @State private var schedeStore = SchedeStore()
    @State private var historyStore = HistoryStore()
    @State private var syncManager = WorkoutSyncManager()
    @State private var networkMonitor = NetworkMonitor.shared

    var body: some View {
        MainTabView(userId: userId)
            .environment(homeStore)
            .environment(schedeStore)
            .environment(historyStore)
            .environment(syncManager)
            .environment(networkMonitor)
            .task {
                schedeStore.loadLocalFirst(userId: userId)
                await historyStore.loadLocalFirst(userId: userId)
                homeStore.updateDashboard(
                    userId: userId, history: historyStore.runs, schede: schedeStore.schede, folderState: schedeStore.folderState)
                await WorkoutAudioManager.shared.syncFromCloud()
                await sync()
            }
            .onChange(of: networkMonitor.isOnline) { _, online in
                if online { Task { await sync() } }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await sync() } }
            }
    }

    private func sync() async {
        guard authStore.userId == userId, !Task.isCancelled else { return }
        await syncManager.syncAll(userId: userId, schedeStore: schedeStore, homeStore: homeStore, historyStore: historyStore)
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

@MainActor
final class PhoneOrientationDelegate: NSObject, UIApplicationDelegate {
    private static var allowed: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.allowed
    }

    static func allowLandscape(_ enabled: Bool) {
        let mask: UIInterfaceOrientationMask = enabled ? .allButUpsideDown : .portrait
        guard allowed != mask else { return }
        allowed = mask
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            guard var controller = scene.keyWindow?.rootViewController else { continue }
            controller.setNeedsUpdateOfSupportedInterfaceOrientations()
            while let presented = controller.presentedViewController {
                controller = presented
                controller.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            if !enabled { scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) }
        }
    }
}
