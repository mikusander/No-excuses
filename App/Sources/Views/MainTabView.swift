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

            HistoryPlaceholderView()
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

private struct HistoryPlaceholderView: View {
    @Environment(HomeStore.self) private var homeStore

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()
                if homeStore.recentRuns.isEmpty {
                    ContentUnavailableView(
                        "Nessun Allenamento",
                        systemImage: "calendar.badge.clock",
                        description: Text("Lo storico dettagliato, i grafici trend e i report periodici arriveranno nella Milestone 4.")
                    )
                } else {
                    List {
                        Section {
                            ForEach(homeStore.recentRuns.prefix(30)) { run in
                                HStack(spacing: 12) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(AppTheme.accent)
                                        .font(.title3)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(run.displayName)
                                            .font(.headline)
                                            .foregroundStyle(.white)
                                        if let date = run.executionDate {
                                            Text(date.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption)
                                                .foregroundStyle(AppTheme.subtleText)
                                        }
                                    }
                                    Spacer()
                                    if let dur = run.durataTotaleSecondi, dur > 0 {
                                        Text(formatDurationCompact(dur))
                                            .font(.caption.monospacedDigit().weight(.semibold))
                                            .foregroundStyle(AppTheme.accentLight)
                                    }
                                }
                                .listRowBackground(AppTheme.card)
                            }
                        } header: {
                            Text("Sessioni Recenti")
                        } footer: {
                            Text("Dettaglio sessioni, note, grafici con Swift Charts e report periodici in arrivo nella Milestone 4.")
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Storico")
        }
    }
}
