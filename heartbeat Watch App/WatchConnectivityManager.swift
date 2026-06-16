import Foundation
import WatchKit
import WatchConnectivity
import WidgetKit

// Watch side of the Watch ↔ iPhone bridge.
// Receives partner BPM relayed from Firebase via iPhone → fires haptics in rhythm.
// Sends our own heart rate up to iPhone so iPhone can upload it to Firebase.
class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {

    @Published var isPaired: Bool = false
    @Published var roomCode: String = ""
    @Published var partnerBPM: Double = 0
    @Published var partnerLastUpdated: Date?
    @Published var partnerIsBeat: Bool = false
    @Published var partnerBeatCount: Int = 0
    @Published var isHapticEnabled: Bool = true {
        // Persist so muting survives watchOS relaunching the app.
        didSet { UserDefaults.standard.set(isHapticEnabled, forKey: "watch_hapticsEnabled") }
    }
    @Published var receivedTapName: String?  // non-nil briefly when partner sends a tap

    private var beatTimer: Timer?
    private var tapClearTimer: Timer?

    override init() {
        super.init()
        loadFromStorage()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Send watch HR to iPhone

    func sendHeartRate(_ bpm: Double) {
        guard WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(
            ["type": "watchHeartRate", "bpm": bpm],
            replyHandler: nil,
            errorHandler: nil
        )
    }

    func toggleHaptics() { isHapticEnabled.toggle() }

    // MARK: - Receive messages from iPhone

    // Real-time message when watch app is in foreground
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message)
    }

    // Context delivery — works even when watch app was not running
    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        handle(context)
    }

    // Queued delivery — fallback path for tap messages when Watch isn't immediately reachable
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        handle(userInfo)
    }

private func handle(_ message: [String: Any]) {
        DispatchQueue.main.async {
            // Pairing state (present in every push from the phone)
            if let isPaired = message["isPaired"] as? Bool {
                self.isPaired = isPaired
                self.roomCode = message["roomCode"] as? String ?? self.roomCode
                self.save()
                if !isPaired {
                    self.partnerBPM = 0
                    self.beatTimer?.invalidate()
                    return
                }
            }

            // Partner BPM (present in every push once paired)
            if let bpm = message["partnerBPM"] as? Double, bpm > 0 {
                self.partnerBPM = bpm
                self.partnerLastUpdated = Date()
                UserDefaults.standard.set(bpm, forKey: "watch_partnerBPM")
                self.restartBeatTimer()
            }

            // Manual tap from partner (one-time event, sent via sendMessage/transferUserInfo)
            if let tapPattern = message["tapPattern"] as? String {
                let tapMessage   = message["tapMessage"]   as? String
                let tapIntervals = message["tapIntervals"] as? [Double]
                self.showReceivedTap(tapPattern, customMessage: tapMessage)
                self.playTapHaptics(tapPattern, customIntervals: tapIntervals)
                // Signal watchOS that background work is done so it can suspend again
                (WKApplication.shared().delegate as? WatchAppDelegate)?.completeConnectivityTask()
            }

            self.syncWidget()
        }
    }

    // MARK: - Tap handling

    private func showReceivedTap(_ pattern: String, customMessage: String? = nil) {
        tapClearTimer?.invalidate()
        receivedTapName = pattern == "custom" ? (customMessage ?? "Custom tap") : {
            switch pattern {
            case "single": return "Thinking of you"
            case "double": return "Missing you"
            case "love":   return "I love you"
            default:       return pattern
            }
        }()
        tapClearTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            self?.receivedTapName = nil
        }
    }

    private func playTapHaptics(_ pattern: String, customIntervals: [Double]? = nil) {
        // .notification is the only haptic strong enough to be reliably felt on the wrist.
        // It has a ~700ms rate limit, so any pattern with multiple thumps must space them
        // at least 750ms apart. The "long" pattern is the exception — it uses one .notification
        // to start, then rapid .click pulses to create a sustained buzz texture.
        switch pattern {

        case "single":
            WKInterfaceDevice.current().play(.notification)

        case "double":
            // Two distinct thumps
            WKInterfaceDevice.current().play(.notification)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                WKInterfaceDevice.current().play(.notification)
            }

        case "long":
            // Strong opening thump + rapid click trail = "holding" sensation
            WKInterfaceDevice.current().play(.notification)
            for i in 1..<7 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.12) {
                    WKInterfaceDevice.current().play(.click)
                }
            }

        case "love":
            // Three evenly-spaced thumps — clearly longer than double
            for i in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.75) {
                    WKInterfaceDevice.current().play(.notification)
                }
            }

        case "custom":
            if let intervals = customIntervals, !intervals.isEmpty {
                for t in intervals {
                    DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                        WKInterfaceDevice.current().play(.notification)
                    }
                }
            } else {
                WKInterfaceDevice.current().play(.notification)
            }

        default:
            WKInterfaceDevice.current().play(.notification)
        }
    }

    // MARK: - Beat timer + haptics

    // Fires once per partner heartbeat interval — plays haptic and pulses the animation
    private func restartBeatTimer() {
        beatTimer?.invalidate()
        guard partnerBPM > 0 else { return }

        // 60 ÷ BPM = seconds per beat  (e.g. 72 BPM → 0.833s between beats)
        let interval = 60.0 / partnerBPM

        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }

            self.partnerIsBeat = true
            self.partnerBeatCount += 1

            if self.isHapticEnabled {
                WKInterfaceDevice.current().play(.click)
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                self.partnerIsBeat = false
            }
        }
        // .common mode fires even while SwiftUI is actively rendering,
        // preventing the timer from falling behind at high BPMs
        RunLoop.main.add(timer, forMode: .common)
        beatTimer = timer
    }

    // MARK: - Widget data sync

    private func syncWidget() {
        let defaults = UserDefaults(suiteName: "group.com.jarom.heartbeat")
        defaults?.set(isPaired,    forKey: "widget_isPaired")
        defaults?.set(partnerBPM,  forKey: "widget_partnerBPM")
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Persistence across app launches

    private func save() {
        UserDefaults.standard.set(isPaired, forKey: "watch_isPaired")
        UserDefaults.standard.set(roomCode, forKey: "watch_roomCode")
    }

    private func loadFromStorage() {
        // Default to on (true) the first time, before the user has ever toggled.
        UserDefaults.standard.register(defaults: ["watch_hapticsEnabled": true])
        isHapticEnabled = UserDefaults.standard.bool(forKey: "watch_hapticsEnabled")
        isPaired   = UserDefaults.standard.bool(forKey: "watch_isPaired")
        roomCode   = UserDefaults.standard.string(forKey: "watch_roomCode") ?? ""
        let stored = UserDefaults.standard.double(forKey: "watch_partnerBPM")
        if stored > 0 {
            partnerBPM = stored
            restartBeatTimer()
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        // Ask the iPhone for a fresh push — covers the case where the Watch app was
        // restarted by watchOS while the partner's BPM hasn't changed on Firebase
        // (meaning the iPhone won't push again on its own).
        WCSession.default.sendMessage(["type": "requestUpdate"], replyHandler: nil, errorHandler: nil)
    }

    deinit {
        beatTimer?.invalidate()
        tapClearTimer?.invalidate()
    }
}
