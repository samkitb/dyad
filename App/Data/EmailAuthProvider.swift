import AuthenticationServices
import Foundation
import Observation
import Supabase

/// Real accounts without the paid Apple Developer Program: Supabase emails a six-digit code and
/// the user types it in. Swapping to Sign in with Apple later means pointing `AppleAuthProvider`'s
/// identity token at `client.auth.signInWithIdToken`; nothing downstream changes, because both
/// end in the same Supabase user id.
@MainActor
@Observable
final class EmailAuthProvider: AuthProvider {
    private let client: SupabaseClient
    private let nameKey = "live.auth.name"

    private(set) var currentUser: AuthenticatedUser?
    let usesSystemSignIn = false

    init(client: SupabaseClient) {
        self.client = client
        if let user = client.auth.currentUser {
            currentUser = AuthenticatedUser(
                id: user.id.uuidString,
                displayName: UserDefaults.standard.string(forKey: nameKey) ?? "",
                identityToken: nil,
                rawNonce: nil
            )
        }
    }

    /// The signed-in user's id as the database knows it.
    var userID: UUID? {
        currentUser.flatMap { UUID(uuidString: $0.id) }
    }

    var needsName: Bool {
        currentUser?.displayName.isEmpty ?? false
    }

    // MARK: Email code

    func sendCode(to email: String) async throws {
        try await client.auth.signInWithOTP(email: email.trimmingCharacters(in: .whitespaces).lowercased())
    }

    /// Verifies the code, then looks for an existing profile so a returning user skips the name
    /// step on a new phone.
    func verify(email: String, code: String) async throws -> AuthenticatedUser {
        let response = try await client.auth.verifyOTP(
            email: email.trimmingCharacters(in: .whitespaces).lowercased(),
            token: code.trimmingCharacters(in: .whitespaces),
            type: .email
        )
        let id = response.user.id
        let profiles: [ProfileRow] = (try? await client.from("profiles")
            .select().eq("id", value: id.uuidString).execute().value) ?? []
        let name = profiles.first?.displayName ?? ""
        UserDefaults.standard.set(name, forKey: nameKey)
        let user = AuthenticatedUser(id: id.uuidString, displayName: name, identityToken: nil, rawNonce: nil)
        currentUser = user
        return user
    }

    func saveName(_ name: String) async throws -> AuthenticatedUser {
        guard let userID else { throw AuthError.cancelled }
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        try await client.from("profiles")
            .upsert(ProfileRow(id: userID, displayName: trimmed))
            .execute()
        UserDefaults.standard.set(trimmed, forKey: nameKey)
        let user = AuthenticatedUser(id: userID.uuidString, displayName: trimmed, identityToken: nil, rawNonce: nil)
        currentUser = user
        return user
    }

    // MARK: AuthProvider

    /// Apple's sheet is never shown for email sign-in.
    func prepare(_ request: ASAuthorizationAppleIDRequest) {}

    func completeSignIn(_ result: Result<ASAuthorization, any Error>) async throws -> AuthenticatedUser {
        throw AuthError.systemSheetRequired
    }

    func signInDirectly() async throws -> AuthenticatedUser {
        throw AuthError.systemSheetRequired
    }

    func signOut() {
        UserDefaults.standard.removeObject(forKey: nameKey)
        currentUser = nil
        Task { try? await client.auth.signOut() }
    }
}
