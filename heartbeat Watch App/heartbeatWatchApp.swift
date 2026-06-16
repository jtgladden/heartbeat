import SwiftUI

@main
struct heartbeatWatchApp: App {

    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) var appDelegate

    @StateObject var healthManager = WatchHealthManager()
    @StateObject var connectivityManager = WatchConnectivityManager()

    var body: some Scene {
        WindowGroup {
            WatchView()
                .environmentObject(healthManager)
                .environmentObject(connectivityManager)
                .onAppear {
                    // Every new HR reading gets relayed to iPhone,
                    // which uploads it to Firebase on our behalf.
                    healthManager.onHeartRateUpdate = { bpm in
                        connectivityManager.sendHeartRate(bpm)
                    }
                    healthManager.requestAuthorizationAndStart()
                }
        }
    }
}
