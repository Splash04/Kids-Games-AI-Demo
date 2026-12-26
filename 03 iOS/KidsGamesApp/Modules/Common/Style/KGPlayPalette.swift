//
//  KGPlayPalette.swift
//  KidsGamesApp
//
//  The play style palette (.okf/design/play-style.md): brighter than the first soft palette, still
//  inside photosensitive safety — no hue is saturated above 0.6 or red-dominant, and `kgText` reads
//  at 4.5:1 or better on every base tone (`KGStyleTests`). Text on colour is always `kgText`.
//

import SwiftUI

/// One hue in three tones. Pick a hue; never hand-pick its lighter or darker hex.
struct KGHue: Equatable, Sendable {
    let base: Color

    /// The top of a gradient face and soft decoration.
    var light: Color { base.kgBlend(.white, by: 0.45) }
    /// The lip under a chunky surface and icon fills. Never a text background.
    var deep: Color { base.kgBlend(.kgText, by: 0.28) }

    var tones: [Color] { [light, base, deep] }
}

extension KGHue {
    static let sky = KGHue(base: Color(hex: 0x6CB4EE))
    static let mint = KGHue(base: Color(hex: 0x6FD3A8))
    static let aqua = KGHue(base: Color(hex: 0x5FCFD6))
    static let sun = KGHue(base: Color(hex: 0xFFD675))
    static let apricot = KGHue(base: Color(hex: 0xFFBC80))
    static let pink = KGHue(base: Color(hex: 0xF5A3C7))
    static let berry = KGHue(base: Color(hex: 0xB3A6F5))
    /// Disabled surfaces. Pair it with a dimmed label or a lock, never hue alone.
    static let fog = KGHue(base: Color(hex: 0xC9D0DB))

    /// Every hue a child-facing surface may use, for the palette tests and the gallery.
    static let playful: [KGHue] = [.sky, .mint, .aqua, .sun, .apricot, .pink, .berry]
}

extension Color {
    /// The light, steady base every backdrop fades into.
    static let kgCloud = Color(hex: 0xF4F8FF)

    /// Blends in device space. The default perceptual blend lands a few tones just outside sRGB,
    /// which clips when an image is saved and makes a snapshot differ from its own recording.
    func kgBlend(_ other: Color, by fraction: Double) -> Color {
        mix(with: other, by: fraction, in: .device)
    }
}
