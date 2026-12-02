import Foundation
import Observation

/// The single source of truth the UI reads. Owns the streak rules; the views only render them.
@MainActor
@Observable
final class StreakSession {
    enum Phase: Equatable {
        case loading
        case active
        /// The break animation is playing.
        case breaking
        /// Broken, showing the restart prompt.
        case broken
    }

    private(set) var me: Person?
    private(set) var partner: Person?
    private(set) var pairing: Pairing?
    private(set) var checkIns: [CheckIn] = []
    private(set) var comments: [Comment] = []
    private(set) var reactionCounts: [UUID: Int] = [:]
    private(set) var reactionEmojiCounts: [String: Int] = [:]
    private(set) var phase: Phase = .loading

    /// Flips true for a moment when a partner check-in arrives over the live stream, so the ring
    /// can animate and fire a haptic even if the user is just sitting on the screen.
    private(set) var partnerCheckInPulse = false

    private let backend: StreakBackend
    private var observationTask: Task<Void, Never>?
    /// Remembers the streak we had, so a drop to zero can be recognised as a break rather than
    /// as a brand-new pairing, and so the break screen can say what was lost.
    private(set) var lastNonZeroStreak = 0

    /// Set when something worth showing off just happened. Generated on demand and exported; the
    /// app stores nothing about it.
    private(set) var pendingMilestone: Milestone?
    private var seenTier: StreakTier = .spark
    private var bestEverStreak = 0

    init(backend: StreakBackend) {
        self.backend = backend
    }

    /// No `deinit` cleanup: `deinit` is nonisolated under Swift 6 and cannot touch main-actor
    /// state. The session is created once in `DyadApp` and lives for the process, and
    /// `observePartner()` cancels any prior task before starting a new one, so nothing stacks up.
    /// Call this explicitly if a future screen ever owns a shorter-lived session.
    func stop() {
        observationTask?.cancel()
        observationTask = nil
        changesTask?.cancel()
        changesTask = nil
    }

    // MARK: Lifecycle

    func start() async {
        do {
            let snapshot = try await backend.loadSnapshot()
            me = snapshot.me
            partner = snapshot.partner
            pairing = snapshot.pairing
            checkIns = snapshot.checkIns
            comments = snapshot.comments
            reactionCounts = snapshot.reactionCounts
            reactionEmojiCounts = snapshot.reactionEmojiCounts
            rememberStreak()
            phase = .active
            observePartner()
        } catch {
            // Nothing to fall back to yet; the mock backend cannot fail. The Supabase
            // implementation will surface this as an offline banner.
            phase = .active
        }
    }

    /// Re-pulls state from the backend. The demo controls mutate backend history directly, so the
    /// session has to be told to catch up.
    func reload() async {
        guard let snapshot = try? await backend.loadSnapshot() else { return }
        me = snapshot.me
        partner = snapshot.partner
        pairing = snapshot.pairing
        checkIns = snapshot.checkIns
        comments = snapshot.comments
        reactionCounts = snapshot.reactionCounts
        reactionEmojiCounts = snapshot.reactionEmojiCounts
        // Safe after a demo wipe too: `rememberStreak` only ever moves the mark up, so clearing
        // history leaves the pre-break number intact for the break screen to report.
        rememberStreak()
    }

    private func observePartner() {
        observationTask?.cancel()
        changesTask?.cancel()
        observationTask = Task { [weak self] in
            guard let stream = self?.backend.partnerCheckIns() else { return }
            for await checkIn in stream {
                guard let self else { return }
                self.receivePartnerCheckIn(checkIn)
            }
        }
        changesTask = Task { [weak self] in
            guard let stream = self?.backend.otherChanges() else { return }
            for await _ in stream {
                guard let self else { return }
                await self.reload()
            }
        }
    }

    private var changesTask: Task<Void, Never>?

    /// Whether the last attempt to save something to the server failed, so the UI can say so
    /// instead of silently pretending it worked.
    private(set) var lastSyncError: String?

    private func receivePartnerCheckIn(_ checkIn: CheckIn) {
        guard !checkIns.contains(where: { $0.id == checkIn.id }) else { return }
        checkIns.append(checkIn)
        // Their check-in is what completes the day, so this is one of the moments the streak
        // can rise. Forgetting it here made the break screen report a stale number.
        detectMilestone()
        rememberStreak()
        partnerCheckInPulse = true
        Haptics.partnerCheckedIn()
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            self.partnerCheckInPulse = false
        }
    }

    // MARK: Derived state

    var clock: PairingClock {
        PairingClock(timeZone: pairing?.timeZone ?? .current)
    }

    var today: StreakDay {
        clock.day(for: Date())
    }

    /// When today's window closes, in the pairing's timezone.
    var deadline: Date {
        clock.deadline(after: Date())
    }

    func hasCheckedIn(_ person: Person?, on day: StreakDay) -> Bool {
        checkIn(for: person, on: day) != nil
    }

    func checkIn(for person: Person?, on day: StreakDay) -> CheckIn? {
        guard let person else { return nil }
        return checkIns.first { $0.personID == person.id && $0.day == day }
    }

    /// Newest first. Every day either of them checked in, which is what the history feed shows.
    var historyDays: [StreakDay] {
        Array(Set(checkIns.map(\.day))).sorted(by: >)
    }

    /// Both of them showed up. The unit the heatmap is built from.
    func isDayComplete(_ day: StreakDay) -> Bool {
        completedDays.contains(day)
    }

    // MARK: Comments

    /// Oldest first, so a thread reads top to bottom like a conversation.
    func comments(on day: StreakDay) -> [Comment] {
        comments.filter { $0.day == day }.sorted { $0.timestamp < $1.timestamp }
    }

    func person(id: UUID) -> Person? {
        if me?.id == id { return me }
        if partner?.id == id { return partner }
        return nil
    }

    func postComment(_ text: String, on day: StreakDay) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let me, let pairing else { return }
        let comment = Comment(
            id: UUID(),
            pairingID: pairing.id,
            authorID: me.id,
            day: day,
            text: trimmed,
            timestamp: Date()
        )
        comments.append(comment)
        Haptics.tick()
        try? await backend.postComment(comment)
    }

    var iCheckedInToday: Bool { hasCheckedIn(me, on: today) }
    var partnerCheckedInToday: Bool { hasCheckedIn(partner, on: today) }

    var isSolo: Bool { pairing?.isSolo == true }

    /// A streak day only counts when *both* of them checked in. That is the whole product.
    /// A solo goal is the one exception: there is nobody else to wait for.
    private var completedDays: Set<StreakDay> {
        guard let me else { return [] }
        if isSolo {
            return Set(checkIns.filter { $0.personID == me.id }.map(\.day))
        }
        guard let partner else { return [] }
        var byPerson: [StreakDay: Set<UUID>] = [:]
        for checkIn in checkIns {
            byPerson[checkIn.day, default: []].insert(checkIn.personID)
        }
        return Set(
            byPerson
                .filter { $0.value.contains(me.id) && $0.value.contains(partner.id) }
                .keys
        )
    }

    /// Consecutive completed days ending today, or ending yesterday if today is still open.
    /// If neither today nor yesterday is complete, the streak is gone.
    var currentStreak: Int {
        let completed = completedDays
        guard !completed.isEmpty else { return 0 }
        var cursor = completed.contains(today) ? today : clock.previousDay(today)
        var count = 0
        while completed.contains(cursor) {
            count += 1
            cursor = clock.previousDay(cursor)
        }
        return count
    }

    var longestStreak: Int {
        let completed = completedDays.sorted()
        guard !completed.isEmpty else { return 0 }
        var best = 1
        var run = 1
        for i in 1 ..< completed.count {
            if clock.daysBetween(completed[i - 1], completed[i]) == 1 {
                run += 1
                best = max(best, run)
            } else {
                run = 1
            }
        }
        return best
    }

    var totalDaysCompleted: Int { completedDays.count }

    // MARK: Game state

    /// The pair's shared rank. One streak, one title.
    var tier: StreakTier { .tier(for: currentStreak) }

    /// Days left before the rings level up, or nil at the top tier.
    var daysToNextTier: Int? {
        guard let next = tier.next else { return nil }
        return max(0, next.threshold - currentStreak)
    }

    /// Both of them are in for today. This is the moment the rings interlock.
    var dayIsComplete: Bool {
        iCheckedInToday && partnerCheckedInToday
    }

    func hoursRemaining(now: Date) -> Double {
        max(0, deadline.timeIntervalSince(now) / 3600)
    }

    /// The last few hours before midnight with someone still missing. Everything on screen gets
    /// louder in this state, because this is the only moment the app has any real tension in it.
    func isAtRisk(now: Date) -> Bool {
        guard phase == .active, partner != nil, !dayIsComplete else { return false }
        let hours = hoursRemaining(now: now)
        return hours > 0 && hours <= 3
    }

    // MARK: Reactions

    /// Ephemeral taps sent at your partner's ring. Not persisted; the point is that they happen
    /// in the moment and then they are gone.
    private(set) var reactions: [Reaction] = []

    func sendReaction(_ emoji: String) {
        let reaction = Reaction(emoji: emoji)
        reactions.append(reaction)
        Haptics.nudge()
        if let me {
            reactionCounts[me.id, default: 0] += 1
            reactionEmojiCounts[emoji, default: 0] += 1
            Task { try? await backend.recordReaction(emoji, from: me.id) }
        }
        Task {
            try? await Task.sleep(for: .milliseconds(1800))
            self.reactions.removeAll { $0.id == reaction.id }
        }
    }

    // MARK: Head to head

    /// Times this person posted before the other did, across every day they both showed up.
    func daysCheckedInFirst(_ person: Person?) -> Int {
        guard let person, let me, let partner else { return 0 }
        let other = person.id == me.id ? partner : me
        return completedDays.filter { day in
            guard
                let mine = checkIn(for: person, on: day),
                let theirs = checkIn(for: other, on: day)
            else { return false }
            return mine.timestamp < theirs.timestamp
        }.count
    }

    /// Consecutive days this person checked in, counting days their partner missed.
    ///
    /// The shared streak resets for both, so a per-person streak is only meaningful if it ignores
    /// what the other one did. This is the only definition that says anything the shared number
    /// does not already say.
    func longestSoloRun(_ person: Person?) -> Int {
        guard let person else { return 0 }
        let days = Set(checkIns.filter { $0.personID == person.id }.map(\.day))
        guard !days.isEmpty else { return 0 }
        let sorted = days.sorted()
        var best = 1
        var run = 1
        for i in 1 ..< sorted.count {
            if clock.daysBetween(sorted[i - 1], sorted[i]) == 1 {
                run += 1
                best = max(best, run)
            } else {
                run = 1
            }
        }
        return best
    }

    /// The emoji these two throw at each other most. Nil until anyone has sent one.
    var topReaction: String? {
        reactionEmojiCounts.max { $0.value < $1.value }?.key
    }

    /// This person's own run right now: consecutive days they personally checked in, ending today
    /// or yesterday. Distinct from the shared streak, which needs both of them.
    func currentSoloRun(_ person: Person?) -> Int {
        guard let person else { return 0 }
        let days = Set(checkIns.filter { $0.personID == person.id }.map(\.day))
        guard !days.isEmpty else { return 0 }
        var cursor = days.contains(today) ? today : clock.previousDay(today)
        var count = 0
        while days.contains(cursor) {
            count += 1
            cursor = clock.previousDay(cursor)
        }
        return count
    }

    /// Their most recent check-in on any day, for the "last seen" line.
    func mostRecentCheckIn(for person: Person?) -> CheckIn? {
        guard let person else { return nil }
        return checkIns
            .filter { $0.personID == person.id }
            .max { $0.timestamp < $1.timestamp }
    }

    func reactionsSent(by person: Person?) -> Int {
        guard let person else { return 0 }
        return reactionCounts[person.id] ?? 0
    }

    // MARK: Actions

    func checkIn(proofID: String? = nil, note: String? = nil) async {
        guard let me, let pairing, !iCheckedInToday else { return }
        let checkIn = CheckIn(
            id: UUID(),
            pairingID: pairing.id,
            personID: me.id,
            day: today,
            timestamp: Date(),
            proofID: proofID,
            note: note
        )
        checkIns.append(checkIn)
        Haptics.success()
        detectMilestone()
        rememberStreak()
        do {
            try await backend.recordCheckIn(checkIn)
            lastSyncError = nil
        } catch {
            // The server is the source of truth. If it refused (offline, or the day rolled over
            // mid-upload), roll back rather than show a check-in the partner will never see.
            checkIns.removeAll { $0.id == checkIn.id }
            lastSyncError = "Couldn't save your check-in. Check your connection and try again."
        }
    }

    func clearSyncError() {
        lastSyncError = nil
    }

    /// The high-water mark of the current streak. Every path that can raise the streak has to
    /// call this, or the break screen reports a number from before the last completed day.
    private func rememberStreak() {
        lastNonZeroStreak = max(lastNonZeroStreak, currentStreak)
        // Loading existing history is not an achievement, so the baseline moves silently here and
        // only genuine check-ins call `detectMilestone`.
        seenTier = max(seenTier, tier)
        bestEverStreak = max(bestEverStreak, currentStreak, longestStreak)
    }

    // MARK: Milestones

    /// Called only from real check-in paths. A rank-up outranks a record when both land at once,
    /// because the rank is the bigger news.
    private func detectMilestone() {
        let current = tier
        if current > seenTier {
            pendingMilestone = .rankUp(current)
        } else if currentStreak > bestEverStreak, currentStreak > 0 {
            pendingMilestone = .streakRecord(currentStreak)
        }
        seenTier = max(seenTier, current)
        bestEverStreak = max(bestEverStreak, currentStreak)
    }

    func clearMilestone() {
        pendingMilestone = nil
    }

    /// Demo only, so the share flow can be shown without waiting weeks for a real milestone.
    func forceMilestone(_ milestone: Milestone) {
        pendingMilestone = milestone
    }

    /// Recognises a break: we used to have a streak and now we don't. Called when the app comes
    /// back to the foreground and after the demo trigger clears history.
    func refreshBreakStateIfNeeded() {
        guard phase == .active else { return }
        if currentStreak == 0 && lastNonZeroStreak > 0 {
            enterBreak()
        } else {
            rememberStreak()
        }
    }

    func enterBreak() {
        guard phase != .breaking, phase != .broken else { return }
        phase = .breaking
        Haptics.streakBroke()
    }

    func finishBreakAnimation() {
        phase = .broken
    }

    /// "Restart Together" resets both sides and puts the pairing back in play from zero.
    func restartTogether() {
        lastNonZeroStreak = 0
        phase = .active
    }
}
