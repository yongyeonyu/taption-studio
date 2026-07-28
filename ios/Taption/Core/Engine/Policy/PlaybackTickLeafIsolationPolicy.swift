import CoreGraphics
import Foundation

/// Slice-1 playback-tick leaf isolation policy.
///
/// During playback the per-frame `playTimePublisher` tick used to write raw
/// frame values into large panel `@State`, re-evaluating whole SwiftUI bodies
/// at display rate. This policy quantizes each consumer's tick into the
/// minimal derived value it actually renders:
/// - waveform panel: playhead clip highlight changes only at clip crossings
/// - global canvas: mini-map marker moves only when its device pixel changes
///
/// `AISS_PLAYBACK_TICK_LEAF_ISOLATION=0` restores the legacy per-frame
/// behavior without a rebuild (same rollout pattern as the other
/// `TimelineRenderPerformanceTuning` switches).
nonisolated enum PlaybackTickLeafIsolationPolicy {
    nonisolated static let defaultIsEnabled = true

    /// Slice-0a launch-resolved freeze: this flag is consumed inside
    /// playback-tick handlers, so it is parsed from the environment exactly
    /// once (static let once-init) instead of per tick.
    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_PLAYBACK_TICK_LEAF_ISOLATION") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "0", "false", "no", "off":
            return false
        case "1", "true", "yes", "on":
            return true
        default:
            return defaultIsEnabled
        }
    }()

    /// Returns the frame to store for the waveform clip-highlight state, or
    /// `nil` when the stored state does not need to change for this tick.
    ///
    /// The waveform panel only uses the live playback frame to resolve which
    /// NLE clip is highlighted, so state updates are needed only when the
    /// playhead crosses into a different clip (or clip highlighting is not
    /// active at all).
    nonisolated static func clipHighlightUpdateFrame(
        clampedFrame: Int,
        clips: [AISSProjectMappedClip],
        previousClipID: inout String?,
        hasStoredFrame: Bool
    ) -> Int? {
        clipHighlightUpdateFrame(
            clampedFrame: clampedFrame,
            clipIndex: NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: clips),
            sourceClipCount: clips.count,
            previousClipID: &previousClipID,
            hasStoredFrame: hasStoredFrame
        )
    }

    /// Hot-path overload. Callers that receive repeated playback ticks build
    /// the immutable clip index once when their source changes instead of
    /// sorting and indexing the same clips for every tick.
    nonisolated static func clipHighlightUpdateFrame(
        clampedFrame: Int,
        clipIndex: NLEMulticlipTimelinePlanner.SyncedClipIndex,
        sourceClipCount: Int,
        previousClipID: inout String?,
        hasStoredFrame: Bool
    ) -> Int? {
        guard sourceClipCount > 1 else {
            // Single-clip / non-NLE timelines never highlight by playhead
            // frame; keep the first tick so downstream "is live playback"
            // checks stay truthful, then stay quiet.
            previousClipID = nil
            return hasStoredFrame ? nil : clampedFrame
        }
        let clipID = clipIndex.syncedClipID(at: clampedFrame)
        guard clipID != previousClipID || !hasStoredFrame else {
            return nil
        }
        previousClipID = clipID
        return clampedFrame
    }

    /// Device-pixel bucket for the global-canvas playhead marker. The
    /// mini-map only needs a state update when the marker actually moves by
    /// at least one device pixel.
    nonisolated static func globalCanvasMarkerBucket(
        frame: Int,
        totalFrames: Int,
        viewportWidth: CGFloat,
        displayScale: CGFloat
    ) -> Int {
        let resolvedTotalFrames = max(1, totalFrames)
        let resolvedWidth = viewportWidth.isFinite ? max(0, viewportWidth) : 0
        let resolvedScale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        let clampedFrame = min(max(0, frame), resolvedTotalFrames)
        let fraction = Double(clampedFrame) / Double(resolvedTotalFrames)
        return Int((fraction * Double(resolvedWidth) * Double(resolvedScale)).rounded(.down))
    }
}

/// Non-invalidating scratch storage for per-tick bookkeeping inside SwiftUI
/// views. Held via `@State`, but mutated through the reference so writes do
/// not re-evaluate the body.
@MainActor
final class PlaybackTickScratchBox {
    var lastClipID: String?
    var lastMarkerBucket: Int?
    var viewportWidth: CGFloat = 0
    var displayScale: CGFloat = 1

    func reset() {
        lastClipID = nil
        lastMarkerBucket = nil
    }
}
