import Foundation

/// Observations of work that has actually been entered, never a predicted
/// window inferred from display progress. No transcript or source path is carried.
nonisolated struct WhisperRecognitionRuntimeActivity: Equatable, Sendable {
    enum Operation: Equatable, Sendable {
        case loadingModel, preparingAudio, convertingAudio, measuringAudio, processingAudio, detectingSpeech
        case detectingLanguage, recognizing, processingCaptions
    }
    let operation: Operation
    var range: RecognitionTimeRange? = nil
    var fraction: Double? = nil
}

/// A stream captures its observer once. Replacing/removing the subscription
/// cannot redirect an old stream's delayed callbacks into a new queue attempt.
nonisolated struct WhisperRecognitionRuntimeActivityObservation: Sendable {
    let id: UUID
    let receive: @Sendable (WhisperRecognitionRuntimeActivity) -> Void
}
