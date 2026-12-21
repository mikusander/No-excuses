import Foundation

extension PeriodicReportEngine {
    struct UnpackedEntry: Sendable {
        let rawName: String
        let normalizedName: String
        let exerciseIndex: Int
        let setsCount: Int
        let isDurationBased: Bool
        let maxWeightKg: Double?
        let estimated1RM: Double?
        let totalVolumeKg: Double
        let totalReps: Int
        let bestSingleSetReps: Int
        let maxDurationSeconds: Int
    }

    // MARK: - Unpacking Esercizi

    static func unpack(exercises: [Exercise]) -> [UnpackedEntry] {
        var entries: [UnpackedEntry] = []

        for (index, ex) in exercises.enumerated() {
            switch ex.type {
            case .reps:
                let name = sanitizedName(ex.name, fallbackIndex: index)
                let sets = max(1, ex.sets)
                let weight = positiveWeight(ex.weightKg)
                let records = validPositiveRecords(ex.completedSetsRecords)

                let totalReps: Int
                let bestSetReps: Int
                if isMaxTarget(ex.reps), !records.isEmpty {
                    let intReps = records.map { Int($0.rounded()) }
                    totalReps = intReps.reduce(0, +)
                    bestSetReps = intReps.max() ?? 0
                } else {
                    let r = max(0, ex.reps)
                    totalReps = r * sets
                    bestSetReps = r
                }

                let volume = weight.map { $0 * Double(totalReps) } ?? 0
                let e1rm = epley1RM(weightKg: weight, reps: bestSetReps)

                entries.append(
                    UnpackedEntry(
                        rawName: name,
                        normalizedName: WorkoutNoteParser.normalizeName(name),
                        exerciseIndex: index,
                        setsCount: sets,
                        isDurationBased: false,
                        maxWeightKg: weight,
                        estimated1RM: e1rm,
                        totalVolumeKg: volume,
                        totalReps: totalReps,
                        bestSingleSetReps: bestSetReps,
                        maxDurationSeconds: 0
                    ))

            case .isometry, .cardio:
                let name = sanitizedName(ex.name, fallbackIndex: index)
                let sets = max(1, ex.sets)
                let weight = positiveWeight(ex.weightKg)
                let records = validPositiveRecords(ex.completedSetsRecords)
                let maxDur: Int
                if isMaxTarget(ex.durationSeconds), !records.isEmpty {
                    maxDur = Int((records.max() ?? 0).rounded())
                } else if !records.isEmpty {
                    maxDur = max(ex.durationSeconds, Int((records.max() ?? 0).rounded()))
                } else {
                    maxDur = max(0, ex.durationSeconds)
                }

                entries.append(
                    UnpackedEntry(
                        rawName: name,
                        normalizedName: WorkoutNoteParser.normalizeName(name),
                        exerciseIndex: index,
                        setsCount: sets,
                        isDurationBased: true,
                        maxWeightKg: weight,
                        estimated1RM: nil,
                        totalVolumeKg: 0,
                        totalReps: 0,
                        bestSingleSetReps: 0,
                        maxDurationSeconds: maxDur
                    ))

            case .pyramid:
                let name = sanitizedName(ex.name, fallbackIndex: index)
                let steps = ex.pyramidSteps ?? []
                guard !steps.isEmpty else {
                    let sets = max(1, ex.sets)
                    let weight = positiveWeight(ex.weightKg)
                    let totalReps = max(0, ex.reps) * sets
                    entries.append(
                        UnpackedEntry(
                            rawName: name,
                            normalizedName: WorkoutNoteParser.normalizeName(name),
                            exerciseIndex: index,
                            setsCount: sets,
                            isDurationBased: false,
                            maxWeightKg: weight,
                            estimated1RM: epley1RM(weightKg: weight, reps: max(0, ex.reps)),
                            totalVolumeKg: weight.map { $0 * Double(totalReps) } ?? 0,
                            totalReps: totalReps,
                            bestSingleSetReps: max(0, ex.reps),
                            maxDurationSeconds: 0
                        ))
                    continue
                }

                var maxW: Double?
                var best1RM: Double?
                var totalVol: Double = 0
                var totalReps = 0
                var bestSingleReps = 0

                for (stepIndex, step) in steps.enumerated() {
                    let stepW = positiveWeight(step.weightKg ?? ex.weightKg)
                    let records = ex.completedSetsRecords ?? []
                    let actual = records.indices.contains(stepIndex) ? records[stepIndex] : nil
                    let r =
                        isMaxTarget(step.reps)
                        ? (actual.flatMap { WorkoutLimits.validRecord($0) ? Int($0.rounded()) : nil } ?? 0) : step.reps
                    totalReps += r
                    bestSingleReps = max(bestSingleReps, r)
                    if let stepW {
                        maxW = max(maxW ?? 0, stepW)
                        totalVol += stepW * Double(r)
                        if let candidate = epley1RM(weightKg: stepW, reps: r) {
                            best1RM = max(best1RM ?? 0, candidate)
                        }
                    }
                }

                entries.append(
                    UnpackedEntry(
                        rawName: name,
                        normalizedName: WorkoutNoteParser.normalizeName(name),
                        exerciseIndex: index,
                        setsCount: steps.count,
                        isDurationBased: false,
                        maxWeightKg: maxW,
                        estimated1RM: best1RM,
                        totalVolumeKg: totalVol,
                        totalReps: totalReps,
                        bestSingleSetReps: bestSingleReps,
                        maxDurationSeconds: 0
                    ))

            case .emom:
                // Mantiene rigorosamente separati Set (ex.sets) e Round (ex.effectiveEmomRounds)
                let effectiveSets = max(1, ex.sets) * ex.effectiveEmomRounds
                let subs = ex.subExercises ?? []
                if subs.isEmpty {
                    let name = sanitizedName(ex.name, fallbackIndex: index)
                    let weight = positiveWeight(ex.weightKg)
                    let totalReps = max(0, ex.reps) * effectiveSets
                    entries.append(
                        UnpackedEntry(
                            rawName: name,
                            normalizedName: WorkoutNoteParser.normalizeName(name),
                            exerciseIndex: index,
                            setsCount: effectiveSets,
                            isDurationBased: false,
                            maxWeightKg: weight,
                            estimated1RM: epley1RM(weightKg: weight, reps: max(0, ex.reps)),
                            totalVolumeKg: weight.map { $0 * Double(totalReps) } ?? 0,
                            totalReps: totalReps,
                            bestSingleSetReps: max(0, ex.reps),
                            maxDurationSeconds: ex.effectiveEmomRoundDuration
                        ))
                } else {
                    for sub in subs {
                        let subName = sanitizedName(sub.name, fallbackIndex: index)
                        let subW = positiveWeight(sub.weightKg ?? ex.weightKg)
                        if sub.type.isDurationBased {
                            entries.append(
                                UnpackedEntry(
                                    rawName: subName,
                                    normalizedName: WorkoutNoteParser.normalizeName(subName),
                                    exerciseIndex: index,
                                    setsCount: effectiveSets,
                                    isDurationBased: true,
                                    maxWeightKg: subW,
                                    estimated1RM: nil,
                                    totalVolumeKg: 0,
                                    totalReps: 0,
                                    bestSingleSetReps: 0,
                                    maxDurationSeconds: max(0, sub.durationSeconds)
                                ))
                        } else {
                            let r = max(0, sub.reps)
                            let totalReps = r * effectiveSets
                            entries.append(
                                UnpackedEntry(
                                    rawName: subName,
                                    normalizedName: WorkoutNoteParser.normalizeName(subName),
                                    exerciseIndex: index,
                                    setsCount: effectiveSets,
                                    isDurationBased: false,
                                    maxWeightKg: subW,
                                    estimated1RM: epley1RM(weightKg: subW, reps: r),
                                    totalVolumeKg: subW.map { $0 * Double(totalReps) } ?? 0,
                                    totalReps: totalReps,
                                    bestSingleSetReps: r,
                                    maxDurationSeconds: 0
                                ))
                        }
                    }
                }

            case .superset, .circuit:
                let effectiveSets = max(1, ex.sets)
                let subs = ex.subExercises ?? []
                if subs.isEmpty {
                    let name = sanitizedName(ex.name, fallbackIndex: index)
                    entries.append(
                        UnpackedEntry(
                            rawName: name,
                            normalizedName: WorkoutNoteParser.normalizeName(name),
                            exerciseIndex: index,
                            setsCount: effectiveSets,
                            isDurationBased: false,
                            maxWeightKg: positiveWeight(ex.weightKg),
                            estimated1RM: nil,
                            totalVolumeKg: 0,
                            totalReps: 0,
                            bestSingleSetReps: 0,
                            maxDurationSeconds: 0
                        ))
                } else {
                    for sub in subs {
                        let subName = sanitizedName(sub.name, fallbackIndex: index)
                        let subW = positiveWeight(sub.weightKg ?? ex.weightKg)
                        if sub.type.isDurationBased {
                            entries.append(
                                UnpackedEntry(
                                    rawName: subName,
                                    normalizedName: WorkoutNoteParser.normalizeName(subName),
                                    exerciseIndex: index,
                                    setsCount: effectiveSets,
                                    isDurationBased: true,
                                    maxWeightKg: subW,
                                    estimated1RM: nil,
                                    totalVolumeKg: 0,
                                    totalReps: 0,
                                    bestSingleSetReps: 0,
                                    maxDurationSeconds: max(0, sub.durationSeconds)
                                ))
                        } else {
                            let r = max(0, sub.reps)
                            let totalReps = r * effectiveSets
                            entries.append(
                                UnpackedEntry(
                                    rawName: subName,
                                    normalizedName: WorkoutNoteParser.normalizeName(subName),
                                    exerciseIndex: index,
                                    setsCount: effectiveSets,
                                    isDurationBased: false,
                                    maxWeightKg: subW,
                                    estimated1RM: epley1RM(weightKg: subW, reps: r),
                                    totalVolumeKg: subW.map { $0 * Double(totalReps) } ?? 0,
                                    totalReps: totalReps,
                                    bestSingleSetReps: r,
                                    maxDurationSeconds: 0
                                ))
                        }
                    }
                }
            }
        }

        return entries
    }

    static func estimateSetsAndVolume(for exercises: [Exercise]) -> (sets: Int, volumeKg: Double) {
        let entries = unpack(exercises: exercises)
        let totalSets = entries.reduce(0) { $0 + $1.setsCount }
        let totalVolume = entries.reduce(0.0) { $0 + $1.totalVolumeKg }
        return (totalSets, totalVolume)
    }

    // MARK: - Classificazione Gruppo Muscolare

    static func classifyMuscleGroup(exerciseName: String, isDurationBased: Bool) -> MuscleGroup {
        let norm = WorkoutNoteParser.normalizeName(exerciseName)

        let rules: [(MuscleGroup, [String])] = [
            (.petto, ["panca", "bench", "chest", "pettor", "croci", "fly", "pushup", "push up", "piegament", "dip"]),
            (
                .schiena,
                [
                    "trazion", "pullup", "pull up", "chinup", "chin up", "lat machine", "lat pulldown", "remator", "row", "stacc",
                    "deadlift", "pulley", "dorso", "back", "hyperextension",
                ]
            ),
            (
                .gambe,
                [
                    "squat", "affond", "lunge", "leg press", "pressa", "leg extension", "leg curl", "polpacc", "calf", "hip thrust",
                    "glute", "bulgar", "rdl", "romanian", "step up",
                ]
            ),
            (
                .spalle,
                [
                    "military", "lento", "shoulder", "spall", "alzate", "lateral raise", "deltoid", "arnold", "face pull", "ohp",
                    "overhead press", "handstand", "pike",
                ]
            ),
            (.bicipiti, ["curl", "bicipit", "bicep", "hammer"]),
            (.tricipiti, ["tricipit", "tricep", "french press", "pushdown", "push down", "skull", "estension"]),
            (
                .core,
                [
                    "plank", "crunch", "addom", "abs", "hollow", "situp", "sit up", "russian", "leg raise", "core", "v-up", "v up",
                    "ab wheel", "dead bug",
                ]
            ),
            (
                .cardioFullBody,
                [
                    "corsa", "run", "sprint", "bike", "cyclette", "vogatore", "corda", "jump", "burpee", "cardio", "tapis", "ellittic",
                    "camminat", "mountain climber", "thruster", "kettlebell swing", "swing",
                ]
            ),
        ]

        for (group, keywords) in rules {
            if keywords.contains(where: { norm.contains($0) }) {
                return group
            }
        }

        return isDurationBased ? .cardioFullBody : .cardioFullBody
    }
}
