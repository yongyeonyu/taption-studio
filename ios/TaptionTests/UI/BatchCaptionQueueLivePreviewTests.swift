import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueLivePreviewTests {
    @Test func postCacheCaptionCommitUpdatesForegroundBeforeCallbackReturns() {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        let editor = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(to: worker, sourceName: "Active queue.mov", duration: 4,
                              fps: 30, resolution: CGSize(width: 160, height: 90))
        let preview = BatchCaptionQueueLivePreview(worker: worker, editor: editor, isCurrent: { true })
        preview.begin()
        defer { preview.end() }
        let cue = SubtitleSegment(index: 1, start: 0.2, end: 1.2, text: "Generated caption")
        worker.subtitles = [cue]
        #expect(editor.subtitles == [cue])
        #expect(editor.timelineSubtitles.filter { !$0.isGap }.map(\.text) == [cue.text])
        #expect(editor.selectedVideoURL == worker.selectedVideoURL)
        #expect(editor.nleTimelineClips == worker.nleTimelineClips)
        #expect(editor.videoState.normalizedFPS == 30)
        #expect(!editor.hasUnsavedQueueIndividualContentChanges)
    }

    @Test func nextItemReplacesVideoAndRejectsPreviousWorkerResult() {
        let editor = ContentViewModel(previewMode: false)
        let first = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        let next = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        appendNLEMetadataClip(to: first, sourceName: "First.mov", duration: 3,
                              fps: 30, resolution: CGSize(width: 160, height: 90))
        appendNLEMetadataClip(to: next, sourceName: "Next.mov", duration: 4,
                              fps: 24, resolution: CGSize(width: 90, height: 160))
        var firstIsCurrent = true
        let old = BatchCaptionQueueLivePreview(worker: first, editor: editor, isCurrent: { firstIsCurrent })
        old.begin()
        first.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "first")]
        firstIsCurrent = false
        let active = BatchCaptionQueueLivePreview(worker: next, editor: editor, isCurrent: { true })
        active.begin()
        defer { old.end(); active.end() }
        next.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "next")]
        first.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "stale")]
        #expect(editor.selectedVideoURL == next.selectedVideoURL)
        #expect(editor.videoState.normalizedFPS == 24)
        #expect(editor.videoState.resolution == CGSize(width: 90, height: 160))
        #expect(editor.subtitles.map(\.text) == ["next"])
    }

    @Test func cancelledPreviewAndIndependentEditorSessionRejectLateCaptions() {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        let editor = ContentViewModel(previewMode: false)
        let preview = BatchCaptionQueueLivePreview(worker: worker, editor: editor, isCurrent: { true })
        preview.begin()
        editor.metadataRequestID = UUID()
        editor.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Owner project")]
        worker.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "late")]
        #expect(editor.subtitles.map(\.text) == ["Owner project"])
        preview.end()
        worker.subtitles = []
        #expect(editor.subtitles.map(\.text) == ["Owner project"])
    }
}
