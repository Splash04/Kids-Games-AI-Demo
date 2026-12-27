// DEMO: simplified. Uses the demo game catalog (Find a Pair) for the paywall snapshot fixture.
//
//  SubscriptionPromptSnapshotTests.swift
//  KidsGamesAppTests
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/GameContainer/Views/SubscriptionPromptView.swift"
//

#if canImport(SnapshotTesting) && canImport(Testing) && canImport(UIKit)
import Foundation
@testable import KidsGamesApp
import SnapshotTesting
import SwiftUI
import Testing

@Suite(.enabled(if: SnapshotPolicy.hasRunFile, "snapshot suites run only through scripts/agent/snapshots.sh"))
@MainActor
struct SubscriptionPromptSnapshotTests {
    private let services: AppServices

    init() throws {
        let container = try RetainedTestStore.makeContainer()
        services = AppServices(modelContext: container.mainContext)
    }

    @Test func childPromptInRussian() {
        assertAppSnapshot(of: prompt, as: Self.image(.large))
    }

    @Test func childPromptAtAccessibilitySize() {
        assertAppSnapshot(of: prompt, as: Self.image(.accessibilityExtraLarge))
    }

    private var prompt: some View {
        SubscriptionPromptView(requestedGame: .findAPair)
            .environment(services)
            .environment(\.locale, Locale(identifier: "ru"))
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
