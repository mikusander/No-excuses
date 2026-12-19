import SwiftUI
import UIKit

struct ActiveWorkoutView: View {
    let onDismiss: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(SchedeStore.self) private var schedeStore

    @State private var store: ActiveWorkoutStore
    @State private var isOverviewPresented = false
    @State private var noteSheetExerciseIndex: Int?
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
                            onExitTap: { isExitConfirmationPresented = true },
                            onOverviewTap: { isOverviewPresented = true },
                            onNoteTap: { noteSheetExerciseIndex = store.currentExerciseIndex },
                            onInstructionTap: { isInstructionAlertPresented = true }
                        )
                    } else {
                        ActiveWorkoutPortraitView(
                            store: store,
                            onExitTap: { isExitConfirmationPresented = true },
                            onOverviewTap: { isOverviewPresented = true },
                            onNoteTap: { noteSheetExerciseIndex = store.currentExerciseIndex },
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
        .preferredColorScheme(.dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: scenePhase) { _, newPhase in
            store.handleScenePhaseChange(newPhase)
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
}
