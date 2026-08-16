import SwiftUI

/// The pairing itself, plus the handful of things a person actually wants to change.
struct SettingsView: View {
    let session: StreakSession
    let store: ProStore
    let onLeavePairing: () -> Void

    @State private var showLeaveConfirmation = false
    @State private var showPaywall = false

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(
                    title: "You two",
                    subtitle: session.partner.map { "You and \($0.displayName)" } ?? "Waiting on a partner"
                )

                ScrollView {
                    VStack(spacing: Space.md) {
                        pairingCard
                        proCard
                        leaveButton
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.xl * 2)
                }
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView(store: store) }
        .confirmationDialog(
            "Leave this pairing?",
            isPresented: $showLeaveConfirmation,
            titleVisibility: .visible
        ) {
            Button("Leave and start over", role: .destructive, action: onLeavePairing)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your streak and everything in your history goes with it.")
        }
    }

    private var pairingCard: some View {
        VStack(spacing: 0) {
            row(label: "GOAL", value: session.pairing?.goal ?? "—")
            divider
            row(label: "STAKE", value: session.pairing?.stake ?? "None set")
            divider
            row(label: "PARTNER", value: session.partner?.displayName ?? "Nobody yet")
            divider
            row(label: "RANK", value: session.tier.title, tinted: true)
        }
        .background(Palette.surface)
        .card(Radius.lg)
    }

    private func row(label: String, value: String, tinted: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            Text(label)
                .font(Typo.label)
                .kerning(1.2)
                .foregroundStyle(Palette.textTertiary)
            Spacer(minLength: 0)
            Text(value)
                .font(Typo.body)
                .foregroundStyle(tinted ? AnyShapeStyle(Grad.signature) : AnyShapeStyle(Palette.textPrimary))
                .multilineTextAlignment(.trailing)
        }
        .padding(Space.sm)
    }

    private var divider: some View {
        Rectangle().fill(Palette.hairline).frame(height: 1).padding(.horizontal, Space.sm)
    }

    /// The only place in the app that sells anything, and it sits next to the things it unlocks
    /// rather than interrupting the core loop.
    private var proCard: some View {
        Button {
            Haptics.tick()
            showPaywall = true
        } label: {
            HStack(spacing: Space.sm) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(store.isPro ? "DYAD PRO" : "GO PRO")
                        .font(Typo.label)
                        .kerning(1.6)
                        .foregroundStyle(Grad.signature)
                    Text(store.isPro
                         ? "You're on Pro. Everything is unlocked."
                         : "More pairings, custom stakes, and every Wrapped.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if !store.isPro {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
            .padding(Space.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Grad.signature.opacity(0.1))
            .card(Radius.lg, border: Grad.signatureStops[0].opacity(0.3))
        }
        .buttonStyle(.pressable)
        .disabled(store.isPro)
    }

    /// Visually de-emphasised and separated, so it is never a mis-tap.
    private var leaveButton: some View {
        Button {
            showLeaveConfirmation = true
        } label: {
            Text("Leave pairing")
                .font(Typo.caption)
                .foregroundStyle(Palette.textTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.sm)
        }
        .buttonStyle(.pressable)
        .padding(.top, Space.sm)
    }
}
