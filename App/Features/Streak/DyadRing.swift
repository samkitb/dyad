import SwiftUI

/// One person's ring. The stroke closing is the check-in, the photo inside is the proof, the
/// orbits around it are rank, and the frosted lock is the blind reveal.
struct DyadRing: View {
    let initial: String
    let name: String
    /// Has this person checked in today.
    let isFilled: Bool
    let stops: [Color]
    var tier: StreakTier = .spark
    /// Today's proof photo.
    var proofID: String?
    /// True while this person's proof must stay hidden. Set on the partner's ring until you have
    /// checked in yourself. You can always see *that* they showed up, never *what* they posted.
    var isLocked: Bool = false
    /// 0 = intact, 1 = fully shattered.
    var breakProgress: Double = 0
    var isPulsing: Bool = false
    var isAtRisk: Bool = false
    var reactions: [Reaction] = []

    @State private var orbitRotation: Double = 0
    @State private var riskPulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let diameter: CGFloat = 132

    private var isBroken: Bool { breakProgress > 0 }
    private var lineWidth: CGFloat { tier.lineWidth }
    /// A locked ring still shows its stroke closed. Hiding that too would remove the pressure
    /// that makes the mechanic work.
    private var showsProof: Bool { isFilled && !isLocked && !isBroken }

    var body: some View {
        VStack(spacing: Space.sm) {
            ZStack {
                orbits
                track
                if isBroken { shatteredArc } else { filledArc }
                center
                reactionLayer
            }
            .frame(width: diameter, height: diameter)
            .scaleEffect(isPulsing ? 1.06 : 1)
            .animation(Motion.respecting(Motion.bouncy), value: isPulsing)

            Text(name)
                .font(Typo.label)
                .foregroundStyle(Palette.textSecondary)
                .textCase(.uppercase)
                .kerning(0.8)
        }
        .onAppear(perform: startAmbientMotion)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(accessibilityState)
    }

    private var accessibilityState: String {
        if isBroken { return "Streak broken" }
        if isFilled && isLocked { return "Checked in, hidden until you check in" }
        if isFilled { return "Checked in today" }
        return isAtRisk ? "Not checked in, time running out" : "Not checked in yet"
    }

    // MARK: Rank

    /// One hairline orbit per rank earned, rotating from Forged upward so a long streak is never
    /// completely still.
    private var orbits: some View {
        ZStack {
            ForEach(0 ..< tier.orbitCount, id: \.self) { index in
                Circle()
                    .strokeBorder(
                        Grad.linear(stops).opacity(isBroken ? 0 : 0.35 - Double(index) * 0.08),
                        style: StrokeStyle(
                            lineWidth: 1.5,
                            dash: index.isMultiple(of: 2) ? [] : [2, 7]
                        )
                    )
                    .padding(-CGFloat(index + 1) * 9)
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? orbitRotation : -orbitRotation))
            }
        }
        .animation(Motion.standard, value: tier)
    }

    /// At risk, the track keeps its neutral colour and gains a pulsing red halo instead of turning
    /// red outright. Recolouring the stroke made both rings read as identical red circles at
    /// exactly the moment you most need to tell whose is whose.
    private var track: some View {
        Circle()
            .stroke(Palette.ringTrack, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .padding(lineWidth / 2)
            .shadow(
                color: isAtRisk && !isFilled ? Palette.danger.opacity(riskPulse ? 0.75 : 0.2) : .clear,
                radius: riskPulse ? Space.sm : Space.xs
            )
            .opacity(1 - breakProgress * 0.75)
            .animation(Motion.standard, value: isAtRisk)
    }

    private var filledArc: some View {
        Circle()
            .trim(from: 0, to: isFilled ? 1 : 0)
            .stroke(Grad.angular(stops), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .padding(lineWidth / 2)
            .shadow(
                color: stops[0].opacity(isFilled ? 0.55 : 0),
                radius: isPulsing ? tier.glowRadius * 1.4 : tier.glowRadius
            )
            .animation(Motion.respecting(Motion.ringFill), value: isFilled)
    }

    /// Shard count and travel scale with rank, so losing sixty days looks nothing like losing two.
    /// Direction and spin come from the index, so the shatter is chaotic but replays identically.
    private var shatteredArc: some View {
        ZStack {
            ForEach(0 ..< tier.shardCount, id: \.self) { index in
                let span = 1.0 / Double(tier.shardCount)
                let jitter = Self.jitter(index)

                RingArc(startFraction: Double(index) * span, endFraction: Double(index + 1) * span)
                    .stroke(Grad.angular(stops), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .padding(lineWidth / 2)
                    .offset(
                        x: jitter.dx * breakProgress * tier.shardTravel,
                        y: jitter.dy * breakProgress * tier.shardTravel + breakProgress * breakProgress * 60
                    )
                    .rotationEffect(.degrees(jitter.spin * breakProgress * 90))
                    .opacity(1 - breakProgress * 0.85)
            }
        }
    }

    // MARK: Centre

    private var innerDiameter: CGFloat { diameter - lineWidth * 2.4 }

    @ViewBuilder
    private var center: some View {
        Group {
            if let proofID, let image = ProofStore.shared.load(proofID), isFilled, !isBroken {
                proofImage(image)
            } else {
                Text(initial)
                    .font(Typo.display(42))
                    .foregroundStyle(
                        isBroken ? AnyShapeStyle(Palette.textTertiary) : AnyShapeStyle(Grad.linear(stops))
                    )
            }
        }
        .opacity(isBroken ? 1 - breakProgress : 1)
        .offset(y: breakProgress * 26)
        .scaleEffect(1 - breakProgress * 0.2)
    }

    /// Frosted while locked, clear once you have checked in. The blur animates to zero on unlock,
    /// which is the reveal.
    private func proofImage(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: innerDiameter, height: innerDiameter)
            .blur(radius: isLocked ? 18 : 0)
            .overlay {
                if isLocked {
                    ZStack {
                        Circle().fill(.ultraThinMaterial)
                        Image(systemName: "lock.fill")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(Palette.textPrimary.opacity(0.85))
                    }
                    .transition(.opacity)
                }
            }
            .clipShape(Circle())
            .scaleEffect(isLocked ? 0.96 : 1)
            .animation(Motion.respecting(Motion.reveal), value: isLocked)
    }

    private var reactionLayer: some View {
        ZStack {
            ForEach(reactions) { FloatingReaction(reaction: $0) }
        }
        .allowsHitTesting(false)
    }

    private func startAmbientMotion() {
        guard !reduceMotion else { return }
        if tier.orbitsRotate {
            withAnimation(.linear(duration: 26).repeatForever(autoreverses: false)) {
                orbitRotation = 360
            }
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            riskPulse = true
        }
    }

    private static func jitter(_ index: Int) -> (dx: Double, dy: Double, spin: Double) {
        let angle = (Double(index) / 14.0) * 2 * .pi - .pi / 2
        let noise = Double((index &* 2654435761) % 1000) / 1000.0
        let spread = 0.6 + noise * 0.8
        return (cos(angle) * spread, sin(angle) * spread, (noise - 0.5) * 2)
    }
}

/// One reaction rising off a ring and vanishing.
private struct FloatingReaction: View {
    let reaction: Reaction
    @State private var rise = false

    var body: some View {
        Text(reaction.emoji)
            .font(.system(size: 36))
            .scaleEffect(rise ? 1.25 : 0.5)
            .offset(x: reaction.drift * 70, y: rise ? -96 : 6)
            .opacity(rise ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 1.7)) { rise = true } }
    }
}

/// An arc of a circle expressed as a fraction of the way around, starting at 12 o'clock.
struct RingArc: Shape {
    var startFraction: Double
    var endFraction: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: min(rect.width, rect.height) / 2,
            startAngle: .degrees(-90 + 360 * startFraction),
            endAngle: .degrees(-90 + 360 * endFraction),
            clockwise: false
        )
        return path
    }
}
