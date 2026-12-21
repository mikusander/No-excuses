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
    func timelineRoundTrip(_ type: ExerciseType) {
        let store = session(
            Exercise(
                type: type, name: "Blocco", sets: 3, reps: 8, durationSeconds: 30,
                emomRounds: 2, pyramidSteps: [PyramidStep(), PyramidStep(type: .cardio, durationSeconds: 25)],
                subExercises: [SubExercise(name: "Squat"), SubExercise(name: "Plank", type: .isometry, durationSeconds: 12)]))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        let last = store.timelineCount - 1
        store.selectPosition(last)
        #expect(store.timelineIndex == last)
        #expect(store.currentExerciseIndex == 0)
        #expect(store.currentExercise?.completedSetsRecords == nil)
        #expect(store.pendingMaxRecordRequest == nil)
        if type == .emom { #expect(store.currentSetIndex == 2 && store.currentEmomRoundIndex == 1) }
        if type == .superset { #expect(store.isometryRemainingSeconds == 12 && store.currentSubExerciseIndex == 1) }
        if type == .pyramid { #expect(store.isometryRemainingSeconds == 25) }
        let restored = ActiveWorkoutStore(userId: store.userId, checkpoint: store.makeCheckpoint())
        #expect(restored.timelineIndex == last)
        store.handleVoiceCommand(.previousPosition)
        #expect(store.timelineIndex == last - 1)
        store.selectPosition(0)
        store.selectPosition(-1)
        store.selectPosition(last + 1)
        #expect(store.timelineIndex == 0)
        store.isResting = true
        store.selectPosition(last)
        #expect(store.timelineIndex == 0)
    }

    @Test func livePyramidUpdate() async {
        let store = session(
            Exercise(
                type: .pyramid, name: "Blocco", sets: 1,
                pyramidSteps: [PyramidStep(), PyramidStep(type: .cardio, durationSeconds: 30)]))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        store.selectPosition(1)
        var draft = store.scheda.exercises[0]
        store.editResult(8, exerciseID: draft.id, slot: 0)
        draft.pyramidSteps?[1].durationSeconds = 45
        await store.updateExerciseLive(
            at: 0, updated: draft, persistToTemplate: false, schedeStore: SchedeStore(), syncManager: WorkoutSyncManager())
        #expect(store.currentPyramidStepIndex == 1)
        #expect(store.isometryRemainingSeconds == 45)
        #expect(store.currentExercise?.completedSetsRecords == [8])
    }

    @Test func maxRevisit() {
        let store = session(Exercise(name: "Squat", sets: 3, reps: 0, restSeconds: 0))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        store.completePrimaryAction()
        store.confirmMaxPerformance(value: 15)
        store.selectPosition(0)
        store.completePrimaryAction()
        store.selectPosition(2)
        #expect(store.timelineIndex == 0)
        #expect(store.pendingMaxRecordRequest?.suggestedValue == 15)
        store.confirmMaxPerformance(value: nil)
        #expect(store.currentExercise?.completedSetsRecords == [15])
    }

    @Test func restartPausedPyramidRest() {
        let store = session(
            Exercise(
                type: .pyramid, name: "Scala",
                pyramidSteps: [
                    PyramidStep(reps: 10, restSeconds: 30), PyramidStep(reps: 8),
                ]))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        store.completePrimaryAction()
        store.toggleRestPause()
        store.adjustRest(deltaSeconds: -12)
        store.restartRest()
        #expect(store.restRemainingSeconds == 30)
        #expect(store.isResting && !store.isRestPaused && store.pendingPyramidAdvance)
        #expect(store.restEndDate != nil)
        store.skipRest()
        #expect(store.currentPyramidStepIndex == 1)
        store.restartRest()
        #expect(!store.isResting)
    }

    @Test func resetCircuitKeepsEarlierLaps() {
        let store = session(Exercise(type: .circuit, name: "Giri", sets: 3, restSeconds: 0))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        store.circuitStopwatchElapsed = 35
        store.completePrimaryAction()
        store.circuitStopwatchElapsed = 14
        store.resetCurrentCircuit()
        #expect(store.circuitStopwatchElapsed == 0)
        #expect(store.currentSetIndex == 1 && store.circuitLapTimes == [35])
        #expect(store.makeCheckpoint().circuitStopwatchElapsed == 0)
    }

    @Test func circuitOverwrite() {
        let store = session(Exercise(type: .circuit, name: "Giri", sets: 4, restSeconds: 0))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        store.selectPosition(1)
        store.circuitStopwatchElapsed = 30
        store.completePrimaryAction()
        store.selectPosition(1)
        store.circuitStopwatchElapsed = 20
        store.completePrimaryAction()
        #expect(store.circuitLapTimes == [0, 20])
        #expect(store.currentExercise?.totalCircuitDurationSeconds == 20)
    }

    @Test func voiceTimerCommands() {
        let voice = WorkoutVoiceCommandManager()
        #expect(voice.detectCommand(in: "Avvia timer!") == .startTimer)
        #expect(voice.detectCommand(in: "Indietro") == .previousPosition)
        #expect(voice.detectCommand(in: "esercizio precedente") == .previousExercise)
        let store = session(Exercise(type: .circuit, name: "Circuito"))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        store.handleVoiceCommand(.startTimer)
        store.handleVoiceCommand(.startTimer)
        #expect(store.circuitStopwatchActive)
        store.handleVoiceCommand(.pauseTimer)
        store.handleVoiceCommand(.pauseTimer)
        #expect(!store.circuitStopwatchActive)
        store.handleVoiceCommand(.finishWorkout)
        #expect(store.confirmFinish && !store.isSavingWorkout)
    }

    @Test func recordCorrection() {
        let store = session(Exercise(name: "Squat", sets: 3, reps: 10, weightKg: 20))
        defer { WorkoutCheckpointStore.clear(userId: store.userId) }
        store.editResult(6, exerciseID: store.scheda.exercises[0].id, slot: 1)
        store.editResult(100, exerciseID: "altro", slot: 1)
        #expect(store.timelineIndex == 0)
        #expect(PeriodicReportEngine.unpack(exercises: store.scheda.exercises).first?.totalVolumeKg == 520)
    }

    @Test func notesSurviveRefreshAndOldAcknowledgement() async throws {
        let user = UUID().uuidString
        let cache = WorkoutHistoryRepository.cache
        let run = WorkoutRunDetail(idWorkout: 32, dataEsecuzione: "2026-01-01")
        try await cache.enqueueNotes(["prima"], id: 32, userId: user)
        try await cache.enqueueNotes(["ultima"], id: 32, userId: user)
        try await cache.acknowledgeNotes(["prima"], id: 32, notes: [], userId: user)
        let refreshed = await cache.replace([run], userId: user)
        #expect(refreshed.runs.first?.notes.first?.testo == "ultima")
        #expect(refreshed.runs.first?.isPendingOfflineSync == true)
        try await cache.enqueueNotes([], id: 32, userId: user)
        let cleared = await cache.load(userId: user)
        #expect(cleared.first?.notes.isEmpty == true)
        try await cache.enqueueDeletion(32, userId: user)
        try await cache.acknowledgeDeletion(32, userId: user)
        #expect(try WorkoutHistoryRepository.pendingNotes(user).isEmpty)
    }

    @Test func deletionSurvivesRefresh() async throws {
        let user = UUID().uuidString
        let cache = WorkoutHistoryRepository.cache
        let run = WorkoutRunDetail(idWorkout: 32, dataEsecuzione: "2026-01-01")
        try await cache.enqueueDeletion(32, userId: user)
        try await cache.enqueueDeletion(32, userId: user)
        let refreshed = await cache.replace([run], userId: user)
        #expect(refreshed.runs.isEmpty)
        #expect(try WorkoutHistoryRepository.pendingDeletions(user) == [32])
        try await cache.acknowledgeDeletion(32, userId: user)
        #expect(try WorkoutHistoryRepository.pendingDeletions(user).isEmpty)
        let cached = await cache.load(userId: user)
        #expect(cached.isEmpty)
    }

    @Test func folderOrdering() {
        var state = FolderLocalState.empty
        state.folders = [WorkoutFolder(id: "a", name: "A", schedeOrder: ["3", "3", "42", "1"])]
        state.assignments = ["1": "a", "2": "a", "3": "a"]
        let items = (1...4).map { Scheda(idScheda: $0, nome: "S", dataCreazione: "", exercises: []) }
        let ordered = FolderRepository.orderedSchede(folderId: "a", schede: items, state: state)
        #expect(ordered.map(\.idScheda) == [3, 1, 2])
        #expect(FolderRepository.nextSchedaInFolder(folderId: "a", after: 2, schede: items, state: state)?.idScheda == 3)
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
            #expect(store.currentSubExercise?.name == "Curl")
            #expect(!store.canUseRepCounter)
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

    @Test(arguments: [nil, "", "non-supportato"] as [String?])
    func disabledCounterDoesNotInferFromName(profile: String?) {
        let store = session(Exercise(name: "Squat", sets: 2, autoCountType: profile))
        #expect(!store.canUseRepCounter)
        store.completeSetFromRepCounter(recordedReps: 10)
        #expect(store.currentSetIndex == 0)
    }

    @Test func counterIsUnavailableForDurationBasedExercise() {
        let store = session(Exercise(type: .cardio, name: "Squat", durationSeconds: 30, autoCountType: "squats"))
        #expect(!store.canUseRepCounter)
    }

    @Test(arguments: [0, 15])
    func pyramidInitializesTimedStepAfterReps(recovery: Int) {
        let store = session(
            Exercise(
                type: .pyramid, name: "Step diversi",
                pyramidSteps: [
                    PyramidStep(reps: 12, restSeconds: recovery),
                    PyramidStep(type: .isometry, durationSeconds: 25, restSeconds: 0),
                    PyramidStep(type: .cardio, durationSeconds: 40),
                ]))
        #expect(!store.isCurrentTargetDurationBased)
        store.completePrimaryAction()
        if recovery > 0 {
            #expect(store.isResting)
            #expect(store.upcomingRestPreview.subtitle.contains("Isometria"))
            store.skipRest()
        }
        #expect(store.currentPyramidStepIndex == 1)
        #expect(store.isCurrentTargetDurationBased)
        #expect(store.isometryRemainingSeconds == 25)
        store.completePrimaryAction()
        #expect(store.currentPyramidStepIndex == 2)
        #expect(store.isometryRemainingSeconds == 40)
    }

    @Test func pyramidRecordsTimedMaxAndResetsTimer() {
        let store = session(
            Exercise(
                type: .pyramid, name: "Plank",
                pyramidSteps: [
                    PyramidStep(type: .isometry, durationSeconds: 0, restSeconds: 0),
                    PyramidStep(type: .isometry, durationSeconds: 25),
                ]))
        #expect(store.isCurrentTargetMaxDuration)
        store.isometryStopwatchAccumulated = 23
        store.isometryStopwatchElapsed = 23
        store.completePrimaryAction()
        #expect(store.pendingMaxRecordRequest?.metric == .durationSeconds)
        #expect(store.pendingMaxRecordRequest?.suggestedValue == 23)
        store.confirmMaxPerformance(value: 23)
        #expect(store.currentPyramidStepIndex == 1)
        #expect(store.isometryStopwatchElapsed == 0)
        #expect(store.isometryRemainingSeconds == 25)
        #expect(store.currentExercise?.completedSetsRecords == [23])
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
