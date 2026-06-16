// RootView.swift
// The top-level view. Switches between the pairing screen and the main app.
// SwiftUI automatically re-renders this when firebaseManager.isPaired changes.

import SwiftUI

struct RootView: View {
    @AppStorage("onboarding_complete") private var onboardingComplete = false
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var firebaseManager: FirebaseManager

    var body: some View {
        if authManager.user == nil {
            SignInView()
        } else if authManager.isLoadingProfile {
            // Brief loading state while we fetch the profile from Firebase
            ZStack {
                AppBackground()
                ProgressView().tint(.white)
            }
        } else if authManager.profile == nil {
            AccountSetupView()
        } else if !onboardingComplete {
            OnboardingView()
        } else if firebaseManager.isPaired {
            BeActiveTabView()
        } else {
            PairingView()
        }
    }
}

#Preview {
    RootView()
        .environmentObject(AuthManager())
        .environmentObject(FirebaseManager())
        .environmentObject(HealthManager())
}
