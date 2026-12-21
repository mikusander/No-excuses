import ActivityKit
import Foundation

/// Gestore Live Activities e Dynamic Island per il workout attivo.
@MainActor
final class WorkoutLiveActivityManager {
    static let shared = WorkoutLiveActivityManager()

    private var generation = UUID()
    private var currentActivity: Activity<WorkoutActivityAttributes>?
    private var lastState: WorkoutActivityAttributes.ContentState?

    private init() {}

    func start(workoutName: String, initialState: WorkoutActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let token = UUID()
        generation = token
        lastState = initialState

        Task {
            for activity in Activity<WorkoutActivityAttributes>.activities {
                guard generation == token else { return }
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            guard generation == token else { return }
            do {
                let attributes = WorkoutActivityAttributes(workoutName: workoutName)
                let content = ActivityContent(state: lastState ?? initialState, staleDate: nil)
                let activity = try Activity<WorkoutActivityAttributes>.request(
                    attributes: attributes,
                    content: content,
                    pushType: nil
                )
                self.currentActivity = activity
            } catch {
                #if DEBUG
                    print("[WorkoutLiveActivityManager] Errore avvio Live Activity: \(error)")
                #endif
            }
        }
    }

    func update(state: WorkoutActivityAttributes.ContentState) {
        guard state != lastState else { return }
        lastState = state
        guard let activity = currentActivity else { return }

        Task {
            let content = ActivityContent(state: state, staleDate: nil)
            await activity.update(content)
        }
    }

    func endAll() {
        generation = UUID()
        let active = Activity<WorkoutActivityAttributes>.activities
        lastState = nil
        currentActivity = nil
        Task {
            for activity in active {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
