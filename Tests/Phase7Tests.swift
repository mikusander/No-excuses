import Foundation
import Testing

@testable import No_Excuses

@MainActor
@Suite(.serialized)
struct Phase7Tests {
    @Test func sharedWidgetSnapshotDecodesLegacyAndComputesGoalAndDeepLink() throws {
        // Legacy JSON privo di weeklyGoalDays
        let timestamp: TimeInterval = 1_780_000_000
        let legacyDict: [String: Any] = [
            "streakDays": 5,
            "weeklyCompletedDays": [true, false, true, false, true, false, false],
            "recommendedSchedaId": 42,
            "recommendedSchedaName": "Upper Body",
            "updatedAt": timestamp,
        ]
        let legacyData = try JSONSerialization.data(withJSONObject: legacyDict)
        let decoded = try JSONDecoder().decode(SharedWidgetSnapshot.self, from: legacyData)

        #expect(decoded.weeklyGoalDays == 4)
        #expect(decoded.weeklyCompletedCount == 3)
        #expect(decoded.clampedWeeklyGoalDays == 4)
        #expect(abs(decoded.weeklyGoalProgress - 0.75) < 0.001)
        #expect(decoded.isWeeklyGoalMet == false)
        #expect(decoded.widgetDeepLinkURL.absoluteString == "noexcuses://scheda/42")

        // Obiettivo raggiunto + assenza scheda consigliata -> deep link calendario
        let metSnapshot = SharedWidgetSnapshot(
            streakDays: 2,
            weeklyCompletedDays: [true, true, true, true, false, false, false],
            weeklyGoalDays: 3,
            recommendedSchedaId: nil,
            recommendedSchedaName: nil,
            updatedAt: Date()
        )
        #expect(metSnapshot.weeklyCompletedCount == 4)
        #expect(metSnapshot.weeklyGoalProgress == 1.0)
        #expect(metSnapshot.isWeeklyGoalMet == true)
        #expect(metSnapshot.widgetDeepLinkURL.absoluteString == "noexcuses://calendar")
    }

    @Test func liveActivityStateReflectsWorkRestAndEmom() {
        let workEx = Exercise(
            id: "w-1",
            type: .reps,
            name: "Panca Piana",
            sets: 3,
            reps: 8,
            restSeconds: 90,
            weightKg: 80
        )
        let emomEx = Exercise(
            id: "e-1",
            type: .emom,
            name: "EMOM Pull",
            sets: 1,
            reps: 0,
            restSeconds: 0,
            weightKg: 10,
            emomRounds: 5,
            emomRoundDuration: 60,
            subExercises: [SubExercise(name: "Trazioni", reps: 6, weightKg: 10)]
        )
        let scheda = Scheda(
            idScheda: 77,
            nome: "Push & Pull",
            dataCreazione: "",
            exercises: [workEx, emomEx]
        )
        let store = ActiveWorkoutStore(userId: UUID().uuidString, scheda: scheda)
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }

        // Fase WORK con carico
        let workState = store.buildLiveActivityState()
        #expect(workState.phase == .work)
        #expect(workState.exerciseName == "Panca Piana")
        #expect(workState.weightLabel == "80 kg")

        // Completamento set 1 -> fase REST arricchita
        store.completePrimaryAction()
        let restState = store.buildLiveActivityState()
        #expect(restState.phase == .rest)
        #expect(restState.exerciseName == "Recupero")
        #expect(restState.subtitle.contains("Panca Piana"))
        #expect(restState.weightLabel == "80 kg")
        #expect(restState.nextDetail != nil)
        #expect(!(restState.nextDetail ?? "").isEmpty)

        // Salto a esercizio EMOM -> fase EMOM
        store.skipRest()
        store.jumpToExercise(1)
        let emomState = store.buildLiveActivityState()
        #expect(emomState.phase == .emom)
        #expect(emomState.exerciseName == "EMOM Pull")
        #expect(emomState.nextDetail == "Trazioni")
    }
}
