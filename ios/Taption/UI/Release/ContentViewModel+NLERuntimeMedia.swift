import AVFoundation
import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    func refreshNLETimelinePresentation(
        focusFrame: Int,
        sourceName: String,
        resolution: CGSize,
        details: VideoFileExtendedMetadata,
        sourceTimecode: VideoSourceTimecode?,
        cutCandidatesOverride: TimelineCutBoundaryCandidateStore? = nil
    ) {
        // The envelope follows the drawn timeline (FEAT-027). This is the one
        // place an NLE edit sets `videoState`, so this is where a hidden clip
        // stops counting: its frames are stored but not drawn, and an envelope
        // built from the stored clips would keep the hole's width on screen.
        // Identical to the stored extent while nothing is deleted.
        let drawnClips = nleTimelineDrawnClips
        let canonicalTotalFrames = nleTimelineDrawnTotalFrames
        let transitionTotalFrames = NLEClipTransitionEngineAdapter.projection(
            clips: drawnClips,
            transitions: nleClipTransitions
        ).totalFrames
        let mediaTotalFrames = nleClipTransitions.isEmpty
            ? canonicalTotalFrames
            : transitionTotalFrames
        let totalFrames = max(mediaTotalFrames, timelineFillerState.totalFrames)
        guard totalFrames > 0 else { return }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let clampedFocusFrame = FrameClockSync.clampedFrame(focusFrame, totalFrames: totalFrames)
        videoState = VideoPresentationState(
            currentTime: FrameClockSync.time(for: clampedFocusFrame, fps: fps),
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            currentFrame: clampedFocusFrame,
            totalFrames: totalFrames,
            fps: fps,
            resolution: resolution,
            sourceName: drawnClips.count > 1 ? "\(drawnClips.count) clips" : sourceName,
            details: details,
            sourceTimecode: sourceTimecode
        )
        timelineCutBoundaryCandidates = cutCandidatesOverride
            ?? TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: drawnClips,
            cutBoundaries: [],
            totalFrames: totalFrames
        )
    }

    /// Compact, bounded representation of a clip-ID list for diagnostic logs.
    ///
    /// NLE clip IDs encode their full cut lineage
    /// (`clip_0_001_cut_3269_cut_3589_…`), so a raw `joined(",")` of dozens of
    /// deeply-cut clips can exceed 30 KB on a single log line and bloats the
    /// automation journal (multi-MB). This keeps a bounded sample, shortening
    /// each long ID to `head…tail` so both the base clip and the most recent
    /// cut stay visible, and reports how many were elided.
    static func nleClipIDDiagnosticSummary(
        _ ids: [String],
        sampleLimit: Int = 8,
        maxIDLength: Int = 48
    ) -> String {
        guard !ids.isEmpty else { return "" }
        let sample = ids.prefix(sampleLimit).map { id -> String in
            guard id.count > maxIDLength else { return id }
            let head = id.prefix(max(0, maxIDLength - 12))
            let tail = id.suffix(9)
            return "\(head)…\(tail)"
        }
        var summary = sample.joined(separator: ",")
        if ids.count > sampleLimit {
            summary += ",+\(ids.count - sampleLimit)_more"
        }
        return summary
    }

    nonisolated static func replacingClipSourceURL(
        _ clip: AISSProjectMappedClip,
        with sourceURL: URL
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: clip.id,
            timelineTrackID: clip.timelineTrackID,
            timelineTrackType: clip.timelineTrackType,
            timelineTrackOrder: clip.timelineTrackOrder,
            order: clip.order,
            kind: clip.kind,
            sourceURL: sourceURL,
            displayName: clip.displayName,
            timelineStartFrame: clip.timelineStartFrame,
            timelineEndFrame: clip.timelineEndFrame,
            timelineStart: clip.timelineStart,
            timelineEnd: clip.timelineEnd,
            sourceFrameCount: clip.sourceFrameCount,
            sourceDuration: clip.sourceDuration,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceStart: clip.sourceStart,
            sourceEnd: clip.sourceEnd,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceMediaDuration: clip.sourceMediaDuration,
            fps: clip.fps,
            sourceSize: clip.sourceSize,
            // Photo source-URL healing derives from the same instance; keep the
            // lineage so a healed clip still shares with its split siblings.
            sourceInstanceID: clip.sourceInstanceID,
            isDeleted: clip.isDeleted
        )
    }

    static func isNLEVideoRuntimeClip(_ clip: AISSProjectMappedClip) -> Bool {
        clip.kind == .video ||
            clip.timelineTrackType == "video"
    }

    static func nlePlayerItemStatus(_ status: AVPlayerItem.Status?) -> String {
        switch status {
        case .readyToPlay?:
            return "ready_to_play"
        case .failed?:
            return "failed"
        case .unknown?:
            return "unknown"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
    }

    static func nlePlayerTimeControlStatus(_ status: AVPlayer.TimeControlStatus?) -> String {
        switch status {
        case .paused?:
            return "paused"
        case .waitingToPlayAtSpecifiedRate?:
            return "waiting"
        case .playing?:
            return "playing"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
    }
}

nonisolated func nleMulticlipOperationElapsedMilliseconds(since startedAt: TimeInterval) -> Int {
    max(0, Int(((ProcessInfo.processInfo.systemUptime - startedAt) * 1_000).rounded()))
}

extension ContentViewModel.NLELoadedMediaTimelineSource {
    var sourceURL: URL? {
        switch self {
        case .file(let url):
            return url
        case .photoLibrary(let identifier):
            // DEX-184: put the PHAsset localIdentifier in the URL *path* (after
            // `ph:///`, empty authority), never the authority/host, because iOS
            // 16+ case-folds URL hosts and the identifier is a case-sensitive
            // uppercase UUID (e.g. `C44AF739-.../L0/001`). `.alphanumerics`
            // percent-encodes the `/` and `-` so the whole opaque identifier
            // survives as one path token and round-trips byte-for-byte.
            let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? identifier
            return URL(string: "ph:///\(encoded)")
        }
    }
}
