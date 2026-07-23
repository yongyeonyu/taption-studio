import CoreGraphics
import Foundation

/// Pure geometry for the fixed-center playhead scroll model.
///
/// The playhead is pinned at the viewport horizontal center. Timeline content
/// translates under that fixed playhead, so waveform, subtitle track, ruler,
/// and retained render-spine consumers can share one center-derived offset.
nonisolated enum FixedCenterPlayheadScrollPolicy {
    /// Owner-approved 2026-07-23: direct touch must move the visible playhead
    /// at every zoom level. Fixed-center pan-as-scrub remains only as an
    /// internal launch-time A/B override; it is no longer shipped behavior.
    nonisolated static let defaultIsEnabled = false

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

    /// The shipped path returns false at every zoom. The geometry check remains
    /// for the explicit A/B override so legacy fixed-center behavior can never
    /// accidentally activate merely because the timeline is wider.
    static func usesFixedCenter(
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> Bool {
        guard isEnabled,
              contentWidth.isFinite,
              viewportWidth.isFinite else {
            return false
        }
        return max(1, contentWidth) > max(1, viewportWidth) + 0.5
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
