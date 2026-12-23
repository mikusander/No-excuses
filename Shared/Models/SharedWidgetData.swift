import Foundation

/// Snapshot leggero condiviso tra l'app principale e la Widget Extension tramite App Group.
struct SharedWidgetSnapshot: Codable, Equatable, Sendable {
    static let fileName = "widget_snapshot_v1.json"

    var streakDays: Int
    /// Stato di completamento dei 7 giorni della settimana corrente (Lun = 0 ... Dom = 6).
    var weeklyCompletedDays: [Bool]
    var weeklyGoalDays: Int
    var recommendedSchedaId: Int?
    var recommendedSchedaName: String?
    var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case streakDays
        case weeklyCompletedDays
        case weeklyGoalDays
        case recommendedSchedaId
        case recommendedSchedaName
        case updatedAt
    }

    init(
        streakDays: Int,
        weeklyCompletedDays: [Bool],
        weeklyGoalDays: Int = 4,
        recommendedSchedaId: Int?,
        recommendedSchedaName: String?,
        updatedAt: Date
    ) {
        self.streakDays = streakDays
        self.weeklyCompletedDays = weeklyCompletedDays
        self.weeklyGoalDays = min(7, max(1, weeklyGoalDays))
        self.recommendedSchedaId = recommendedSchedaId
        self.recommendedSchedaName = recommendedSchedaName
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.streakDays = try container.decode(Int.self, forKey: .streakDays)
        self.weeklyCompletedDays = try container.decode([Bool].self, forKey: .weeklyCompletedDays)
        let decodedGoal = try container.decodeIfPresent(Int.self, forKey: .weeklyGoalDays) ?? 4
        self.weeklyGoalDays = min(7, max(1, decodedGoal))
        self.recommendedSchedaId = try container.decodeIfPresent(Int.self, forKey: .recommendedSchedaId)
        self.recommendedSchedaName = try container.decodeIfPresent(String.self, forKey: .recommendedSchedaName)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }

    var weeklyCompletedCount: Int {
        weeklyCompletedDays.filter { $0 }.count
    }

    var clampedWeeklyGoalDays: Int {
        min(7, max(1, weeklyGoalDays))
    }

    var weeklyGoalProgress: Double {
        min(1.0, Double(weeklyCompletedCount) / Double(clampedWeeklyGoalDays))
    }

    var isWeeklyGoalMet: Bool {
        weeklyCompletedCount >= clampedWeeklyGoalDays
    }

    var widgetDeepLinkURL: URL {
        if let id = recommendedSchedaId, let url = URL(string: "noexcuses://scheda/\(id)") {
            return url
        }
        return URL(string: "noexcuses://calendar")!
    }

    static let placeholder = SharedWidgetSnapshot(
        streakDays: 0,
        weeklyCompletedDays: Array(repeating: false, count: 7),
        weeklyGoalDays: 4,
        recommendedSchedaId: nil,
        recommendedSchedaName: nil,
        updatedAt: Date()
    )
}
