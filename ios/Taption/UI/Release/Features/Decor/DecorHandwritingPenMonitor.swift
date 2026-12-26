import AVFoundation
import Foundation
import os

/// Output only. The pad owns one monitor while a writing effect is enabled.
/// Preparing the bank and graph never runs on the input or audio callback.
nonisolated final class DecorHandwritingPenMonitor: @unchecked Sendable {
    typealias Foley = DecorHandwritingStrokeAudioEngine

    struct Input: Sendable {
        var sequence = 0
        var index = 0
        var force = 0.0
        var motion = Foley.Motion.still
        var down = false
        var revision = 0
    }

    /// Mutated only by the audio source node. Stale movement decays even if
    /// UIKit sends no further samples until the stationary pen is lifted.
    struct RenderState {
        private var input = Input()
        private var voice = Foley.Voice(index: 0, force: 0)
        private var framesLeft = 0
        private var idleFrames = 0
        private var age = 0
        private static let release = 176

        mutating func update(_ next: Input) {
            guard input.revision != next.revision else { return }
            if input.sequence != next.sequence {
                voice = Foley.Voice(index: next.index, force: next.force)
                age = 0
            }
            input = next
            idleFrames = 0
            // A down/up delivered inside one I/O buffer is still a dot.
            framesLeft = next.down ? 0 : max(Self.release, 1_323 - age)
        }

        mutating func sample(bank: Foley.Bank) -> Float {
            guard input.down || framesLeft > 0 else { return 0 }
            if idleFrames >= Foley.contactFrames { return 0 }
            let motion = input.down && idleFrames < 1_323 ? input.motion : .still
            let tail = input.down ? 1.0 : min(1, Double(framesLeft) / Double(Self.release))
            let gain = min(1, Double(age) / 16) * tail
            if !input.down { framesLeft -= 1 }
            age += 1
            idleFrames += 1
            return Float(voice.next(bank: bank, motion: motion) * gain / 32_768) * Foley.defaultVolume
        }
    }

    private final class Source: @unchecked Sendable {
        let bank: Foley.Bank
        let control: OSAllocatedUnfairLock<Input>
        private var state = RenderState()

        init(bank: Foley.Bank, control: OSAllocatedUnfairLock<Input>) {
            self.bank = bank
            self.control = control
        }

        func render(_ frames: AVAudioFrameCount, _ list: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
            if let input = control.withLockIfAvailable({ $0 }) { state.update(input) }
            guard let output = list.pointee.mBuffers.mData?.assumingMemoryBound(to: Float.self) else {
                return kAudio_ParamError
            }
            for i in 0..<Int(frames) { output[i] = state.sample(bank: bank) }
            return noErr
        }
    }

    private let control = OSAllocatedUnfairLock(initialState: Input())
    private let queue = DispatchQueue(label: "Taption.handwriting.monitor", qos: .userInitiated)
    // Graph access is serialized on queue. Never change the app audio session.
    private var engine: AVAudioEngine?

    init(id: String) {
        queue.async { [weak self] in self?.prepare(id: id) }
    }

    private func prepare(id: String) {
        guard let bank = Foley.Bank(id: id),
              let format = AVAudioFormat(standardFormatWithSampleRate: Double(Foley.sampleRate), channels: 1)
        else { return }
        let source = Source(bank: bank, control: control)
        let node = AVAudioSourceNode(format: format) { _, _, frames, list in source.render(frames, list) }
        let engine = AVAudioEngine()
        guard engine.outputNode.outputFormat(forBus: 0).channelCount > 0 else { return }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        self.engine = engine
    }

    func begin(index: Int, force: Double) {
        control.withLock {
            $0.sequence &+= 1
            $0.index = index
            $0.force = force
            $0.down = true
            $0.motion = .still
            $0.revision &+= 1
        }
        queue.async { [weak self] in
            guard let engine = self?.engine, !engine.isRunning else { return }
            try? engine.start()
        }
    }

    func move(_ motion: Foley.Motion) {
        control.withLock {
            guard $0.down else { return }
            $0.motion = motion
            $0.revision &+= 1
        }
    }

    func end() {
        let sequence = control.withLock {
            $0.down = false
            $0.revision &+= 1
            return $0.sequence
        }
        queue.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, control.withLock({ !$0.down && $0.sequence == sequence }) else { return }
            engine?.pause()
        }
    }

    func stop() {
        queue.async { [self] in
            engine?.stop()
            engine = nil
        }
    }
}
