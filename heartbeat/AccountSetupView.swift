import SwiftUI

struct AccountSetupView: View {

    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var firebaseManager: FirebaseManager

    @State private var displayName = ""
    @State private var roomCode = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                Text("your account")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .tracking(8)
                    .textCase(.uppercase)
                    .padding(.top, 64)

                Spacer()

                VStack(spacing: 28) {
                    // Name
                    field(label: "Your Name") {
                        TextField("Name", text: $displayName)
                            .font(.system(size: 20, weight: .light))
                            .foregroundColor(Theme.textPrimary)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.words)
                    }

                    // Room code
                    field(label: "Your Room Code") {
                        HStack {
                            Text(roomCode)
                                .font(.system(size: 28, weight: .thin, design: .monospaced))
                                .foregroundColor(Theme.textPrimary)
                                .tracking(8)
                            Spacer()
                            Button {
                                roomCode = firebaseManager.generateCode()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 14))
                                    .foregroundColor(Theme.textDim)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("Share this code with your partner so they can connect to you.")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textDim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)

                    if let msg = errorMessage {
                        Text(msg)
                            .font(.system(size: 12))
                            .foregroundColor(Theme.myHeart)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 28)

                Spacer()

                Button { save() } label: {
                    Group {
                        if isSaving {
                            ProgressView().tint(.white)
                        } else {
                            Text("Continue")
                                .font(.system(size: 16, weight: .semibold))
                        }
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(
                        displayName.trimmingCharacters(in: .whitespaces).isEmpty
                            ? AnyView(Color.white.opacity(0.06))
                            : AnyView(Theme.createGradient)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .disabled(displayName.trimmingCharacters(in: .whitespaces).isEmpty || isSaving)
                .padding(.horizontal, 28)
                .padding(.bottom, 48)
            }
        }
        .onAppear {
            displayName = authManager.user?.displayName ?? ""
            roomCode = firebaseManager.generateCode()
        }
    }

    // MARK: - Field wrapper

    private func field<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.textDim)
                .tracking(3)
                .textCase(.uppercase)
            content()
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
                )
        }
    }

    // MARK: - Save

    private func save() {
        let name = displayName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        isSaving = true
        errorMessage = nil

        firebaseManager.setupPermanentRoom(code: roomCode) { success in
            guard success else {
                isSaving = false
                errorMessage = "Couldn't create your room. Check your connection and try again."
                return
            }
            authManager.saveProfile(displayName: name, roomCode: roomCode) { success in
                isSaving = false
                if !success {
                    errorMessage = "Couldn't save your profile. Try again."
                }
                // On success, authManager.profile is set → RootView advances automatically
            }
        }
    }
}
