import Foundation

struct CollectionQueueOutputActivity: Equatable {
    enum Stage: String {
        case authorization, protectEditor, preparing, planning, preparingEncoder
        case rasterizing, encoding, cooling, finalizing, writingSubtitles, verifying, delivering
        case completed, failed, cancelled

        var message: String {
            switch self {
            case .authorization: BatchCaptionQueueStrings.outputAuthorization
            case .protectEditor: BatchCaptionQueueStrings.outputProtectEditor
            case .preparing: BatchCaptionQueueStrings.outputPreparing
            case .planning: BatchCaptionQueueStrings.outputPlanning
            case .preparingEncoder: BatchCaptionQueueStrings.outputPreparingEncoder
            case .rasterizing: BatchCaptionQueueStrings.outputRasterizing
            case .encoding: BatchCaptionQueueStrings.outputEncoding
            case .cooling: BatchCaptionQueueStrings.outputCooling
            case .finalizing: BatchCaptionQueueStrings.outputFinalizing
            case .writingSubtitles: BatchCaptionQueueStrings.activityWritingSubtitles
            case .verifying: BatchCaptionQueueStrings.outputVerifying
            case .delivering: BatchCaptionQueueStrings.outputDelivering
            case .completed: BatchCaptionQueueStrings.completed
            case .failed: BatchCaptionQueueStrings.failed
            case .cancelled: BatchCaptionQueueStrings.stopped
            }
        }
    }

    let stage: Stage
    let filename: String
    let position: Int
    let total: Int
    let stageStartedAt: Date
    var completedFrames = 0
    var totalFrames = 0
    var detail: String?
}
