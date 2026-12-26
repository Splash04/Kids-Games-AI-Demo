//
//  ParentInsightsSnapshotTests.swift
//  KidsGamesAppTests
// snapshot-covers: "03 iOS/KidsGamesApp/Modules/ParentControls/Views/ParentInsightsView.swift"
//
//  Snapshots the parent area's opt-in anonymous insights screen (KG-122) in Russian
//  in its default off state.
//

#if canImport(SnapshotTesting) && canImport(Testing) && canImport(UIKit)
import Foundation
@testable import KidsGamesApp
import SnapshotTesting
import SwiftData
import SwiftUI
import Testing

@Suite(.enabled(if: SnapshotPolicy.hasRunFile, "snapshot suites run only through scripts/agent/snapshots.sh"))
@MainActor
struct ParentInsightsSnapshotTests {
    private let container: ModelContainer
    private let services: AppServices

    init() async throws {
        container = try RetainedTestStore.makeContainer()
        services = AppServices(modelContext: container.mainContext, api: APIService(environment: nil))
        try await services.userService.createOrRestoreUser()
    }

    @Test func defaultOptOutState() {
        let view = NavigationStack { ParentInsightsView() }
            .environment(services)
            .environment(\.locale, Locale(identifier: "ru"))
            .frame(width: 600, height: 900)
        var traits = SnapshotTraits.iPhonePortrait
        traits.displayScale = 3
        traits.contentSize = .large
        assertAppSnapshot(of: view, as: .window(size: CGSize(width: 600, height: 900), traits: traits))
    }
}
#endif
