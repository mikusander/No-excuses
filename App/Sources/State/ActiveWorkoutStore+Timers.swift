import Foundation

extension ActiveWorkoutStore {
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

    func pauseEmomTimer() {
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

    func stopIsometryTimer() {
        isometryActive = false
        isometryEndDate = nil
        lastIsoBeepSecond = nil
        WorkoutNotificationManager.shared.cancelTimerNotification(identifier: WorkoutNotificationManager.isometryIdentifier)
    }

    func pauseIsometryStopwatch() {
        if let start = isometryStopwatchStartDate {
            isometryStopwatchAccumulated += max(0, Int(Date().timeIntervalSince(start)))
            isometryStopwatchElapsed = isometryStopwatchAccumulated
        }
        isometryStopwatchStartDate = nil
        isometryStopwatchActive = false
    }

    func resetIsometryStopwatch() {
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

    func pauseCircuitStopwatch() {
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
}
