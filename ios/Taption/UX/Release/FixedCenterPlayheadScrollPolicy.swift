import CoreGraphics
import Foundation

/// Pure geometry for the fixed-center playhead scroll model.
///
/// The playhead is pinned at the viewport horizontal center. Timeline content
/// translates under that fixed playhead, so waveform, subtitle track, ruler,
/// and retained render-spine consumers can share one center-derived offset.
nonisolated enum FixedCenterPlayheadScrollPolicy {
    /// Owner-approved 2026-07-25 absolute contract: the playhead handle and
    /// full-height tail stay pinned to one shared center X in normal mode and
    /// in software/external-keyboard edit mode, during playback and every
    /// seek, scrub, pan and drag at every zoom level. All navigation moves
    /// timeline content beneath the fixed playhead; playback state never
    /// changes where the playhead is drawn.
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_FIXED_CENTER_PLAYHEAD") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()

    /// Fixed-center is valid at every zoom, including fit-to-view. At the media
    /// head and tail the required leading/trailing blank canvas is intentional:
    /// it keeps the playhead centered while timeline content flows underneath.
    static func usesFixedCenter(
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> Bool {
        guard isEnabled,
              contentWidth.isFinite,
              viewportWidth.isFinite else {
            return false
        }
        return contentWidth > 0 && viewportWidth > 0
    }

    static func playheadX(viewportWidth: CGFloat) -> CGFloat {
        max(1, viewportWidth) / 2
    }

    static func contentX(time: Double, pointsPerSecond: Double) -> CGFloat {
        guard time.isFinite, pointsPerSecond.isFinite else { return 0 }
        return CGFloat(time * pointsPerSecond)
    }

    static func contentOffsetX(
        time: Double,
        pointsPerSecond: Double,
        viewportWidth: CGFloat
    ) -> CGFloat {
        playheadX(viewportWidth: viewportWidth)
            - contentX(time: time, pointsPerSecond: pointsPerSecond)
    }

    static func scrubFrameDelta(
        dragPointsX: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int,
        fineModeRatio: Double = 1
    ) -> Int {
        let resolvedTotalFrames = max(1, totalFrames)
        let resolvedContentWidth = max(1, contentWidth)
        let frameDelta = -Double(dragPointsX / resolvedContentWidth) * Double(resolvedTotalFrames) * fineModeRatio
        return Int(frameDelta.rounded())
    }

    static func clampedTime(_ time: Double, duration: Double) -> Double {
        guard duration > 0, duration.isFinite else { return 0 }
        guard time.isFinite else { return 0 }
        return min(max(time, 0), duration)
    }
}
