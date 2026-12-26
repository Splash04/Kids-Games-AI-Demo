//
//  KGGlass.swift
//  KidsGamesApp
//
//  The one place Liquid Glass enters the app (.okf/design/play-style.md, decision
//  2026-11-15-liquid-glass-chrome). `kgGlass` picks the surface:
//
//    iOS 26 and later   system Liquid Glass, static: never `.interactive()`, never a morph
//    iOS 18 to 25       a thin material with the same tint and rim
//    Reduce Transparency, Increase Contrast, or `\.kgGlassRendering == .solid`
//                       an opaque tinted fill, so text contrast no longer depends on the backdrop
//
//  Glass is chrome only: bars, chips, panels and round buttons that float over a backdrop.
//  Never call `glassEffect` directly; a convention rule points here.
//

import SwiftUI

enum KGGlassRendering: Sendable {
    /// Glass or material, as the system and accessibility settings allow.
    case automatic
    /// Always the opaque fill. Snapshot tests use it: blur composites differently per machine.
    case solid
}

extension EnvironmentValues {
    @Entry var kgGlassRendering = KGGlassRendering.automatic
}

struct KGGlassModifier<S: Shape>: ViewModifier {
    let tint: Color?
    let shape: S

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.kgGlassRendering) private var rendering

    static var rimOpacity: Double { 0.65 }
    /// How far the opaque fallback moves from white toward the tint.
    static var solidTintAmount: Double { 0.22 }
    static var glassTintOpacity: Double { 0.3 }

    static func solidFill(tint: Color?) -> Color {
        Color.white.kgBlend(tint ?? .kgCloud, by: solidTintAmount)
    }

    private var isSolid: Bool {
        rendering == .solid || reduceTransparency || contrast == .increased
    }

    func body(content: Content) -> some View {
        if isSolid {
            content.background {
                shape.fill(Self.solidFill(tint: tint))
                    .overlay { rim }
                    .shadow(color: Color.kgText.opacity(0.12), radius: 8, y: 3)
            }
        } else if #available(iOS 26.0, *) {
            content.glassEffect(systemGlass, in: shape) // conv:allow glass_through_wrapper the wrapper itself
        } else {
            content.background {
                shape.fill(.ultraThinMaterial)
                    .overlay { shape.fill((tint ?? .white).opacity(0.18)) }
                    .overlay { rim }
                    .shadow(color: Color.kgText.opacity(0.1), radius: 8, y: 3)
            }
        }
    }

    private var rim: some View {
        shape.stroke(Color.white.opacity(Self.rimOpacity), lineWidth: 1)
    }

    @available(iOS 26.0, *)
    private var systemGlass: Glass {
        guard let tint else { return .regular }
        return .regular.tint(tint.opacity(Self.glassTintOpacity))
    }
}

/// Lets neighbouring glass shapes sample one backdrop on iOS 26; a plain group elsewhere.
/// Wrap a row of glass controls (a header, a HUD) in one.
struct KGGlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing, content: content) // conv:allow glass_through_wrapper the wrapper itself
        } else {
            content()
        }
    }
}

extension View {
    /// A glass surface behind this view. `tint` is a world hue's `base` or nil for clear glass.
    func kgGlass(tint: Color? = nil, in shape: some Shape = Capsule()) -> some View {
        modifier(KGGlassModifier(tint: tint, shape: shape))
    }
}
