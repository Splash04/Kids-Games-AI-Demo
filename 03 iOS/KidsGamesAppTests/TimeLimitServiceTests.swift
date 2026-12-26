//
//  TimeLimitServiceTests.swift
//  KidsGamesAppTests
//
//  Feature 5 enforcement math over an in-memory SwiftData stack: limits,
//  usage accumulation, remaining time, and the unlimited default.
//  Uses Swift Testing; each test gets a fresh in-memory container.
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Testing

struct TimeLimitServiceTests {

    // Retained for the tests' lifetime — if the container deallocates, its
    // contexts reset and any still-referenced model instances become unusable.
    private let container: ModelContainer
    private let userService: DefaultUserService
    private let timeLimits: DefaultTimeLimitService

    init() async throws {
        // Unique name per test instance: same-named in-memory configurations
        // share one backing store in-process, which makes parallel tests
        // (and their single "first User" lookup) interfere with each other.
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
        timeLimits.setDailyLimit(.runner, minutes: 20)
        timeLimits.recordGameTime(.runner, duration: 15 * 60)
        timeLimits.recordGameTime(.runner, duration: 6 * 60)

        #expect(timeLimits.remainingTime(for: .runner) == 0)
        #expect(timeLimits.shouldCloseGame(.runner))
    }

    @Test func limitsArePerGame() {
        timeLimits.setDailyLimit(.puzzle, minutes: 10)
        timeLimits.recordGameTime(.puzzle, duration: 10 * 60)

        #expect(timeLimits.shouldCloseGame(.puzzle))
        #expect(!timeLimits.shouldCloseGame(.colorMatch))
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
