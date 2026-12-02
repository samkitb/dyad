import Foundation
import Observation

/// Owns every pairing the user is in.
///
/// Deliberately a collection of whole `StreakSession`s rather than a multi-pairing session. Every
/// screen already speaks fluent single-session, so going from one pairing to many cost no changes
/// to Today, History, Stats, Wrapped or Settings. The same shape holds for the real backend:
/// one `SupabaseBackend(pairingID:)` per pairing, one session each.
@MainActor
@Observable
final class PairingHub {
    private(set) var sessions: [StreakSession] = []
    private(set) var backends: [any StreakBackend] = []
    var activeIndex = 0

    /// One identity across every pairing, so the Timeline can attribute check-ins correctly.
    /// Under the live backend this becomes the signed-in Supabase user.
    private var me = Person(id: UUID(), displayName: AppConfig.demoUserName)

    var active: StreakSession? {
        sessions.indices.contains(activeIndex) ? sessions[activeIndex] : sessions.first
    }

    /// The active pairing's demo backend. Nil under the live backend, which the demo controls and
    /// the simulated onboarding steps treat as "not available".
    var activeBackend: MockBackend? {
        let index = backends.indices.contains(activeIndex) ? activeIndex : 0
        return backends.indices.contains(index) ? backends[index] as? MockBackend : nil
    }

    var activeLiveBackend: SupabaseBackend? {
        let index = backends.indices.contains(activeIndex) ? activeIndex : 0
        return backends.indices.contains(index) ? backends[index] as? SupabaseBackend : nil
    }

    /// The Timeline only exists once there is more than one pairing to merge. With one pairing it
    /// would just be History with extra steps.
    var hasMultiple: Bool { sessions.count > 1 }

    var pairings: [Pairing] { sessions.compactMap(\.pairing) }

    /// Seeds the demo pairing. The live backend loads real pairings through `loadLive` instead.
    func start() async {
        guard !AppConfig.usesLiveBackend, sessions.isEmpty else { return }
        await add(seed: .gym)
    }

    /// Adding a pairing is the Pro gate. The first one is free forever, because the product needs
    /// two people and taxing the entry point would tax the only thing that grows it.
    @discardableResult
    func add(seed: MockPairingSeed) async -> StreakSession {
        let backend = MockBackend(seed: seed, me: me)
        let session = StreakSession(backend: backend)
        await session.start()
        backends.append(backend)
        sessions.append(session)
        return session
    }

    // MARK: Live

    /// Replaces everything with the signed-in user's real pairings, oldest first.
    func loadLive(me: Person) async throws {
        guard let client = Cloud.client else { return }
        reset()
        self.me = me
        let ids = try await LiveDirectory.myPairingIDs(client: client, userID: me.id)
        for id in ids {
            await addLive(pairingID: id)
        }
    }

    @discardableResult
    func addLive(pairingID: UUID) async -> StreakSession? {
        guard let client = Cloud.client else { return nil }
        if let existing = backends.firstIndex(where: { ($0 as? SupabaseBackend)?.pairingID == pairingID }) {
            activeIndex = existing
            return sessions[existing]
        }
        let backend = SupabaseBackend(pairingID: pairingID, me: me, client: client)
        let session = StreakSession(backend: backend)
        await session.start()
        backends.append(backend)
        sessions.append(session)
        activeIndex = sessions.count - 1
        return session
    }

    /// Drops every session, e.g. on sign-out.
    func reset() {
        for session in sessions { session.stop() }
        for backend in backends { (backend as? SupabaseBackend)?.stop() }
        sessions.removeAll()
        backends.removeAll()
        activeIndex = 0
    }

    func removeActive() {
        guard sessions.indices.contains(activeIndex) else { return }
        // The demo always keeps one pairing on screen; the live app can genuinely have none left,
        // which sends the user back to onboarding.
        guard AppConfig.usesLiveBackend || sessions.count > 1 else { return }
        sessions[activeIndex].stop()
        (backends[activeIndex] as? SupabaseBackend)?.stop()
        sessions.remove(at: activeIndex)
        backends.remove(at: activeIndex)
        activeIndex = max(0, min(activeIndex, sessions.count - 1))
    }

    func select(_ index: Int) {
        guard sessions.indices.contains(index) else { return }
        activeIndex = index
    }

    // MARK: Timeline

    /// Every pairing's activity merged into one reverse-chronological list.
    ///
    /// Personal aggregation, not a feed: it can only ever contain pairings this user is in. There
    /// is no discovery, no following, and nothing here belongs to a stranger.
    var timeline: [TimelineEvent] {
        sessions.flatMap { session -> [TimelineEvent] in
            guard let pairing = session.pairing else { return [] }
            let clock = session.clock

            let checkIns = session.checkIns.map { checkIn in
                TimelineEvent(
                    id: "check-\(checkIn.id)",
                    date: checkIn.timestamp,
                    pairingGoal: pairing.goal,
                    kind: .checkIn(
                        person: session.person(id: checkIn.personID)?.displayName ?? "Someone",
                        isMine: checkIn.personID == session.me?.id,
                        proofID: checkIn.proofID,
                        note: checkIn.note
                    )
                )
            }

            let comments = session.comments.map { comment in
                TimelineEvent(
                    id: "comment-\(comment.id)",
                    date: comment.timestamp,
                    pairingGoal: pairing.goal,
                    kind: .comment(
                        person: session.person(id: comment.authorID)?.displayName ?? "Someone",
                        isMine: comment.authorID == session.me?.id,
                        text: comment.text
                    )
                )
            }

            // Rank-ups are derived rather than stored: walk the completed days forward and note
            // each day the running count crosses a tier threshold.
            var milestones: [TimelineEvent] = []
            var run = 0
            var lastTier = StreakTier.spark
            for day in session.historyDays.reversed() where session.isDayComplete(day) {
                run += 1
                let tier = StreakTier.tier(for: run)
                if tier > lastTier {
                    milestones.append(
                        TimelineEvent(
                            id: "rank-\(pairing.id)-\(tier.rawValue)",
                            // End of that day, so a rank-up sorts above the check-ins that earned it.
                            date: clock.date(startingOf: day).addingTimeInterval(60 * 60 * 23),
                            pairingGoal: pairing.goal,
                            kind: .rankUp(tier: tier, days: run)
                        )
                    )
                    lastTier = tier
                }
            }

            return checkIns + comments + milestones
        }
        .sorted { $0.date > $1.date }
    }
}

/// One thing that happened, in one of your pairings.
struct TimelineEvent: Identifiable {
    enum Kind {
        case checkIn(person: String, isMine: Bool, proofID: String?, note: String?)
        case comment(person: String, isMine: Bool, text: String)
        case rankUp(tier: StreakTier, days: Int)
    }

    let id: String
    let date: Date
    let pairingGoal: String
    let kind: Kind

    var isMilestone: Bool {
        if case .rankUp = kind { return true }
        return false
    }
}
