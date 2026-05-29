import Foundation
import Testing
@testable import iPadSubtitleEditor

struct ExportStateModelTests {
    @Test func freeSubtitleVideoExportFlowsThroughAdGateProgressAndCompletion() throws {
        var model = ExportStateModel()
        let request = ExportSessionRequest(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            output: .subtitleVideo,
            totalFrames: 300,
            sourceURL: URL(fileURLWithPath: "/tmp/source.mp4"),
            outputURL: URL(fileURLWithPath: "/tmp/source_subtitle_video.mp4")
        )

        let prepareEvent = model.prepare(request: request, monetizationState: .free)
        #expect(model.snapshot.state == .preparing)
        #expect(model.snapshot.progress.totalFrames == 300)
        #expect(model.snapshot.adRequest?.placement == .subtitleVideoExport)
        #expect(model.snapshot.adRequest?.format == .rewardedThirtySeconds)
        #expect(model.snapshot.adRequest?.requiredWatchSeconds == 30)
        #expect(prepareEvent.fields["mode"] == .string("subtitle_video"))
        #expect(prepareEvent.fields["ad_required"] == .bool(true))

        let adGateEvent = model.finishPreparation()
        #expect(model.snapshot.state == .adGate)
        #expect(model.snapshot.canCancel == true)
        #expect(adGateEvent.fields["state"] == .string(ExportRunState.adGate.rawValue))

        let adRequest = try #require(model.snapshot.adRequest)
        let adResult = PlaceholderAdMobAdapter.immediateShowResult(for: adRequest)
        let exportingEvent = model.completeAdGate(adResult)
        #expect(model.snapshot.state == .exporting)
        #expect(exportingEvent.fields["state"] == .string(ExportRunState.exporting.rawValue))

        let progressEvent = model.updateProgress(currentFrame: 180)
        #expect(model.snapshot.progress.currentFrame == 180)
        #expect(model.snapshot.progress.fraction == 0.6)
        #expect(progressEvent.name == "export_progress_updated")
        #expect(progressEvent.fields["current_frame"] == .int(180))

        let completedEvent = model.complete()
        #expect(model.snapshot.state == .completed)
        #expect(model.snapshot.progress.currentFrame == 300)
        #expect(model.snapshot.canAdvertiseOutput == true)
        #expect(model.snapshot.completedOutputFilenameTail == "source_subtitle_video.mp4")
        #expect(completedEvent.name == "export_completed")
        #expect(completedEvent.fields["output_filename"] == .string("source_subtitle_video.mp4"))
    }

    @Test func removeAdsExportSkipsAdGateAndStartsRenderingAfterPreparation() {
        var model = ExportStateModel()
        let request = ExportSessionRequest(
            output: .srtDocument,
            totalFrames: 0,
            outputURL: URL(fileURLWithPath: "/tmp/edited.srt")
        )

        _ = model.prepare(request: request, monetizationState: .removeAdsActive)
        let event = model.finishPreparation()

        #expect(model.snapshot.state == .exporting)
        #expect(model.snapshot.adRequest?.shouldShowAd == false)
        #expect(model.snapshot.adRequest?.format == MonetizationAdFormat.none)
        #expect(event.fields["ad_required"] == .bool(false))
        #expect(event.fields["purchase_state"] == .string("remove_ads"))
    }

    @Test func cancellationKeepsNoAdvertisedOutputAndCanRetrySameRequest() throws {
        var model = ExportStateModel()
        let request = ExportSessionRequest(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            output: .video,
            totalFrames: 120,
            sourceURL: URL(fileURLWithPath: "/tmp/source.mov"),
            outputURL: URL(fileURLWithPath: "/tmp/source_export.mp4")
        )

        _ = model.prepare(request: request, monetizationState: .free)
        _ = model.finishPreparation()
        let adRequest = try #require(model.snapshot.adRequest)
        _ = model.completeAdGate(PlaceholderAdMobAdapter.immediateShowResult(for: adRequest))
        _ = model.updateProgress(currentFrame: 72)

        let cancellingEvent = model.requestCancel()
        #expect(model.snapshot.state == .cancelling)
        #expect(cancellingEvent.fields["state"] == .string(ExportRunState.cancelling.rawValue))

        let cancelledEvent = model.finishCancelled()
        #expect(model.snapshot.state == .retryReady)
        #expect(model.snapshot.failure?.category == .cancelled)
        #expect(model.snapshot.canRetry == true)
        #expect(model.snapshot.canAdvertiseOutput == false)
        #expect(cancelledEvent.name == "export_cancelled")
        #expect(cancelledEvent.fields["failure_category"] == .string(ExportFailureCategory.cancelled.rawValue))

        let retryEvent = model.retry(monetizationState: .free)
        #expect(model.snapshot.state == .preparing)
        #expect(model.snapshot.attempt == 2)
        #expect(model.snapshot.request == request)
        #expect(retryEvent.fields["attempt"] == .int(2))
    }

    @Test func retryableFailureMovesThroughFailedThenRetryReady() {
        var model = ExportStateModel()
        let request = ExportSessionRequest(output: .subtitleVideo, totalFrames: 60)

        _ = model.prepare(request: request, monetizationState: .free)
        _ = model.finishPreparation()

        let failedEvent = model.fail(
            category: .renderingFailed,
            message: "Writer failed.",
            retryable: true
        )
        #expect(model.snapshot.state == .failed)
        #expect(model.snapshot.canRetry == false)
        #expect(failedEvent.name == "export_failed")
        #expect(failedEvent.fields["failure_category"] == .string(ExportFailureCategory.renderingFailed.rawValue))
        #expect(failedEvent.fields["retryable"] == .bool(true))

        let retryReadyEvent = model.markRetryReady()
        #expect(model.snapshot.state == .retryReady)
        #expect(model.snapshot.canRetry == true)
        #expect(retryReadyEvent.fields["state"] == .string(ExportRunState.retryReady.rawValue))
    }

    @Test func nonRetryableFailureDoesNotBecomeRetryReady() {
        var model = ExportStateModel()
        let request = ExportSessionRequest(output: .subtitleVideo, totalFrames: 60)

        _ = model.prepare(request: request, monetizationState: .free)
        _ = model.fail(category: .validation, message: "Missing media.", retryable: false)
        let event = model.markRetryReady()

        #expect(model.snapshot.state == .failed)
        #expect(model.snapshot.canRetry == false)
        #expect(event.fields["status"] == .string("ignored"))
    }
}
