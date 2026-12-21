import Foundation

extension ActiveWorkoutStore {
    // MARK: - Proprietà derivate

    var currentExercise: Exercise? {
        guard scheda.exercises.indices.contains(currentExerciseIndex) else { return nil }
        return scheda.exercises[currentExerciseIndex]
    }

    var currentSubExercise: SubExercise? {
        guard let ex = currentExercise,
            let subs = ex.subExercises,
            subs.indices.contains(currentSubExerciseIndex)
        else {
            return nil
        }
        return subs[currentSubExerciseIndex]
    }

    var currentPyramidStep: PyramidStep? {
        guard let ex = currentExercise,
            let steps = ex.pyramidSteps,
            steps.indices.contains(currentPyramidStepIndex)
        else {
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
            let done =
                isResting
                ? (currentSetIndex + 1) * ex.effectiveEmomRounds
                : currentSetIndex * ex.effectiveEmomRounds + currentEmomRoundIndex
            return min(1.0, max(0.0, Double(done) / Double(total)))
        case .superset:
            let subCount = max(1, ex.subExercises?.count ?? 1)
            let total = max(1, ex.sets * subCount)
            let done =
                isResting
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
            return ex.transitionRestSeconds > 0
                ? formatDuration(ex.transitionRestSeconds) : (isLastExercise ? "Fine Scheda" : "Prossimo Es.")
        case .pyramid:
            if !isLastPyramidStep {
                return formatDuration(currentPyramidStep?.restSeconds ?? 0)
            }
            return ex.transitionRestSeconds > 0
                ? formatDuration(ex.transitionRestSeconds) : (isLastExercise ? "Fine Scheda" : "Prossimo Es.")
        case .reps, .isometry, .cardio, .superset, .circuit:
            if !isLastSet {
                return formatDuration(ex.restSeconds)
            }
            return ex.transitionRestSeconds > 0
                ? formatDuration(ex.transitionRestSeconds) : (isLastExercise ? "Fine Scheda" : "Prossimo Es.")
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
            let step = ex.pyramidSteps.flatMap { $0.indices.contains(nextStepIdx) ? $0[nextStepIdx] : nil }
            let target = step?.targetLabel ?? ""
            return (ex.name, "Step \(nextStepIdx + 1) di \(ex.pyramidSteps?.count ?? 1) · \(target)", step?.weightKg ?? ex.weightKg)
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
        if ex.type == .pyramid { return currentPyramidStep?.type.isDurationBased == true }
        return false
    }

    var currentTargetDurationSeconds: Int {
        guard let ex = currentExercise else { return 0 }
        if ex.type == .superset { return max(0, currentSubExercise?.durationSeconds ?? 0) }
        if ex.type == .pyramid { return max(0, currentPyramidStep?.durationSeconds ?? 0) }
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
}
