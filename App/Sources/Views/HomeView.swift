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
    @Environment(AppDeepLinkRouter.self) private var deepLinkRouter
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.tabReselectToken) private var tabReselectToken

    @State private var isCalendarPresented = false
    @State private var isFreeModePresented = false
    @State private var isReportPresented = false
    @State private var previewScheda: Scheda?
    @State private var resumedCheckpoint: ActiveWorkoutCheckpoint?
    @State private var directLaunchScheda: Scheda?
    @State private var isNewSchedaEditorPresented = false
    @State private var hasNewSchedaDraft = false
    @State private var resumeError = false
    @State private var isDiscardAlertPresented = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            homeHeader
                                .id("home-top")

                            if !networkMonitor.isOnline || syncManager.totalPendingCount > 0 {
                                SyncStatusBanner(userId: userId)
                            }

                            // Se c'è una sessione in sospeso, mostra SOLO il banner Riprendi
                            if let checkpoint = homeStore.activeCheckpoint {
                                activeWorkoutBanner(checkpoint)
                            } else {
                                quickStartHeroCard
                            }

                            weeklyConsistencyCard

                            bentoGridSection
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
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
                        hasNewSchedaDraft = WorkoutDraftStore.hasDraft(userId: userId)
                    }
                    .onChange(of: tabReselectToken) { _, _ in
                        withAnimation(.easeOut(duration: 0.25)) {
                            scrollProxy.scrollTo("home-top", anchor: .top)
                        }
                    }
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
            .sheet(isPresented: $isReportPresented) {
                PeriodicReportSheet()
            }
            .sheet(item: $previewScheda) { scheda in
                SchedaPreviewSheet(userId: userId, initialScheda: scheda)
            }
            .sheet(
                isPresented: $isNewSchedaEditorPresented,
                onDismiss: {
                    hasNewSchedaDraft = WorkoutDraftStore.hasDraft(userId: userId)
                }
            ) {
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
                    refreshAfterWorkoutDismiss()
                }
                .environment(schedeStore)
            }
            .fullScreenCover(item: $directLaunchScheda) { scheda in
                ActiveWorkoutView(userId: userId, scheda: scheda) {
                    directLaunchScheda = nil
                    refreshAfterWorkoutDismiss()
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
                hasNewSchedaDraft = WorkoutDraftStore.hasDraft(userId: userId)
                handlePendingDeepLink()
            }
            .onChange(of: deepLinkRouter.pendingRoute, initial: true) { _, _ in
                handlePendingDeepLink()
            }
            .onChange(of: schedeStore.schede.count) { _, _ in
                handlePendingDeepLink()
            }
        }
    }

    private func refreshAfterWorkoutDismiss() {
        Task {
            await historyStore.loadAndSync(userId: userId)
            homeStore.updateDashboard(
                userId: userId,
                history: historyStore.runs,
                schede: schedeStore.schede,
                folderState: schedeStore.folderState
            )
        }
    }

    private func handlePendingDeepLink() {
        guard let route = deepLinkRouter.pendingRoute else { return }
        switch route {
        case .calendar:
            isCalendarPresented = true
            deepLinkRouter.consumeRoute()
        case .report:
            isReportPresented = true
            deepLinkRouter.consumeRoute()
        case .scheda(let id):
            if let scheda = schedeStore.schede.first(where: { $0.idScheda == id }) {
                previewScheda = scheda
                deepLinkRouter.consumeRoute()
            }
        case .home:
            deepLinkRouter.consumeRoute()
        case .authCallback:
            break
        }
    }

    // MARK: - 1. HomeHeader compatto

    private var homeHeader: some View {
        HStack(alignment: .center, spacing: 12) {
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

            Spacer(minLength: 4)

            Button {
                Haptics.light()
                isCalendarPresented = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                    Text("\(homeStore.weeklyActiveDaysCount)/\(preferences.weeklyGoalDays)")
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(.white)
                    Text("sett.")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .liquidGlassPill(interactive: false)
            }
            .pressScaleButtonStyle()
            .accessibilityLabel(
                "Questa settimana: \(homeStore.weeklyActiveDaysCount) di \(preferences.weeklyGoalDays) allenamenti. Apri calendario."
            )
        }
    }

    // MARK: - 2. ActiveWorkoutBanner

    private func activeWorkoutBanner(_ checkpoint: ActiveWorkoutCheckpointMeta) -> some View {
        let totalEx = max(1, checkpoint.totalExercises)
        let progress = checkpoint.progressFraction ?? min(1.0, max(0.0, Double(checkpoint.currentExerciseIndex) / Double(totalEx)))
        let percent = Int((progress * 100).rounded())

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 8, height: 8)
                    Text("Workout in corso")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accent)

                    if let elapsed = checkpoint.elapsedWorkoutSeconds, elapsed > 0 {
                        Text("· \(formatDurationCompact(elapsed))")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(AppTheme.subtleText)
                    }
                }
                Spacer()
                Button {
                    Haptics.light()
                    isDiscardAlertPresented = true
                } label: {
                    Label("Scarta", systemImage: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.Semantic.danger)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .liquidGlassPill(tint: AppTheme.Semantic.danger)
                }
                .pressScaleButtonStyle()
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
                    Text("Esercizio \(checkpoint.currentExerciseIndex + 1) di \(totalEx)")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: progress)
                    .tint(AppTheme.accent)
                HStack {
                    Text("Esercizio \(checkpoint.currentExerciseIndex + 1) di \(totalEx)")
                    Spacer()
                    Text("\(percent)%")
                        .monospacedDigit()
                        .fontWeight(.bold)
                        .foregroundStyle(AppTheme.accentLight)
                }
                .font(.caption2)
                .foregroundStyle(AppTheme.subtleText)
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
                    .frame(minHeight: AppTheme.ButtonHeight.primary - 12)
            }
            .applePrimaryButtonStyle()
        }
        .padding(20)
        .heroFitnessCard(cornerRadius: 26, glowColor: AppTheme.accent)
    }

    // MARK: - 3. QuickStartHeroCard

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
                VStack(alignment: .leading, spacing: 5) {
                    Text(scheda.nome)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)

                    let durationPart = scheda.estimatedDurationLabel.isEmpty ? "" : " · \(scheda.estimatedDurationLabel)"
                    Text("\(scheda.exercises.count) esercizi\(durationPart)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.accentLight)
                        .lineLimit(1)

                    Text(homeStore.recommendedSequenceLabel ?? homeStore.recommendedReason)
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    Button {
                        Haptics.medium()
                        directLaunchScheda = scheda
                    } label: {
                        Label("Avvia", systemImage: "play.fill")
                            .font(.headline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                    }
                    .applePrimaryButtonStyle()
                    .disabled(scheda.exercises.isEmpty)

                    Button {
                        Haptics.light()
                        previewScheda = scheda
                    } label: {
                        Label("Anteprima", systemImage: "eye")
                            .font(.subheadline.weight(.bold))
                            .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                            .padding(.horizontal, 6)
                    }
                    .appleSecondaryButtonStyle()
                }
            } else if schedeStore.isLoading || syncManager.isSyncing {
                ProgressView("Caricamento schede…")
            } else if let error = schedeStore.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(AppTheme.Semantic.warning)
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
                        .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                }
                .applePrimaryButtonStyle()
            }
        }
        .padding(20)
        .heroFitnessCard(cornerRadius: 26, glowColor: AppTheme.accent)
    }

    // MARK: - 4. WeeklyConsistencyCard

    private var weeklyConsistencyCard: some View {
        Button {
            Haptics.light()
            isCalendarPresented = true
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    Text("Questa settimana")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(homeStore.weeklyActiveDaysCount)/\(preferences.weeklyGoalDays)")
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                    if homeStore.weeklyDurationSeconds > 0 {
                        Text("· \(formatDurationCompact(homeStore.weeklyDurationSeconds))")
                            .font(.caption.monospacedDigit().weight(.medium))
                            .foregroundStyle(AppTheme.subtleText)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.subtleText)
                }

                HStack(spacing: 0) {
                    ForEach(homeStore.weeklyDaysStatus) { day in
                        VStack(spacing: 8) {
                            dayCircle(day)
                            Text(day.label)
                                .font(.caption2.weight(day.isToday ? .bold : .medium))
                                .foregroundStyle(
                                    day.isToday
                                        ? AppTheme.accent
                                        : (day.isFuture ? AppTheme.subtleText.opacity(0.55) : AppTheme.subtleText)
                                )
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(18)
            .fitnessCard(cornerRadius: 24)
        }
        .pressScaleButtonStyle()
    }

    @ViewBuilder
    private func dayCircle(_ day: WeeklyDayStatus) -> some View {
        if day.isCompleted {
            ZStack {
                Circle()
                    .fill(AppTheme.accent)
                    .frame(width: 34, height: 34)
                Image(systemName: "checkmark")
                    .font(.caption.weight(.black))
                    .foregroundStyle(.black)
            }
        } else if day.isToday {
            Circle()
                .fill(AppTheme.accent.opacity(0.12))
                .frame(width: 34, height: 34)
                .overlay(
                    Circle()
                        .strokeBorder(AppTheme.accent, lineWidth: 3)
                )
        } else if day.isFuture {
            Circle()
                .strokeBorder(
                    Color.white.opacity(0.16),
                    style: StrokeStyle(lineWidth: 1.75, dash: [3, 3])
                )
                .frame(width: 34, height: 34)
        } else {
            Circle()
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 2)
                .frame(width: 34, height: 34)
        }
    }

    // MARK: - 5. BentoGrid 2x2

    private var bentoGridSection: some View {
        let monthCount = homeStore.currentMonthSessionsCount
        let monthDuration = homeStore.currentMonthDurationSeconds
        let reportSubtitle: String = {
            guard monthCount > 0 else { return "Analisi e record" }
            let label = monthCount == 1 ? "sessione" : "sessioni"
            if monthDuration > 0 {
                return "\(monthCount) \(label) · \(formatDurationCompact(monthDuration))"
            }
            return "\(monthCount) \(label)"
        }()

        return LazyVGrid(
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
                    subtitle: homeStore.recommendedFolderName.map { "Cartella: \($0)" } ?? "Allenamento guidato"
                )
            }
            .pressScaleButtonStyle()

            bentoTile(
                icon: "bolt.fill",
                color: AppTheme.Semantic.warning,
                eyebrow: "Libero",
                title: "Free Mode",
                subtitle: "Contatore e recupero"
            ) {
                Haptics.light()
                isFreeModePresented = true
            }

            bentoTile(
                icon: "chart.bar.xaxis",
                color: AppTheme.Semantic.info,
                eyebrow: "Questo mese",
                title: "Report",
                subtitle: reportSubtitle
            ) {
                Haptics.light()
                isReportPresented = true
            }

            bentoTile(
                icon: hasNewSchedaDraft ? "doc.text.fill" : "plus.circle.fill",
                color: hasNewSchedaDraft ? AppTheme.Semantic.warning : AppTheme.Semantic.success,
                eyebrow: hasNewSchedaDraft ? "Bozza pronta" : "Crea",
                title: "Nuova Scheda",
                subtitle: hasNewSchedaDraft ? "Riprendi bozza" : "Editor allenamenti"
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
        .pressScaleButtonStyle()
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
