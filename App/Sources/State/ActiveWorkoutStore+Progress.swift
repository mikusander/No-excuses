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
        let total = Double(max(1, scheda.exercises.count))
        let sum = scheda.exercises.indices.reduce(0.0) { acc, idx in
            acc + exerciseProgressFraction(at: idx)
        }
        return min(1.0, max(0.0, sum / total))
    }

    enum ExerciseCompletionStatus: Equatable, Sendable {
        case completed
        case inProgress
        case partial
        case notStarted
    }

    var completedExercisesCount: Int {
        scheda.exercises.filter { completedExerciseIds.contains($0.id) }.count
    }

    func isSlotCompleted(exerciseId: String, slot: Int) -> Bool {
        completedSlotsByExerciseId[exerciseId]?.contains(slot) == true
    }

    func completionStatus(at index: Int) -> ExerciseCompletionStatus {
        guard scheda.exercises.indices.contains(index) else { return .notStarted }
        let ex = scheda.exercises[index]
        if completedExerciseIds.contains(ex.id) { return .completed }
        if index == currentExerciseIndex { return .inProgress }
        if let slots = completedSlotsByExerciseId[ex.id], !slots.isEmpty { return .partial }
        if let records = ex.completedSetsRecords, records.contains(where: { ($0 ?? 0) > 0 }) { return .partial }
        return .notStarted
    }

    var currentExerciseProgressFraction: Double {
        guard let ex = currentExercise else { return 0 }
        if completedExerciseIds.contains(ex.id) { return 1.0 }
        if isResting && pendingExerciseAdvance { return 1.0 }
        let total = max(1, timelineCount)
        let completedSlots = completedSlotsByExerciseId[ex.id]?.count ?? 0
        if completedSlots > 0 {
            return min(1.0, max(0.0, Double(completedSlots) / Double(total)))
        }
        switch ex.type {
        case .pyramid:
            let count = max(1, ex.pyramidSteps?.count ?? 1)
            let done = pendingPyramidAdvance ? currentPyramidStepIndex + 1 : currentPyramidStepIndex
            return min(1.0, max(0.0, Double(done) / Double(count)))
        case .emom:
            let emomTotal = max(1, ex.sets * ex.effectiveEmomRounds)
            let done =
                isResting
                ? (currentSetIndex + 1) * ex.effectiveEmomRounds
                : currentSetIndex * ex.effectiveEmomRounds + currentEmomRoundIndex
            return min(1.0, max(0.0, Double(done) / Double(emomTotal)))
        case .superset:
            let subCount = max(1, ex.subExercises?.count ?? 1)
            let ssTotal = max(1, ex.sets * subCount)
            let done =
                isResting
                ? (currentSetIndex + 1) * subCount
                : currentSetIndex * subCount + currentSubExerciseIndex
            return min(1.0, max(0.0, Double(done) / Double(ssTotal)))
        case .reps, .isometry, .cardio, .circuit:
            let setsTotal = max(1, ex.sets)
            let done = isResting ? currentSetIndex + 1 : currentSetIndex
            return min(1.0, max(0.0, Double(done) / Double(setsTotal)))
        }
    }

    func exerciseProgressFraction(at index: Int) -> Double {
        guard scheda.exercises.indices.contains(index) else { return 0.0 }
        let ex = scheda.exercises[index]
        if completedExerciseIds.contains(ex.id) { return 1.0 }
        if index == currentExerciseIndex { return currentExerciseProgressFraction }
        let slotsCount = completedSlotsByExerciseId[ex.id]?.count ?? 0
        guard slotsCount > 0 else { return 0.0 }
        let total: Int
        switch ex.type {
        case .pyramid: total = max(1, ex.pyramidSteps?.count ?? 1)
        case .emom: total = max(1, ex.sets * ex.effectiveEmomRounds)
        case .superset: total = max(1, ex.sets * max(1, ex.subExercises?.count ?? 1))
        default: total = max(1, ex.sets)
        }
        return min(1.0, max(0.0, Double(slotsCount) / Double(total)))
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

    struct UpcomingRestDetails: Equatable, Sendable {
        let badge: String
        let title: String
        let structureBadge: String?
        let positionLabel: String
        let targetLabel: String
        let weightKg: Double?
        let weightLabel: String
        let canEditWeight: Bool
        let subExercises: [SubExercise]
        let instructionNote: String?
        let isEndOfWorkout: Bool
    }

    var upcomingRestDetails: UpcomingRestDetails {
        guard let ex = currentExercise else {
            return UpcomingRestDetails(
                badge: "In arrivo",
                title: "Allenamento",
                structureBadge: nil,
                positionLabel: "",
                targetLabel: "",
                weightKg: nil,
                weightLabel: "Corpo libero",
                canEditWeight: false,
                subExercises: [],
                instructionNote: nil,
                isEndOfWorkout: false
            )
        }

        if pendingExerciseAdvance {
            let nextIdx = currentExerciseIndex + 1
            if scheda.exercises.indices.contains(nextIdx) {
                let nextEx = scheda.exercises[nextIdx]
                let structure = nextEx.type == .reps ? nil : nextEx.type.badgeName
                let pos: String
                let target: String
                let weight: Double?
                let canEdit: Bool
                switch nextEx.type {
                case .pyramid:
                    let step = nextEx.pyramidSteps?.first
                    pos = "Step 1 di \(max(1, nextEx.pyramidSteps?.count ?? 1))"
                    target = step?.targetLabel ?? nextEx.summaryLine
                    weight = step?.weightKg ?? nextEx.weightKg
                    canEdit = true
                case .emom:
                    pos = nextEx.sets > 1 ? "Set 1/\(nextEx.sets) · Round 1/\(nextEx.effectiveEmomRounds)" : "Round 1 di \(nextEx.effectiveEmomRounds)"
                    target = "\(formatDuration(nextEx.effectiveEmomRoundDuration)) per round"
                    weight = nextEx.weightKg
                    canEdit = false
                case .superset:
                    let firstSub = nextEx.subExercises?.first
                    pos = "Round 1 di \(max(1, nextEx.sets))"
                    target = "\(nextEx.subExercises?.count ?? 0) esercizi"
                    weight = firstSub?.weightKg ?? nextEx.weightKg
                    canEdit = firstSub != nil
                case .circuit:
                    pos = "Giro 1 di \(max(1, nextEx.sets))"
                    target = "\(nextEx.subExercises?.count ?? 0) stazioni"
                    weight = nextEx.weightKg
                    canEdit = false
                case .isometry, .cardio:
                    pos = "Set 1 di \(max(1, nextEx.sets))"
                    target = isMaxTarget(nextEx.durationSeconds) ? "MAX (\(nextEx.type.displayName))" : formatDuration(nextEx.durationSeconds)
                    weight = nextEx.weightKg
                    canEdit = true
                case .reps:
                    pos = "Set 1 di \(max(1, nextEx.sets))"
                    target = isMaxTarget(nextEx.reps) ? "MAX reps" : "\(nextEx.reps) reps"
                    weight = nextEx.weightKg
                    canEdit = true
                }

                return UpcomingRestDetails(
                    badge: "Nuovo Esercizio",
                    title: nextEx.name.isEmpty ? "Esercizio \(nextIdx + 1)" : nextEx.name,
                    structureBadge: structure,
                    positionLabel: pos,
                    targetLabel: target,
                    weightKg: weight,
                    weightLabel: formatWeight(weight),
                    canEditWeight: canEdit,
                    subExercises: nextEx.subExercises ?? [],
                    instructionNote: nextEx.instructionNote,
                    isEndOfWorkout: false
                )
            }
            return UpcomingRestDetails(
                badge: "Fine Allenamento",
                title: "Ultimo recupero",
                structureBadge: nil,
                positionLabel: "Sessione completata",
                targetLabel: "",
                weightKg: nil,
                weightLabel: "Corpo libero",
                canEditWeight: false,
                subExercises: [],
                instructionNote: nil,
                isEndOfWorkout: true
            )
        }

        if ex.type == .pyramid, pendingPyramidAdvance {
            let nextStepIdx = currentPyramidStepIndex + 1
            let step = ex.pyramidSteps.flatMap { $0.indices.contains(nextStepIdx) ? $0[nextStepIdx] : nil }
            let weight = step?.weightKg ?? ex.weightKg
            return UpcomingRestDetails(
                badge: "Prossimo Step",
                title: ex.name,
                structureBadge: ex.type.badgeName,
                positionLabel: "Step \(nextStepIdx + 1) di \(max(1, ex.pyramidSteps?.count ?? 1))",
                targetLabel: step?.targetLabel ?? "",
                weightKg: weight,
                weightLabel: formatWeight(weight),
                canEditWeight: true,
                subExercises: [],
                instructionNote: step?.instructionNote ?? ex.instructionNote,
                isEndOfWorkout: false
            )
        }

        let nextSetNum = currentSetIndex + 2
        switch ex.type {
        case .emom:
            return UpcomingRestDetails(
                badge: "Prossimo Set",
                title: ex.name,
                structureBadge: ex.type.badgeName,
                positionLabel: "Set \(nextSetNum)/\(ex.sets) · Round 1/\(ex.effectiveEmomRounds)",
                targetLabel: "\(formatDuration(ex.effectiveEmomRoundDuration)) per round",
                weightKg: ex.weightKg,
                weightLabel: formatWeight(ex.weightKg),
                canEditWeight: false,
                subExercises: ex.subExercises ?? [],
                instructionNote: ex.instructionNote,
                isEndOfWorkout: false
            )
        case .circuit:
            return UpcomingRestDetails(
                badge: "Prossimo Giro",
                title: ex.name,
                structureBadge: ex.type.badgeName,
                positionLabel: "Giro \(nextSetNum) di \(ex.sets)",
                targetLabel: "\(ex.subExercises?.count ?? 0) stazioni",
                weightKg: ex.weightKg,
                weightLabel: formatWeight(ex.weightKg),
                canEditWeight: false,
                subExercises: ex.subExercises ?? [],
                instructionNote: ex.instructionNote,
                isEndOfWorkout: false
            )
        case .superset:
            let firstSub = ex.subExercises?.first
            let weight = firstSub?.weightKg ?? ex.weightKg
            return UpcomingRestDetails(
                badge: "Prossimo Round",
                title: ex.name,
                structureBadge: ex.type.badgeName,
                positionLabel: "Round \(nextSetNum) di \(ex.sets)",
                targetLabel: "\(ex.subExercises?.count ?? 0) esercizi",
                weightKg: weight,
                weightLabel: formatWeight(weight),
                canEditWeight: firstSub != nil,
                subExercises: ex.subExercises ?? [],
                instructionNote: ex.instructionNote,
                isEndOfWorkout: false
            )
        case .isometry, .cardio:
            return UpcomingRestDetails(
                badge: "Prossimo Set",
                title: ex.name,
                structureBadge: ex.type.badgeName,
                positionLabel: "Set \(nextSetNum) di \(ex.sets)",
                targetLabel: isMaxTarget(ex.durationSeconds) ? "MAX (\(ex.type.displayName))" : formatDuration(ex.durationSeconds),
                weightKg: ex.weightKg,
                weightLabel: formatWeight(ex.weightKg),
                canEditWeight: true,
                subExercises: [],
                instructionNote: ex.instructionNote,
                isEndOfWorkout: false
            )
        default:
            return UpcomingRestDetails(
                badge: "Prossimo Set",
                title: ex.name,
                structureBadge: nil,
                positionLabel: "Set \(nextSetNum) di \(ex.sets)",
                targetLabel: isMaxTarget(ex.reps) ? "MAX reps" : "\(ex.reps) reps",
                weightKg: ex.weightKg,
                weightLabel: formatWeight(ex.weightKg),
                canEditWeight: true,
                subExercises: [],
                instructionNote: ex.instructionNote,
                isEndOfWorkout: false
            )
        }
    }

    var upcomingRestPreview: (title: String, subtitle: String, weightKg: Double?) {
        let details = upcomingRestDetails
        if details.isEndOfWorkout {
            return ("Fine Allenamento", "Ultimo passo", nil)
        }
        let subtitleParts = [details.positionLabel, details.targetLabel].filter { !$0.isEmpty }
        return (details.title, subtitleParts.joined(separator: " · "), details.weightKg)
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
