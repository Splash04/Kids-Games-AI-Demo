//
//  MicrophoneService.swift
//  KidsGamesApp
//
//  Listens for one utterance and echoes it back pitched up (KG-049). It listens only when asked and only
//  when its MicrophoneAccess gate allows it — in production `ParentMicrophoneAccess`: the parent's
//  setting and the iOS permission together (KG-070). Half-duplex: frames are ignored while the app speaks or plays,
//  and the input is stopped before the echo. Callers get events, never samples; the samples stay in an
//  in-memory ring of at most 5 s and are discarded after the echo. Rules: .okf/architecture/privacy.md.
//

import Foundation
import Observation

nonisolated enum ListeningPolicy {
    static let frameDuration: Double = 0.02
    static let endSilence: Double = 0.6
    static let maxUtterance: Double = 5
}

/// What one utterance was: never the audio itself.
nonisolated struct ListeningSummary: Equatable, Sendable {
    let duration: Double
    let syllables: Int
    let peakLoudness: Double
}

/// `VoiceEvent` is the voice service's; these are what the microphone hears.
nonisolated enum ListeningEvent: Equatable, Sendable {
    case started
    /// Smoothed loudness, 0…1.
    case level(Double)
    case ended(ListeningSummary)
    /// The last event when the echo could not play; the utterance itself was heard.
    case echoFailed
    /// The only event when the microphone could not start: never confused with silence (KG-071).
    case inputFailed
}

/// Turns 20 ms frames into listening events. `SpeechSignal` (SpeechCore) is the real one; the App hub
/// supplies it, because Services sit below the speech module.
nonisolated protocol ListeningAnalyzer {
    mutating func process(_ frame: [Float]) -> [ListeningEvent]
}

/// Hears nothing: the default until the App hub supplies `SpeechSignal`.
nonisolated struct SilentListeningAnalyzer: ListeningAnalyzer {
    mutating func process(_ frame: [Float]) -> [ListeningEvent] { [] }
}

/// The parent's microphone setting and the iOS permission, together.
protocol MicrophoneAccess {
    var isAllowed: Bool { get }
}

/// Always closed: tests and previews use it; production uses `ParentMicrophoneAccess` (KG-070).
struct ClosedMicrophoneAccess: MicrophoneAccess {
    var isAllowed: Bool { false }
}

/// 20 ms frames of mono input while started.
protocol MicrophoneInput: AnyObject {
    var sampleRate: Double { get }
    func start() throws -> AsyncStream<[Float]>
    func stop()
}

/// Plays samples held in memory, pitched; returns when they have played, throws when cancelled.
protocol EchoPlayer: AnyObject {
    func play(_ samples: [Float], sampleRate: Double, pitchCents: Float) async throws
}

nonisolated enum EchoPolicy {
    static let minCents: Float = 400
    static let maxCents: Float = 700
    /// The default; the parent will be able to adjust it within the range.
    static let pitchCents: Float = 550

    static func clamped(_ cents: Float) -> Float {
        min(max(cents, minCents), maxCents)
    }

    /// The utterance to echo from what the ring holds: its voiced part, never more than 5 s. A capped
    /// utterance has no trailing silence to drop.
    static func echoSamples(from recent: [Float], summary: ListeningSummary, sampleRate: Double) -> [Float] {
        let capped = summary.duration >= ListeningPolicy.maxUtterance
        let trailing = capped ? 0 : Int(ListeningPolicy.endSilence * sampleRate)
        let wanted = min(Int(ListeningPolicy.maxUtterance * sampleRate), Int(summary.duration * sampleRate) + trailing)
        return Array(recent.suffix(wanted).dropLast(trailing))
    }
}

/// The last `capacity` samples, in memory only.
nonisolated struct SampleRing {
    let capacity: Int
    private(set) var samples: [Float] = []

    init(capacity: Int) {
        self.capacity = max(0, capacity)
    }

    mutating func append(_ frame: [Float]) {
        samples += frame
        if samples.count > capacity { samples.removeFirst(samples.count - capacity) }
    }

    mutating func removeAll() {
        samples.removeAll(keepingCapacity: false)
    }
}

@Observable
final class MicrophoneService {
    /// True only while the input runs: the microphone indicator's whole lifetime.
    private(set) var isListening = false

    @ObservationIgnored private let access: MicrophoneAccess
    @ObservationIgnored private let input: MicrophoneInput
    @ObservationIgnored private let echoPlayer: EchoPlayer
    @ObservationIgnored private let makeAnalyzer: @MainActor () -> any ListeningAnalyzer
    @ObservationIgnored private let isAppSounding: @MainActor () -> Bool
    @ObservationIgnored private var session: Task<Void, Never>?
    /// How many samples the last echo held; the samples themselves are gone. For tests.
    @ObservationIgnored private(set) var heldSamples = 0

    init(
        access: MicrophoneAccess = ClosedMicrophoneAccess(),
        input: MicrophoneInput,
        echoPlayer: EchoPlayer,
        makeAnalyzer: @escaping @MainActor () -> any ListeningAnalyzer,
        isAppSounding: @escaping @MainActor () -> Bool
    ) {
        self.access = access
        self.input = input
        self.echoPlayer = echoPlayer
        self.makeAnalyzer = makeAnalyzer
        self.isAppSounding = isAppSounding
    }

    /// Listens for one utterance, streaming its events, then echoes it (when `echo`) and finishes.
    /// With the gate closed nothing starts and the stream finishes at once. Ending the stream early (a
    /// cancelled consumer) stops the input and the echo. A new call stops the one before and starts only
    /// once it has stopped its input: the engine allows one tap per bus.
    func listenOnce(echo: Bool = true) -> AsyncStream<ListeningEvent> {
        let previous = session
        previous?.cancel()
        let (stream, continuation) = AsyncStream.makeStream(of: ListeningEvent.self)
        guard access.isAllowed else {
            continuation.finish()
            return stream
        }
        let task = Task {
            await previous?.value
            await self.run(echo: echo, to: continuation)
            continuation.finish()
        }
        session = task
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    private func run(echo: Bool, to continuation: AsyncStream<ListeningEvent>.Continuation) async {
        guard !Task.isCancelled else { return }
        let frames: AsyncStream<[Float]>
        do {
            frames = try input.start()
        } catch {
            continuation.yield(.inputFailed)
            return
        }
        isListening = true
        let sampleRate = input.sampleRate
        var ring = SampleRing(capacity: Int(ListeningPolicy.maxUtterance * sampleRate))
        var analyzer = makeAnalyzer()
        var summary: ListeningSummary?
        for await frame in frames {
            if Task.isCancelled { break }
            // Half-duplex: whatever the microphone hears while the app speaks or plays is the app.
            if isAppSounding() {
                analyzer = makeAnalyzer()
                ring.removeAll()
                continue
            }
            ring.append(frame)
            for event in analyzer.process(frame) {
                continuation.yield(event)
                if case let .ended(ended) = event { summary = ended }
            }
            if summary != nil { break }
        }
        input.stop()
        isListening = false
        defer { ring.removeAll() }
        guard echo, let summary, !Task.isCancelled else { return }
        await playEcho(EchoPolicy.echoSamples(from: ring.samples, summary: summary, sampleRate: sampleRate),
                       sampleRate: sampleRate, to: continuation)
    }

    /// Plays the utterance back; a failure other than cancellation ends the stream with `echoFailed`.
    private func playEcho(_ samples: [Float], sampleRate: Double,
                          to continuation: AsyncStream<ListeningEvent>.Continuation) async {
        heldSamples = samples.count
        do {
            try await echoPlayer.play(samples, sampleRate: sampleRate, pitchCents: EchoPolicy.pitchCents)
        } catch is CancellationError {
            return
        } catch {
            continuation.yield(.echoFailed)
        }
    }
}
