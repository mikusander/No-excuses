import Foundation
import Observation

@MainActor
@Observable
final class HistoryStore {
    var runs: [WorkoutRunDetail] = [] {
        didSet {
            rebuildCaches()
        }
    }
    var isLoading: Bool = false
    var errorMessage: String?
    var searchText: String = ""
    var selectedFilterDays: Int? = nil

    private(set) var exerciseTrends: [ExerciseTrendSeries] = []
    private var trendsByNormalizedName: [String: ExerciseTrendSeries] = [:]

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    // MARK: - Proprietà Calcolate

    var filteredRuns: [WorkoutRunDetail] {
        let query = WorkoutNoteParser.normalizeName(searchText)
        let cutoff: Date? = selectedFilterDays.flatMap { days in
            Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: Date()))
        }

        return runs.filter { run in
            if let cutoff, let date = run.executionDate, date < cutoff {
                return false
            }
            guard !query.isEmpty else { return true }

            if WorkoutNoteParser.normalizeName(run.displayName).contains(query) {
                return true
            }

            if run.notes.contains(where: { WorkoutNoteParser.normalizeName($0.testo).contains(query) }) {
                return true
            }

            for ex in run.exercisesSnapshot {
                if WorkoutNoteParser.normalizeName(ex.name).contains(query) {
                    return true
                }
                if let subs = ex.subExercises,
                   subs.contains(where: { WorkoutNoteParser.normalizeName($0.name).contains(query) }) {
                    return true
                }
            }
            return false
        }
    }

    var runsGroupedByMonth: [(title: String, runs: [WorkoutRunDetail])] {
        let calendar = Calendar.current
        var groups: [(key: Date, title: String, runs: [WorkoutRunDetail])] = []
        var indexByKey: [Date: Int] = [:]

        for run in filteredRuns {
            let date = run.executionDate ?? .distantPast
            let comps = calendar.dateComponents([.year, .month], from: date)
            let monthStart = calendar.date(from: comps) ?? .distantPast
            if let existingIdx = indexByKey[monthStart] {
                groups[existingIdx].runs.append(run)
            } else {
                let title = date == .distantPast
                    ? "Data sconosciuta"
                    : Self.monthFormatter.string(from: monthStart).capitalized
                indexByKey[monthStart] = groups.count
                groups.append((key: monthStart, title: title, runs: [run]))
            }
        }

        return groups.map { ($0.title, $0.runs) }
    }

    // MARK: - Caricamento & Sincronizzazione

    func loadLocalFirst(userId: String) {
        let cached = WorkoutHistoryRepository.loadCachedRuns(userId: userId)
        if !cached.isEmpty || runs.isEmpty {
            runs = cached
        }
    }

    func loadAndSync(userId: String) async {
        if runs.isEmpty {
            loadLocalFirst(userId: userId)
        }
        guard NetworkMonitor.shared.isOnline else {
            loadLocalFirst(userId: userId)
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let fetched = try await WorkoutHistoryRepository.fetchAndCacheRuns(userId: userId)
            runs = fetched
        } catch {
            errorMessage = "Impossibile aggiornare lo storico: \(error.localizedDescription)"
            loadLocalFirst(userId: userId)
        }
    }

    // MARK: - Mutazioni

    @discardableResult
    func saveNotes(
        for run: WorkoutRunDetail,
        generalNote: String,
        exerciseNotesByIndex: [Int: String],
        userId: String
    ) async throws -> WorkoutRunDetail {
        let updated = try await WorkoutHistoryRepository.updateWorkoutNotes(
            userId: userId,
            run: run,
            generalNote: generalNote,
            exerciseNotesByIndex: exerciseNotesByIndex
        )
        if let idx = runs.firstIndex(where: { $0.id == run.id }) {
            runs[idx] = updated
        }
        return updated
    }

    func deleteRun(_ run: WorkoutRunDetail, userId: String) async throws {
        try await WorkoutHistoryRepository.deleteWorkoutRun(userId: userId, run: run)
        runs.removeAll { $0.id == run.id }
    }

    // MARK: - Query & Analytics

    func run(withId id: String) -> WorkoutRunDetail? {
        runs.first { $0.id == id }
    }

    func runs(on date: Date, calendar: Calendar = .current) -> [WorkoutRunDetail] {
        runs.filter { run in
            guard let execDate = run.executionDate else { return false }
            return calendar.isDate(execDate, inSameDayAs: date)
        }
    }

    func trendSeries(forExerciseName name: String) -> ExerciseTrendSeries? {
        let key = WorkoutNoteParser.normalizeName(name)
        guard !key.isEmpty else { return nil }
        return trendsByNormalizedName[key]
    }

    func generateReport(period: ReportPeriod) -> PeriodicReportData {
        PeriodicReportEngine.generateReport(from: runs, period: period)
    }

    // MARK: - Helpers

    private func rebuildCaches() {
        let trends = PeriodicReportEngine.buildExerciseTrends(from: runs)
        exerciseTrends = trends
        var dict: [String: ExerciseTrendSeries] = [:]
        dict.reserveCapacity(trends.count)
        for series in trends {
            dict[series.id] = series
        }
        trendsByNormalizedName = dict
    }
}
