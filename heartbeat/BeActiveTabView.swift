import SwiftUI
import UIKit

struct BeActiveTabView: View {
    @EnvironmentObject var firebaseManager: FirebaseManager
    @EnvironmentObject var healthManager: HealthManager
    @AppStorage("heartbeat_haptics_enabled") private var isHeartbeatHapticsEnabled = true
    @AppStorage("touch_haptics_enabled")    private var isTouchHapticsEnabled    = true

    // Sync moment detection: both elevated (>100) for at least 30s
    @State private var syncElevatedSince: Date?
    @State private var lastSyncLogged: Date?

    // Pending tap play — cancelled if a new tap arrives before it fires
    @State private var tapPlayWork: DispatchWorkItem?

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("You", systemImage: "heart.fill") }

            ContentView()
                .tabItem { Label("Them", systemImage: "heart") }

            TouchView()
                .tabItem { Label("Touch", systemImage: "hand.tap.fill") }

            HistoryView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
        }
        .tint(Theme.myHeart)
        // Heartbeat sync — suppressed while a touch pattern is playing
        .onChange(of: firebaseManager.partnerBeatCount) { _, _ in
            if isHeartbeatHapticsEnabled && firebaseManager.receivedTap == nil { lubDub() }
        }
        // Manual tap — delayed to center it in the 3-second suppression window
        .onChange(of: firebaseManager.receivedTap) { _, tap in
            tapPlayWork?.cancel()
            guard isTouchHapticsEnabled, let tap else { return }
            let intervals = firebaseManager.receivedCustomIntervals
            let customDuration = intervals?.last ?? 0.0
            let delay = tap == .custom
                ? max(0, (3.0 - customDuration) / 2.0)
                : tap.centeredDelay(in: 3)
            let work = DispatchWorkItem {
                if tap == .custom, let intervals {
                    TapPattern.playCustomOnPhone(intervals)
                } else {
                    tap.playOnPhone()
                }
            }
            tapPlayWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
        // Sync moment detection — fires when either BPM changes
        .onChange(of: firebaseManager.partnerBPM) { _, _ in checkSyncMoment() }
        .onChange(of: healthManager.heartRate)    { _, _ in checkSyncMoment() }
        // Received tap banner
        .overlay(alignment: .top) {
            if let tap = firebaseManager.receivedTap {
                receivedTapBanner(tap)
            }
        }
    }

    // MARK: - Sync moment detection

    private func checkSyncMoment() {
        let myBPM      = healthManager.heartRate
        let partnerBPM = firebaseManager.partnerBPM
        let bothHigh   = myBPM > 100 && partnerBPM > 100

        if bothHigh {
            if syncElevatedSince == nil {
                syncElevatedSince = Date()
            } else if let since = syncElevatedSince,
                      Date().timeIntervalSince(since) >= 30 {
                // Throttle: only log once every 5 minutes
                if lastSyncLogged == nil || Date().timeIntervalSince(lastSyncLogged!) > 300 {
                    lastSyncLogged = Date()
                    syncElevatedSince = nil
                    firebaseManager.persist(HeartEvent(
                        type: .syncMoment,
                        myBPM: myBPM,
                        partnerBPM: partnerBPM,
                        isSent: false
                    ))
                }
            }
        } else {
            syncElevatedSince = nil
        }
    }

    // MARK: - Received tap banner

    private func receivedTapBanner(_ tap: TapPattern) -> some View {
        HStack(spacing: 10) {
            Image(systemName: tap.icon)
                .foregroundColor(Theme.myHeart)
            Text(tap == .custom
                 ? (firebaseManager.receivedTapMessage ?? tap.receivedLabel)
                 : tap.receivedLabel)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Theme.textPrimary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Theme.myHeart.opacity(0.13))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Theme.myHeart.opacity(0.25), lineWidth: 1)
                )
        )
        .padding(.top, 58)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: - Heartbeat haptic (soft, always-on)

    private func lubDub() {
        let lub = UIImpactFeedbackGenerator(style: .heavy)
        lub.impactOccurred(intensity: 1.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) {
            let dub = UIImpactFeedbackGenerator(style: .light)
            dub.impactOccurred(intensity: 0.6)
        }
    }
}

#Preview {
    BeActiveTabView()
        .environmentObject(HealthManager())
        .environmentObject(FirebaseManager())
}
