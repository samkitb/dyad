import Foundation
import Observation

/// Routes between onboarding and the app. Deliberately linear: sign in, name the goal, invite
/// someone, then you are in. There is no way to reach Today without a partner, because a streak
/// with one person in it is not the product. Solo goals are a separate, explicit choice made
/// later, not a way to skip the invite.
@MainActor
@Observable
final class AppFlow {
    enum Step: Equatable {
        case welcome
        case goal
        case waiting
        case active
    }

    private(set) var step: Step = .welcome
    private(set) var user: AuthenticatedUser?
    private(set) var inviteCode: String = ""

    private let auth: any AuthProvider
    private let hub: PairingHub

    private let onboardedKey = "onboarding.complete"

    init(auth: any AuthProvider, hub: PairingHub) {
        self.auth = auth
        self.hub = hub
    }

    func start() async {
        await hub.start()
        let alreadyOnboarded = UserDefaults.standard.bool(forKey: onboardedKey)
        if let existing = auth.currentUser, alreadyOnboarded {
            user = existing
            step = .active
        } else {
            step = .welcome
        }
    }

    func didSignIn(_ user: AuthenticatedUser) {
        self.user = user
        step = .goal
    }

    func setGoal(_ goal: String) async {
        hub.activeBackend?.startFreshPairing(goal: goal, myName: user?.displayName ?? "You")
        inviteCode = Self.makeInviteCode()
        await hub.active?.reload()
        step = .waiting
    }

    /// The invited partner accepts. This is the moment the app becomes itself.
    func partnerJoined() async {
        hub.activeBackend?.simulatePartnerJoined()
        UserDefaults.standard.set(true, forKey: onboardedKey)
        await hub.active?.reload()
        step = .active
    }

    /// DEBUG only, so the onboarding run can be filmed more than once.
    func replayOnboarding() {
        UserDefaults.standard.set(false, forKey: onboardedKey)
        auth.signOut()
        user = nil
        step = .welcome
    }

    /// Six characters, no vowels, so a code read aloud cannot spell anything and cannot be
    /// confused between 0/O or 1/I.
    private static func makeInviteCode() -> String {
        let alphabet = Array("BCDFGHJKLMNPQRSTVWXYZ23456789")
        return String((0 ..< 6).map { _ in alphabet.randomElement() ?? "X" })
    }
}
