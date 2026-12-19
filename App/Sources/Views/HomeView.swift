import SwiftUI

struct HomeView: View {
    let userId: String
    let onOpenSchede: () -> Void

    @Environment(AuthStore.self) private var authStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(NetworkMonitor.self) private var networkMonitor

    @State private var isCalendarPresented = false
    @State private var previewScheda: Scheda?
    @State private var resumedCheckpoint: ActiveWorkoutCheckpoint?
    @State private var isNewSchedaEditorPresented = false
    @State private var hasDraftScheda = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        headerSection

                        if !networkMonitor.isOnline || syncManager.totalPendingCount > 0 {
                            syncStatusBanner
                        }

                        if let checkpoint = homeStore.activeCheckpoint {
                            activeCheckpointCard(checkpoint)
                        }

                        quickStartCard

                        weeklyConsistencyCard

                        recentSchedeSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .refreshable {
                    await syncManager.syncAll(
                        userId: userId,
                        schedeStore: schedeStore,
                        homeStore: homeStore,
                        historyStore: historyStore
                    )
                    hasDraftScheda = WorkoutDraftStore.hasDraft(userId: userId)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(formattedToday)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 5) {
                        Image(systemName: "flame.fill")
                            .foregroundStyle(homeStore.streakDays > 0 ? AppTheme.accent : AppTheme.subtleText)
                        Text("\(homeStore.streakDays)")
                            .font(.subheadline.monospacedDigit().weight(.black))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppTheme.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(AppTheme.cardBorder, lineWidth: 1))
                }
            }
            .sheet(isPresented: $isCalendarPresented) {
                MonthlyCalendarSheet(
                    userId: userId,
                    activeDateKeys: homeStore.activeDateKeys,
                    runs: homeStore.recentRuns
                )
            }
            .sheet(item: $previewScheda) { scheda in
                SchedaPreviewSheet(userId: userId, initialScheda: scheda)
            }
            .sheet(isPresented: $isNewSchedaEditorPresented, onDismiss: {
                hasDraftScheda = WorkoutDraftStore.hasDraft(userId: userId)
            }) {
                WorkoutEditorView(userId: userId)
            }
            .onAppear {
                hasDraftScheda = WorkoutDraftStore.hasDraft(userId: userId)
                syncManager.refreshCounts(userId: userId)
            }
            .fullScreenCover(item: Binding(
                get: { resumedCheckpoint.map { CheckpointBox(value: $0) } },
                set: { if $0 == nil { resumedCheckpoint = nil } }
            )) { box in
                ActiveWorkoutView(userId: userId, checkpoint: box.value) {
                    resumedCheckpoint = nil
                    Task {
                        await homeStore.loadDashboard(
                            userId: userId,
                            schede: schedeStore.schede,
                            folderState: schedeStore.folderState
                        )
                        await historyStore.loadAndSync(userId: userId)
                    }
                }
                .environment(schedeStore)
            }
            .task {
                hasDraftScheda = WorkoutDraftStore.hasDraft(userId: userId)
                syncManager.refreshCounts(userId: userId)
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Ciao, \(authStore.displayName)")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Text(homeStore.streakDays > 0
                 ? "Serie attiva di \(homeStore.streakDays) \(homeStore.streakDays == 1 ? "giorno" : "giorni"). Continua così!"
                 : "Ogni grande serie inizia da un allenamento.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.subtleText)
        }
        .padding(.top, 4)
    }

    private func activeCheckpointCard(_ checkpoint: ActiveWorkoutCheckpointMeta) -> some View {
        Button {
            Haptics.medium()
            if let full = WorkoutCheckpointStore.loadCheckpoint(userId: userId) {
                resumedCheckpoint = full
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(AppTheme.accent.opacity(0.2))
                        .frame(width: 44, height: 44)
                    Image(systemName: "play.fill")
                        .foregroundStyle(AppTheme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("ALLENAMENTO IN CORSO")
                        .font(.caption2.weight(.black))
                        .tracking(0.8)
                        .foregroundStyle(AppTheme.accent)
                    Text(checkpoint.workoutName)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Esercizio \(checkpoint.currentExerciseIndex + 1) di \(max(1, checkpoint.totalExercises)) · Tocca per riprendere")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.subtleText)
            }
            .padding(16)
            .fitnessCard(
                cornerRadius: 20,
                backgroundColor: AppTheme.card,
                borderColor: AppTheme.accent.opacity(0.5)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                if let full = WorkoutCheckpointStore.loadCheckpoint(userId: userId) {
                    resumedCheckpoint = full
                }
            } label: {
                Label("Riprendi allenamento", systemImage: "play.fill")
            }
            Button(role: .destructive) {
                WorkoutCheckpointStore.clear(userId: userId)
                homeStore.activeCheckpoint = nil
            } label: {
                Label("Scarta checkpoint", systemImage: "trash")
            }
        }
    }

    private var quickStartCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Avvio Rapido", systemImage: "bolt.fill")
                    .font(.caption.weight(.black))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .foregroundStyle(AppTheme.accent)
                Spacer()
                if let scheda = homeStore.recommendedScheda {
                    Text("\(scheda.exercises.count) esercizi")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }

            if let scheda = homeStore.recommendedScheda {
                VStack(alignment: .leading, spacing: 4) {
                    Text(scheda.nome)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text(homeStore.recommendedReason)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                }

                Button {
                    Haptics.medium()
                    previewScheda = scheda
                } label: {
                    HStack {
                        Image(systemName: "play.fill")
                        Text("Apri e Inizia")
                            .font(.headline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(.black)
                }
            } else {
                Text("Non hai ancora schede salvate.")
                    .font(.headline)
                    .foregroundStyle(.white)
                Button {
                    Haptics.light()
                    onOpenSchede()
                } label: {
                    Text("Vai alle Schede")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(20)
        .fitnessCard(
            cornerRadius: 24,
            borderColor: AppTheme.accent.opacity(0.28)
        )
    }

    private var weeklyConsistencyCard: some View {
        Button {
            Haptics.light()
            isCalendarPresented = true
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Consistenza Settimanale")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Text("Calendario")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                }

                HStack(spacing: 0) {
                    ForEach(Array(homeStore.weeklyDaysStatus.enumerated()), id: \.offset) { _, day in
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .stroke(
                                        day.isToday ? AppTheme.accent.opacity(0.55) : Color.white.opacity(0.12),
                                        lineWidth: 4
                                    )
                                    .frame(width: 34, height: 34)
                                if day.isCompleted {
                                    Circle()
                                        .fill(AppTheme.accent)
                                        .frame(width: 34, height: 34)
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.black))
                                        .foregroundStyle(.black)
                                }
                            }
                            Text(day.label)
                                .font(.caption2.weight(day.isToday ? .black : .semibold))
                                .foregroundStyle(day.isToday ? AppTheme.accent : AppTheme.subtleText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(20)
            .fitnessCard()
        }
        .buttonStyle(.plain)
    }

    private var syncStatusBanner: some View {
        Button {
            Task {
                await syncManager.syncAll(
                    userId: userId,
                    schedeStore: schedeStore,
                    homeStore: homeStore,
                    historyStore: historyStore
                )
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: networkMonitor.isOnline ? "arrow.triangle.2.circlepath.circle.fill" : "icloud.slash.fill")
                    .font(.title3)
                    .foregroundStyle(networkMonitor.isOnline ? AppTheme.accent : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(networkMonitor.isOnline ? "Sincronizzazione in sospeso" : "Modalità Offline")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(syncManager.totalPendingCount > 0
                         ? "\(syncManager.totalPendingCount) elementi in coda offline · Tocca per inviare"
                         : "Puoi continuare ad allenarti offline.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }
                Spacer()
                if syncManager.isSyncing {
                    ProgressView().controlSize(.small).tint(AppTheme.accent)
                }
            }
            .padding(14)
            .fitnessCard(
                cornerRadius: 18,
                backgroundColor: AppTheme.card,
                borderColor: Color.orange.opacity(0.45)
            )
        }
        .buttonStyle(.plain)
    }

    private var recentSchedeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Le Tue Schede")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button(hasDraftScheda ? "Riprendi bozza" : "Nuova") {
                    Haptics.light()
                    isNewSchedaEditorPresented = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.accentLight)
                Text("·")
                    .foregroundStyle(AppTheme.subtleText)
                Button("Vedi tutte") {
                    onOpenSchede()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.accent)
            }

            if schedeStore.schede.isEmpty {
                HStack {
                    Image(systemName: "dumbbell.fill")
                        .foregroundStyle(AppTheme.subtleText)
                    Text(schedeStore.isLoading ? "Sincronizzazione schede..." : "Nessuna scheda disponibile")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                    Spacer()
                }
                .padding(18)
                .fitnessCard(cornerRadius: 18)
            } else {
                VStack(spacing: 10) {
                    ForEach(schedeStore.schede.prefix(4)) { scheda in
                        Button {
                            Haptics.light()
                            previewScheda = scheda
                        } label: {
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(AppTheme.accent.opacity(0.14))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: "figure.strengthtraining.traditional")
                                        .font(.title3)
                                        .foregroundStyle(AppTheme.accent)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(scheda.nome)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        Text("\(scheda.exercises.count) esercizi")
                                        if let folder = schedeStore.folderName(for: scheda.idScheda) {
                                            Text("· \(folder)")
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                            .padding(14)
                            .fitnessCard(cornerRadius: 18)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var formattedToday: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "EEEE d MMM"
        return formatter.string(from: Date()).capitalized
    }
}

private struct CheckpointBox: Identifiable {
    let id = "active-checkpoint"
    let value: ActiveWorkoutCheckpoint
}
