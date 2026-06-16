import SwiftUI

struct OnboardingView: View {
    @AppStorage("onboarding_complete") private var onboardingComplete = false
    @EnvironmentObject var firebaseManager: FirebaseManager
    @EnvironmentObject var healthManager: HealthManager

    @EnvironmentObject var authManager: AuthManager

    @State private var page = 0
    @State private var pulse = false

    // Pairing state (page 2)
    @State private var joinCode = ""
    @State private var joinError: String?
    @State private var isJoining = false
    @State private var didCopyCode = false

    // Tap tutorial state (page 4)
    @State private var didSendTap = false

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                pageView
                    .id(page)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal:   .move(edge: .leading).combined(with: .opacity)
                    ))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                dots
                    .padding(.bottom, 48)
            }
        }
        .animation(.easeInOut(duration: 0.32), value: page)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .onChange(of: firebaseManager.isPaired) { _, isPaired in
            if isPaired && page == 2 { page = 3 }
        }
    }

    // MARK: - Page router

    @ViewBuilder
    var pageView: some View {
        switch page {
        case 0: welcomePage
        case 1: healthPage
        case 2: pairPage
        case 3: watchPage
        case 4: tapPage
        default: EmptyView()
        }
    }

    // MARK: - Page 0: Welcome

    var welcomePage: some View {
        VStack(spacing: 0) {
            Spacer()

            ZStack {
                Image(systemName: "heart.fill")
                    .font(.system(size: 76))
                    .foregroundColor(Theme.partnerHeart)
                    .shadow(color: Theme.partnerHeart.opacity(0.5), radius: 20)
                    .scaleEffect(pulse ? 1.09 : 0.94)
                    .offset(x: 30, y: 0)

                Image(systemName: "heart.fill")
                    .font(.system(size: 76))
                    .foregroundColor(Theme.myHeart)
                    .shadow(color: Theme.myHeart.opacity(0.5), radius: 20)
                    .scaleEffect(pulse ? 0.94 : 1.09)
                    .offset(x: -30, y: 0)
            }
            .frame(height: 120)
            .padding(.bottom, 48)

            Text("heartbeat")
                .font(.system(size: 38, weight: .ultraLight))
                .foregroundColor(Theme.textPrimary)
                .tracking(12)
                .padding(.bottom, 16)

            Text("Feel each other's heartbeat")
                .font(.system(size: 18, weight: .light))
                .foregroundColor(Theme.textSecondary)

            Spacer()

            primaryButton("Get Started") { advance() }
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 32)
    }

    // MARK: - Page 1: HealthKit

    var healthPage: some View {
        VStack(spacing: 0) {
            Spacer()

            Image(systemName: "waveform.path.ecg.rectangle.fill")
                .font(.system(size: 60, weight: .ultraLight))
                .foregroundStyle(LinearGradient(
                    colors: [Theme.myHeart, Theme.partnerHeart],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .padding(.bottom, 40)

            Text("Your heartbeat,\nshared")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.bottom, 20)

            Text("heartbeat reads your heart rate from Apple Watch and shares it with your partner in real time. Your data never leaves your devices except to reach each other.")
                .font(.system(size: 15))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .padding(.horizontal, 8)

            Spacer()

            primaryButton("Allow Health Access") {
                Task {
                    await healthManager.requestHealthAccess()
                    advance()
                }
            }
            .padding(.bottom, 20)
        }
        .padding(.horizontal, 32)
    }

    // MARK: - Page 2: Pair

    var pairPage: some View {
        VStack(spacing: 0) {
            Text("Connect with\nyour partner")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.top, 64)
                .padding(.bottom, 32)

            pairingPanel

            Spacer()
        }
        .padding(.horizontal, 32)
    }

    // MARK: - Page 3: Watch

    var watchPage: some View {
        VStack(spacing: 0) {
            Spacer()

            Image(systemName: "applewatch")
                .font(.system(size: 68, weight: .ultraLight))
                .foregroundColor(Theme.myHeart)
                .shadow(color: Theme.myHeart.opacity(0.4), radius: 24)
                .scaleEffect(pulse ? 1.05 : 1.0)
                .padding(.bottom, 44)

            Text("Put on your\nApple Watch")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.bottom, 20)

            Text("heartbeat syncs your heart rate automatically while you wear your Watch. Both of you feel each other's pulse in real time.")
                .font(.system(size: 15))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .padding(.horizontal, 8)

            Spacer()

            primaryButton("Continue") { advance() }
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 32)
    }

    // MARK: - Page 4: First tap

    var tapPage: some View {
        VStack(spacing: 0) {
            Spacer()

            Text("Try your first tap!")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(Theme.textPrimary)
                .padding(.bottom, 14)

            Text("Send a tap to your partner — they'll feel it on their wrist right now.")
                .font(.system(size: 15))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .padding(.horizontal, 40)
                .padding(.bottom, 48)

            Button {
                guard firebaseManager.isPaired else { return }
                firebaseManager.sendTap(pattern: .love)
                withAnimation { didSendTap = true }
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.partnerHeart.opacity(didSendTap ? 0.20 : 0.08))
                        .frame(width: 190, height: 190)
                    Circle()
                        .fill(Theme.partnerHeart.opacity(didSendTap ? 0.30 : 0.14))
                        .frame(width: 140, height: 140)
                    VStack(spacing: 10) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 40, weight: .thin))
                        Text("Love")
                            .font(.system(size: 14, weight: .light))
                            .tracking(4)
                            .textCase(.uppercase)
                    }
                    .foregroundColor(Theme.partnerHeart)
                }
                .scaleEffect(didSendTap ? 1.06 : 1.0)
                .animation(.spring(response: 0.3, dampingFraction: 0.45), value: didSendTap)
            }
            .buttonStyle(.plain)

            if didSendTap {
                Text("Sent! They'll feel it now.")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
                    .padding(.top, 20)
                    .transition(.opacity)
            }

            Spacer()

            Button { onboardingComplete = true } label: {
                Text(didSendTap ? "Done" : "Skip for now")
                    .font(.system(size: 16, weight: didSendTap ? .semibold : .regular))
                    .foregroundColor(didSendTap ? .white : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(
                        didSendTap
                            ? AnyView(Theme.createGradient)
                            : AnyView(Color.white.opacity(0.06))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .animation(.easeInOut(duration: 0.2), value: didSendTap)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 20)
        }
    }

    // MARK: - Pairing sub-views

    private var myCode: String { authManager.profile?.roomCode ?? "" }

    var pairingPanel: some View {
        VStack(spacing: 20) {
            // My permanent code card
            VStack(spacing: 10) {
                Text("Your Room Code")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Theme.textDim)
                    .tracking(3)
                    .textCase(.uppercase)

                Text(myCode)
                    .font(.system(size: 38, weight: .thin, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
                    .tracking(8)

                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = myCode
                        didCopyCode = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { didCopyCode = false }
                    } label: {
                        Label(didCopyCode ? "Copied" : "Copy", systemImage: didCopyCode ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(didCopyCode ? Theme.myHeart : Theme.textDim)
                    }
                    .buttonStyle(.plain)
                    .animation(.easeInOut(duration: 0.15), value: didCopyCode)

                    Button {
                        firebaseManager.activateMyRoom(code: myCode)
                    } label: {
                        Text("Connect as Host")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Theme.myHeart.opacity(0.8)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Theme.myHeart.opacity(0.07))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.myHeart.opacity(0.14), lineWidth: 1))
            )

            HStack(spacing: 12) {
                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
                Text("or join theirs").font(.system(size: 12)).foregroundColor(Theme.textDim)
                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
            }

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

                Button {
                    attemptJoin()
                } label: {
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
    }

    // MARK: - Helpers

    private func advance() {
        page = min(page + 1, 4)
    }

    private func attemptJoin() {
        isJoining = true
        joinError = nil
        firebaseManager.joinRoom(code: joinCode) { success in
            isJoining = false
            if !success { joinError = "Room not found — check the code and try again." }
        }
    }

    func primaryButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(Theme.createGradient)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    // MARK: - Dot indicator

    var dots: some View {
        HStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { i in
                Capsule()
                    .fill(i == page ? Theme.myHeart : Color.white.opacity(0.18))
                    .frame(width: i == page ? 20 : 6, height: 6)
                    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: page)
            }
        }
        .padding(.top, 16)
    }
}
