import Foundation

/// Pure placement math for the script-mode timeline-aligned mixdown (L7).
///
/// The recording mixdown must place each segment's audio at its timeline
/// `start` and leave silence in the gaps, instead of concatenating takes
/// back-to-back. This computes, for clips supplied in timeline order, the
/// resolved insertion start and the silence that precedes each clip. A clip
/// whose take runs past the next segment's start is pushed to the running
/// cursor so the single mono track never double-books a range and no recorded
/// audio is dropped.
///
/// Pure/`nonisolated` so the placement contract is unit-tested without
/// AVFoundation, a device, or real audio files.
nonisolated enum VoiceScriptMixdownTimeline {
    struct Clip: Equatable, Sendable {
        /// Timeline position (seconds) the segment starts at.
        let startSeconds: Double
        /// Clip length (seconds), as measured from the recorded audio.
        let durationSeconds: Double

        init(startSeconds: Double, durationSeconds: Double) {
            self.startSeconds = startSeconds
            self.durationSeconds = durationSeconds
        }
    }

    struct Placement: Equatable, Sendable {
        /// Absolute timeline position (seconds) the clip is inserted at.
        let startSeconds: Double
        /// Clip length (seconds) carried through from the input.
        let durationSeconds: Double
        /// Silence (seconds) inserted immediately before this clip.
        let precedingSilenceSeconds: Double
    }

    /// Resolve `clips` — which MUST already be in timeline (start-ascending)
    /// order — into monotonic, non-overlapping placements, 1:1 with the input.
    /// Silence fills every gap before and between clips; a clip whose start
    /// falls inside the previous clip is delayed to the running cursor (its
    /// preceding silence is then `0`). Non-positive durations are carried
    /// through unchanged so callers keep index alignment; filter upstream if a
    /// zero-length clip should be skipped.
    static func plan(clips: [Clip]) -> [Placement] {
        var cursor = 0.0
        var placements: [Placement] = []
        placements.reserveCapacity(clips.count)
        for clip in clips {
            let start = max(clip.startSeconds, cursor)
            let silence = max(0, start - cursor)
            placements.append(
                Placement(
                    startSeconds: start,
                    durationSeconds: clip.durationSeconds,
                    precedingSilenceSeconds: silence
                )
            )
            cursor = start + max(0, clip.durationSeconds)
        }
        return placements
    }

    /// Total timeline length (seconds) the `placements` cover.
    static func totalDurationSeconds(of placements: [Placement]) -> Double {
        guard let last = placements.last else { return 0 }
        return last.startSeconds + max(0, last.durationSeconds)
    }
}
