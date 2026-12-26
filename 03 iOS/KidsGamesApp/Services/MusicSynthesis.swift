//
//  MusicSynthesis.swift
//  KidsGamesApp
//
//  Soft marimba-like tones on the C-major pentatonic scale, synthesized sample by sample (KG-048): the
//  scale, the envelope, the motif and bed scores, and the renderer the audio engine pulls from. Pure
//  value types, so every rule here is tested without audio hardware. Contract:
//  .okf/architecture/speech-engine.md (Music); loudness limits: .okf/design/photosensitive-safety.md.
//

import Foundation

nonisolated enum MusicScale {
    /// C, D, E, G, A: any combination sounds consonant, so motifs and free play never sound wrong.
    static let pitchClasses: Set<Int> = [0, 2, 4, 7, 9]
    private static let degrees = [0, 2, 4, 7, 9]
    /// C4.
    static let root = 60

    /// The MIDI note `step` scale degrees above C4 (negative steps go below it).
    static func note(step: Int) -> Int {
        let octave = step >= 0 ? step / degrees.count : (step - degrees.count + 1) / degrees.count
        return root + octave * 12 + degrees[step - octave * degrees.count]
    }

    static func frequency(midi: Int) -> Double {
        440 * pow(2, Double(midi - 69) / 12)
    }
}

nonisolated struct MusicNote: Equatable, Sendable {
    let midi: Int
    /// Seconds from the start of its score.
    let start: Double
    let duration: Double
    let velocity: Double
}

nonisolated enum MusicEnvelope {
    /// A gentle rise from silence: no note ever starts at full level.
    static let attack: Double = 0.04
    /// The long, soft tail of a struck bar.
    static let release: Double = 1.2

    /// The level `t` seconds after a note held for `duration` started: a linear attack from 0, held
    /// at 1, then an exponential release that ends at 0.
    static func amplitude(at elapsed: Double, duration: Double, release: Double = release) -> Double {
        guard elapsed >= 0 else { return 0 }
        if elapsed < attack { return elapsed / attack }
        let held = max(duration, attack)
        if elapsed < held { return 1 }
        let tail = elapsed - held
        guard tail < release else { return 0 }
        return exp(-6.9 * tail / release)
    }

    static func isFinished(at elapsed: Double, duration: Double) -> Bool {
        elapsed >= max(duration, attack) + release
    }
}

nonisolated enum MusicPolicy {
    /// The loudest the music ever gets (linear output level); the renderer soft-limits to it.
    static let maxVolume: Double = 0.5
    /// The share of `maxVolume` left while the voice speaks.
    static let duckFactor: Double = 0.3
    /// Seconds for the master level to travel from silence to `maxVolume`: every start is a fade-in.
    static let gainRamp: Double = 0.5
    static let motifVelocity: Double = 0.6
    static let bedVelocity: Double = 0.15
    static let motifSpacing: Double = 0.35
    static let motifNoteLength: Double = 0.3
    static let bedSpacing: Double = 1.5
    static let bedNoteLength: Double = 1.2
    /// The marimba-like overtone: two octaves up, quiet, fading twice as fast.
    static let overtoneRatio: Double = 4
    static let overtoneLevel: Double = 0.15
}

nonisolated enum MusicScore {
    /// One note per pitch, evenly spaced.
    static func motif(_ midi: [Int]) -> [MusicNote] {
        midi.enumerated().map { index, note in
            MusicNote(midi: note, start: Double(index) * MusicPolicy.motifSpacing,
                      duration: MusicPolicy.motifNoteLength, velocity: MusicPolicy.motifVelocity)
        }
    }

    /// A slow, quiet arpeggio on C, E, G and A that loops.
    static let bed: [MusicNote] = [60, 64, 67, 69, 67, 64].enumerated().map { index, note in
        MusicNote(midi: note, start: Double(index) * MusicPolicy.bedSpacing,
                  duration: MusicPolicy.bedNoteLength, velocity: MusicPolicy.bedVelocity)
    }

    static var bedLength: Double { Double(bed.count) * MusicPolicy.bedSpacing }
}

/// Renders scheduled notes and the looping bed into mono samples. The master level slews toward its
/// target (never jumps), and the output is soft-limited so it can never exceed `MusicPolicy.maxVolume`.
nonisolated struct ToneRenderer: Sendable {
    let sampleRate: Double
    /// Seconds rendered so far.
    private(set) var time: Double = 0
    private(set) var gain: Double = 0
    var targetGain: Double = 0
    private var notes: [MusicNote] = []
    /// Kept apart from `notes` so stopping the bed can drop the loop's notes that have not started.
    private var bedNotes: [MusicNote] = []
    private var bedOn = false
    private var nextBedLoop: Double = 0

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
    }

    /// Schedules `score` to start now.
    mutating func play(_ score: [MusicNote]) {
        notes += score.map { MusicNote(midi: $0.midi, start: time + $0.start, duration: $0.duration, velocity: $0.velocity) }
    }

    /// Drops the motif notes that have not started; the ones already sounding ring out.
    mutating func stopMotif() {
        // A note starting exactly now has not sounded yet either.
        notes.removeAll { $0.start >= time }
    }

    /// Starts the bed loop now, or lets the notes already sounding ring out and drops the rest.
    mutating func setBed(_ on: Bool) {
        if on, !bedOn { nextBedLoop = time }
        if !on { bedNotes.removeAll { $0.start > time } }
        bedOn = on
    }

    mutating func render(frames: Int) -> [Float] {
        var samples = [Float](repeating: 0, count: frames)
        samples.withUnsafeMutableBufferPointer { render(into: $0) }
        return samples
    }

    mutating func render(into buffer: UnsafeMutableBufferPointer<Float>) {
        let step = 1 / sampleRate
        let slew = MusicPolicy.maxVolume / MusicPolicy.gainRamp * step
        scheduleBed(until: time + Double(buffer.count) * step)
        for index in buffer.indices {
            gain += max(-slew, min(slew, targetGain - gain))
            // Two loops, never `notes + bedNotes`: this runs per sample on the audio thread, which must not allocate.
            var sum = 0.0
            for note in notes { sum += Self.sample(note, at: time) }
            for note in bedNotes { sum += Self.sample(note, at: time) }
            buffer[index] = Float(MusicPolicy.maxVolume * tanh(gain * sum / MusicPolicy.maxVolume))
            time += step
        }
        notes.removeAll { MusicEnvelope.isFinished(at: time - $0.start, duration: $0.duration) }
        bedNotes.removeAll { MusicEnvelope.isFinished(at: time - $0.start, duration: $0.duration) }
    }

    /// One note's marimba-like sample: the body plus a quiet overtone two octaves up that fades faster.
    private static func sample(_ note: MusicNote, at time: Double) -> Double {
        let elapsed = time - note.start
        guard elapsed >= 0 else { return 0 }
        let frequency = MusicScale.frequency(midi: note.midi)
        let body = MusicEnvelope.amplitude(at: elapsed, duration: note.duration) * sin(2 * .pi * frequency * elapsed)
        let overtone = MusicPolicy.overtoneLevel
            * MusicEnvelope.amplitude(at: elapsed, duration: note.duration, release: MusicEnvelope.release / 2)
            * sin(2 * .pi * frequency * MusicPolicy.overtoneRatio * elapsed)
        return note.velocity * (body + overtone)
    }

    private mutating func scheduleBed(until end: Double) {
        while bedOn, nextBedLoop < end {
            bedNotes += MusicScore.bed.map {
                MusicNote(midi: $0.midi, start: nextBedLoop + $0.start, duration: $0.duration, velocity: $0.velocity)
            }
            nextBedLoop += MusicScore.bedLength
        }
    }
}
