import SwiftUI

struct PairingView: View {

    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var firebaseManager: FirebaseManager

    @State private var joinCode = ""
    @State private var joinError: String?
    @State private var isJoining = false
    @State private var didCopyCode = false

    private var myCode: String { authManager.profile?.roomCode ?? "" }

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                header
                    .padding(.top, 64)
                    .padding(.bottom, 40)

                VStack(spacing: 20) {
                    myCodeCard
                    divider
                    joinPanel
                }
                .padding(.horizontal, 28)

                Spacer()
            }
        }
    }

    // MARK: - Header

    var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.fill")
                .font(.system(size: 44))
                .foregroundColor(Theme.myHeart)
                .shadow(color: Theme.myHeart.opacity(0.5), radius: 16)

            Text("Connect with your partner")
                .font(.system(size: 15, weight: .light))
                .foregroundColor(Theme.textSecondary)
        }
    }

    // MARK: - My code card

    var myCodeCard: some View {
        VStack(spacing: 14) {
            Text("Your Room Code")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.textDim)
                .tracking(3)
                .textCase(.uppercase)

            Text(myCode)
                .font(.system(size: 42, weight: .thin, design: .monospaced))
                .foregroundColor(Theme.textPrimary)
                .tracking(10)

            Text("Share this code with your partner")
                .font(.system(size: 12))
                .foregroundColor(Theme.textDim)

            HStack(spacing: 10) {
                // Copy button
                Button {
                    UIPasteboard.general.string = myCode
                    didCopyCode = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { didCopyCode = false }
                } label: {
                    Label(didCopyCode ? "Copied" : "Copy", systemImage: didCopyCode ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(didCopyCode ? Theme.myHeart : Theme.textDim)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(didCopyCode ? Theme.myHeart.opacity(0.12) : Color.white.opacity(0.06))
                                .overlay(Capsule().stroke(
                                    didCopyCode ? Theme.myHeart.opacity(0.25) : Color.white.opacity(0.08),
                                    lineWidth: 1
                                ))
                        )
                }
                .buttonStyle(.plain)
                .animation(.easeInOut(duration: 0.15), value: didCopyCode)

                // Connect as host button
                Button {
                    firebaseManager.activateMyRoom(code: myCode)
                } label: {
                    Text("Connect as Host")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(Theme.myHeart.opacity(0.8))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Theme.myHeart.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Theme.myHeart.opacity(0.14), lineWidth: 1)
                )
        )
    }

    // MARK: - Divider

    var divider: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
            Text("or join theirs").font(.system(size: 12)).foregroundColor(Theme.textDim)
            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
        }
    }

    // MARK: - Join panel

    var joinPanel: some View {
        VStack(spacing: 12) {
            TextField("Partner's code", text: $joinCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.system(size: 28, weight: .light, design: .monospaced))
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.textPrimary)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Theme.partnerHeart.opacity(0.07))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(
                                    joinCode.count == 6
                                        ? Theme.partnerHeart.opacity(0.45)
                                        : Color.white.opacity(0.08),
                                    lineWidth: 1
                                )
                        )
                )
                .onChange(of: joinCode) { _, new in
                    joinCode = String(new.uppercased().prefix(6))
                    joinError = nil
                }

            if let error = joinError {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.myHeart)
                    .multilineTextAlignment(.center)
            }

            Button { attemptJoin() } label: {
                Group {
                    if isJoining {
                        ProgressView().tint(.white)
                    } else {
                        Text("Join Room")
                            .font(.system(size: 16, weight: .semibold))
                    }
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(
                    joinCode.count == 6
                        ? AnyView(Theme.joinGradient)
                        : AnyView(Color.white.opacity(0.06))
                )
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .animation(.easeInOut(duration: 0.15), value: joinCode.count == 6)
            }
            .disabled(joinCode.count < 6 || isJoining)
        }
    }

    // MARK: - Join logic

    private func attemptJoin() {
        guard joinCode != myCode else {
            joinError = "That's your own code — enter your partner's."
            return
        }
        isJoining = true
        joinError = nil
        firebaseManager.joinRoom(code: joinCode) { success in
            isJoining = false
            if !success { joinError = "Room not found — check the code and try again." }
        }
    }
}

#Preview {
    PairingView()
        .environmentObject(FirebaseManager())
        .environmentObject(AuthManager())
}
