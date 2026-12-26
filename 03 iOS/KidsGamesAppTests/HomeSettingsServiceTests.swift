// DEMO: simplified. Omits the rollback-switch check for the excluded yard home screen.
//
//  HomeSettingsServiceTests.swift
//  KidsGamesAppTests
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Testing

@MainActor
struct HomeSettingsServiceTests {
    private struct SaveFailed: Error {}

    private let container: ModelContainer
    private let userService: DefaultUserService

    init() async throws {
        container = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        userService = DefaultUserService(modelContext: container.mainContext)
        try await userService.createOrRestoreUser()
    }

    @Test func theYardIsOnByDefaultAndWithoutAUser() throws {
        #expect(HomeSettingsService(userService: userService).yardEnabled)
        let empty = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        let noUser = HomeSettingsService(userService: DefaultUserService(modelContext: empty.mainContext))
        #expect(noUser.yardEnabled)
        #expect(!noUser.setYardEnabled(false), "there is no user to store it on")
        withExtendedLifetime(empty) {}
    }

    @Test func turningTheYardOffIsSavedAndReadBack() async throws {
        let settings = HomeSettingsService(userService: userService)
        #expect(settings.setYardEnabled(false))
        #expect(!settings.yardEnabled)
        let reopened = DefaultUserService(modelContext: container.mainContext)
        try await reopened.createOrRestoreUser()
        #expect(!HomeSettingsService(userService: reopened).yardEnabled)
        #expect(settings.setYardEnabled(true))
        #expect(HomeSettingsService(userService: reopened).yardEnabled)
    }

    @Test func aFailedSavePutsTheChoiceBack() {
        let settings = HomeSettingsService(userService: userService) { throw SaveFailed() }
        #expect(!settings.setYardEnabled(false))
        #expect(settings.yardEnabled, "the yard stays on when the choice could not be saved")
    }
}
