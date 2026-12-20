import SwiftUI

struct MainTabView: View {
    let userId: String

    @State private var selectedTab: AppTab = .home

    enum AppTab: Hashable {
        case home
        case schede
        case storico
        case opzioni
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                HomeView(
                    userId: userId,
                    onOpenSchede: { selectedTab = .schede },
                    onOpenStorico: { selectedTab = .storico }
                )
            }

            Tab("Schede", systemImage: "folder.fill", value: AppTab.schede) {
                SchedeListView(userId: userId)
            }

            Tab("Storico", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90", value: AppTab.storico) {
                WorkoutHistoryView(userId: userId)
            }

            Tab("Opzioni", systemImage: "gearshape.fill", value: AppTab.opzioni) {
                SettingsView(userId: userId)
            }
        }
        .tint(AppTheme.accent)
    }
}
