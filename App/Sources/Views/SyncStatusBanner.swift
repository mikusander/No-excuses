import SwiftUI

struct SyncStatusBanner: View {
    let userId: String
    @Environment(WorkoutSyncManager.self) private var sync
    @Environment(NetworkMonitor.self) private var network
    @Environment(SchedeStore.self) private var schede
    @Environment(HistoryStore.self) private var history
    @Environment(HomeStore.self) private var home

    var body: some View {
        Button {
            Task {
                await sync.syncAll(userId: userId, schedeStore: schede, homeStore: home, historyStore: history)
            }
        } label: {
            HStack(spacing: AppTheme.Spacing.regular) {
                Image(systemName: network.isOnline ? "arrow.triangle.2.circlepath" : "icloud.slash")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: AppTheme.Spacing.tight) {
                    Text(network.isOnline ? "Sincronizzazione in sospeso" : "Sei offline")
                        .font(.subheadline.bold())
                    Text(
                        network.isOnline
                            ? "\(sync.totalPendingCount) in coda · Tocca per riprovare"
                            : "Le modifiche saranno inviate al ritorno della rete."
                    )
                    .font(.caption)
                    .foregroundStyle(AppTheme.subtleText)
                }
                Spacer()
                if sync.isSyncing { ProgressView() }
            }
            .padding(AppTheme.Spacing.page)
            .fitnessCard(cornerRadius: AppTheme.Radius.panel)
        }
        .buttonStyle(.plain)
        .disabled(!network.isOnline || sync.isSyncing)
    }
}
