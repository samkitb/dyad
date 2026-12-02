import SwiftUI

/// The shareable poster.
///
/// Deliberately unlike every other screen in the app: full-bleed gradient instead of a dark
/// canvas, oversized colour-blocked type, no chrome. It has to look finished as a raw screenshot
/// with zero editing, because that is how it will actually travel.
///
/// Generated on demand for any calendar month, so there is no stored "past card" model. Free gets
/// the current month; Pro gets any month behind it.
struct WrappedView: View {
    let session: StreakSession
    var isPro: Bool = false
    var onUpgrade: () -> Void = {}

    @State private var monthsBack = 0
    @State private var rendered: ShareableImage?

    /// 9:16 so the exported image drops straight into a Story with no cropping.
    private var posterAspect: CGFloat { PosterShell<EmptyView>.aspect }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(title: "Wrapped", subtitle: monthLabel)

                ScrollView {
                    VStack(spacing: Space.md) {
                        poster
                            .aspectRatio(posterAspect, contentMode: .fit)
                            .card(Radius.lg, border: .clear)
                            .shadow(color: Grad.signatureStops[0].opacity(0.25), radius: Space.md, y: Space.xs)

                        monthPicker
                        shareButton
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.xl * 2)
                }
            }
        }
        .sheet(item: $rendered) { item in
            ShareSheet(items: [item.image])
        }
    }

    // MARK: Poster

    /// Kept as its own property so `ImageRenderer` can rasterise exactly what is on screen.
    private var poster: some View {
        WrappedPoster(
            monthLabel: monthLabel,
            goal: session.pairing?.goal ?? "",
            longest: session.longestStreak,
            rank: session.tier,
            totalCheckIns: session.checkIns.count,
            topReaction: session.topReaction,
            daysActive: daysActiveInMonth,
            highlight: highlightProofID,
            partnerName: session.partner?.displayName ?? "them"
        )
    }

    private var monthPicker: some View {
        HStack(spacing: Space.xs) {
            Button {
                guard isPro else { return onUpgrade() }
                Haptics.tick()
                withAnimation(Motion.snappy) { monthsBack += 1 }
            } label: {
                Label("Earlier", systemImage: isPro ? "chevron.left" : "lock.fill")
                    .font(Typo.label)
                    .foregroundStyle(isPro ? Palette.textSecondary : Palette.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.sm)
                    .background(Palette.surface)
                    .card(Radius.md)
            }
            .buttonStyle(.pressable)

            Button {
                Haptics.tick()
                withAnimation(Motion.snappy) { monthsBack = max(0, monthsBack - 1) }
            } label: {
                Label("Later", systemImage: "chevron.right")
                    .font(Typo.label)
                    .foregroundStyle(monthsBack == 0 ? Palette.textTertiary : Palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.sm)
                    .background(Palette.surface)
                    .card(Radius.md)
            }
            .buttonStyle(.pressable)
            .disabled(monthsBack == 0)
        }
    }

    private var shareButton: some View {
        PrimaryButton(title: "Share to Story", icon: "square.and.arrow.up") {
            Haptics.success()
            export()
        }
    }

    private func export() {
        rendered = PosterExporter.render(poster).map(ShareableImage.init)
    }

    // MARK: Data for the month in view

    private var monthLabel: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: monthStart)
    }

    private var monthStart: Date {
        let calendar = Calendar(identifier: .gregorian)
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        return calendar.date(byAdding: .month, value: -monthsBack, to: thisMonth) ?? thisMonth
    }

    private var daysActiveInMonth: Int {
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.year, .month], from: monthStart)
        return session.historyDays.filter { $0.year == parts.year && $0.month == parts.month }.count
    }

    /// The most recent proof in the month in view, which is the closest thing to a highlight
    /// without asking the user to pick one.
    private var highlightProofID: String? {
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.year, .month], from: monthStart)
        // Walk back to the latest day that actually has a photo: today is often half-done, and a
        // poster with a hole in the middle reads as broken.
        return session.historyDays
            .lazy
            .filter { $0.year == parts.year && $0.month == parts.month }
            .compactMap {
                self.session.checkIn(for: self.session.me, on: $0)?.proofID
                    ?? self.session.checkIn(for: self.session.partner, on: $0)?.proofID
            }
            .first
    }
}

/// The Wrapped poster, on the shared shell so it cannot drift from the milestone cards.
private struct WrappedPoster: View {
    let monthLabel: String
    let goal: String
    let longest: Int
    let rank: StreakTier
    let totalCheckIns: Int
    let topReaction: String?
    let daysActive: Int
    let highlight: String?
    let partnerName: String

    var body: some View {
        PosterShell(footer: "me and \(partnerName), on Dyad") { unit in
            VStack(alignment: .leading, spacing: unit * 4) {
                Text(monthLabel.uppercased())
                    .font(.system(size: unit * 4, weight: .heavy, design: .rounded))
                    .kerning(unit * 0.4)
                    .foregroundStyle(.white.opacity(0.75))

                Text(goal)
                    .font(.system(size: unit * 9, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)

                Spacer()

                if let highlight, let image = ProofStore.shared.load(highlight) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: unit * 44)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: unit * 6, style: .continuous))
                }

                Spacer()

                HStack(alignment: .bottom, spacing: 0) {
                    PosterStat(value: "\(longest)", label: "LONGEST", unit: unit)
                    PosterStat(value: "\(totalCheckIns)", label: "CHECK-INS", unit: unit)
                    PosterStat(value: "\(daysActive)", label: daysActive == 1 ? "DAY ON" : "DAYS ON", unit: unit)
                    if let topReaction {
                        PosterStat(value: topReaction, label: "MOST SENT", unit: unit, isEmoji: true)
                    }
                }

                Text(rank.title)
                    .font(.system(size: unit * 13, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
        }
    }
}
