// DEMO: simplified. Uses the demo game catalog (Find a Pair) for the locked card snapshot state.
//
//  KGStyleSnapshotTests.swift
//  KidsGamesAppTests
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/Common/Components/"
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
                        KGGameCard(title: "game.findapair.name", world: GameID.findAPair.world, action: {}, art: {
                            GameIconView(icon: .system("rectangle.on.rectangle.angled"), tint: GameID.findAPair.world.primary.deep, size: 56)
                        })
                        .frame(width: 200, height: 180)
                        Self.card(.findAPair, layout, isLocked: true)
                        VStack(spacing: layout.spacing) {
                            KGStarMeter(earned: 2, total: 3, label: "findapair.levelComplete")
                            KGGlassGroup {
                                HStack(spacing: layout.spacing) {
                                    KGStatPill(systemName: "star.fill", value: "12", label: "findapair.levelComplete", tint: KGHue.sun.base)
                                    KGIconButton(systemName: "gearshape.fill", label: "menu.settings") {}
                                }
                            }
                            Button("common.ok") {}
                                .buttonStyle(.kgChunky)
                        }
                    }
                    KGCelebrationCard(title: "findapair.levelComplete", stars: (earned: 3, total: 3))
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

    private static func image<V: View>(width: CGFloat, height: CGFloat, _ traits: SnapshotTraits) -> Snapshotting<V, UIImage> {
        var traits = traits
        traits.displayScale = 1
        return .window(size: CGSize(width: width, height: height), traits: traits, precision: 0.98, perceptualPrecision: 1)
    }
}
#endif
