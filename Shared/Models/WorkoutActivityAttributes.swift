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
        var weightLabel: String?
        var nextDetail: String?

        init(
            exerciseName: String,
            subtitle: String,
            phase: Phase,
            timerEndDate: Date?,
            isPaused: Bool,
            progressFraction: Double,
            weightLabel: String? = nil,
            nextDetail: String? = nil
        ) {
            self.exerciseName = exerciseName
            self.subtitle = subtitle
            self.phase = phase
            self.timerEndDate = timerEndDate
            self.isPaused = isPaused
            self.progressFraction = progressFraction
            self.weightLabel = weightLabel
            self.nextDetail = nextDetail
        }
    }

    var workoutName: String
}
