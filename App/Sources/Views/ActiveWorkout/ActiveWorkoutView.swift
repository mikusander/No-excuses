import SwiftUI
import UIKit

struct ActiveWorkoutView: View {
    let onDismiss: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(AppPreferences.self) private var preferences

    @State private var store: ActiveWorkoutStore
    @State private var voiceCommands = WorkoutVoiceCommandManager()
    @State private var isOverviewPresented = false
    @State private var noteSheetExerciseIndex: Int?
    @State private var isRepCounterPresented = false
    @State private var isExitConfirmationPresented = false
    @State private var isInstructionAlertPresented = false
    @State private var quickWeightContext: QuickWeightContext?
    @State private var persistWeightToTemplate = false
    @State private var audioToastText: String?
    @State private var audioToastTask: Task<Void, Never>?

    private enum QuickWeightContext: Identifiable {
        case current
        case upcoming

        var id: String {
            switch self {
            case .current: return "current"
            case .upcoming: return "upcoming"
            }
        }
    }

    init(userId: String, scheda: Scheda, onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
        self._store = State(initialValue: ActiveWorkoutStore(userId: userId, scheda: scheda))
    }

    init(userId: String, checkpoint: ActiveWorkoutCheckpoint, onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
        self._store = State(initialValue: ActiveWorkoutStore(userId: userId, checkpoint: checkpoint))
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            if store.isCompleted {
                WorkoutCelebrationView(store: store) {
                    onDismiss()
                }
            } else {
                GeometryReader { proxy in
                    if proxy.size.width > proxy.size.height {
                        ActiveWorkoutLandscapeView(
                            store: store,
                            voiceCommands: voiceCommands,
                            onExitTap: { isExitConfirmationPresented = true },
                            onOverviewTap: { isOverviewPresented = true },
                            onNoteTap: { noteSheetExerciseIndex = store.currentExerciseIndex },
                            onRepCounterTap: { isRepCounterPresented = true },
                            onInstructionTap: { isInstructionAlertPresented = true },
                            onWeightTap: {
                                persistWeightToTemplate = false
                                quickWeightContext = .current
                            },
                            onUpcomingWeightTap: {
                                persistWeightToTemplate = false
                                quickWeightContext = .upcoming
                            },
                            onAudioModeCycled: showAudioToast
                        )
                    } else {
                        ActiveWorkoutPortraitView(
                            store: store,
                            voiceCommands: voiceCommands,
                            onExitTap: { isExitConfirmationPresented = true },
                            onOverviewTap: { isOverviewPresented = true },
                            onNoteTap: { noteSheetExerciseIndex = store.currentExerciseIndex },
                            onRepCounterTap: { isRepCounterPresented = true },
                            onInstructionTap: { isInstructionAlertPresented = true },
                            onWeightTap: {
                                persistWeightToTemplate = false
                                quickWeightContext = .current
                            },
                            onUpcomingWeightTap: {
                                persistWeightToTemplate = false
                                quickWeightContext = .upcoming
                            },
                            onAudioModeCycled: showAudioToast
                        )
                    }
                }
            }

            if store.isSavingWorkout {
                ZStack {
                    Color.black.opacity(0.65).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(AppTheme.accent)
                            .controlSize(.large)
                        Text("Salvataggio allenamento...")
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    .padding(24)
                    .fitnessCard(cornerRadius: 20)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 6) {
            VStack(spacing: 6) {
                if let toast = audioToastText {
                    toastPill(icon: WorkoutAudioManager.shared.audioMode.systemImage, text: toast, color: AppTheme.accent)
                }
                if let resetToast = store.timerResetToastText {
                    toastPill(icon: "arrow.counterclockwise", text: resetToast, color: AppTheme.Semantic.rest)
                }
                if voiceCommands.isListening || voiceCommands.lastRecognizedCommand != nil {
                    voiceStatusPill
                }
            }
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.2), value: audioToastText)
            .animation(.easeInOut(duration: 0.2), value: store.timerResetToastText)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            PhoneOrientationDelegate.allowLandscape(true)
            store.start()
            UIApplication.shared.isIdleTimerDisabled = preferences.keepScreenAwakeDuringWorkout
            let session = store
            voiceCommands.onCommand = { [weak session] command in
                session?.handleVoiceCommand(command)
            }
        }
        .onDisappear {
            PhoneOrientationDelegate.allowLandscape(false)
            UIApplication.shared.isIdleTimerDisabled = false
            audioToastTask?.cancel()
            voiceCommands.onCommand = nil
            voiceCommands.stopListening()
        }
        .onChange(of: store.isCompleted) { _, completed in
            if completed {
                PhoneOrientationDelegate.allowLandscape(false)
                voiceCommands.stopListening()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            store.handleScenePhaseChange(newPhase)
            if newPhase == .background {
                voiceCommands.stopListening()
            }
        }
        .sheet(item: $quickWeightContext) { context in
            let isUpcoming = context == .upcoming
            let info = quickWeightInfo(isUpcoming: isUpcoming)
            QuickWeightEditSheet(
                exerciseName: info.name,
                initialWeightKg: info.weightKg,
                showTemplateToggle: $persistWeightToTemplate
            ) { newWeight in
                Task {
                    await store.updateWeightLive(
                        newWeight,
                        isUpcoming: isUpcoming,
                        persistToTemplate: persistWeightToTemplate,
                        schedeStore: schedeStore,
                        syncManager: syncManager
                    )
                }
            }
        }
        .sheet(isPresented: $isRepCounterPresented) {
            if let profile = store.repCounterProfile, let exercise = store.currentExercise {
                let setIndex = store.currentSetIndex
                let exerciseIndex = store.currentExerciseIndex
                RepCounterSheet(
                    exerciseName: exercise.name,
                    targetReps: exercise.reps,
                    profile: profile
                ) { recordedReps in
                    guard store.currentExerciseIndex == exerciseIndex, store.currentSetIndex == setIndex else { return }
                    store.completeSetFromRepCounter(recordedReps: recordedReps)
                }
            }
        }
        .sheet(isPresented: $isOverviewPresented) {
            WorkoutOverviewSheet(store: store, schedeStore: schedeStore)
        }
        .sheet(
            isPresented: Binding(
                get: { noteSheetExerciseIndex != nil },
                set: { if !$0 { noteSheetExerciseIndex = nil } }
            )
        ) {
            if let idx = noteSheetExerciseIndex, store.scheda.exercises.indices.contains(idx) {
                ExerciseNoteSheet(
                    exerciseName: store.scheda.exercises[idx].name,
                    initialNote: store.exerciseNote(at: idx)
                ) { updatedNote in
                    store.saveExerciseNote(at: idx, text: updatedNote)
                }
            }
        }
        .sheet(
            item: Binding(
                get: { store.pendingMaxRecordRequest },
                set: { if $0 == nil { store.dismissMaxPerformance() } }
            )
        ) { request in
            MaxPerformanceSheet(
                request: request,
                previousRecordLabel: previousMaxRecordLabel(for: request)
            ) { recorded in
                store.confirmMaxPerformance(value: recorded)
            }
        }
        .confirmationDialog("Registrare l’intera scheda come completata?", isPresented: $store.confirmFinish, titleVisibility: .visible) {
            Button("Termina e salva") { Task { await store.finishWorkoutNow() } }
            Button("Continua", role: .cancel) {}
        }
        .confirmationDialog(
            "Vuoi uscire dall'allenamento?",
            isPresented: $isExitConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Salva ed esci (riprendi più tardi)") {
                if store.saveAndExit() { onDismiss() }
            }
            Button("Termina e salva l’intera scheda") { store.confirmFinish = true }
            Button("Abbandona allenamento", role: .destructive) {
                store.abandonWorkout()
                onDismiss()
            }
            Button("Continua allenamento", role: .cancel) {}
        }
        .alert(
            "Attenzione",
            isPresented: Binding(
                get: { store.operationError != nil || voiceCommands.errorMessage != nil },
                set: {
                    if !$0 {
                        store.operationError = nil
                        voiceCommands.errorMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.operationError ?? voiceCommands.errorMessage ?? "")
        }
        .alert(
            store.currentExercise?.name ?? "Note Tecniche",
            isPresented: $isInstructionAlertPresented
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.currentExercise?.instructionNote ?? "")
        }
    }

    private func quickWeightInfo(isUpcoming: Bool) -> (name: String, weightKg: Double?) {
        if isUpcoming && store.isResting {
            let details = store.upcomingRestDetails
            return (details.title, details.weightKg)
        }
        guard let ex = store.currentExercise else { return ("Esercizio", nil) }
        switch ex.type {
        case .pyramid:
            return (ex.name, store.currentPyramidStep?.weightKg ?? ex.weightKg)
        case .superset:
            return (store.currentSubExercise?.name ?? ex.name, store.currentSubExercise?.weightKg ?? ex.weightKg)
        default:
            return (ex.name, ex.weightKg)
        }
    }

    private func previousMaxRecordLabel(for request: MaxRecordRequest) -> String? {
        let key = WorkoutNoteParser.normalizeName(request.exerciseName)
        guard !key.isEmpty else { return nil }
        guard let series = historyStore.exerciseTrends.first(where: { $0.id == key }) else { return nil }
        switch request.metric {
        case .reps:
            guard let best = series.points.map(\.bestSingleSetReps).max(), best > 0 else { return nil }
            return "\(best) rep"
        case .durationSeconds:
            guard series.prDurationSeconds > 0 else { return nil }
            return formatDuration(series.prDurationSeconds)
        }
    }

    private func showAudioToast(_ mode: AudioMode) {
        audioToastTask?.cancel()
        audioToastText = "Audio: \(mode.title)"
        audioToastTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            audioToastText = nil
        }
    }

    private func toastPill(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(color)
            Text(text)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .liquidGlassPill(tint: color)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var voiceStatusPill: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(voiceCommands.lastRecognizedCommand != nil ? AppTheme.Semantic.success : AppTheme.Semantic.danger)
                .frame(width: 8, height: 8)
            Text(voiceCommands.lastRecognizedCommand ?? "In ascolto: \"Fatto\", \"Salta\", \"+Tempo\"...")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .liquidGlassPill(interactive: false)
    }
}
