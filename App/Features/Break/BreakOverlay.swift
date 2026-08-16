import SwiftUI

/// What lands the moment both rings finish shattering.
///
/// Tone matters more than anything else here. The app has just taken something away from two
/// people who mostly did the right thing, so the copy is warm, slightly funny, and points them at
/// each other rather than at themselves. Nothing on this screen scolds.
struct BreakOverlay: View {
    let lostStreak: Int
    let lostTier: StreakTier
    let partnerName: String
    let onRestart: () -> Void

    @State private var appeared = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            card
            PrimaryButton(title: "Restart Together", icon: "arrow.clockwise", action: onRestart)
                .padding(.top, Space.sm)
        }
        .padding(.horizontal, Space.md)
        .padding(.bottom, Space.lg)
        .onAppear {
            withAnimation(Motion.respecting(Motion.bouncy.delay(0.1))) { appeared = true }
        }
    }

    private var card: some View {
        VStack(spacing: Space.sm) {
            // Ash, not gradient. The number is the thing that died; colouring it in the brand
            // gradient would read as a celebration.
            Text("\(lostStreak)")
                .font(Typo.display(64))
                .foregroundStyle(Palette.textTertiary)
                .contentTransition(.numericText(value: Double(lostStreak)))

            Text(lostStreak == 1 ? "DAY, GONE" : "DAYS, GONE")
                .font(Typo.label)
                .kerning(2.4)
                .foregroundStyle(Palette.textSecondary)

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
                .padding(.vertical, Space.xs)

            // Naming the rank they fell from is the one twist of the knife, and it is still
            // affectionate rather than punishing.
            Text("You were \(lostTier.title).")
                .font(Typo.headline(20))
                .foregroundStyle(Palette.textPrimary)

            Text("Somebody slept in. Text \(partnerName), blame each other a bit, then get back on it.")
                .font(Typo.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity)
        .background(Palette.surface)
        .card(Radius.lg)
        .scaleEffect(appeared ? 1 : 0.92)
        .opacity(appeared ? 1 : 0)
    }
}
