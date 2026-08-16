import SwiftUI

/// The last week at a glance, sitting under the rings on Today.
///
/// Each cell is the two of you as overlapping thumbnails, which reuses the app's mark rather than
/// inventing a new row style. It exists so Today has something to look at on a day you have
/// already checked in, without leaving the screen or turning into a feed.
struct RecentStrip: View {
    let session: StreakSession
    let onSelect: (StreakDay) -> Void

    /// Seven reads as "the week" and fits without the row feeling like a list.
    private let maxDays = 7

    private var days: [StreakDay] {
        Array(session.historyDays.prefix(maxDays))
    }

    var body: some View {
        if !days.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.sm) {
                    ForEach(days) { day in
                        Button {
                            Haptics.tick()
                            onSelect(day)
                        } label: {
                            DayThumb(session: session, day: day)
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(.horizontal, Space.md)
            }
            // Cancels the screen's own horizontal padding so the row can bleed to both edges,
            // which is what makes it read as scrollable rather than as a stranded group.
            .padding(.horizontal, -Space.md)
        }
    }
}

private struct DayThumb: View {
    let session: StreakSession
    let day: StreakDay

    private var mine: CheckIn? { session.checkIn(for: session.me, on: day) }
    private var theirs: CheckIn? { session.checkIn(for: session.partner, on: day) }
    private var isComplete: Bool { session.isSolo ? mine != nil : (mine != nil && theirs != nil) }

    private let size: CGFloat = 34

    var body: some View {
        VStack(spacing: Space.xs) {
            HStack(spacing: -Space.sm) {
                thumb(mine, stops: Grad.signatureStops, initial: session.me?.initial ?? "?")
                    .zIndex(1)
                // A solo goal has one side, so the second thumb would be a permanently empty slot.
                if !session.isSolo {
                    thumb(theirs, stops: Grad.partnerStops, initial: session.partner?.initial ?? "?")
                }
            }

            Text(day.stripLabel)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(isComplete ? Palette.textSecondary : Palette.textTertiary)
        }
        .opacity(isComplete ? 1 : 0.55)
    }

    private func thumb(_ checkIn: CheckIn?, stops: [Color], initial: String) -> some View {
        ZStack {
            if let proofID = checkIn?.proofID, let image = ProofStore.shared.load(proofID) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if checkIn != nil {
                Grad.linear(stops).opacity(0.35)
            } else {
                Palette.surfaceRaised
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(
                checkIn == nil ? AnyShapeStyle(Palette.hairline) : AnyShapeStyle(Grad.linear(stops)),
                lineWidth: 2
            )
        )
        // A ring of canvas between the two so the overlap reads as two objects, not one blob.
        .background(Circle().fill(Palette.canvas).padding(-2))
    }
}

extension StreakDay {
    /// Two-letter weekday, or "TODAY" for the current one.
    var stripLabel: String {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: parts) else { return "" }
        if calendar.isDateInToday(date) { return "TODAY" }
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"
        return formatter.string(from: date).uppercased()
    }
}
