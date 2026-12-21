import Foundation

extension PeriodicReportEngine {
    private static func setSummary(_ exercise: Exercise, target: Int) -> (total: Int, best: Int) {
        let sets = max(1, exercise.sets)
        let values = validPositiveRecords(exercise.completedSetsRecords.map { Array($0.prefix(sets)) })
            .map { Int($0.rounded()) }
        let missing = sets - values.count
        let fallback = missing > 0 ? max(0, target) : 0
        return (values.reduce(0, +) + missing * fallback, max(values.max() ?? 0, fallback))
    }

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
                let (totalReps, bestSetReps) = setSummary(ex, target: ex.reps)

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
                let maxDur = setSummary(ex, target: ex.durationSeconds).best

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

                let records = ex.completedSetsRecords ?? []
                let normalized = WorkoutNoteParser.normalizeName(name)
                for timed in [false, true] {
                    var count = 0
                    var maxWeight: Double?
                    var best1RM: Double?
                    var volume = 0.0
                    var totalReps = 0
                    var bestReps = 0
                    var maxDuration = 0

                    for (stepIndex, step) in steps.enumerated() where step.type.isDurationBased == timed {
                        count += 1
                        let weight = positiveWeight(step.weightKg ?? ex.weightKg)
                        if let weight { maxWeight = max(maxWeight ?? 0, weight) }
                        let recorded = records.indices.contains(stepIndex) ? records[stepIndex] : nil
                        let actual = recorded.flatMap { WorkoutLimits.validRecord($0) ? Int($0.rounded()) : nil } ?? 0
                        if timed {
                            maxDuration = max(maxDuration, actual > 0 ? actual : max(0, step.durationSeconds))
                        } else {
                            let reps = actual > 0 ? actual : max(0, step.reps)
                            totalReps += reps
                            bestReps = max(bestReps, reps)
                            if let weight {
                                volume += weight * Double(reps)
                                if let candidate = epley1RM(weightKg: weight, reps: reps) {
                                    best1RM = max(best1RM ?? 0, candidate)
                                }
                            }
                        }
                    }

                    guard count > 0 else { continue }
                    entries.append(
                        UnpackedEntry(
                            rawName: name,
                            normalizedName: normalized,
                            exerciseIndex: index,
                            setsCount: count,
                            isDurationBased: timed,
                            maxWeightKg: maxWeight,
                            estimated1RM: best1RM,
                            totalVolumeKg: volume,
                            totalReps: totalReps,
                            bestSingleSetReps: bestReps,
                            maxDurationSeconds: maxDuration
                        ))
                }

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
