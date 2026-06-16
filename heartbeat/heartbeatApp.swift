// heartbeatApp.swift
// App entry point. Sets up Firebase, SwiftData, notifications, and bridges
// FirebaseManager ↔ PhoneConnectivityManager so pairing and partner BPM
// flow to the Apple Watch automatically.

import SwiftUI
import SwiftData
import FirebaseCore
import Combine

// SwiftData container — HeartEvent is the only persistent model.
// Module-level so FirebaseManager can persist events directly (via
// FirebaseManager.persist) even on background launches, when the SwiftUI
// view hierarchy — and thus onAppear — never runs. Old records are trimmed
// in FirebaseManager.persist.
let sharedModelContainer: ModelContainer = {
    let schema = Schema([HeartEvent.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
    return try! ModelContainer(for: schema, configurations: [config])
}()

@main
struct heartbeatApp: App {

    // Bridges UIKit push lifecycle (APNs/FCM token callbacks) into SwiftUI.
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @StateObject var authManager     = AuthManager()
    @StateObject var healthManager   = HealthManager()
    @StateObject var firebaseManager = FirebaseManager()
    @StateObject var phoneConnectivity = PhoneConnectivityManager()

    @State private var cancellables = Set<AnyCancellable>()

    // Timer that checks partner staleness every 5 minutes
    @State private var stalenessTimer: Timer?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        FirebaseApp.configure()
        // Ensure NotificationManager's raw bool(forKey:) reads get the intended
        // defaults even before SettingsView's @AppStorage properties are accessed.
        UserDefaults.standard.register(defaults: [
            "notif_taps_enabled":      true,
            "notif_spikes_enabled":    true,
            "notif_goodnight_enabled": false
        ])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authManager)
                .environmentObject(healthManager)
                .environmentObject(firebaseManager)
                .modelContainer(sharedModelContainer)
                .onAppear {
                    setup()
                }
                // Cross-wire managers
                .onReceive(firebaseManager.$isPaired) { isPaired in
                    phoneConnectivity.syncPairingState(
                        isPaired: isPaired,
                        roomCode: firebaseManager.roomCode
                    )
                    // Ensure the live activity starts whenever we become paired,
                    // even if startLiveActivity() failed earlier (e.g. settings changed).
                    if isPaired { firebaseManager.startLiveActivity() }
                    // Upload current BPM immediately so partner sees it without waiting
                    // for the next HealthKit reading (which can be minutes away).
                    if isPaired, healthManager.heartRate > 0 {
                        firebaseManager.uploadMyHeartRate(healthManager.heartRate)
                    }
                }
                .onReceive(firebaseManager.$partnerBPM) { bpm in
                    guard bpm > 0 else { return }
                    phoneConnectivity.sendPartnerHeartRate(bpm)
                }
                // Relay my BPM to FirebaseManager so live activity + spike checks work
                .onReceive(healthManager.$heartRate) { bpm in
                    guard bpm > 0 else { return }
                    firebaseManager.checkForSpike(myBPM: bpm)
                }
                // Re-push Watch state whenever app comes to foreground
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        phoneConnectivity.resync()
                        // Refresh push token + notification prefs in RTDB so
                        // Cloud Functions always have current values.
                        firebaseManager.uploadPushInfo()
                    }
                }
                // Tear down the room when the user signs out
                .onChange(of: authManager.user?.uid) { oldUID, newUID in
                    if oldUID != nil, newUID == nil, firebaseManager.isPaired {
                        firebaseManager.unpair()
                    }
                }
        }
    }

    // MARK: - Setup

    private func setup() {
        // Wire managers
        healthManager.firebaseManager   = firebaseManager
        phoneConnectivity.firebaseManager = firebaseManager

        // Route tap → Watch directly from Firebase listener (works when app is backgrounded)
        firebaseManager.onTapReceived = { [weak phoneConnectivity] pattern, message, intervals in
            phoneConnectivity?.sendTapToWatch(pattern: pattern, customMessage: message, customIntervals: intervals)
        }

        // Notifications
        NotificationManager.shared.requestAuthorization()
        NotificationManager.shared.scheduleGoodnightReminder()

        // If already paired on launch (restored from storage), start live activity
        if firebaseManager.isPaired {
            firebaseManager.startLiveActivity()
        }

        // Periodic stale-partner check every 5 minutes
        stalenessTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak firebaseManager] _ in
            firebaseManager?.checkPartnerStaleness()
        }
    }

}
