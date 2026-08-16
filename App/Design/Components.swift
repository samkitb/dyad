import SwiftUI

/// Everything tappable scales under the finger. Nothing in this app changes state without moving.
struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

/// The primary call to action. One per screen, gradient, pill-shaped, bottom-anchored.
struct PrimaryButton: View {
    let title: String
    var icon: String?
    var gradient: LinearGradient = Grad.signature
    var glow: Color = Grad.signatureStops[0]
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .heavy))
                }
                Text(title)
                    .font(Typo.button)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(gradient)
            .squircle(Radius.md)
            .shadow(color: glow.opacity(enabled ? 0.35 : 0), radius: Space.md, y: Space.xs)
        }
        .buttonStyle(.pressable)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .animation(Motion.standard, value: enabled)
    }
}

/// A secondary action sitting beside the primary one. Square, quiet, icon only.
struct IconButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(Palette.textPrimary)
                .frame(width: 60, height: 60)
                .background(Palette.surfaceRaised)
                .card(Radius.md)
        }
        .buttonStyle(.pressable)
    }
}

/// Small status chip. Partner state, countdown, anything ambient.
struct StatusPill: View {
    let text: String
    var systemImage: String?
    var tint: Color = Palette.textSecondary

    var body: some View {
        HStack(spacing: Space.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .heavy))
            }
            Text(text)
                .font(Typo.label)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, Space.sm)
        .padding(.vertical, Space.xs)
        .background(Palette.surfaceRaised)
        .card(Radius.sm, border: tint.opacity(0.18))
    }
}

/// Title block for every screen that is not Today.
struct ScreenHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title)
                .font(Typo.headline(34))
                .foregroundStyle(Palette.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.md)
        .padding(.bottom, Space.sm)
    }
}
