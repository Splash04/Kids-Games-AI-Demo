//
//  SensoryFeedbackService.swift
//  KidsGamesApp
//
//  Parent-controlled sensory channels — voice, music, sound effects and haptics —
//  and the routing that lets an output through only when its channel is on (KG-025).
//

import AudioToolbox
import Observation
import UIKit

/// One parent toggle each. Game events use effects and haptics; voice and music services route
/// their output through `SensoryFeedbackService.route(_:_:)`.
enum SensoryChannel: CaseIterable {
    case voice
    case music
    case effects
    case haptics
}

enum SensoryFeedbackEvent: CaseIterable {
    case safeGap
    case phaseAdvance
    case checkpointReset
    case collectible
    case bubbleMatch
    case bubbleBoardClear
    case crystalHit
    case crystalFieldClear
    case touchDown
}

/// Which system haptic an event plays; kept as data so the mapping is testable without hardware.
enum SensoryHaptic: Equatable {
    case impact(UIImpactFeedbackGenerator.FeedbackStyle)
    case notification(UINotificationFeedbackGenerator.FeedbackType)
}

@MainActor
@Observable
final class SensoryFeedbackService {
    private let userService: DefaultUserService
    @ObservationIgnored private let playSound: @MainActor (SensoryFeedbackEvent) -> Void
    @ObservationIgnored private let playHaptic: @MainActor (SensoryFeedbackEvent) -> Void

    init(
        userService: DefaultUserService,
        playSound: @escaping @MainActor (SensoryFeedbackEvent) -> Void = SensoryFeedbackService.systemSound,
        playHaptic: @escaping @MainActor (SensoryFeedbackEvent) -> Void = SensoryFeedbackService.systemHaptic
    ) {
        self.userService = userService
        self.playSound = playSound
        self.playHaptic = playHaptic
    }

    /// Before the parent setup only voice is on (PD-14).
    static func defaultValue(for channel: SensoryChannel) -> Bool {
        channel == .voice
    }

    /// What the parent setup pre-selects (PD-14: every channel recommended on).
    static func recommendedValue(for channel: SensoryChannel) -> Bool {
        switch channel {
        case .voice, .music, .effects, .haptics: true
        }
    }

    func isEnabled(_ channel: SensoryChannel) -> Bool {
        userService.currentUser?[keyPath: Self.setting(for: channel)] ?? Self.defaultValue(for: channel)
    }

    func setEnabled(_ enabled: Bool, for channel: SensoryChannel) {
        userService.currentUser?[keyPath: Self.setting(for: channel)] = enabled
        try? userService.save()
    }

    /// Whether the parent has answered the first-run setup step.
    var setupCompleted: Bool {
        userService.currentUser?.sensorySetupCompleted ?? false
    }

    /// Stores the parent's answer to every channel and marks the setup as done, in one save.
    func completeSetup(_ choices: [SensoryChannel: Bool]) {
        guard let user = userService.currentUser else { return }
        for channel in SensoryChannel.allCases {
            user[keyPath: Self.setting(for: channel)] = choices[channel] ?? Self.recommendedValue(for: channel)
        }
        user.sensorySetupCompleted = true
        try? userService.save()
    }

    /// Runs `output` only when the parent has `channel` on.
    func route(_ channel: SensoryChannel, _ output: () -> Void) {
        if isEnabled(channel) { output() }
    }

    func play(_ event: SensoryFeedbackEvent) {
        route(.effects) { playSound(event) }
        route(.haptics) { playHaptic(event) }
    }

    /// Plays only the event's sound, for callers whose haptic comes from `HapticService`.
    func playEffect(_ event: SensoryFeedbackEvent) {
        route(.effects) { playSound(event) }
    }

    private static func setting(for channel: SensoryChannel) -> ReferenceWritableKeyPath<User, Bool> {
        switch channel {
        case .voice: \.voiceEnabled
        case .music: \.musicEnabled
        case .effects: \.soundEffectsEnabled
        case .haptics: \.hapticsEnabled
        }
    }

    static func soundID(for event: SensoryFeedbackEvent) -> SystemSoundID {
        switch event {
        case .safeGap: 1104
        case .phaseAdvance: 1111
        case .checkpointReset: 1057
        case .collectible: 1103
        case .bubbleMatch: 1104
        case .bubbleBoardClear: 1111
        case .crystalHit: 1104
        case .crystalFieldClear: 1111
        case .touchDown: 1104
        }
    }

    static func haptic(for event: SensoryFeedbackEvent) -> SensoryHaptic {
        switch event {
        case .safeGap: .impact(.soft)
        case .phaseAdvance: .notification(.success)
        case .checkpointReset: .notification(.warning)
        case .collectible: .impact(.light)
        case .bubbleMatch: .impact(.soft)
        case .bubbleBoardClear: .notification(.success)
        case .crystalHit: .impact(.soft)
        case .crystalFieldClear: .notification(.success)
        case .touchDown: .impact(.light)
        }
    }

    static func systemSound(_ event: SensoryFeedbackEvent) {
        AudioServicesPlaySystemSound(soundID(for: event))
    }

    static func systemHaptic(_ event: SensoryFeedbackEvent) {
        switch haptic(for: event) {
        case let .impact(style): UIImpactFeedbackGenerator(style: style).impactOccurred()
        case let .notification(type): UINotificationFeedbackGenerator().notificationOccurred(type)
        }
    }
}
