//
//  SystemMicrophoneInput.swift
//  KidsGamesApp
//
//  The microphone side of MicrophoneService (KG-049): an AVAudioEngine input tap, cut into 20 ms mono
//  frames and handed on through a stream. Nothing is written, logged or sent. The tap closure runs off
//  the main actor, so it is built in a nonisolated function. Used only through an open
//  MicrophoneAccess: in production, the parent's setting plus the iOS permission (KG-070).
//

import AVFoundation
import Synchronization

/// Cuts arbitrary buffers into fixed-length frames, keeping the remainder for the next buffer.
nonisolated final class FrameChunker: Sendable {
    let frameLength: Int
    private let pending = Mutex<[Float]>([])

    init(frameLength: Int) {
        self.frameLength = max(1, frameLength)
    }

    /// Only the tap calls this, one buffer at a time, so the lock is never contended; a buffer that
    /// somehow found it taken is dropped rather than block the audio thread.
    func push(_ samples: [Float]) -> [[Float]] {
        pending.withLockIfAvailable { pending -> [[Float]] in
            pending += samples
            var frames: [[Float]] = []
            while pending.count >= frameLength {
                frames.append(Array(pending.prefix(frameLength)))
                pending.removeFirst(frameLength)
            }
            return frames
        } ?? []
    }
}

/// The shared session's category before listening, so stopping puts it back as it was.
struct AudioSessionSnapshot {
    let category: AVAudioSession.Category
    let mode: AVAudioSession.Mode
    let options: AVAudioSession.CategoryOptions

    static func capture(_ session: AVAudioSession = .sharedInstance()) -> AudioSessionSnapshot {
        AudioSessionSnapshot(category: session.category, mode: session.mode, options: session.categoryOptions)
    }

    func restore(_ session: AVAudioSession = .sharedInstance()) {
        try? session.setCategory(category, mode: mode, options: options)
    }
}

final class SystemMicrophoneInput: MicrophoneInput {
    private let engine = AVAudioEngine()
    private var continuation: AsyncStream<[Float]>.Continuation?
    private var previousSession: AudioSessionSnapshot?
    private(set) var sampleRate: Double = 0

    func start() throws -> AsyncStream<[Float]> {
        let session = AVAudioSession.sharedInstance()
        previousSession = .capture(session)
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            // Every failed start puts the session back, so the next start snapshots the original.
            restoreSession()
            throw error
        }
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        sampleRate = format.sampleRate
        let (stream, continuation) = AsyncStream.makeStream(of: [Float].self, bufferingPolicy: .bufferingNewest(50))
        let chunker = FrameChunker(frameLength: Int(sampleRate * ListeningPolicy.frameDuration))
        node.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(chunker, continuation))
        do {
            try engine.start()
        } catch {
            node.removeTap(onBus: 0)
            restoreSession()
            throw error
        }
        self.continuation = continuation
        return stream
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation?.finish()
        continuation = nil
        restoreSession()
    }

    private func restoreSession() {
        previousSession?.restore()
        previousSession = nil
    }

    /// Nonisolated, so the closure is not main-actor isolated: the tap calls it on an audio thread.
    nonisolated static func tap(_ chunker: FrameChunker,
                                _ continuation: AsyncStream<[Float]>.Continuation) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            for frame in chunker.push(samples) { continuation.yield(frame) }
        }
    }
}
