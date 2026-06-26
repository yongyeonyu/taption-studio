import CoreGraphics
import Foundation

nonisolated enum TimelinePlaybackRenderClockPublishPolicy {
    static let minimumTimeDelta: TimeInterval = 0.000_1

    @MainActor
    static func minimumTimeDeltaForPixelChange(
        viewportWidth: CGFloat,
        zoomState: TimelineZoomState,
        totalFrames: Int,
        fps: Double,
        displayScale: CGFloat
    ) -> TimeInterval {
        guard viewportWidth.isFinite,
              fps.isFinite,
              displayScale.isFinite,
              totalFrames > 0 else {
            return minimumTimeDelta
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let duration = FrameClockSync.time(for: totalFrames, fps: normalizedFPS)
        guard duration > 0 else { return minimumTimeDelta }

        let safeViewportWidth = max(1, viewportWidth)
        let scaledWidth = safeViewportWidth * CGFloat(zoomState.scale)
        let contentWidth = max(
            safeViewportWidth,
            min(TimelineZoomState.maximumContentWidth, scaledWidth)
        )
        let scale = max(displayScale, 1)
        let halfPhysicalPixelInPoints = 0.5 / scale
        let secondsPerPoint = duration / TimeInterval(contentWidth)
        let delta = TimeInterval(halfPhysicalPixelInPoints) * secondsPerPoint
        guard delta.isFinite, delta > 0 else { return minimumTimeDelta }
        return max(minimumTimeDelta, delta)
    }
}
