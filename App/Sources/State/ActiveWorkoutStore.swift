import Foundation
import Observation
import SwiftUI

/// Motore centrale del workout attivo (iOS nativo, 100% `Date`-driven, resiliente a background/lock screen).
@MainActor
@Observable
final class ActiveWorkoutStore {
    let userId: String
    var scheda: Scheda

    // Indici progressione
    var currentExerciseIndex: Int = 0
    var currentSetIndex: Int = 0
    var currentSubExerciseIndex: Int = 0
    var currentPyramidStepIndex: Int = 0
    var currentEmomRoundIndex: Int = 0

    // Stato recupero
    var isResting: Bool = false
    var isRestPaused: Bool = false
    var restEndDate: Date?
    var restRemainingSeconds: Int = 0
    var restTotalSeconds: Int = 0
    var pendingExerciseAdvance: Bool = false
    var pendingPyramidAdvance: Bool = false

    // Stato EMOM
    var emomActive: Bool = false
    var emomRoundEndDate: Date?
    var emomRoundRemainingSeconds: Int = 60
    var emomWorkFinished: Bool = false

    // Stato Isometria / Cardio (singolo o sub-esercizio superset a tempo)
    var isometryActive: Bool = false
    var isometryEndDate: Date?
    var isometryRemainingSeconds: Int = 0
    var isometryStopwatchActive: Bool = false
    var isometryStopwatchStartDate: Date?
    var isometryStopwatchAccumulated: Int = 0
    var isometryStopwatchElapsed: Int = 0

    // Stato Circuito (cronometro + giri)
    var circuitStopwatchActive: Bool = false
    var circuitStopwatchStartDate: Date?
    var circuitStopwatchAccumulated: Int = 0
    var circuitStopwatchElapsed: Int = 0
    var circuitLapTimes: [Int] = []

    // Tempo totale sessione
    var workoutElapsedSeconds: Int = 0
    @ObservationIgnored
    private var accumulatedWorkoutSeconds: Int = 0
    @ObservationIgnored
    private var sessionStartDate: Date? = Date()

    // Note
    var generalNote: String = ""
    var exerciseNotesByIndex: [Int: String] = [:]

    // Modali e stato completamento
    var pendingMaxRecordRequest: MaxRecordRequest?
    var confirmFinish = false
    var isCompleted: Bool = false
    var isSavingWorkout: Bool = false
    var saveResult: WorkoutSaveResult?
    var operationError: String?
    var completedExerciseIds: Set<String> = []
    var completedSlotsByExerciseId: [String: Set<Int>] = [:]
    var isDurationTimerCompleted: Bool = false
    var timerResetToastText: String? = nil
    @ObservationIgnored private var timerResetToastTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var isResuming = false

    // Helper interni timer
    @ObservationIgnored
    private var tickerTask: Task<Void, Never>?
    @ObservationIgnored
    private var lastRestBeepSecond: Int?
    @ObservationIgnored
    var lastEmomBeepSecond: Int?
    @ObservationIgnored
    var lastIsoBeepSecond: Int?
    @ObservationIgnored
    private var lastCheckpointSavedAt: Date = .distantPast
    @ObservationIgnored
    private var hasStartedLiveActivity: Bool = false
    @ObservationIgnored
    private var didAnnounceTenSecondsLeft: Bool = false

    // MARK: - Inizializzazione

    init(userId: String, scheda: Scheda) {
        self.userId = userId
        self.scheda = scheda
        self.sessionStartDate = Date()
        configureInitialTimersForCurrentExercise()
    }

    init(userId: String, checkpoint: ActiveWorkoutCheckpoint) {
        self.userId = userId
        self.scheda = checkpoint.scheda
        self.isResuming = true
        let maxIdx = max(0, checkpoint.scheda.exercises.count - 1)
        self.currentExerciseIndex = min(max(0, checkpoint.currentExerciseIndex), maxIdx)
        self.currentSetIndex = max(0, checkpoint.currentSetIndex)
        self.currentSubExerciseIndex = max(0, checkpoint.currentSubExerciseIndex)
        self.currentPyramidStepIndex = max(0, checkpoint.currentPyramidStepIndex)
        self.currentEmomRoundIndex = max(0, checkpoint.currentEmomRoundIndex)

        self.isResting = checkpoint.isResting
        self.restEndDate = checkpoint.restEndDate
        self.restTotalSeconds = max(0, checkpoint.restTotalSeconds)
        self.pendingExerciseAdvance = checkpoint.pendingExerciseAdvance
        self.pendingPyramidAdvance = checkpoint.pendingPyramidAdvance

        self.emomActive = checkpoint.emomActive
        self.emomRoundEndDate = checkpoint.emomRoundEndDate
        self.emomRoundRemainingSeconds = max(0, checkpoint.emomRoundRemainingSeconds)
        self.emomWorkFinished = checkpoint.emomWorkFinished

        self.isometryActive = checkpoint.isometryActive
        self.isometryEndDate = checkpoint.isometryEndDate
        self.isometryRemainingSeconds = max(0, checkpoint.isometryRemainingSeconds)
        self.isometryStopwatchElapsed = max(0, checkpoint.isometryStopwatchElapsed)
        self.isometryStopwatchAccumulated = max(0, checkpoint.isometryStopwatchElapsed)

        self.circuitLapTimes = checkpoint.circuitLapTimes
        self.circuitStopwatchElapsed = max(0, checkpoint.circuitStopwatchElapsed)
        self.circuitStopwatchAccumulated = max(0, checkpoint.circuitStopwatchElapsed)

        self.accumulatedWorkoutSeconds = max(0, checkpoint.elapsedWorkoutSeconds)
        self.workoutElapsedSeconds = max(0, checkpoint.elapsedWorkoutSeconds)
        self.sessionStartDate = Date()

        self.generalNote = checkpoint.generalNote
        self.exerciseNotesByIndex = checkpoint.exerciseNotesByIndex
        if let savedCompletedIds = checkpoint.completedExerciseIds {
            self.completedExerciseIds = Set(savedCompletedIds)
        } else {
            self.completedExerciseIds = Set(checkpoint.scheda.exercises.prefix(self.currentExerciseIndex).map(\.id))
        }
        if let savedSlots = checkpoint.completedSlotsByExerciseId {
            self.completedSlotsByExerciseId = savedSlots.mapValues { Set($0) }
        }

        if let exercise = currentExercise {
            currentSetIndex = min(currentSetIndex, max(0, exercise.sets - 1))
            currentSubExerciseIndex = min(currentSubExerciseIndex, max(0, (exercise.subExercises?.count ?? 1) - 1))
            currentPyramidStepIndex = min(currentPyramidStepIndex, max(0, (exercise.pyramidSteps?.count ?? 1) - 1))
            currentEmomRoundIndex = min(currentEmomRoundIndex, exercise.effectiveEmomRounds - 1)
        }
        if isResting, restEndDate == nil {
            isRestPaused = true
            restRemainingSeconds = max(1, checkpoint.pausedRestSeconds ?? restTotalSeconds)
        }
        if isResting, let end = restEndDate {
            restRemainingSeconds = remainingSeconds(until: end)
        }
        if emomActive, let end = emomRoundEndDate {
            emomRoundRemainingSeconds = remainingSeconds(until: end)
        }
        if isometryActive, let end = isometryEndDate {
            isometryRemainingSeconds = remainingSeconds(until: end)
        }
    }

    func start() {
        guard !started else { return }
        started = true
        startTicker()
        if isResuming {
            restoreNotifications()
        } else {
            persistCheckpoint(force: true)
            if let first = currentExercise {
                WorkoutVoiceCoach.shared.announceSetCue(exercise: first, setIndex: 0, delay: 0.25)
            }
        }
        Task {
            await WorkoutNotificationManager.shared.requestAuthorizationIfNeeded()
        }
        startOrUpdateLiveActivity(forceStart: true)
    }

    private func restoreNotifications() {
        let notifications = WorkoutNotificationManager.shared
        if let end = restEndDate, isResting, !isRestPaused {
            notifications.scheduleTimerNotification(
                title: "Recupero terminato", body: upcomingRestPreview.title,
                fireDate: end, identifier: WorkoutNotificationManager.restIdentifier)
        } else if let end = emomRoundEndDate, emomActive {
            notifications.scheduleTimerNotification(
                title: "Round terminato", body: currentHeaderBadgeText,
                fireDate: end, identifier: WorkoutNotificationManager.emomIdentifier)
        } else if let end = isometryEndDate, isometryActive {
            notifications.scheduleTimerNotification(
                title: "Tempo completato", body: currentExercise?.name ?? scheda.nome,
                fireDate: end, identifier: WorkoutNotificationManager.isometryIdentifier)
        }
    }

    deinit {
        tickerTask?.cancel()
        timerResetToastTask?.cancel()
    }

    func triggerTimerResetFeedback() {
        Haptics.medium()
        timerResetToastTask?.cancel()
        timerResetToastText = "Timer azzerato"
        timerResetToastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            self?.timerResetToastText = nil
        }
    }

    // MARK: - Ticker Loop Unificato (250ms)

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, let self else { break }
                self.tick()
            }
        }
    }

    private func tick() {
        guard !isCompleted else { return }

        let now = Date()
        if let start = sessionStartDate {
            workoutElapsedSeconds = accumulatedWorkoutSeconds + max(0, Int(now.timeIntervalSince(start)))
        }

        // 1. Recupero
        if isResting, !isRestPaused, let end = restEndDate {
            let rem = remainingSeconds(until: end)
            if rem != restRemainingSeconds {
                restRemainingSeconds = rem
            }
            if rem > 0 && rem <= 3 && lastRestBeepSecond != rem {
                lastRestBeepSecond = rem
                WorkoutAudioManager.shared.playCountdownTick(secondsLeft: rem)
            }
            if restTotalSeconds >= 30 && rem == 10 && !didAnnounceTenSecondsLeft {
                didAnnounceTenSecondsLeft = true
                WorkoutVoiceCoach.shared.speakCue("Dieci secondi alla ripartenza.")
            }
            if rem <= 0 {
                lastRestBeepSecond = nil
                WorkoutAudioManager.shared.playTimerFinishedBeep()
                finishRestAndAdvance(afterBeep: true)
            }
        }

        // 2. EMOM
        if emomActive, let end = emomRoundEndDate {
            let rem = remainingSeconds(until: end)
            if rem != emomRoundRemainingSeconds {
                emomRoundRemainingSeconds = rem
            }
            if rem > 0 && rem <= 3 && lastEmomBeepSecond != rem {
                lastEmomBeepSecond = rem
                WorkoutAudioManager.shared.playCountdownTick(secondsLeft: rem)
            }
            if rem <= 0 {
                lastEmomBeepSecond = nil
                WorkoutAudioManager.shared.playTimerFinishedBeep()
                handleEmomRoundExpired()
            }
        }

        // 3. Isometria / Cardio countdown
        if isometryActive, let end = isometryEndDate {
            let rem = remainingSeconds(until: end)
            if rem != isometryRemainingSeconds {
                isometryRemainingSeconds = rem
            }
            if rem > 0 && rem <= 3 && lastIsoBeepSecond != rem {
                lastIsoBeepSecond = rem
                WorkoutAudioManager.shared.playCountdownTick(secondsLeft: rem)
            }
            if rem <= 0 {
                lastIsoBeepSecond = nil
                isometryActive = false
                isometryEndDate = nil
                isDurationTimerCompleted = true
                WorkoutAudioManager.shared.playTimerFinishedBeep()
                startOrUpdateLiveActivity()
                if AppPreferences.shared.autoStartRestAfterDurationTimer && !isCurrentTargetMaxDuration {
                    completePrimaryAction()
                }
            }
        }

        // 4. Cronometro Isometria MAX
        if isometryStopwatchActive, let start = isometryStopwatchStartDate {
            isometryStopwatchElapsed = isometryStopwatchAccumulated + max(0, Int(now.timeIntervalSince(start)))
        }

        // 5. Cronometro Circuito
        if circuitStopwatchActive, let start = circuitStopwatchStartDate {
            circuitStopwatchElapsed = circuitStopwatchAccumulated + max(0, Int(now.timeIntervalSince(start)))
        }

        // Auto-save checkpoint ogni 5s
        if now.timeIntervalSince(lastCheckpointSavedAt) >= 5.0 {
            persistCheckpoint()
        }
    }

    private func handleEmomRoundExpired() {
        guard let ex = currentExercise, ex.type == .emom else {
            stopEmomTimer()
            return
        }
        markCurrentSlotCompleted()
        if currentEmomRoundIndex < ex.effectiveEmomRounds - 1 {
            currentEmomRoundIndex += 1
            emomWorkFinished = false
            let dur = ex.effectiveEmomRoundDuration
            emomRoundRemainingSeconds = dur
            let end = Date().addingTimeInterval(TimeInterval(dur))
            emomRoundEndDate = end
            emomActive = true
            WorkoutNotificationManager.shared.scheduleTimerNotification(
                title: "EMOM — Round \(currentEmomRoundIndex + 1)/\(ex.effectiveEmomRounds)",
                body: "Tempo scaduto per \(ex.name)",
                fireDate: end,
                identifier: WorkoutNotificationManager.emomIdentifier
            )
            WorkoutVoiceCoach.shared.announceEmomNextRound(delay: 0.45)
            startOrUpdateLiveActivity()
            persistCheckpoint(force: true)
        } else {
            stopEmomTimer()
            if currentSetIndex >= ex.sets - 1 {
                queueNextExerciseFlow()
            } else if ex.restSeconds > 0 {
                startRest(seconds: ex.restSeconds)
            } else {
                finishRestAndAdvance()
            }
        }
    }

    // MARK: - Azione Primaria

    func completePrimaryAction() {
        guard !isCompleted, !isSavingWorkout, pendingMaxRecordRequest == nil else { return }
        Haptics.medium()
        if isResting {
            skipRest()
            return
        }
        guard let ex = currentExercise else { return }

        let slot = ex.type == .pyramid ? currentPyramidStepIndex : currentSetIndex
        let records = ex.completedSetsRecords ?? []
        let previous =
            records.indices.contains(slot) ? records[slot].flatMap { WorkoutLimits.validRecord($0) ? Int($0.rounded()) : nil } : nil
        switch ex.type {
        case .emom:
            markCurrentSlotCompleted()
            if !isLastEmomRound {
                currentEmomRoundIndex += 1
                emomWorkFinished = false
                let dur = ex.effectiveEmomRoundDuration
                emomRoundRemainingSeconds = dur
                if emomActive {
                    let end = Date().addingTimeInterval(TimeInterval(dur))
                    emomRoundEndDate = end
                    WorkoutNotificationManager.shared.scheduleTimerNotification(
                        title: "EMOM — Round \(currentEmomRoundIndex + 1)/\(ex.effectiveEmomRounds)",
                        body: "Tempo scaduto per \(ex.name)",
                        fireDate: end,
                        identifier: WorkoutNotificationManager.emomIdentifier
                    )
                } else {
                    emomRoundEndDate = nil
                }
                startOrUpdateLiveActivity()
                persistCheckpoint(force: true)
            } else {
                stopEmomTimer()
                if isLastSet {
                    queueNextExerciseFlow()
                } else if ex.restSeconds > 0 {
                    startRest(seconds: ex.restSeconds)
                } else {
                    finishRestAndAdvance()
                }
            }

        case .pyramid:
            if let step = currentPyramidStep {
                let timed = step.type.isDurationBased
                let target = timed ? step.durationSeconds : step.reps
                if isMaxTarget(target) {
                    if timed { pauseIsometryStopwatch() }
                    pendingMaxRecordRequest = MaxRecordRequest(
                        exerciseIndex: currentExerciseIndex,
                        exerciseName: ex.name,
                        setLabel: "Step \(currentPyramidStepIndex + 1)",
                        metric: timed ? .durationSeconds : .reps,
                        suggestedValue: timed && isometryStopwatchElapsed > 0 ? isometryStopwatchElapsed : previous
                    )
                    return
                }
            }
            advancePyramidAfterStep()

        case .circuit:
            markCurrentSlotCompleted()
            pauseCircuitStopwatch()
            let lapSecs = circuitStopwatchElapsed
            while circuitLapTimes.count <= currentSetIndex { circuitLapTimes.append(0) }
            circuitLapTimes[currentSetIndex] = lapSecs
            scheda.exercises[currentExerciseIndex].lapDurationsSeconds = circuitLapTimes
            scheda.exercises[currentExerciseIndex].totalCircuitDurationSeconds = circuitLapTimes.reduce(0, +)
            resetCircuitStopwatch()

            if isLastSet {
                queueNextExerciseFlow()
            } else if ex.restSeconds > 0 {
                startRest(seconds: ex.restSeconds)
            } else {
                finishRestAndAdvance()
            }

        case .superset:
            markCurrentSlotCompleted()
            stopIsometryTimer()
            resetIsometryStopwatch()
            let subsCount = max(1, ex.subExercises?.count ?? 1)
            if currentSubExerciseIndex < subsCount - 1 {
                currentSubExerciseIndex += 1
                configureIsometryForCurrentTarget()
                startOrUpdateLiveActivity()
                persistCheckpoint(force: true)
            } else {
                if isLastSet {
                    queueNextExerciseFlow()
                } else if ex.restSeconds > 0 {
                    startRest(seconds: ex.restSeconds)
                } else {
                    finishRestAndAdvance()
                }
            }

        case .isometry, .cardio:
            if isCurrentTargetMaxDuration {
                pauseIsometryStopwatch()
                pendingMaxRecordRequest = MaxRecordRequest(
                    exerciseIndex: currentExerciseIndex,
                    exerciseName: ex.name,
                    setLabel: "Set \(currentSetIndex + 1)",
                    metric: .durationSeconds,
                    suggestedValue: isometryStopwatchElapsed > 0 ? isometryStopwatchElapsed : previous
                )
                return
            }
            stopIsometryTimer()
            advanceStandardAfterSet()

        case .reps:
            if isMaxTarget(ex.reps) {
                pendingMaxRecordRequest = MaxRecordRequest(
                    exerciseIndex: currentExerciseIndex,
                    exerciseName: ex.name,
                    setLabel: "Set \(currentSetIndex + 1)",
                    metric: .reps,
                    suggestedValue: previous
                )
                return
            }
            advanceStandardAfterSet()
        }
    }

    func confirmMaxPerformance(value: Double?) {
        guard let request = pendingMaxRecordRequest else { return }
        pendingMaxRecordRequest = nil

        if let value, scheda.exercises.indices.contains(request.exerciseIndex) {
            var records = scheda.exercises[request.exerciseIndex].completedSetsRecords ?? []
            let slotIndex = scheda.exercises[request.exerciseIndex].type == .pyramid ? currentPyramidStepIndex : currentSetIndex
            while records.count <= slotIndex {
                records.append(nil)
            }
            records[slotIndex] = value
            scheda.exercises[request.exerciseIndex].completedSetsRecords = records
        }

        if let ex = currentExercise, ex.type == .pyramid {
            markCurrentSlotCompleted()
            advancePyramidAfterStep()
        } else {
            markCurrentSlotCompleted()
            resetIsometryStopwatch()
            stopIsometryTimer()
            advanceStandardAfterSet()
        }
    }

    func dismissMaxPerformance() {
        pendingMaxRecordRequest = nil
    }

    private func advanceStandardAfterSet() {
        guard let ex = currentExercise else { return }
        markCurrentSlotCompleted()
        if isLastSet {
            queueNextExerciseFlow()
        } else if ex.restSeconds > 0 {
            startRest(seconds: ex.restSeconds)
        } else {
            finishRestAndAdvance()
        }
    }

    private func advancePyramidAfterStep() {
        guard currentExercise != nil else { return }
        markCurrentSlotCompleted()
        stopIsometryTimer()
        resetIsometryStopwatch()
        isDurationTimerCompleted = false
        if isLastPyramidStep {
            queueNextExerciseFlow()
            return
        }
        let stepRest = max(0, currentPyramidStep?.restSeconds ?? 0)
        if stepRest > 0 {
            pendingPyramidAdvance = true
            startRest(seconds: stepRest)
        } else {
            currentPyramidStepIndex += 1
            configureIsometryForCurrentTarget()
            startOrUpdateLiveActivity()
            persistCheckpoint(force: true)
        }
    }

    private func markCurrentSlotCompleted() {
        guard let ex = currentExercise else { return }
        var slots = completedSlotsByExerciseId[ex.id] ?? []
        slots.insert(timelineIndex)
        completedSlotsByExerciseId[ex.id] = slots
    }

    private func queueNextExerciseFlow() {
        guard let ex = currentExercise else { return }
        completedExerciseIds.insert(ex.id)
        if !isLastExercise && ex.transitionRestSeconds > 0 {
            pendingExerciseAdvance = true
            startRest(seconds: ex.transitionRestSeconds)
            return
        }
        if isLastExercise {
            Task { await finishWorkoutNow() }
        } else {
            advanceToExercise(index: currentExerciseIndex + 1)
        }
    }

    // MARK: - Recupero

    private func startRest(seconds: Int) {
        let safe = max(1, seconds)
        stopEmomTimer()
        stopIsometryTimer()
        isResting = true
        isRestPaused = false
        restTotalSeconds = safe
        restRemainingSeconds = safe
        lastRestBeepSecond = nil
        didAnnounceTenSecondsLeft = false
        let end = Date().addingTimeInterval(TimeInterval(safe))
        restEndDate = end
        let preview = upcomingRestPreview
        WorkoutNotificationManager.shared.scheduleTimerNotification(
            title: "Recupero terminato",
            body: "Prossimo: \(preview.title) \(preview.subtitle)",
            fireDate: end,
            identifier: WorkoutNotificationManager.restIdentifier
        )
        WorkoutVoiceCoach.shared.announceRest(
            durationSeconds: safe,
            nextTitle: preview.title,
            nextWeightKg: preview.weightKg,
            delay: 0.1
        )
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func restartRest() {
        guard isResting, restTotalSeconds > 0 else { return }
        startRest(seconds: restTotalSeconds)
        triggerTimerResetFeedback()
    }

    func resetCurrentCircuit() {
        guard currentExercise?.type == .circuit, !isResting else { return }
        resetCircuitStopwatch()
        triggerTimerResetFeedback()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func toggleRestPause() {
        guard isResting else { return }
        Haptics.light()
        if isRestPaused {
            isRestPaused = false
            let secs = max(1, restRemainingSeconds)
            let end = Date().addingTimeInterval(TimeInterval(secs))
            restEndDate = end
            let preview = upcomingRestPreview
            WorkoutNotificationManager.shared.scheduleTimerNotification(
                title: "Recupero terminato",
                body: "Prossimo: \(preview.title) \(preview.subtitle)",
                fireDate: end,
                identifier: WorkoutNotificationManager.restIdentifier
            )
        } else {
            if let end = restEndDate {
                restRemainingSeconds = remainingSeconds(until: end)
            }
            restEndDate = nil
            isRestPaused = true
            lastRestBeepSecond = nil
            WorkoutNotificationManager.shared.cancelTimerNotification(identifier: WorkoutNotificationManager.restIdentifier)
        }
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func adjustRest(deltaSeconds: Int) {
        guard isResting else { return }
        Haptics.light()
        let nextRemaining = max(1, restRemainingSeconds + deltaSeconds)
        restRemainingSeconds = nextRemaining
        restTotalSeconds = max(restTotalSeconds, nextRemaining)
        if !isRestPaused {
            let end = Date().addingTimeInterval(TimeInterval(nextRemaining))
            restEndDate = end
            lastRestBeepSecond = nil
            let preview = upcomingRestPreview
            WorkoutNotificationManager.shared.scheduleTimerNotification(
                title: "Recupero terminato",
                body: "Prossimo: \(preview.title) \(preview.subtitle)",
                fireDate: end,
                identifier: WorkoutNotificationManager.restIdentifier
            )
        }
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func skipRest() {
        stopRest()
        finishRestAndAdvance(afterBeep: false)
    }

    private func stopRest() {
        isResting = false
        isRestPaused = false
        restEndDate = nil
        restRemainingSeconds = 0
        restTotalSeconds = 0
        lastRestBeepSecond = nil
        WorkoutNotificationManager.shared.cancelTimerNotification(identifier: WorkoutNotificationManager.restIdentifier)
    }

    private func finishRestAndAdvance(afterBeep: Bool = false) {
        stopRest()
        isDurationTimerCompleted = false
        let speechDelay: TimeInterval = afterBeep ? 0.55 : 0.12

        if pendingExerciseAdvance {
            pendingExerciseAdvance = false
            if isLastExercise {
                Task { await finishWorkoutNow() }
            } else {
                advanceToExercise(index: currentExerciseIndex + 1, speechDelay: speechDelay)
            }
            return
        }

        if pendingPyramidAdvance, let ex = currentExercise, ex.type == .pyramid {
            pendingPyramidAdvance = false
            currentPyramidStepIndex = min(max(0, (ex.pyramidSteps?.count ?? 1) - 1), currentPyramidStepIndex + 1)
            configureIsometryForCurrentTarget()
            startOrUpdateLiveActivity()
            persistCheckpoint(force: true)
            WorkoutVoiceCoach.shared.announceSetCue(
                exercise: ex,
                setIndex: currentSetIndex,
                pyramidStepIndex: currentPyramidStepIndex,
                delay: speechDelay
            )
            return
        }

        currentSetIndex += 1
        currentSubExerciseIndex = 0
        if let ex = currentExercise {
            if ex.type == .emom {
                emomWorkFinished = false
                currentEmomRoundIndex = 0
                emomRoundRemainingSeconds = ex.effectiveEmomRoundDuration
            } else if ex.type == .circuit {
                resetCircuitStopwatch()
            }
            resetIsometryStopwatch()
            configureIsometryForCurrentTarget()
            startOrUpdateLiveActivity()
            persistCheckpoint(force: true)
            WorkoutVoiceCoach.shared.announceSetCue(
                exercise: ex,
                setIndex: currentSetIndex,
                pyramidStepIndex: currentPyramidStepIndex,
                emomRoundIndex: currentEmomRoundIndex,
                delay: speechDelay
            )
        } else {
            resetIsometryStopwatch()
            configureIsometryForCurrentTarget()
            startOrUpdateLiveActivity()
            persistCheckpoint(force: true)
        }
    }

    // MARK: - Navigazione Esercizi

    var timelineStride: Int {
        switch currentExercise?.type {
        case .emom: return max(1, currentExercise?.effectiveEmomRounds ?? 1)
        case .superset: return max(1, currentExercise?.subExercises?.count ?? 1)
        default: return 1
        }
    }

    var timelineCount: Int {
        guard let ex = currentExercise else { return 0 }
        if ex.type == .pyramid { return ex.pyramidSteps?.count ?? 0 }
        return max(0, ex.sets) * timelineStride
    }

    var timelineIndex: Int {
        switch currentExercise?.type {
        case .pyramid: return currentPyramidStepIndex
        case .emom: return currentSetIndex * timelineStride + currentEmomRoundIndex
        case .superset: return currentSetIndex * timelineStride + currentSubExerciseIndex
        default: return currentSetIndex
        }
    }

    func selectPosition(_ index: Int) {
        guard let ex = currentExercise, (0..<timelineCount).contains(index), index != timelineIndex,
            !isResting, !isSavingWorkout, !isCompleted, pendingMaxRecordRequest == nil
        else { return }
        stopEmomTimer()
        stopIsometryTimer()
        resetIsometryStopwatch()
        resetCircuitStopwatch()
        isDurationTimerCompleted = false
        emomWorkFinished = false
        pendingExerciseAdvance = false
        pendingPyramidAdvance = false
        let stride = timelineStride
        currentSetIndex = ex.type == .pyramid ? 0 : index / stride
        currentPyramidStepIndex = ex.type == .pyramid ? index : 0
        currentSubExerciseIndex = ex.type == .superset ? index % stride : 0
        currentEmomRoundIndex = ex.type == .emom ? index % stride : 0
        configureInitialTimersForCurrentExercise()
        Haptics.light()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func editResult(_ value: Double?, exerciseID: String, slot: Int) {
        guard let ex = currentExercise, ex.id == exerciseID, (0..<timelineCount).contains(slot),
            [.reps, .cardio, .isometry, .pyramid].contains(ex.type),
            value.map(WorkoutLimits.validRecord) ?? true,
            !isCompleted, !isSavingWorkout, pendingMaxRecordRequest == nil
        else { return }
        var records = ex.completedSetsRecords ?? []
        while records.count <= slot { records.append(nil) }
        records[slot] = value
        scheda.exercises[currentExerciseIndex].completedSetsRecords = records
        persistCheckpoint(force: true)
    }

    func previousExercise() {
        guard currentExerciseIndex > 0 else { return }
        Haptics.light()
        advanceToExercise(index: currentExerciseIndex - 1)
    }

    func nextExercise() {
        guard !isLastExercise else { return }
        Haptics.light()
        advanceToExercise(index: currentExerciseIndex + 1)
    }

    func jumpToExercise(_ index: Int) {
        guard scheda.exercises.indices.contains(index) else { return }
        Haptics.light()
        advanceToExercise(index: index)
    }

    private func advanceToExercise(index: Int, speechDelay: TimeInterval = 0.12) {
        stopRest()
        stopEmomTimer()
        stopIsometryTimer()
        resetIsometryStopwatch()
        resetCircuitStopwatch()
        isDurationTimerCompleted = false
        pendingExerciseAdvance = false
        pendingPyramidAdvance = false

        currentExerciseIndex = min(max(0, index), max(0, scheda.exercises.count - 1))
        currentSetIndex = 0
        currentSubExerciseIndex = 0
        currentPyramidStepIndex = 0
        currentEmomRoundIndex = 0
        emomWorkFinished = false
        circuitLapTimes = scheda.exercises[safe: currentExerciseIndex]?.lapDurationsSeconds ?? []

        configureInitialTimersForCurrentExercise()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
        if let ex = currentExercise {
            WorkoutVoiceCoach.shared.announceSetCue(exercise: ex, setIndex: 0, delay: speechDelay)
        }
    }

    private func configureInitialTimersForCurrentExercise() {
        guard let ex = currentExercise else { return }
        if ex.type == .emom {
            emomRoundRemainingSeconds = ex.effectiveEmomRoundDuration
        }
        configureIsometryForCurrentTarget()
    }

    func configureIsometryForCurrentTarget() {
        if isCurrentTargetDurationBased {
            isometryRemainingSeconds = currentTargetDurationSeconds
        } else {
            isometryRemainingSeconds = 0
        }
    }

    // MARK: - Live Edit & Note

    func updateExerciseLive(
        at index: Int,
        updated: Exercise,
        persistToTemplate: Bool,
        schedeStore: SchedeStore,
        syncManager: WorkoutSyncManager
    ) async {
        guard scheda.exercises.indices.contains(index) else { return }
        let previous = scheda.exercises[index]
        let previousDuration = currentTargetDurationSeconds
        var updated = updated
        updated.completedSetsRecords = previous.completedSetsRecords
        updated.lapDurationsSeconds = previous.lapDurationsSeconds
        updated.totalCircuitDurationSeconds = previous.totalCircuitDurationSeconds
        if index == currentExerciseIndex
            && (updated.sets <= currentSetIndex || (updated.type == .emom && updated.effectiveEmomRounds <= currentEmomRoundIndex))
        {
            operationError = "L’allenamento è avanzato. Riapri i parametri per aggiornarli."
            return
        }
        scheda.exercises[index] = updated

        if index == currentExerciseIndex {
            if previousDuration != currentTargetDurationSeconds {
                stopIsometryTimer()
                resetIsometryStopwatch()
                configureIsometryForCurrentTarget()
            }
            currentSetIndex = min(currentSetIndex, max(0, updated.sets - 1))
            if updated.type == .emom {
                currentEmomRoundIndex = min(currentEmomRoundIndex, max(0, updated.effectiveEmomRounds - 1))
                if !emomActive {
                    emomRoundRemainingSeconds = updated.effectiveEmomRoundDuration
                }
            }
            if updated.type == .pyramid {
                currentPyramidStepIndex = min(currentPyramidStepIndex, max(0, (updated.pyramidSteps?.count ?? 1) - 1))
            }
            if !isometryActive && isCurrentTargetDurationBased {
                isometryRemainingSeconds = currentTargetDurationSeconds
            }
        }

        if persistToTemplate {
            guard var template = schedeStore.schede.first(where: { $0.idScheda == scheda.idScheda }),
                template.exercises.indices.contains(index), template.exercises[index].type == updated.type
            else {
                operationError = "Scheda originale non disponibile. La modifica vale per questa sessione."
                persistCheckpoint(force: true)
                return
            }
            do {
                let folder = FolderRepository.folderForScheda(schedaId: scheda.idScheda, state: schedeStore.folderState)
                updated.completedSetsRecords = nil
                updated.lapDurationsSeconds = nil
                updated.totalCircuitDurationSeconds = nil
                template.exercises[index] = updated
                let saved = try await schedeStore.saveEditedScheda(template, folderId: folder, userId: userId, syncManager: syncManager)
                scheda.idScheda = saved.scheda.idScheda
                if !saved.syncedOnline { operationError = "Modifica salvata sul dispositivo, in attesa di sincronizzazione." }
            } catch {
                operationError = "La modifica vale solo per questa sessione. \(error.localizedDescription)"
            }
        }

        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func updateTransitionRest(at index: Int, seconds: Int) {
        guard scheda.exercises.indices.contains(index) else { return }
        scheda.exercises[index].transitionRestSeconds = max(0, seconds)
        persistCheckpoint(force: true)
    }

    func saveExerciseNote(at index: Int, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            exerciseNotesByIndex.removeValue(forKey: index)
        } else {
            exerciseNotesByIndex[index] = trimmed
        }
        persistCheckpoint(force: true)
    }

    func saveGeneralNote(_ text: String) {
        generalNote = text.trimmingCharacters(in: .whitespacesAndNewlines)
        persistCheckpoint(force: true)
    }

    func toggleExerciseCompleted(at index: Int) {
        guard scheda.exercises.indices.contains(index) else { return }
        let id = scheda.exercises[index].id
        if completedExerciseIds.contains(id) {
            completedExerciseIds.remove(id)
        } else {
            completedExerciseIds.insert(id)
        }
        Haptics.selection()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func moveExerciseLive(from offsets: IndexSet, to destination: Int) {
        guard !scheda.exercises.isEmpty else { return }
        let currentId = currentExercise?.id
        var notesById: [String: String] = [:]
        for (idx, text) in exerciseNotesByIndex {
            if scheda.exercises.indices.contains(idx) {
                notesById[scheda.exercises[idx].id] = text
            }
        }

        scheda.exercises.move(fromOffsets: offsets, toOffset: destination)
        for i in scheda.exercises.indices {
            scheda.exercises[i].orderIndex = i
        }
        if !scheda.exercises.isEmpty {
            scheda.exercises[scheda.exercises.count - 1].transitionRestSeconds = 0
        }

        var rebuiltNotes: [Int: String] = [:]
        for (idx, ex) in scheda.exercises.enumerated() {
            if let text = notesById[ex.id] {
                rebuiltNotes[idx] = text
            }
        }
        exerciseNotesByIndex = rebuiltNotes

        if let currentId, let newIndex = scheda.exercises.firstIndex(where: { $0.id == currentId }) {
            currentExerciseIndex = newIndex
        }
        Haptics.light()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func addExerciseLive(
        _ exercise: Exercise,
        persistToTemplate: Bool,
        schedeStore: SchedeStore,
        syncManager: WorkoutSyncManager
    ) async {
        var added = exercise
        added.orderIndex = scheda.exercises.count
        added.transitionRestSeconds = 0
        scheda.exercises.append(added)

        if persistToTemplate {
            guard var template = schedeStore.schede.first(where: { $0.idScheda == scheda.idScheda }) else {
                operationError = "Scheda originale non disponibile. Esercizio aggiunto solo per questa sessione."
                persistCheckpoint(force: true)
                startOrUpdateLiveActivity()
                return
            }
            var templateExercise = added
            templateExercise.completedSetsRecords = nil
            templateExercise.lapDurationsSeconds = nil
            templateExercise.totalCircuitDurationSeconds = nil
            templateExercise.orderIndex = template.exercises.count
            template.exercises.append(templateExercise)
            do {
                let folder = FolderRepository.folderForScheda(schedaId: scheda.idScheda, state: schedeStore.folderState)
                let saved = try await schedeStore.saveEditedScheda(
                    template,
                    folderId: folder,
                    userId: userId,
                    syncManager: syncManager
                )
                scheda.idScheda = saved.scheda.idScheda
                if !saved.syncedOnline {
                    operationError = "Esercizio aggiunto localmente, in attesa di sincronizzazione."
                }
            } catch {
                operationError = "Esercizio aggiunto solo a questa sessione. \(error.localizedDescription)"
            }
        }

        Haptics.success()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func updateWeightLive(
        _ weightKg: Double?,
        isUpcoming: Bool,
        persistToTemplate: Bool,
        schedeStore: SchedeStore,
        syncManager: WorkoutSyncManager
    ) async {
        let targetExerciseIndex: Int
        if isUpcoming && isResting && pendingExerciseAdvance && scheda.exercises.indices.contains(currentExerciseIndex + 1) {
            targetExerciseIndex = currentExerciseIndex + 1
        } else {
            targetExerciseIndex = currentExerciseIndex
        }
        guard scheda.exercises.indices.contains(targetExerciseIndex) else { return }

        var updated = scheda.exercises[targetExerciseIndex]
        switch updated.type {
        case .pyramid:
            let stepIdx: Int
            if isUpcoming && isResting && pendingPyramidAdvance {
                stepIdx = min(max(0, (updated.pyramidSteps?.count ?? 1) - 1), currentPyramidStepIndex + 1)
            } else {
                stepIdx = currentPyramidStepIndex
            }
            if updated.pyramidSteps?.indices.contains(stepIdx) == true {
                updated.pyramidSteps?[stepIdx].weightKg = weightKg
            } else {
                updated.weightKg = weightKg
            }
        case .superset:
            let subIdx = (isUpcoming && isResting && !pendingExerciseAdvance) ? 0 : currentSubExerciseIndex
            if updated.subExercises?.indices.contains(subIdx) == true {
                updated.subExercises?[subIdx].weightKg = weightKg
            } else {
                updated.weightKg = weightKg
            }
        default:
            updated.weightKg = weightKg
        }

        await updateExerciseLive(
            at: targetExerciseIndex,
            updated: updated,
            persistToTemplate: persistToTemplate,
            schedeStore: schedeStore,
            syncManager: syncManager
        )
    }

    func saveFinalGeneralNote(
        _ text: String,
        historyStore: HistoryStore,
        syncManager: WorkoutSyncManager
    ) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != generalNote else { return }
        generalNote = trimmed

        switch saveResult {
        case .synced(let workoutId):
            let targetRun =
                historyStore.runs.first(where: { $0.idWorkout == workoutId })
                ?? WorkoutRunDetail(
                    idWorkout: workoutId,
                    idScheda: scheda.idScheda,
                    workoutNameSnapshot: scheda.nome,
                    exercisesSnapshot: scheda.exercises,
                    durataTotaleSecondi: workoutElapsedSeconds,
                    dataEsecuzione: ISO8601DateFormatter.supabase.string(from: Date())
                )
            do {
                _ = try await historyStore.saveNotes(
                    for: targetRun,
                    generalNote: trimmed,
                    exerciseNotesByIndex: exerciseNotesByIndex,
                    userId: userId
                )
            } catch {
                operationError = "Nota finale non salvata: \(error.localizedDescription)"
            }
        case .queuedOffline:
            let queue = WorkoutRunRepository.loadQueue(userId: userId)
            guard
                let item = queue.last(where: { $0.schedaId == scheda.idScheda }) ?? queue.last
            else { return }
            let tagged = WorkoutNoteParser.buildTaggedNotes(
                exercises: scheda.exercises,
                generalNote: trimmed,
                exerciseNotesByIndex: exerciseNotesByIndex
            )
            do {
                try await WorkoutRunRepository.updateQueuedNotes(userId: userId, queuedId: item.id, notes: tagged)
            } catch {
                operationError = "Nota finale non salvata offline: \(error.localizedDescription)"
            }
        case .none:
            break
        }
        syncManager.refreshCounts(userId: userId)
    }

    // MARK: - Ciclo di Vita & Persistenza

    func handleScenePhaseChange(_ phase: ScenePhase) {
        guard started, !isSavingWorkout, !isCompleted else { return }
        switch phase {
        case .active:
            if sessionStartDate == nil && !isCompleted {
                sessionStartDate = Date()
            }
            tick()
            startOrUpdateLiveActivity()
        case .inactive, .background:
            if let start = sessionStartDate {
                // Bloccare lo schermo non sospende la sessione o i timer.
                workoutElapsedSeconds = accumulatedWorkoutSeconds + max(0, Int(Date().timeIntervalSince(start)))
            }
            _ = saveCheckpointNow()
        @unknown default:
            break
        }
    }

    func persistCheckpoint(force: Bool = false) {
        guard !isCompleted else { return }
        let now = Date()
        if !force && now.timeIntervalSince(lastCheckpointSavedAt) < 4.0 {
            return
        }
        lastCheckpointSavedAt = now

        guard started else { return }
        WorkoutCheckpointStore.schedule(makeCheckpoint()) { [weak self] success in
            if !success {
                Task { @MainActor in self?.operationError = "Salvataggio locale non riuscito. Controlla lo spazio disponibile." }
            }
        }
    }

    func makeCheckpoint() -> ActiveWorkoutCheckpoint {
        ActiveWorkoutCheckpoint(
            userId: userId,
            scheda: scheda,
            currentExerciseIndex: currentExerciseIndex,
            currentSetIndex: currentSetIndex,
            currentSubExerciseIndex: currentSubExerciseIndex,
            currentPyramidStepIndex: currentPyramidStepIndex,
            currentEmomRoundIndex: currentEmomRoundIndex,
            isResting: isResting,
            restEndDate: restEndDate,
            pausedRestSeconds: isRestPaused ? restRemainingSeconds : nil,
            restTotalSeconds: restTotalSeconds,
            pendingExerciseAdvance: pendingExerciseAdvance,
            pendingPyramidAdvance: pendingPyramidAdvance,
            emomActive: emomActive,
            emomRoundEndDate: emomRoundEndDate,
            emomRoundRemainingSeconds: emomRoundRemainingSeconds,
            emomWorkFinished: emomWorkFinished,
            isometryActive: isometryActive,
            isometryEndDate: isometryEndDate,
            isometryRemainingSeconds: isometryRemainingSeconds,
            isometryStopwatchElapsed: isometryStopwatchElapsed,
            circuitLapTimes: circuitLapTimes,
            circuitStopwatchElapsed: circuitStopwatchElapsed,
            elapsedWorkoutSeconds: workoutElapsedSeconds,
            generalNote: generalNote,
            exerciseNotesByIndex: exerciseNotesByIndex,
            savedAt: Date(),
            completedExerciseIds: Array(completedExerciseIds),
            completedSlotsByExerciseId: completedSlotsByExerciseId.mapValues { Array($0).sorted() }
        )
    }

    private func saveCheckpointNow() -> Bool {
        guard started, !isCompleted, !isSavingWorkout else { return false }
        let success = WorkoutCheckpointStore.save(makeCheckpoint())
        if !success { operationError = "Salvataggio locale non riuscito. Controlla lo spazio disponibile e riprova." }
        return success
    }

    func saveAndExit() -> Bool {
        guard saveCheckpointNow() else { return false }
        started = false
        tickerTask?.cancel()
        if let start = sessionStartDate {
            accumulatedWorkoutSeconds += max(0, Int(Date().timeIntervalSince(start)))
            workoutElapsedSeconds = accumulatedWorkoutSeconds
            sessionStartDate = nil
        }
        WorkoutVoiceCoach.shared.stopSpeaking()
        WorkoutNotificationManager.shared.cancelAllWorkoutNotifications()
        WorkoutLiveActivityManager.shared.endAll()
        return true
    }

    func abandonWorkout() {
        started = false
        tickerTask?.cancel()
        stopRest()
        stopEmomTimer()
        stopIsometryTimer()
        WorkoutVoiceCoach.shared.stopSpeaking()
        WorkoutNotificationManager.shared.cancelAllWorkoutNotifications()
        WorkoutLiveActivityManager.shared.endAll()
        WorkoutCheckpointStore.clear(userId: userId)
    }

    func finishWorkoutNow() async {
        guard !isSavingWorkout && !isCompleted else { return }
        isSavingWorkout = true
        tickerTask?.cancel()
        stopRest()
        stopEmomTimer()
        stopIsometryTimer()
        WorkoutNotificationManager.shared.cancelAllWorkoutNotifications()
        WorkoutLiveActivityManager.shared.endAll()

        if let start = sessionStartDate {
            accumulatedWorkoutSeconds += max(0, Int(Date().timeIntervalSince(start)))
            workoutElapsedSeconds = accumulatedWorkoutSeconds
            sessionStartDate = nil
        }

        let result: WorkoutSaveResult
        do {
            result = try await WorkoutRunRepository.saveCompletedWorkout(
                userId: userId,
                schedaId: scheda.idScheda,
                workoutName: scheda.nome,
                exercises: scheda.exercises,
                durationSeconds: workoutElapsedSeconds,
                generalNote: generalNote,
                exerciseNotesByIndex: exerciseNotesByIndex
            )
        } catch {
            isSavingWorkout = false
            operationError = "Sessione non salvata. Controlla lo spazio disponibile e riprova."
            sessionStartDate = Date()
            startTicker()
            startOrUpdateLiveActivity(forceStart: true)
            Haptics.error()
            return
        }
        started = false
        WorkoutCheckpointStore.clear(userId: userId)
        saveResult = result
        isSavingWorkout = false
        isCompleted = true
        Haptics.success()
        WorkoutVoiceCoach.shared.announceWorkoutCompleted()
    }

    // MARK: - Comandi Vocali & Rep Counter

    var repCounterProfile: RepExerciseProfile? {
        guard !isResting, !isSavingWorkout, !isCompleted, let exercise = currentExercise, exercise.type == .reps else {
            return nil
        }
        switch exercise.autoCountType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "pushups": return .pushup
        case "pullups": return .pullCurl
        case "squats": return .squat
        default: return nil
        }
    }

    var canUseRepCounter: Bool { repCounterProfile != nil }

    func handleVoiceCommand(_ command: WorkoutVoiceCommand) {
        guard !confirmFinish, !isCompleted, !isSavingWorkout, pendingMaxRecordRequest == nil else { return }
        switch command {
        case .completePrimary:
            completePrimaryAction()
        case .skipRest:
            if isResting {
                skipRest()
            }
        case .addRestTime:
            if isResting {
                adjustRest(deltaSeconds: 15)
            }
        case .nextExercise:
            nextExercise()
        case .previousExercise:
            previousExercise()
        case .previousPosition:
            if timelineIndex > 0 { selectPosition(timelineIndex - 1) } else if !isResting { previousExercise() }
        case .resetTimer:
            if isResting {
                restartRest()
                return
            }
            if currentExercise?.type == .emom {
                resetEmomTimer()
            } else if currentExercise?.type == .circuit {
                resetCurrentCircuit()
            } else if isCurrentTargetDurationBased {
                resetIsometryTimer()
            }
        case .finishWorkout:
            confirmFinish = true
        case .startTimer, .pauseTimer:
            let start = command == .startTimer
            if isResting {
                if start == isRestPaused { toggleRestPause() }
                return
            }
            guard start != (emomActive || circuitStopwatchActive || isometryActive || isometryStopwatchActive) else { return }
            guard let ex = currentExercise else { return }
            switch ex.type {
            case .emom:
                toggleEmomTimer()
            case .isometry, .cardio:
                toggleIsometryTimer()
            case .circuit:
                toggleCircuitStopwatch()
            case .superset, .pyramid:
                if isCurrentTargetDurationBased {
                    toggleIsometryTimer()
                }
            default:
                break
            }
        }
    }

    func completeSetFromRepCounter(recordedReps: Int) {
        guard canUseRepCounter, pendingMaxRecordRequest == nil else { return }
        if recordedReps > 0 {
            var records = scheda.exercises[currentExerciseIndex].completedSetsRecords ?? []
            while records.count <= currentSetIndex {
                records.append(nil)
            }
            records[currentSetIndex] = Double(recordedReps)
            scheda.exercises[currentExerciseIndex].completedSetsRecords = records
            advanceStandardAfterSet()
            return
        }
        completePrimaryAction()
    }

    // MARK: - Live Activity

    func startOrUpdateLiveActivity(forceStart: Bool = false) {
        guard started, !isCompleted, !isSavingWorkout else { return }
        let state = buildLiveActivityState()
        if forceStart || !hasStartedLiveActivity {
            hasStartedLiveActivity = true
            WorkoutLiveActivityManager.shared.start(workoutName: scheda.nome, initialState: state)
        } else {
            WorkoutLiveActivityManager.shared.update(state: state)
        }
    }

    func buildLiveActivityState() -> WorkoutActivityAttributes.ContentState {
        if isResting {
            let details = upcomingRestDetails
            let nextMeta = [details.positionLabel, details.targetLabel]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            return WorkoutActivityAttributes.ContentState(
                exerciseName: "Recupero",
                subtitle: details.isEndOfWorkout ? "Ultimo recupero" : "Prossimo: \(details.title)",
                phase: .rest,
                timerEndDate: restEndDate,
                isPaused: isRestPaused,
                progressFraction: overallProgressFraction,
                weightLabel: (details.weightKg ?? 0) > 0 ? details.weightLabel : nil,
                nextDetail: nextMeta.isEmpty ? nil : nextMeta
            )
        }
        guard let ex = currentExercise else {
            return WorkoutActivityAttributes.ContentState(
                exerciseName: scheda.nome,
                subtitle: "Allenamento",
                phase: .work,
                timerEndDate: nil,
                isPaused: true,
                progressFraction: overallProgressFraction
            )
        }
        let weight = currentWeightLabel != "Corpo libero" ? currentWeightLabel : nil
        if ex.type == .emom {
            return WorkoutActivityAttributes.ContentState(
                exerciseName: ex.name,
                subtitle: currentHeaderBadgeText,
                phase: .emom,
                timerEndDate: emomActive ? emomRoundEndDate : nil,
                isPaused: !emomActive,
                progressFraction: overallProgressFraction,
                weightLabel: weight,
                nextDetail: currentSubExercise?.name
            )
        }
        let subName = (ex.type == .superset || ex.type == .circuit) ? currentSubExercise?.name : nil
        return WorkoutActivityAttributes.ContentState(
            exerciseName: ex.name,
            subtitle: currentHeaderBadgeText,
            phase: .work,
            timerEndDate: isometryActive ? isometryEndDate : nil,
            isPaused: !isometryActive,
            progressFraction: overallProgressFraction,
            weightLabel: weight,
            nextDetail: subName
        )
    }

    func remainingSeconds(until endDate: Date) -> Int {
        max(0, Int(ceil(endDate.timeIntervalSinceNow)))
    }
}

extension Array {
    fileprivate subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
