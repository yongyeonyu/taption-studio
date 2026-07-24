import CoreGraphics
import Foundation

/// Pure geometry for the fixed-center playhead scroll model.
///
/// The playhead is pinned at the viewport horizontal center. Timeline content
/// translates under that fixed playhead, so waveform, subtitle track, ruler,
/// and retained render-spine consumers can share one center-derived offset.
nonisolated enum FixedCenterPlayheadScrollPolicy {
    /// Owner-approved 2026-07-24: the playhead is one fixed-center object during
    /// playback at every zoom level. Direct manipulation remains touch-mapped:
    /// the visible playhead moves with the requested frame while every timeline
    /// lane stays frame-synchronized.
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
        viewportWidth: CGFloat,
        isPlaybackActive: Bool
    ) -> Bool {
        guard isEnabled,
              isPlaybackActive,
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

    static func timeUnderPlayhead(
        contentOffsetX: CGFloat,
        pointsPerSecond: Double,
        viewportWidth: CGFloat
    ) -> Double {
        guard pointsPerSecond > 0, pointsPerSecond.isFinite else { return 0 }
        let contentX = playheadX(viewportWidth: viewportWidth) - contentOffsetX
        return Double(contentX) / pointsPerSecond
    }

    static func scrubTimeDelta(
        dragPointsX: CGFloat,
        pointsPerSecond: Double,
        fineModeRatio: Double = 1
    ) -> Double {
        guard pointsPerSecond > 0, pointsPerSecond.isFinite, fineModeRatio.isFinite else {
            return 0
        }
        return -Double(dragPointsX) / pointsPerSecond * fineModeRatio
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

    static func frameSnapped(_ time: Double, framesPerSecond: Double) -> Double {
        guard framesPerSecond > 0, framesPerSecond.isFinite, time.isFinite else { return time }
        return (time * framesPerSecond).rounded() / framesPerSecond
    }

    static func contentOffsetXPreservingCenter(
        timeUnderPlayhead: Double,
        newPointsPerSecond: Double,
        viewportWidth: CGFloat
    ) -> CGFloat {
        contentOffsetX(
            time: timeUnderPlayhead,
            pointsPerSecond: newPointsPerSecond,
            viewportWidth: viewportWidth
        )
    }
}
