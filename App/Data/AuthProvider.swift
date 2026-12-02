import AuthenticationServices
import CryptoKit
import Foundation
import Security

struct AuthenticatedUser: Sendable, Equatable {
    /// Apple's stable user identifier, or a locally generated UUID under the mock.
    let id: String
    let displayName: String
    /// Apple's JWT, forwarded to Supabase `auth.signInWithIdToken`. Nil under the mock.
    let identityToken: String?
    /// The raw nonce that pairs with the hashed one sent to Apple. Supabase needs the raw value
    /// to confirm the token was not replayed.
    let rawNonce: String?
}

/// The seam between the app and whoever vouches for the user's identity.
///
/// Shaped around Apple's own `SignInWithAppleButton`, which owns the presentation and hands back
/// a `Result`. That keeps the button's appearance compliant with Apple's guidelines and means
/// neither provider has to manage an authorization controller.
///
/// `MockAuthProvider` is the default while the Developer Program membership is not in place.
/// `AppleAuthProvider` is the real one. Switching is a single line in `DyadApp`.
@MainActor
protocol AuthProvider: AnyObject {
    var currentUser: AuthenticatedUser? { get }
    /// Whether sign-in has to go through Apple's system sheet.
    ///
    /// False for the mock. A simulator with no iCloud account answers the real flow with a
    /// "Sign in to your Apple Account" system dialog, which is a dead end during development and
    /// would be visible in a demo take. When this is false the welcome screen presents its own
    /// button and calls `signInDirectly()`.
    var usesSystemSignIn: Bool { get }
    /// Configure the request before Apple presents it: scopes, and the hashed nonce.
    func prepare(_ request: ASAuthorizationAppleIDRequest)
    /// Turn Apple's outcome into a signed-in user.
    func completeSignIn(_ result: Result<ASAuthorization, any Error>) async throws -> AuthenticatedUser
    /// Sign in without Apple's sheet. Only valid when `usesSystemSignIn` is false.
    func signInDirectly() async throws -> AuthenticatedUser
    func signOut()
}

enum AuthError: LocalizedError {
    case cancelled
    case missingIdentityToken
    case systemSheetRequired

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Sign in was cancelled."
        case .missingIdentityToken:
            return "Apple did not return an identity token."
        case .systemSheetRequired:
            return "This provider requires Apple's sign-in sheet."
        }
    }
}

/// Shared persistence for the signed-in profile. Apple returns the user's full name exactly once,
/// on the very first authorization, and nil on every one after that, so it has to be written down
/// the first time or it is gone for good.
private enum StoredProfile {
    static func load(idKey: String, nameKey: String, fallbackName: String) -> AuthenticatedUser? {
        let defaults = UserDefaults.standard
        guard let id = defaults.string(forKey: idKey) else { return nil }
        return AuthenticatedUser(
            id: id,
            displayName: defaults.string(forKey: nameKey) ?? fallbackName,
            identityToken: nil,
            rawNonce: nil
        )
    }

    static func save(id: String, name: String, idKey: String, nameKey: String) {
        let defaults = UserDefaults.standard
        defaults.set(id, forKey: idKey)
        defaults.set(name, forKey: nameKey)
    }

    static func clear(idKey: String, nameKey: String) {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: idKey)
        defaults.removeObject(forKey: nameKey)
    }

    static func name(forKey key: String) -> String? {
        UserDefaults.standard.string(forKey: key)
    }
}

// MARK: - Mock

/// Creates a local profile with no account behind it. Everything downstream treats it exactly
/// like a real one, so no screen knows which provider is in use.
///
/// `completeSignIn` deliberately swallows failures. On a machine without the Sign In with Apple
/// entitlement the system flow cannot succeed, and the point of the mock is that the app is still
/// fully usable and demoable anyway.
@MainActor
final class MockAuthProvider: AuthProvider {
    private let idKey = "mock.auth.id"
    private let nameKey = "mock.auth.name"

    private(set) var currentUser: AuthenticatedUser?

    let usesSystemSignIn = false

    /// A real first name rather than "You", so the ring shows a believable initial in every
    /// screenshot. The real provider gets this from Apple.
    private let fallbackName = AppConfig.demoUserName

    init() {
        currentUser = StoredProfile.load(idKey: idKey, nameKey: nameKey, fallbackName: fallbackName)
    }

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName]
    }

    func completeSignIn(_ result: Result<ASAuthorization, any Error>) async throws -> AuthenticatedUser {
        // If Apple did happen to succeed, take the real name. Otherwise fall back.
        var name: String?
        if
            case .success(let authorization) = result,
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential
        {
            name = credential.fullName?.givenName
        }
        return signIn(named: name)
    }

    func signInDirectly() async throws -> AuthenticatedUser {
        signIn(named: nil)
    }

    private func signIn(named name: String?) -> AuthenticatedUser {
        let resolved = name ?? StoredProfile.name(forKey: nameKey) ?? fallbackName
        let id = UserDefaults.standard.string(forKey: idKey) ?? UUID().uuidString
        StoredProfile.save(id: id, name: resolved, idKey: idKey, nameKey: nameKey)

        let user = AuthenticatedUser(id: id, displayName: resolved, identityToken: nil, rawNonce: nil)
        currentUser = user
        return user
    }

    /// Lets onboarding set the name when Apple has not supplied one.
    func updateDisplayName(_ name: String) {
        guard let user = currentUser else { return }
        StoredProfile.save(id: user.id, name: name, idKey: idKey, nameKey: nameKey)
        currentUser = AuthenticatedUser(
            id: user.id,
            displayName: name,
            identityToken: user.identityToken,
            rawNonce: user.rawNonce
        )
    }

    func signOut() {
        StoredProfile.clear(idKey: idKey, nameKey: nameKey)
        currentUser = nil
    }
}

// MARK: - Sign in with Apple

/// Real Sign in with Apple.
///
/// Requires a paid Developer Program membership, the Sign In with Apple capability on the App ID,
/// and the bundle identifier listed in Supabase's Apple provider Client IDs. Native sign-in uses
/// `signInWithIdToken`, so there is no Services ID or `.p8` client secret involved; those belong
/// to the web OAuth redirect flow only.
@MainActor
final class AppleAuthProvider: AuthProvider {
    private let idKey = "apple.auth.id"
    private let nameKey = "apple.auth.name"

    private(set) var currentUser: AuthenticatedUser?
    /// Held between `prepare` and `completeSignIn`; Supabase needs the unhashed value.
    private var pendingRawNonce: String?

    let usesSystemSignIn = true

    func signInDirectly() async throws -> AuthenticatedUser {
        throw AuthError.systemSheetRequired
    }

    init() {
        currentUser = StoredProfile.load(idKey: idKey, nameKey: nameKey, fallbackName: "You")
    }

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let rawNonce = Self.randomNonce()
        pendingRawNonce = rawNonce
        request.requestedScopes = [.fullName, .email]
        // Apple only ever sees the hash. Supabase gets the raw value and checks they match.
        request.nonce = Self.sha256(rawNonce)
    }

    func completeSignIn(_ result: Result<ASAuthorization, any Error>) async throws -> AuthenticatedUser {
        let authorization: ASAuthorization
        switch result {
        case .success(let value):
            authorization = value
        case .failure(let error):
            if let authError = error as? ASAuthorizationError, authError.code == .canceled {
                throw AuthError.cancelled
            }
            throw error
        }

        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let token = String(data: tokenData, encoding: .utf8)
        else {
            throw AuthError.missingIdentityToken
        }

        let name = credential.fullName?.givenName
            ?? StoredProfile.name(forKey: nameKey)
            ?? "You"
        StoredProfile.save(id: credential.user, name: name, idKey: idKey, nameKey: nameKey)

        let user = AuthenticatedUser(
            id: credential.user,
            displayName: name,
            identityToken: token,
            rawNonce: pendingRawNonce
        )
        pendingRawNonce = nil
        currentUser = user
        return user
    }

    func signOut() {
        StoredProfile.clear(idKey: idKey, nameKey: nameKey)
        currentUser = nil
    }

    // MARK: Nonce

    private static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length

        while remaining > 0 {
            var byte: UInt8 = 0
            guard SecRandomCopyBytes(kSecRandomDefault, 1, &byte) == errSecSuccess else { continue }
            // Reject values past the charset length rather than taking a modulo, which would skew
            // the distribution toward the front of the charset.
            guard byte < charset.count else { continue }
            result.append(charset[Int(byte)])
            remaining -= 1
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
