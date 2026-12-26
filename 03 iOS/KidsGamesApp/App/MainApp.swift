// DEMO: simplified. The production version also launches the interactive yard and speech companion.
//
//  MainApp.swift
//  KidsGamesApp
//

import SwiftData
import SwiftUI

@main
struct MainApp: App {
    private let modelContainer: ModelContainer
    @State private var services: AppServices

    init() {
        do {
            let launch = UITestingLaunch.current
            let container = try KidsGamesStore.makeContainer(inMemoryName: launch.isActive ? "ui-testing" : nil)
            if launch.isActive { UIView.setAnimationsEnabled(false) }
            modelContainer = container
            _services = State(initialValue: AppServices(modelContext: container.mainContext))
        } catch {
            fatalError("Failed to create SwiftData container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            rootView
                .environment(services)
                .environment(\.locale, Locale(identifier: services.localization.currentLanguage.rawValue))
                .task {
                    await services.bootstrap()
                }
        }
        .modelContainer(modelContainer)
    }

    @ViewBuilder private var rootView: some View {
        #if DEBUG
        if KGStyleGallery.isRequestedAtLaunch {
            KGStyleGallery()
        } else {
            GameMenuView()
        }
        #else
        GameMenuView()
        #endif
    }
}
