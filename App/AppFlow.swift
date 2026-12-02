import Foundation
import Observation

/// Routes between onboarding and the app. Deliberately linear: sign in, name the goal, invite
/// someone, then you are in. There is no way to reach Today without a partner, because a streak
/// with one person in it is not the product. Solo goals are a separate, explicit choice made
/// later, not a way to skip the invite.
///
/// Runs against either backend. On demo data the partner "accepts" via a debug button; against
/// Supabase the waiting screen watches for a real second member and the invited friend joins
/// with the code (or a `dyad://join/CODE` link).
@MainActor
@Observable
final class AppFlow {
    enum Step: Equatable {
        case welcome
        case goal
        case join
        case waiting
        case active
    }

    private(set) var step: Step = .welcome
    private(set) var user: AuthenticatedUser?
    private(set) var inviteCode: String = ""
    /// Shown on whichever onboarding screen is up when a server call fails.
    private(set) var errorMessage: String?
    private(set) var isBusy = false
    /// A code from an invite link that arrived before the user had signed in.
    private var pendingInviteCode: String?

    private let auth: any AuthProvider
    private let hub: PairingHub
    private var waitingTask: Task<Void, Never>?

    private let onboardedKey = "onboarding.complete"

    var isLive: Bool { AppConfig.usesLiveBackend }

    init(auth: any AuthProvider, hub: PairingHub) {
        self.auth = auth
        self.hub = hub
    }

    func start() async {
        if isLive {
            guard let existing = auth.currentUser, !existing.displayName.isEmpty else {
                step = .welcome
                return
            }
            user = existing
            await routeLive()
            return
        }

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
        errorMessage = nil
        if isLive {
            Task { await routeLive() }
        } else {
            step = .goal
        }
    }

    // MARK: Create

    func setGoal(_ goal: String) async {
        errorMessage = nil
        guard isLive else {
            hub.activeBackend?.startFreshPairing(goal: goal, myName: user?.displayName ?? "You")
            inviteCode = Self.makeInviteCode()
            await hub.active?.reload()
            step = .waiting
            return
        }

        guard let client = Cloud.client else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let pairing = try await LiveDirectory.createPairing(client: client, goal: goal)
            await hub.addLive(pairingID: pairing.id)
            inviteCode = pairing.inviteCode
            step = .waiting
            watchForPartner()
        } catch {
            errorMessage = LiveDirectory.message(for: error)
        }
    }

    // MARK: Join

    func showJoin() {
        errorMessage = nil
        step = .join
    }

    func backToGoal() {
        errorMessage = nil
        step = .goal
    }

    func join(code: String) async {
        guard isLive, let client = Cloud.client else { return }
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            let pairingID = try await LiveDirectory.joinPairing(client: client, code: code)
            await hub.addLive(pairingID: pairingID)
            step = .active
        } catch {
            errorMessage = LiveDirectory.message(for: error)
        }
    }

    /// `dyad://join/ABC123`. Joins straight away if signed in, otherwise after sign-in.
    func handle(url: URL) {
        guard url.scheme == "dyad", url.host == "join" else { return }
        let code = url.lastPathComponent.uppercased()
        guard code.count == 6 else { return }
        if isLive, user != nil, !(user?.displayName.isEmpty ?? true) {
            Task { await join(code: code) }
        } else {
            pendingInviteCode = code
        }
    }

    // MARK: Waiting

    /// The invited partner accepts. Demo only: the live app hears about it from the server.
    func partnerJoined() async {
        hub.activeBackend?.simulatePartnerJoined()
        UserDefaults.standard.set(true, forKey: onboardedKey)
        await hub.active?.reload()
        step = .active
    }

    /// Realtime tells the session when a member row appears; this also re-checks every few
    /// seconds so a dropped socket can never leave someone stuck on this screen.
    private func watchForPartner() {
        waitingTask?.cancel()
        waitingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.step == .waiting else { return }
                if self.hub.active?.partner != nil {
                    self.step = .active
                    return
                }
                try? await Task.sleep(for: .seconds(3))
                await self.hub.active?.reload()
            }
        }
    }

    // MARK: Leaving

    /// Settings > Leave pairing.
    func leavePairing() async {
        guard isLive else {
            replayOnboarding()
            return
        }
        guard
            let client = Cloud.client,
            let pairingID = hub.activeLiveBackend?.pairingID,
            let userID = user.flatMap({ UUID(uuidString: $0.id) })
        else { return }
        do {
            try await LiveDirectory.leavePairing(client: client, pairingID: pairingID, userID: userID)
            hub.removeActive()
            await routeLive()
        } catch {
            errorMessage = LiveDirectory.message(for: error)
        }
    }

    func signOut() {
        waitingTask?.cancel()
        auth.signOut()
        hub.reset()
        user = nil
        inviteCode = ""
        step = .welcome
    }

    /// DEBUG only, so the onboarding run can be filmed more than once.
    func replayOnboarding() {
        if isLive {
            signOut()
            return
        }
        UserDefaults.standard.set(false, forKey: onboardedKey)
        auth.signOut()
        user = nil
        step = .welcome
    }

    // MARK: Live routing

    /// Decides where a signed-in user belongs: an invite link they tapped, a pairing still waiting
    /// on a partner, the app, or creating their first goal.
    private func routeLive() async {
        guard let user, let userID = UUID(uuidString: user.id) else {
            step = .welcome
            return
        }
        do {
            try await hub.loadLive(me: Person(id: userID, displayName: user.displayName))
        } catch {
            errorMessage = LiveDirectory.message(for: error)
        }

        if let code = pendingInviteCode {
            pendingInviteCode = nil
            await join(code: code)
            if step == .active { return }
        }

        guard let session = hub.active else {
            step = .goal
            return
        }
        if session.partner == nil, session.isSolo == false {
            inviteCode = hub.activeLiveBackend?.inviteCode ?? ""
            step = .waiting
            watchForPartner()
        } else {
            step = .active
        }
    }

    /// Six characters, no vowels, so a code read aloud cannot spell anything and cannot be
    /// confused between 0/O or 1/I. Demo only; live codes come from the server.
    private static func makeInviteCode() -> String {
        let alphabet = Array("BCDFGHJKLMNPQRSTVWXYZ23456789")
        return String((0 ..< 6).map { _ in alphabet.randomElement() ?? "X" })
    }
}
