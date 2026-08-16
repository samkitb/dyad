import SwiftUI

/// A short burst from the centre of a ring on check-in.
///
/// Deliberately not a particle engine: 26 shapes on one shared 0→1 progress value, which keeps it
/// smooth on ProMotion and keeps the timing identical on every demo take.
struct ConfettiBurst: View {
    /// Incrementing this replays the burst.
    let trigger: Int

    @State private var progress: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let count = 26
    private let palette: [Color] = Grad.signatureStops + Grad.partnerStops + [.white]

    var body: some View {
        ZStack {
            ForEach(0 ..< count, id: \.self) { index in
                let seed = Self.seed(index)
                let distance = (52 + seed.spread * 78) * progress

                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(palette[index % palette.count])
                    .frame(width: 4 + seed.spread * 4, height: Space.xs + seed.spread * 6)
                    .rotationEffect(.degrees(seed.spin * 360 * progress))
                    .offset(
                        x: cos(seed.angle) * distance,
                        // Gravity: the further along, the more they sag.
                        y: sin(seed.angle) * distance + progress * progress * 46
                    )
                    .opacity(progress > 0 ? (1 - progress) * 1.4 : 0)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in fire() }
    }

    private func fire() {
        guard !reduceMotion else { return }
        progress = 0
        withAnimation(.easeOut(duration: 1.0)) { progress = 1 }
    }

    private static func seed(_ index: Int) -> (angle: Double, spread: Double, spin: Double) {
        let noise = Double((index &* 2654435761) % 1000) / 1000.0
        let noise2 = Double((index &* 40503) % 997) / 997.0
        return (
            angle: (Double(index) / 26.0) * 2 * .pi + noise * 0.35,
            spread: noise,
            spin: noise2 * 2 - 1
        )
    }
}
