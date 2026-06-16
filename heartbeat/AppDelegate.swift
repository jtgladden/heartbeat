// AppDelegate.swift
// Bridges UIKit's push-notification lifecycle into the SwiftUI app.
// SwiftUI has no hook for APNs registration callbacks, so we attach a
// classic UIApplicationDelegate via @UIApplicationDelegateAdaptor in
// heartbeatApp. This receives the APNs device token, hands it to Firebase
// Messaging, and forwards the resulting FCM token to PushTokenStore.

import UIKit
import FirebaseCore
import FirebaseMessaging
import UserNotifications

class AppDelegate: NSObject, UIApplicationDelegate, MessagingDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // heartbeatApp.init() normally configures Firebase first, but guard in
        // case the delegate runs first — configuring twice would crash.
        if FirebaseApp.app() == nil { FirebaseApp.configure() }

        Messaging.messaging().delegate = self

        // NotificationManager already sets itself as the UNUserNotificationCenter
        // delegate in its init; touching .shared here guarantees it's alive so
        // foreground banners and notification taps are handled.
        UNUserNotificationCenter.current().delegate = NotificationManager.shared

        // Ask iOS for an APNs device token. Authorization (the alert prompt) is
        // requested separately by NotificationManager.requestAuthorization().
        application.registerForRemoteNotifications()
        return true
    }

    // MARK: - APNs token

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        // Messaging needs the raw APNs token to mint an FCM token.
        Messaging.messaging().apnsToken = deviceToken
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("[Push] APNs registration failed: \(error.localizedDescription)")
    }

    // MARK: - FCM token (initial + on refresh)

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        PushTokenStore.shared.updateFCMToken(fcmToken)
    }
}
