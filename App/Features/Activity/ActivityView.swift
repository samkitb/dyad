import SwiftUI

/// Your Activity: everything across every pairing you are in, newest first.
///
/// Named `ActivityView` rather than `TimelineView` for two reasons: SwiftUI already owns
/// `TimelineView` and shadowing it broke every other file that uses one, and "Activity" is the
/// honest word for what this is.
///
/// Deliberately *not* called a feed anywhere in the UI. Nothing here is public, discoverable, or
/// from a stranger. It is an aggregation of pairings this user is personally part of, and there is
/// no mechanism in the app by which anything else could appear.
struct ActivityView: View {
    let hub: PairingHub

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(
                    title: "Your Activity",
                    subtitle: "\(hub.sessions.count) pairings, everything in one place"
                )

                ScrollView {
                    LazyVStack(spacing: Space.sm) {
                        ForEach(hub.timeline) { event in
                            if event.isMilestone {
                                MilestoneRow(event: event)
                            } else {
                                ActivityRow(event: event)
                            }
                        }
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.xl * 2)
                }
            }
        }
    }
}

/// Milestones are visibly a different class of event: gradient-filled, taller, louder. Same DNA as
/// the shareable cards so the app reads as one product.
private struct MilestoneRow: View {
    let event: TimelineEvent

    var body: some View {
        guard case .rankUp(let tier, let days) = event.kind else { return AnyView(EmptyView()) }

        return AnyView(
            HStack(spacing: Space.sm) {
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 2) {
                    Text(tier.title)
                        .font(Typo.headline(22))
                        .foregroundStyle(.white)
                    Text("\(days) days on \(event.pairingGoal)")
                        .font(Typo.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }

                Spacer(minLength: 0)

                Text(event.date.relativeShort)
                    .font(Typo.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(Space.sm)
            .background(Grad.signature)
            .squircle(Radius.md)
            .shadow(color: Grad.signatureStops[0].opacity(0.3), radius: Space.sm, y: 4)
        )
    }
}

private struct ActivityRow: View {
    let event: TimelineEvent

    var body: some View {
        HStack(spacing: Space.sm) {
            thumbnail

            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(Typo.label)
                    .foregroundStyle(Palette.textPrimary)
                if let detail {
                    Text(detail)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(2)
                }
                Text(event.pairingGoal)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textTertiary)
            }

            Spacer(minLength: 0)

            Text(event.date.relativeShort)
                .font(Typo.caption)
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(Space.sm)
        .background(Palette.surface)
        .card(Radius.md)
    }

    private var stops: [Color] {
        switch event.kind {
        case .checkIn(_, let isMine, _, _), .comment(_, let isMine, _):
            isMine ? Grad.signatureStops : Grad.partnerStops
        case .rankUp:
            Grad.signatureStops
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        ZStack {
            if case .checkIn(_, _, let proofID, _) = event.kind,
               let proofID, let image = ProofStore.shared.load(proofID) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Grad.linear(stops).opacity(0.3)
                Image(systemName: iconName)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Grad.linear(stops))
            }
        }
        .frame(width: Space.xl, height: Space.xl)
        .clipShape(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                .strokeBorder(Grad.linear(stops).opacity(0.5), lineWidth: 1)
        )
    }

    private var iconName: String {
        switch event.kind {
        case .checkIn: "camera.fill"
        case .comment: "bubble.left.fill"
        case .rankUp: "sparkles"
        }
    }

    private var headline: String {
        switch event.kind {
        case .checkIn(let person, let isMine, _, _):
            "\(isMine ? "You" : person) checked in"
        case .comment(let person, let isMine, _):
            "\(isMine ? "You" : person) said"
        case .rankUp(let tier, _):
            tier.title
        }
    }

    private var detail: String? {
        switch event.kind {
        case .checkIn(_, _, _, let note): note
        case .comment(_, _, let text): text
        case .rankUp: nil
        }
    }
}

extension Date {
    /// "2h", "3d", "now". Compact enough to sit at the end of a row.
    var relativeShort: String {
        let seconds = Date().timeIntervalSince(self)
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m" }
        if seconds < 86_400 { return "\(Int(seconds / 3600))h" }
        return "\(Int(seconds / 86_400))d"
    }
}
