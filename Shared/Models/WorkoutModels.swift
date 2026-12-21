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
    static func parse(_ string: String) -> Date? {
        if let date = ISO8601DateFormatter.supabase.date(from: string) {
            return date
        }
        if let date = ISO8601DateFormatter.supabaseNoFraction.date(from: string) {
            return date
        }
        let fallback = DateFormatter()
        fallback.locale = Locale(identifier: "en_US_POSIX")
        fallback.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        return fallback.date(from: string)
    }

    static func localDayKey(from date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 1970
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
