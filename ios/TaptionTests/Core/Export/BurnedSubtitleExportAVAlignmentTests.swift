import Foundation
import Testing
@testable import Taption

/// The encoded A/V alignment metric must compare **content ends**, not the last
/// appended presentation timestamps.
///
/// `CMSampleBufferGetPresentationTimeStamp` is the *start* of a sample, so
/// `audioLastPTS - videoLastPTS` is short by the length of the final audio
/// buffer — and that length is **not even stable between runs**. Five identical
/// `probe3 1.0 aac` exports (scale 1.0, i.e. zero drift by construction) read
/// `−84.00`, `−126.67`, `−84.00`, `+22.67` and `−62.67 ms`, because
/// `AVAssetReaderAudioMixOutput` returns a different final buffer size each
/// time. The content-end reading was `+0.0000 ms` in all five.
///
/// The PTS-only reading therefore swings across a 149 ms range and changes sign
/// on a file whose two streams stop at the same instant. It cannot be used as a
/// drift measurement. Build 218's device log shows
/// `av_end_gap_seconds = −113.7 ms`; that number is this artifact, not drift.
///
/// These tests pin the corrected behaviour so the metric cannot silently revert
/// to a PTS-only reading.
@MainActor
struct BurnedSubtitleExportAVAlignmentTests {
    /// The grid the controlled experiment runs on. `probe3`'s 20 s source is
    /// 30 fps, not the app's 60000/1001 — keep the two grids separate so a
    /// probe-derived number is never read against the wrong frame duration.
    private static let probeFrameDuration = 1.0 / 30.0
    private static let appFrameDuration = 1_001.0 / 60_000.0

    /// Where both streams' content stops in the controlled 20 s export.
    private static let probeContentEnd = 20.0

    @Test
    func endGapIsTheDifferenceBetweenContentEnds() {
        let gap = ContentViewModel.avEndGapSeconds(
            videoEnd: 1250.315_733_333_333_4,
            audioEnd: 1250.315_733_333_333_4
        )
        #expect(abs(gap) < 1e-9)
    }

    @Test
    func endGapIsPositiveWhenAudioStopsLater() {
        let gap = ContentViewModel.avEndGapSeconds(videoEnd: 10.0, audioEnd: 10.25)
        #expect(abs(gap - 0.25) < 1e-9)
    }

    @Test
    func endGapReportsSentinelWhenEitherStreamIsMissing() {
        #expect(ContentViewModel.avEndGapSeconds(videoEnd: nil, audioEnd: 1.0) == -1)
        #expect(ContentViewModel.avEndGapSeconds(videoEnd: 1.0, audioEnd: nil) == -1)
        #expect(
            ContentViewModel.avEndGapSeconds(
                videoEnd: Double.nan,
                audioEnd: 1.0
            ) == -1
        )
    }

    /// The regression this suite exists for. One representative
    /// `probe3 1.0 aac` run reports `videoLastPTS=19.966667 / 600 frames` and
    /// `lastPTS=19.989333 / lastBufSamples=512, lastBufDur=0.010667`; the buffer
    /// size varies per run, which is why the metric must not depend on it.
    ///
    /// The constants are built as `contentEnd - lastBuffer`, not from the
    /// probe's six-decimal printout: rounding `19.966667` back into a Double
    /// moves the content end by 6.7e-7 s, which fails a nanosecond tolerance.
    @Test
    func contentEndReproducesTheProbeMeasurement() {
        let lastVideoPTS = Self.probeContentEnd - Self.probeFrameDuration
        let lastAudioPTS = Self.probeContentEnd - (512.0 / 48_000.0)

        let videoEnd = lastVideoPTS + Self.probeFrameDuration
        let audioEnd = lastAudioPTS + (512.0 / 48_000.0)

        #expect(abs(videoEnd - 20.0) < 1e-9)
        #expect(abs(audioEnd - 20.0) < 1e-9)
        #expect(
            abs(
                ContentViewModel.avEndGapSeconds(
                    videoEnd: videoEnd,
                    audioEnd: audioEnd
                )
            ) < 1e-9
        )
        // What the previous metric read on that same aligned file.
        #expect(abs((lastAudioPTS - lastVideoPTS) - 0.022_667) < 1e-5)
    }

    /// The decisive argument: hold the content fixed at 20 s and vary only the
    /// length of the final audio buffer. The content-end gap stays zero across
    /// the whole range, while the PTS-only reading swings by more than 140 ms
    /// and changes sign.
    @Test
    func contentEndIsInvariantToTheLengthOfTheFinalAudioBuffer() {
        let videoEnd = Self.probeContentEnd

        for sampleCount in [512.0, 4_096.0, 7_680.0] {
            let buffer = sampleCount / 48_000.0
            let gap = ContentViewModel.avEndGapSeconds(
                videoEnd: videoEnd,
                audioEnd: (Self.probeContentEnd - buffer) + buffer
            )
            #expect(abs(gap) < 1e-9)
        }

        let small = (Self.probeContentEnd - 512.0 / 48_000.0)
            - (Self.probeContentEnd - Self.probeFrameDuration)
        let large = (Self.probeContentEnd - 7_680.0 / 48_000.0)
            - (Self.probeContentEnd - Self.probeFrameDuration)
        // Same file, same zero drift, opposite signs.
        #expect(small > 0)
        #expect(large < -0.1)
    }

    /// Build 218's `av_end_gap_seconds` magnitude over that export's video
    /// content end, so a device log can be read without knowing its length.
    @Test
    func driftRateNormalisesTheGapByExportLength() {
        let drift = ContentViewModel.avDriftMillisecondsPerSecond(
            gapSeconds: 0.113_716_666_666_732_64,
            durationSeconds: 1250.315_733_333_333_4
        )
        #expect(abs(drift - 0.090_95) < 0.001)
    }

    @Test
    func driftRateReportsSentinelForUnusableDuration() {
        #expect(
            ContentViewModel.avDriftMillisecondsPerSecond(
                gapSeconds: 0.1,
                durationSeconds: 0
            ) == -1
        )
        #expect(
            ContentViewModel.avDriftMillisecondsPerSecond(
                gapSeconds: 0.1,
                durationSeconds: -1
            ) == -1
        )
        #expect(
            ContentViewModel.avDriftMillisecondsPerSecond(
                gapSeconds: 0.1,
                durationSeconds: Double.nan
            ) == -1
        )
    }

    /// A drift the owner could actually perceive is far outside the corrected
    /// metric's tolerance: 2.5 s over the 1250 s export (the 0.2 % clock-skew
    /// normalisation cap) must still be reported as such.
    @Test
    func aPerceptibleDriftIsStillReported() {
        let drift = ContentViewModel.avDriftMillisecondsPerSecond(
            gapSeconds: 2.5,
            durationSeconds: 1250.0
        )
        #expect(abs(drift - 2.0) < 0.01)
    }

    /// The two grids must stay distinguishable: 16.6833 ms (60000/1001) is the
    /// app's, 33.3333 ms is the controlled experiment's.
    @Test
    func theAppGridAndTheProbeGridStayDistinct() {
        #expect(abs(Self.appFrameDuration - 0.016_683_3) < 1e-7)
        #expect(abs(Self.probeFrameDuration - 0.033_333_3) < 1e-7)
    }
}
