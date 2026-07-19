import AVFoundation
import CoreMedia
import Foundation

/// Q5 — background-music ducking for the export audio mix. While speech plays the
/// music dips (default −12 dB) with a short in/out ramp, then restores — the
/// voiceover-linked ducking behaviour. Split into a pure ramp planner (device-free)
/// and a thin `AVMutableAudioMix` applier so the timing logic is fully unit-tested.
nonisolated enum AudioDuckingRampPlanner {
    /// −12 dB expressed as a linear gain (AVAudioMix volumes are linear amplitude).
    static let defaultDuckedGain: Float = 0.251_188_64
    /// Default fade in/out applied at each speech boundary.
    static let defaultRampDuration: TimeInterval = 0.25

    /// A linear-gain conversion of a decibel value (`10^(dB/20)`).
    static func linearGain(decibels: Double) -> Float {
        Float(pow(10.0, decibels / 20.0))
    }

    struct VolumeRamp: Equatable, Sendable {
        let start: TimeInterval
        let end: TimeInterval
        let fromVolume: Float
        let toVolume: Float
    }

    struct Plan: Equatable, Sendable {
        /// The music gain at t=0 — already ducked when the timeline opens on speech.
        let initialVolume: Float
        let ramps: [VolumeRamp]
    }

    /// A merged, clamped, sorted speech interval.
    struct Interval: Equatable, Sendable {
        let start: TimeInterval
        let end: TimeInterval
    }

    /// Builds a ducking plan over `[0, totalDuration]`. `normalVolume` is the
    /// un-ducked music gain, `duckedVolume` its gain during speech, `rampDuration`
    /// the fade length. Speech segments need two ramps' worth of space between
    /// them (up, then down); closer segments are merged so generated ramp ranges
    /// never overlap and the music does not bob up only to duck immediately.
    static func plan(
        speechRanges: [WaveformSpeechRange],
        totalDuration: TimeInterval,
        normalVolume: Float = 1.0,
        duckedVolume: Float = defaultDuckedGain,
        rampDuration: TimeInterval = defaultRampDuration
    ) -> Plan {
        guard totalDuration > 0 else { return Plan(initialVolume: normalVolume, ramps: []) }
        let ramp = max(0, rampDuration)
        let merged = mergedIntervals(
            speechRanges,
            totalDuration: totalDuration,
            mergeGap: ramp * 2
        )
        guard !merged.isEmpty else { return Plan(initialVolume: normalVolume, ramps: []) }

        let epsilon = 1e-6
        let initialVolume = merged[0].start <= epsilon ? duckedVolume : normalVolume
        var ramps: [VolumeRamp] = []

        for (index, interval) in merged.enumerated() {
            // Duck DOWN just before speech (skipped when already ducked at t=0).
            let downStart = max(0, interval.start - ramp)
            if interval.start - downStart > epsilon {
                ramps.append(
                    VolumeRamp(
                        start: downStart, end: interval.start,
                        fromVolume: normalVolume, toVolume: duckedVolume
                    )
                )
            }
            // Duck UP after speech, never past the clip end or the next segment.
            let nextStart = index + 1 < merged.count ? merged[index + 1].start : totalDuration
            let upEnd = min(totalDuration, min(interval.end + ramp, nextStart))
            if upEnd - interval.end > epsilon {
                ramps.append(
                    VolumeRamp(
                        start: interval.end, end: upEnd,
                        fromVolume: duckedVolume, toVolume: normalVolume
                    )
                )
            }
        }
        return Plan(initialVolume: initialVolume, ramps: ramps)
    }

    /// Merges overlapping speech ranges and ones separated by less than `mergeGap`,
    /// clamped to `[0, totalDuration]`, dropping empty spans.
    static func mergedIntervals(
        _ ranges: [WaveformSpeechRange],
        totalDuration: TimeInterval,
        mergeGap: TimeInterval
    ) -> [Interval] {
        let clamped = ranges
            .map {
                Interval(
                    start: max(0, min($0.start, totalDuration)),
                    end: max(0, min($0.end, totalDuration))
                )
            }
            .filter { $0.end - $0.start > 1e-6 }
            .sorted { $0.start < $1.start }
        guard let first = clamped.first else { return [] }

        var result: [Interval] = [first]
        for interval in clamped.dropFirst() {
            let last = result[result.count - 1]
            if interval.start - last.end <= mergeGap {
                result[result.count - 1] = Interval(start: last.start, end: max(last.end, interval.end))
            } else {
                result.append(interval)
            }
        }
        return result
    }

    /// Applies a plan to an `AVMutableAudioMix` for the background `musicTrack`.
    /// The speech/voiceover track is left at full volume (only the music ducks).
    static func makeAudioMix(
        plan: Plan,
        musicTrack: AVAssetTrack,
        timescale: CMTimeScale = 600
    ) -> AVMutableAudioMix {
        let parameters = AVMutableAudioMixInputParameters(track: musicTrack)
        parameters.setVolume(plan.initialVolume, at: .zero)
        for ramp in plan.ramps {
            parameters.setVolumeRamp(
                fromStartVolume: ramp.fromVolume,
                toEndVolume: ramp.toVolume,
                timeRange: CMTimeRange(
                    start: FrameTimeQuantizer.cmTime(
                        seconds: ramp.start,
                        preferredTimescale: timescale
                    ),
                    end: FrameTimeQuantizer.cmTime(
                        seconds: ramp.end,
                        preferredTimescale: timescale
                    )
                )
            )
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        return mix
    }
}
