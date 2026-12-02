import SwiftUI

/// Where a brand new user sits until someone accepts.
///
/// This must never read as an empty account. The user has done everything right and is waiting on
/// a friend, so their ring is already lit, the partner's is a ghost that feels like an invitation
/// rather than an error, and the invite is the only thing asking to be tapped.
struct InviteWaitingView: View {
    let goal: String
    let inviteCode: String
    let myInitial: String
    /// Demo data only. Against the real backend the screen moves on when the partner joins.
    var showsSimulateButton = true
    let onPartnerJoined: () -> Void

    @State private var ghostPulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var inviteMessage: String {
        """
        I started a streak on Dyad: \(goal).

        It only works with two people, and if either of us misses a day we both go back to zero. \
        Join me with code \(inviteCode), or tap dyad://join/\(inviteCode)
        """
    }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer().frame(height: Space.sm)
                rings
                Spacer().frame(height: Space.lg)
                inviteCard
                Spacer()
                shareButton
                #if DEBUG
                if showsSimulateButton { simulateJoinButton }
                #endif
            }
            .padding(.horizontal, Space.md)
            .padding(.bottom, Space.md)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                ghostPulse = true
            }
        }
    }

    private var rings: some View {
        HStack(spacing: Space.md) {
            DyadRing(
                initial: myInitial,
                name: "You",
                isFilled: true,
                stops: Grad.signatureStops
            )

            VStack(spacing: Space.sm) {
                ZStack {
                    Circle()
                        .strokeBorder(
                            Palette.textTertiary.opacity(ghostPulse ? 0.55 : 0.2),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round, dash: [3, 12])
                        )
                        .frame(width: 132, height: 132)

                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundStyle(Palette.textTertiary)
                }

                Text("Waiting")
                    .font(Typo.label)
                    .foregroundStyle(Palette.textTertiary)
                    .textCase(.uppercase)
                    .kerning(0.8)
            }
        }
    }

    private var inviteCard: some View {
        VStack(spacing: Space.sm) {
            VStack(spacing: Space.xs) {
                Text("YOUR GOAL")
                    .font(Typo.label)
                    .kerning(1.6)
                    .foregroundStyle(Palette.textTertiary)
                Text(goal)
                    .font(Typo.headline(22))
                    .foregroundStyle(Palette.textPrimary)
                    .multilineTextAlignment(.center)
            }

            Rectangle().fill(Palette.hairline).frame(height: 1)

            VStack(spacing: Space.xs) {
                Text("INVITE CODE")
                    .font(Typo.label)
                    .kerning(1.6)
                    .foregroundStyle(Palette.textTertiary)
                Text(inviteCode)
                    .font(Typo.display(34))
                    .kerning(3)
                    .foregroundStyle(Grad.signature)
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity)
        .background(Palette.surface)
        .card(Radius.lg)
    }

    private var shareButton: some View {
        ShareLink(item: inviteMessage) {
            HStack(spacing: Space.xs) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .heavy))
                Text("Send the invite").font(Typo.button)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(Grad.signature)
            .squircle(Radius.md)
            .shadow(color: Grad.signatureStops[0].opacity(0.35), radius: Space.md, y: Space.xs)
        }
        .buttonStyle(.pressable)
        .simultaneousGesture(TapGesture().onEnded { Haptics.nudge() })
    }

    #if DEBUG
    /// Without a second device there is no way to complete onboarding in the Simulator, and this
    /// screen would be a dead end during development and filming.
    private var simulateJoinButton: some View {
        Button("Simulate them accepting") {
            Haptics.partnerCheckedIn()
            onPartnerJoined()
        }
        .font(Typo.caption)
        .foregroundStyle(Palette.textTertiary)
        .padding(.top, Space.sm)
    }
    #endif
}
