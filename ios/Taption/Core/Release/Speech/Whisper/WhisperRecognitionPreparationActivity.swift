import Foundation
import TaptionSpeechRuntimeKit

/// One recognition request owns the concurrent preparation lanes. A completed
/// lane cannot leave its last label over another lane that is still running.
nonisolated final class WhisperRecognitionPreparationActivity: @unchecked Sendable {
    private let lock = NSLock()
    private let receive: (@Sendable (WhisperRecognitionRuntimeActivity) -> Void)?
    private var audio: WhisperRecognitionRuntimeActivity? = .init(operation: .preparingAudio)
    private var audioPending = true
    private var modelPending = true
    private var vadPending = true
    private var closed = false
    private var last: WhisperRecognitionRuntimeActivity?

    init(receive: (@Sendable (WhisperRecognitionRuntimeActivity) -> Void)?) {
        self.receive = receive
    }

    func reportAudio(_ progress: WhisperRecognitionAudioPreparationProgress) {
        update {
            guard audioPending else { return }
            let operation: WhisperRecognitionRuntimeActivity.Operation
            switch progress.stage {
            case .extracting: operation = .convertingAudio
            case .measuring: operation = .measuringAudio
            case .processing: operation = .processingAudio
            }
            audio = .init(operation: operation, fraction: progress.fraction)
        }
    }

    func reportModel(_ activity: WhisperRecognitionRuntimeActivity) { update {} }
    func finishAudio() { update { audioPending = false; audio = nil } }
    func finishModel() { update { modelPending = false } }
    func finishVAD() { update { vadPending = false } }
    func finish() { lock.withLock { closed = true } }

    private func update(_ mutate: () -> Void) {
        lock.withLock {
            guard !closed else { return }
            mutate()
            let next = audio ?? (modelPending ? .init(operation: .loadingModel)
                : vadPending ? .init(operation: .detectingSpeech) : nil)
            guard let next, next != last else { return }
            last = next
            receive?(next)
        }
    }
}

/// Stamp callbacks before hopping to the main actor. Actor tasks may arrive in
/// a different order; the queue keeps only the newest callback in this attempt.
nonisolated final class WhisperRecognitionActivityDeliveryOrder: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt64 = 0
    func next() -> UInt64 { lock.withLock { value += 1; return value } }
}
