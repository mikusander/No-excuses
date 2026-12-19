import Foundation
import Observation
import Supabase
import WidgetKit

@MainActor
@Observable
final class HomeStore {
    var streakDays: Int = 0
    var activeDateKeys: Set<String> = []
    var recentRuns: [WorkoutRunSummary] = []
    var recommendedScheda: Scheda?
    var recommendedReason: String = "Pronto per iniziare"
    var activeCheckpoint: ActiveWorkoutCheckpointMeta?
    var isLoading: Bool = false
    var errorMessage: String?

    private struct DbWorkoutRunRow: Decodable {
        struct SchedaRef: Decodable {
            let idScheda: Int?
            let nome: String?

            enum CodingKeys: String, CodingKey {
                case idScheda = "id_scheda"
                case nome
            }
        }

        struct NoteRef: Decodable {
            let testo: String?
        }

        let idWorkout: Int
        let idScheda: Int?
        let workoutNameSnapshot: String?
        let dataEsecuzione: String
        let durataTotaleSecondi: Int?
        let schede: WorkoutSchemaAdapter.SingleOrArray<SchedaRef>?
        let noteWorkout: [NoteRef]?

        enum CodingKeys: String, CodingKey {
            case idWorkout = "id_workout"
            case idScheda = "id_scheda"
            case workoutNameSnapshot = "workout_name_snapshot"
            case dataEsecuzione = "data_esecuzione"
            case durataTotaleSecondi = "durata_totale_secondi"
            case schede
            case noteWorkout = "note_workout"
        }
    }

    private func runsCacheFileName(userId: String) -> String {
        "workout_runs_summary_\(userId).json"
    }

    private func checkpointFileName(userId: String) -> String {
        "active_checkpoint_meta_\(userId).json"
    }

    func loadDashboard(userId: String, schede: [Scheda], folderState: FolderLocalState) async {
        // Mostra subito cache locale se presente
        let cachedRuns = AppGroupStore.load([WorkoutRunSummary].self, fileName: runsCacheFileName(userId: userId)) ?? []
        if !cachedRuns.isEmpty {
            applyRuns(cachedRuns, schede: schede, folderState: folderState)
        }
        activeCheckpoint = AppGroupStore.load(ActiveWorkoutCheckpointMeta.self, fileName: checkpointFileName(userId: userId))

        guard let client = SupabaseManager.shared.client else {
            resolveRecommendedScheda(runs: recentRuns, schede: schede, folderState: folderState)
            pushWidgetSnapshot()
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let query = """
                id_workout,
                id_scheda,
                workout_name_snapshot,
                data_esecuzione,
                durata_totale_secondi,
                schede ( id_scheda, nome ),
                note_workout ( testo )
                """

            let rows: [DbWorkoutRunRow] = try await client
                .from("workout_run")
                .select(query)
                .eq("id_utente", value: userId)
                .order("data_esecuzione", ascending: false)
                .limit(250)
                .execute()
                .value

            let summaries = rows.map { row in
                WorkoutRunSummary(
                    idWorkout: row.idWorkout,
                    idScheda: row.idScheda,
                    workoutNameSnapshot: row.workoutNameSnapshot,
                    dataEsecuzione: row.dataEsecuzione,
                    durataTotaleSecondi: row.durataTotaleSecondi,
                    schedaNome: row.schede?.value?.nome,
                    notesCount: row.noteWorkout?.count ?? 0
                )
            }

            // Filtra sessioni valide (durata >= 15s), coerente con HomePage.tsx
            let validRuns = summaries.filter { run in
                guard let duration = run.durataTotaleSecondi else { return true }
                return duration >= 15
            }

            AppGroupStore.save(validRuns, fileName: runsCacheFileName(userId: userId))
            applyRuns(validRuns, schede: schede, folderState: folderState)
            errorMessage = nil
        } catch {
            // Fallback silenzioso sui dati in cache
            resolveRecommendedScheda(runs: cachedRuns, schede: schede, folderState: folderState)
            pushWidgetSnapshot()
        }
    }

    func updateRecommendations(schede: [Scheda], folderState: FolderLocalState) {
        resolveRecommendedScheda(runs: recentRuns, schede: schede, folderState: folderState)
        pushWidgetSnapshot()
    }

    var weeklyDaysStatus: [(label: String, isCompleted: Bool, isToday: Bool)] {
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
            return (label: labels[index], isCompleted: activeDateKeys.contains(key), isToday: isToday)
        }
    }

    private func applyRuns(_ runs: [WorkoutRunSummary], schede: [Scheda], folderState: FolderLocalState) {
        self.recentRuns = runs
        let calendar = Self.italianCalendar
        let dateKeys = Set(runs.compactMap { $0.executionDate }.map {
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
        guard !schede.isEmpty else {
            recommendedScheda = nil
            recommendedReason = "Crea la tua prima scheda"
            return
        }

        if let lastRun = runs.first(where: { $0.idScheda != nil }),
           let lastSchedaId = lastRun.idScheda {
            if let folderId = FolderRepository.folderForScheda(schedaId: lastSchedaId, state: folderState),
               let nextScheda = FolderRepository.nextSchedaInFolder(
                   folderId: folderId,
                   after: lastSchedaId,
                   schede: schede,
                   state: folderState
               ) {
                let folderName = folderState.folders.first(where: { $0.id == folderId })?.name ?? "Cartella"
                recommendedScheda = nextScheda
                recommendedReason = nextScheda.idScheda == lastSchedaId
                    ? "Ultima scheda eseguita"
                    : "Prossima in \"\(folderName)\""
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
        let weekly = weeklyDaysStatus.map(\.isCompleted)
        let snapshot = SharedWidgetSnapshot(
            streakDays: streakDays,
            weeklyCompletedDays: weekly.count == 7 ? weekly : Array(repeating: false, count: 7),
            recommendedSchedaId: recommendedScheda?.idScheda,
            recommendedSchedaName: recommendedScheda?.nome,
            updatedAt: Date()
        )
        AppGroupStore.save(snapshot, fileName: SharedWidgetSnapshot.fileName)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static var italianCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2 // Lunedì
        return cal
    }
}
