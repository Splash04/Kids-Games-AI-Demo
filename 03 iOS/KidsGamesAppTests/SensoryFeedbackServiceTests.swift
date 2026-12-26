//
//  SensoryFeedbackServiceTests.swift
//  KidsGamesAppTests
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Testing

struct SensoryFeedbackServiceTests {
    private let container: ModelContainer
    private let userService: DefaultUserService

    init() async throws {
        container = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        userService = DefaultUserService(modelContext: container.mainContext)
        try await userService.createOrRestoreUser()
    }

    @Test func channelDefaultsBeforeSetup() {
        let service = SensoryFeedbackService(userService: userService)
        #expect(service.isEnabled(.voice))
        #expect(!service.isEnabled(.music))
        #expect(!service.isEnabled(.effects))
        #expect(!service.isEnabled(.haptics))
        #expect(!service.setupCompleted)
    }

    @Test func withoutAUserOnlyVoiceIsOnAndSetupIsNotStored() throws {
        let emptyStore = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        let service = SensoryFeedbackService(userService: DefaultUserService(modelContext: emptyStore.mainContext))
        #expect(SensoryChannel.allCases.filter(service.isEnabled) == [.voice])
        service.completeSetup([.music: true])
        #expect(!service.setupCompleted)
        #expect(!service.isEnabled(.music))
    }

    @Test func recommendedValuesAreAllOn() {
        for channel in SensoryChannel.allCases {
            #expect(SensoryFeedbackService.recommendedValue(for: channel))
        }
    }

    @Test(arguments: SensoryChannel.allCases)
    func eachChannelGatesOnlyItsOwnOutput(_ enabled: SensoryChannel) {
        let service = SensoryFeedbackService(userService: userService)
        for channel in SensoryChannel.allCases {
            service.setEnabled(channel == enabled, for: channel)
        }
        var routed: [SensoryChannel] = []
        for channel in SensoryChannel.allCases {
            service.route(channel) { routed.append(channel) }
        }
        #expect(routed == [enabled])
    }

    @Test func disabledChannelsDispatchNothing() {
        var sounds: [SensoryFeedbackEvent] = []
        var haptics: [SensoryFeedbackEvent] = []
        let service = SensoryFeedbackService(
            userService: userService,
            playSound: { sounds.append($0) },
            playHaptic: { haptics.append($0) }
        )
        SensoryChannel.allCases.forEach { service.setEnabled(false, for: $0) }
        SensoryFeedbackEvent.allCases.forEach(service.play)
        #expect(sounds.isEmpty)
        #expect(haptics.isEmpty)
    }

    @Test func voiceAndMusicDoNotLetGameEventsThrough() {
        var sounds: [SensoryFeedbackEvent] = []
        var haptics: [SensoryFeedbackEvent] = []
        let service = SensoryFeedbackService(
            userService: userService,
            playSound: { sounds.append($0) },
            playHaptic: { haptics.append($0) }
        )
        service.setEnabled(true, for: .voice)
        service.setEnabled(true, for: .music)
        SensoryFeedbackEvent.allCases.forEach(service.play)
        #expect(sounds.isEmpty)
        #expect(haptics.isEmpty)
    }

    @Test func enabledChannelsDispatchEachSupportedEvent() {
        var sounds: [SensoryFeedbackEvent] = []
        var haptics: [SensoryFeedbackEvent] = []
        let service = SensoryFeedbackService(
            userService: userService,
            playSound: { sounds.append($0) },
            playHaptic: { haptics.append($0) }
        )
        service.setEnabled(true, for: .effects)
        service.setEnabled(true, for: .haptics)
        SensoryFeedbackEvent.allCases.forEach(service.play)
        #expect(sounds == SensoryFeedbackEvent.allCases)
        #expect(haptics == SensoryFeedbackEvent.allCases)
    }

    @Test func playEffectRoutesTheSoundOnly() {
        var sounds: [SensoryFeedbackEvent] = []
        var haptics: [SensoryFeedbackEvent] = []
        let service = SensoryFeedbackService(
            userService: userService,
            playSound: { sounds.append($0) },
            playHaptic: { haptics.append($0) }
        )
        service.setEnabled(true, for: .haptics)
        service.setEnabled(false, for: .effects)
        service.playEffect(.touchDown)
        #expect(sounds.isEmpty)
        service.setEnabled(true, for: .effects)
        service.playEffect(.touchDown)
        #expect(sounds == [.touchDown])
        #expect(haptics.isEmpty)
    }

    @Test func channelSettingsPersistOnUser() throws {
        let service = SensoryFeedbackService(userService: userService)
        service.setEnabled(false, for: .voice)
        service.setEnabled(true, for: .music)
        service.setEnabled(true, for: .effects)
        service.setEnabled(true, for: .haptics)
        let restored = SensoryFeedbackService(userService: userService)
        #expect(!restored.isEnabled(.voice))
        #expect(restored.isEnabled(.music))
        #expect(restored.isEnabled(.effects))
        #expect(restored.isEnabled(.haptics))
        let user = try #require(userService.currentUser)
        #expect(!user.voiceEnabled)
        #expect(user.musicEnabled)
        #expect(user.soundEffectsEnabled)
        #expect(user.hapticsEnabled)
    }

    @Test func completeSetupStoresEveryChoiceAndTheFlag() {
        let service = SensoryFeedbackService(userService: userService)
        service.completeSetup([.voice: true, .music: false, .effects: true, .haptics: false])
        #expect(service.setupCompleted)
        #expect(service.isEnabled(.voice))
        #expect(!service.isEnabled(.music))
        #expect(service.isEnabled(.effects))
        #expect(!service.isEnabled(.haptics))
        #expect(SensoryFeedbackService(userService: userService).setupCompleted)
    }

    @Test func completeSetupFillsUnansweredChannelsWithRecommendedValues() {
        let service = SensoryFeedbackService(userService: userService)
        service.completeSetup([.voice: false])
        #expect(!service.isEnabled(.voice))
        #expect(service.isEnabled(.music))
        #expect(service.isEnabled(.effects))
        #expect(service.isEnabled(.haptics))
    }

    @Test func bubbleEventsRespectIndependentChannels() {
        var sounds: [SensoryFeedbackEvent] = []
        var haptics: [SensoryFeedbackEvent] = []
        let service = SensoryFeedbackService(
            userService: userService,
            playSound: { sounds.append($0) },
            playHaptic: { haptics.append($0) }
        )

        service.setEnabled(true, for: .effects)
        service.play(.bubbleMatch)
        service.setEnabled(true, for: .haptics)
        service.setEnabled(false, for: .effects)
        service.play(.bubbleBoardClear)

        #expect(sounds == [.bubbleMatch])
        #expect(haptics == [.bubbleBoardClear])
    }

    @Test func crystalEventsRespectIndependentChannels() {
        var sounds: [SensoryFeedbackEvent] = []
        var haptics: [SensoryFeedbackEvent] = []
        let service = SensoryFeedbackService(
            userService: userService,
            playSound: { sounds.append($0) },
            playHaptic: { haptics.append($0) }
        )

        service.setEnabled(true, for: .effects)
        service.play(.crystalHit)
        service.setEnabled(true, for: .haptics)
        service.setEnabled(false, for: .effects)
        service.play(.crystalFieldClear)

        #expect(sounds == [.crystalHit])
        #expect(haptics == [.crystalFieldClear])
    }

    @Test func crystalEventsMapToGentleSoundsAndHaptics() {
        #expect(SensoryFeedbackService.soundID(for: .crystalHit) == 1104)
        #expect(SensoryFeedbackService.soundID(for: .crystalFieldClear) == 1111)
        #expect(SensoryFeedbackService.haptic(for: .crystalHit) == .impact(.soft))
        #expect(SensoryFeedbackService.haptic(for: .crystalFieldClear) == .notification(.success))
    }

    @Test func systemDispatchersPlayEveryEventWhenBothChannelsAreOn() {
        // Real AudioToolbox and UIKit feedback: the simulator plays a click and ignores haptics.
        let service = SensoryFeedbackService(
            userService: userService,
            playSound: SensoryFeedbackService.systemSound,
            playHaptic: SensoryFeedbackService.systemHaptic
        )
        service.setEnabled(true, for: .effects)
        service.setEnabled(true, for: .haptics)
        SensoryFeedbackEvent.allCases.forEach(service.play)
        #expect(service.isEnabled(.effects) && service.isEnabled(.haptics))
    }
}
