import Foundation

/// Motore puro e veloce per il calcolo di metriche, trend esercizi (`Swift Charts`) e report periodici.
enum PeriodicReportEngine {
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

                entries.append(UnpackedEntry(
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

                entries.append(UnpackedEntry(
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
                    entries.append(UnpackedEntry(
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

                for step in steps {
                    let stepW = positiveWeight(step.weightKg ?? ex.weightKg)
                    let r = max(0, step.reps)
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

                entries.append(UnpackedEntry(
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
                    entries.append(UnpackedEntry(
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
                            entries.append(UnpackedEntry(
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
                            entries.append(UnpackedEntry(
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
                    entries.append(UnpackedEntry(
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
                            entries.append(UnpackedEntry(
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
                            entries.append(UnpackedEntry(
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
            (.schiena, ["trazion", "pullup", "pull up", "chinup", "chin up", "lat machine", "lat pulldown", "remator", "row", "stacc", "deadlift", "pulley", "dorso", "back", "hyperextension"]),
            (.gambe, ["squat", "affond", "lunge", "leg press", "pressa", "leg extension", "leg curl", "polpacc", "calf", "hip thrust", "glute", "bulgar", "rdl", "romanian", "step up"]),
            (.spalle, ["military", "lento", "shoulder", "spall", "alzate", "lateral raise", "deltoid", "arnold", "face pull", "ohp", "overhead press", "handstand", "pike"]),
            (.bicipiti, ["curl", "bicipit", "bicep", "hammer"]),
            (.tricipiti, ["tricipit", "tricep", "french press", "pushdown", "push down", "skull", "estension"]),
            (.core, ["plank", "crunch", "addom", "abs", "hollow", "situp", "sit up", "russian", "leg raise", "core", "v-up", "v up", "ab wheel", "dead bug"]),
            (.cardioFullBody, ["corsa", "run", "sprint", "bike", "cyclette", "vogatore", "corda", "jump", "burpee", "cardio", "tapis", "ellittic", "camminat", "mountain climber", "thruster", "kettlebell swing", "swing"])
        ]

        for (group, keywords) in rules {
            if keywords.contains(where: { norm.contains($0) }) {
                return group
            }
        }

        return isDurationBased ? .cardioFullBody : .cardioFullBody
    }

    // MARK: - Trend Esercizi (`Swift Charts`)

    static func buildExerciseTrends(from runs: [WorkoutRunDetail]) -> [ExerciseTrendSeries] {
        struct Accumulator {
            var displayName: String
            var isDurationBasedCount: Int = 0
            var totalOccurrences: Int = 0
            var pointsByRunId: [String: ExerciseTrendPoint] = [:]
        }

        var map: [String: Accumulator] = [:]

        let chronologicalRuns = runs.sorted {
            ($0.executionDate ?? .distantPast) < ($1.executionDate ?? .distantPast)
        }

        for run in chronologicalRuns {
            guard let date = run.executionDate else { continue }
            let parsed = WorkoutNoteParser.parse(notes: run.notes, exercises: run.exercisesSnapshot)
            let entries = unpack(exercises: run.exercisesSnapshot)

            for entry in entries {
                guard !entry.normalizedName.isEmpty else { continue }

                var acc = map[entry.normalizedName] ?? Accumulator(displayName: entry.rawName)
                acc.displayName = entry.rawName
                acc.totalOccurrences += 1
                if entry.isDurationBased {
                    acc.isDurationBasedCount += 1
                }

                let noteText = parsed.exerciseNotesByIndex[entry.exerciseIndex]

                if let existing = acc.pointsByRunId[run.id] {
                    let mergedMaxW: Double?
                    switch (existing.maxWeightKg, entry.maxWeightKg) {
                    case let (a?, b?): mergedMaxW = max(a, b)
                    case let (a?, nil): mergedMaxW = a
                    case let (nil, b?): mergedMaxW = b
                    case (nil, nil): mergedMaxW = nil
                    }

                    let merged1RM: Double?
                    switch (existing.estimated1RM, entry.estimated1RM) {
                    case let (a?, b?): merged1RM = max(a, b)
                    case let (a?, nil): merged1RM = a
                    case let (nil, b?): merged1RM = b
                    case (nil, nil): merged1RM = nil
                    }

                    acc.pointsByRunId[run.id] = ExerciseTrendPoint(
                        id: existing.id,
                        runId: run.id,
                        date: date,
                        workoutName: run.displayName,
                        maxWeightKg: mergedMaxW,
                        estimated1RM: merged1RM,
                        totalVolumeKg: existing.totalVolumeKg + entry.totalVolumeKg,
                        totalReps: existing.totalReps + entry.totalReps,
                        bestSingleSetReps: max(existing.bestSingleSetReps, entry.bestSingleSetReps),
                        maxDurationSeconds: max(existing.maxDurationSeconds, entry.maxDurationSeconds),
                        setsCount: existing.setsCount + entry.setsCount,
                        note: existing.note ?? noteText
                    )
                } else {
                    acc.pointsByRunId[run.id] = ExerciseTrendPoint(
                        id: "\(entry.normalizedName)-\(run.id)",
                        runId: run.id,
                        date: date,
                        workoutName: run.displayName,
                        maxWeightKg: entry.maxWeightKg,
                        estimated1RM: entry.estimated1RM,
                        totalVolumeKg: entry.totalVolumeKg,
                        totalReps: entry.totalReps,
                        bestSingleSetReps: entry.bestSingleSetReps,
                        maxDurationSeconds: entry.maxDurationSeconds,
                        setsCount: entry.setsCount,
                        note: noteText
                    )
                }

                map[entry.normalizedName] = acc
            }
        }

        let seriesList: [ExerciseTrendSeries] = map.compactMap { key, acc in
            let sortedPoints = acc.pointsByRunId.values.sorted { $0.date < $1.date }
            guard let lastPoint = sortedPoints.last else { return nil }

            let isDuration = acc.isDurationBasedCount > (acc.totalOccurrences / 2)
            let prWeight = sortedPoints.compactMap(\.maxWeightKg).max()
            let pr1RM = sortedPoints.compactMap(\.estimated1RM).max()
            let prVolume = sortedPoints.map(\.totalVolumeKg).max() ?? 0
            let prReps = sortedPoints.map(\.totalReps).max() ?? 0
            let prDuration = sortedPoints.map(\.maxDurationSeconds).max() ?? 0
            let hasWeight = (prWeight ?? 0) > 0

            let primaryMetric: ExerciseTrendMetric = isDuration ? .duration : (hasWeight ? .weight : .reps)
            let delta = computeDeltaPercent(points: sortedPoints, metric: primaryMetric)

            return ExerciseTrendSeries(
                id: key,
                displayName: acc.displayName,
                isDurationBased: isDuration,
                hasWeightData: hasWeight,
                points: sortedPoints,
                prWeightKg: prWeight,
                pr1RM: pr1RM,
                prVolumeKg: prVolume,
                prReps: prReps,
                prDurationSeconds: prDuration,
                sessionCount: sortedPoints.count,
                lastSessionDate: lastPoint.date,
                deltaPercent: delta
            )
        }

        return seriesList.sorted { lhs, rhs in
            if lhs.sessionCount != rhs.sessionCount {
                return lhs.sessionCount > rhs.sessionCount
            }
            return lhs.lastSessionDate > rhs.lastSessionDate
        }
    }

    // MARK: - Report Periodico

    static func generateReport(
        from runs: [WorkoutRunDetail],
        period: ReportPeriod,
        referenceDate: Date = Date()
    ) -> PeriodicReportData {
        let cal = italianCalendar()
        let endOfToday = cal.date(bySettingHour: 23, minute: 59, second: 59, of: referenceDate) ?? referenceDate

        let currentStart: Date?
        let previousRange: (start: Date, end: Date)?

        switch period {
        case .days7, .days30, .days90:
            let d = period.days ?? 30
            let startDay = cal.startOfDay(for: cal.date(byAdding: .day, value: -(d - 1), to: referenceDate) ?? referenceDate)
            currentStart = startDay
            let prevEnd = cal.date(byAdding: .second, value: -1, to: startDay) ?? startDay
            let prevStart = cal.startOfDay(for: cal.date(byAdding: .day, value: -d, to: startDay) ?? startDay)
            previousRange = (prevStart, prevEnd)

        case .yearToDate:
            let year = cal.component(.year, from: referenceDate)
            let startOfYear = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? referenceDate
            currentStart = startOfYear
            if let prevStart = cal.date(byAdding: .year, value: -1, to: startOfYear),
               let prevEnd = cal.date(byAdding: .year, value: -1, to: endOfToday) {
                previousRange = (prevStart, prevEnd)
            } else {
                previousRange = nil
            }

        case .allTime:
            currentStart = nil
            previousRange = nil
        }

        let datedRuns = runs.compactMap { run -> (run: WorkoutRunDetail, date: Date)? in
            guard let d = run.executionDate else { return nil }
            return (run, d)
        }

        let currentRuns: [(run: WorkoutRunDetail, date: Date)] = datedRuns.filter { item in
            guard let start = currentStart else { return true }
            return item.date >= start && item.date <= endOfToday
        }

        let previousRuns: [(run: WorkoutRunDetail, date: Date)] = {
            guard let prev = previousRange else { return [] }
            return datedRuns.filter { $0.date >= prev.start && $0.date <= prev.end }
        }()

        let olderRunsForPR: [(run: WorkoutRunDetail, date: Date)] = {
            guard let start = currentStart else { return [] }
            return datedRuns.filter { $0.date < start }
        }()

        // KPI correnti
        let sessionsCount = currentRuns.count
        let totalDuration = currentRuns.reduce(0) { $0 + max(0, $1.run.durataTotaleSecondi ?? 0) }
        let averageDuration = sessionsCount > 0 ? totalDuration / sessionsCount : 0

        var totalSets = 0
        var totalVolume: Double = 0
        var weekdayCounts = Array(repeating: 0, count: 7) // 0=Lun ... 6=Dom
        var muscleSets: [MuscleGroup: Int] = [:]
        var exerciseAgg: [String: (name: String, sessions: Set<String>, totalSets: Int, bestWeight: Double?)] = [:]
        var activeDayKeys = Set<String>()

        for item in currentRuns {
            let dayKey = SupabaseDateParser.localDayKey(from: item.date, calendar: cal)
            activeDayKeys.insert(dayKey)

            let weekdayIndex = (cal.component(.weekday, from: item.date) + 5) % 7 // Lun=0 ... Dom=6
            if weekdayCounts.indices.contains(weekdayIndex) {
                weekdayCounts[weekdayIndex] += 1
            }

            let entries = unpack(exercises: item.run.exercisesSnapshot)
            for entry in entries {
                totalSets += entry.setsCount
                totalVolume += entry.totalVolumeKg

                let group = classifyMuscleGroup(exerciseName: entry.rawName, isDurationBased: entry.isDurationBased)
                muscleSets[group, default: 0] += entry.setsCount

                guard !entry.normalizedName.isEmpty else { continue }
                var exStat = exerciseAgg[entry.normalizedName] ?? (name: entry.rawName, sessions: [], totalSets: 0, bestWeight: nil)
                exStat.name = entry.rawName
                exStat.sessions.insert(item.run.id)
                exStat.totalSets += entry.setsCount
                if let w = entry.maxWeightKg, w > 0 {
                    exStat.bestWeight = max(exStat.bestWeight ?? 0, w)
                }
                exerciseAgg[entry.normalizedName] = exStat
            }
        }

        // KPI precedenti per delta
        let sessionsDelta: Int?
        let durationDeltaPercent: Double?
        let setsDeltaPercent: Double?
        let volumeDeltaPercent: Double?

        if previousRange != nil {
            let prevSessions = previousRuns.count
            let prevDuration = previousRuns.reduce(0) { $0 + max(0, $1.run.durataTotaleSecondi ?? 0) }
            var prevSets = 0
            var prevVolume: Double = 0
            for item in previousRuns {
                let est = estimateSetsAndVolume(for: item.run.exercisesSnapshot)
                prevSets += est.sets
                prevVolume += est.volumeKg
            }
            sessionsDelta = sessionsCount - prevSessions
            durationDeltaPercent = percentChange(current: Double(totalDuration), previous: Double(prevDuration))
            setsDeltaPercent = percentChange(current: Double(totalSets), previous: Double(prevSets))
            volumeDeltaPercent = percentChange(current: totalVolume, previous: prevVolume)
        } else {
            sessionsDelta = nil
            durationDeltaPercent = nil
            setsDeltaPercent = nil
            volumeDeltaPercent = nil
        }

        // Streak massima nel periodo
        let bestStreak = computeBestStreak(activeDayKeys: activeDayKeys, calendar: cal)

        // Distribuzione giorni settimana
        let weekdayLabels = ["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"]
        let weekdayStats = weekdayLabels.enumerated().map { idx, label in
            WeekdayStat(id: idx, label: label, count: weekdayCounts[idx])
        }

        // Distribuzione gruppi muscolari
        let totalMuscleSets = max(1, muscleSets.values.reduce(0, +))
        let muscleStats = muscleSets
            .map { group, sets in
                MuscleGroupStat(
                    id: group,
                    sets: sets,
                    sharePercent: (Double(sets) / Double(totalMuscleSets)) * 100.0
                )
            }
            .sorted { $0.sets > $1.sets }

        // Top 5 esercizi
        let topExercises = exerciseAgg
            .map { key, val in
                TopExerciseStat(
                    id: key,
                    name: val.name,
                    sessions: val.sessions.count,
                    totalSets: val.totalSets,
                    bestWeightKg: val.bestWeight
                )
            }
            .sorted {
                if $0.sessions != $1.sessions { return $0.sessions > $1.sessions }
                return $0.totalSets > $1.totalSets
            }
            .prefix(5)
            .map { $0 }

        // PR raggiunti nel periodo rispetto allo storico precedente
        let personalRecords = computePeriodPRs(
            currentRuns: currentRuns,
            olderRuns: olderRunsForPR,
            isAllTime: period == .allTime
        )

        // Intervallo date leggibile
        let dateRangeLabel = buildDateRangeLabel(
            period: period,
            start: currentStart ?? datedRuns.map(\.date).min(),
            end: endOfToday
        )

        // Insight automatici in italiano
        var insights: [String] = []
        if sessionsCount == 0 {
            insights.append("Nessun allenamento registrato in questo periodo. Riprendi quando sei pronto!")
        } else {
            if let bestWeekday = weekdayStats.max(by: { $0.count < $1.count }), bestWeekday.count > 0 {
                let fullDayName = fullItalianWeekday(bestWeekday.id)
                insights.append("Il tuo giorno preferito è \(fullDayName) (\(bestWeekday.count) \(bestWeekday.count == 1 ? "sessione" : "sessioni")).")
            }
            if let topMuscle = muscleStats.first {
                insights.append("Focus principale: \(topMuscle.id.displayName) (\(Int(topMuscle.sharePercent.rounded()))% delle serie totali).")
            }
            if let volDelta = volumeDeltaPercent, totalVolume > 0 {
                let sign = volDelta >= 0 ? "+" : ""
                insights.append("Volume stimato \(sign)\(Int(volDelta.rounded()))% rispetto al periodo precedente.")
            } else if averageDuration > 0 {
                insights.append("Durata media per allenamento: \(formatDurationCompact(averageDuration)).")
            }
            if !personalRecords.isEmpty {
                insights.append("Hai stabilito \(personalRecords.count) \(personalRecords.count == 1 ? "record personale" : "record personali") nel periodo!")
            }
        }

        // Riepilogo testuale condivisibile
        let shareLines: [String] = [
            "No-Excuses — Report \(period.displayName) (\(dateRangeLabel))",
            "• Sessioni: \(sessionsCount)",
            "• Durata totale: \(formatDurationCompact(totalDuration)) (media \(formatDurationCompact(averageDuration)))",
            "• Serie totali: \(totalSets)",
            "• Volume stimato: \(formatVolumeKg(totalVolume))",
            "• Giorni attivi: \(activeDayKeys.count) (streak max: \(bestStreak)g)",
            personalRecords.isEmpty ? nil : "• Record nel periodo: \(personalRecords.count)"
        ].compactMap { $0 }

        return PeriodicReportData(
            period: period,
            dateRangeLabel: dateRangeLabel,
            sessionsCount: sessionsCount,
            sessionsDelta: sessionsDelta,
            totalDurationSeconds: totalDuration,
            durationDeltaPercent: durationDeltaPercent,
            averageDurationSeconds: averageDuration,
            totalSets: totalSets,
            setsDeltaPercent: setsDeltaPercent,
            totalVolumeKg: totalVolume,
            volumeDeltaPercent: volumeDeltaPercent,
            activeDaysCount: activeDayKeys.count,
            bestStreakInPeriod: bestStreak,
            weekdayDistribution: weekdayStats,
            muscleBreakdown: muscleStats,
            topExercises: topExercises,
            personalRecords: personalRecords,
            insights: insights,
            shareableSummary: shareLines.joined(separator: "\n")
        )
    }

    // MARK: - Helper Interni

    static func formatVolumeKg(_ volume: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        let formatted = formatter.string(from: NSNumber(value: volume.rounded())) ?? "\(Int(volume.rounded()))"
        return "\(formatted) kg"
    }

    private static func computePeriodPRs(
        currentRuns: [(run: WorkoutRunDetail, date: Date)],
        olderRuns: [(run: WorkoutRunDetail, date: Date)],
        isAllTime: Bool
    ) -> [PeriodPRItem] {
        var baselineWeight: [String: Double] = [:]
        var baselineDuration: [String: Int] = [:]
        var baselineReps: [String: Int] = [:]

        for item in olderRuns {
            for entry in unpack(exercises: item.run.exercisesSnapshot) {
                guard !entry.normalizedName.isEmpty else { continue }
                if let w = entry.maxWeightKg, w > 0 {
                    baselineWeight[entry.normalizedName] = max(baselineWeight[entry.normalizedName] ?? 0, w)
                }
                if entry.isDurationBased, entry.maxDurationSeconds > 0 {
                    baselineDuration[entry.normalizedName] = max(baselineDuration[entry.normalizedName] ?? 0, entry.maxDurationSeconds)
                } else if entry.bestSingleSetReps > 0 {
                    baselineReps[entry.normalizedName] = max(baselineReps[entry.normalizedName] ?? 0, entry.bestSingleSetReps)
                }
            }
        }

        var bestInPeriod: [String: PeriodPRItem] = [:]
        let sortedCurrent = currentRuns.sorted { $0.date < $1.date }

        for item in sortedCurrent {
            for entry in unpack(exercises: item.run.exercisesSnapshot) {
                guard !entry.normalizedName.isEmpty else { continue }
                if let w = entry.maxWeightKg, w > 0 {
                    let prev = baselineWeight[entry.normalizedName] ?? 0
                    if w > prev && (!isAllTime || prev == 0) {
                        baselineWeight[entry.normalizedName] = w
                        if !isAllTime {
                            bestInPeriod[entry.normalizedName] = PeriodPRItem(
                                id: "\(entry.normalizedName)-w",
                                exerciseName: entry.rawName,
                                label: formatWeight(w),
                                date: item.date
                            )
                        } else if bestInPeriod[entry.normalizedName] == nil || w > prev {
                            bestInPeriod[entry.normalizedName] = PeriodPRItem(
                                id: "\(entry.normalizedName)-w",
                                exerciseName: entry.rawName,
                                label: formatWeight(w),
                                date: item.date
                            )
                        }
                    }
                } else if entry.isDurationBased, entry.maxDurationSeconds > 0 {
                    let prev = baselineDuration[entry.normalizedName] ?? 0
                    if entry.maxDurationSeconds > prev && !isAllTime {
                        baselineDuration[entry.normalizedName] = entry.maxDurationSeconds
                        bestInPeriod[entry.normalizedName] = PeriodPRItem(
                            id: "\(entry.normalizedName)-d",
                            exerciseName: entry.rawName,
                            label: formatDuration(entry.maxDurationSeconds),
                            date: item.date
                        )
                    }
                } else if !isAllTime, entry.bestSingleSetReps > 0 {
                    let prev = baselineReps[entry.normalizedName] ?? 0
                    if entry.bestSingleSetReps > prev && prev > 0 {
                        baselineReps[entry.normalizedName] = entry.bestSingleSetReps
                        bestInPeriod[entry.normalizedName] = PeriodPRItem(
                            id: "\(entry.normalizedName)-r",
                            exerciseName: entry.rawName,
                            label: "\(entry.bestSingleSetReps) reps",
                            date: item.date
                        )
                    }
                }
            }
        }

        return bestInPeriod.values
            .sorted { $0.date > $1.date }
            .prefix(8)
            .map { $0 }
    }

    private static func computeDeltaPercent(points: [ExerciseTrendPoint], metric: ExerciseTrendMetric) -> Double? {
        let values = points.compactMap { $0.value(for: metric) }.filter { $0 > 0 }
        guard values.count >= 2, let first = values.first, let last = values.last else {
            return nil
        }
        return percentChange(current: last, previous: first)
    }

    private static func percentChange(current: Double, previous: Double) -> Double? {
        guard previous > 0 else { return nil }
        return ((current - previous) / previous) * 100.0
    }

    private static func computeBestStreak(activeDayKeys: Set<String>, calendar: Calendar) -> Int {
        guard !activeDayKeys.isEmpty else { return 0 }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        let sortedDates = activeDayKeys.compactMap { formatter.date(from: $0) }.sorted()
        guard !sortedDates.isEmpty else { return 0 }

        var best = 1
        var current = 1
        for idx in 1..<sortedDates.count {
            let prev = sortedDates[idx - 1]
            let curr = sortedDates[idx]
            let diff = calendar.dateComponents([.day], from: prev, to: curr).day ?? 0
            if diff == 1 {
                current += 1
                best = max(best, current)
            } else if diff > 1 {
                current = 1
            }
        }
        return best
    }

    private static func epley1RM(weightKg: Double?, reps: Int) -> Double? {
        guard let w = weightKg, w.isFinite, w > 0, reps > 0 else { return nil }
        if reps == 1 { return w }
        return w * (1.0 + Double(reps) / 30.0)
    }

    private static func positiveWeight(_ weight: Double?) -> Double? {
        guard let w = weight, w.isFinite, w > 0 else { return nil }
        return w
    }

    private static func validPositiveRecords(_ records: [Double?]?) -> [Double] {
        (records ?? []).compactMap { val in
            guard let v = val, v.isFinite, v > 0 else { return nil }
            return v
        }
    }

    private static func sanitizedName(_ raw: String, fallbackIndex: Int) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Esercizio \(fallbackIndex + 1)" : trimmed
    }

    private static func italianCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2
        return cal
    }

    private static func fullItalianWeekday(_ idx: Int) -> String {
        let names = ["Lunedì", "Martedì", "Mercoledì", "Giovedì", "Venerdì", "Sabato", "Domenica"]
        guard names.indices.contains(idx) else { return "—" }
        return names[idx]
    }

    private static func buildDateRangeLabel(period: ReportPeriod, start: Date?, end: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "d MMM"

        guard let start else {
            return period.displayName
        }

        let startYear = Calendar.current.component(.year, from: start)
        let endYear = Calendar.current.component(.year, from: end)
        if startYear != endYear {
            formatter.dateFormat = "d MMM yyyy"
        }
        return "\(formatter.string(from: start)) – \(formatter.string(from: end))"
    }
}
