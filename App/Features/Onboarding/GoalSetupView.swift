import SwiftUI

/// One question, one field. The suggestions exist because a blank text box is the fastest way to
/// make someone close an app, not because the answer matters to the system.
struct GoalSetupView: View {
    let onContinue: (String) -> Void

    @State private var goal = ""
    @FocusState private var fieldFocused: Bool

    private let suggestions = ["Gym at 7am", "No phone after 10", "Read 20 pages", "Cold shower"]

    private var trimmed: String {
        goal.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Spacer().frame(height: Space.md)

                Text("What are you two\nholding each other to?")
                    .font(Typo.headline(32))
                    .foregroundStyle(Palette.textPrimary)
                    .lineSpacing(2)

                Spacer().frame(height: Space.md)

                field

                Spacer().frame(height: Space.sm)

                chips

                Spacer()

                PrimaryButton(title: "Continue", enabled: !trimmed.isEmpty, action: submit)
            }
            .padding(.horizontal, Space.md)
            .padding(.bottom, Space.md)
        }
        .onAppear { fieldFocused = true }
    }

    private var field: some View {
        TextField("", text: $goal, prompt: Text("Gym at 7am").foregroundStyle(Palette.textTertiary))
            .font(Typo.headline(22))
            .foregroundStyle(Palette.textPrimary)
            .tint(Grad.signatureStops[0])
            .focused($fieldFocused)
            .submitLabel(.done)
            .onSubmit(submit)
            .padding(Space.sm)
            .background(Palette.surface)
            .card(
                Radius.md,
                border: fieldFocused ? Grad.signatureStops[0].opacity(0.6) : Palette.hairline
            )
            .animation(Motion.snappy, value: fieldFocused)
    }

    private var chips: some View {
        FlowLayout(spacing: Space.xs) {
            ForEach(suggestions, id: \.self) { suggestion in
                let selected = trimmed == suggestion
                Button {
                    Haptics.tick()
                    withAnimation(Motion.snappy) { goal = suggestion }
                } label: {
                    Text(suggestion)
                        .font(Typo.label)
                        .foregroundStyle(
                            selected ? AnyShapeStyle(Grad.signature) : AnyShapeStyle(Palette.textSecondary)
                        )
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs)
                        .background(
                            Capsule().fill(
                                selected ? Grad.signatureStops[0].opacity(0.12) : Palette.surfaceRaised.opacity(1)
                            )
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                selected ? Grad.signatureStops[0].opacity(0.7) : Color.clear,
                                lineWidth: 1.5
                            )
                        )
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private func submit() {
        guard !trimmed.isEmpty else { return }
        Haptics.success()
        onContinue(trimmed)
    }
}

/// Minimal wrapping stack. `HStack` clips and `LazyVGrid` needs fixed columns; neither handles a
/// row of variable-width chips that should wrap.
struct FlowLayout: Layout {
    var spacing: CGFloat = Space.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth + size.width > maxWidth, rowWidth > 0 {
                totalHeight += rowHeight + spacing
                rowWidth = 0
                rowHeight = 0
            }
            rowWidth += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: totalHeight + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
