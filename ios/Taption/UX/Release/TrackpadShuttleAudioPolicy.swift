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
    /// Owner 07-30 confirmed: literal "전 구간" (audible at every forward
    /// speed). Set to the ladder's own ceiling (`TrackpadShuttleGesturePolicy
    /// .maximumRate`), not a copied literal, so this tracks the ladder
    /// automatically: the same-day 07-30 ladder redefinition (0.25...10 top
    /// speed → 1...4 linear 0.5-step ladder) moved this from 10 to 4 with zero
    /// edits here.
    ///
    /// Was `2` (audible 0.25–2, silent above) — that was the quiet-fails-safe
    /// default before the owner had used the shuttle at high speed on device.
    /// Now that every step is audible, high-speed intelligibility is a
    /// real-use concern handled by `pitchAlgorithm` below, not by narrowing
    /// this cutoff again.
    static let maximumAudibleRate: Double = TrackpadShuttleGesturePolicy.maximumRate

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
    /// whole ladder with the pitch preserved, which is what keeps words
    /// identifiable at the audible steps.
    ///
    /// Owner 07-30 first raised `maximumAudibleRate` to the ladder ceiling
    /// (making the old 10x top step audible), then — same day — redefined the
    /// ladder itself down to a 1...4x linear range. The combination lowers the
    /// `.spectral` A/B's urgency: 4x is a much gentler top speed than the old
    /// 10x for `.timeDomain` speech intelligibility, so the whole audible range
    /// is now more likely to already be usable. Still kept at `.timeDomain`
    /// here (cheap, already shipped) and the A/B stays filed in
    /// `handoff/pending-tests.md` as a lower-priority device check, not
    /// decided in source.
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
