// PhoneConnectivityManager.swift
// iPhone side of the Watch ↔ iPhone communication bridge.
// Relays partner heart rate updates TO the Watch,
// and receives the Watch's own heart rate to upload to Firebase.

import Foundation
import WatchConnectivity

class PhoneConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {

    var firebaseManager: FirebaseManager?

    // Single merged dict — every push sends the full current state so
    // updateApplicationContext never partially overwrites pairing vs. BPM info.
    private var watchState: [String: Any] = [
        "isPaired":   false,
        "roomCode":   "",
        "partnerBPM": 0.0
    ]

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Sending data to Watch

    func syncPairingState(isPaired: Bool, roomCode: String) {
        watchState["isPaired"]   = isPaired
        watchState["roomCode"]   = roomCode
        if !isPaired { watchState["partnerBPM"] = 0.0 }
        pushToWatch()
    }

    func sendPartnerHeartRate(_ bpm: Double) {
        watchState["partnerBPM"] = bpm
        pushToWatch()
    }

    // Pushes the full current state to the Watch via two channels:
    //  • updateApplicationContext — reliable, no reachability required,
    //    delivered when the Watch app next becomes active
    //  • sendMessage — immediate delivery when the Watch app is in the foreground
    private func pushToWatch() {
        guard WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled else { return }
        try? WCSession.default.updateApplicationContext(watchState)
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(watchState, replyHandler: nil) { _ in }
        }
    }

    // Called when app foregrounds — ensures Watch gets current state if it was
    // installed or paired while the iOS app was already running.
    func resync() {
        pushToWatch()
    }

    func sendTapToWatch(pattern: TapPattern, customMessage: String? = nil, customIntervals: [Double]? = nil) {
        guard WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled else { return }
        var message: [String: Any] = ["tapPattern": pattern.rawValue]
        if let msg = customMessage { message["tapMessage"] = msg }
        if let intervals = customIntervals { message["tapIntervals"] = intervals }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { _ in
                WCSession.default.transferUserInfo(message)
            }
        } else {
            WCSession.default.transferUserInfo(message)
        }
    }

    // MARK: - Receiving data from Watch

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let type = message["type"] as? String else { return }

        if type == "requestUpdate" {
            DispatchQueue.main.async { self.pushToWatch() }
            return
        }

        if type == "watchHeartRate", let bpm = message["bpm"] as? Double {
            DispatchQueue.main.async {
                self.firebaseManager?.uploadMyHeartRate(bpm)
            }
        }
    }

    // Push current state whenever the Watch comes back into range
    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable {
            DispatchQueue.main.async { self.pushToWatch() }
        }
    }

    // MARK: - Required WCSessionDelegate (iOS-only methods)

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        // Re-push state on every activation so the Watch gets current data
        // even if it was installed after the iOS app first launched.
        DispatchQueue.main.async { self.pushToWatch() }
    }
}
