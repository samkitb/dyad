import Foundation

/// Everything the app needs from a server.
///
/// `MockBackend` implements this today so the whole app runs with no Supabase project, no Apple
/// Developer account, and no network. `SupabaseBackend` implements the same three methods later
/// against `sm_pairings` / `sm_checkins` plus a Realtime subscription. Swapping them is one line
/// in `DyadApp`; no screen changes.
@MainActor
protocol StreakBackend: AnyObject {
    func loadSnapshot() async throws -> SessionSnapshot
    func recordCheckIn(_ checkIn: CheckIn) async throws
    func postComment(_ comment: Comment) async throws
    /// Reactions themselves stay ephemeral, on purpose: they feel free because they vanish. Only
    /// a per-person tally survives, which is enough for the head-to-head stats.
    func recordReaction(_ emoji: String, from personID: UUID) async throws
    /// Live partner check-ins. Supabase Realtime feeds this; the mock fakes it.
    func partnerCheckIns() -> AsyncStream<CheckIn>
    /// Fires when anything else about the pairing changed remotely (a comment, the partner
    /// joining), so the session knows to re-pull a snapshot.
    func otherChanges() -> AsyncStream<Void>
}

extension StreakBackend {
    /// The mock has no remote side, so nothing else ever changes underneath it.
    func otherChanges() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

struct SessionSnapshot: Sendable {
    var me: Person
    var partner: Person?
    var pairing: Pairing
    var checkIns: [CheckIn]
    var comments: [Comment] = []
    /// Reactions sent, by sender.
    var reactionCounts: [UUID: Int] = [:]
    /// Reactions sent, by emoji. Feeds the Wrapped card's "most-used reaction".
    var reactionEmojiCounts: [String: Int] = [:]
}

/// In-process stand-in for Supabase. Seeds a pairing mid-streak so the app never opens on an
/// empty state, and can push a partner check-in on demand so the "I saw them do it live" moment
/// is filmable without a second device.
/// What one mock pairing is made of. Several `MockBackend`s coexist, one per pairing, which is
/// exactly the shape `SupabaseBackend(pairingID:)` will take. No protocol change was needed to go
/// from one pairing to many.
struct MockPairingSeed {
    var goal: String
    var partnerName: String
    var stake: String?
    var streakLength: Int
    var isSolo: Bool = false

    static let gym = MockPairingSeed(
        goal: "Gym at 7am",
        partnerName: "Alex",
        stake: "Whoever breaks it buys coffee for a month",
        streakLength: 12
    )
    static let reading = MockPairingSeed(
        goal: "Read 20 pages",
        partnerName: "Jordan",
        stake: "Loser buys the next book",
        streakLength: 4
    )
    static let solo = MockPairingSeed(
        goal: "Journal before bed",
        partnerName: "",
        stake: nil,
        streakLength: 7,
        isSolo: true
    )
}

@MainActor
final class MockBackend: StreakBackend {
    private var me: Person
    private let partner: Person
    let seed: MockPairingSeed
    private var pairing: Pairing
    private var checkIns: [CheckIn] = []
    private var comments: [Comment] = []
    private var reactionCounts: [UUID: Int] = [:]
    private var reactionEmojiCounts: [String: Int] = [:]
    private let clock: PairingClock
    /// False between sending an invite and the partner accepting it. Drives the waiting state,
    /// which is the one screen a new user sees before anyone else is involved.
    private(set) var partnerHasJoined = true

    private var continuation: AsyncStream<CheckIn>.Continuation?
    private lazy var stream: AsyncStream<CheckIn> = {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }()

    private var seededStreakLength: Int { seed.streakLength }

    init(seed: MockPairingSeed = .gym, me: Person? = nil, now: Date = Date()) {
        self.seed = seed
        // One person across every pairing they are in, so the Timeline can attribute correctly.
        self.me = me ?? Person(id: UUID(), displayName: AppConfig.demoUserName)
        self.partner = Person(id: UUID(), displayName: seed.partnerName)
        let tz = TimeZone.current
        pairing = Pairing(
            id: UUID(),
            goal: seed.goal,
            timeZoneIdentifier: tz.identifier,
            stake: seed.stake,
            isSolo: seed.isSolo,
            createdAt: now.addingTimeInterval(-60 * 60 * 24 * 30)
        )
        clock = PairingClock(timeZone: tz)
        partnerHasJoined = !seed.isSolo
        seedHistory(now: now, length: seededStreakLength)
        reactionCounts = seed.isSolo ? [:] : [self.me.id: 6, partner.id: 4]
        reactionEmojiCounts = seed.isSolo ? [:] : ["🔥": 5, "👀": 3, "💪": 2]
    }

    /// Both partners checked in every day for the last `length` days, but neither has checked in
    /// today. That is the state the demo starts from.
    private func seedHistory(now: Date, length: Int) {
        var day = clock.previousDay(clock.day(for: now))
        let people = seed.isSolo ? [me] : [me, partner]
        for _ in 0 ..< length {
            for (index, person) in people.enumerated() {
                // Seeded from the date and which partner it is, so the same day always renders
                // the same stand-in image and the feed does not reshuffle on every launch.
                let seed = day.year * 10_000 + day.month * 100 + day.day + index * 7
                checkIns.append(
                    CheckIn(
                        id: UUID(),
                        pairingID: pairing.id,
                        personID: person.id,
                        day: day,
                        // Staggered so the two of them did not check in at the same second.
                        timestamp: clock.date(startingOf: day)
                            .addingTimeInterval(60 * 60 * 7 + Double(index) * 1_900),
                        proofID: ProofStore.syntheticID(seed: seed),
                        // Derived from the date and the person directly. Reusing `seed` here put
                        // the two of them on the same caption, because its +7 offset plus the
                        // index landed exactly on the array's length.
                        note: Self.sampleCaptions[(day.day + index * 3) % Self.sampleCaptions.count]
                    )
                )
            }
            if !seed.isSolo { seedComment(on: day, index: length) }
            day = clock.previousDay(day)
        }
    }

    func loadSnapshot() async throws -> SessionSnapshot {
        SessionSnapshot(
            me: me,
            partner: partnerHasJoined ? partner : nil,
            pairing: pairing,
            checkIns: checkIns,
            comments: comments,
            reactionCounts: reactionCounts,
            reactionEmojiCounts: reactionEmojiCounts
        )
    }

    func postComment(_ comment: Comment) async throws {
        comments.append(comment)
    }

    func recordReaction(_ emoji: String, from personID: UUID) async throws {
        reactionCounts[personID, default: 0] += 1
        reactionEmojiCounts[emoji, default: 0] += 1
    }

    func recordCheckIn(_ checkIn: CheckIn) async throws {
        checkIns.append(checkIn)
    }

    func partnerCheckIns() -> AsyncStream<CheckIn> {
        stream
    }

    /// Captions the seeded history is filled with, so the feed reads like two people talking
    /// rather than like a database.
    private static let sampleCaptions = [
        "barely made it",
        "alarm at 6:20 is evil",
        "legs are done",
        "raining, went anyway",
        "quickest one yet",
        "did NOT want to today",
        "back squat felt good",
        "beat you here",
    ]

    private static let sampleComments = [
        "you look rough",
        "ok showoff",
        "see you tomorrow",
        "this is the last time I let you pick the time",
        "proud of us honestly",
    ]

    /// A comment on roughly every third day, from whichever of them did not post last.
    private func seedComment(on day: StreakDay, index: Int) {
        let key = day.day + day.month
        guard key % 3 == 0 else { return }
        comments.append(
            Comment(
                id: UUID(),
                pairingID: pairing.id,
                authorID: key % 2 == 0 ? partner.id : me.id,
                day: day,
                text: Self.sampleComments[key % Self.sampleComments.count],
                timestamp: clock.date(startingOf: day).addingTimeInterval(60 * 60 * 12)
            )
        )
    }

    // MARK: Onboarding

    /// Called when a new user finishes setup. Starts them genuinely from zero: their own name,
    /// their own goal, no partner, no history.
    func startFreshPairing(goal: String, myName: String) {
        me = Person(id: me.id, displayName: myName)
        pairing.goal = goal
        checkIns.removeAll()
        comments.removeAll()
        partnerHasJoined = false
    }

    /// The invited partner accepts. Their arrival is what turns a waiting screen into the app.
    func simulatePartnerJoined() {
        guard !seed.isSolo else { return }
        partnerHasJoined = true
    }

    // MARK: Demo controls

    /// Pushes a partner check-in through the same path a Realtime event would arrive on, so what
    /// gets filmed is the real code path and not a special case.
    func simulatePartnerCheckIn(now: Date = Date()) {
        let day = clock.day(for: now)
        let checkIn = CheckIn(
            id: UUID(),
            pairingID: pairing.id,
            personID: partner.id,
            day: day,
            timestamp: now,
            proofID: ProofStore.syntheticID(seed: day.year * 10_000 + day.month * 100 + day.day + 7),
            note: "done, your turn"
        )
        checkIns.append(checkIn)
        continuation?.yield(checkIn)
    }

    /// Wipes history so the computed streak falls to zero, reproducing a real miss.
    func simulateMissedDay() {
        checkIns.removeAll()
        comments.removeAll()
    }

    /// Jumps straight to a streak of a given length, so every rank and every severity of break
    /// can be filmed without waiting weeks for the rings to level up.
    func seedStreak(ofLength length: Int, now: Date = Date()) {
        replaceHistory(length: length, now: now)
    }

    /// Puts the seeded streak back after a demo take.
    func resetToSeeded(now: Date = Date()) {
        replaceHistory(length: seededStreakLength, now: now)
    }

    private func replaceHistory(length: Int, now: Date) {
        checkIns.removeAll()
        comments.removeAll()
        partnerHasJoined = !seed.isSolo
        seedHistory(now: now, length: length)
        // Uneven on purpose, so the head-to-head comparison has something to say.
        reactionCounts = [me.id: max(1, length / 2), partner.id: max(1, length / 3)]
        reactionEmojiCounts = ["🔥": max(1, length / 2), "👀": max(1, length / 4), "💪": 1]
    }
}
