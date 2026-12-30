import AVFoundation
import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit

/// Owner directive: closing the video or closing the subtitles must be
/// reversible. Both close paths are large, destructive state transitions that
/// the per-edit undo stack (`SubtitleEditHistory`) cannot express — its entries
/// only carry subtitles / clips / markers / source overlays, never the player,
/// the waveform, the security-scoped leases or the undo stack itself. So a
/// close captures one of these snapshots instead, and the Undo action consumes
/// it before it touches the edit history (the close is always the most recent
/// action, so LIFO order puts the restore first).
///
/// Memory: the payload holds the *existing* arrays, it does not duplicate them.
/// Swift arrays are copy-on-write and the close path only ever assigns a fresh
/// empty array over the published property, so a 30-minute source's ~170k
/// waveform peaks stay in the single buffer that was already resident — the
/// snapshot keeps it alive rather than allocating a second one. Only one
/// snapshot is retained at a time (`ContentViewModel.closedEditorRestorePoint`),
/// which bounds that retention to a single session's worth of state.
///
/// Ownership: the snapshot *takes over* the document security-scoped leases the
/// close would otherwise have released, so a restore does not have to re-acquire
/// access (re-acquisition can legitimately fail and would turn a restore into a
/// partial restore). Whoever drops the snapshot must call
/// `releaseRetainedSecurityScopes()`.
struct EditorCloseRestorePoint {
    enum Kind: String {
        case video
        case subtitles
    }

    struct VideoPayload {
        var playerAsset: AVAsset?
        var selectedVideoURL: URL?
        var selectedPhotoLibraryVideoIdentifier: String?
        /// Non-nil when this snapshot owns the file-video lease.
        var retainedSecurityScopedVideoURL: URL?
        var loadedMediaRuntimeOverrides: ContentViewModel.LoadedMediaRuntimeOverrides?
        var videoState: VideoPresentationState
        var waveformPeaks: [Float]
        var waveformSpeechRanges: [WaveformSpeechRange]
        var waveformCache: WaveformLowResolutionCache
        var waveformLoadState: WaveformLoadState
        var waveformVADProjectAssetResolvedCacheKey: String?
        var transcriptSnapshot: TranscriptSnapshot
        var timelineMarkers: TimelineMarkerStore
        var timelineCutBoundaryCandidates: TimelineCutBoundaryCandidateStore
        var nleTimelineClips: [AISSProjectMappedClip]
        var timelineFillerState: TaptionTimelineFillerState
        var clipLinks: NLEClipLinks = .init()
        var nleClipTransitions: [NLEClipTransition]
        var nleClipTransitionDetails: [NLEClipTransitionDetails]
        var selectedNLEClipID: String?
        var nleTimelinePrimaryFPS: Double
        var nleRuntimeAssetByClipID: [String: AVAsset]
        var nleClipSourceKeyByID: [String: String]
        var nleResolvedSourceURLByKey: [String: URL]
        /// Per-source leases moved out of the runtime registry before the
        /// teardown could stop them.
        var retainedNLESecurityScopedSourceURLByKey: [String: URL]
    }

    struct SubtitlePayload {
        var subtitles: [SubtitleSegment]
        var selectedSubtitleID: UUID?
        var selectedSrtURL: URL?
        /// Non-nil when this snapshot owns the subtitle-file lease.
        var retainedSecurityScopedSubtitleURL: URL?
        var projectReferenceTracks: [AISSProjectReferenceTrackSnapshot]
        var subtitleTranslationState: SubtitleTranslationProjectState
        var loadedAISSProjectURL: URL?
        var projectEditableFinalTrackURL: URL?
        var sourceSubtitleDomains: [String: NLESourceSubtitleDomain]
        var sourceSubtitleOverlays: [String: NLESourceSubtitleOverlay]
        var projectSourceSubtitleStructureEnabled: Bool
        var whisperProgressiveProtectedRanges: [UUID: RecognitionTimeRange]
        var waveformVADProjectAssetResolvedCacheKey: String?
        var transcriptSnapshot: TranscriptSnapshot
        /// The whole per-edit undo stack, which the close wipes.
        var subtitleEditHistory: SubtitleEditHistory
        var savedSubtitleBaseline: SubtitleSavedChangeBaseline
        var savedSubtitleStyleBaseline: SubtitleStyleSettings
        var savedSubtitleTranslationState: SubtitleTranslationProjectState
        var savedNLETimelineClips: [AISSProjectMappedClip]
        var savedTimelineFillerState: TaptionTimelineFillerState
        var savedNLEClipTransitions: [NLEClipTransition]
        var savedNLEClipTransitionDetails: [NLEClipTransitionDetails]
        var savedSelectedNLEClipID: String?
        var savedNLETimelinePrimaryFPS: Double
        var savedCutBoundaries: [AISSProjectCutBoundary]
        var savedMarkers: [TaptionProjectMarkerRecord]
        var savedVideoCanvasDisplaySettings: VideoCanvasDisplaySettings
        var savedProjectUserSettings: TaptionProjectUserSettingsAsset
        /// TYPFX1212: the typing-effect lines and their saved baseline, so the
        /// effect and its unsaved state come back with the rows they key on.
        var subtitleTypingEffect: SubtitleTypingEffectSettings
        var subtitleEmphasis: SubtitleEmphasis
        var savedSubtitleTypingEffect: SubtitleTypingEffectSettings
        var savedSubtitleEmphasis: SubtitleEmphasis
    }

    let kind: Kind
    var video: VideoPayload?
    var subtitle: SubtitlePayload?

    /// Stable summary used by the automation log and by tests so a silently
    /// shrinking payload is detectable without reaching into every field.
    var restorableItemCounts: [String: Int] {
        var counts: [String: Int] = [:]
        if let video {
            counts["waveform_peaks"] = video.waveformPeaks.count
            counts["waveform_speech_ranges"] = video.waveformSpeechRanges.count
            counts["nle_clips"] = video.nleTimelineClips.count
            counts["timeline_fillers"] = video.timelineFillerState.clips.count
            counts["markers"] = video.timelineMarkers.markers.count
            counts["nle_runtime_assets"] = video.nleRuntimeAssetByClipID.count
            counts["retained_source_leases"] = video.retainedNLESecurityScopedSourceURLByKey.count
            counts["speech_provenances"] = video.transcriptSnapshot.provenances.count
            counts["speech_timeline_analysis"] = video.transcriptSnapshot.analysis == nil ? 0 : 1
        }
        if let subtitle {
            counts["subtitles"] = subtitle.subtitles.count
            counts["typing_effect_lines"] = subtitle.subtitleTypingEffect.lineIDs.count
            counts["saved_timeline_fillers"] = subtitle.savedTimelineFillerState.clips.count
            counts["reference_tracks"] = subtitle.projectReferenceTracks.count
            counts["translation_tracks"] = subtitle.subtitleTranslationState.tracks.count
            counts["source_subtitle_domains"] = subtitle.sourceSubtitleDomains.count
            counts["source_subtitle_overlays"] = subtitle.sourceSubtitleOverlays.count
            counts["undo_entries"] = subtitle.subtitleEditHistory.undoCount
            counts["redo_entries"] = subtitle.subtitleEditHistory.redoCount
            counts["vad_cache_key"] = subtitle.waveformVADProjectAssetResolvedCacheKey == nil ? 0 : 1
            counts["speech_provenances"] = subtitle.transcriptSnapshot.provenances.count
            counts["speech_timeline_analysis"] = subtitle.transcriptSnapshot.analysis == nil ? 0 : 1
        }
        return counts
    }

    /// Releases every lease this snapshot took over. Call exactly once, when
    /// the snapshot is discarded without being restored.
    func releaseRetainedSecurityScopes() {
        video?.retainedSecurityScopedVideoURL?.stopAccessingSecurityScopedResource()
        video?.retainedNLESecurityScopedSourceURLByKey.values.forEach {
            $0.stopAccessingSecurityScopedResource()
        }
        subtitle?.retainedSecurityScopedSubtitleURL?.stopAccessingSecurityScopedResource()
    }
}
