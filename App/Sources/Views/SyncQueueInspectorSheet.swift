import SwiftUI

struct SyncQueueInspectorSheet: View {
    let userId: String

    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(NetworkMonitor.self) private var networkMonitor
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(\.dismiss) private var dismiss

    @State private var pendingSchede: [PendingSchedaMutation] = []
    @State private var pendingWorkouts: [QueuedCompletedWorkout] = []
    @State private var pendingNotesCount: Int = 0
    @State private var pendingDeletionsCount: Int = 0
    @State private var loadError: String?

    private var isQueueEmpty: Bool {
        pendingSchede.isEmpty && pendingWorkouts.isEmpty && pendingNotesCount == 0 && pendingDeletionsCount == 0
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        statusCard

                        if let error = loadError ?? syncManager.lastSyncError {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(AppTheme.Semantic.warning)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    AppTheme.Semantic.warning.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                        }

                        if isQueueEmpty {
                            ContentUnavailableView(
                                "Tutto sincronizzato",
                                systemImage: "checkmark.icloud.fill",
                                description: Text("Non ci sono modifiche o sessioni in attesa di invio.")
                            )
                            .padding(.top, 24)
                        } else {
                            if !pendingSchede.isEmpty {
                                sectionCard(title: "Modifiche Schede (\(pendingSchede.count))", icon: "folder.fill") {
                                    ForEach(pendingSchede) { mutation in
                                        HStack(spacing: 12) {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(mutation.scheda?.nome ?? "Scheda #\(mutation.remoteSchedaId ?? mutation.localSchedaId)")
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                HStack(spacing: 6) {
                                                    Text(mutation.createdAt.formatted(date: .abbreviated, time: .shortened))
                                                    if mutation.retryCount > 0 {
                                                        Text("· \(mutation.retryCount) tentativ\(mutation.retryCount == 1 ? "o" : "i")")
                                                            .foregroundStyle(AppTheme.Semantic.warning)
                                                    }
                                                }
                                                .font(.caption2)
                                                .foregroundStyle(AppTheme.subtleText)
                                            }
                                            Spacer()
                                            operationBadge(mutation.operation)
                                        }
                                        .padding(12)
                                        .background(AppTheme.secondarySurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                }
                            }

                            if !pendingWorkouts.isEmpty {
                                sectionCard(title: "Sessioni Allenamento (\(pendingWorkouts.count))", icon: "flame.fill") {
                                    ForEach(pendingWorkouts) { item in
                                        HStack(spacing: 12) {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(item.workoutNameSnapshot)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Text(item.executedAt.formatted(date: .abbreviated, time: .shortened))
                                                    .font(.caption2)
                                                    .foregroundStyle(AppTheme.subtleText)
                                            }
                                            Spacer()
                                            Text(formatDurationCompact(item.durataTotaleSecondi))
                                                .font(.caption.monospacedDigit().weight(.bold))
                                                .foregroundStyle(AppTheme.accentLight)
                                        }
                                        .padding(12)
                                        .background(AppTheme.secondarySurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                }
                            }

                            if pendingNotesCount > 0 || pendingDeletionsCount > 0 {
                                sectionCard(title: "Storico & Note", icon: "note.text") {
                                    if pendingNotesCount > 0 {
                                        LabeledContent("Note sessioni in attesa", value: "\(pendingNotesCount)")
                                            .font(.subheadline)
                                            .foregroundStyle(.white)
                                    }
                                    if pendingDeletionsCount > 0 {
                                        LabeledContent("Eliminazioni in attesa", value: "\(pendingDeletionsCount)")
                                            .font(.subheadline)
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 96)
                }
            }
            .navigationTitle("Coda Sincronizzazione")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task { await syncNow() }
                } label: {
                    HStack(spacing: 8) {
                        if syncManager.isSyncing {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(syncManager.isSyncing ? "Sincronizzazione..." : "Sincronizza ora")
                            .font(.headline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                }
                .applePrimaryButtonStyle()
                .disabled(!networkMonitor.isOnline || syncManager.isSyncing)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .onAppear {
                reloadSnapshot()
            }
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: networkMonitor.isOnline ? "wifi" : "wifi.slash")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(networkMonitor.isOnline ? AppTheme.Semantic.success : AppTheme.Semantic.warning)
                    .frame(width: 32, height: 32)
                    .background(
                        (networkMonitor.isOnline ? AppTheme.Semantic.success : AppTheme.Semantic.warning).opacity(0.16),
                        in: Circle()
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(networkMonitor.isOnline ? "Online" : "Offline")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(networkMonitor.connectionLabel)
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }
                Spacer()
                if let lastSync = syncManager.lastSyncDate {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Ultimo sync")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.subtleText)
                        Text(lastSync.formatted(date: .omitted, time: .shortened))
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(14)
        .fitnessCard(cornerRadius: 18)
    }

    private func sectionCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.accentLight)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitnessCard(cornerRadius: 18)
    }

    private func operationBadge(_ operation: PendingSchedaMutation.Operation) -> some View {
        let label: String
        let color: Color
        switch operation {
        case .create:
            label = "Crea"
            color = AppTheme.Semantic.success
        case .update:
            label = "Aggiorna"
            color = AppTheme.Semantic.info
        case .delete:
            label = "Elimina"
            color = AppTheme.Semantic.danger
        }
        return Text(label)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.16), in: Capsule())
    }

    private func reloadSnapshot() {
        loadError = nil
        syncManager.refreshCounts(userId: userId)
        do {
            pendingSchede = try WorkoutSyncManager.pending(userId)
        } catch {
            pendingSchede = []
            loadError = "Impossibile leggere la coda delle schede."
        }
        pendingWorkouts = WorkoutRunRepository.loadQueue(userId: userId)
        do {
            pendingNotesCount = try WorkoutHistoryRepository.pendingNotes(userId).count
        } catch {
            pendingNotesCount = 0
            loadError = loadError ?? "Impossibile leggere la coda delle note."
        }
        do {
            pendingDeletionsCount = try WorkoutHistoryRepository.pendingDeletions(userId).count
        } catch {
            pendingDeletionsCount = 0
            loadError = loadError ?? "Impossibile leggere la coda delle eliminazioni."
        }
    }

    private func syncNow() async {
        await syncManager.syncAll(
            userId: userId,
            schedeStore: schedeStore,
            homeStore: homeStore,
            historyStore: historyStore
        )
        reloadSnapshot()
        if syncManager.lastSyncError == nil && isQueueEmpty {
            Haptics.success()
        }
    }
}
