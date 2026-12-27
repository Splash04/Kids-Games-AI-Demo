// DEMO: simplified. Uses only the demo game catalog (Find a Pair) for time-limit enforcement tests.
//
//  TimeLimitServiceTests.swift
//  KidsGamesAppTests
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Testing

struct TimeLimitServiceTests {
    private let container: ModelContainer
    private let userService: DefaultUserService
    private let timeLimits: DefaultTimeLimitService

    init() async throws {
        container = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        let context = container.mainContext
        userService = DefaultUserService(modelContext: context)
        try await userService.createOrRestoreUser()
        timeLimits = DefaultTimeLimitService(modelContext: context, userService: userService)
    }

    @Test func noLimitMeansUnlimited() {
        #expect(timeLimits.remainingTime(for: .findAPair) == nil)
        #expect(!timeLimits.shouldCloseGame(.findAPair))
    }

    @Test func usageAccumulatesWithinLimit() {
        timeLimits.setDailyLimit(.findAPair, minutes: 30)
        timeLimits.recordGameTime(.findAPair, duration: 25 * 60)

        #expect(timeLimits.minutesUsedToday(for: .findAPair) == 25)
        let settings = timeLimits.settings(for: .findAPair)
        #expect(settings != nil)
        #expect(settings?.dailyLimitMinutes == 30)
        #expect(settings?.isEnabled == true)
        #expect(timeLimits.secondsUsedToday(for: .findAPair) == 1500)
        let remaining = timeLimits.remainingTime(for: .findAPair)
        #expect(remaining == 300.0)
        #expect(!timeLimits.shouldCloseGame(.findAPair))
    }

    @Test func limitReachedClosesGame() {
        timeLimits.setDailyLimit(.findAPair, minutes: 20)
        timeLimits.recordGameTime(.findAPair, duration: 15 * 60)
        timeLimits.recordGameTime(.findAPair, duration: 6 * 60)

        #expect(timeLimits.remainingTime(for: .findAPair) == 0)
        #expect(timeLimits.shouldCloseGame(.findAPair))
    }

    @Test func clearingLimitRestoresUnlimited() {
        timeLimits.setDailyLimit(.findAPair, minutes: 5)
        timeLimits.recordGameTime(.findAPair, duration: 10 * 60)
        #expect(timeLimits.shouldCloseGame(.findAPair))

        timeLimits.setDailyLimit(.findAPair, minutes: nil)
        #expect(!timeLimits.shouldCloseGame(.findAPair))
    }

    @Test func sessionCountIncrements() {
        timeLimits.recordGameTime(.findAPair, duration: 60)
        timeLimits.recordGameTime(.findAPair, duration: 60)

        let history = timeLimits.usageHistory(days: 1)
        #expect(history.count == 1)
        #expect(history.first?.sessionCount == 2)
        #expect(history.first?.minutesPlayed == 2)
    }
}
