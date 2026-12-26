//
//  HapticServiceTests.swift
//  KidsGamesAppTests
//
//  HapticService (KG-046): the pattern table, the parent haptics toggle and the no-op path on
//  hardware without haptics, through a fake engine.
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Testing

private final class FakeHapticEngine: HapticEngine {
    var played: [[HapticEvent]] = []

    func play(_ events: [HapticEvent]) {
        played.append(events)
    }
}

struct HapticServiceTests {
    private let container: ModelContainer
    private let sensoryFeedback: SensoryFeedbackService

    init() async throws {
        container = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        let userService = DefaultUserService(modelContext: container.mainContext)
        try await userService.createOrRestoreUser()
        sensoryFeedback = SensoryFeedbackService(userService: userService)
    }

    @Test func eachPatternMatchesTheDesignTable() {
        #expect(HapticPattern.tick.events == [HapticEvent(kind: .transient, time: 0, intensity: 0.5, sharpness: 0.3)])

        let success = HapticPattern.softSuccess.events
        #expect(success.count == 2)
        #expect(success.allSatisfy { $0.kind == .transient && $0.intensity <= 0.5 })
        #expect(success.map(\.time) == [0, HapticPattern.softSuccessGap])

        let footstep = HapticPattern.footstep.events
        #expect(footstep.count == 1)
        #expect(footstep[0].kind == .transient)
        #expect(footstep[0].sharpness < HapticPattern.tick.events[0].sharpness)

        let rumble = HapticPattern.rumble(loudness: 1).events
        #expect(rumble.count == 1)
        #expect(rumble[0].kind == .continuous)
        #expect(rumble[0].duration == HapticPattern.rumbleDuration)
    }

    @Test(arguments: [(Float(0.5), Float(0.3)), (0, 0), (1, 0.6), (2, 0.6), (-1, 0)])
    func rumbleIntensityFollowsLoudnessAndIsClamped(loudness: Float, intensity: Float) throws {
        let event = try #require(HapticPattern.rumble(loudness: loudness).events.first)
        #expect(abs(event.intensity - intensity) < 0.0001)
    }

    @Test func playsOnlyWithHapticsChannelOn() {
        let engine = FakeHapticEngine()
        let service = HapticService(sensoryFeedback: sensoryFeedback, supportsHaptics: true, makeEngine: { engine })

        sensoryFeedback.setEnabled(false, for: .haptics)
        service.play(.tick)
        #expect(engine.played.isEmpty)

        sensoryFeedback.setEnabled(true, for: .haptics)
        service.play(.footstep)
        #expect(engine.played == [HapticPattern.footstep.events])
    }

    @Test func unsupportedHardwareNeverCreatesTheEngine() {
        var created = 0
        let service = HapticService(sensoryFeedback: sensoryFeedback, supportsHaptics: false, makeEngine: {
            created += 1
            return FakeHapticEngine()
        })
        sensoryFeedback.setEnabled(true, for: .haptics)
        service.play(.tick)
        service.play(.softSuccess)
        #expect(created == 0)
    }

    @Test func engineIsCreatedOnceAndReused() {
        var created = 0
        let engine = FakeHapticEngine()
        let service = HapticService(sensoryFeedback: sensoryFeedback, supportsHaptics: true, makeEngine: {
            created += 1
            return engine
        })
        sensoryFeedback.setEnabled(true, for: .haptics)
        service.play(.tick)
        service.play(.softSuccess)
        #expect(created == 1)
        #expect(engine.played == [HapticPattern.tick.events, HapticPattern.softSuccess.events])
    }
}
