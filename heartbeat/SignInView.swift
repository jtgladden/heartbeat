import SwiftUI
import AuthenticationServices

struct SignInView: View {

    @EnvironmentObject var authManager: AuthManager
    @State private var pulse = false

    var body: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 0) {
                Spacer()

                // Logo
                ZStack {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 64))
                        .foregroundColor(Theme.partnerHeart)
                        .shadow(color: Theme.partnerHeart.opacity(0.5), radius: 24)
                        .scaleEffect(pulse ? 1.08 : 0.95)
                        .offset(x: 24)

                    Image(systemName: "heart.fill")
                        .font(.system(size: 64))
                        .foregroundColor(Theme.myHeart)
                        .shadow(color: Theme.myHeart.opacity(0.5), radius: 24)
                        .scaleEffect(pulse ? 0.95 : 1.08)
                        .offset(x: -24)
                }
                .frame(height: 100)
                .padding(.bottom, 44)

                Text("HeartSynced")
                    .font(.system(size: 34, weight: .ultraLight))
                    .foregroundColor(Theme.textPrimary)
                    .tracking(6)
                    .padding(.bottom, 10)

                Text("Sign in to continue")
                    .font(.system(size: 15, weight: .light))
                    .foregroundColor(Theme.textSecondary)

                Spacer()

                VStack(spacing: 14) {
                    // Sign in with Apple
                    SignInWithAppleButton(.signIn, onRequest: { request in
                        request.requestedScopes = [.fullName, .email]
                        request.nonce = authManager.prepareAppleSignIn()
                    }, onCompletion: { result in
                        authManager.handleAppleResult(result)
                    })
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    // Sign in with Google
                    Button { authManager.signInWithGoogle() } label: {
                        HStack(spacing: 10) {
                            // Google "G" mark
                            Text("G")
                                .font(.system(size: 18, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.textPrimary)
                            Text("Sign in with Google")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Theme.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.white.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                )
                        )
                    }
                    .buttonStyle(.plain)

                    if let message = authManager.errorMessage {
                        Text(message)
                            .font(.system(size: 12))
                            .foregroundColor(Theme.myHeart)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 56)
            }

            if authManager.isLoading {
                Color.black.opacity(0.45).ignoresSafeArea()
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.4)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}
