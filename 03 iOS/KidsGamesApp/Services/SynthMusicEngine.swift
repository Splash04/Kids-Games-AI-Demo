//
//  SynthMusicEngine.swift
//  KidsGamesApp
//
//  The audio side of MusicService (KG-048): an AVAudioEngine whose AVAudioSourceNode pulls samples
//  from a ToneRenderer. The render block runs on the real-time audio thread, so it is built outside the
//  main actor, shares the renderer only through a Mutex, and renders silence rather than wait when the
//  main actor holds the lock.
//

import AVFoundation
import Synchronization

/// The renderer both threads touch: the main actor schedules, the audio thread renders.
nonisolated final class SharedToneRenderer: Sendable {
    let renderer: Mutex<ToneRenderer>

    init(sampleRate: Double) {
        renderer = Mutex(ToneRenderer(sampleRate: sampleRate))
    }
}

final class SynthMusicEngine: MusicEngine {
    private let engine = AVAudioEngine()
    private let shared: SharedToneRenderer
    private var started = false

    init() {
        let format = engine.outputNode.outputFormat(forBus: 0)
        let sampleRate = format.sampleRate > 0 ? format.sampleRate : 44_100
        shared = SharedToneRenderer(sampleRate: sampleRate)
        let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        let source = Self.makeSource(shared)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: mono)
    }

    func play(_ notes: [MusicNote]) {
        start()
        shared.renderer.withLock { $0.play(notes) }
    }

    func stopMotif() {
        shared.renderer.withLock { $0.stopMotif() }
    }

    func setBed(_ on: Bool) {
        if on { start() }
        shared.renderer.withLock { $0.setBed(on) }
    }

    func setTargetGain(_ gain: Double) {
        shared.renderer.withLock { $0.targetGain = min(max(gain, 0), MusicPolicy.maxVolume) }
    }

    /// Seconds the audio thread has rendered: how a test sees the render block run.
    var renderedSeconds: Double {
        shared.renderer.withLock { $0.time }
    }

    /// Music is never essential: an engine that cannot start stays silent.
    private func start() {
        guard !started else { return }
        started = (try? engine.start()) != nil
    }

    /// Nonisolated, so the render closure is not main-actor isolated: it is called on the audio thread.
    private nonisolated static func makeSource(_ shared: SharedToneRenderer) -> AVAudioSourceNode {
        AVAudioSourceNode { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            for buffer in buffers {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                UnsafeMutableBufferPointer(start: data, count: Int(frameCount)).update(repeating: 0)
            }
            guard let first = buffers.first, let data = first.mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            let samples = UnsafeMutableBufferPointer(start: data, count: Int(frameCount))
            _ = shared.renderer.withLockIfAvailable { $0.render(into: samples) }
            for buffer in buffers.dropFirst() {
                guard let other = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                _ = UnsafeMutableBufferPointer(start: other, count: Int(frameCount)).update(fromContentsOf: samples)
            }
            return noErr
        }
    }
}
