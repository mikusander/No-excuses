import Foundation
import Observation
import WidgetKit

struct WeeklyDayStatus: Identifiable, Equatable, Sendable {
    let id: Int  // 0 = Lun ... 6 = Dom
    let label: String
    let isCompleted: Bool
    let isToday: Bool
    let isFuture: Bool
}

@MainActor
@Observable
final class HomeStore {
    var streakDays: Int = 0
    var activeDateKeys: Set<String> = []
    var recentRuns: [WorkoutRunSummary] = []
    var recommendedScheda: Scheda?
    var recommendedReason: String = "Pronto per iniziare"
    var recommendedFolderName: String? = nil
    var recommendedSequenceLabel: String? = nil
    var recommendedIsNextInSequence: Bool = false
    var recommendedLastDateLabel: String? = nil
    var activeCheckpoint: ActiveWorkoutCheckpointMeta?
    private static var currentAccount: String?
    private var owner: String?

    static func changeAccount(to userId: String?) {
        currentAccount = userId
        AppGroupStore.delete(fileName: SharedWidgetSnapshot.fileName)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func updateDashboard(userId: String, history: [WorkoutRunDetail], schede: [Scheda], folderState: FolderLocalState) {
        owner = userId
        activeCheckpoint = WorkoutCheckpointStore.loadMeta(userId: userId)
        // Mantiene la regola dei 15 secondi della Home, includendo le sessioni offline.
        let summaries = history.compactMap { run -> WorkoutRunSummary? in
            if let duration = run.durataTotaleSecondi, duration < 15 { return nil }
            return WorkoutRunSummary(
                id: run.id, idWorkout: run.idWorkout, idScheda: run.idScheda,
                workoutNameSnapshot: run.workoutNameSnapshot, dataEsecuzione: run.dataEsecuzione,
                durataTotaleSecondi: run.durataTotaleSecondi, schedaNome: run.schedaNome, notesCount: run.notes.count
            )
        }
        applyRuns(summaries, schede: schede, folderState: folderState)
    }

    func updateRecommendations(schede: [Scheda], folderState: FolderLocalState) {
        resolveRecommendedScheda(runs: recentRuns, schede: schede, folderState: folderState)
        pushWidgetSnapshot()
    }

    func refreshWidgetSnapshot() {
        pushWidgetSnapshot()
    }

    var weeklyDaysStatus: [WeeklyDayStatus] {
        let calendar = Self.italianCalendar
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        // Lunedì = 0 ... Domenica = 6
        let offsetFromMonday = (weekday + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -offsetFromMonday, to: today) else {
            return []
        }

        let labels = ["L", "M", "M", "G", "V", "S", "D"]
        return (0..<7).compactMap { index in
            guard let day = calendar.date(byAdding: .day, value: index, to: monday) else { return nil }
            let key = SupabaseDateParser.localDayKey(from: day, calendar: calendar)
            let isToday = calendar.isDate(day, inSameDayAs: today)
            let isFuture = day > today
            return WeeklyDayStatus(
                id: index,
                label: labels[index],
                isCompleted: activeDateKeys.contains(key),
                isToday: isToday,
                isFuture: isFuture
            )
        }
    }

    var weeklyActiveDaysCount: Int {
        weeklyDaysStatus.filter(\.isCompleted).count
    }

    var weeklyDurationSeconds: Int {
        let calendar = Self.italianCalendar
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let offsetFromMonday = (weekday + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -offsetFromMonday, to: today),
            let nextMonday = calendar.date(byAdding: .day, value: 7, to: monday)
        else {
            return 0
        }
        return recentRuns.reduce(0) { sum, run in
            guard let date = run.executionDate, date >= monday, date < nextMonday else { return sum }
            return sum + max(0, run.durataTotaleSecondi ?? 0)
        }
    }

    var currentMonthSessionsCount: Int {
        let calendar = Self.italianCalendar
        let now = Date()
        return recentRuns.reduce(0) { sum, run in
            guard let date = run.executionDate, calendar.isDate(date, equalTo: now, toGranularity: .month) else {
                return sum
            }
            return sum + 1
        }
    }

    var currentMonthDurationSeconds: Int {
        let calendar = Self.italianCalendar
        let now = Date()
        return recentRuns.reduce(0) { sum, run in
            guard let date = run.executionDate, calendar.isDate(date, equalTo: now, toGranularity: .month) else {
                return sum
            }
            return sum + max(0, run.durataTotaleSecondi ?? 0)
        }
    }

    private func applyRuns(_ runs: [WorkoutRunSummary], schede: [Scheda], folderState: FolderLocalState) {
        self.recentRuns = runs
        let calendar = Self.italianCalendar
        let dateKeys = Set(
            runs.compactMap { $0.executionDate }.map {
                SupabaseDateParser.localDayKey(from: $0, calendar: calendar)
            })
        self.activeDateKeys = dateKeys
        self.streakDays = calculateStreak(activeDates: dateKeys, calendar: calendar)
        resolveRecommendedScheda(runs: runs, schede: schede, folderState: folderState)
        pushWidgetSnapshot()
    }

    private func calculateStreak(activeDates: Set<String>, calendar: Calendar) -> Int {
        guard !activeDates.isEmpty else { return 0 }
        var streak = 0
        var checkDate = calendar.startOfDay(for: Date())
        let maxSteps = min(3650, activeDates.count + 2)

        for i in 0..<maxSteps {
            let key = SupabaseDateParser.localDayKey(from: checkDate, calendar: calendar)
            if activeDates.contains(key) {
                streak += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
                checkDate = prev
            } else if i == 0 {
                // Se oggi non ci si è ancora allenati, controlla la serie da ieri
                guard let prev = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
                checkDate = prev
            } else {
                break
            }
        }
        return streak
    }

    private func resolveRecommendedScheda(
        runs: [WorkoutRunSummary],
        schede: [Scheda],
        folderState: FolderLocalState
    ) {
        recommendedFolderName = nil
        recommendedSequenceLabel = nil
        recommendedIsNextInSequence = false
        recommendedLastDateLabel = nil

        guard !schede.isEmpty else {
            recommendedScheda = nil
            recommendedReason = "Crea la tua prima scheda"
            return
        }

        if let lastRun = runs.first(where: { $0.idScheda != nil }),
            let lastSchedaId = lastRun.idScheda
        {
            if let lastDate = lastRun.executionDate {
                recommendedLastDateLabel = "Ultima: " + lastDate.formatted(
                    .dateTime.day().month(.abbreviated).locale(Locale(identifier: "it_IT"))
                )
            }

            if let folderId = FolderRepository.folderForScheda(schedaId: lastSchedaId, state: folderState),
                let nextScheda = FolderRepository.nextSchedaInFolder(
                    folderId: folderId,
                    after: lastSchedaId,
                    schede: schede,
                    state: folderState
                )
            {
                let folderName = folderState.folders.first(where: { $0.id == folderId })?.name ?? "Cartella"
                let ordered = FolderRepository.orderedSchede(folderId: folderId, schede: schede, state: folderState)
                let nextPos = (ordered.firstIndex(where: { $0.idScheda == nextScheda.idScheda }) ?? 0) + 1
                let isNext = nextScheda.idScheda != lastSchedaId

                recommendedScheda = nextScheda
                recommendedFolderName = folderName
                recommendedIsNextInSequence = isNext
                if isNext {
                    recommendedSequenceLabel = "Scheda \(nextPos) di \(ordered.count) · Prossima nella cartella"
                    recommendedReason = recommendedSequenceLabel ?? "Prossima nella cartella"
                } else {
                    recommendedSequenceLabel = "Scheda \(nextPos) di \(ordered.count) · Ultima eseguita"
                    recommendedReason = "Ultima scheda eseguita"
                }
                return
            }

            if let matching = schede.first(where: { $0.idScheda == lastSchedaId }) {
                recommendedScheda = matching
                recommendedReason = "Ultima scheda eseguita"
                return
            }
        }

        recommendedScheda = schede.first
        recommendedReason = "Scheda suggerita"
    }

    private func pushWidgetSnapshot() {
        guard let owner, owner == Self.currentAccount else { return }
        let weekly = weeklyDaysStatus.map(\.isCompleted)
        let snapshot = SharedWidgetSnapshot(
            streakDays: streakDays,
            weeklyCompletedDays: weekly.count == 7 ? weekly : Array(repeating: false, count: 7),
            weeklyGoalDays: AppPreferences.shared.weeklyGoalDays,
            recommendedSchedaId: recommendedScheda?.idScheda,
            recommendedSchedaName: recommendedScheda?.nome,
            updatedAt: Date()
        )
        if let old = AppGroupStore.load(SharedWidgetSnapshot.self, fileName: SharedWidgetSnapshot.fileName),
            old.streakDays == snapshot.streakDays,
            old.weeklyCompletedDays == snapshot.weeklyCompletedDays,
            old.weeklyGoalDays == snapshot.weeklyGoalDays,
            old.recommendedSchedaId == snapshot.recommendedSchedaId,
            old.recommendedSchedaName == snapshot.recommendedSchedaName,
            Calendar.current.isDateInToday(old.updatedAt)
        {
            return
        }
        guard AppGroupStore.save(snapshot, fileName: SharedWidgetSnapshot.fileName) else { return }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static var italianCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2  // Lunedì
        return cal
    }
}
