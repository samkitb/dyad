import Foundation

struct Person: Identifiable, Hashable, Sendable {
    let id: UUID
    var displayName: String
    /// First initial, shown inside the ring when there's no avatar.
    var initial: String { String(displayName.prefix(1)).uppercased() }
}

struct Pairing: Identifiable, Hashable, Sendable {
    let id: UUID
    /// Free text, whatever the two of them are holding each other to.
    var goal: String
    /// The pairing owns one timezone, set by whoever created it, and both partners share that
    /// day boundary. Two friends in different timezones otherwise disagree about when "today"
    /// ended, and the whole product depends on them agreeing.
    var timeZoneIdentifier: String
    /// Pro feature. What the person who breaks the streak owes.
    var stake: String?
    /// A goal with nobody on the other side. Same rings, same ranks, no reveal and no reactions.
    /// A solo day completes on one check-in rather than two.
    var isSolo: Bool = false
    var createdAt: Date

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? .current
    }
}

struct CheckIn: Identifiable, Hashable, Sendable {
    let id: UUID
    let pairingID: UUID
    let personID: UUID
    /// The streak day this check-in counts for, in the pairing's timezone.
    let day: StreakDay
    let timestamp: Date
    /// Key into `ProofStore` for the photo taken at check-in. Optional because a check-in without
    /// proof is still a valid check-in; the photo is what makes it worth looking at later.
    var proofID: String? = nil
    var note: String? = nil
}

/// Something one of them said about a day. Persistent, unlike `Reaction`: this is the part that
/// is still there tomorrow, and it is where the friendship actually lives.
struct Comment: Identifiable, Hashable, Sendable {
    let id: UUID
    let pairingID: UUID
    let authorID: UUID
    /// The streak day being talked about.
    let day: StreakDay
    let text: String
    let timestamp: Date
}

/// A reaction thrown at your partner's ring. Deliberately not stored anywhere: it exists for
/// about two seconds and then it is gone, which is what makes sending one feel free.
struct Reaction: Identifiable, Hashable, Sendable {
    let id = UUID()
    let emoji: String
    /// Randomised so repeated taps scatter instead of stacking in one column.
    let drift = Double.random(in: -0.5 ... 0.5)
}

/// A calendar date in the pairing's timezone. Deliberately not a `Date`: a streak day is a
/// calendar concept, and comparing `Date`s across a midnight boundary is how off-by-one streak
/// bugs get written.
struct StreakDay: Hashable, Comparable, Sendable, Identifiable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    var id: String { description }

    static func < (lhs: StreakDay, rhs: StreakDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}

/// Owns all day-boundary math for one pairing. Every "is today done", "when does today end",
/// and "did we miss a day" question goes through here so the rules live in exactly one place.
struct PairingClock: Sendable {
    let timeZone: TimeZone

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }

    init(pairing: Pairing) {
        self.timeZone = pairing.timeZone
    }

    init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    func day(for date: Date) -> StreakDay {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return StreakDay(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    func date(startingOf day: StreakDay) -> Date {
        var parts = DateComponents()
        parts.year = day.year
        parts.month = day.month
        parts.day = day.day
        parts.timeZone = timeZone
        return calendar.date(from: parts) ?? Date()
    }

    /// The instant today's window closes. No grace period: midnight is midnight.
    func deadline(after now: Date) -> Date {
        let start = date(startingOf: day(for: now))
        return calendar.date(byAdding: .day, value: 1, to: start) ?? now
    }

    func previousDay(_ day: StreakDay) -> StreakDay {
        let start = date(startingOf: day)
        let earlier = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        return self.day(for: earlier)
    }

    /// Number of whole days between two streak days.
    func daysBetween(_ earlier: StreakDay, _ later: StreakDay) -> Int {
        let a = date(startingOf: earlier)
        let b = date(startingOf: later)
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }
}
