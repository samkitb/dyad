import SwiftUI

/// The pair's rank. Shared, never individual: there is one streak between two people, so there is
/// one title between them too. Competing with your partner would break the entire premise.
///
/// Progression is expressed in the rings themselves rather than in badges. At 3 days the ring
/// gains an outer orbit, at 21 it starts rotating, at 60 it never stops moving. The reward for
/// showing up is that your ring gets better looking, which is the only trophy this app has.
enum StreakTier: Int, CaseIterable, Comparable, Sendable {
    case spark
    case steady
    case lockedIn
    case forged
    case unbreakable

    static func < (lhs: StreakTier, rhs: StreakTier) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    static func tier(for streak: Int) -> StreakTier {
        switch streak {
        case ..<3: .spark
        case ..<7: .steady
        case ..<21: .lockedIn
        case ..<60: .forged
        default: .unbreakable
        }
    }

    var title: String {
        switch self {
        case .spark: "SPARK"
        case .steady: "STEADY"
        case .lockedIn: "LOCKED IN"
        case .forged: "FORGED"
        case .unbreakable: "UNBREAKABLE"
        }
    }

    /// First day that belongs to this tier.
    var threshold: Int {
        switch self {
        case .spark: 0
        case .steady: 3
        case .lockedIn: 7
        case .forged: 21
        case .unbreakable: 60
        }
    }

    var next: StreakTier? {
        StreakTier(rawValue: rawValue + 1)
    }

    // MARK: Ring appearance

    var lineWidth: CGFloat {
        switch self {
        case .spark: 12
        case .steady: 13
        case .lockedIn: 14
        case .forged: 15
        case .unbreakable: 16
        }
    }

    /// Concentric hairlines drawn outside the main ring. The visible sign of rank.
    var orbitCount: Int {
        switch self {
        case .spark: 0
        case .steady: 1
        case .lockedIn: 1
        case .forged: 2
        case .unbreakable: 3
        }
    }

    /// Orbits rotate from Forged upward, so a long streak is never completely still.
    var orbitsRotate: Bool {
        self >= .forged
    }

    var glowRadius: CGFloat {
        switch self {
        case .spark: 14
        case .steady: 18
        case .lockedIn: 22
        case .forged: 28
        case .unbreakable: 34
        }
    }

    /// How catastrophic the break animation should be. Losing 90 days should not look like
    /// losing 2.
    var shardCount: Int {
        switch self {
        case .spark: 8
        case .steady: 10
        case .lockedIn: 14
        case .forged: 18
        case .unbreakable: 24
        }
    }

    var shardTravel: Double {
        switch self {
        case .spark: 28
        case .steady: 36
        case .lockedIn: 44
        case .forged: 58
        case .unbreakable: 76
        }
    }
}
