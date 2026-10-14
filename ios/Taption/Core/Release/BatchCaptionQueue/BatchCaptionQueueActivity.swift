import Foundation

/// Transient presentation only. Queue documents and recognition timing remain
/// owned by their existing stores/runtime; this value is never persisted.
nonisolated struct BatchCaptionQueueActivity: Equatable {
    struct Context: Equatable, Sendable {
        let jobID: UUID
        let itemID: UUID
        let executionID: UUID
        let attemptID: UUID
    }
    enum Operation: Equatable {
        case preparing, preparingRecognition, downloadingModel, vad, loadingModel, preparingAudio, detectingLanguage
        case convertingAudio, measuringAudio, processingAudio
        case recognizing, processingCaptions, cutAnalysis, speakerRecognition, translation
        case checkpoint, writingSubtitles, deliveringSubtitles, completed, noSpeech, retrying, failed, paused

        var message: String {
            switch self {
            case .preparing: return BatchCaptionQueueStrings.preparing
            case .preparingRecognition: return BatchCaptionQueueStrings.activityPreparingRecognition
            case .downloadingModel: return BatchCaptionQueueStrings.activityDownloadingModel
            case .vad: return BatchCaptionQueueStrings.activityVAD
            case .loadingModel: return BatchCaptionQueueStrings.activityLoadingModel
            case .preparingAudio: return BatchCaptionQueueStrings.activityPreparingAudio
            case .convertingAudio: return BatchCaptionQueueStrings.activityConvertingAudio
            case .measuringAudio: return BatchCaptionQueueStrings.activityMeasuringAudio
            case .processingAudio: return BatchCaptionQueueStrings.activityProcessingAudio
            case .detectingLanguage: return BatchCaptionQueueStrings.activityDetectingLanguage
            case .recognizing: return BatchCaptionQueueStrings.activityRecognizing
            case .processingCaptions: return BatchCaptionQueueStrings.activityProcessingCaptions
            case .cutAnalysis: return BatchCaptionQueueStrings.activityCutAnalysis
            case .speakerRecognition: return BatchCaptionQueueStrings.activitySpeakerRecognition
            case .translation: return BatchCaptionQueueStrings.activityTranslation
            case .checkpoint: return BatchCaptionQueueStrings.snapshotting
            case .writingSubtitles: return BatchCaptionQueueStrings.activityWritingSubtitles
            case .deliveringSubtitles: return BatchCaptionQueueStrings.activityDeliveringSubtitles
            case .completed: return BatchCaptionQueueStrings.completed
            case .noSpeech: return BatchCaptionQueueStrings.noSpeech
            case .retrying: return BatchCaptionQueueStrings.activityRetrying
            case .failed: return BatchCaptionQueueStrings.failed
            case .paused: return BatchCaptionQueueStrings.paused
            }
        }
    }
    let context: Context
    let filename: String
    let position: Int
    let total: Int
    var operation: Operation
    var range: RecognitionTimeRange? = nil
    var percent: Int? = nil
    var concurrentCutPercent: Int? = nil

    static func progressPercent(_ fraction: Double?) -> Int? {
        guard let fraction, fraction.isFinite else { return nil }
        return Int((min(1, max(0, fraction)) * 100).rounded(.down)) / 5 * 5
    }

    static func validRange(_ range: RecognitionTimeRange?) -> RecognitionTimeRange? {
        guard let range, range.start.isFinite, range.end.isFinite,
              range.start >= 0, range.end > range.start else { return nil }
        return range
    }

    static func timeLabel(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int.max / 1000) else { return "--:--" }
        let value = Int(seconds)
        return value >= 3600
            ? String(format: "%02d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
            : String(format: "%02d:%02d", value / 60, value % 60)
    }

    var rangeLabel: String {
        guard let range = Self.validRange(range) else { return "" }
        return " · \(Self.timeLabel(range.start))–\(Self.timeLabel(range.end))"
    }
    var percentLabel: String { percent.map { " · \($0)%" } ?? "" }
}
