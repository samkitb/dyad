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
    private(set) var backends: [MockBackend] = []
    var activeIndex = 0

    /// One identity across every pairing, so the Timeline can attribute check-ins correctly.
    private let me = Person(id: UUID(), displayName: AppConfig.demoUserName)

    var active: StreakSession? {
        sessions.indices.contains(activeIndex) ? sessions[activeIndex] : sessions.first
    }

    var activeBackend: MockBackend? {
        backends.indices.contains(activeIndex) ? backends[activeIndex] : backends.first
    }

    /// The Timeline only exists once there is more than one pairing to merge. With one pairing it
    /// would just be History with extra steps.
    var hasMultiple: Bool { sessions.count > 1 }

    var pairings: [Pairing] { sessions.compactMap(\.pairing) }

    func start() async {
        guard sessions.isEmpty else { return }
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

    func removeActive() {
        guard sessions.indices.contains(activeIndex), sessions.count > 1 else { return }
        sessions[activeIndex].stop()
        sessions.remove(at: activeIndex)
        backends.remove(at: activeIndex)
        activeIndex = min(activeIndex, sessions.count - 1)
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
