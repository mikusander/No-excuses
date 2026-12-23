import Foundation
import Testing

@testable import No_Excuses

@MainActor
@Suite(.serialized)
struct Phase5Tests {
    @Test func realExerciseCompletionDoesNotMarkSkippedAsDone() {
        let ex0 = Exercise(id: "ex-0", type: .reps, name: "Panca", sets: 2, reps: 10, restSeconds: 0)
        let ex1 = Exercise(id: "ex-1", type: .reps, name: "Squat", sets: 2, reps: 10, restSeconds: 0)
        let ex2 = Exercise(id: "ex-2", type: .reps, name: "Trazioni", sets: 2, reps: 8, restSeconds: 0)
        let scheda = Scheda(idScheda: 10, nome: "Test Real", dataCreazione: "", exercises: [ex0, ex1, ex2])
        let store = ActiveWorkoutStore(userId: UUID().uuidString, scheda: scheda)
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }

        // Saltare da 0 a 2 non deve marcare 0 o 1 come completati
        store.jumpToExercise(2)
        #expect(store.completionStatus(at: 0) == .notStarted)
        #expect(store.completionStatus(at: 1) == .notStarted)
        #expect(store.completionStatus(at: 2) == .inProgress)
        #expect(store.completedExercisesCount == 0)

        // Completare davvero il set 1 dell'esercizio 0 lo rende parziale; completare anche il set 2 lo rende completato
        store.jumpToExercise(0)
        store.completePrimaryAction()
        #expect(store.isSlotCompleted(exerciseId: "ex-0", slot: 0))
        store.completePrimaryAction()
        #expect(store.completionStatus(at: 0) == .completed)
        #expect(store.completedExercisesCount == 1)

        // Toggle manuale sull'esercizio 1
        store.toggleExerciseCompleted(at: 1)
        #expect(store.completionStatus(at: 1) == .completed)
        #expect(store.completedExercisesCount == 2)

        // Checkpoint round-trip preserva lo stato reale
        let restored = ActiveWorkoutStore(userId: store.userId, checkpoint: store.makeCheckpoint())
        #expect(restored.completionStatus(at: 0) == .completed)
        #expect(restored.completionStatus(at: 1) == .completed)
        #expect(restored.isSlotCompleted(exerciseId: "ex-0", slot: 0))
        #expect(restored.completedExercisesCount == 2)
    }

    @Test func moveAndAddExerciseLivePreservesCurrentAndNotes() async {
        let ex0 = Exercise(id: "e0", type: .reps, name: "A", sets: 3, reps: 10, restSeconds: 60)
        let ex1 = Exercise(id: "e1", type: .reps, name: "B", sets: 3, reps: 10, restSeconds: 60)
        let ex2 = Exercise(id: "e2", type: .reps, name: "C", sets: 3, reps: 10, restSeconds: 60)
        let scheda = Scheda(idScheda: 20, nome: "Reorder", dataCreazione: "", exercises: [ex0, ex1, ex2])
        let store = ActiveWorkoutStore(userId: UUID().uuidString, scheda: scheda)
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }

        store.saveExerciseNote(at: 1, text: "Nota B")
        store.jumpToExercise(1)
        #expect(store.currentExercise?.id == "e1")

        // Sposta B (indice 1) alla fine
        store.moveExerciseLive(from: IndexSet(integer: 1), to: 3)
        #expect(store.scheda.exercises.map(\.id) == ["e0", "e2", "e1"])
        #expect(store.currentExercise?.id == "e1")
        #expect(store.currentExerciseIndex == 2)
        #expect(store.exerciseNote(at: 2) == "Nota B")
        #expect(store.exerciseNote(at: 1).isEmpty)

        // Aggiunta esercizio live
        let newEx = Exercise(id: "e3", type: .isometry, name: "Plank", sets: 2, durationSeconds: 45, restSeconds: 30)
        await store.addExerciseLive(
            newEx,
            persistToTemplate: false,
            schedeStore: SchedeStore(),
            syncManager: WorkoutSyncManager()
        )
        #expect(store.scheda.exercises.count == 4)
        #expect(store.scheda.exercises.last?.id == "e3")
        #expect(store.scheda.exercises.last?.orderIndex == 3)
    }

    @Test func upcomingRestDetailsContainsFullMetadata() {
        let ex0 = Exercise(
            id: "r0",
            type: .reps,
            name: "Panca Piana",
            sets: 3,
            reps: 8,
            restSeconds: 90,
            transitionRestSeconds: 60,
            weightKg: 70,
            instructionNote: "Scapole addotte"
        )
        let ex1 = Exercise(
            id: "r1",
            type: .superset,
            name: "Braccia SS",
            sets: 3,
            restSeconds: 60,
            subExercises: [
                SubExercise(name: "Curl", type: .reps, reps: 12, weightKg: 14),
                SubExercise(name: "Pushdown", type: .reps, reps: 15, weightKg: 25),
            ],
            instructionNote: "Controlla la negativa"
        )
        let scheda = Scheda(idScheda: 30, nome: "Rest Test", dataCreazione: "", exercises: [ex0, ex1])
        let store = ActiveWorkoutStore(userId: UUID().uuidString, scheda: scheda)
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }

        // Recupero tra set 1 e set 2
        store.completePrimaryAction()
        #expect(store.isResting)
        let betweenSets = store.upcomingRestDetails
        #expect(betweenSets.badge == "Prossimo Set")
        #expect(betweenSets.title == "Panca Piana")
        #expect(betweenSets.positionLabel == "Set 2 di 3")
        #expect(betweenSets.targetLabel == "8 reps")
        #expect(betweenSets.weightKg == 70)
        #expect(betweenSets.canEditWeight)
        #expect(betweenSets.instructionNote == "Scapole addotte")

        // Salta fino a fine esercizio 0 per entrare in pausa cambio esercizio
        store.skipRest()
        store.completePrimaryAction()  // set 2 -> rest
        store.skipRest()
        store.completePrimaryAction()  // set 3 -> transition rest
        #expect(store.isResting && store.pendingExerciseAdvance)
        let transition = store.upcomingRestDetails
        #expect(transition.badge == "Nuovo Esercizio")
        #expect(transition.title == "Braccia SS")
        #expect(transition.structureBadge == "SUPERSET")
        #expect(transition.subExercises.count == 2)
        #expect(transition.instructionNote == "Controlla la negativa")
    }
}
