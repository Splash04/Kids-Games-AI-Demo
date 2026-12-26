//
//  KGStyleTests.swift
//  KidsGamesAppTests
//
//  The play style's numbers (.okf/design/play-style.md): every hue stays calm and readable, the
//  layout keeps child-sized targets on every size in the matrix, and the shared motion stays inside
//  photosensitive safety.
//

import CoreGraphics
@testable import KidsGamesApp
import SwiftUI
import Testing

struct KGStyleTests {
    private static let hues: [(name: String, hue: KGHue)] = [
        ("sky", .sky), ("mint", .mint), ("aqua", .aqua), ("sun", .sun),
        ("apricot", .apricot), ("pink", .pink), ("berry", .berry), ("fog", .fog)
    ]

    /// The size matrix in screen-orientation.md, plus an iPad app in a one-third Split View.
    nonisolated private static let sizes: [CGSize] = [
        CGSize(width: 390, height: 844), CGSize(width: 844, height: 390),
        CGSize(width: 375, height: 667), CGSize(width: 667, height: 375),
        CGSize(width: 820, height: 1180), CGSize(width: 1180, height: 820),
        CGSize(width: 1032, height: 1376), CGSize(width: 1376, height: 1032),
        CGSize(width: 320, height: 1180)
    ]

    private static func resolved(_ color: Color) -> Color.Resolved {
        color.resolve(in: EnvironmentValues())
    }

    private static func luminance(_ color: Color) -> Double {
        let resolved = Self.resolved(color)
        return 0.2126 * Double(resolved.linearRed) + 0.7152 * Double(resolved.linearGreen)
            + 0.0722 * Double(resolved.linearBlue)
    }

    private static func contrast(_ first: Color, _ second: Color) -> Double {
        let (high, low) = (max(luminance(first), luminance(second)), min(luminance(first), luminance(second)))
        return (high + 0.05) / (low + 0.05)
    }

    @Test func everyToneStaysCalmAndNeverRedDominant() {
        for (name, hue) in Self.hues {
            for tone in hue.tones {
                let resolved = Self.resolved(tone)
                let red = Double(resolved.red), green = Double(resolved.green), blue = Double(resolved.blue)
                let high = max(red, green, blue), low = min(red, green, blue)
                #expect((high - low) / high <= 0.6, "\(name) has a saturated tone")
                #expect(!(red == high && red - max(green, blue) > 0.3), "\(name) has a red-dominant tone")
            }
        }
    }

    /// An out-of-gamut tone clips when a snapshot is saved, so the image no longer equals its recording.
    @Test func everyToneStaysInsideSRGB() {
        let extras = KGWorld.all.map(KGBackdrop.topColor(for:)) + Self.hues.map { KGGlassModifier<Capsule>.solidFill(tint: $0.hue.base) }
        for tone in Self.hues.flatMap(\.hue.tones) + extras {
            let resolved = Self.resolved(tone)
            for component in [resolved.red, resolved.green, resolved.blue] {
                #expect((0...1).contains(component))
            }
        }
    }

    @Test func textReadsOnEveryFaceAndOnTheBackdropBase() {
        for (name, hue) in Self.hues where name != "fog" {
            #expect(Self.contrast(.kgText, hue.base) >= 4.5, "kgText on \(name).base is below 4.5:1")
            #expect(Self.contrast(.kgText, hue.light) >= 4.5, "kgText on \(name).light is below 4.5:1")
        }
        #expect(Self.contrast(.kgText, .kgCloud) >= 7)
    }

    /// The opaque glass fallback is white moved a little toward the tint, so text stays at 7:1.
    @Test func textReadsOnSolidGlassWhateverTheTint() {
        for (name, hue) in Self.hues {
            let fill = KGGlassModifier<Capsule>.solidFill(tint: hue.base)
            #expect(Self.contrast(.kgText, fill) >= 7, "kgText on solid glass tinted \(name) is below 7:1")
        }
    }

    @Test func backdropStaysLightInEveryWorld() {
        for world in KGWorld.all {
            let top = KGBackdrop.topColor(for: world)
            #expect(Self.luminance(top) >= 0.5)
            #expect(Self.luminance(.kgCloud) - Self.luminance(top) <= 0.5)
        }
        #expect(KGBackdrop.blobOpacity <= 0.5)
    }

    @Test func everyGameHasItsOwnWorld() {
        let worlds = GameID.allCases.map(\.world)
        for (index, world) in worlds.enumerated() {
            #expect(!worlds.dropFirst(index + 1).contains(world), "two games share a world")
        }
    }

    @Test(arguments: sizes) func targetsStayChildSized(size: CGSize) {
        let layout = KGLayout.make(for: size)
        #expect(layout.buttonHeight >= DesignMetrics.gameTouchTarget)
        #expect(layout.iconButtonSize >= DesignMetrics.minTouchTarget)
        #expect(layout.margin >= DesignMetrics.spacing)
        #expect(layout.lipDepth < layout.buttonHeight / 8)
        #expect(layout.panelMaxWidth <= 640)
    }

    @Test(arguments: sizes) func rotationKeepsTheScale(size: CGSize) {
        let rotated = KGLayout.make(for: CGSize(width: size.height, height: size.width))
        #expect(KGLayout.make(for: size).scale == rotated.scale)
    }

    @Test func scaleFollowsTheShorterSide() {
        #expect(KGLayout.make(for: CGSize(width: 390, height: 844)).scale == .compact)
        #expect(KGLayout.make(for: CGSize(width: 320, height: 1180)).scale == .compact)
        #expect(KGLayout.make(for: CGSize(width: 1180, height: 820)).scale == .regular)
        #expect(KGLayout.make(for: CGSize(width: 1032, height: 1376)).scale == .large)
        #expect(KGLayout.make(for: CGSize(width: 844, height: 390)).isShort)
        #expect(!KGLayout.make(for: CGSize(width: 1180, height: 820)).isShort)
    }

    /// The kit sits in the shared layer and cannot import feature modules, so it repeats two of
    /// their values; these must not drift apart.
    @Test func kitValuesMatchTheFeatureModulesTheyMirror() {
        #expect(KGLayout.shortHeight == GameChromeLayout.shortHeight)
        #expect(KGGlassCircleButtonStyle.pressedScale == TouchResponseStyle.pressedScale)
        #expect(KGGlassCircleButtonStyle.pressSpring == TouchResponseStyle.springDuration)
    }

    @Test func motionStaysGentleAndNeverRepeats() {
        #expect((0.3...0.5).contains(KGFloatIn.duration))
        #expect(KGFloatIn.startScale >= 0.9)
        #expect((0.3...0.5).contains(KGChunkySurface.pressSpring))
        #expect(1 - KGChunkySurface.reducedMotionPressedOpacity <= KGSafeMotion.maxPulseOpacityDelta)
        #expect(KGGlassModifier<Capsule>.glassTintOpacity <= 0.35)
    }
}
