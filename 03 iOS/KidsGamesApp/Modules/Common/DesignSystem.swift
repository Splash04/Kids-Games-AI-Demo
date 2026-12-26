//
//  DesignSystem.swift
//  KidsGamesApp
//
//  Feature 7: safe, accessible design system. Palette, metrics, and shared
//  button style per .okf/design/accessible-design.md and design-tokens.md.
//  All text uses Dynamic Type semantic styles; targets ≥44pt (≥64pt in games);
//  animations stay in the 0.3–0.5s "gentle" band and respect Reduce Motion.
//

import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    static let kgPrimary = Color(hex: 0x5B9FBD)     // Soft blue
    static let kgSecondary = Color(hex: 0x6BAD7A)   // Soft green
    static let kgAccent = Color(hex: 0xD4A574)      // Soft orange
    static let kgText = Color(hex: 0x2C3E50)        // Dark gray
    static let kgBackground = Color(hex: 0xF5F5F5)  // Off-white
    static let kgError = Color(hex: 0xD97777)       // Soft red
}

enum DesignMetrics {
    static let minTouchTarget: CGFloat = 44
    static let gameTouchTarget: CGFloat = 64
    static let tileMinSize: CGFloat = 88
    static let spacing: CGFloat = 16
    static let cornerRadius: CGFloat = 20
    /// Gentle transition duration (0.3–0.5s band, no flashing).
    static let animationDuration: TimeInterval = 0.35
}

/// Tap feedback via opacity only — no motion, per the sensory-safety rules.
struct KGButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension View {
    /// Gentle animation that collapses to a plain state change when the
    /// system Reduce Motion setting is on.
    func kgGentleAnimation<V: Equatable>(value: V, reduceMotion: Bool) -> some View {
        animation(reduceMotion ? nil : .easeInOut(duration: DesignMetrics.animationDuration), value: value)
    }
}

/// Photosensitive-safety limits shared by every game; see .okf/design/photosensitive-safety.md.
/// Build every pulse, idle and celebration effect on these values.
enum KGSafeMotion {
    static let minPulsePeriod: TimeInterval = 1.5
    static let maxPulseOpacityDelta: Double = 0.3
    static let maxPulseRepeats: Int = 3
    static let minCrossFade: TimeInterval = 0.4
    static let minPaletteCrossFade: TimeInterval = 0.6
    static let maxParticles: Int = 12
    static let maxCelebrationOpacity: CGFloat = 0.8
    static let resetDipOpacity: CGFloat = 0.7
    static let resetDipHalfDuration: TimeInterval = 0.4
    /// A pose-to-pose tween, inside the 0.3-0.5 s gentle band.
    static let poseChange: TimeInterval = 0.4
}

extension Animation {
    /// Slow three-beat pulse: period and repeat count stay inside `KGSafeMotion`.
    static var kgPulse: Animation {
        .easeInOut(duration: KGSafeMotion.minPulsePeriod / 2)
            .repeatCount(KGSafeMotion.maxPulseRepeats, autoreverses: true) // conv:allow safe_motion_helper shared safe-motion helper
    }

}
