//
//  SystemEchoPlayer.swift
//  KidsGamesApp
//
//  Plays an utterance back pitched up (KG-049): an in-memory PCM buffer through AVAudioPlayerNode and
//  AVAudioUnitTimePitch. Nothing touches a file. The completion callback arrives off the main actor and
//  resumes the waiting call through a PendingUtterance; cancelling the call stops the player (KG-045).
//

import AVFoundation

final class SystemEchoPlayer: EchoPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let pitch = AVAudioUnitTimePitch()
    private let pending = PendingUtterance()
    private var current: ObjectIdentifier?

    init() {
        engine.attach(player)
        engine.attach(pitch)
    }

    func play(_ samples: [Float], sampleRate: Double, pitchCents: Float) async throws {
        try Task.checkCancellation()
        guard !samples.isEmpty, sampleRate > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) } // swiftlint:disable:this force_unwrapping
        pitch.pitch = EchoPolicy.clamped(pitchCents)
        engine.disconnectNodeOutput(player)
        engine.disconnectNodeOutput(pitch)
        engine.connect(player, to: pitch, format: format)
        engine.connect(pitch, to: engine.mainMixerNode, format: format)
        try engine.start()
        defer { stopPlayback() }
        let id = ObjectIdentifier(buffer)
        current = id
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in // conv:allow concurrency_continuation the buffer's dataPlayedBack callback, onCancel, or wait() on an earlier cancel resumes it
                if pending.wait(id, continuation) {
                    player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack,
                                          completionHandler: Self.completion(pending, id))
                    player.play()
                }
            }
        } onCancel: {
            pending.cancel(id)
            Task { @MainActor [weak self] in self?.stop(id) }
        }
    }

    private func stop(_ id: ObjectIdentifier) {
        guard current == id else { return }
        stopPlayback()
    }

    private func stopPlayback() {
        player.stop()
        engine.stop()
        current = nil
    }

    /// Nonisolated, so the callback is not main-actor isolated: the player calls it on its own thread.
    private nonisolated static func completion(_ pending: PendingUtterance,
                                               _ id: ObjectIdentifier) -> @Sendable (AVAudioPlayerNodeCompletionCallbackType) -> Void {
        { _ in pending.finish(id, with: nil) }
    }
}
