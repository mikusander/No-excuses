import Foundation
import Observation

@MainActor
@Observable
final class AppPreferences {
    static let shared = AppPreferences()

    private enum Keys {
        static let weeklyGoalDays = "noexcuses_weekly_goal_days"
        static let autoStartRestAfterDurationTimer = "noexcuses_auto_start_rest_duration"
        static let keepScreenAwakeDuringWorkout = "noexcuses_keep_screen_awake"
        static let hapticsEnabled = "noexcuses_haptics_enabled"
    }

    @ObservationIgnored
    private let defaults: UserDefaults

    var weeklyGoalDays: Int {
        didSet {
            let clamped = min(7, max(1, weeklyGoalDays))
            if weeklyGoalDays != clamped {
                weeklyGoalDays = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.weeklyGoalDays)
        }
    }

    var autoStartRestAfterDurationTimer: Bool {
        didSet {
            defaults.set(autoStartRestAfterDurationTimer, forKey: Keys.autoStartRestAfterDurationTimer)
        }
    }

    var keepScreenAwakeDuringWorkout: Bool {
        didSet {
            defaults.set(keepScreenAwakeDuringWorkout, forKey: Keys.keepScreenAwakeDuringWorkout)
        }
    }

    var hapticsEnabled: Bool {
        didSet {
            defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if defaults.object(forKey: Keys.weeklyGoalDays) != nil {
            self.weeklyGoalDays = min(7, max(1, defaults.integer(forKey: Keys.weeklyGoalDays)))
        } else {
            self.weeklyGoalDays = 4
        }

        if defaults.object(forKey: Keys.autoStartRestAfterDurationTimer) != nil {
            self.autoStartRestAfterDurationTimer = defaults.bool(forKey: Keys.autoStartRestAfterDurationTimer)
        } else {
            self.autoStartRestAfterDurationTimer = false
        }

        if defaults.object(forKey: Keys.keepScreenAwakeDuringWorkout) != nil {
            self.keepScreenAwakeDuringWorkout = defaults.bool(forKey: Keys.keepScreenAwakeDuringWorkout)
        } else {
            self.keepScreenAwakeDuringWorkout = true
        }

        if defaults.object(forKey: Keys.hapticsEnabled) != nil {
            self.hapticsEnabled = defaults.bool(forKey: Keys.hapticsEnabled)
        } else {
            self.hapticsEnabled = true
        }
    }
}
