//
//  GameMenuSnapshotTests.swift
//  KidsGamesAppTests
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/GameContainer/Views/"
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/Common/Components/KGGameCard.swift"
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/Common/Components/KGBackdrop.swift"
//
//  Snapshots of the game menu on the iPhone and iPad portrait and landscape sizes (KG-028):
//  all six tiles must be fully visible in every one. Fixed size, light mode, rendered in a window
//  of their own so the simulator's state never reaches the image (KG-030).
//

#if canImport(SnapshotTesting) && canImport(Testing) && canImport(UIKit)
import Foundation
@testable import KidsGamesApp
import SnapshotTesting
import SwiftUI
import Testing

@Suite(.enabled(if: SnapshotPolicy.hasRunFile, "snapshot suites run only through scripts/agent/snapshots.sh"))
@MainActor
struct GameMenuSnapshotTests {
    private let services: AppServices

    init() throws {
        let container = try RetainedTestStore.makeContainer()
        services = AppServices(modelContext: container.mainContext)
    }

    @Test func iPhonePortrait() {
        assertAppSnapshot(of: menu, as: Self.image(width: 393, height: 852, .iPhonePortrait))
    }

    @Test func iPhoneLandscape() {
        assertAppSnapshot(of: menu, as: Self.image(width: 852, height: 393, .iPhoneLandscape))
    }

    @Test func iPadPortrait() {
        assertAppSnapshot(of: menu, as: Self.image(width: 820, height: 1180, .iPad))
    }

    @Test func iPadLandscape() {
        assertAppSnapshot(of: menu, as: Self.image(width: 1180, height: 820, .iPad))
    }

    private var menu: some View {
        GameMenuView().environment(services).environment(\.kgGlassRendering, .solid)
    }

    private static func image<V: View>(width: CGFloat, height: CGFloat, _ traits: SnapshotTraits) -> Snapshotting<V, UIImage> {
        // Compared byte by byte with 2% of bytes allowed to differ, at 1x. The backdrop's gradients
        // differ by one level in a few pixels from run to run, and the library's perceptual comparison
        // then reports up to 10% of an unchanged image as different; the byte comparison is a loop on
        // the main actor, so 2x images starve timing-sensitive suites (see KGStyleSnapshotTests).
        // A cut-off tile row changes far more than 2%.
        var traits = traits
        traits.displayScale = 1
        return .window(size: CGSize(width: width, height: height), traits: traits, precision: 0.98, perceptualPrecision: 1)
    }
}
#endif
