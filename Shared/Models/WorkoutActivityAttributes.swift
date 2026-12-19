import ActivityKit
import Foundation

/// Attributi per la Live Activity e Dynamic Island durante il workout attivo.
struct WorkoutActivityAttributes: ActivityAttributes, Sendable {
    enum Phase: String, Codable, Hashable, Sendable {
        case work
        case rest
        case emom
    }

    struct ContentState: Codable, Hashable, Sendable {
        var exerciseName: String
        var subtitle: String
        var phase: Phase
        var timerEndDate: Date?
        var isPaused: Bool
        var progressFraction: Double
    }

    var workoutName: String
}
