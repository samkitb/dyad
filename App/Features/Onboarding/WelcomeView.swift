import AuthenticationServices
import SwiftUI

/// First impression. The two rings draw themselves in and settle into the interlock, which
/// introduces the mark the entire app is built on before a single word is read.
struct WelcomeView: View {
    let auth: any AuthProvider
    let onSignedIn: (AuthenticatedUser) -> Void

    @State private var ringProgress: Double = 0
    @State private var interlocked = false
    @State private var contentVisible = false
    @State private var errorMessage: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                mark
                Spacer().frame(height: Space.xl)
                wordmark
                Spacer()
                signIn
            }
            .padding(.horizontal, Space.md)
            .padding(.bottom, Space.md)
        }
        .onAppear(perform: animateIn)
    }

    /// The rings draw separately, then slide together. Landing on the interlock is the promise
    /// the whole product makes, so it happens before anything else on screen.
    private var mark: some View {
        HStack(spacing: interlocked ? -Space.md : Space.sm) {
            ring(stops: Grad.signatureStops, delayed: false)
            ring(stops: Grad.partnerStops, delayed: true)
        }
        .animation(Motion.respecting(Motion.bouncy.delay(1.1)), value: interlocked)
    }

    private func ring(stops: [Color], delayed: Bool) -> some View {
        Circle()
            .trim(from: 0, to: ringProgress)
            .stroke(Grad.angular(stops), style: StrokeStyle(lineWidth: 14, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .frame(width: 116, height: 116)
            .shadow(color: stops[0].opacity(0.45), radius: Space.md)
            .animation(
                reduceMotion
                    ? .easeInOut(duration: 0.2)
                    : .easeOut(duration: 1.1).delay(delayed ? 0.18 : 0),
                value: ringProgress
            )
    }

    private var wordmark: some View {
        VStack(spacing: Space.sm) {
            Text("Dyad")
                .font(Typo.display(48))
                .foregroundStyle(Grad.signature)

            Text("Two people. One streak.\nMiss a day and you both start over.")
                .font(Typo.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
        }
        .opacity(contentVisible ? 1 : 0)
        .offset(y: contentVisible ? 0 : Space.sm)
        .animation(Motion.respecting(Motion.standard.delay(0.7)), value: contentVisible)
    }

    private var signIn: some View {
        VStack(spacing: Space.sm) {
            if let emailAuth = auth as? EmailAuthProvider {
                EmailSignInForm(auth: emailAuth, onSignedIn: onSignedIn)
            } else if auth.usesSystemSignIn {
                SignInWithAppleButton(.signIn) { auth.prepare($0) } onCompletion: { result in
                    Task { await handle(result) }
                }
                .signInWithAppleButtonStyle(.white)
                .frame(height: 56)
                .squircle(Radius.md)
            } else {
                standInButton
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .opacity(contentVisible ? 1 : 0)
        .animation(Motion.respecting(Motion.standard.delay(0.9)), value: contentVisible)
    }

    /// Matches Apple's button so every screenshot looks right, but never invokes the system sheet.
    /// On a device with no iCloud account that sheet is a dead end, and the mock does not need it.
    private var standInButton: some View {
        Button {
            Task { await handleDirect() }
        } label: {
            HStack(spacing: Space.xs) {
                Image(systemName: "applelogo").font(.system(size: 19, weight: .medium))
                Text("Sign in with Apple").font(.system(size: 19, weight: .medium))
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(.white)
            .squircle(Radius.md)
        }
        .buttonStyle(.pressable)
    }

    private func handleDirect() async {
        do {
            let user = try await auth.signInDirectly()
            Haptics.success()
            onSignedIn(user)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handle(_ result: Result<ASAuthorization, any Error>) async {
        do {
            let user = try await auth.completeSignIn(result)
            Haptics.success()
            onSignedIn(user)
        } catch AuthError.cancelled {
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func animateIn() {
        ringProgress = 1
        contentVisible = true
        interlocked = true
    }
}
