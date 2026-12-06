import CoreGraphics
import Foundation
import TaptionCoreEngine

/// Owner 07-29 (Q4): the touch widget's precise-scrub mode gets a FIXED
/// points-per-frame mapping with one haptic detent per frame boundary, so
/// frame-accurate positioning no longer requires zooming in.
///
/// Why a new mapping was required at all. The shipped precise scrub is
/// `TimelineTrackpadPanDirection.detailPlayheadFrame`, which is zoom-dependent:
///
///     frameDelta = totalFrames * (dx / contentWidth) * sensitivity(1/3)
///     contentWidth = viewportWidth * zoomScale
///
/// For a 30-minute 30fps source on a ~700pt face that is ~25.7 frames per
/// POINT at fit-to-view and ~187 points per FRAME at maximum zoom. A detent per
/// frame is physically impossible at one end and useless at the other, and
/// "frame stepping without zooming" cannot exist on that curve at all. The
/// owner approved replacing the mapping for this one mode.
///
/// IMPORTANT!! The legacy zoom-dependent path is NOT deleted. `resolvedFrame`
/// returns `nil` whenever the fixed mapping's premises cannot be proved, and
/// the call site falls back to the exact shipped behaviour (fail-closed).
nonisolated enum TrackpadFrameDetentPolicy {
    /// Owner-confirmed (07-29): 8 points is exactly one frame, independent of
    /// zoom. This stays the mapping's base unit; every existing caller and test
    /// of `resolvedFrame` keeps this default.
    static let pointsPerFrame: CGFloat = TrackpadFrameDetentMetrics.pointsPerFrame

    /// Owner 668, after using precise mode on device: "더 느리게 해줘".
    ///
    /// The slowdown is expressed HERE rather than as another sensitivity
    /// multiplier because the fixed mapping is the default path and multipliers
    /// do not reach it — `resolvedFrame` divides travel by points-per-frame and
    /// nothing else. Widening the interval is therefore the only honest way to
    /// slow this mode down, and it keeps the frame/detent relationship exact:
    /// detents are counted from PUBLISHED frames, so one tick per frame
    /// boundary survives unchanged, only spaced further apart.
    ///
    /// Sized, not guessed. The mapping consumes VIEWPORT-space travel, which is
    /// finger travel scaled by `viewportWidth / touchWidth`. On the shipped iPad
    /// layout that ratio is ~1.13 (the control column takes ~132pt off a
    /// ~1150pt lane), so the shipped 8pt interval is ~7.1 points of actual
    /// finger travel per frame — at 30fps a one-second move costs ~212pt, i.e.
    /// a full pad sweep covers ~5 seconds of media. Doubling the interval puts
    /// it at ~14.2 points of finger travel per frame (~2.4 s of media per
    /// sweep), which is the "frame stepping" regime the owner is asking for
    /// while still crossing a subtitle-length span in one gesture.
    static let preciseScrubSlowdownFactor: CGFloat =
        TrackpadFrameDetentMetrics.preciseScrubSlowdownFactor

    /// Points-per-frame actually used by the precise scrub.
    static var preciseScrubPointsPerFrame: CGFloat {
        TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
    }

    /// Above this many frames in a single input event the finger is flicking,
    /// not stepping. The frames still move exactly (timing truth is never
    /// approximated); only the haptic collapses to a single tick, because the
    /// Taptic engine cannot render a burst that dense and firing per frame
    /// there would just be a smear.
    static let maximumDetentBurst = TrackpadFrameDetentMetrics.maximumDetentBurst

    /// Explicit A/B escape hatch, matching the repository's flag convention.
    /// `AISS_TRACKPAD_FIXED_FRAME_DETENT=0` restores the shipped zoom-dependent
    /// precise scrub with no haptics.
    static let defaultIsEnabled = true

    static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_TRACKPAD_FIXED_FRAME_DETENT") else {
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

    /// Project frame for a fixed-mapping precise scrub, or `nil` when the
    /// caller must fall back to the shipped zoom-dependent mapping.
    ///
    /// Returning `nil` (rather than a clamped guess) is the fail-closed
    /// contract: an unusable input must never invent a frame, because this
    /// value becomes the shared project frame every surface consumes.
    static func resolvedFrame(
        anchorFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        pointsPerFrame: CGFloat = Self.pointsPerFrame
    ) -> Int? {
        guard isEnabled else { return nil }
        guard totalFrames > 0 else { return nil }
        return TrackpadFrameDetentMetrics.steppedValue(
            anchor: anchorFrame,
            translation: translationX,
            lowerBound: 0,
            upperBound: max(0, totalFrames - 1),
            pointsPerStep: pointsPerFrame
        )
    }

    /// Number of frame boundaries crossed between two published frames.
    ///
    /// Invariant: this is exactly `|to - from|`. The detent count and the
    /// number of frames the timeline actually moved are the same number by
    /// construction — they are not two independently maintained counters.
    static func detentCount(fromFrame: Int, toFrame: Int) -> Int {
        TrackpadFrameDetentMetrics.detentCount(
            fromFrame: fromFrame,
            toFrame: toFrame
        )
    }

    /// How many physical haptic ticks to emit for a crossing of `detentCount`
    /// frames. Equal to the count inside the stepping regime; collapsed to one
    /// slip tick past `maximumDetentBurst`.
    static func hapticTickCount(
        detentCount: Int,
        maximumDetentBurst: Int = Self.maximumDetentBurst
    ) -> Int {
        TrackpadFrameDetentMetrics.hapticTickCount(
            detentCount: detentCount,
            maximumDetentBurst: maximumDetentBurst
        )
    }
}

/// Fixed detail-search rate for a held precise scrub. Horizontal movement
/// remains frame-exact; vertical finger travel is intentionally ignored so a
/// settings-selected rate cannot change during the gesture.
nonisolated enum TrackpadPreciseScrubRatePolicy {
    /// Kept as a vocabulary for the Settings control and playhead-knob shape.
    /// A detail drag itself has no vertical detents: Y must not change its
    /// horizontal frame mapping.
    static let rates = TouchWidgetTrackpadPreciseScrubPolicy.rates
    static let defaultRate = TouchWidgetTrackpadPreciseScrubPolicy.defaultRate
    static var factoryDefaultRate: CGFloat {
        normalizedRate(CGFloat(TaptionFactoryDefaults.current.trackpadDetailSearchRate))
    }
    /// SPDSLD1205 (owner 2026-12-05): the slow search a stationary hold turns
    /// on runs at the Settings "Detail Search Rate", exactly as its label
    /// reads. It used to be a fixed x0.5 with a 2x multiplier that ignored
    /// the setting.
    static var selectedModeRate: CGFloat { initialRate }
    static let selectedModeSpeedMultiplier: CGFloat = 1
    private static let settingsKey = "editor.trackpad.detailSearchRate"

    /// Input snapshots this persisted setting on gesture begin so a setting
    /// change cannot perturb a detail drag already in flight.
    static var initialRate: CGFloat {
        guard UserDefaults.standard.object(forKey: settingsKey) != nil else {
            return factoryDefaultRate
        }
        return normalizedRate(
            CGFloat(UserDefaults.standard.double(forKey: settingsKey))
        )
    }

    static func setConfiguredRate(_ rate: CGFloat) {
        UserDefaults.standard.set(Double(normalizedRate(rate)), forKey: settingsKey)
    }

    private static func normalizedRate(_ rate: CGFloat) -> CGFloat {
        TouchWidgetTrackpadPreciseScrubPolicy.normalizedRate(rate)
    }

    static func rate(forVerticalTranslation translationY: CGFloat) -> CGFloat {
        // Compatibility entry for callers compiled against the old policy.
        // The vertical ruler is gone, so Y is deliberately a no-op.
        _ = translationY
        return initialRate
    }

    static func pointsPerFrame(
        base: CGFloat,
        rate: CGFloat,
        speedMultiplier: CGFloat = 1
    ) -> CGFloat {
        TouchWidgetTrackpadPreciseScrubPolicy.pointsPerFrame(
            base: base,
            rate: rate,
            speedMultiplier: speedMultiplier
        )
    }

    static func label(for rate: CGFloat) -> String {
        TouchWidgetTrackpadPreciseScrubPolicy.label(for: rate)
    }

    static func cornerRadius(for rate: CGFloat, side: CGFloat) -> CGFloat {
        TouchWidgetTrackpadPreciseScrubPolicy.cornerRadius(
            for: rate,
            side: side
        )
    }
}
