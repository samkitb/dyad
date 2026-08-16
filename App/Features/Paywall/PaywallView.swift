import SwiftUI

/// Fully custom, built on the design tokens. No RevenueCat template.
///
/// The pitch is deliberately about expansion rather than access: the core loop is free forever,
/// because the product needs two people and taxing invites would tax the only thing that grows it.
struct PaywallView: View {
    let store: ProStore

    @Environment(\.dismiss) private var dismiss
    @State private var selectedPlanID: String?

    private var selected: ProStore.Plan? {
        store.plans.first { $0.id == selectedPlanID } ?? store.plans.last
    }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            glow

            VStack(spacing: 0) {
                closeRow

                ScrollView {
                    VStack(spacing: Space.md) {
                        mark
                        copy
                        features
                        planCards
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.md)
                }

                footer
            }
        }
        .onAppear { selectedPlanID = store.highlightedPlanID }
    }

    /// A wash of the signature gradient behind the whole screen, so the paywall feels like the
    /// warmest room in the app rather than a form.
    private var glow: some View {
        RadialGradient(
            colors: [Grad.signatureStops[0].opacity(0.22), .clear],
            center: .top,
            startRadius: 0,
            endRadius: 420
        )
        .ignoresSafeArea()
    }

    private var closeRow: some View {
        HStack {
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Palette.textTertiary)
                    .frame(width: Space.lg, height: Space.lg)
                    .background(Palette.surfaceRaised)
                    .clipShape(Circle())
            }
            .buttonStyle(.pressable)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.xs)
    }

    private var mark: some View {
        HStack(spacing: -Space.sm) {
            Circle()
                .strokeBorder(Grad.linear(Grad.signatureStops), lineWidth: 10)
                .frame(width: 64, height: 64)
            Circle()
                .strokeBorder(Grad.linear(Grad.partnerStops), lineWidth: 10)
                .frame(width: 64, height: 64)
        }
        .padding(.top, Space.xs)
    }

    private var copy: some View {
        VStack(spacing: Space.xs) {
            Text(store.headline)
                .font(Typo.headline(30))
                .foregroundStyle(Palette.textPrimary)
                .multilineTextAlignment(.center)
            Text(store.subhead)
                .font(Typo.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private var features: some View {
        VStack(spacing: Space.sm) {
            FeatureRow(icon: "person.2.fill", title: "Unlimited pairings", detail: "A different streak with every friend")
            FeatureRow(icon: "flame.fill", title: "Custom stakes", detail: "Decide what it actually costs to break it")
            FeatureRow(icon: "sparkles", title: "Every Wrapped", detail: "Not just this month, all of them")
            FeatureRow(icon: "app.badge", title: "Custom app icons", detail: "Your pairing, on your home screen")
        }
        .padding(Space.sm)
        .background(Palette.surface)
        .card(Radius.lg)
    }

    private var planCards: some View {
        VStack(spacing: Space.xs) {
            ForEach(store.plans) { plan in
                Button {
                    Haptics.tick()
                    withAnimation(Motion.snappy) { selectedPlanID = plan.id }
                } label: {
                    PlanCard(plan: plan, isSelected: plan.id == selected?.id)
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: Space.xs) {
            PrimaryButton(
                title: store.isPurchasing ? "One moment…" : "Start Pro",
                enabled: !store.isPurchasing && selected?.package != nil
            ) {
                guard let selected else { return }
                Task { await store.purchase(selected) }
            }

            if store.usingFallbackPricing {
                // Honest rather than silent. A paywall that looks buyable but is not would be a
                // worse surprise on a recorded demo than a visible note.
                Text("Showing placeholder pricing until the RevenueCat offering is configured.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textTertiary)
                    .multilineTextAlignment(.center)
            }

            Button("Restore purchases") {
                Task { await store.restore() }
            }
            .font(Typo.caption)
            .foregroundStyle(Palette.textTertiary)
        }
        .padding(.horizontal, Space.md)
        .padding(.bottom, Space.sm)
    }
}

private struct FeatureRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Grad.signature)
                .frame(width: Space.md)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.label)
                    .foregroundStyle(Palette.textPrimary)
                Text(detail)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textSecondary)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct PlanCard: View {
    let plan: ProStore.Plan
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Space.sm) {
            ZStack {
                Circle()
                    .strokeBorder(
                        isSelected ? Grad.signatureStops[0] : Palette.hairline,
                        lineWidth: 2
                    )
                    .frame(width: 22, height: 22)
                if isSelected {
                    Circle().fill(Grad.signature).frame(width: 12, height: 12)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(plan.title)
                    .font(Typo.label)
                    .foregroundStyle(Palette.textPrimary)
                if let caption = plan.caption {
                    Text(caption)
                        .font(Typo.caption)
                        .foregroundStyle(Grad.signature)
                }
            }

            Spacer()

            Text(plan.price)
                .font(Typo.headline(20))
                .foregroundStyle(Palette.textPrimary)
        }
        .padding(Space.sm)
        .background(Palette.surface)
        .card(Radius.md, border: isSelected ? Grad.signatureStops[0].opacity(0.6) : Palette.hairline)
    }
}
