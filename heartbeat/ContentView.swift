import SwiftUI

struct ContentView: View {

    @EnvironmentObject var firebaseManager: FirebaseManager
    @State private var showingUnpairConfirm = false

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {

                // Header
                HStack {
                    Text("them")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSecondary)
                        .tracking(8)
                        .textCase(.uppercase)

                    Spacer()

                    Button { showingUnpairConfirm = true } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(Theme.textDim)
                    }
                }
                .padding(.top, 64)
                .padding(.horizontal, 4)

                Spacer()

                if firebaseManager.partnerBPM > 0 {
                    connectedView
                } else if firebaseManager.partnerConnected {
                    noDataView
                } else {
                    waitingView
                }

                Spacer()

                // Footer
                VStack(spacing: 12) {
                    if let updated = firebaseManager.partnerLastUpdated {
                        Text("Updated \(updated, style: .relative) ago")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textDim)
                    }

                    Button { showingUnpairConfirm = true } label: {
                        Label("Disconnect", systemImage: "personalhotspot.slash")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.myHeart.opacity(0.55))
                    }
                }
                .padding(.bottom, 52)
            }
            .padding(.horizontal, 24)
        }
        .confirmationDialog(
            "Disconnect from this room?",
            isPresented: $showingUnpairConfirm,
            titleVisibility: .visible
        ) {
            Button("Disconnect", role: .destructive) { firebaseManager.unpair() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll both need a new code to reconnect.")
        }
    }

    // MARK: - Connected

    var connectedView: some View {
        VStack(spacing: 36) {
            heartIcon(isBeat: firebaseManager.partnerIsBeat, color: Theme.partnerHeart, size: 85)

            VStack(spacing: 6) {
                Text("\(Int(firebaseManager.partnerBPM))")
                    .font(.system(size: 96, weight: .thin))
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
    }

    // MARK: - Waiting

    var waitingView: some View {
        VStack(spacing: 32) {
            // Soft outline heart
            Image(systemName: "heart")
                .font(.system(size: 72, weight: .ultraLight))
                .foregroundColor(Theme.partnerHeart.opacity(0.35))

            VStack(spacing: 12) {
                Text("Waiting for your partner")
                    .font(.system(size: 17, weight: .light))
                    .foregroundColor(Theme.textSecondary)

                VStack(spacing: 6) {
                    Text("Share this code")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Theme.textDim)
                        .tracking(3)
                        .textCase(.uppercase)

                    Text(firebaseManager.roomCode)
                        .font(.system(size: 36, weight: .thin, design: .monospaced))
                        .foregroundColor(Theme.textPrimary)
                        .tracking(8)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Theme.partnerHeart.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(Theme.partnerHeart.opacity(0.18), lineWidth: 1)
                                )
                        )
                }
            }
        }
    }

    // MARK: - No heart rate data (partner connected but no Watch)

    var noDataView: some View {
        VStack(spacing: 16) {
            Image(systemName: "heart.slash")
                .font(.system(size: 52, weight: .ultraLight))
                .foregroundColor(Theme.partnerHeart.opacity(0.35))

            Text("Partner connected")
                .font(.system(size: 17, weight: .light))
                .foregroundColor(Theme.textSecondary)

            Text("No heart rate data yet")
                .font(.system(size: 13))
                .foregroundColor(Theme.textDim)
        }
    }

    // MARK: - Heart component (same as HomeView)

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
    ContentView().environmentObject(FirebaseManager())
}
