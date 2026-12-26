//
//  HapticService.swift
//  KidsGamesApp
//
//  Core Haptics patterns for touch, success, rumble and footsteps (KG-046), behind the parent's
//  haptics channel. iPads have no haptic engine, so there the service is a no-op and the visual
//  squish and the tick sound carry the response (.okf/design/touch-response.md).
//

import CoreHaptics
import Foundation

/// One haptic event, kept as data so the patterns are testable without hardware.
nonisolated struct HapticEvent: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case transient
        case continuous
    }

    let kind: Kind
    let time: TimeInterval
    var duration: TimeInterval = 0
    let intensity: Float
    let sharpness: Float
}

nonisolated enum HapticPattern: Equatable, Sendable {
    /// Touch-down and syllable beads: one light transient.
    case tick
    /// Round complete: two gentle transients.
    case softSuccess
    /// The motorbike: smoothed voice loudness (0…1) scaled by `rumbleScale`.
    case rumble(loudness: Float)
    /// Dinosaur steps: a soft, low-sharpness thud.
    case footstep

    static let rumbleScale: Float = 0.6
    static let rumbleDuration: TimeInterval = 0.25
    static let softSuccessGap: TimeInterval = 0.15

    var events: [HapticEvent] {
        switch self {
        case .tick:
            [HapticEvent(kind: .transient, time: 0, intensity: 0.5, sharpness: 0.3)]
        case .softSuccess:
            [HapticEvent(kind: .transient, time: 0, intensity: 0.4, sharpness: 0.2),
             HapticEvent(kind: .transient, time: Self.softSuccessGap, intensity: 0.5, sharpness: 0.2)]
        case let .rumble(loudness):
            [HapticEvent(kind: .continuous, time: 0, duration: Self.rumbleDuration,
                         intensity: min(max(loudness, 0), 1) * Self.rumbleScale, sharpness: 0.2)]
        case .footstep:
            [HapticEvent(kind: .transient, time: 0, intensity: 0.6, sharpness: 0.1)]
        }
    }
}

/// Plays a list of haptic events; the real one wraps `CHHapticEngine`, tests use a fake.
protocol HapticEngine: AnyObject {
    func play(_ events: [HapticEvent])
}

final class CoreHapticEngine: HapticEngine {
    private let engine: CHHapticEngine?

    init() {
        engine = try? CHHapticEngine()
        engine?.playsHapticsOnly = true
        engine?.isAutoShutdownEnabled = true
    }

    /// Haptics are never essential: a failure to start or play is dropped, never surfaced.
    func play(_ events: [HapticEvent]) {
        guard let engine, let pattern = try? CHHapticPattern(events: events.map(Self.event), parameters: []) else {
            return
        }
        try? engine.start()
        try? engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
    }

    private static func event(_ event: HapticEvent) -> CHHapticEvent {
        CHHapticEvent(
            eventType: event.kind == .transient ? .hapticTransient : .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: event.intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: event.sharpness)
            ],
            relativeTime: event.time,
            duration: event.duration
        )
    }
}

final class HapticService {
    private let sensoryFeedback: SensoryFeedbackService
    private let supportsHaptics: Bool
    private let makeEngine: @MainActor () -> HapticEngine
    private var engine: HapticEngine?

    init(
        sensoryFeedback: SensoryFeedbackService,
        supportsHaptics: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics,
        makeEngine: @escaping @MainActor () -> HapticEngine = { CoreHapticEngine() }
    ) {
        self.sensoryFeedback = sensoryFeedback
        self.supportsHaptics = supportsHaptics
        self.makeEngine = makeEngine
    }

    /// Plays `pattern` when the hardware has haptics and the parent has the haptics channel on.
    /// Without haptic hardware no engine is ever created.
    func play(_ pattern: HapticPattern) {
        guard supportsHaptics else { return }
        sensoryFeedback.route(.haptics) {
            let engine = engine ?? makeEngine()
            self.engine = engine
            engine.play(pattern.events)
        }
    }
}
