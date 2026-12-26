//
//  SubscriptionPromptSnapshotTests.swift
//  KidsGamesAppTests
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/GameContainer/Views/SubscriptionPromptView.swift"
//
//  Snapshots of the paywall a child sees when a locked game is tapped (KG-012, KG-013): the title, what
//  the subscription opens, «Для взрослых» and «Не сейчас» — no price and no purchase, which sit behind
//  the parental gate. Russian, at the default and an accessibility text size. Fixed size, light mode,
//  own window (KG-030).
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
        SubscriptionPromptView(requestedGame: .runner)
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
