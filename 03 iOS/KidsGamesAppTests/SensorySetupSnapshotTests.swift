//
//  SensorySetupSnapshotTests.swift
//  KidsGamesAppTests
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/ParentControls/Views/SensorySetupView.swift"
//
//  Snapshots of the first-run sensory setup step (KG-025): the four channels with
//  the recommended values pre-selected, at the default and a large text size.
//  Fixed size, light mode, rendered in a window of its own (KG-030).
//

#if canImport(SnapshotTesting) && canImport(Testing) && canImport(UIKit)
import Foundation
@testable import KidsGamesApp
import SnapshotTesting
import SwiftUI
import Testing

@Suite(.enabled(if: SnapshotPolicy.hasRunFile, "snapshot suites run only through scripts/agent/snapshots.sh"))
@MainActor
struct SensorySetupSnapshotTests {
    private let services: AppServices

    init() throws {
        let container = try RetainedTestStore.makeContainer()
        services = AppServices(modelContext: container.mainContext)
    }

    @Test func recommendedValuesPreselected() {
        assertAppSnapshot(of: setupView, as: Self.image(.large))
    }

    @Test func accessibilityTextSize() {
        assertAppSnapshot(of: setupView, as: Self.image(.accessibilityExtraLarge))
    }

    private var setupView: some View {
        SensorySetupView()
            .environment(services)
            .frame(width: 600, height: 900)
    }

    private static func image<V: View>(_ size: UIContentSizeCategory) -> Snapshotting<V, UIImage> {
        var traits = SnapshotTraits.iPhonePortrait
        traits.displayScale = 3
        traits.contentSize = size
        return .window(size: CGSize(width: 600, height: 900), traits: traits)
    }
}
#endif
