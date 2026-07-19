import CoreGraphics
import Foundation
import UIKit

nonisolated enum TimelinePlaybackRenderClockPublishPolicy {
    static let minimumTimeDelta: TimeInterval = 0.000_1
    static let maximumPixelCoalescedTimeDelta: TimeInterval = 1.0 / 30.0
    static let maximumHighZoomPublishRate: Double = 24.0
    static let minimumSwiftUIContentPublishFPS = 60

    /// Display-rate playback scroll (owner decision 2026-07-16, after device
    /// A/B: visual publish 19→103Hz, playback-only CPU avg +26%, 0 dropped
    /// frames, thermal nominal): **default ON for ProMotion (≥120Hz) panels**,
    /// where the source-frame floor stair-stepped the scroll at ~30Hz and read
    /// as continuous micro stutter. 60Hz panels keep the floor (half the gain,
    /// same cost). Env override: AISS_TIMELINE_DISPLAY_RATE_SCROLL=1 forces on,
    /// =0 forces off (A/B escape hatch either way).
    @MainActor
    static let allowsDisplayRateScroll: Bool = {
        switch ProcessInfo.processInfo.environment["AISS_TIMELINE_DISPLAY_RATE_SCROLL"] {
        case "1": return true
        case "0": return false
        default: return UIScreen.main.maximumFramesPerSecond >= 120
        }
    }()

    static func sourceFramePublishDelta(fps: Double) -> TimeInterval {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        guard normalizedFPS.isFinite, normalizedFPS > 0 else {
            return minimumTimeDelta
        }
        return max(
            minimumTimeDelta,
            FrameTimeQuantizer.frameDurationSeconds(fps: normalizedFPS)
        )
    }

    /// The retained CALayer spine keeps the playhead at the panel refresh
    /// rate. The large SwiftUI waveform/ruler tree only needs a stable
    /// source-aware cadence; asking it to rebuild at 120 Hz caused irregular
    /// 70-80 Hz delivery and visible catch-up jumps on large projects.
    static func swiftUIContentPublishFPS(
        displayFPS: Int,
        sourceFPS: Double
    ) -> Int {
        let normalizedDisplayFPS = displayFPS > 0
            ? min(240, max(30, displayFPS))
            : 60
        let stableFloor = min(normalizedDisplayFPS, minimumSwiftUIContentPublishFPS)
        guard sourceFPS.isFinite, sourceFPS > 0 else {
            return stableFloor
        }
        let normalizedSourceFPS = FrameTimeQuantizer.normalizeFPS(sourceFPS)
        let sourceCadence = max(1, Int(ceil(normalizedSourceFPS)))
        return min(normalizedDisplayFPS, max(stableFloor, sourceCadence))
    }

    @MainActor
    static func minimumTimeDeltaForPixelChange(
        viewportWidth: CGFloat,
        zoomState: TimelineZoomState,
        totalFrames: Int,
        fps: Double,
        displayScale: CGFloat,
        allowsDisplayRateScroll: Bool? = nil
    ) -> TimeInterval {
        // Default-argument expressions evaluate outside the actor (Swift 6
        // error); resolve the MainActor-isolated device default in the body.
        let allowsDisplayRateScroll = allowsDisplayRateScroll ?? Self.allowsDisplayRateScroll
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
        if allowsDisplayRateScroll {
            // Pixel-visibility gating only: publish whenever the content has
            // moved half a physical pixel, letting 120Hz panels scroll
            // continuously. Both frame-rate floors are bypassed.
            return max(minimumTimeDelta, min(delta, maximumPixelCoalescedTimeDelta))
        }
        let pixelPublishDelta = max(
            sourceFramePublishDelta(fps: normalizedFPS),
            min(delta, maximumPixelCoalescedTimeDelta)
        )
        guard zoomState.scale > 1 else {
            return pixelPublishDelta
        }
        return max(pixelPublishDelta, 1.0 / maximumHighZoomPublishRate)
    }

    static func shouldSkipPlaybackAnchorSync(
        previousAnchorTime: TimeInterval,
        nextAnchorTime: TimeInterval,
        duration: TimeInterval,
        minimumPublishTimeDelta: TimeInterval,
        isPlaying: Bool
    ) -> Bool {
        guard isPlaying,
              previousAnchorTime.isFinite,
              nextAnchorTime.isFinite,
              duration.isFinite,
              duration > 0,
              nextAnchorTime > 0,
              nextAnchorTime < duration else {
            return false
        }
        let threshold = max(minimumTimeDelta, minimumPublishTimeDelta)
        guard threshold.isFinite, threshold > 0 else { return false }
        return abs(nextAnchorTime - previousAnchorTime) < threshold
    }

    static func visualPublishRateCeiling(
        displayFPS: Int,
        minimumPublishTimeDelta: TimeInterval
    ) -> Double {
        let normalizedDisplayFPS = Double(max(1, displayFPS))
        let threshold = max(minimumTimeDelta, minimumPublishTimeDelta)
        guard threshold.isFinite, threshold > 0 else {
            return normalizedDisplayFPS
        }
        return min(normalizedDisplayFPS, 1.0 / threshold)
    }

    static func expectedDisplayTickSkipRatio(
        displayTickRateHz: Double,
        minimumPublishTimeDelta: TimeInterval
    ) -> Double {
        guard displayTickRateHz.isFinite, displayTickRateHz > 0 else { return 0 }
        let targetPublishRate = visualPublishRateCeiling(
            displayFPS: Int(displayTickRateHz.rounded(.toNearestOrAwayFromZero)),
            minimumPublishTimeDelta: minimumPublishTimeDelta
        )
        return min(1, max(0, 1 - (targetPublishRate / displayTickRateHz)))
    }

    static func isDisplayTickSkipExpected(
        observedSkipRatio: Double,
        displayTickRateHz: Double,
        minimumPublishTimeDelta: TimeInterval,
        tolerance: Double = 0.20
    ) -> Bool {
        guard observedSkipRatio.isFinite,
              displayTickRateHz.isFinite,
              tolerance.isFinite else {
            return false
        }
        let threshold = max(minimumTimeDelta, minimumPublishTimeDelta)
        let displayTickInterval = 1.0 / max(1, displayTickRateHz)
        guard threshold > displayTickInterval else {
            return observedSkipRatio <= max(0, tolerance)
        }
        let expectedRatio = expectedDisplayTickSkipRatio(
            displayTickRateHz: displayTickRateHz,
            minimumPublishTimeDelta: threshold
        )
        return observedSkipRatio <= min(1, expectedRatio + max(0, tolerance))
    }
}
