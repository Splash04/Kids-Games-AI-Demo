// DEMO: simplified. The production version also launches the interactive yard and speech companion; the demo shows the animated launch overlay and transitions directly to the game menu.
//
//  MainApp.swift
//  KidsGamesApp
//

import SwiftData
import SwiftUI

@main
struct MainApp: App {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let modelContainer: ModelContainer
    @State private var services: AppServices
    @State private var launchOverlayVisible = !UITestingLaunch.current.isActive
    @State private var launchBeatDone = UITestingLaunch.current.isActive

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
            ZStack {
                rootView
                    .accessibilityHidden(launchOverlayVisible)

                if launchOverlayVisible || !services.isRestored {
                    LaunchScreenView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .environment(services)
            .environment(\.locale, Locale(identifier: services.localization.currentLanguage.rawValue))
            .onChange(of: services.isRestored) { _, isRestored in
                if isRestored { dismissLaunchOverlayIfReady() }
            }
            .task {
                if !UITestingLaunch.current.isActive {
                    try? await Task.sleep(for: .milliseconds(900))
                }
                launchBeatDone = true
                dismissLaunchOverlayIfReady()
            }
            .task {
                await services.bootstrap()
                dismissLaunchOverlayIfReady()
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

    private func dismissLaunchOverlayIfReady() {
        guard launchOverlayVisible, launchBeatDone, services.isRestored else { return }
        if reduceMotion || UITestingLaunch.current.isActive {
            launchOverlayVisible = false
        } else {
            withAnimation(.easeOut(duration: 0.45)) {
                launchOverlayVisible = false
            }
        }
    }
}
