//
//  KGGlassControls.swift
//  KidsGamesApp
//
//  Glass chrome for the play style: a round icon button, a HUD pill and a panel. All sit on
//  `kgGlass`, so they follow Reduce Transparency and the iOS 18 fallback without extra code.
//

import SwiftUI

/// A round glass button for chrome actions (back, settings, sound). The label is for VoiceOver.
struct KGIconButton: View {
    let systemName: String
    let label: LocalizedStringKey
    var tint: Color?
    /// A fixed diameter, for chrome whose geometry is set elsewhere. `nil` follows the layout.
    var size: CGFloat?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
        }
        .buttonStyle(KGGlassCircleButtonStyle(tint: tint, size: size))
        .accessibilityLabel(Text(label))
    }
}

struct KGGlassCircleButtonStyle: ButtonStyle {
    var tint: Color?
    var size: CGFloat?

    /// The touch-response.md squish. Speech activities keep the same values in `TouchResponseStyle`;
    /// a shared layer cannot import them, so a test holds the two equal.
    static let pressedScale: CGFloat = 0.92
    static let pressSpring: TimeInterval = 0.3

    func makeBody(configuration: Configuration) -> some View {
        KGGlassCircleBody(configuration: configuration, tint: tint, size: size)
    }
}

private struct KGGlassCircleBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color?
    let size: CGFloat?

    @Environment(\.kgLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pressed = configuration.isPressed
        let diameter = size ?? layout.iconButtonSize
        configuration.label
            .font(size.map { .system(size: $0 * 0.42, weight: .bold, design: .rounded) }
                ?? .system(.title2, design: .rounded, weight: .bold))
            .foregroundStyle(Color.kgText)
            .frame(width: diameter, height: diameter)
            .kgGlass(tint: tint, in: Circle())
            .contentShape(Rectangle()) // the whole square frame, so a 44 pt button keeps a 44 pt target
            .scaleEffect(pressed && !reduceMotion ? KGGlassCircleButtonStyle.pressedScale : 1)
            .opacity(pressed && reduceMotion ? KGChunkySurface.reducedMotionPressedOpacity : 1)
            .animation(reduceMotion ? nil : .spring(duration: KGGlassCircleButtonStyle.pressSpring), value: pressed)
    }
}

/// A HUD chip: a symbol and a value (stars, level, time). Read by VoiceOver as `label`, `value`.
struct KGStatPill: View {
    let systemName: String
    let value: String
    let label: LocalizedStringKey
    var tint: Color?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemName)
            Text(verbatim: value)
                .monospacedDigit()
        }
        .font(.kgHeadline)
        .foregroundStyle(Color.kgText)
        .padding(.horizontal, 14)
        .frame(minHeight: DesignMetrics.minTouchTarget)
        .kgGlass(tint: tint, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(verbatim: value))
    }
}

/// A glass card for a message, a reward or a small form. It stops at `panelMaxWidth`.
struct KGGlassPanel<Content: View>: View {
    var tint: Color?
    @ViewBuilder let content: () -> Content

    @Environment(\.kgLayout) private var layout

    var body: some View {
        content()
            .padding(layout.margin + 4)
            .frame(maxWidth: layout.panelMaxWidth)
            .kgGlass(tint: tint, in: RoundedRectangle(cornerRadius: layout.cornerRadius + 4, style: .continuous))
    }
}
