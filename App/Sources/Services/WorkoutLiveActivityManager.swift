import ActivityKit
import Foundation

/// Gestore Live Activities e Dynamic Island per il workout attivo.
@MainActor
final class WorkoutLiveActivityManager {
    static let shared = WorkoutLiveActivityManager()

    private var currentActivity: Activity<WorkoutActivityAttributes>?
    private var lastState: WorkoutActivityAttributes.ContentState?

    private init() {}

    func start(workoutName: String, initialState: WorkoutActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        lastState = initialState

        Task {
            for activity in Activity<WorkoutActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            do {
                let attributes = WorkoutActivityAttributes(workoutName: workoutName)
                let content = ActivityContent(state: initialState, staleDate: nil)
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
        guard let activity = currentActivity ?? Activity<WorkoutActivityAttributes>.activities.first else {
            return
        }
        currentActivity = activity
        guard state != lastState else { return }
        lastState = state

        Task {
            let content = ActivityContent(state: state, staleDate: nil)
            await activity.update(content)
        }
    }

    func endAll() {
        lastState = nil
        currentActivity = nil
        Task {
            for activity in Activity<WorkoutActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
