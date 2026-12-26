//
//  VoiceService.swift
//  KidsGamesApp
//
//  Speaks a word, its syllables, its sound word or a phrase, one syllable at a time and then whole,
//  or a pre-written line whole at natural pace (KG-080), and tells the caller as each part starts so
//  syllable beads and haptic ticks follow it (KG-047).
//  Each part comes from the parent's recording, then a bundled recording, then Russian TTS; only TTS
//  is real so far. Contract: .okf/architecture/speech-engine.md (Voice playback).
//

import Foundation
import Observation

/// Text with its syllables, as the voice speaks it. Services sit below the lexicon, so the lexicon maps
/// its words onto this (`Speakable+Lexicon.swift`).
nonisolated struct VoiceText: Hashable, Sendable {
    let text: String
    let syllables: [String]
}

nonisolated enum Speakable: Hashable, Sendable {
    /// Syllable by syllable, then the whole word. `id` keys the word's recordings.
    case word(id: String, VoiceText)
    /// The syllables only.
    case syllables(id: String, VoiceText)
    /// The sound word (`гав`, `гав`) syllable by syllable, then whole; nothing when it is empty.
    case soundWord(id: String, syllables: [String])
    /// Every part's syllables in order, then the whole phrase. The caller has already chosen the words.
    case phrase(parts: [VoiceText])
    /// A whole pre-written line, spoken at natural pace with no syllable beads. `id` keys its recordings.
    case line(id: String, VoiceText)
}

nonisolated enum VoicePart: Hashable, Sendable {
    case word
    case syllable(Int)
    case soundWord
    case line
}

/// What a recording is stored under: one lexicon word and one part of it.
nonisolated struct VoiceRecordingKey: Hashable, Sendable {
    let word: String
    let part: VoicePart
}

/// One utterance: its text, the recording that may replace it, and its bead when it is a syllable.
nonisolated struct VoiceStep: Hashable, Sendable {
    let text: String
    var key: VoiceRecordingKey?
    var syllableIndex: Int?
    var pace: VoicePace = .teaching
}

nonisolated enum VoicePace: Hashable, Sendable {
    /// Slowed for a learner's word.
    case teaching
    /// A whole line, as it would be said.
    case natural
}

nonisolated enum VoiceEvent: Hashable, Sendable {
    case syllableStarted(index: Int, text: String)
    case wholeStarted(text: String)
    /// The last event when a part could not be played: what came before it was all that was heard.
    case failed
}

nonisolated enum VoicePolicy {
    static let syllableGap: Duration = .milliseconds(350)
    /// How long the launch waits for the warm-up's utterance to finish once it has started (KG-065).
    static let warmUpLimit: Duration = .seconds(3)
    static let language = "ru-RU"
    /// Applied to `AVSpeechUtteranceDefaultSpeechRate`: slower than default for teaching, default for a line.
    static func rateScale(for pace: VoicePace) -> Float {
        switch pace {
        case .teaching: 0.8
        case .natural: 1.0
        }
    }
    /// Slightly raised.
    static let pitch: Float = 1.1

    enum Quality: Int, Comparable, Sendable {
        case standard, enhanced, premium

        static func < (lhs: Quality, rhs: Quality) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    struct Candidate: Equatable, Sendable {
        let identifier: String
        let language: String
        let quality: Quality
    }

    /// The best installed Russian voice: premium, then enhanced, then the default one.
    static func bestVoice(from candidates: [Candidate]) -> String? {
        candidates.filter { $0.language == language }.max { $0.quality < $1.quality }?.identifier
    }

    /// The best installed Russian voice, else the system's Russian voice (`languageDefault`); nil means
    /// no Russian voice at all, and never another language's (KG-066).
    static func voiceIdentifier(installed candidates: [Candidate], languageDefault: String?) -> String? {
        bestVoice(from: candidates) ?? languageDefault
    }
}

nonisolated enum VoiceScript {
    static func steps(for speakable: Speakable) -> [VoiceStep] {
        switch speakable {
        case let .word(id, word):
            return syllableSteps(word.syllables, of: id) + [VoiceStep(text: word.text, key: VoiceRecordingKey(word: id, part: .word))]
        case let .syllables(id, word):
            return syllableSteps(word.syllables, of: id)
        case let .soundWord(id, sound):
            guard !sound.isEmpty else { return [] }
            return syllableSteps(sound, of: nil)
                + [VoiceStep(text: sound.joined(separator: " "), key: VoiceRecordingKey(word: id, part: .soundWord))]
        case let .phrase(parts):
            guard !parts.isEmpty else { return [] }
            return syllableSteps(parts.flatMap(\.syllables), of: nil)
                + [VoiceStep(text: parts.map(\.text).joined(separator: " "))]
        case let .line(id, line):
            guard !line.text.isEmpty else { return [] }
            return [VoiceStep(text: line.text, key: VoiceRecordingKey(word: id, part: .line), pace: .natural)]
        }
    }

    /// A word's own syllables may have recordings; a sound word's or a phrase's do not.
    private static func syllableSteps(_ syllables: [String], of word: String?) -> [VoiceStep] {
        syllables.enumerated().map { index, text in
            VoiceStep(text: text, key: word.map { VoiceRecordingKey(word: $0, part: .syllable(index)) }, syllableIndex: index)
        }
    }
}

/// The DEBUG console line for each part as it starts, so a parent can name a misread phrase (KG-091).
nonisolated enum VoiceLog {
    enum Source: String, Sendable {
        case parentRecording = "parent recording"
        case bundledRecording = "bundled recording"
        case speech
    }

    /// `[voice] reflex-tap-2 line «Ха-ха!» — speech`; a part with no recording key shows `—`.
    static func line(for step: VoiceStep, source: Source) -> String {
        let name = step.key.map { "\($0.word) \(partName($0.part))" } ?? "—"
        return "[voice] \(name) «\(step.text)» — \(source.rawValue)"
    }

    private static func partName(_ part: VoicePart) -> String {
        switch part {
        case .word: "word"
        case .syllable(let index): "syllable \(index)"
        case .soundWord: "sound word"
        case .line: "line"
        }
    }

    static func record(_ step: VoiceStep, source: Source) {
        #if DEBUG
        NSLog("%@", line(for: step, source: source))
        #endif
    }
}

/// Where recordings are found: the parent's own, later the bundled studio ones.
protocol VoiceRecordingStore {
    func recording(for key: VoiceRecordingKey) -> URL?
}

struct EmptyVoiceRecordingStore: VoiceRecordingStore {
    func recording(for key: VoiceRecordingKey) -> URL? { nil }
}

/// Plays one part and returns when it has finished; throws `CancellationError` when its task is cancelled.
protocol VoiceAudio: AnyObject {
    func speak(_ text: String, pace: VoicePace) async throws
    func play(recording: URL) async throws
    /// Loads whatever the first utterance would otherwise load in front of the child (KG-065).
    func warmUp() async
}

extension VoiceAudio {
    func warmUp() async {}
}

@Observable
final class VoiceService {
    /// True while a part is playing or between parts: the signal music ducks under.
    private(set) var isSpeaking = false

    @ObservationIgnored private let sensoryFeedback: SensoryFeedbackService
    @ObservationIgnored private let audio: VoiceAudio
    @ObservationIgnored private let parentRecordings: VoiceRecordingStore
    @ObservationIgnored private let bundledRecordings: VoiceRecordingStore
    @ObservationIgnored private let pause: @MainActor (Duration) async throws -> Void
    @ObservationIgnored private var playback: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    init(
        sensoryFeedback: SensoryFeedbackService,
        audio: VoiceAudio,
        parentRecordings: VoiceRecordingStore = EmptyVoiceRecordingStore(),
        bundledRecordings: VoiceRecordingStore = EmptyVoiceRecordingStore(),
        pause: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.sensoryFeedback = sensoryFeedback
        self.audio = audio
        self.parentRecordings = parentRecordings
        self.bundledRecordings = bundledRecordings
        self.pause = pause
    }

    /// Takes the voice's first-use load at a calm moment: `AppServices.bootstrap` calls it behind the
    /// launch backdrop, before any screen the child touches (KG-065). The voice load inside the
    /// synthesizer's first `speak` is synchronous on the main actor and cannot be interrupted — it is the
    /// work being moved here. `VoicePolicy.warmUpLimit` caps only what comes after: a synthesizer that
    /// never reports the silent utterance finished is cancelled, not waited for.
    func warmUp() async {
        let warming = Task { await audio.warmUp() }
        let limit = Task {
            try? await pause(VoicePolicy.warmUpLimit)
            warming.cancel()
        }
        await warming.value
        limit.cancel()
    }

    /// Plays `speakable` and streams each part's start. The stream finishes when the last part ends;
    /// ending it early (a cancelled consumer) stops the voice. A new call stops the one before. With the
    /// voice channel off nothing plays and the stream finishes at once; turned off while speaking, the
    /// voice stops before its next part.
    func speak(_ speakable: Speakable) -> AsyncStream<VoiceEvent> {
        playback?.cancel()
        let (stream, continuation) = AsyncStream.makeStream(of: VoiceEvent.self)
        guard sensoryFeedback.isEnabled(.voice) else {
            continuation.finish()
            return stream
        }
        generation += 1
        let current = generation
        let steps = VoiceScript.steps(for: speakable)
        // Holds the service until the steps end: playback is bounded and its owner may not keep a reference.
        let task = Task {
            await self.play(steps, generation: current, to: continuation)
            continuation.finish()
        }
        playback = task
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    private func play(_ steps: [VoiceStep], generation current: Int,
                      to continuation: AsyncStream<VoiceEvent>.Continuation) async {
        isSpeaking = true
        defer { if generation == current { isSpeaking = false } }
        for (index, step) in steps.enumerated() {
            do {
                if index > 0 { try await pause(VoicePolicy.syllableGap) }
                try Task.checkCancellation()
                guard sensoryFeedback.isEnabled(.voice) else { return }
                continuation.yield(step.syllableIndex.map { .syllableStarted(index: $0, text: step.text) }
                    ?? .wholeStarted(text: step.text))
                try await say(step)
            } catch is CancellationError {
                return
            } catch {
                continuation.yield(.failed)
                return
            }
        }
    }

    /// The parent's recording, then the bundled one, then speech; a recording that fails falls back.
    private func say(_ step: VoiceStep) async throws {
        if let key = step.key {
            let recordings: [(VoiceLog.Source, URL?)] = [
                (.parentRecording, parentRecordings.recording(for: key)),
                (.bundledRecording, bundledRecordings.recording(for: key))
            ]
            for case let (source, url?) in recordings {
                do {
                    VoiceLog.record(step, source: source)
                    try await audio.play(recording: url)
                    return
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    try Task.checkCancellation()
                }
            }
        }
        VoiceLog.record(step, source: .speech)
        try await audio.speak(step.text, pace: step.pace)
    }
}
