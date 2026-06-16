import SwiftUI

struct SettingsView: View {
    @AppStorage("my_name")      private var myName      = ""
    @AppStorage("partner_name") private var partnerName = ""
    @Environment(\.dismiss)     private var dismiss
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var firebaseManager: FirebaseManager
    @State private var isRegenerating = false
    @State private var didCopyCode = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView {
            VStack(spacing: 0) {
                handle

                Text("names")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.45))
                    .tracking(6)
                    .textCase(.uppercase)
                    .padding(.top, 28)
                    .padding(.bottom, 32)

                VStack(spacing: 1) {
                    nameRow(
                        icon: "heart.fill",
                        color: Theme.myHeart,
                        label: "Your name",
                        placeholder: "You",
                        binding: $myName
                    )
                    nameRow(
                        icon: "heart.fill",
                        color: Theme.partnerHeart,
                        label: "Partner's name",
                        placeholder: "Her",
                        binding: $partnerName
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 20)

                Text("Used throughout the app wherever your names appear.")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.25))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 16)

                // Room code
                if let code = authManager.profile?.roomCode {
                    VStack(spacing: 12) {
                        Text("room code")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.35))
                            .tracking(4)
                            .textCase(.uppercase)

                        HStack {
                            Text(code)
                                .font(.system(size: 28, weight: .thin, design: .monospaced))
                                .foregroundColor(.white)
                                .tracking(6)

                            Spacer()

                            Button {
                                UIPasteboard.general.string = code
                                didCopyCode = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { didCopyCode = false }
                            } label: {
                                Image(systemName: didCopyCode ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 14))
                                    .foregroundColor(didCopyCode ? Theme.myHeart : .white.opacity(0.4))
                            }
                            .buttonStyle(.plain)
                            .animation(.easeInOut(duration: 0.15), value: didCopyCode)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.white.opacity(0.05))
                        )
                        .padding(.horizontal, 20)

                        Button {
                            regenerateCode(oldCode: code)
                        } label: {
                            HStack(spacing: 6) {
                                if isRegenerating {
                                    ProgressView().tint(.white.opacity(0.45)).scaleEffect(0.8)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text(isRegenerating ? "Regenerating…" : "Regenerate Code")
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                        .disabled(isRegenerating)

                        Text("Regenerating disconnects your partner and issues a new code.")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.2))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .padding(.top, 28)
                }

                // Debug panel
                VStack(alignment: .leading, spacing: 8) {
                    Text("debug")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.25))
                        .tracking(4)
                        .textCase(.uppercase)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 28)

                    debugRow("My slot",        firebaseManager.mySlot.isEmpty      ? "—" : firebaseManager.mySlot)
                    debugRow("Partner slot",   firebaseManager.partnerSlot.isEmpty ? "—" : firebaseManager.partnerSlot)
                    debugRow("Room code",      firebaseManager.roomCode.isEmpty    ? "—" : firebaseManager.roomCode)
                    debugRow("Writing BPM to", firebaseManager.isPaired ? "room \(firebaseManager.roomCode) slot \(firebaseManager.mySlot)"      : "not paired")
                    debugRow("Listening to",   firebaseManager.isPaired ? "room \(firebaseManager.roomCode) slot \(firebaseManager.partnerSlot)"  : "not paired")
                    debugRow("Last BPM sent",  firebaseManager.lastBPMWritten > 0 ? "\(Int(firebaseManager.lastBPMWritten))" : "—")
                    debugRow("Last BPM rcvd",  firebaseManager.partnerBPM     > 0 ? "\(Int(firebaseManager.partnerBPM))"    : "—")
                    debugRow("Live Activity",  firebaseManager.liveActivityState)
                    Button("Force Start Live Activity") {
                        firebaseManager.startLiveActivity()
                    }
                    .font(.system(size: 11))
                    .foregroundColor(.blue)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 20)

                Spacer()

                Button {
                    dismiss()
                    if firebaseManager.isPaired { firebaseManager.unpair() }
                    authManager.signOut()
                } label: {
                    Text("Sign Out")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.white.opacity(0.05))
                        )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            } // end ScrollView
        }
        .presentationDetents([.large])
        .presentationBackground(.black)
    }

    private func regenerateCode(oldCode: String) {
        isRegenerating = true
        firebaseManager.regenerateRoomCode(oldCode: oldCode) { newCode in
            isRegenerating = false
            guard let newCode else { return }
            authManager.updateRoomCode(newCode)
        }
    }

    private func debugRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(.white.opacity(0.35))
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.7))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var handle: some View {
        Capsule()
            .fill(Color.white.opacity(0.15))
            .frame(width: 36, height: 4)
            .padding(.top, 12)
    }

    private func nameRow(icon: String, color: Color, label: String,
                         placeholder: String, binding: Binding<String>) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(color)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.45))
                    .tracking(1)

                TextField(placeholder, text: binding)
                    .font(.system(size: 17))
                    .foregroundColor(.white)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.words)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.05))
    }
}
