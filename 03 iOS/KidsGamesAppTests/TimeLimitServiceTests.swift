// DEMO: simplified. Uses only the demo game catalog (Puzzle) for time-limit enforcement tests.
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
        #expect(timeLimits.remainingTime(for: .puzzle) == nil)
        #expect(!timeLimits.shouldCloseGame(.puzzle))
    }

    @Test func usageAccumulatesWithinLimit() {
        timeLimits.setDailyLimit(.puzzle, minutes: 30)
        timeLimits.recordGameTime(.puzzle, duration: 25 * 60)

        #expect(timeLimits.minutesUsedToday(for: .puzzle) == 25)
        let settings = timeLimits.settings(for: .puzzle)
        #expect(settings != nil)
        #expect(settings?.dailyLimitMinutes == 30)
        #expect(settings?.isEnabled == true)
        #expect(timeLimits.secondsUsedToday(for: .puzzle) == 1500)
        let remaining = timeLimits.remainingTime(for: .puzzle)
        #expect(remaining == 300.0)
        #expect(!timeLimits.shouldCloseGame(.puzzle))
    }

    @Test func limitReachedClosesGame() {
        timeLimits.setDailyLimit(.puzzle, minutes: 20)
        timeLimits.recordGameTime(.puzzle, duration: 15 * 60)
        timeLimits.recordGameTime(.puzzle, duration: 6 * 60)

        #expect(timeLimits.remainingTime(for: .puzzle) == 0)
        #expect(timeLimits.shouldCloseGame(.puzzle))
    }

    @Test func clearingLimitRestoresUnlimited() {
        timeLimits.setDailyLimit(.puzzle, minutes: 5)
        timeLimits.recordGameTime(.puzzle, duration: 10 * 60)
        #expect(timeLimits.shouldCloseGame(.puzzle))

        timeLimits.setDailyLimit(.puzzle, minutes: nil)
        #expect(!timeLimits.shouldCloseGame(.puzzle))
    }

    @Test func sessionCountIncrements() {
        timeLimits.recordGameTime(.puzzle, duration: 60)
        timeLimits.recordGameTime(.puzzle, duration: 60)

        let history = timeLimits.usageHistory(days: 1)
        #expect(history.count == 1)
        #expect(history.first?.sessionCount == 2)
        #expect(history.first?.minutesPlayed == 2)
    }
}
