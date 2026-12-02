import SwiftUI

/// The invited friend's side of onboarding: type the six characters, and you're in.
struct JoinCodeView: View {
    let isBusy: Bool
    let errorMessage: String?
    let onJoin: (String) -> Void
    let onBack: () -> Void

    @State private var code = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 44, height: 44, alignment: .leading)
                }

                Spacer().frame(height: Space.sm)

                Text("Join your\npartner's streak")
                    .font(Typo.headline(32))
                    .foregroundStyle(Palette.textPrimary)
                    .lineSpacing(2)

                Spacer().frame(height: Space.xs)

                Text("Enter the six-character code they sent you.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)

                Spacer().frame(height: Space.md)

                TextField("", text: $code, prompt: Text("ABC123").foregroundStyle(Palette.textTertiary))
                    .font(Typo.display(34))
                    .kerning(3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Grad.signature)
                    .tint(Grad.signatureStops[0])
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .padding(Space.sm)
                    .background(Palette.surface)
                    .card(Radius.md, border: focused ? Grad.signatureStops[0].opacity(0.6) : Palette.hairline)
                    .onChange(of: code) { _, value in
                        code = String(value.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                    }

                if let errorMessage {
                    Text(errorMessage)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.danger)
                        .padding(.top, Space.xs)
                }

                Spacer()

                PrimaryButton(
                    title: isBusy ? "Joining…" : "Join",
                    icon: "link",
                    enabled: code.count == 6 && !isBusy
                ) {
                    Haptics.success()
                    onJoin(code)
                }
            }
            .padding(.horizontal, Space.md)
            .padding(.bottom, Space.md)
        }
        .onAppear { focused = true }
    }
}
