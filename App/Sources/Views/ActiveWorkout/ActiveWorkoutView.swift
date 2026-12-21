import SwiftUI
import UIKit

struct ActiveWorkoutView: View {
    let onDismiss: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(SchedeStore.self) private var schedeStore

    @State private var store: ActiveWorkoutStore
    @State private var voiceCommands = WorkoutVoiceCommandManager()
    @State private var isOverviewPresented = false
    @State private var noteSheetExerciseIndex: Int?
    @State private var isRepCounterPresented = false
    @State private var isExitConfirmationPresented = false
    @State private var isInstructionAlertPresented = false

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
                            onInstructionTap: { isInstructionAlertPresented = true }
                        )
                    } else {
                        ActiveWorkoutPortraitView(
                            store: store,
                            voiceCommands: voiceCommands,
                            onExitTap: { isExitConfirmationPresented = true },
                            onOverviewTap: { isOverviewPresented = true },
                            onNoteTap: { noteSheetExerciseIndex = store.currentExerciseIndex },
                            onRepCounterTap: { isRepCounterPresented = true },
                            onInstructionTap: { isInstructionAlertPresented = true }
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
        .safeAreaInset(edge: .top, spacing: 0) {
            if voiceCommands.isListening || voiceCommands.lastRecognizedCommand != nil {
                voiceStatusPill.allowsHitTesting(false)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            PhoneOrientationDelegate.allowLandscape(true)
            store.start()
            UIApplication.shared.isIdleTimerDisabled = true
            let session = store
            voiceCommands.onCommand = { [weak session] command in
                session?.handleVoiceCommand(command)
            }
        }
        .onDisappear {
            PhoneOrientationDelegate.allowLandscape(false)
            UIApplication.shared.isIdleTimerDisabled = false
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
            MaxPerformanceSheet(request: request) { recorded in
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

    private var voiceStatusPill: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(voiceCommands.lastRecognizedCommand != nil ? Color.green : Color.red)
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
