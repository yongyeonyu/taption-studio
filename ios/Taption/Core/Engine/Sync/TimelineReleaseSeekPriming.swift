import Foundation

/// Opt-in predictive priming for the finger-up (terminal) scrub seek.
///
/// Build 662 measured release decoder settle — finger-up until AVPlayer holds
/// the exact release frame — at `209–242 ms` on the 0/50/100 % lanes against a
/// `100 ms` gate. The reuse route is inline and effectively free; the cost is
/// paid only when the release itself has to start a fresh random-access decode.
/// Build 634 measured that same fresh decode at `226.31–228.49 ms`, so the
/// remaining time is AVPlayer's own precise-seek decode, not scheduling.
///
/// The only way to shorten it without delaying UI truth is to start the correct
/// decode before finger-up. A drag that is about to end decelerates first, so
/// this primer watches the gesture's own velocity and reports the moment the
/// current frame becomes a credible release prediction. The prediction changes
/// nothing about the release contract: the release still commits the exact
/// frame synchronously and still runs its normal route. A primed decode is used
/// only when the release lands on the identical frame and tolerance, and a
/// wrong prediction costs one preview decode that the drag would have issued
/// anyway.
///
/// Default OFF. `AISS_RELEASE_SEEK_PRIMING=1` opts in for the device A/B.
nonisolated enum TimelineReleaseSeekPrimingPolicy {
    nonisolated static let defaultIsEnabled = false

    /// Launch-frozen so one gesture cannot straddle two policies.
    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_RELEASE_SEEK_PRIMING") else {
            return defaultIsEnabled
        }
        return isEnabled(rawValue: String(cString: rawValue))
    }()

    /// Pure core so the frozen flag parse stays unit-testable.
    nonisolated static func isEnabled(rawValue: String) -> Bool {
        switch rawValue.lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }

    /// Input samples required before this gesture's peak velocity is a
    /// trustworthy comparison basis.
    nonisolated static let minimumSampleCount = 3

    /// Smoothed velocity must fall to this share of the gesture peak before the
    /// current frame counts as a deceleration prediction.
    nonisolated static let decelerationVelocityRatio = 0.35

    /// Weight of the newest velocity sample; one jittery input frame must not
    /// look like a stop.
    nonisolated static let velocitySmoothingWeight = 0.5

    /// A finger whose project frame has not changed for this long is treated as
    /// stopped. High zoom keeps delivering input while the frame stays put.
    nonisolated static let dwellInterval: TimeInterval = 0.03

    /// Lower bound between two primed decodes in one gesture. Priming preempts
    /// an obsolete in-flight preview decode, so it stays bounded.
    nonisolated static let minimumReprimeInterval: TimeInterval = 0.09

    /// A gap longer than this is a stall, not motion; its velocity is discarded
    /// instead of being read as a stop.
    nonisolated static let maximumSampleInterval: TimeInterval = 0.5

    /// Frame velocity is zoom dependent (fit zoom moves thousands of frames per
    /// second for the same finger speed), so the deceleration test is expressed
    /// as a ratio of this gesture's own peak. Scale free by construction.
    nonisolated static func isDecelerating(
        smoothedVelocity: Double,
        peakVelocity: Double
    ) -> Bool {
        guard peakVelocity > 0, smoothedVelocity.isFinite else { return false }
        return smoothedVelocity <= peakVelocity * decelerationVelocityRatio
    }
}

/// Per-gesture velocity tracker that decides when to pre-issue the exact seek.
///
/// Value type with no allocation and no player reference, so the decision is
/// unit-testable without AVFoundation and cannot itself delay an input frame.
nonisolated struct TimelineReleaseSeekPrimer: Equatable, Sendable {
    /// Frozen at construction from the kill switch; tests inject it directly.
    let isEnabled: Bool

    private(set) var sampleCount = 0
    private(set) var smoothedVelocity: Double = 0
    private(set) var peakVelocity: Double = 0
    private(set) var primeCount = 0
    private var lastFrame: Int?
    private var lastSampleUptime: TimeInterval?
    private var lastFrameChangeUptime: TimeInterval?
    private var lastPrimedFrame: Int?
    private var lastPrimeUptime: TimeInterval?

    init(isEnabled: Bool = TimelineReleaseSeekPrimingPolicy.isEnabled) {
        self.isEnabled = isEnabled
    }

    /// Records one drag input frame and reports whether this frame should be
    /// primed as the predicted release frame.
    ///
    /// Fail-closed: with the flag off it always answers `false` and keeps no
    /// state, so the existing release path is bit-identical.
    mutating func recordInput(frame: Int, now: TimeInterval) -> Bool {
        guard isEnabled else { return false }
        defer {
            lastFrame = frame
            lastSampleUptime = now
        }
        guard let lastFrame, let lastSampleUptime else {
            sampleCount = 1
            lastFrameChangeUptime = now
            return false
        }
        sampleCount += 1
        let interval = now - lastSampleUptime
        let frameDelta = abs(frame - lastFrame)
        if frame != lastFrame {
            lastFrameChangeUptime = now
        }
        guard interval > 0,
              interval <= TimelineReleaseSeekPrimingPolicy.maximumSampleInterval else {
            // A stall carries no velocity information. Keep the peak, drop the
            // sample rather than reading the gap as a deceleration.
            return false
        }
        let velocity = Double(frameDelta) / interval
        let weight = TimelineReleaseSeekPrimingPolicy.velocitySmoothingWeight
        smoothedVelocity = weight * velocity + (1 - weight) * smoothedVelocity
        peakVelocity = max(peakVelocity, smoothedVelocity)

        guard sampleCount >= TimelineReleaseSeekPrimingPolicy.minimumSampleCount else {
            return false
        }
        let dwelled: Bool
        if frame == lastFrame, let lastFrameChangeUptime {
            dwelled = now - lastFrameChangeUptime
                >= TimelineReleaseSeekPrimingPolicy.dwellInterval
        } else {
            dwelled = false
        }
        let decelerating = TimelineReleaseSeekPrimingPolicy.isDecelerating(
            smoothedVelocity: smoothedVelocity,
            peakVelocity: peakVelocity
        )
        guard dwelled || decelerating else { return false }
        guard frame != lastPrimedFrame else { return false }
        if let lastPrimeUptime,
           now - lastPrimeUptime
            < TimelineReleaseSeekPrimingPolicy.minimumReprimeInterval {
            return false
        }
        lastPrimedFrame = frame
        lastPrimeUptime = now
        primeCount += 1
        return true
    }

    /// Every gesture starts and ends with a clean prediction history: a stale
    /// peak from the previous drag must never authorize a prime in this one.
    mutating func reset() {
        sampleCount = 0
        smoothedVelocity = 0
        peakVelocity = 0
        primeCount = 0
        lastFrame = nil
        lastSampleUptime = nil
        lastFrameChangeUptime = nil
        lastPrimedFrame = nil
        lastPrimeUptime = nil
    }
}
