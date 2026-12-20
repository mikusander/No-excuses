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
    var isCompleted: Bool = false
    var isSavingWorkout: Bool = false
    var saveResult: WorkoutSaveResult?

    // Helper interni timer
    @ObservationIgnored
    private var tickerTask: Task<Void, Never>?
    @ObservationIgnored
    private var lastRestBeepSecond: Int?
    @ObservationIgnored
    private var lastEmomBeepSecond: Int?
    @ObservationIgnored
    private var lastIsoBeepSecond: Int?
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
        startTicker()
        Task {
            await WorkoutNotificationManager.shared.requestAuthorizationIfNeeded()
        }
        startOrUpdateLiveActivity(forceStart: true)
        persistCheckpoint(force: true)
        if let first = currentExercise {
            WorkoutVoiceCoach.shared.announceSetCue(exercise: first, setIndex: 0, delay: 0.25)
        }
    }

    init(userId: String, checkpoint: ActiveWorkoutCheckpoint) {
        self.userId = userId
        self.scheda = checkpoint.scheda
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

        if isResting, let end = restEndDate {
            restRemainingSeconds = remainingSeconds(until: end)
        }
        if emomActive, let end = emomRoundEndDate {
            emomRoundRemainingSeconds = remainingSeconds(until: end)
        }
        if isometryActive, let end = isometryEndDate {
            isometryRemainingSeconds = remainingSeconds(until: end)
        }

        startTicker()
        Task {
            await WorkoutNotificationManager.shared.requestAuthorizationIfNeeded()
        }
        startOrUpdateLiveActivity(forceStart: true)
    }

    deinit {
        tickerTask?.cancel()
    }

    // MARK: - Proprietà derivate

    var currentExercise: Exercise? {
        guard scheda.exercises.indices.contains(currentExerciseIndex) else { return nil }
        return scheda.exercises[currentExerciseIndex]
    }

    var currentSubExercise: SubExercise? {
        guard let ex = currentExercise,
              let subs = ex.subExercises,
              subs.indices.contains(currentSubExerciseIndex) else {
            return nil
        }
        return subs[currentSubExerciseIndex]
    }

    var currentPyramidStep: PyramidStep? {
        guard let ex = currentExercise,
              let steps = ex.pyramidSteps,
              steps.indices.contains(currentPyramidStepIndex) else {
            return nil
        }
        return steps[currentPyramidStepIndex]
    }

    var isLastExercise: Bool {
        currentExerciseIndex >= max(0, scheda.exercises.count - 1)
    }

    var isLastSet: Bool {
        guard let ex = currentExercise else { return true }
        return currentSetIndex >= max(0, ex.sets - 1)
    }

    var isLastEmomRound: Bool {
        guard let ex = currentExercise else { return true }
        return currentEmomRoundIndex >= max(0, ex.effectiveEmomRounds - 1)
    }

    var isLastPyramidStep: Bool {
        guard let ex = currentExercise else { return true }
        let count = max(1, ex.pyramidSteps?.count ?? 1)
        return currentPyramidStepIndex >= count - 1
    }

    var isFinalCompletionAction: Bool {
        guard isLastExercise, let ex = currentExercise else { return false }
        switch ex.type {
        case .emom:
            return isLastSet && isLastEmomRound
        case .pyramid:
            return isLastPyramidStep
        case .superset:
            let lastSub = currentSubExerciseIndex >= max(0, (ex.subExercises?.count ?? 1) - 1)
            return isLastSet && lastSub
        case .reps, .isometry, .cardio, .circuit:
            return isLastSet
        }
    }

    var overallProgressFraction: Double {
        let total = max(1, scheda.exercises.count)
        let current = Double(currentExerciseIndex) + currentExerciseProgressFraction
        return min(1.0, max(0.0, current / Double(total)))
    }

    var currentExerciseProgressFraction: Double {
        guard let ex = currentExercise else { return 0 }
        if isResting && pendingExerciseAdvance { return 1.0 }
        switch ex.type {
        case .pyramid:
            let total = max(1, ex.pyramidSteps?.count ?? 1)
            let done = pendingPyramidAdvance ? currentPyramidStepIndex + 1 : currentPyramidStepIndex
            return min(1.0, max(0.0, Double(done) / Double(total)))
        case .emom:
            let total = max(1, ex.sets * ex.effectiveEmomRounds)
            let done = isResting
                ? (currentSetIndex + 1) * ex.effectiveEmomRounds
                : currentSetIndex * ex.effectiveEmomRounds + currentEmomRoundIndex
            return min(1.0, max(0.0, Double(done) / Double(total)))
        case .superset:
            let subCount = max(1, ex.subExercises?.count ?? 1)
            let total = max(1, ex.sets * subCount)
            let done = isResting
                ? (currentSetIndex + 1) * subCount
                : currentSetIndex * subCount + currentSubExerciseIndex
            return min(1.0, max(0.0, Double(done) / Double(total)))
        case .reps, .isometry, .cardio, .circuit:
            let total = max(1, ex.sets)
            let done = isResting ? currentSetIndex + 1 : currentSetIndex
            return min(1.0, max(0.0, Double(done) / Double(total)))
        }
    }

    func exerciseProgressFraction(at index: Int) -> Double {
        if index < currentExerciseIndex { return 1.0 }
        if index > currentExerciseIndex { return 0.0 }
        return currentExerciseProgressFraction
    }

    var primaryButtonTitle: String {
        if isResting { return "Salta Recupero" }
        guard let ex = currentExercise else { return "Termina" }
        if isFinalCompletionAction {
            return "Termina Allenamento"
        }
        switch ex.type {
        case .emom:
            if !isLastEmomRound { return "Prossimo Round" }
            if !isLastSet { return "Fine Set \(currentSetIndex + 1)" }
            return "Prossimo Esercizio"
        case .circuit:
            return isLastSet ? "Completa Circuito" : "Completa Giro \(currentSetIndex + 1)"
        case .superset:
            let count = ex.subExercises?.count ?? 1
            if currentSubExerciseIndex < count - 1 {
                return "Prossima Stazione"
            }
            return isLastSet ? "Completa Superset" : "Fine Round \(currentSetIndex + 1)"
        case .pyramid:
            return isLastPyramidStep ? "Completa Piramide" : "Completa Step \(currentPyramidStepIndex + 1)"
        case .reps, .isometry, .cardio:
            return isLastSet ? "Completa Esercizio" : "Completa Set \(currentSetIndex + 1)"
        }
    }

    var currentHeaderBadgeText: String {
        guard let ex = currentExercise else { return "" }
        switch ex.type {
        case .pyramid:
            return "Step \(currentPyramidStepIndex + 1) di \(max(1, ex.pyramidSteps?.count ?? 1))"
        case .emom:
            if ex.sets > 1 {
                return "Set \(currentSetIndex + 1)/\(ex.sets) · Round \(currentEmomRoundIndex + 1)/\(ex.effectiveEmomRounds)"
            }
            return "Round \(currentEmomRoundIndex + 1) di \(ex.effectiveEmomRounds)"
        case .circuit:
            return "Giro \(currentSetIndex + 1) di \(ex.sets)"
        case .superset:
            return "Round \(currentSetIndex + 1) di \(ex.sets)"
        case .reps, .isometry, .cardio:
            return "Set \(currentSetIndex + 1) di \(ex.sets)"
        }
    }

    var currentWeightLabel: String {
        guard let ex = currentExercise else { return "Corpo libero" }
        switch ex.type {
        case .pyramid:
            return formatWeight(currentPyramidStep?.weightKg ?? ex.weightKg)
        case .superset:
            return formatWeight(currentSubExercise?.weightKg ?? ex.weightKg)
        default:
            return formatWeight(ex.weightKg)
        }
    }

    var nextRecoveryLabel: String {
        guard let ex = currentExercise else { return "Fine" }
        switch ex.type {
        case .emom:
            if !isLastEmomRound {
                return formatDuration(emomRoundRemainingSeconds)
            }
            if !isLastSet {
                return formatDuration(ex.restSeconds)
            }
            return ex.transitionRestSeconds > 0 ? formatDuration(ex.transitionRestSeconds) : (isLastExercise ? "Fine Scheda" : "Prossimo Es.")
        case .pyramid:
            if !isLastPyramidStep {
                return formatDuration(currentPyramidStep?.restSeconds ?? 0)
            }
            return ex.transitionRestSeconds > 0 ? formatDuration(ex.transitionRestSeconds) : (isLastExercise ? "Fine Scheda" : "Prossimo Es.")
        case .reps, .isometry, .cardio, .superset, .circuit:
            if !isLastSet {
                return formatDuration(ex.restSeconds)
            }
            return ex.transitionRestSeconds > 0 ? formatDuration(ex.transitionRestSeconds) : (isLastExercise ? "Fine Scheda" : "Prossimo Es.")
        }
    }

    var upcomingRestPreview: (title: String, subtitle: String, weightKg: Double?) {
        guard let ex = currentExercise else {
            return ("Allenamento", "", nil)
        }
        if pendingExerciseAdvance {
            let nextIdx = currentExerciseIndex + 1
            if scheda.exercises.indices.contains(nextIdx) {
                let nextEx = scheda.exercises[nextIdx]
                return (nextEx.name, nextEx.summaryLine, nextEx.weightKg)
            }
            return ("Fine Allenamento", "Ultimo passo", nil)
        }
        if ex.type == .pyramid, pendingPyramidAdvance {
            let nextStepIdx = currentPyramidStepIndex + 1
            let step = ex.pyramidSteps?[safe: nextStepIdx]
            let reps = step.map { isMaxTarget($0.reps) ? "MAX reps" : "\($0.reps) reps" } ?? ""
            return (ex.name, "Step \(nextStepIdx + 1) di \(ex.pyramidSteps?.count ?? 1) · \(reps)", step?.weightKg ?? ex.weightKg)
        }
        if ex.type == .emom {
            return (ex.name, "Set \(currentSetIndex + 2)/\(ex.sets) · Round 1/\(ex.effectiveEmomRounds)", ex.weightKg)
        }
        if ex.type == .circuit {
            return (ex.name, "Giro \(currentSetIndex + 2) di \(ex.sets)", ex.weightKg)
        }
        if ex.type == .superset {
            return (ex.name, "Round \(currentSetIndex + 2) di \(ex.sets)", ex.weightKg)
        }
        return (ex.name, "Set \(currentSetIndex + 2) di \(ex.sets)", ex.weightKg)
    }

    var isCurrentTargetDurationBased: Bool {
        guard let ex = currentExercise else { return false }
        if ex.type == .isometry || ex.type == .cardio { return true }
        if ex.type == .superset { return currentSubExercise?.type.isDurationBased == true }
        return false
    }

    var currentTargetDurationSeconds: Int {
        guard let ex = currentExercise else { return 0 }
        if ex.type == .superset { return max(0, currentSubExercise?.durationSeconds ?? 0) }
        return max(0, ex.durationSeconds)
    }

    var isCurrentTargetMaxDuration: Bool {
        isCurrentTargetDurationBased && currentTargetDurationSeconds == 0
    }

    var emomRoundProgressRatio: Double {
        guard let ex = currentExercise else { return 0 }
        let total = Double(max(1, ex.effectiveEmomRoundDuration))
        return min(1.0, max(0.0, Double(emomRoundRemainingSeconds) / total))
    }

    var restProgressRatio: Double {
        guard restTotalSeconds > 0 else { return 0 }
        return min(1.0, max(0.0, Double(restRemainingSeconds) / Double(restTotalSeconds)))
    }

    func exerciseNote(at index: Int) -> String {
        exerciseNotesByIndex[index] ?? ""
    }

    func hasNote(at index: Int) -> Bool {
        !(exerciseNotesByIndex[index] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
                WorkoutAudioManager.shared.playTimerFinishedBeep()
                startOrUpdateLiveActivity()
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
        Haptics.medium()
        if isResting {
            skipRest()
            return
        }
        guard let ex = currentExercise else { return }

        switch ex.type {
        case .emom:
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
            if let step = currentPyramidStep, isMaxTarget(step.reps) {
                pendingMaxRecordRequest = MaxRecordRequest(
                    exerciseIndex: currentExerciseIndex,
                    exerciseName: ex.name,
                    setLabel: "Step \(currentPyramidStepIndex + 1)",
                    metric: .reps,
                    suggestedValue: nil
                )
                return
            }
            advancePyramidAfterStep()

        case .circuit:
            pauseCircuitStopwatch()
            let lapSecs = circuitStopwatchElapsed
            circuitLapTimes.append(lapSecs)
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
            stopIsometryTimer()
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
                    suggestedValue: isometryStopwatchElapsed > 0 ? isometryStopwatchElapsed : nil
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
                    suggestedValue: nil
                )
                return
            }
            advanceStandardAfterSet()
        }
    }

    func confirmMaxPerformance(value: Double?) {
        guard let request = pendingMaxRecordRequest else { return }
        pendingMaxRecordRequest = nil

        if scheda.exercises.indices.contains(request.exerciseIndex) {
            var records = scheda.exercises[request.exerciseIndex].completedSetsRecords ?? []
            let slotIndex = scheda.exercises[request.exerciseIndex].type == .pyramid ? currentPyramidStepIndex : currentSetIndex
            while records.count <= slotIndex {
                records.append(nil)
            }
            records[slotIndex] = value
            scheda.exercises[request.exerciseIndex].completedSetsRecords = records
        }

        if let ex = currentExercise, ex.type == .pyramid {
            advancePyramidAfterStep()
        } else {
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
            startOrUpdateLiveActivity()
            persistCheckpoint(force: true)
        }
    }

    private func queueNextExerciseFlow() {
        guard let ex = currentExercise else { return }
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

    // MARK: - EMOM

    func toggleEmomTimer() {
        guard let ex = currentExercise, ex.type == .emom else { return }
        Haptics.light()
        if emomActive {
            pauseEmomTimer()
        } else {
            let secs = emomRoundRemainingSeconds > 0 ? emomRoundRemainingSeconds : ex.effectiveEmomRoundDuration
            emomRoundRemainingSeconds = secs
            let end = Date().addingTimeInterval(TimeInterval(secs))
            emomRoundEndDate = end
            emomActive = true
            lastEmomBeepSecond = nil
            WorkoutNotificationManager.shared.scheduleTimerNotification(
                title: "EMOM — Round \(currentEmomRoundIndex + 1)/\(ex.effectiveEmomRounds)",
                body: "Tempo scaduto per \(ex.name)",
                fireDate: end,
                identifier: WorkoutNotificationManager.emomIdentifier
            )
            WorkoutVoiceCoach.shared.announceEmomNextRound(delay: 0.45)
            startOrUpdateLiveActivity()
            persistCheckpoint(force: true)
        }
    }

    private func pauseEmomTimer() {
        if let end = emomRoundEndDate {
            emomRoundRemainingSeconds = remainingSeconds(until: end)
        }
        emomActive = false
        emomRoundEndDate = nil
        lastEmomBeepSecond = nil
        WorkoutNotificationManager.shared.cancelTimerNotification(identifier: WorkoutNotificationManager.emomIdentifier)
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func stopEmomTimer() {
        emomActive = false
        emomRoundEndDate = nil
        lastEmomBeepSecond = nil
        WorkoutNotificationManager.shared.cancelTimerNotification(identifier: WorkoutNotificationManager.emomIdentifier)
    }

    func resetEmomTimer() {
        guard let ex = currentExercise, ex.type == .emom else { return }
        Haptics.medium()
        stopEmomTimer()
        emomWorkFinished = false
        emomRoundRemainingSeconds = ex.effectiveEmomRoundDuration
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func toggleEmomWorkFinished() {
        Haptics.light()
        emomWorkFinished.toggle()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func jumpToEmomRound(_ roundIndex: Int) {
        guard let ex = currentExercise, ex.type == .emom else { return }
        Haptics.light()
        stopEmomTimer()
        emomWorkFinished = false
        currentEmomRoundIndex = min(max(0, roundIndex), ex.effectiveEmomRounds - 1)
        emomRoundRemainingSeconds = ex.effectiveEmomRoundDuration
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    // MARK: - Isometria / Cardio

    func toggleIsometryTimer() {
        Haptics.light()
        if isCurrentTargetMaxDuration {
            if isometryStopwatchActive {
                pauseIsometryStopwatch()
            } else {
                isometryStopwatchStartDate = Date()
                isometryStopwatchActive = true
            }
            return
        }

        if isometryActive {
            if let end = isometryEndDate {
                isometryRemainingSeconds = remainingSeconds(until: end)
            }
            isometryActive = false
            isometryEndDate = nil
            lastIsoBeepSecond = nil
            WorkoutNotificationManager.shared.cancelTimerNotification(identifier: WorkoutNotificationManager.isometryIdentifier)
        } else {
            let target = currentTargetDurationSeconds
            let secs = isometryRemainingSeconds > 0 ? isometryRemainingSeconds : max(1, target)
            isometryRemainingSeconds = secs
            let end = Date().addingTimeInterval(TimeInterval(secs))
            isometryEndDate = end
            isometryActive = true
            lastIsoBeepSecond = nil
            WorkoutNotificationManager.shared.scheduleTimerNotification(
                title: "Tempo completato",
                body: currentExercise?.name ?? "Esercizio",
                fireDate: end,
                identifier: WorkoutNotificationManager.isometryIdentifier
            )
        }
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    func resetIsometryTimer() {
        Haptics.medium()
        stopIsometryTimer()
        resetIsometryStopwatch()
        configureIsometryForCurrentTarget()
        startOrUpdateLiveActivity()
        persistCheckpoint(force: true)
    }

    private func stopIsometryTimer() {
        isometryActive = false
        isometryEndDate = nil
        lastIsoBeepSecond = nil
        WorkoutNotificationManager.shared.cancelTimerNotification(identifier: WorkoutNotificationManager.isometryIdentifier)
    }

    private func pauseIsometryStopwatch() {
        if let start = isometryStopwatchStartDate {
            isometryStopwatchAccumulated += max(0, Int(Date().timeIntervalSince(start)))
            isometryStopwatchElapsed = isometryStopwatchAccumulated
        }
        isometryStopwatchStartDate = nil
        isometryStopwatchActive = false
    }

    private func resetIsometryStopwatch() {
        isometryStopwatchActive = false
        isometryStopwatchStartDate = nil
        isometryStopwatchAccumulated = 0
        isometryStopwatchElapsed = 0
    }

    // MARK: - Circuito Stopwatch

    func toggleCircuitStopwatch() {
        Haptics.light()
        if circuitStopwatchActive {
            pauseCircuitStopwatch()
        } else {
            circuitStopwatchStartDate = Date()
            circuitStopwatchActive = true
        }
        persistCheckpoint(force: true)
    }

    private func pauseCircuitStopwatch() {
        if let start = circuitStopwatchStartDate {
            circuitStopwatchAccumulated += max(0, Int(Date().timeIntervalSince(start)))
            circuitStopwatchElapsed = circuitStopwatchAccumulated
        }
        circuitStopwatchStartDate = nil
        circuitStopwatchActive = false
    }

    func resetCircuitStopwatch() {
        circuitStopwatchActive = false
        circuitStopwatchStartDate = nil
        circuitStopwatchAccumulated = 0
        circuitStopwatchElapsed = 0
    }

    // MARK: - Navigazione Esercizi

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

    private func configureIsometryForCurrentTarget() {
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
        schedeStore: SchedeStore?
    ) async {
        guard scheda.exercises.indices.contains(index) else { return }
        scheda.exercises[index] = updated

        if index == currentExerciseIndex {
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

        if persistToTemplate, let schedeStore {
            if let refreshed = try? await schedeStore.saveUpdatedScheda(scheda, userId: userId) {
                // Mantiene record e note locali in memoria
                var merged = refreshed
                for i in merged.exercises.indices where scheda.exercises.indices.contains(i) {
                    merged.exercises[i].completedSetsRecords = scheda.exercises[i].completedSetsRecords
                    merged.exercises[i].lapDurationsSeconds = scheda.exercises[i].lapDurationsSeconds
                    merged.exercises[i].totalCircuitDurationSeconds = scheda.exercises[i].totalCircuitDurationSeconds
                }
                scheda = merged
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

    // MARK: - Ciclo di Vita & Persistenza

    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if sessionStartDate == nil && !isCompleted {
                sessionStartDate = Date()
            }
            tick()
            startOrUpdateLiveActivity()
        case .inactive, .background:
            if let start = sessionStartDate {
                accumulatedWorkoutSeconds += max(0, Int(Date().timeIntervalSince(start)))
                workoutElapsedSeconds = accumulatedWorkoutSeconds
                sessionStartDate = nil
            }
            persistCheckpoint(force: true)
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

        let checkpoint = ActiveWorkoutCheckpoint(
            userId: userId,
            scheda: scheda,
            currentExerciseIndex: currentExerciseIndex,
            currentSetIndex: currentSetIndex,
            currentSubExerciseIndex: currentSubExerciseIndex,
            currentPyramidStepIndex: currentPyramidStepIndex,
            currentEmomRoundIndex: currentEmomRoundIndex,
            isResting: isResting,
            restEndDate: restEndDate,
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
            savedAt: now
        )
        WorkoutCheckpointStore.save(checkpoint)
    }

    func saveAndExit() {
        tickerTask?.cancel()
        if let start = sessionStartDate {
            accumulatedWorkoutSeconds += max(0, Int(Date().timeIntervalSince(start)))
            workoutElapsedSeconds = accumulatedWorkoutSeconds
            sessionStartDate = nil
        }
        persistCheckpoint(force: true)
        WorkoutVoiceCoach.shared.stopSpeaking()
        WorkoutNotificationManager.shared.cancelAllWorkoutNotifications()
        WorkoutLiveActivityManager.shared.endAll()
    }

    func abandonWorkout() {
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

        let result = await WorkoutRunRepository.saveCompletedWorkout(
            userId: userId,
            schedaId: scheda.idScheda,
            workoutName: scheda.nome,
            exercises: scheda.exercises,
            durationSeconds: workoutElapsedSeconds,
            generalNote: generalNote,
            exerciseNotesByIndex: exerciseNotesByIndex
        )
        WorkoutCheckpointStore.clear(userId: userId)
        saveResult = result
        isSavingWorkout = false
        isCompleted = true
        Haptics.success()
        WorkoutVoiceCoach.shared.announceWorkoutCompleted()
    }

    // MARK: - Comandi Vocali & Rep Counter

    var canUseRepCounter: Bool {
        guard !isResting, let ex = currentExercise else { return false }
        if ex.type == .isometry || ex.type == .cardio {
            return false
        }
        if let auto = ex.autoCountType?.trimmingCharacters(in: .whitespacesAndNewlines), !auto.isEmpty {
            return true
        }
        let activeName: String
        switch ex.type {
        case .reps, .pyramid:
            activeName = ex.name
        case .superset, .emom, .circuit:
            guard let sub = currentSubExercise else { return false }
            if sub.type.isDurationBased {
                return false
            }
            activeName = sub.name
        case .isometry, .cardio:
            return false
        }
        return RepExerciseProfile.inferSupported(from: activeName) != nil
    }

    var currentTargetRepsForRepCounter: Int {
        guard let ex = currentExercise else { return 0 }
        switch ex.type {
        case .reps:
            return max(0, ex.reps)
        case .pyramid:
            return max(0, currentPyramidStep?.reps ?? 0)
        case .superset, .emom, .circuit:
            return max(0, currentSubExercise?.reps ?? ex.reps)
        case .isometry, .cardio:
            return 0
        }
    }

    func handleVoiceCommand(_ command: WorkoutVoiceCommand) {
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
        case .toggleTimer:
            guard let ex = currentExercise else { return }
            switch ex.type {
            case .emom:
                toggleEmomTimer()
            case .isometry, .cardio:
                toggleIsometryTimer()
            case .circuit:
                toggleCircuitStopwatch()
            case .superset:
                if isCurrentTargetDurationBased {
                    toggleIsometryTimer()
                }
            default:
                break
            }
        }
    }

    func completeSetFromRepCounter(recordedReps: Int) {
        guard let ex = currentExercise else { return }
        if ex.type == .reps && isMaxTarget(ex.reps) && recordedReps > 0 {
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

    private func startOrUpdateLiveActivity(forceStart: Bool = false) {
        let state = buildLiveActivityState()
        if forceStart || !hasStartedLiveActivity {
            hasStartedLiveActivity = true
            WorkoutLiveActivityManager.shared.start(workoutName: scheda.nome, initialState: state)
        } else {
            WorkoutLiveActivityManager.shared.update(state: state)
        }
    }

    private func buildLiveActivityState() -> WorkoutActivityAttributes.ContentState {
        if isResting {
            let preview = upcomingRestPreview
            return WorkoutActivityAttributes.ContentState(
                exerciseName: "Recupero",
                subtitle: "Prossimo: \(preview.title)",
                phase: .rest,
                timerEndDate: restEndDate,
                isPaused: false,
                progressFraction: overallProgressFraction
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
        if ex.type == .emom {
            return WorkoutActivityAttributes.ContentState(
                exerciseName: ex.name,
                subtitle: currentHeaderBadgeText,
                phase: .emom,
                timerEndDate: emomActive ? emomRoundEndDate : nil,
                isPaused: !emomActive,
                progressFraction: overallProgressFraction
            )
        }
        return WorkoutActivityAttributes.ContentState(
            exerciseName: ex.name,
            subtitle: currentHeaderBadgeText,
            phase: .work,
            timerEndDate: isometryActive ? isometryEndDate : nil,
            isPaused: !isometryActive,
            progressFraction: overallProgressFraction
        )
    }

    private func remainingSeconds(until endDate: Date) -> Int {
        max(0, Int(ceil(endDate.timeIntervalSinceNow)))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
