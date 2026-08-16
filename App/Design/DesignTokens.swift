import SwiftUI

// MARK: - Colour

/// The locked palette. Nothing in the app may introduce a colour that is not defined here.
///
/// Dark-mode-first: the dark values are the designed-for defaults and the light values are a
/// warm-paper translation. Every colour is a dynamic `UIColor` underneath so views never thread
/// `@Environment(\.colorScheme)` around.
enum Palette {
    /// Near-black with a violet cast. Never pure black, which kills the depth the gradients need.
    static let canvas = dynamic(light: 0xFDFBF7, dark: 0x0B0A0F)
    /// One step up from canvas. Cards sit on this.
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x16141C)
    /// Two steps up. Chips, pills, and anything that sits on top of a card.
    static let surfaceRaised = dynamic(light: 0xFFFFFF, dark: 0x201D2A)

    /// Near-white, not pure white. Pure white on near-black is harsh at display sizes.
    static let textPrimary = dynamic(light: 0x14121A, dark: 0xF5F3F7)
    static let textSecondary = dynamic(light: 0x6B6577, dark: 0x9B95A8)
    static let textTertiary = dynamic(light: 0x9A94A6, dark: 0x635D70)

    /// The unfilled portion of a ring.
    static let ringTrack = dynamic(light: 0xEDE8E0, dark: 0x2A2634)
    static let hairline = dynamic(light: 0xE5E0D8, dark: 0x2A2634)

    /// Used only in the final hours before midnight with someone still missing. Deliberately the
    /// one colour outside the warm gradient system, so it reads as an interruption.
    static let danger = dynamic(light: 0xE02D3C, dark: 0xFF453A)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

/// The signature gradient, and the one documented exception to "only one gradient".
///
/// `signature` is the brand: rings, primary buttons, check-in glow, rank badges, the heatmap, the
/// Wrapped card. `partner` exists because in a two-person app the single most important thing to
/// read at a glance is *whose ring is whose*, and one gradient cannot do that. Same saturation,
/// same warmth family, unmistakably different hue.
enum Grad {
    static let signatureStops: [Color] = [Color(hex: 0xFF6B4A), Color(hex: 0xFFB020)]
    static let partnerStops: [Color] = [Color(hex: 0xA855F7), Color(hex: 0xFF5C8A)]

    static let signature = LinearGradient(
        colors: signatureStops, startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let partner = LinearGradient(
        colors: partnerStops, startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// Angular variants read better on a circular stroke: the gradient travels *with* the ring as
    /// it fills rather than sitting statically behind it.
    static func angular(_ stops: [Color]) -> AngularGradient {
        AngularGradient(
            gradient: SwiftUI.Gradient(colors: stops + [stops[0]]),
            center: .center,
            angle: .degrees(-90)
        )
    }

    static func linear(_ stops: [Color]) -> LinearGradient {
        LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Type

/// Four steps, and extreme weight contrast between them. Hierarchy comes from 900-against-500,
/// never from five shades of medium.
enum Typo {
    /// The hero numeral: the shared streak count on Today, and nothing else.
    ///
    /// 88pt rather than the 48–64 standard because at 64 it lost to the 132pt rings and stopped
    /// being the hero the layout is built around. It must read as subordinate to the rings and
    /// dominant over everything else.
    static let displayHero = Font.system(size: 88, weight: .black, design: .rounded)

    /// Every other big numeral: Stats tiles, Wrapped, ring initials. Stay inside 48–64 unless
    /// there is a documented reason, and never reach for `displayHero` outside Today.
    static func display(_ size: CGFloat = 56) -> Font {
        .system(size: size, weight: .black, design: .rounded)
    }

    /// Section and screen titles. SF Pro Rounded, heavy.
    static func headline(_ size: CGFloat = 26) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }

    /// Buttons and anything that needs to feel pressable.
    static let button = Font.system(size: 18, weight: .heavy, design: .rounded)

    /// All-caps micro label. Ring owners, rank titles, section headers.
    static let label = Font.system(size: 13, weight: .heavy, design: .rounded)

    /// Body copy. SF Pro, medium.
    static let body = Font.system(size: 17, weight: .medium)

    /// Secondary copy. Always paired with `Palette.textSecondary` or `textTertiary`.
    static let caption = Font.system(size: 13, weight: .medium)
}

// MARK: - Space

/// The 8pt scale. These five values are the only spacing permitted anywhere in the app: no view
/// may introduce its own padding or stack spacing number.
enum Space {
    static let xs: CGFloat = 8
    static let sm: CGFloat = 16
    static let md: CGFloat = 24
    static let lg: CGFloat = 32
    static let xl: CGFloat = 48
}

/// Corner radii are a separate design decision from spacing rhythm, so they get their own small
/// fixed set rather than being forced onto the 8pt scale. Continuous curvature always.
enum Radius {
    /// Chips, pills, small controls.
    static let sm: CGFloat = 12
    /// Buttons, tiles, inputs.
    static let md: CGFloat = 20
    /// Cards, sheets, anything large.
    static let lg: CGFloat = 28
}

// MARK: - Motion

/// Every state change animates. These are the only springs allowed, so motion feels like it came
/// from one hand.
enum Motion {
    static let standard = Animation.spring(response: 0.4, dampingFraction: 0.7)
    /// Visible overshoot. Success states and anything that should feel happy.
    static let bouncy = Animation.spring(response: 0.5, dampingFraction: 0.6)
    /// Tight and fast. Presses, chips, pill swaps.
    static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.8)
    /// A ring closing on check-in. Long enough to watch, short enough not to be a wait.
    static let ringFill = Animation.spring(response: 0.9, dampingFraction: 0.75)
    /// The blind reveal. Slow to start, then it lets go.
    static let reveal = Animation.timingCurve(0.7, 0, 0.2, 1, duration: 0.75)
    /// The break. Heavy, then release.
    static let shatter = Animation.timingCurve(0.9, 0.03, 0.2, 1, duration: 0.85)

    static var reduceMotionEnabled: Bool { UIAccessibility.isReduceMotionEnabled }

    /// Returns a plain cross-fade when the user has asked the system to reduce motion.
    static func respecting(_ animation: Animation) -> Animation {
        reduceMotionEnabled ? .easeInOut(duration: 0.2) : animation
    }
}

// MARK: - Shape

extension View {
    /// The app's one and only corner treatment. Continuous curvature, never sharp.
    func squircle(_ radius: CGFloat) -> some View {
        clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Squircle plus a hairline border, the standard card treatment.
    func card(_ radius: CGFloat = Radius.lg, border: Color = Palette.hairline) -> some View {
        squircle(radius)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(border, lineWidth: 1)
            )
    }
}

// MARK: - Hex

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
