import Foundation
import UIKit
import UserNotifications

// Central point for all local notifications.
// FirebaseManager calls the relevant methods; this class decides
// whether to fire based on user preferences stored in AppStorage.
class NotificationManager: NSObject, UNUserNotificationCenterDelegate {

    static let shared = NotificationManager()
    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    // Decide what to show while the app is in the foreground.
    // Local notifications (our RTDB-listener path) are shown. Remote pushes
    // (Cloud Functions) are SUPPRESSED in the foreground, because the local
    // path already handled the same event — this avoids a double banner.
    // When the app is backgrounded/closed the local path never runs, so the
    // remote push is the only one and iOS shows it normally.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if notification.request.trigger is UNPushNotificationTrigger {
            completionHandler([])      // remote push in foreground → suppress
        } else {
            completionHandler([.banner, .sound])
        }
    }

    // True only when the app is active (foreground). Used to gate local
    // notifications that have a server-push equivalent, so the background/closed
    // case is covered by the push and the foreground case by the local one.
    private var isForeground: Bool {
        UIApplication.shared.applicationState == .active
    }

    // MARK: - Authorization

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]
        ) { _, _ in }
    }

    // MARK: - Tap received (always notify when toggle is on)

    func notifyTapReceived(_ pattern: TapPattern, message: String? = nil) {
        guard UserDefaults.standard.bool(forKey: "notif_taps_enabled") else { return }
        // Background/closed delivery is handled by the Cloud Function push.
        // Only fire the local copy in the foreground to avoid a double banner.
        guard isForeground else { return }
        let content = UNMutableNotificationContent()
        content.title = pattern == .custom
            ? (message?.isEmpty == false ? message! : "Custom tap")
            : pattern.receivedLabel
        content.body  = "Open heartbeat to reply"
        content.sound = .default
        fire(id: "tap_received", content: content)
    }

    // MARK: - Heart rate spike (> 120 bpm)

    func notifyHeartRateSpike(who: String, bpm: Double) {
        guard UserDefaults.standard.bool(forKey: "notif_spikes_enabled") else { return }
        // Throttle: don't fire more than once per 10 minutes per person
        let throttleKey = "spike_throttle_\(who)"
        let last = UserDefaults.standard.double(forKey: throttleKey)
        guard Date().timeIntervalSince1970 - last > 600 else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: throttleKey)

        let content = UNMutableNotificationContent()
        content.title = "\(who)'s heart is racing"
        content.body  = "\(Int(bpm)) bpm right now"
        content.sound = .default
        fire(id: "spike_\(who)", content: content)
    }

    // MARK: - Connection lost (> 5 min since last partner update)

    func notifyConnectionLost() {
        let throttleKey = "conn_lost_throttle"
        let last = UserDefaults.standard.double(forKey: throttleKey)
        guard Date().timeIntervalSince1970 - last > 3600 else { return }   // once/hour max
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: throttleKey)

        let content = UNMutableNotificationContent()
        content.title = "Connection lost"
        content.body  = "Haven't received her heart rate in a while"
        content.sound = .default
        fire(id: "conn_lost", content: content)
    }

    // MARK: - Goodnight tap reminder (9–11 PM, once per day)

    func scheduleGoodnightReminder() {
        guard UserDefaults.standard.bool(forKey: "notif_goodnight_enabled") else {
            cancelGoodnight()
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "Send a goodnight"
        content.body  = "Tap to let her know you're thinking of her 💕"
        content.sound = .default

        var components = DateComponents()
        components.hour   = 21      // 9 PM
        components.minute = 30

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: "goodnight", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func cancelGoodnight() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["goodnight"])
    }

    // MARK: - Private

    private func fire(id: String, content: UNMutableNotificationContent) {
        let request = UNNotificationRequest(
            identifier: id,
            content: content,
            trigger: nil   // deliver immediately
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}
