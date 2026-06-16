import SwiftUI
import WatchKit

// Watch-local color palette (can't share Theme.swift across targets)
private enum WatchTheme {
    static let bg           = Color(red: 0.07, green: 0.06, blue: 0.13)
    static let myHeart      = Color(red: 1.00, green: 0.43, blue: 0.57)  // rose
    static let partnerHeart = Color(red: 0.76, green: 0.52, blue: 0.98)  // lavender
    static let textPrimary  = Color(white: 0.93)
    static let textDim      = Color(white: 0.35)
}

struct WatchView: View {

    @EnvironmentObject var healthManager: WatchHealthManager
    @EnvironmentObject var connectivityManager: WatchConnectivityManager

    var body: some View {
        ZStack {
            WatchTheme.bg.ignoresSafeArea()

            if connectivityManager.isPaired {
                pairedView
            } else {
                unpairedView
            }
        }
        .onOpenURL { _ in
            // Opened from Live Activity widget — app is now in foreground, nothing extra needed
        }
    }

    // MARK: - Paired

    var pairedView: some View {
        VStack(spacing: 2) {
            heartRow(
                isBeat: healthManager.isBeat,
                bpm:    healthManager.heartRate,
                label:  "you",
                color:  WatchTheme.myHeart
            )

            Divider()
                .overlay(Color.white.opacity(0.08))
                .padding(.vertical, 4)

            heartRow(
                isBeat: connectivityManager.partnerIsBeat,
                bpm:    connectivityManager.partnerBPM,
                label:  "them",
                color:  WatchTheme.partnerHeart
            )

            if let tap = connectivityManager.receivedTapName {
                Text(tapLabel(tap))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(WatchTheme.partnerHeart)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(WatchTheme.partnerHeart.opacity(0.15)))
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .padding(.top, 4)
            }

            Spacer()

            Button {
                connectivityManager.toggleHaptics()
                WKInterfaceDevice.current().play(.click)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: connectivityManager.isHapticEnabled ? "waveform" : "waveform.slash")
                    Text(connectivityManager.isHapticEnabled ? "Haptics On" : "Off")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(
                    connectivityManager.isHapticEnabled
                        ? WatchTheme.myHeart.opacity(0.85)
                        : WatchTheme.textDim
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
    }

    func heartRow(isBeat: Bool, bpm: Double, label: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "heart.fill")
                .font(.system(size: 14))
                .foregroundColor(color)
                .shadow(color: color.opacity(isBeat ? 0.7 : 0.3), radius: isBeat ? 6 : 2)
                .scaleEffect(isBeat ? 1.3 : 1.0)
                .animation(.spring(response: 0.15, dampingFraction: 0.4), value: isBeat)

            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(WatchTheme.textDim)
                .tracking(2)
                .textCase(.uppercase)

            Spacer()

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(bpm > 0 ? "\(Int(bpm))" : "—")
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(WatchTheme.textPrimary)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("BPM")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(WatchTheme.textDim)
                    .tracking(1)
            }
        }
    }

    private func tapLabel(_ pattern: String) -> String {
        // receivedTapName is already resolved to the display string in WatchConnectivityManager
        return pattern
    }

    // MARK: - Unpaired

    var unpairedView: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.fill")
                .font(.system(size: 26))
                .foregroundColor(WatchTheme.myHeart.opacity(0.4))
                .shadow(color: WatchTheme.myHeart.opacity(0.3), radius: 8)

            Text("Open heartbeat on your iPhone to connect")
                .font(.system(size: 12, weight: .light))
                .foregroundColor(WatchTheme.textDim)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}
