import Foundation
import Observation

@MainActor
@Observable
final class HistoryStore {
    var runs: [WorkoutRunDetail] = [] {
        didSet {
            revision &+= 1
            rebuildCaches()
        }
    }
    private(set) var revision: UInt = 0
    @ObservationIgnored private var trendTask: Task<Void, Never>?
    @ObservationIgnored private var requestId = UUID()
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
                    subs.contains(where: { WorkoutNoteParser.normalizeName($0.name).contains(query) })
                {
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
                let title =
                    date == .distantPast
                    ? "Data sconosciuta"
                    : Self.monthFormatter.string(from: monthStart).capitalized
                indexByKey[monthStart] = groups.count
                groups.append((key: monthStart, title: title, runs: [run]))
            }
        }

        return groups.map { ($0.title, $0.runs) }
    }

    // MARK: - Caricamento & Sincronizzazione

    func loadLocalFirst(userId: String) async {
        let baseline = revision
        let cached = await WorkoutHistoryRepository.cache.load(userId: userId)
        guard revision == baseline, !Task.isCancelled else { return }
        if runs != cached { runs = cached }
    }

    func loadAndSync(userId: String) async {
        if runs.isEmpty || !NetworkMonitor.shared.isOnline {
            await loadLocalFirst(userId: userId)
        }
        guard NetworkMonitor.shared.isOnline, !Task.isCancelled else { return }

        let token = UUID()
        requestId = token
        let baseline = revision
        isLoading = true
        errorMessage = nil
        defer { if token == requestId { isLoading = false } }

        do {
            let fetched = try await WorkoutHistoryRepository.fetchRuns(userId: userId)
            guard requestId == token, revision == baseline else { return }
            let updated = await WorkoutHistoryRepository.cache.replace(fetched, userId: userId)
            guard requestId == token, revision == baseline else { return }
            if !updated.saved { errorMessage = "Storico aggiornato. Copia offline non riuscita." }
            if updated.runs != runs { runs = updated.runs }
        } catch {
            guard token == requestId, revision == baseline, !Task.isCancelled else { return }
            errorMessage = "Impossibile aggiornare lo storico: \(error.localizedDescription)"
            await loadLocalFirst(userId: userId)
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

    private func rebuildCaches() {
        trendTask?.cancel()
        let snapshot = runs
        trendTask = Task { [weak self] in
            let trends = await Task.detached(priority: .utility) {
                PeriodicReportEngine.buildExerciseTrends(from: snapshot)
            }.value
            guard let self, !Task.isCancelled else { return }
            self.exerciseTrends = trends
            self.trendsByNormalizedName = Dictionary(trends.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }
}
