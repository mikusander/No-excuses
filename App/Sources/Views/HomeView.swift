import SwiftUI

struct HomeView: View {
    let userId: String
    var onSelectTab: (MainTabView.AppTab) -> Void = { _ in }
    @Environment(\.dynamicTypeSize) private var typeSize

    @Environment(AuthStore.self) private var authStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(NetworkMonitor.self) private var networkMonitor

    @State private var isCalendarPresented = false
    @State private var isFreeModePresented = false
    @State private var previewScheda: Scheda?
    @State private var resumedCheckpoint: ActiveWorkoutCheckpoint?
    @State private var isNewSchedaEditorPresented = false
    @State private var resumeError = false
    @State private var isDiscardAlertPresented = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        homeHeader

                        if !networkMonitor.isOnline || syncManager.totalPendingCount > 0 {
                            SyncStatusBanner(userId: userId)
                        }

                        // Come nella web app: se c'è una sessione in sospeso, mostra SOLO il banner Riprendi
                        if let checkpoint = homeStore.activeCheckpoint {
                            activeWorkoutBanner(checkpoint)
                        } else {
                            quickStartHeroCard
                        }

                        weeklyConsistencyCard

                        bentoGridSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
                }
                .modifier(PhoneBarScroll())
                .refreshable {
                    await syncManager.syncAll(
                        userId: userId,
                        schedeStore: schedeStore,
                        homeStore: homeStore,
                        historyStore: historyStore
                    )
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $isCalendarPresented) {
                MonthlyCalendarSheet(
                    userId: userId,
                    activeDateKeys: homeStore.activeDateKeys,
                    runs: homeStore.recentRuns
                )
            }
            .sheet(isPresented: $isFreeModePresented) {
                FreeModeView()
            }
            .sheet(item: $previewScheda) { scheda in
                SchedaPreviewSheet(userId: userId, initialScheda: scheda)
            }
            .sheet(isPresented: $isNewSchedaEditorPresented) {
                WorkoutEditorView(userId: userId)
            }
            .fullScreenCover(
                item: Binding(
                    get: { resumedCheckpoint.map { CheckpointBox(value: $0) } },
                    set: { if $0 == nil { resumedCheckpoint = nil } }
                )
            ) { box in
                ActiveWorkoutView(userId: userId, checkpoint: box.value) {
                    resumedCheckpoint = nil
                    Task {
                        await historyStore.loadAndSync(userId: userId)
                        homeStore.updateDashboard(
                            userId: userId, history: historyStore.runs,
                            schede: schedeStore.schede, folderState: schedeStore.folderState)
                    }
                }
                .environment(schedeStore)
            }
            .confirmationDialog(
                "Scartare l'allenamento in sospeso?",
                isPresented: $isDiscardAlertPresented,
                titleVisibility: .visible
            ) {
                Button("Scarta sessione", role: .destructive) {
                    WorkoutCheckpointStore.clear(userId: userId)
                    homeStore.activeCheckpoint = nil
                    Haptics.success()
                }
                Button("Continua workout", role: .cancel) {}
            }
            .alert("Sessione non disponibile", isPresented: $resumeError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Il salvataggio locale non è leggibile.")
            }
            .onAppear {
                syncManager.refreshCounts(userId: userId)
            }
        }
    }

    // MARK: - 1. HomeHeader (fedele a HomeHeader.tsx)

    private var homeHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 10) {
                    Image(systemName: "flame.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                        .frame(width: 34, height: 34)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                        )
                    Text("NO EXCUSES")
                        .font(.subheadline.weight(.black))
                        .tracking(1.2)
                        .foregroundStyle(.white)
                }

                Spacer()

                Button {
                    Haptics.light()
                    isCalendarPresented = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "flame.fill")
                            .font(.subheadline)
                            .foregroundStyle(homeStore.streakDays > 0 ? AppTheme.accent : AppTheme.subtleText)
                        Text("\(homeStore.streakDays)")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(.white)
                        Text("gg")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppTheme.subtleText)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .liquidGlassPill(interactive: false)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Serie attiva: \(homeStore.streakDays) giorni. Apri calendario.")
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(formattedTodayUppercase)
                    .font(.caption.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(AppTheme.subtleText)
                HStack(spacing: 0) {
                    Text("\(greetingText), ")
                        .foregroundStyle(.white)
                    Text(authStore.displayName)
                        .foregroundStyle(AppTheme.accent)
                }
                .font(.title.weight(.black))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
        }
    }

    // MARK: - 2. ActiveWorkoutBanner (fedele a ActiveWorkoutBanner.tsx)

    private func activeWorkoutBanner(_ checkpoint: ActiveWorkoutCheckpointMeta) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 8, height: 8)
                    Text("Workout in corso")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                }
                Spacer()
                Button {
                    Haptics.light()
                    isDiscardAlertPresented = true
                } label: {
                    Label("Scarta", systemImage: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .liquidGlassPill(tint: .red)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(checkpoint.workoutName)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                if let exName = checkpoint.currentExerciseName, let setIdx = checkpoint.currentSetIndex {
                    let setDetail = checkpoint.totalSets.map { $0 > 0 ? " di \($0)" : "" } ?? ""
                    Text("Esercizio: \(exName) · Set \(setIdx + 1)\(setDetail)")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                } else {
                    Text("Esercizio \(checkpoint.currentExerciseIndex + 1) di \(max(1, checkpoint.totalExercises))")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                }
            }

            Button {
                Haptics.medium()
                if let full = WorkoutCheckpointStore.loadCheckpoint(userId: userId) {
                    resumedCheckpoint = full
                } else {
                    homeStore.activeCheckpoint = nil
                    resumeError = true
                }
            } label: {
                Label("Riprendi Allenamento", systemImage: "play.fill")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .applePrimaryButtonStyle()
        }
        .padding(20)
        .fitnessCard(
            cornerRadius: 26,
            backgroundColor: AppTheme.card,
            borderColor: AppTheme.accent.opacity(0.42)
        )
    }

    // MARK: - 3. QuickStartHeroCard (fedele a QuickStartHeroCard.tsx)

    private var quickStartHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                if homeStore.recommendedIsNextInSequence {
                    Label(
                        "Prossimo in: \(homeStore.recommendedFolderName ?? "Cartella")",
                        systemImage: "folder.fill"
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppTheme.accent.opacity(0.16), in: Capsule())
                } else {
                    Label("Avvio rapido", systemImage: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                }
                Spacer(minLength: 4)
                if let lastDate = homeStore.recommendedLastDateLabel {
                    Text(lastDate)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                }
            }

            if let scheda = homeStore.recommendedScheda {
                VStack(alignment: .leading, spacing: 4) {
                    Text(scheda.nome)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(homeStore.recommendedSequenceLabel ?? homeStore.recommendedReason)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                }

                Button {
                    Haptics.medium()
                    previewScheda = scheda
                } label: {
                    Label(
                        homeStore.recommendedIsNextInSequence ? "Inizia Prossimo Workout" : "Allenati Subito",
                        systemImage: "play.fill"
                    )
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .applePrimaryButtonStyle()
            } else if schedeStore.isLoading || syncManager.isSyncing {
                ProgressView("Caricamento schede…")
            } else if let error = schedeStore.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else {
                Text("Nessuna scheda ancora salvata")
                    .font(.headline)
                    .foregroundStyle(.white)
                Button {
                    Haptics.light()
                    isNewSchedaEditorPresented = true
                } label: {
                    Label("Crea Prima Scheda", systemImage: "plus")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .applePrimaryButtonStyle()
            }
        }
        .padding(20)
        .fitnessCard(
            cornerRadius: 26,
            borderColor: AppTheme.accent.opacity(0.24)
        )
    }

    // MARK: - 4. WeeklyConsistencyBar (fedele a WeeklyConsistencyBar.tsx)

    private var weeklyConsistencyCard: some View {
        Button {
            Haptics.light()
            isCalendarPresented = true
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Questa settimana")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.subtleText)
                }

                HStack(spacing: 0) {
                    ForEach(Array(homeStore.weeklyDaysStatus.enumerated()), id: \.offset) { _, day in
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .stroke(
                                        day.isToday ? AppTheme.accent.opacity(0.6) : Color.white.opacity(0.12),
                                        lineWidth: 3.5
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
                                .font(.caption2.weight(day.isToday ? .bold : .medium))
                                .foregroundStyle(day.isToday ? AppTheme.accent : AppTheme.subtleText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(18)
            .fitnessCard(cornerRadius: 24)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 5. BentoGrid 2x2 (fedele a BentoGrid.tsx)

    private var bentoGridSection: some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: AppTheme.Spacing.regular),
                count: typeSize.isAccessibilitySize ? 1 : 2
            ),
            spacing: AppTheme.Spacing.regular
        ) {
            NavigationLink {
                SelectWorkoutView(userId: userId)
            } label: {
                bentoTileContent(
                    icon: "dumbbell.fill",
                    color: AppTheme.accent,
                    eyebrow: schedeStore.schede.isEmpty ? "Programma" : "\(schedeStore.schede.count) pronte",
                    title: "Scegli Scheda",
                    subtitle: "Allenamento guidato"
                )
            }
            .buttonStyle(.plain)

            bentoTile(
                icon: "bolt.fill",
                color: .yellow,
                eyebrow: "Libero",
                title: "Free Mode",
                subtitle: "Contatore e recupero"
            ) {
                Haptics.light()
                isFreeModePresented = true
            }

            bentoTile(
                icon: "clock.arrow.trianglehead.counterclockwise.rotate.90",
                color: .blue,
                eyebrow: "Sessioni",
                title: "Storico",
                subtitle: "Registro e progressi"
            ) {
                Haptics.light()
                onSelectTab(.storico)
            }

            bentoTile(
                icon: "plus.circle.fill",
                color: .green,
                eyebrow: "Crea",
                title: "Nuova Scheda",
                subtitle: "Editor allenamenti"
            ) {
                Haptics.light()
                isNewSchedaEditorPresented = true
            }
        }
    }

    private func bentoTile(
        icon: String,
        color: Color,
        eyebrow: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            bentoTileContent(icon: icon, color: color, eyebrow: eyebrow, title: title, subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }

    private func bentoTileContent(
        icon: String,
        color: Color,
        eyebrow: String,
        title: String,
        subtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: icon)
                    .font(.body.weight(.bold))
                    .foregroundStyle(color)
                    .frame(width: 40, height: 40)
                    .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.subtleText.opacity(0.6))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(eyebrow.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(color)
                    .lineLimit(1)
                Text(title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.subtleText)
                    .lineLimit(1)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .fitnessCard(cornerRadius: 24)
    }

    // MARK: - Helpers

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour >= 5 && hour < 12 { return "Buongiorno" }
        if hour >= 12 && hour < 18 { return "Buon pomeriggio" }
        return "Buonasera"
    }

    private var formattedTodayUppercase: String {
        Date().formatted(.dateTime.locale(Locale(identifier: "it_IT")).weekday(.wide).day().month(.wide)).uppercased()
    }
}

private struct CheckpointBox: Identifiable {
    let id = "active-checkpoint"
    let value: ActiveWorkoutCheckpoint
}
