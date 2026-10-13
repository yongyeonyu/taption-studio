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
        editor.selectedVideoURL = worker.selectedVideoURL
        editor.selectedPhotoLibraryVideoIdentifier = worker.selectedPhotoLibraryVideoIdentifier
        editor.videoState = worker.videoState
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
        let snapshot = worker.currentNLETimelineEditSnapshot()
        if editor.nleTimelineClips != snapshot.nleTimelineClips
            || editor.nleClipTransitions != snapshot.nleClipTransitions {
            editor.nleRuntimeAssetByClipID = worker.nleRuntimeAssetByClipID
            editor.restoreNLETimelineEditSnapshot(snapshot,
                reason: "caption_queue_live_preview", restoresPlayback: false)
        }
        editor.loadedMediaRuntimeOverrides = worker.loadedMediaRuntimeOverrides
        editor.timelineCutBoundaryCandidates = worker.timelineCutBoundaryCandidates
        editor.waveformPeaks = worker.waveformPeaks
        editor.waveformCache = worker.waveformCache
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
