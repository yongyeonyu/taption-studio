import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import Taption

/// A-1: the burned-export per-frame cue lookup decides a frame boundary, so the
/// presentation timestamp enters the cue frame grid through the quantizer
/// instead of being compared as a raw `FrameTimeQuantizer.seconds(from:)`
/// double (that call is a validated `CMTimeGetSeconds`, not a quantizer).
///
/// The suite pins three separate facts:
/// 1. the frame-domain lookup selects exactly the cue the proven seconds lookup
///    selected, on both the source grid and the coarser composition grid — the
///    refactor may not move a single burned frame,
/// 2. the half-open cue contract survives the move to integer frames, and
/// 3. the fail-closed guards — no source rate and no negative-time clamp — so
///    quantization can never invent a rate or a frame 0 activation.
struct BurnedSubtitleVideoExportCueFrameLookupTests {
    private static let ntscFPS = 30_000.0 / 1_001.0

    private struct CueGrid {
        let startFrames: [Int]
        let endFramesExclusive: [Int]
        let startTimes: [TimeInterval]
        let endTimes: [TimeInterval]
    }

    private static func cueGrid(fps: Double) -> CueGrid {
        let subtitles = (0..<24).map { index -> SubtitleSegment in
            let start = Double(index) * 1.37
            return SubtitleSegment(
                index: index + 1,
                start: start,
                end: start + 0.91,
                text: "Cue \(index)"
            )
        }
        let timings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: subtitles,
            fps: fps,
            duration: 40
        )
        return CueGrid(
            startFrames: timings.map(\.startFrame),
            endFramesExclusive: timings.map(\.endFrameExclusive),
            startTimes: timings.map(\.startTime),
            endTimes: timings.map(\.endTime)
        )
    }

    /// The pre-change lookup, kept verbatim as the reference implementation.
    private static func secondsDomainIndex(
        time: TimeInterval,
        grid: CueGrid
    ) -> Int? {
        guard !grid.startTimes.isEmpty else { return nil }
        var low = 0
        var high = grid.startTimes.count - 1
        var candidate = -1
        while low <= high {
            let mid = (low + high) / 2
            if grid.startTimes[mid] <= time {
                candidate = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        guard candidate >= 0, time < grid.endTimes[candidate] else { return nil }
        return candidate
    }

    private static func frameDomainIndex(
        time: CMTime,
        fps: Double,
        grid: CueGrid
    ) -> Int? {
        guard let frame = BurnedSubtitleVideoExportRenderer.cueFrame(
            forPresentationTime: time,
            fps: fps
        ) else {
            return secondsDomainIndex(
                time: FrameTimeQuantizer.seconds(from: time),
                grid: grid
            )
        }
        return BurnedSubtitleVideoExportRenderer.activeCueIndex(
            frame: frame,
            startFrames: grid.startFrames,
            endFramesExclusive: grid.endFramesExclusive
        )
    }

    @Test func frameDomainCueLookupMatchesSecondsLookupOnTheSourceFrameGrid() {
        let fps = Self.ntscFPS
        let grid = Self.cueGrid(fps: fps)
        #expect(!grid.startFrames.isEmpty)

        for frame in 0..<1_200 {
            let presentationTime = FrameTimeQuantizer.cmTime(for: frame, fps: fps)
            let expected = Self.secondsDomainIndex(
                time: FrameTimeQuantizer.seconds(from: presentationTime),
                grid: grid
            )
            let actual = Self.frameDomainIndex(
                time: presentationTime,
                fps: fps,
                grid: grid
            )
            #expect(actual == expected, "frame \(frame) selected \(String(describing: actual))")
        }
    }

    /// `makeVideoComposition` rounds `frameDuration` to a whole timescale, so the
    /// CoreImage handler samples a 29.97 export on a 1/30 grid. Those timestamps
    /// are off the cue grid by design and must still resolve identically.
    @Test func frameDomainCueLookupMatchesSecondsLookupOnACoarserCompositionGrid() {
        let fps = Self.ntscFPS
        let grid = Self.cueGrid(fps: fps)

        for step in 0..<1_200 {
            let presentationTime = CMTime(value: CMTimeValue(step), timescale: 30)
            let expected = Self.secondsDomainIndex(
                time: FrameTimeQuantizer.seconds(from: presentationTime),
                grid: grid
            )
            let actual = Self.frameDomainIndex(
                time: presentationTime,
                fps: fps,
                grid: grid
            )
            #expect(actual == expected, "composition step \(step) selected \(String(describing: actual))")
        }
    }

    @Test func cueActivationStaysHalfOpenInTheFrameDomain() {
        let grid = Self.cueGrid(fps: Self.ntscFPS)
        let cueIndex = 3
        let startFrame = grid.startFrames[cueIndex]
        let endFrameExclusive = grid.endFramesExclusive[cueIndex]

        #expect(
            BurnedSubtitleVideoExportRenderer.activeCueIndex(
                frame: startFrame,
                startFrames: grid.startFrames,
                endFramesExclusive: grid.endFramesExclusive
            ) == cueIndex
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.activeCueIndex(
                frame: endFrameExclusive - 1,
                startFrames: grid.startFrames,
                endFramesExclusive: grid.endFramesExclusive
            ) == cueIndex
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.activeCueIndex(
                frame: startFrame - 1,
                startFrames: grid.startFrames,
                endFramesExclusive: grid.endFramesExclusive
            ) != cueIndex
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.activeCueIndex(
                frame: endFrameExclusive,
                startFrames: grid.startFrames,
                endFramesExclusive: grid.endFramesExclusive
            ) != cueIndex
        )
    }

    /// A-1 fail-closed. Without a source rate there is no frame grid, so the
    /// lookup must refuse to quantize rather than substitute 30 fps.
    @Test func missingSourceRateNeverSubstitutesADefaultFrameRate() {
        let presentationTime = FrameTimeQuantizer.cmTime(for: 120, fps: Self.ntscFPS)

        #expect(
            BurnedSubtitleVideoExportRenderer.cueFrame(
                forPresentationTime: presentationTime,
                fps: 0
            ) == nil
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.cueFrame(
                forPresentationTime: presentationTime,
                fps: .nan
            ) == nil
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.cueFrame(
                forPresentationTime: presentationTime,
                fps: -1
            ) == nil
        )
        // The 30 fps substitution this guard rejects would have produced a real
        // (and wrong) frame for the same timestamp.
        #expect(FrameClockSync.frame(for: presentationTime, fps: 30, mode: .floor) > 0)
    }

    /// The one case where naive quantization genuinely diverges from the proven
    /// seconds lookup: the quantizer clamps every non-positive time to frame 0,
    /// which would activate the first cue for a pre-roll timestamp that the
    /// seconds comparison correctly reported as "before every cue".
    @Test func negativePresentationTimeNeverActivatesTheFirstCue() {
        let fps = Self.ntscFPS
        let grid = Self.cueGrid(fps: fps)
        #expect(grid.startFrames.first == 0)

        let negativeTime = CMTime(value: -1_001, timescale: 30_000)
        // Naive quantization would clamp to frame 0 and light up cue 0.
        #expect(FrameClockSync.frame(for: negativeTime, fps: fps, mode: .floor) == 0)
        #expect(
            BurnedSubtitleVideoExportRenderer.cueFrame(
                forPresentationTime: negativeTime,
                fps: fps
            ) == nil
        )

        let expected = Self.secondsDomainIndex(
            time: FrameTimeQuantizer.seconds(from: negativeTime),
            grid: grid
        )
        #expect(expected == nil)
        #expect(
            Self.frameDomainIndex(time: negativeTime, fps: fps, grid: grid) == expected
        )
    }
}
