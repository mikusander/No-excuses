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

            if voiceCommands.isListening || voiceCommands.lastRecognizedCommand != nil {
                VStack {
                    voiceStatusPill
                        .padding(.top, 56)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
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
        .preferredColorScheme(.dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            voiceCommands.onCommand = { command in
                store.handleVoiceCommand(command)
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            voiceCommands.stopListening()
        }
        .onChange(of: store.isCompleted) { _, completed in
            if completed {
                voiceCommands.stopListening()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            store.handleScenePhaseChange(newPhase)
            if newPhase != .active {
                voiceCommands.stopListening()
            }
        }
        .sheet(isPresented: $isRepCounterPresented) {
            if let ex = store.currentExercise {
                RepCounterSheet(
                    exerciseName: ex.name,
                    targetReps: store.currentTargetRepsForRepCounter
                ) { recordedReps in
                    store.completeSetFromRepCounter(recordedReps: recordedReps)
                }
            }
        }
        .sheet(isPresented: $isOverviewPresented) {
            WorkoutOverviewSheet(store: store, schedeStore: schedeStore)
        }
        .sheet(isPresented: Binding(
            get: { noteSheetExerciseIndex != nil },
            set: { if !$0 { noteSheetExerciseIndex = nil } }
        )) {
            if let idx = noteSheetExerciseIndex, store.scheda.exercises.indices.contains(idx) {
                ExerciseNoteSheet(
                    exerciseName: store.scheda.exercises[idx].name,
                    initialNote: store.exerciseNote(at: idx)
                ) { updatedNote in
                    store.saveExerciseNote(at: idx, text: updatedNote)
                }
            }
        }
        .sheet(item: Binding(
            get: { store.pendingMaxRecordRequest },
            set: { if $0 == nil { store.dismissMaxPerformance() } }
        )) { request in
            MaxPerformanceSheet(request: request) { recorded in
                store.confirmMaxPerformance(value: recorded)
            }
        }
        .confirmationDialog(
            "Vuoi uscire dall'allenamento?",
            isPresented: $isExitConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Salva ed esci (riprendi più tardi)") {
                store.saveAndExit()
                onDismiss()
            }
            Button("Abbandona allenamento", role: .destructive) {
                store.abandonWorkout()
                onDismiss()
            }
            Button("Continua allenamento", role: .cancel) {}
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
        .background(.black.opacity(0.82), in: Capsule())
        .overlay(Capsule().strokeBorder(AppTheme.accent.opacity(0.45), lineWidth: 1))
    }
}
