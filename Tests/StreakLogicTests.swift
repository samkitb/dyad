import XCTest
@testable import Dyad

/// The streak rules are the product. Everything else is presentation, so this is where the
/// tests go.
final class StreakLogicTests: XCTestCase {

    // MARK: PairingClock

    func testDayBoundaryUsesPairingTimeZone() {
        let tokyo = PairingClock(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        let newYork = PairingClock(timeZone: TimeZone(identifier: "America/New_York")!)

        // 2026-08-07 22:00 UTC. Already the 8th in Tokyo, still the 7th in New York.
        var parts = DateComponents()
        parts.year = 2026; parts.month = 8; parts.day = 7; parts.hour = 22
        parts.timeZone = TimeZone(identifier: "UTC")!
        let instant = Calendar(identifier: .gregorian).date(from: parts)!

        XCTAssertEqual(tokyo.day(for: instant), StreakDay(year: 2026, month: 8, day: 8))
        XCTAssertEqual(newYork.day(for: instant), StreakDay(year: 2026, month: 8, day: 7))
    }

    func testPreviousDayCrossesMonthBoundary() {
        let clock = PairingClock(timeZone: TimeZone(identifier: "UTC")!)
        let first = StreakDay(year: 2026, month: 8, day: 1)
        XCTAssertEqual(clock.previousDay(first), StreakDay(year: 2026, month: 7, day: 31))
    }

    func testDaysBetweenIsOneForConsecutiveDays() {
        let clock = PairingClock(timeZone: TimeZone(identifier: "UTC")!)
        let a = StreakDay(year: 2026, month: 7, day: 31)
        let b = StreakDay(year: 2026, month: 8, day: 1)
        XCTAssertEqual(clock.daysBetween(a, b), 1)
    }

    // MARK: Streak counting

    @MainActor
    func testStreakCountsConsecutiveDaysWhereBothCheckedIn() async {
        let session = await makeSession(completedDaysEndingYesterday: 5)
        XCTAssertEqual(session.currentStreak, 5)
    }

    @MainActor
    func testStreakIsZeroWhenOnlyOnePersonCheckedIn() async {
        let backend = StubBackend()
        backend.seedOneSidedHistory(days: 5)
        let session = StreakSession(backend: backend)
        await session.start()
        // Five days of solo check-ins is not a streak. Both have to show up.
        XCTAssertEqual(session.currentStreak, 0)
    }

    @MainActor
    func testTodayStillOpenDoesNotBreakTheStreak() async {
        // Nobody has checked in today yet, but yesterday was complete. The window is still open.
        let session = await makeSession(completedDaysEndingYesterday: 3)
        XCTAssertFalse(session.iCheckedInToday)
        XCTAssertEqual(session.currentStreak, 3)
    }

    @MainActor
    func testMissedYesterdayResetsToZero() async {
        let backend = StubBackend()
        // Complete days, but with a hole where yesterday should be.
        backend.seedCompletedHistory(days: 4, skippingMostRecent: true)
        let session = StreakSession(backend: backend)
        await session.start()
        XCTAssertEqual(session.currentStreak, 0)
    }

    @MainActor
    func testCheckingInTodayExtendsTheStreakOnlyAfterPartnerFollows() async {
        let backend = StubBackend()
        backend.seedCompletedHistory(days: 3, skippingMostRecent: false)
        let session = StreakSession(backend: backend)
        await session.start()
        XCTAssertEqual(session.currentStreak, 3)

        await session.checkIn()
        XCTAssertTrue(session.iCheckedInToday)
        // Still 3: today is only complete once the partner checks in too.
        XCTAssertEqual(session.currentStreak, 3)

        backend.addPartnerCheckInToday()
        await session.reload()
        XCTAssertEqual(session.currentStreak, 4)
    }

    /// Regression: the break screen reports `lastNonZeroStreak`, and a day is completed by
    /// whoever checks in second. When that was the partner, the high-water mark never moved and
    /// the break screen announced a number one lower than the streak actually reached.
    @MainActor
    func testPartnerCompletingTheDayRaisesTheRememberedStreak() async {
        let backend = StubBackend()
        backend.seedCompletedHistory(days: 12, skippingMostRecent: false)
        let session = StreakSession(backend: backend)
        await session.start()
        XCTAssertEqual(session.lastNonZeroStreak, 12)

        // I check in first, so today is still incomplete and the streak has not moved.
        await session.checkIn()
        XCTAssertEqual(session.currentStreak, 12)

        // Their check-in completes the day and takes the streak to 13.
        backend.addPartnerCheckInToday()
        await session.reload()
        XCTAssertEqual(session.currentStreak, 13)
        XCTAssertEqual(session.lastNonZeroStreak, 13)
    }

    @MainActor
    func testLongestStreakSurvivesABreak() async {
        let backend = StubBackend()
        backend.seedCompletedHistory(days: 2, skippingMostRecent: false)
        backend.addCompletedDays(count: 6, endingDaysAgo: 10)
        let session = StreakSession(backend: backend)
        await session.start()
        XCTAssertEqual(session.currentStreak, 2)
        XCTAssertEqual(session.longestStreak, 6)
    }

    // MARK: Helpers

    @MainActor
    private func makeSession(completedDaysEndingYesterday days: Int) async -> StreakSession {
        let backend = StubBackend()
        backend.seedCompletedHistory(days: days, skippingMostRecent: false)
        let session = StreakSession(backend: backend)
        await session.start()
        return session
    }
}

/// A backend with no behaviour of its own, so tests control history exactly.
@MainActor
private final class StubBackend: StreakBackend {
    let me = Person(id: UUID(), displayName: "Me")
    let partner = Person(id: UUID(), displayName: "Them")
    let pairing = Pairing(
        id: UUID(),
        goal: "Test goal",
        timeZoneIdentifier: TimeZone.current.identifier,
        stake: nil,
        createdAt: Date()
    )
    var checkIns: [CheckIn] = []

    private var clock: PairingClock { PairingClock(pairing: pairing) }

    func loadSnapshot() async throws -> SessionSnapshot {
        SessionSnapshot(
            me: me,
            partner: partner,
            pairing: pairing,
            checkIns: checkIns,
            comments: comments
        )
    }

    func recordCheckIn(_ checkIn: CheckIn) async throws {
        checkIns.append(checkIn)
    }

    var comments: [Comment] = []

    func postComment(_ comment: Comment) async throws {
        comments.append(comment)
    }

    var reactionCounts: [UUID: Int] = [:]

    func recordReaction(_ emoji: String, from personID: UUID) async throws {
        reactionCounts[personID, default: 0] += 1
    }

    func partnerCheckIns() -> AsyncStream<CheckIn> {
        AsyncStream { $0.finish() }
    }

    /// `days` consecutive complete days ending yesterday (or ending the day before yesterday when
    /// `skippingMostRecent` is set, which leaves the hole that breaks a streak).
    func seedCompletedHistory(days: Int, skippingMostRecent: Bool) {
        var day = clock.previousDay(clock.day(for: Date()))
        if skippingMostRecent { day = clock.previousDay(day) }
        for _ in 0 ..< days {
            append(person: me, on: day)
            append(person: partner, on: day)
            day = clock.previousDay(day)
        }
    }

    func seedOneSidedHistory(days: Int) {
        var day = clock.previousDay(clock.day(for: Date()))
        for _ in 0 ..< days {
            append(person: me, on: day)
            day = clock.previousDay(day)
        }
    }

    func addCompletedDays(count: Int, endingDaysAgo: Int) {
        var day = clock.day(for: Date())
        for _ in 0 ..< endingDaysAgo { day = clock.previousDay(day) }
        for _ in 0 ..< count {
            append(person: me, on: day)
            append(person: partner, on: day)
            day = clock.previousDay(day)
        }
    }

    func addPartnerCheckInToday() {
        append(person: partner, on: clock.day(for: Date()))
    }

    private func append(person: Person, on day: StreakDay) {
        checkIns.append(
            CheckIn(
                id: UUID(),
                pairingID: pairing.id,
                personID: person.id,
                day: day,
                timestamp: clock.date(startingOf: day)
            )
        )
    }
}
