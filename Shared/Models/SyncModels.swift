import Foundation

/// Bozza automatica della creazione scheda salvata localmente nell'App Group (TTL 7 giorni).
struct WorkoutDraft: Codable, Equatable, Sendable {
    var workoutName: String
    var selectedFolderId: String?
    var exercises: [Exercise]
    var savedAt: Date

    var isEmpty: Bool {
        workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && exercises.isEmpty
    }
}

/// Mutazione offline su una scheda (`create`, `update`, `delete`) in attesa di sincronizzazione su Supabase.
struct PendingSchedaMutation: Identifiable, Codable, Equatable, Sendable {
    enum Operation: String, Codable, Sendable {
        case create
        case update
        case delete
    }

    var id: String
    var userId: String
    var operation: Operation
    var localSchedaId: Int
    var scheda: Scheda?
    var folderId: String?
    var createdAt: Date
    var retryCount: Int
    var remoteSchedaId: Int?

    init(
        id: String = UUID().uuidString.lowercased(),
        userId: String,
        operation: Operation,
        localSchedaId: Int,
        scheda: Scheda? = nil,
        folderId: String? = nil,
        createdAt: Date = Date(),
        retryCount: Int = 0
    ) {
        self.id = id
        self.userId = userId
        self.operation = operation
        self.localSchedaId = localSchedaId
        self.scheda = scheda
        self.folderId = folderId
        self.createdAt = createdAt
        self.retryCount = retryCount
    }
}

extension Array where Element == PendingSchedaMutation {
    mutating func enqueue(_ mutation: PendingSchedaMutation) {
        let previous = first { $0.localSchedaId == mutation.localSchedaId }
        removeAll { $0.localSchedaId == mutation.localSchedaId }
        if mutation.operation == .delete, previous?.operation == .create, previous?.remoteSchedaId == nil {
            return
        }
        var pending = mutation
        pending.remoteSchedaId = previous?.remoteSchedaId ?? mutation.remoteSchedaId
        if previous?.operation == .create && mutation.operation == .update {
            pending.operation = .create
        }
        append(pending)
    }

    func applying(to cached: [Scheda]) -> [Scheda] {
        var result = cached
        for mutation in self {
            result.removeAll { $0.idScheda == mutation.localSchedaId || $0.idScheda == mutation.remoteSchedaId }
            if mutation.operation != .delete, let scheda = mutation.scheda {
                result.insert(scheda, at: 0)
            }
        }
        return result
    }
}
