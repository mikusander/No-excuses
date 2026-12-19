import Foundation

/// Cache offline-first delle schede nell'App Group condiviso.
enum OfflineSchedeStore {
    private static func fileName(for userId: String) -> String {
        let clean = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        let safe = clean.isEmpty ? "guest" : clean
        return "schede_\(safe).json"
    }

    static func load(userId: String) -> [Scheda] {
        AppGroupStore.load([Scheda].self, fileName: fileName(for: userId)) ?? []
    }

    static func saveAll(_ schede: [Scheda], userId: String) {
        AppGroupStore.save(schede, fileName: fileName(for: userId))
    }

    static func upsert(_ scheda: Scheda, userId: String) {
        var list = load(userId: userId)
        if let idx = list.firstIndex(where: { $0.idScheda == scheda.idScheda }) {
            list[idx] = scheda
        } else {
            list.insert(scheda, at: 0)
        }
        saveAll(list, userId: userId)
    }

    static func remove(schedaId: Int, userId: String) {
        let filtered = load(userId: userId).filter { $0.idScheda != schedaId }
        saveAll(filtered, userId: userId)
    }
}
