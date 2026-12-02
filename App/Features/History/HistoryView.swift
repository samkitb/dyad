import SwiftUI

/// Every day the two of them showed up, newest first.
///
/// Photo-forward on purpose. The streak number says they did it 47 times; this says what those 47
/// times looked like, which is the part that would actually hurt to lose. It must never regress
/// into a text list.
struct HistoryView: View {
    let session: StreakSession

    /// A sheet rather than a push, because the floating tab bar draws above tab content and would
    /// sit on top of the comment composer.
    @State private var selectedDay: StreakDay?

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(
                    title: "History",
                    subtitle: session.totalDaysCompleted == 1
                        ? "1 day held together"
                        : "\(session.totalDaysCompleted) days held together"
                )

                if session.historyDays.isEmpty {
                    Spacer()
                    emptyState
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: Space.md) {
                            ForEach(session.historyDays) { day in
                                Button {
                                    Haptics.tick()
                                    selectedDay = day
                                } label: {
                                    DayCard(session: session, day: day)
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        .padding(.horizontal, Space.md)
                        // Clears the floating tab bar.
                        .padding(.bottom, Space.xl * 2)
                    }
                }
            }
        }
        .sheet(item: $selectedDay) { day in
            NavigationStack { DayDetailView(session: session, day: day) }
                .tint(Grad.signatureStops[0])
        }
    }

    private var emptyState: some View {
        VStack(spacing: Space.sm) {
            Image(systemName: "photo.stack")
                .font(.system(size: 40, weight: .heavy))
                .foregroundStyle(Palette.textTertiary)
            Text("Nothing here yet")
                .font(Typo.headline(20))
                .foregroundStyle(Palette.textSecondary)
            Text("Check in once and this fills up.")
                .font(Typo.body)
                .foregroundStyle(Palette.textTertiary)
        }
    }
}

/// One day: both sides, side by side, so the comparison is unavoidable.
private struct DayCard: View {
    let session: StreakSession
    let day: StreakDay

    private var mine: CheckIn? { session.checkIn(for: session.me, on: day) }
    private var theirs: CheckIn? { session.checkIn(for: session.partner, on: day) }
    private var isComplete: Bool { mine != nil && theirs != nil }
    private var commentCount: Int { session.comments(on: day).count }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            header

            HStack(spacing: Space.xs) {
                ProofTile(
                    checkIn: mine,
                    name: "You",
                    initial: session.me?.initial ?? "?",
                    stops: Grad.signatureStops
                )
                ProofTile(
                    checkIn: theirs,
                    name: session.partner?.displayName ?? "Them",
                    initial: session.partner?.initial ?? "?",
                    stops: Grad.partnerStops
                )
            }

            if commentCount > 0 {
                HStack(spacing: Space.xs) {
                    Image(systemName: "bubble.left.fill")
                        .font(.system(size: 10, weight: .heavy))
                    Text(commentCount == 1 ? "1 comment" : "\(commentCount) comments")
                        .font(Typo.caption)
                }
                .foregroundStyle(Palette.textTertiary)
            }
        }
        .padding(Space.sm)
        .background(Palette.surface)
        .card(Radius.lg, border: isComplete ? Grad.signatureStops[0].opacity(0.22) : Palette.hairline)
    }

    private var header: some View {
        HStack(spacing: Space.xs) {
            Text(day.friendlyLabel)
                .font(Typo.headline(20))
                .foregroundStyle(Palette.textPrimary)

            Spacer()

            // A day only counts when both showed up, so an incomplete day is worth calling out
            // even in the archive.
            if isComplete {
                Image(systemName: "link")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Grad.signature)
            } else if day == session.today {
                // Today's window is still open until midnight, so it cannot be broken yet.
                Text("IN PROGRESS")
                    .font(Typo.label)
                    .kerning(1.2)
                    .foregroundStyle(Palette.textTertiary)
            } else {
                Text("BROKEN")
                    .font(Typo.label)
                    .kerning(1.2)
                    .foregroundStyle(Palette.danger.opacity(0.9))
            }
        }
    }
}

/// One person's proof for one day, or the hole where it should have been.
private struct ProofTile: View {
    let checkIn: CheckIn?
    let name: String
    let initial: String
    let stops: [Color]

    var body: some View {
        VStack(spacing: Space.xs) {
            ZStack {
                if let proofID = checkIn?.proofID, let image = ProofStore.shared.load(proofID) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if checkIn != nil {
                    Grad.linear(stops).opacity(0.25)
                        .overlay(
                            Text(initial)
                                .font(Typo.display(34))
                                .foregroundStyle(Grad.linear(stops))
                        )
                } else {
                    Palette.surfaceRaised.overlay(
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundStyle(Palette.textTertiary)
                    )
                }
            }
            .frame(height: 140)
            .frame(maxWidth: .infinity)
            .clipped()
            .squircle(Radius.sm)

            VStack(spacing: 2) {
                HStack(spacing: Space.xs) {
                    Text(name.uppercased())
                        .font(Typo.label)
                        .kerning(0.6)
                        .foregroundStyle(Palette.textSecondary)
                    if let checkIn {
                        Text(checkIn.timestamp.shortTime)
                            .font(Typo.caption)
                            .foregroundStyle(Palette.textTertiary)
                    }
                }

                if let note = checkIn?.note, !note.isEmpty {
                    Text(note)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
    }
}

// MARK: - Shared formatting

extension StreakDay {
    /// "Today", "Yesterday", or "Wednesday 12 Aug".
    var friendlyLabel: String {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: parts) else { return description }
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE d MMM"
        return formatter.string(from: date)
    }
}

extension Date {
    var shortTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mma"
        formatter.amSymbol = "am"
        formatter.pmSymbol = "pm"
        return formatter.string(from: self)
    }
}
