import SwiftUI

/// Something worth showing off. Generated on demand and exported out of the app; never stored,
/// never hosted, never browsable inside Dyad.
enum Milestone: Identifiable, Equatable {
    case rankUp(StreakTier)
    case streakRecord(Int)

    var id: String {
        switch self {
        case .rankUp(let tier): "rank-\(tier.rawValue)"
        case .streakRecord(let days): "record-\(days)"
        }
    }

    var eyebrow: String {
        switch self {
        case .rankUp: "NEW RANK"
        case .streakRecord: "NEW RECORD"
        }
    }

    var headline: String {
        switch self {
        case .rankUp(let tier): tier.title
        case .streakRecord(let days): "\(days) DAYS"
        }
    }

    /// Said to the two of them, not about them. Every milestone here belongs to a pair.
    func blurb(partnerName: String) -> String {
        switch self {
        case .rankUp(let tier):
            switch tier {
            case .spark: "It starts somewhere."
            case .steady: "Three days in. It's a thing now."
            case .lockedIn: "A week. Neither of you has blinked."
            case .forged: "Three weeks. This is just who you are now."
            case .unbreakable: "Sixty days. \(partnerName) is stuck with you."
            }
        case .streakRecord(let days):
            "Longer than the two of you have ever gone. \(days) and counting."
        }
    }
}

/// The card itself, on the shared poster shell so it cannot drift from Wrapped.
struct MilestonePoster: View {
    let milestone: Milestone
    let goal: String
    let partnerName: String
    let highlightProofID: String?

    var body: some View {
        PosterShell(footer: "me and \(partnerName), on Dyad") { unit in
            VStack(alignment: .leading, spacing: unit * 3) {
                Text(milestone.eyebrow)
                    .font(.system(size: unit * 4, weight: .heavy, design: .rounded))
                    .kerning(unit * 0.4)
                    .foregroundStyle(.white.opacity(0.75))

                Text(milestone.headline)
                    .font(.system(size: unit * 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.4)
                    .lineLimit(2)

                Spacer()

                if let highlightProofID, let image = ProofStore.shared.load(highlightProofID) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: unit * 44)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: unit * 6, style: .continuous))
                }

                Spacer()

                Text(milestone.blurb(partnerName: partnerName))
                    .font(.system(size: unit * 5, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)

                Text(goal.uppercased())
                    .font(.system(size: unit * 3, weight: .heavy, design: .rounded))
                    .kerning(unit * 0.3)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

/// What appears the moment a milestone lands. Celebrates, then offers the export. Dismissing it
/// costs nothing, because the card can always be regenerated from Wrapped.
struct MilestoneSheet: View {
    let milestone: Milestone
    let session: StreakSession
    let onDismiss: () -> Void

    @State private var rendered: ShareableImage?
    @State private var appeared = false

    private var poster: some View {
        MilestonePoster(
            milestone: milestone,
            goal: session.pairing?.goal ?? "",
            partnerName: session.partner?.displayName ?? "them",
            highlightProofID: session.historyDays.first
                .flatMap { session.checkIn(for: session.me, on: $0)?.proofID }
        )
    }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: Space.md) {
                Spacer(minLength: Space.sm)

                poster
                    .aspectRatio(PosterShell<EmptyView>.aspect, contentMode: .fit)
                    .squircle(Radius.lg)
                    .shadow(color: Grad.signatureStops[0].opacity(0.3), radius: Space.md, y: Space.xs)
                    .scaleEffect(appeared ? 1 : 0.88)
                    .opacity(appeared ? 1 : 0)

                Spacer(minLength: Space.sm)

                VStack(spacing: Space.xs) {
                    PrimaryButton(title: "Share it", icon: "square.and.arrow.up") {
                        Haptics.success()
                        rendered = PosterExporter.render(poster).map(ShareableImage.init)
                    }
                    Button("Not now", action: onDismiss)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .padding(.horizontal, Space.md)
            .padding(.bottom, Space.md)
        }
        .onAppear {
            Haptics.success()
            withAnimation(Motion.respecting(Motion.bouncy)) { appeared = true }
        }
        .sheet(item: $rendered) { ShareSheet(items: [$0.image]) }
    }
}
