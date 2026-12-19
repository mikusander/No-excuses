import Foundation
import UserNotifications

/// Gestione notifiche locali a schermo bloccato con suono hardware `beep.wav`.
final class WorkoutNotificationManager: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = WorkoutNotificationManager()

    static let restIdentifier = "noexcuses.workout.rest"
    static let emomIdentifier = "noexcuses.workout.emom"
    static let isometryIdentifier = "noexcuses.workout.isometry"

    private override init() {
        super.init()
    }

    func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
    }

    func scheduleTimerNotification(
        title: String,
        body: String,
        fireDate: Date,
        identifier: String
    ) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let interval = fireDate.timeIntervalSinceNow
        guard interval > 0.5 else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = UNNotificationSound(named: UNNotificationSoundName("beep.wav"))
        content.interruptionLevel = .timeSensitive

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.add(request) { error in
            #if DEBUG
            if let error {
                print("[WorkoutNotificationManager] Errore scheduling: \(error)")
            }
            #endif
        }
    }

    func cancelTimerNotification(identifier: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    func cancelAllWorkoutNotifications() {
        let ids = [Self.restIdentifier, Self.emomIdentifier, Self.isometryIdentifier]
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    // Evita doppi banner quando l'app è in foreground (audio in-app già attivo)
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([])
    }
}
