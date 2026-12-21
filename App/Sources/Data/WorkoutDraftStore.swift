import Foundation

/// Gestione bozze locali della creazione scheda con TTL di 7 giorni.
enum WorkoutDraftStore {
    private static let maxAgeSeconds: TimeInterval = 60 * 60 * 24 * 7

    private static func fileName(for userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "new_workout_draft_\(safe.isEmpty ? "guest" : safe).json"
    }

    @discardableResult
    static func save(_ draft: WorkoutDraft, userId: String) -> Bool {
        if draft.isEmpty {
            clear(userId: userId)
            return true
        }
        return AppGroupStore.save(draft, fileName: fileName(for: userId))
    }

    static func load(userId: String) -> WorkoutDraft? {
        guard let draft = AppGroupStore.load(WorkoutDraft.self, fileName: fileName(for: userId)) else {
            return nil
        }
        if draft.isEmpty || Date().timeIntervalSince(draft.savedAt) > maxAgeSeconds {
            clear(userId: userId)
            return nil
        }
        return draft
    }

    static func hasDraft(userId: String) -> Bool {
        load(userId: userId) != nil
    }

    static func clear(userId: String) {
        AppGroupStore.delete(fileName: fileName(for: userId))
    }
}
