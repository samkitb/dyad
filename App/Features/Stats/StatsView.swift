import SwiftUI

/// The accumulation screen: what the two of them have built, plus how they compare.
///
/// Tile weight is deliberately uneven. Current is the hero and matches Today's treatment; Longest
/// and Total sit beneath it, smaller and quieter. Three identical boxes would be the banned
/// default.
struct StatsView: View {
    let session: StreakSession

    /// 15 weeks fits a phone without scrolling and is long enough to show a real pattern.
    private let weeksShown = 15

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(title: "Stats", subtitle: "Everything the two of you have built")

                ScrollView {
                    VStack(spacing: Space.md) {
                        heroTile
                        secondaryTiles
                        heatmapCard
                        headToHeadCard
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.xl * 2)
                }
            }
        }
    }

    private var heroTile: some View {
        VStack(spacing: 0) {
            Text("\(session.currentStreak)")
                .font(Typo.display())
                .foregroundStyle(Grad.signature)
            Text("CURRENT STREAK")
                .font(Typo.label)
                .kerning(2.2)
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.md)
        .background(Palette.surface)
        .card(Radius.lg, border: Grad.signatureStops[0].opacity(0.3))
    }

    private var secondaryTiles: some View {
        HStack(spacing: Space.xs) {
            StatTile(value: "\(session.longestStreak)", label: "LONGEST")
            StatTile(value: "\(session.totalDaysCompleted)", label: "TOTAL DAYS")
        }
    }

    private var heatmapCard: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("THE LAST \(weeksShown * 7) DAYS")
                .font(Typo.label)
                .kerning(1.6)
                .foregroundStyle(Palette.textTertiary)

            heatmap

            HStack(spacing: Space.xs) {
                Text("Missed").font(Typo.caption).foregroundStyle(Palette.textTertiary)
                HStack(spacing: 3) {
                    ForEach(0 ..< 4, id: \.self) { step in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Grad.signature.opacity(0.15 + Double(step) * 0.28))
                            .frame(width: 12, height: 12)
                    }
                }
                Text("Held").font(Typo.caption).foregroundStyle(Palette.textTertiary)
            }
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .card(Radius.lg)
    }

    /// Columns are weeks, rows are days, oldest at the left. Same shape as a contribution graph
    /// because that is the shape people already know how to read, but in the signature gradient
    /// rather than the usual green.
    private var heatmap: some View {
        HStack(spacing: 4) {
            ForEach(0 ..< weeksShown, id: \.self) { week in
                VStack(spacing: 4) {
                    ForEach(0 ..< 7, id: \.self) { weekday in
                        cell(daysAgo: (weeksShown - 1 - week) * 7 + (6 - weekday))
                    }
                }
            }
        }
    }

    private func cell(daysAgo: Int) -> some View {
        let clock = session.clock
        var day = session.today
        for _ in 0 ..< daysAgo { day = clock.previousDay(day) }
        let held = session.isDayComplete(day)

        return RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(held ? AnyShapeStyle(Grad.signature) : AnyShapeStyle(Palette.ringTrack))
            .opacity(held ? 1 : 0.5)
            .frame(width: 14, height: 14)
    }

    /// Friendly comparison, never a leaderboard. Every row is framed so that neither number is a
    /// failure: showing up second is still showing up.
    private var headToHeadCard: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("HEAD TO HEAD")
                .font(Typo.label)
                .kerning(1.6)
                .foregroundStyle(Palette.textTertiary)

            VersusRow(
                label: "First to check in",
                mine: session.daysCheckedInFirst(session.me),
                theirs: session.daysCheckedInFirst(session.partner),
                unit: "days"
            )
            VersusRow(
                label: "Longest personal run",
                mine: session.longestSoloRun(session.me),
                theirs: session.longestSoloRun(session.partner),
                unit: "days"
            )
            VersusRow(
                label: "Reactions sent",
                mine: session.reactionsSent(by: session.me),
                theirs: session.reactionsSent(by: session.partner),
                unit: ""
            )

            Text("Nobody's losing. One of you is just louder.")
                .font(Typo.caption)
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .card(Radius.lg)
    }
}

private struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(Typo.headline(28))
                .foregroundStyle(Palette.textPrimary)
            Text(label)
                .font(Typo.label)
                .kerning(0.8)
                .foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.sm)
        .background(Palette.surface)
        .card(Radius.md)
    }
}

/// A single comparison, drawn as one bar split between the two of them rather than two bars, so
/// it reads as a shared total rather than a race.
private struct VersusRow: View {
    let label: String
    let mine: Int
    let theirs: Int
    let unit: String

    private var total: Int { max(1, mine + theirs) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                Text(label)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(unit.isEmpty ? "\(mine) / \(theirs)" : "\(mine) / \(theirs) \(unit)")
                    .font(Typo.label)
                    .foregroundStyle(Palette.textPrimary)
            }

            GeometryReader { geo in
                HStack(spacing: 2) {
                    Capsule()
                        .fill(Grad.signature)
                        .frame(width: geo.size.width * CGFloat(mine) / CGFloat(total))
                    Capsule()
                        .fill(Grad.partner)
                }
            }
            .frame(height: Space.xs)
        }
    }
}
