import SwiftUI
import UIKit

/// Haptics on every meaningful action. Kept in one place so the vocabulary stays consistent:
/// a check-in always feels the same, a break always feels the same.
@MainActor
enum Haptics {
    /// Your own check-in landed.
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Your partner checked in. Lighter than your own, because it is their win, not yours.
    static func partnerCheckedIn() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// The streak broke. The heaviest thing the app can do.
    static func streakBroke() {
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        // A second, softer knock a beat later so it reads as a break rather than a tap.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        }
    }

    /// Nudge sent.
    static func nudge() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Generic selection tick for pickers and toggles.
    static func tick() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
