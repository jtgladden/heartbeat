import Foundation
import FirebaseAuth
import FirebaseCore
import FirebaseDatabase
import GoogleSignIn
import AuthenticationServices
import CryptoKit

struct UserProfile {
    var displayName: String
    var roomCode: String
}

class AuthManager: ObservableObject {

    @Published var user: FirebaseAuth.User?
    @Published var profile: UserProfile?
    @Published var isLoading = false
    @Published var isLoadingProfile = false
    @Published var errorMessage: String?

    private var currentNonce: String?
    private var stateListener: AuthStateDidChangeListenerHandle?
    private let db = Database.database().reference()

    init() {
        user = Auth.auth().currentUser
        stateListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            DispatchQueue.main.async {
                self?.user = user
                if user != nil {
                    self?.loadProfile()
                } else {
                    self?.profile = nil
                }
            }
        }
        if Auth.auth().currentUser != nil { loadProfile() }
    }

    deinit {
        if let handle = stateListener {
            Auth.auth().removeStateDidChangeListener(handle)
        }
    }

    // MARK: - Sign in with Apple

    func prepareAppleSignIn() -> String {
        let nonce = randomNonceString()
        currentNonce = nonce
        return sha256(nonce)
    }

    func handleAppleResult(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let auth):
            guard
                let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                let nonce = currentNonce,
                let tokenData = credential.identityToken,
                let tokenString = String(data: tokenData, encoding: .utf8)
            else {
                errorMessage = "Could not read Apple credential."
                return
            }
            let firebaseCredential = OAuthProvider.appleCredential(
                withIDToken: tokenString,
                rawNonce: nonce,
                fullName: credential.fullName
            )
            signIn(with: firebaseCredential)

        case .failure(let error):
            let nsError = error as NSError
            guard nsError.domain == ASAuthorizationError.errorDomain,
                  nsError.code == ASAuthorizationError.canceled.rawValue else {
                errorMessage = error.localizedDescription
                return
            }
            // User cancelled — not an error worth showing
        }
    }

    // MARK: - Sign in with Google

    func signInWithGoogle() {
        guard let clientID = FirebaseApp.app()?.options.clientID else { return }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        guard
            let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let rootVC = windowScene.windows.first?.rootViewController
        else {
            errorMessage = "Unable to present sign-in."
            return
        }

        isLoading = true
        GIDSignIn.sharedInstance.signIn(withPresenting: rootVC) { [weak self] result, error in
            guard let self else { return }
            if let error {
                DispatchQueue.main.async {
                    self.isLoading = false
                    let nsError = error as NSError
                    if nsError.domain != GIDSignInError.errorDomain ||
                       nsError.code != GIDSignInError.canceled.rawValue {
                        self.errorMessage = error.localizedDescription
                    }
                }
                return
            }
            guard
                let user = result?.user,
                let idToken = user.idToken?.tokenString
            else {
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.errorMessage = "Missing Google token."
                }
                return
            }
            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: user.accessToken.tokenString
            )
            self.signIn(with: credential)
        }
    }

    // MARK: - Sign Out

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
        try? Auth.auth().signOut()
    }

    // MARK: - Profile

    func loadProfile() {
        guard let uid = user?.uid else { return }
        isLoadingProfile = true
        db.child("users").child(uid).observeSingleEvent(of: .value) { [weak self] snapshot in
            guard let self else { return }
            DispatchQueue.main.async {
                self.isLoadingProfile = false
                guard let dict = snapshot.value as? [String: Any],
                      let name = dict["displayName"] as? String,
                      let code = dict["roomCode"] as? String else {
                    self.profile = nil
                    return
                }
                self.profile = UserProfile(displayName: name, roomCode: code)
                UserDefaults.standard.set(true, forKey: "onboarding_complete")
                // Keep my_name in sync with the account display name
                if UserDefaults.standard.string(forKey: "my_name")?.isEmpty != false {
                    UserDefaults.standard.set(name, forKey: "my_name")
                }
            }
        }
    }

    func saveProfile(displayName: String, roomCode: String, completion: @escaping (Bool) -> Void) {
        guard let uid = user?.uid else { return completion(false) }
        let data: [String: Any] = ["displayName": displayName, "roomCode": roomCode]
        db.child("users").child(uid).setValue(data) { [weak self] error, _ in
            DispatchQueue.main.async {
                if error == nil {
                    self?.profile = UserProfile(displayName: displayName, roomCode: roomCode)
                    completion(true)
                } else {
                    completion(false)
                }
            }
        }
    }

    func updateRoomCode(_ newCode: String) {
        guard let uid = user?.uid else { return }
        db.child("users").child(uid).child("roomCode").setValue(newCode)
        profile?.roomCode = newCode
    }

    // MARK: - Shared sign-in path

    private func signIn(with credential: AuthCredential) {
        isLoading = true
        Task {
            do {
                try await Auth.auth().signIn(with: credential)
            } catch {
                DispatchQueue.main.async { self.errorMessage = error.localizedDescription }
            }
            DispatchQueue.main.async { self.isLoading = false }
        }
    }

    // MARK: - Nonce helpers (required for Apple Sign-In + Firebase)

    private func randomNonceString(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length
        while remaining > 0 {
            (0..<16).map { _ in UInt8.random(in: 0...255) }.forEach {
                guard remaining > 0, $0 < charset.count else { return }
                result.append(charset[Int($0)])
                remaining -= 1
            }
        }
        return result
    }

    private func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .compactMap { String(format: "%02x", $0) }
            .joined()
    }
}
