import AVFoundation
import Foundation

/// Transient foreground presentation. The worker and queue checkpoints retain
/// document ownership; this observer never writes a queue result or user project.
@MainActor
final class BatchCaptionQueueLivePreview: SubtitleTimelineCommittedPresentationConsumer {
    private weak var worker: ContentViewModel?
    private weak var editor: ContentViewModel?
    private let isCurrent: () -> Bool
    private var isActive = false
    private var editorSessionID: UUID?
    private var presentedAsset: AVAsset?

    init(worker: ContentViewModel, editor: ContentViewModel, isCurrent: @escaping () -> Bool) {
        self.worker = worker
        self.editor = editor
        self.isCurrent = isCurrent
    }

    var ownsEditor: Bool {
        guard let editorSessionID, let editor else { return false }
        return editor.metadataRequestID == editorSessionID && editor.loadedAISSProjectURL == nil
    }

    func begin() {
        guard isCurrent(), let worker, let editor else { return }
        editor.exitEditorSession()
        editor.batchCaptionQueueEditorSession = nil
        let sessionID = UUID()
        editor.metadataRequestID = sessionID
        editorSessionID = sessionID
        isActive = true
        worker.committedSubtitlePresentationCoordinator.register(self)
        publish()
    }

    func end() {
        isActive = false
        worker?.committedSubtitlePresentationCoordinator.unregister(self)
    }

    func publish() {
        guard isActive, isCurrent(), ownsEditor, let worker, let editor else { return }
        // Media preparation can finish after begin(), and queue items can be
        // replaced while this observer remains active. Keep the foreground
        // source titles tied to the worker's current item on every publication.
        if editor.selectedVideoURL != worker.selectedVideoURL {
            editor.selectedVideoURL = worker.selectedVideoURL
        }
        if editor.selectedPhotoLibraryVideoIdentifier != worker.selectedPhotoLibraryVideoIdentifier {
            editor.selectedPhotoLibraryVideoIdentifier = worker.selectedPhotoLibraryVideoIdentifier
        }
        if editor.primaryMediaDisplayName != worker.primaryMediaDisplayName {
            editor.primaryMediaDisplayName = worker.primaryMediaDisplayName
        }
        if editor.videoState != worker.videoState {
            editor.videoState = worker.videoState
        }
        let snapshot = worker.currentNLETimelineEditSnapshot()
        if editor.nleTimelineClips != snapshot.nleTimelineClips
            || editor.nleClipTransitions != snapshot.nleClipTransitions {
            editor.nleRuntimeAssetByClipID = worker.nleRuntimeAssetByClipID
            editor.restoreNLETimelineEditSnapshot(snapshot,
                reason: "caption_queue_live_preview", restoresPlayback: false)
        }
        editor.loadedMediaRuntimeOverrides = worker.loadedMediaRuntimeOverrides
        editor.timelineCutBoundaryCandidates = worker.timelineCutBoundaryCandidates
        editor.waveformPresentationStore.replace(
            peaks: worker.waveformPeaks,
            cache: worker.waveformCache,
            loadState: worker.waveformLoadState
        )
        editor.waveformSpeechRanges = worker.waveformSpeechRanges
        editor.subtitleStyleSettings = worker.subtitleStyleSettings
        editor.videoCanvasDisplaySettings = worker.videoCanvasDisplaySettings
        let asset = worker.player?.currentItem?.asset
            ?? worker.nleTimelineClips.first.flatMap { worker.nleRuntimeAssetByClipID[$0.id] }
        if let asset, presentedAsset !== asset {
            presentedAsset = asset
            editor.prepareLoadedMediaPlayer(for: asset,
                videoComposition: worker.player?.currentItem?.videoComposition,
                audioMix: worker.player?.currentItem?.audioMix)
        }
        if editor.subtitles != worker.subtitles {
            editor.subtitles = worker.subtitles
        }
        editor.resetSubtitleSaveBaseline()
    }

    func applyCommittedSubtitlePresentation(
        _ packet: SubtitleTimelineCommittedPresentationPacket
    ) -> SubtitleTimelineCommittedPresentationReceipt {
        publish()
        return .init(applied: isActive && isCurrent() && ownsEditor, revision: packet.revision,
                     elapsedMilliseconds: 0, visibleNodeCount: packet.snapshot.segments.count)
    }

    func applyLiveSubtitlePresentation(
        _ packet: SubtitleTimelineLivePresentationPacket
    ) -> SubtitleTimelineLivePresentationReceipt {
        .init(applied: false, generation: packet.generation, elapsedMilliseconds: 0, visibleNodeCount: 0)
    }
}
