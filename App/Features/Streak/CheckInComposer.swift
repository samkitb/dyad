import SwiftUI

/// The beat between taking the photo and posting it.
///
/// One optional line. It is what turns "checked in at 7:02" into "barely made it", and it is the
/// difference between a log entry and something your partner wants to read.
struct CheckInComposer: View {
    let image: UIImage
    let goal: String
    let onPost: (String?) -> Void
    let onDiscard: () -> Void

    @State private var caption = ""
    @FocusState private var focused: Bool

    private var trimmed: String {
        caption.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 380)
                    .clipped()
                    .squircle(Radius.lg)
                    .padding(.horizontal, Space.md)

                captionField
                    .padding(.horizontal, Space.md)
                    .padding(.top, Space.md)

                Spacer()

                PrimaryButton(title: "Post it", icon: "checkmark") {
                    onPost(trimmed.isEmpty ? nil : trimmed)
                }
                .padding(.horizontal, Space.md)
                .padding(.bottom, Space.sm)
            }
        }
        .onAppear { focused = true }
    }

    private var header: some View {
        HStack {
            Button("Retake", action: onDiscard)
                .font(Typo.body)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            Text(goal)
                .font(Typo.label)
                .kerning(1.2)
                .foregroundStyle(Palette.textTertiary)
                .textCase(.uppercase)
            Spacer()
            // Balances the row so the goal stays optically centred.
            Text("Retake").font(Typo.body).opacity(0)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
    }

    private var captionField: some View {
        TextField(
            "",
            text: $caption,
            prompt: Text("Say something…").foregroundStyle(Palette.textTertiary),
            axis: .vertical
        )
        .font(Typo.body)
        .foregroundStyle(Palette.textPrimary)
        .tint(Grad.signatureStops[0])
        .focused($focused)
        .lineLimit(1 ... 3)
        .padding(Space.sm)
        .background(Palette.surface)
        .card(Radius.md, border: focused ? Grad.signatureStops[0].opacity(0.5) : Palette.hairline)
        .animation(Motion.snappy, value: focused)
    }
}
