import Foundation

/// Motore puro e veloce per il calcolo di metriche, trend esercizi (`Swift Charts`) e report periodici.
enum PeriodicReportEngine {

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
                    case (let a?, let b?): mergedMaxW = max(a, b)
                    case (let a?, nil): mergedMaxW = a
                    case (nil, let b?): mergedMaxW = b
                    case (nil, nil): mergedMaxW = nil
                    }

                    let merged1RM: Double?
                    switch (existing.estimated1RM, entry.estimated1RM) {
                    case (let a?, let b?): merged1RM = max(a, b)
                    case (let a?, nil): merged1RM = a
                    case (nil, let b?): merged1RM = b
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
                let prevEnd = cal.date(byAdding: .year, value: -1, to: endOfToday)
            {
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

        let dateRangeLabel = buildDateRangeLabel(
            period: period,
            start: currentStart ?? datedRuns.map(\.date).min(),
            end: endOfToday
        )

        return buildReport(
            datedRuns: datedRuns,
            period: period,
            currentStart: currentStart,
            currentEnd: endOfToday,
            previousRange: previousRange,
            dateRangeLabel: dateRangeLabel,
            summaryPeriodTitle: period.displayName,
            isAllTime: period == .allTime,
            calendar: cal
        )
    }

    static func generateMonthReport(
        from runs: [WorkoutRunDetail],
        month: Date
    ) -> PeriodicReportData {
        let cal = italianCalendar()
        let interval = cal.dateInterval(of: .month, for: month)
        let start = interval?.start ?? cal.startOfDay(for: month)
        let end = (interval?.end ?? start).addingTimeInterval(-1)

        let previousRange: (start: Date, end: Date)?
        if let prevMonthDate = cal.date(byAdding: .month, value: -1, to: start),
            let prevInterval = cal.dateInterval(of: .month, for: prevMonthDate)
        {
            previousRange = (prevInterval.start, prevInterval.end.addingTimeInterval(-1))
        } else {
            previousRange = nil
        }

        let datedRuns = runs.compactMap { run -> (run: WorkoutRunDetail, date: Date)? in
            guard let d = run.executionDate else { return nil }
            return (run, d)
        }

        let monthTitle = month.formatted(
            .dateTime.month(.wide).year().locale(Locale(identifier: "it_IT"))
        ).capitalized

        return buildReport(
            datedRuns: datedRuns,
            period: .days30,
            currentStart: start,
            currentEnd: end,
            previousRange: previousRange,
            dateRangeLabel: monthTitle,
            summaryPeriodTitle: monthTitle,
            isAllTime: false,
            calendar: cal
        )
    }

    private static func buildReport(
        datedRuns: [(run: WorkoutRunDetail, date: Date)],
        period: ReportPeriod,
        currentStart: Date?,
        currentEnd: Date,
        previousRange: (start: Date, end: Date)?,
        dateRangeLabel: String,
        summaryPeriodTitle: String,
        isAllTime: Bool,
        calendar cal: Calendar
    ) -> PeriodicReportData {
        let currentRuns: [(run: WorkoutRunDetail, date: Date)] = datedRuns.filter { item in
            guard let start = currentStart else { return item.date <= currentEnd }
            return item.date >= start && item.date <= currentEnd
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
        var weekdayCounts = Array(repeating: 0, count: 7)  // 0=Lun ... 6=Dom
        var muscleSets: [MuscleGroup: Int] = [:]
        var muscleExercises: [MuscleGroup: [String: (name: String, sets: Int)]] = [:]
        var exerciseAgg: [String: (name: String, sessions: Set<String>, totalSets: Int, bestWeight: Double?)] = [:]
        var activeDayKeys = Set<String>()

        for item in currentRuns {
            let dayKey = SupabaseDateParser.localDayKey(from: item.date, calendar: cal)
            activeDayKeys.insert(dayKey)

            let weekdayIndex = (cal.component(.weekday, from: item.date) + 5) % 7  // Lun=0 ... Dom=6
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
                var groupExMap = muscleExercises[group] ?? [:]
                var groupEx = groupExMap[entry.normalizedName] ?? (name: entry.rawName, sets: 0)
                groupEx.name = entry.rawName
                groupEx.sets += entry.setsCount
                groupExMap[entry.normalizedName] = groupEx
                muscleExercises[group] = groupExMap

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

        // Streak massima nel periodo (mantenuta per compatibilità modello)
        let bestStreak = computeBestStreak(activeDayKeys: activeDayKeys, calendar: cal)

        // Media settimanale sessioni nel periodo
        let spanDays: Double
        if let start = currentStart {
            spanDays = max(1.0, (currentEnd.timeIntervalSince(start) + 1.0) / 86_400.0)
        } else if let earliest = currentRuns.map(\.date).min() {
            spanDays = max(7.0, (currentEnd.timeIntervalSince(earliest) + 1.0) / 86_400.0)
        } else {
            spanDays = 7.0
        }
        let weeks = max(1.0, spanDays / 7.0)
        let weeklyAverageSessions = sessionsCount > 0 ? Double(sessionsCount) / weeks : 0.0

        // Distribuzione giorni settimana
        let weekdayLabels = ["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"]
        let weekdayStats = weekdayLabels.enumerated().map { idx, label in
            WeekdayStat(id: idx, label: label, count: weekdayCounts[idx])
        }

        // Distribuzione gruppi muscolari
        let totalMuscleSets = max(1, muscleSets.values.reduce(0, +))
        let muscleStats =
            muscleSets
            .map { group, sets in
                let drilldown = (muscleExercises[group] ?? [:])
                    .map { key, val in
                        MuscleExerciseItem(id: key, name: val.name, sets: val.sets)
                    }
                    .sorted {
                        if $0.sets != $1.sets { return $0.sets > $1.sets }
                        return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                    }
                return MuscleGroupStat(
                    id: group,
                    sets: sets,
                    sharePercent: (Double(sets) / Double(totalMuscleSets)) * 100.0,
                    exercises: drilldown
                )
            }
            .sorted { $0.sets > $1.sets }

        // Top 5 esercizi
        let topExercises =
            exerciseAgg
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
            isAllTime: isAllTime
        )

        // Insight automatici in italiano
        var insights: [String] = []
        if sessionsCount == 0 {
            insights.append("Nessun allenamento registrato in questo periodo. Riprendi quando sei pronto!")
        } else {
            if let bestWeekday = weekdayStats.max(by: { $0.count < $1.count }), bestWeekday.count > 0 {
                let fullDayName = fullItalianWeekday(bestWeekday.id)
                insights.append(
                    "Il tuo giorno preferito è \(fullDayName) (\(bestWeekday.count) \(bestWeekday.count == 1 ? "sessione" : "sessioni")).")
            }
            if let topMuscle = muscleStats.first {
                insights.append(
                    "Focus principale: \(topMuscle.id.displayName) (\(Int(topMuscle.sharePercent.rounded()))% delle serie totali).")
            }
            if let volDelta = volumeDeltaPercent, totalVolume > 0 {
                let sign = volDelta >= 0 ? "+" : ""
                insights.append("Volume stimato \(sign)\(Int(volDelta.rounded()))% rispetto al periodo precedente.")
            } else if averageDuration > 0 {
                insights.append("Durata media per allenamento: \(formatDurationCompact(averageDuration)).")
            }
            if !personalRecords.isEmpty {
                insights.append(
                    "Hai stabilito \(personalRecords.count) \(personalRecords.count == 1 ? "record personale" : "record personali") nel periodo!"
                )
            }
        }

        // Riepilogo testuale condivisibile
        let shareLines: [String] = [
            "No-Excuses — Report \(summaryPeriodTitle) (\(dateRangeLabel))",
            "• Sessioni: \(sessionsCount)",
            "• Durata totale: \(formatDurationCompact(totalDuration)) (media \(formatDurationCompact(averageDuration)))",
            "• Serie totali: \(totalSets)",
            "• Volume stimato: \(formatVolumeKg(totalVolume))",
            "• Media settimanale: \(formatWeeklyAverage(weeklyAverageSessions)) / sett. (\(activeDayKeys.count) giorni attivi)",
            personalRecords.isEmpty ? nil : "• Record nel periodo: \(personalRecords.count)",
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
            weeklyAverageSessions: weeklyAverageSessions,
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
        guard volume.isFinite else { return "—" }
        let formatted = volume.formatted(.number.locale(Locale(identifier: "it_IT")).precision(.fractionLength(0)))
        return "\(formatted) kg"
    }

    static func formatWeeklyAverage(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        return value.formatted(
            .number
                .locale(Locale(identifier: "it_IT"))
                .precision(.fractionLength(1))
        )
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
        let change = ((current - previous) / previous) * 100.0
        guard change.isFinite, abs(change) < Double(Int.max) else { return nil }
        return change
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

    static func epley1RM(weightKg: Double?, reps: Int) -> Double? {
        guard let w = weightKg, w.isFinite, w > 0, reps > 0 else { return nil }
        if reps == 1 { return w }
        return w * (1.0 + Double(reps) / 30.0)
    }

    static func positiveWeight(_ weight: Double?) -> Double? {
        guard let w = weight, w.isFinite, w > 0 else { return nil }
        return w
    }

    static func validPositiveRecords(_ records: [Double?]?) -> [Double] {
        (records ?? []).compactMap { val in
            guard let v = val, WorkoutLimits.validRecord(v) else { return nil }
            return v
        }
    }

    static func sanitizedName(_ raw: String, fallbackIndex: Int) -> String {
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
