import Foundation
import Testing
@testable import Taption

extension ContentViewModelTests {
    // Regression guard for DEX-193 FIX 2: a cancelled AV1 -> HEVC transcode must
    // not leave a stale `av1TranscodingProgress` value behind. `cancelAV1TranscodingActive()`
    // clears `isAV1TranscodingInProgress`, so the progress must be reset to 0 in
    // lockstep — a real user cancel should surface no lingering progress bar value.
    @Test func av1TranscodeCancelResetsProgressToZero() {
        let model = ContentViewModel(previewMode: true)
        model.isAV1TranscodingInProgress = true
        model.av1TranscodingProgress = 0.122

        model.cancelAV1TranscodingActive()

        #expect(model.isAV1TranscodingInProgress == false)
        #expect(model.av1TranscodingProgress == 0)
        #expect(model.activeAV1TranscodeTask == nil)
        #expect(model.activeAV1TranscodeService == nil)
        #expect(model.activeWebMTranscodeService == nil)
    }

    @Test func activeCancelRetainsServiceOwnershipUntilTaskCleanup() {
        let model = ContentViewModel(previewMode: true)
        let service = WebMHEVCTranscodingService()
        let task = Task<Void, Never> { await Task.yield() }
        model.activeAV1TranscodeTask = task
        model.activeWebMTranscodeService = service
        model.isAV1TranscodingInProgress = true

        model.cancelAV1TranscodingActive()

        #expect(model.activeAV1TranscodeTask != nil)
        #expect(model.activeWebMTranscodeService === service)
        #expect(model.isAV1TranscodingInProgress == false)
        model.activeAV1TranscodeTask = nil
        model.activeWebMTranscodeService = nil
    }

    @Test func cancelledAV1TranscodeCannotPublishLateCompletion() {
        #expect(
            ContentViewModel.shouldPublishAV1TranscodeCompletion(
                taskIsCancelled: false,
                isTranscodingInProgress: true
            )
        )
        #expect(
            !ContentViewModel.shouldPublishAV1TranscodeCompletion(
                taskIsCancelled: true,
                isTranscodingInProgress: true
            )
        )
        #expect(
            !ContentViewModel.shouldPublishAV1TranscodeCompletion(
                taskIsCancelled: false,
                isTranscodingInProgress: false
            )
        )
    }

    @Test func cancelledAV1LateCompletionRemovesItsOutput() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let outputURL = directory.appendingPathComponent("late-completion.mp4")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        try Data("late output".utf8).write(to: outputURL)
        defer { try? FileManager.default.removeItem(at: directory) }

        ContentViewModel.removeStaleAV1TranscodeOutput(outputURL)

        #expect(!FileManager.default.fileExists(atPath: outputURL.path))
    }
}
