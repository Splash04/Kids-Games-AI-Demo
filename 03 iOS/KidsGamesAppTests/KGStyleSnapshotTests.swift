//
//  KGStyleSnapshotTests.swift
//  KidsGamesAppTests
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/Common/Components/"
//
//  The play style as images (.okf/design/play-style.md): KGStyleGallery on the iPhone and iPad
//  portrait and landscape sizes, and one sheet of component states (KGChunkySurface rest, pressed,
//  pressed under Reduce Motion, disabled; KGGameCard as a button, drawn by KGGameCardBody, and a
//  locked KGGameCardFace; KGStarMeter; a KGGlassGroup of KGStatPill and KGIconButton, drawn by
//  KGGlassCircleBody; a .kgChunky button, drawn by KGChunkyButtonBody; KGCelebrationCard in a
//  KGGlassPanel over a KGBackdrop inside a KGLayoutReader).
//  Glass is pinned to its opaque rendering: blur composites differently from machine to machine.
//

#if canImport(SnapshotTesting) && canImport(Testing) && canImport(UIKit)
@testable import KidsGamesApp
import SnapshotTesting
import SwiftUI
import Testing

@Suite(.enabled(if: SnapshotPolicy.hasRunFile, "snapshot suites run only through scripts/agent/snapshots.sh"))
@MainActor
struct KGStyleSnapshotTests {
    @Test func galleryIPhonePortrait() {
        assertAppSnapshot(of: gallery(), as: Self.image(width: 393, height: 852, .iPhonePortrait))
    }

    @Test func galleryIPhoneLandscape() {
        assertAppSnapshot(of: gallery(), as: Self.image(width: 852, height: 393, .iPhoneLandscape))
    }

    @Test func galleryIPadPortrait() {
        assertAppSnapshot(of: gallery(), as: Self.image(width: 820, height: 1180, .iPad))
    }

    @Test func galleryIPadLandscape() {
        assertAppSnapshot(of: gallery(world: .berry), as: Self.image(width: 1180, height: 820, .iPad))
    }

    @Test func componentStates() {
        let size = CGSize(width: 820, height: 760)
        let sheet = KGLayoutReader { layout in
            ZStack {
                KGBackdrop()
                VStack(spacing: layout.spacing * 1.5) {
                    HStack(spacing: layout.spacing) {
                        Self.surface(.sky, layout, isPressed: false)
                        Self.surface(.sky, layout, isPressed: true)
                        Self.surface(.sky, layout, isPressed: true, reduceMotion: true)
                        Self.surface(.sky, layout, isPressed: false, isEnabled: false)
                    }
                    HStack(spacing: layout.spacing) {
                        KGGameCard(title: "game.puzzle.name", world: GameID.puzzle.world, action: {}, art: {
                            GameIconView(icon: .system("puzzlepiece.fill"), tint: GameID.puzzle.world.primary.deep, size: 56)
                        })
                        .frame(width: 200, height: 180)
                        Self.card(.crystalPop, layout, isLocked: true)
                        VStack(spacing: layout.spacing) {
                            KGStarMeter(earned: 2, total: 3, label: "puzzle.levelComplete")
                            KGGlassGroup {
                                HStack(spacing: layout.spacing) {
                                    KGStatPill(systemName: "star.fill", value: "12", label: "puzzle.levelComplete", tint: KGHue.sun.base)
                                    KGIconButton(systemName: "gearshape.fill", label: "menu.settings") {}
                                }
                            }
                            Button("common.ok") {}
                                .buttonStyle(.kgChunky)
                        }
                    }
                    KGCelebrationCard(title: "puzzle.levelComplete", stars: (earned: 3, total: 3))
                }
                .padding(layout.margin)
            }
        }
        .environment(\.kgWorld, .meadow)
        .environment(\.kgGlassRendering, .solid)
        assertAppSnapshot(of: sheet, as: Self.image(width: size.width, height: size.height, .iPad))
    }

    private func gallery(world: KGWorld = .sky) -> some View {
        KGStyleGallery(world: world).environment(\.kgGlassRendering, .solid)
    }

    private static func surface(
        _ hue: KGHue, _ layout: KGLayout, isPressed: Bool, isEnabled: Bool = true, reduceMotion: Bool = false
    ) -> some View {
        Image(systemName: "play.fill")
            .font(.kgTitle)
            .foregroundStyle(Color.kgText)
            .frame(width: 120, height: layout.buttonHeight)
            .modifier(KGChunkySurface(
                hue: hue, isPressed: isPressed, isEnabled: isEnabled,
                cornerRadius: layout.cornerRadius, depth: layout.lipDepth, reduceMotion: reduceMotion
            ))
    }

    private static func card(_ id: GameID, _ layout: KGLayout, isLocked: Bool) -> some View {
        let game = GameCatalog.info(for: id)
        return KGGameCardFace(title: game.nameKey, world: id.world, isLocked: isLocked) {
            GameIconView(icon: game.icon, tint: id.world.primary.deep, size: 56)
        }
        .modifier(KGChunkySurface(
            hue: id.world.primary, isPressed: false,
            cornerRadius: layout.cornerRadius, depth: layout.lipDepth, reduceMotion: false
        ))
        .frame(width: 200, height: 180)
    }

    /// Compared byte by byte, with 2% of bytes allowed to differ, instead of perceptually. The
    /// backdrop's gradients differ by one level in a few pixels from run to run, and the library's
    /// perceptual comparison then reported 2 to 10% of the pixels as different between a render and
    /// a reference that were equal at 16 bits per channel (measured 2026-11-15).
    ///
    /// Rendered at 1x: the byte comparison is a loop on the main actor, and at 2x these images held
    /// it for about 7 s, long enough to time out MicrophoneServiceTests behind them (2026-11-16).
    private static func image<V: View>(width: CGFloat, height: CGFloat, _ traits: SnapshotTraits) -> Snapshotting<V, UIImage> {
        var traits = traits
        traits.displayScale = 1
        return .window(size: CGSize(width: width, height: height), traits: traits, precision: 0.98, perceptualPrecision: 1)
    }
}
#endif
