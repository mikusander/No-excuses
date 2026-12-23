import Foundation

struct Scheda: Identifiable, Codable, Equatable, Sendable {
    var id: Int { idScheda }
    var idScheda: Int
    var nome: String
    var dataCreazione: String
    var exercises: [Exercise]
    var updatedAtMs: Int64

    enum CodingKeys: String, CodingKey {
        case idScheda = "id_scheda"
        case nome
        case dataCreazione = "data_creazione"
        case exercises
        case updatedAtMs = "updated_at_ms"
    }

    init(
        idScheda: Int,
        nome: String,
        dataCreazione: String,
        exercises: [Exercise],
        updatedAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.idScheda = idScheda
        self.nome = nome
        self.dataCreazione = dataCreazione
        self.exercises = exercises
        self.updatedAtMs = updatedAtMs
    }
}

extension Scheda {
    var totalSetsCount: Int {
        exercises.reduce(0) { sum, ex in
            switch ex.type {
            case .pyramid:
                return sum + max(1, ex.pyramidSteps?.count ?? 1)
            case .emom:
                return sum + max(1, ex.sets) * ex.effectiveEmomRounds
            default:
                return sum + max(1, ex.sets)
            }
        }
    }

    var estimatedDurationSeconds: Int {
        var total = 0
        for (index, ex) in exercises.enumerated() {
            let sets = max(1, ex.sets)
            let restBetweenSets = max(0, sets - 1) * max(0, ex.restSeconds)

            switch ex.type {
            case .reps:
                let workPerSet = max(20, min(90, (ex.reps > 0 ? ex.reps : 12) * 3))
                total += sets * workPerSet + restBetweenSets

            case .isometry, .cardio:
                let workPerSet = ex.durationSeconds > 0 ? ex.durationSeconds : 45
                total += sets * workPerSet + restBetweenSets

            case .emom:
                total += sets * ex.effectiveEmomRounds * ex.effectiveEmomRoundDuration + restBetweenSets

            case .superset, .circuit:
                let subs = ex.subExercises ?? []
                let roundWork: Int
                if subs.isEmpty {
                    roundWork = 35
                } else {
                    roundWork = subs.reduce(0) { acc, sub in
                        if sub.type.isDurationBased {
                            return acc + (sub.durationSeconds > 0 ? sub.durationSeconds : 40)
                        }
                        return acc + max(15, min(75, (sub.reps > 0 ? sub.reps : 10) * 3))
                    }
                }
                total += sets * roundWork + restBetweenSets

            case .pyramid:
                let steps = ex.pyramidSteps ?? []
                if steps.isEmpty {
                    let work = max(20, min(90, (ex.reps > 0 ? ex.reps : 12) * 3))
                    total += sets * work + restBetweenSets
                } else {
                    for (stepIdx, step) in steps.enumerated() {
                        let work =
                            step.type.isDurationBased
                            ? (step.durationSeconds > 0 ? step.durationSeconds : 40)
                            : max(15, min(75, (step.reps > 0 ? step.reps : 10) * 3))
                        total += work
                        if stepIdx < steps.count - 1 {
                            total += max(0, step.restSeconds)
                        }
                    }
                }
            }

            if index < exercises.count - 1 {
                total += max(0, ex.transitionRestSeconds)
            }
        }
        return total
    }

    var estimatedDurationLabel: String {
        guard !exercises.isEmpty, estimatedDurationSeconds > 0 else { return "" }
        let mins = max(1, Int((Double(estimatedDurationSeconds) / 60.0).rounded()))
        if mins < 60 {
            return "~\(mins) min"
        }
        let h = mins / 60
        let rem = mins % 60
        return rem == 0 ? "~\(h)h" : "~\(h)h \(rem)m"
    }
}

/// Modello cartella con chiavi JSON identiche a `folderManager.ts` (`user_metadata.workout_folders`).
struct WorkoutFolder: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var name: String
    var createdAt: String
    var updatedAt: String?
    var color: String?
    var schedeOrder: [String]?

    init(
        id: String = "folder_\(Int64(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(5).lowercased())",
        name: String,
        createdAt: String = ISO8601DateFormatter.supabase.string(from: Date()),
        updatedAt: String? = ISO8601DateFormatter.supabase.string(from: Date()),
        color: String? = "#FF5E00",
        schedeOrder: [String]? = nil
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.color = color
        self.schedeOrder = schedeOrder
    }
}

struct FolderAssignmentMetaEntry: Codable, Equatable, Sendable {
    var folderId: String?
    var updatedAt: String
}

struct FolderLocalState: Codable, Equatable, Sendable {
    var folders: [WorkoutFolder]
    var assignments: [String: String]
    var assignmentMeta: [String: FolderAssignmentMetaEntry]
    var deletedFolderIds: [String]

    static let empty = FolderLocalState(
        folders: [],
        assignments: [:],
        assignmentMeta: [:],
        deletedFolderIds: []
    )
}

struct WorkoutRunSummary: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var idWorkout: Int?
    var idScheda: Int?
    var workoutNameSnapshot: String?
    var dataEsecuzione: String
    var durataTotaleSecondi: Int?
    var schedaNome: String?
    var notesCount: Int

    var displayName: String {
        if let snap = workoutNameSnapshot, !snap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return snap
        }
        if let nome = schedaNome, !nome.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return nome
        }
        return "Allenamento"
    }

    var executionDate: Date? {
        SupabaseDateParser.parse(dataEsecuzione)
    }
}

struct ActiveWorkoutCheckpointMeta: Codable, Equatable, Sendable {
    var schedaId: Int
    var workoutName: String
    var currentExerciseIndex: Int
    var totalExercises: Int
    var savedAt: Date
    var currentExerciseName: String? = nil
    var currentSetIndex: Int? = nil
    var totalSets: Int? = nil
    var elapsedWorkoutSeconds: Int? = nil
    var progressFraction: Double? = nil
}

extension ISO8601DateFormatter {
    static let supabase: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static let supabaseNoFraction: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}

enum SupabaseDateParser {
    private static let isoWithFractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let isoStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    static func parse(_ string: String) -> Date? {
        if let date = try? Date(string, strategy: isoWithFractionalStyle) {
            return date
        }
        if let date = try? Date(string, strategy: isoStyle) {
            return date
        }
        if let date = ISO8601DateFormatter.supabase.date(from: string) {
            return date
        }
        if let date = ISO8601DateFormatter.supabaseNoFraction.date(from: string) {
            return date
        }
        return nil
    }

    static func localDayKey(from date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 1970
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
