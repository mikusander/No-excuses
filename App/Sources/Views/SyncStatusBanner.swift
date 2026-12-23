import SwiftUI

struct SyncStatusBanner: View {
    let userId: String
    @Environment(WorkoutSyncManager.self) private var sync
    @Environment(NetworkMonitor.self) private var network
    @State private var isInspectorPresented = false

    private var subtitleText: String {
        if network.isOnline {
            return "\(sync.totalPendingCount) in coda · Tocca per dettagli"
        }
        if sync.totalPendingCount > 0 {
            return "\(sync.totalPendingCount) in coda · Tocca per dettagli"
        }
        return "Sei offline · Tocca per dettagli"
    }

    var body: some View {
        Button {
            Haptics.light()
            isInspectorPresented = true
        } label: {
            HStack(spacing: AppTheme.Spacing.regular) {
                Image(systemName: network.isOnline ? "arrow.triangle.2.circlepath" : "icloud.slash")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AppTheme.Semantic.warning)
                    .frame(width: 34, height: 34)
                    .background(AppTheme.Semantic.warning.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(network.isOnline ? "Sincronizzazione in sospeso" : "Modalità offline")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text(subtitleText)
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }

                Spacer()

                if sync.isSyncing {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .padding(AppTheme.Spacing.page)
            .fitnessCard(
                cornerRadius: AppTheme.Radius.panel,
                borderColor: AppTheme.Semantic.warning.opacity(0.28)
            )
        }
        .pressScaleButtonStyle()
        .sheet(isPresented: $isInspectorPresented) {
            SyncQueueInspectorSheet(userId: userId)
        }
    }
}
