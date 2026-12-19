import SwiftUI

struct MainTabView: View {
    let userId: String

    @State private var selectedTab: Tab = .home

    enum Tab: Hashable {
        case home
        case schede
        case storico
        case profilo
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(userId: userId, onOpenSchede: { selectedTab = .schede })
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(Tab.home)

            SchedeListView(userId: userId)
                .tabItem {
                    Label("Schede", systemImage: "list.bullet.rectangle.portrait.fill")
                }
                .tag(Tab.schede)

            WorkoutHistoryView(userId: userId)
                .tabItem {
                    Label("Storico", systemImage: "calendar")
                }
                .tag(Tab.storico)

            SettingsView(userId: userId)
                .tabItem {
                    Label("Profilo", systemImage: "person.crop.circle")
                }
                .tag(Tab.profilo)
        }
        .tint(AppTheme.accent)
    }
}
