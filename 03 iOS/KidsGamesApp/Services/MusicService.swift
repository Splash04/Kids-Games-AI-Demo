//
//  MusicService.swift
//  KidsGamesApp
//
//  Word motifs and a quiet looping bed, synthesized on the pentatonic scale (KG-048). Plays only with
//  the music channel on, ducks while VoiceService speaks, and fades out when the channel is turned off.
//  Services sit below the lexicon, so a motif arrives as MIDI notes (`LexiconWord.motifMIDI`).
//

import Foundation
import Observation

/// Where rendered music goes; the real one is `SynthMusicEngine`, tests use a fake.
protocol MusicEngine: AnyObject {
    func play(_ notes: [MusicNote])
    /// Drops the motif notes that have not started.
    func stopMotif()
    func setBed(_ on: Bool)
    /// The master level to slew toward, never jump to.
    func setTargetGain(_ gain: Double)
}

@Observable
final class MusicService {
    private(set) var isBedPlaying = false
    private(set) var isDucked = false

    @ObservationIgnored private let sensoryFeedback: SensoryFeedbackService
    @ObservationIgnored private let voice: VoiceService
    @ObservationIgnored private let makeEngine: @MainActor () -> MusicEngine
    @ObservationIgnored private var engine: MusicEngine?

    init(
        sensoryFeedback: SensoryFeedbackService,
        voice: VoiceService,
        makeEngine: @escaping @MainActor () -> MusicEngine = { SynthMusicEngine() }
    ) {
        self.sensoryFeedback = sensoryFeedback
        self.voice = voice
        self.makeEngine = makeEngine
        isDucked = voice.isSpeaking
        observe()
    }

    /// Plays a word's motif (MIDI notes); nothing with the music channel off.
    func playMotif(_ midi: [Int]) {
        guard sensoryFeedback.isEnabled(.music), !midi.isEmpty else { return }
        let engine = startedEngine()
        engine.setTargetGain(targetGain)
        engine.play(MusicScore.motif(midi))
    }

    /// Silences the rest of a motif that is playing, so an interrupted singer goes quiet at once.
    func stopMotif() {
        engine?.stopMotif()
    }

    /// Starts the quiet background bed, faded in; nothing with the music channel off.
    func startBed() {
        guard sensoryFeedback.isEnabled(.music) else { return }
        let engine = startedEngine()
        engine.setTargetGain(targetGain)
        engine.setBed(true)
        isBedPlaying = true
    }

    func stopBed() {
        engine?.setBed(false)
        isBedPlaying = false
    }

    private var targetGain: Double {
        isDucked ? MusicPolicy.maxVolume * MusicPolicy.duckFactor : MusicPolicy.maxVolume
    }

    private func startedEngine() -> MusicEngine {
        if let engine { return engine }
        let made = makeEngine()
        engine = made
        return made
    }

    /// Follows the voice (duck) and the music channel (fade out and stop) for as long as the service lives.
    private func observe() {
        withObservationTracking {
            _ = voice.isSpeaking
            _ = sensoryFeedback.isEnabled(.music)
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.apply()
                self?.observe()
            }
        }
    }

    private func apply() {
        isDucked = voice.isSpeaking
        guard sensoryFeedback.isEnabled(.music) else {
            stopBed()
            engine?.setTargetGain(0)
            return
        }
        engine?.setTargetGain(targetGain)
    }
}
