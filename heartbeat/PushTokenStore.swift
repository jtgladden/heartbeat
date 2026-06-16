// PushTokenStore.swift
// A tiny bridge between the AppDelegate (which receives push tokens from
// APNs/FCM/ActivityKit, outside the SwiftUI world) and FirebaseManager
// (a @StateObject that knows the current room/slot and can write to RTDB).
//
// AppDelegate stores tokens here; FirebaseManager observes `didUpdate` and
// uploads whatever is current to its slot whenever it's paired. Tokens are
// cached in UserDefaults so a token that arrives before pairing (or before
// the manager exists) isn't lost — FirebaseManager re-reads on pairing.

import Foundation

final class PushTokenStore {

    static let shared = PushTokenStore()
    private init() {}

    /// Posted whenever any token changes so FirebaseManager can re-upload.
    static let didUpdate = Notification.Name("PushTokenStoreDidUpdate")

    // MARK: - Cloud Messaging (Level 1: alert pushes)

    var fcmToken: String? {
        get { UserDefaults.standard.string(forKey: "push_fcm_token") }
        set { UserDefaults.standard.set(newValue, forKey: "push_fcm_token") }
    }

    // MARK: - Live Activity (Level 2: push-to-start + push updates)

    /// Per-activity token used to push UPDATES to a running Live Activity.
    var liveActivityUpdateToken: String? {
        get { UserDefaults.standard.string(forKey: "push_la_update_token") }
        set { UserDefaults.standard.set(newValue, forKey: "push_la_update_token") }
    }

    /// Push-to-start token (iOS 17.2+) used to START a Live Activity remotely
    /// even when the app is not running.
    var liveActivityStartToken: String? {
        get { UserDefaults.standard.string(forKey: "push_la_start_token") }
        set { UserDefaults.standard.set(newValue, forKey: "push_la_start_token") }
    }

    // MARK: - Setters (post a single change notification)

    func updateFCMToken(_ token: String) {
        guard token != fcmToken else { return }
        fcmToken = token
        print("[Push] FCM token updated: \(token.prefix(12))…")
        post()
    }

    func updateLiveActivityUpdateToken(_ token: String?) {
        guard token != liveActivityUpdateToken else { return }
        liveActivityUpdateToken = token
        print("[Push] LA update token: \(token?.prefix(12).description ?? "nil")")
        post()
    }

    func updateLiveActivityStartToken(_ token: String?) {
        guard token != liveActivityStartToken else { return }
        liveActivityStartToken = token
        print("[Push] LA push-to-start token: \(token?.prefix(12).description ?? "nil")")
        post()
    }

    private func post() {
        NotificationCenter.default.post(name: Self.didUpdate, object: nil)
    }
}

extension Data {
    /// Lowercase hex encoding — the format APNs/ActivityKit device tokens use.
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
