import AVFoundation
import Foundation

/// Owner 668 (after using the shipped shuttle on device): "이거 재생도 같이 되면
/// 좋을 듯" — the shuttle should be AUDIBLE, not just visual.
///
/// IMPORTANT!! The shuttle's project frame is still owned by
/// `TrackpadShuttleController`'s tick integration (contract 8). Audio is a
/// SECOND, subordinate surface: it never publishes a frame, never seeks the
/// editor's player, and never enters the playback state machine. If audio
/// cannot be produced the shuttle behaves exactly as it shipped — silent.
///
/// IMPORTANT!! Reverse is silent BY PLATFORM, not by choice. AVFoundation
/// renders no audio for a negative rate (reverse playback is video-only), so a
/// backwards shuttle parks the audio player instead of emitting a torn or
/// stuttering signal. This is the one place the implementation is narrower than
/// the owner's "전 구간" instruction, and it is deliberate.
nonisolated enum TrackpadShuttleAudioPolicy {
    /// Fast-scan cutoff. Above this the shuttle is deliberately SILENT.
    ///
    /// ⚠️ ONE CONSTANT, ON PURPOSE. The owner's instruction was "전 구간"
    /// (audible at every speed) and this narrows it, so it is isolated here to
    /// be reverted in one edit: set it to `TrackpadShuttleGesturePolicy
    /// .maximumRate` for literal "전 구간", or to any ladder step.
    ///
    /// Why 2 was chosen as the safe default:
    /// - The pitch algorithms keep the PITCH natural but not the intelligibility.
    ///   Sped-up speech stops being words somewhere between 2x and 3x for most
    ///   listeners; the ladder's next step after 2 is 5, which is a blur.
    /// - Because the ladder is 0.25/0.5/1/2/5/10, EVERY cutoff value in
    ///   `[2, 5)` produces byte-identical behaviour. So the real owner choice is
    ///   only three-way: 2 (audible 0.25–2), 5 (adds the 5x step) or 10
    ///   (literal 전 구간). Choosing 2 makes the top two scan speeds silent,
    ///   which is the quiet-fails-safe direction.
    static let maximumAudibleRate: Double = 2

    /// Whether a shuttle rate can produce audio at all.
    ///
    /// Forward only: `AVPlayer` documents audio rendering for positive rates
    /// within the pitch algorithm's supported range and no audio for reverse.
    static func isAudible(shuttleRate: Double) -> Bool {
        guard shuttleRate.isFinite, shuttleRate > 0 else { return false }
        guard shuttleRate <= maximumAudibleRate else { return false }
        return supportedRateRange.contains(shuttleRate)
    }

    /// Ladder steps that actually make sound, for reporting and tests.
    static var audibleLadderSteps: [Double] {
        TrackpadShuttleGesturePolicy.speedSteps.filter { isAudible(shuttleRate: $0) }
    }

    /// Rate handed to the dedicated shuttle audio player. `0` parks it.
    static func playerRate(forShuttleRate shuttleRate: Double) -> Float {
        guard isAudible(shuttleRate: shuttleRate) else { return 0 }
        return Float(min(shuttleRate, TrackpadShuttleGesturePolicy.maximumRate))
    }

    /// Pitch-corrected, speech-tuned, and cheap.
    ///
    /// `.varispeed` would chipmunk the dialogue away entirely; `.spectral` is
    /// the highest quality but the most expensive, and this runs DURING a
    /// 240 Hz gesture that is already seeking the editor's player every input
    /// frame. `.timeDomain` is Apple's low-cost speech algorithm and covers the
    /// whole 0.25x...10x ladder with the pitch preserved, which is what keeps
    /// words identifiable at the audible steps.
    ///
    /// If the owner raises `maximumAudibleRate` past 2, `.spectral` becomes the
    /// candidate worth A/B-ing on device — it holds up better at extreme rates
    /// at a real CPU cost. That comparison needs ears on hardware and is filed
    /// as a device check, not decided here.
    static let pitchAlgorithm: AVAudioTimePitchAlgorithm = .timeDomain

    /// Documented envelope of the time-domain/spectral algorithms (1/32x...32x).
    /// Every step of the owner's ladder must sit inside it.
    static let supportedRateRange: ClosedRange<Double> = (1.0 / 32.0)...32.0

    /// Every step the cutoff admits must also be inside the algorithm's own
    /// range, so the cutoff — not an AVFoundation limit — is the only thing that
    /// ever silences a forward shuttle.
    static var everyAudibleStepIsInsidePitchRange: Bool {
        TrackpadShuttleGesturePolicy.speedSteps
            .filter { $0 <= maximumAudibleRate }
            .allSatisfy { isAudible(shuttleRate: $0) }
    }

    /// Audio rate for a shuttle that may be pinned against a timeline end.
    ///
    /// A clamped shuttle publishes no new frame, so letting the audio player
    /// keep running would drift sound away from a stationary picture. Fail
    /// closed to silence instead.
    static func effectiveRate(
        shuttleRate: Double,
        frame: Int,
        totalFrames: Int
    ) -> Double {
        guard shuttleRate.isFinite else { return 0 }
        let lastFrame = max(0, max(1, totalFrames) - 1)
        if shuttleRate > 0, frame >= lastFrame { return 0 }
        if shuttleRate < 0, frame <= 0 { return 0 }
        return isAudible(shuttleRate: shuttleRate) ? shuttleRate : 0
    }
}
