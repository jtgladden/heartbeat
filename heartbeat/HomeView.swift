import SwiftUI

struct HomeView: View {

    @EnvironmentObject var healthManager: HealthManager
    @State private var refreshRotation: Double = 0
    @State private var showSettings = false

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {

                HStack {
                    Spacer()
                    Button { showSettings = true } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 20))
                            .foregroundColor(Theme.textDim)
                    }
                }
                .padding(.top, 56)
                .padding(.horizontal, 24)

                Text("you")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .tracking(8)
                    .textCase(.uppercase)
                    .padding(.top, 8)

                Spacer()

                VStack(spacing: 36) {
                    heartIcon(isBeat: healthManager.isBeat, color: Theme.myHeart, size: 85)

                    VStack(spacing: 6) {
                        Text(healthManager.heartRate > 0 ? "\(Int(healthManager.heartRate))" : "—")
                            .font(.system(size: 96, weight: .thin, design: .default))
                            .foregroundColor(Theme.textPrimary)
                            .monospacedDigit()
                            .contentTransition(.numericText())

                        Text("BPM")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Theme.textSecondary)
                            .tracking(5)
                            .textCase(.uppercase)
                    }
                }

                Spacer()

                VStack(spacing: 10) {
                    if healthManager.heartRate == 0 {
                        Text("Wear your Apple Watch")
                            .font(.system(size: 13))
                            .foregroundColor(Theme.textDim)
                    } else if let updated = healthManager.lastUpdated {
                        Text("Updated \(updated, style: .relative) ago")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textDim)
                    }

                    Button {
                        healthManager.fetchLatestHeartRate()
                        withAnimation(.linear(duration: 0.6)) { refreshRotation += 360 }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                                .rotationEffect(.degrees(refreshRotation))
                            Text(healthManager.isRefreshing ? "Refreshing…" : "Refresh")
                        }
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                    }
                    .disabled(healthManager.isRefreshing)
                }
                .padding(.bottom, 52)
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    func heartIcon(isBeat: Bool, color: Color, size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.08))
                .frame(width: isBeat ? size * 2.8 : size * 2.3, height: isBeat ? size * 2.8 : size * 2.3)
                .animation(.easeOut(duration: 0.28), value: isBeat)

            Circle()
                .fill(color.opacity(0.16))
                .frame(width: isBeat ? size * 2.1 : size * 1.85, height: isBeat ? size * 2.1 : size * 1.85)
                .animation(.easeOut(duration: 0.20), value: isBeat)

            Image(systemName: "heart.fill")
                .font(.system(size: size))
                .foregroundColor(color)
                .scaleEffect(isBeat ? 1.18 : 1.0)
                .shadow(color: color.opacity(0.5), radius: isBeat ? 20 : 8)
                .animation(.spring(response: 0.2, dampingFraction: 0.45), value: isBeat)
        }
    }
}

#Preview {
    HomeView().environmentObject(HealthManager())
}
