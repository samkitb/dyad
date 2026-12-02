import SwiftUI

/// Email, then the six-digit code Supabase sends, then a first name the first time only.
///
/// Sits where the Sign in with Apple button sits on the welcome screen, so the first impression is
/// unchanged and only the bottom of the screen grows.
struct EmailSignInForm: View {
    let auth: EmailAuthProvider
    let onSignedIn: (AuthenticatedUser) -> Void

    private enum Stage { case email, code, name }

    @State private var stage: Stage = .email
    @State private var email = ""
    @State private var code = ""
    @State private var name = ""
    @State private var isBusy = false
    @State private var errorMessage: String?
    @FocusState private var focused: Bool

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }
    private var emailLooksValid: Bool {
        let parts = trimmedEmail.split(separator: "@")
        return parts.count == 2 && parts[1].contains(".")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            switch stage {
            case .email: emailStage
            case .code: codeStage
            case .name: nameStage
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(Motion.standard, value: stage)
        .onAppear {
            // Verified the code last time but quit before choosing a name.
            if auth.currentUser != nil, auth.needsName { stage = .name }
        }
    }

    // MARK: Stages

    private var emailStage: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            field("you@example.com", text: $email, keyboard: .emailAddress, content: .emailAddress)
            PrimaryButton(
                title: isBusy ? "Sending…" : "Email me a code",
                icon: "envelope.fill",
                enabled: emailLooksValid && !isBusy
            ) {
                run {
                    try await auth.sendCode(to: trimmedEmail)
                    code = ""
                    stage = .code
                }
            }
        }
    }

    private var codeStage: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("Enter the code sent to \(trimmedEmail)")
                .font(Typo.caption)
                .foregroundStyle(Palette.textSecondary)
            field("123456", text: $code, keyboard: .numberPad, content: .oneTimeCode)
                .onChange(of: code) { _, value in
                    code = String(value.filter(\.isNumber).prefix(6))
                }
            PrimaryButton(
                title: isBusy ? "Checking…" : "Continue",
                enabled: code.count == 6 && !isBusy
            ) {
                run {
                    let user = try await auth.verify(email: trimmedEmail, code: code)
                    if user.displayName.isEmpty {
                        stage = .name
                    } else {
                        Haptics.success()
                        onSignedIn(user)
                    }
                }
            }
            HStack {
                Button("Use a different email") {
                    errorMessage = nil
                    stage = .email
                }
                Spacer()
                Button("Resend") {
                    run { try await auth.sendCode(to: trimmedEmail) }
                }
            }
            .font(Typo.caption)
            .foregroundStyle(Palette.textTertiary)
        }
    }

    private var nameStage: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("What should your partner call you?")
                .font(Typo.caption)
                .foregroundStyle(Palette.textSecondary)
            field("First name", text: $name, keyboard: .default, content: .givenName)
            PrimaryButton(
                title: isBusy ? "Saving…" : "Continue",
                enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && !isBusy
            ) {
                run {
                    let user = try await auth.saveName(name)
                    Haptics.success()
                    onSignedIn(user)
                }
            }
        }
    }

    // MARK: Pieces

    private func field(
        _ prompt: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        content: UITextContentType
    ) -> some View {
        TextField("", text: text, prompt: Text(prompt).foregroundStyle(Palette.textTertiary))
            .font(Typo.headline(20))
            .foregroundStyle(Palette.textPrimary)
            .tint(Grad.signatureStops[0])
            .keyboardType(keyboard)
            .textContentType(content)
            .textInputAutocapitalization(content == .givenName ? .words : .never)
            .autocorrectionDisabled()
            .focused($focused)
            .padding(Space.sm)
            .background(Palette.surface)
            .card(Radius.md, border: focused ? Grad.signatureStops[0].opacity(0.6) : Palette.hairline)
    }

    private func run(_ work: @escaping () async throws -> Void) {
        errorMessage = nil
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await work()
            } catch {
                errorMessage = Self.describe(error)
            }
        }
    }

    private static func describe(_ error: Error) -> String {
        let text = error.localizedDescription.lowercased()
        if text.contains("expired") || text.contains("invalid") || text.contains("token") {
            return "That code didn't work. Check it, or tap Resend for a new one."
        }
        if text.contains("rate") || text.contains("too many") {
            return "Too many emails sent. Wait a minute and try again."
        }
        return "Couldn't reach the server. Check your connection and try again."
    }
}
