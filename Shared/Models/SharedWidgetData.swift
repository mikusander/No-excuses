import Foundation

/// Snapshot leggero condiviso tra l'app principale e la Widget Extension tramite App Group.
struct SharedWidgetSnapshot: Codable, Equatable, Sendable {
    static let fileName = "widget_snapshot_v1.json"

    var streakDays: Int
    /// Stato di completamento dei 7 giorni della settimana corrente (Lun = 0 ... Dom = 6).
    var weeklyCompletedDays: [Bool]
    var recommendedSchedaId: Int?
    var recommendedSchedaName: String?
    var updatedAt: Date

    static let placeholder = SharedWidgetSnapshot(
        streakDays: 0,
        weeklyCompletedDays: Array(repeating: false, count: 7),
        recommendedSchedaId: nil,
        recommendedSchedaName: nil,
        updatedAt: Date()
    )
}
