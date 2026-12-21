import Foundation
import Testing

@testable import No_Excuses

@MainActor
@Suite(.serialized)
struct ActiveWorkoutTests {
    private func session(_ exercise: Exercise) -> ActiveWorkoutStore {
        let scheda = Scheda(
            idScheda: 1, nome: "Test", dataCreazione: "",
            exercises: [
                exercise, Exercise(name: "Finale"),
            ])
        return ActiveWorkoutStore(userId: UUID().uuidString, scheda: scheda)
    }

    @Test(arguments: ExerciseType.allCases)
    func advancement(_ type: ExerciseType) {
        let exercise = Exercise(
            type: type, name: "Blocco", sets: 2, reps: 10,
            durationSeconds: 30, restSeconds: 0, emomRounds: 2,
            pyramidSteps: [PyramidStep(restSeconds: 0), PyramidStep(restSeconds: 0)],
            subExercises: [SubExercise(name: "Squat"), SubExercise(name: "Curl")])
        let store = session(exercise)
        store.completePrimaryAction()
        switch type {
        case .superset:
            #expect(store.currentSubExerciseIndex == 1)
            #expect(store.repCounterName == "Curl")
            store.completePrimaryAction()
        case .emom:
            #expect(store.currentEmomRoundIndex == 1)
            store.completePrimaryAction()
            #expect(store.currentEmomRoundIndex == 0)
        case .pyramid:
            #expect(store.currentPyramidStepIndex == 1)
            store.completePrimaryAction()
            #expect(store.currentExerciseIndex == 1)
            return
        default: break
        }
        #expect(store.currentSetIndex == 1)
    }

    @Test func pausedRestRoundTrip() throws {
        let store = session(Exercise(name: "Squat", sets: 2, restSeconds: 45))
        store.isResting = true
        store.isRestPaused = true
        store.restTotalSeconds = 45
        store.restRemainingSeconds = 21
        let checkpoint = store.makeCheckpoint()
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        #expect(WorkoutCheckpointStore.save(checkpoint))
        let saved = try #require(WorkoutCheckpointStore.loadCheckpoint(userId: store.userId))
        let recovered = ActiveWorkoutStore(userId: store.userId, checkpoint: saved)
        #expect(recovered.isRestPaused)
        #expect(recovered.restRemainingSeconds == 21)
        #expect(recovered.restEndDate == nil)
        #expect(WorkoutCheckpointStore.loadCheckpoint(userId: UUID().uuidString) == nil)
    }

    @Test func maxRecord() {
        let store = session(Exercise(name: "Squat", sets: 2, reps: 0, restSeconds: 0))
        store.completePrimaryAction()
        #expect(store.pendingMaxRecordRequest != nil)
        store.confirmMaxPerformance(value: 13)
        #expect(store.scheda.exercises[0].completedSetsRecords == [13])
        #expect(store.currentSetIndex == 1)
    }

    @Test func supersetsWithTimer() {
        let store = session(
            Exercise(
                type: .superset, name: "Blocco",
                subExercises: [
                    SubExercise(name: "Plank", type: .isometry, durationSeconds: 30)
                ]))
        #expect(!store.canUseRepCounter)
        #expect(store.isCurrentTargetDurationBased)
    }

    @Test func emptyAccountIsolation() async {
        let store = HistoryStore()
        let run = WorkoutRunDetail(idWorkout: 1, dataEsecuzione: "2026-01-02T12:00:00Z")
        store.runs = [run]
        await store.loadLocalFirst(userId: UUID().uuidString)
        #expect(store.runs.isEmpty)
    }

    @Test func partialLegacySnapshot() throws {
        let data = Data(#"[null, 4, "test", {"name":"Squat","sets":3,"reps":12}]"#.utf8)
        let result = try JSONDecoder().decode(WorkoutHistoryRepository.LossyExerciseList.self, from: data)
        #expect(result.exercises.map(\.name) == ["Squat"])
    }

    @Test func dashboardIncludesPending() {
        let home = HomeStore()
        let runs = [
            WorkoutRunDetail(
                offlineUuid: "test", durataTotaleSecondi: 45,
                dataEsecuzione: ISO8601DateFormatter.supabase.string(from: Date()), isPendingOfflineSync: true)
        ]
        home.updateDashboard(userId: UUID().uuidString, history: runs, schede: [], folderState: .empty)
        #expect(home.streakDays == 1)
        #expect(home.recentRuns.count == 1)
        home.updateDashboard(userId: UUID().uuidString, history: [], schede: [], folderState: .empty)
        #expect(home.recentRuns.isEmpty)
        #expect(home.streakDays == 0)
    }

    @Test func configuredCounterProfile() {
        let store = session(Exercise(name: "Esercizio personalizzato", autoCountType: "pullups"))
        #expect(store.repCounterProfile == .pullCurl)
        store.isResting = true
        #expect(!store.canUseRepCounter)
    }

    @Test func legacyRestFallback() {
        let store = session(Exercise(name: "Squat"))
        var checkpoint = store.makeCheckpoint()
        checkpoint.isResting = true
        checkpoint.restTotalSeconds = 60
        checkpoint.currentSetIndex = 99
        let restored = ActiveWorkoutStore(userId: store.userId, checkpoint: checkpoint)
        #expect(restored.isRestPaused)
        #expect(restored.restRemainingSeconds == 60)
        #expect(restored.currentSetIndex == 2)
    }
}

private actor UploadProbe {
    var inserts = 0
    var notes = 0
    func insert() -> Int {
        inserts += 1
        return 42
    }
    func saveNotes() throws {
        notes += 1
        if notes == 1 { throw URLError(.networkConnectionLost) }
    }
}

struct UploadTests {
    private func item(_ userId: String, _ id: String) -> QueuedCompletedWorkout {
        QueuedCompletedWorkout(
            id: id, userId: userId, workoutNameSnapshot: "Test", exercisesSnapshot: [],
            durataTotaleSecondi: 30, executedAt: Date(), notes: ["[Scheda] Test"])
    }

    @Test func retryOnlyMissingNotes() async throws {
        let user = UUID().uuidString
        defer { AppGroupStore.delete(fileName: "offline_workout_queue_\(user).json") }
        let probe = UploadProbe()
        let uploads = WorkoutRunRepository.Uploads(
            insert: { _, _ in await probe.insert() },
            saveNotes: { _, _ in try await probe.saveNotes() })
        let result = try await uploads.save(item(user, "first"))
        #expect(result == .queuedOffline)
        #expect(WorkoutRunRepository.loadQueue(userId: user).first?.remoteWorkoutId == 42)
        try await uploads.flush(userId: user)
        #expect(await probe.inserts == 1)
        #expect(await probe.notes == 2)
        #expect(WorkoutRunRepository.loadQueue(userId: user).isEmpty)
    }

    @Test func newItemSurvivesConcurrentFlush() async throws {
        let user = UUID().uuidString
        defer { AppGroupStore.delete(fileName: "offline_workout_queue_\(user).json") }
        let entered = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let uploads = WorkoutRunRepository.Uploads(
            insert: { _, retry in
                guard retry else { throw URLError(.notConnectedToInternet) }
                entered.continuation.yield()
                for await _ in release.stream { break }
                return 42
            }, saveNotes: { _, _ in })
        _ = try await uploads.save(item(user, "first"))
        async let flush: Void = uploads.flush(userId: user)
        for await _ in entered.stream { break }
        _ = try await uploads.save(item(user, "second"))
        release.continuation.yield()
        try await flush
        #expect(WorkoutRunRepository.loadQueue(userId: user).map(\.id) == ["second"])
    }
}
