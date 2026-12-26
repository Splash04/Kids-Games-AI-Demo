//
//  SystemVoiceAudio.swift
//  KidsGamesApp
//
//  Russian TTS for VoiceService through AVSpeechSynthesizer (KG-047): the best installed ru-RU voice,
//  else the system's ru-RU voice, else nothing at all (KG-066), slower than default and slightly
//  raised, one utterance per call. The delegate's finish and cancel callbacks resume the waiting call;
//  cancelling the call stops the voice (KG-045).
//

import AVFoundation
import Synchronization

enum VoiceAudioError: Error {
    /// Recording playback arrives with the parent voice studio; until then every part is spoken.
    case recordingsUnsupported
    case interrupted
    /// No Russian voice exists on the device: nothing is spoken rather than Cyrillic in another voice.
    case noRussianVoice
}

final class SystemVoiceAudio: NSObject, VoiceAudio, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let voice: AVSpeechSynthesisVoice?
    private nonisolated let pending = PendingUtterance()
    private var current: ObjectIdentifier?
    /// When the last utterance was handed to the synthesizer, and how long it took to start (KG-065).
    private nonisolated let handedOver = Mutex<ContinuousClock.Instant?>(nil)
    private nonisolated let startLatency = Mutex<Duration?>(nil)

    /// From handing the last utterance over to its first sound; nil until it has started.
    var lastStartLatency: Duration? { startLatency.withLock { $0 } }

    convenience override init() {
        self.init(voices: AVSpeechSynthesisVoice.speechVoices(),
                  languageDefault: AVSpeechSynthesisVoice(language: VoicePolicy.language))
    }

    /// `voices` are the installed ones; `languageDefault` is the system's ru-RU voice, when it has one.
    init(voices: [AVSpeechSynthesisVoice], languageDefault: AVSpeechSynthesisVoice?) {
        voice = VoicePolicy.voiceIdentifier(installed: voices.map(Self.candidate),
                                            languageDefault: languageDefault?.identifier)
            .flatMap(AVSpeechSynthesisVoice.init(identifier:))
        super.init()
        synthesizer.delegate = self
        #if DEBUG
        NSLog("%@", voice.map { "[voice] using \($0.identifier) (quality \($0.quality.rawValue))" }
            ?? "[voice] no Russian voice available: nothing is spoken")
        #endif
    }

    func speak(_ text: String, pace: VoicePace) async throws {
        try Task.checkCancellation()
        guard let voice else { throw VoiceAudioError.noRussianVoice }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * VoicePolicy.rateScale(for: pace)
        utterance.pitchMultiplier = VoicePolicy.pitch
        try await perform(utterance)
    }

    /// Loads the voice at a calm moment (KG-065): the synthesizer's first utterance loads its voices on
    /// the main actor, so one silent utterance before any screen the child touches takes that wait.
    /// Nothing happens without a Russian voice, and a failure never matters.
    func warmUp() async {
        guard let voice else { return }
        let utterance = AVSpeechUtterance(string: "а")
        utterance.voice = voice
        utterance.volume = 0
        try? await perform(utterance)
    }

    /// Speaks `utterance` and returns when it finishes; throws when cancelled or interrupted.
    private func perform(_ utterance: AVSpeechUtterance) async throws {
        let id = ObjectIdentifier(utterance)
        // A call still waiting on an older utterance is superseded: its continuation is resumed in
        // wait(_:_:), and its utterance must not keep playing ahead of this one.
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        current = id
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in // conv:allow concurrency_continuation didFinish/didCancel, onCancel, or wait() on an earlier cancel resumes it
                if pending.wait(id, continuation) {
                    startLatency.withLock { $0 = nil }
                    handedOver.withLock { $0 = ContinuousClock.now }
                    synthesizer.speak(utterance)
                }
            }
        } onCancel: {
            pending.cancel(id)
            Task { @MainActor [weak self] in self?.stop(id) }
        }
    }

    func play(recording: URL) async throws {
        throw VoiceAudioError.recordingsUnsupported
    }

    /// Stops only the utterance the cancelled call started, never a newer one.
    private func stop(_ id: ObjectIdentifier) {
        guard current == id else { return }
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        guard let start = handedOver.withLock({ $0 }) else { return }
        let latency = ContinuousClock.now - start
        startLatency.withLock { $0 = latency }
        #if DEBUG
        let milliseconds = latency.components.seconds * 1000 + latency.components.attoseconds / 1_000_000_000_000_000
        NSLog("[voice] started after %lld ms", milliseconds)
        #endif
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        pending.finish(ObjectIdentifier(utterance), with: nil)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        pending.finish(ObjectIdentifier(utterance), with: VoiceAudioError.interrupted)
    }

    private static func candidate(_ voice: AVSpeechSynthesisVoice) -> VoicePolicy.Candidate {
        let quality: VoicePolicy.Quality = switch voice.quality {
        case .premium: .premium
        case .enhanced: .enhanced
        default: .standard
        }
        return VoicePolicy.Candidate(identifier: voice.identifier, language: voice.language, quality: quality)
    }
}

/// The one utterance in flight, as a resumable continuation. Each path resumes it exactly once: the
/// delegate's finish or cancel for that utterance, the call's cancellation, a newer call's `wait`
/// superseding it, or — when the cancellation came first — `wait` itself. A cancel only ever resumes
/// its own call: one for a call that is not waiting (an early or stale cancel) is remembered beside the
/// waiting slot, never in it, so a newer waiting call is kept (KG-066). Nonisolated: delegate callbacks
/// arrive from anywhere.
nonisolated final class PendingUtterance: Sendable {
    private struct Waiting {
        let id: ObjectIdentifier
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var waiting: Waiting?
        /// A call cancelled before its wait began; any other wait forgets it.
        var cancelledEarly: ObjectIdentifier?
    }

    private let state = Mutex(State())

    /// Stores the continuation and returns true; resumes it at once and returns false when this
    /// utterance's call was already cancelled, leaving any waiting call alone. A continuation still
    /// waiting for an older utterance is resumed with a cancellation, never dropped.
    func wait(_ id: ObjectIdentifier, _ continuation: CheckedContinuation<Void, any Error>) -> Bool {
        let (cancelled, superseded) = state.withLock { state -> (Bool, CheckedContinuation<Void, any Error>?) in
            if state.cancelledEarly == id {
                state.cancelledEarly = nil
                return (true, nil)
            }
            state.cancelledEarly = nil
            let older = state.waiting?.continuation
            state.waiting = Waiting(id: id, continuation: continuation)
            return (false, older)
        }
        superseded?.resume(throwing: CancellationError())
        if cancelled { continuation.resume(throwing: CancellationError()) }
        return !cancelled
    }

    func finish(_ id: ObjectIdentifier, with error: (any Error)?) {
        guard let continuation = take(id) else { return }
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
    }

    func cancel(_ id: ObjectIdentifier) {
        let continuation = state.withLock { state -> CheckedContinuation<Void, any Error>? in
            if let waiting = state.waiting, waiting.id == id {
                state.waiting = nil
                return waiting.continuation
            }
            state.cancelledEarly = id
            return nil
        }
        continuation?.resume(throwing: CancellationError())
    }

    private func take(_ id: ObjectIdentifier) -> CheckedContinuation<Void, any Error>? {
        state.withLock { state in
            guard let waiting = state.waiting, waiting.id == id else { return nil }
            state.waiting = nil
            return waiting.continuation
        }
    }
}
