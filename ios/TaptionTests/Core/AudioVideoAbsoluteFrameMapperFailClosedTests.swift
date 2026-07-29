import AVFoundation
import XCTest
@testable import Taption

/// A-1 fail-closed contract: with no resolvable source frame rate there is no
/// frame grid, so nothing may be projected onto a substituted 30 fps grid.
///
/// `SourceDurationQuantization` (AudioWaveformExtractor.swift) already documents
/// and enforces this for the extracted duration, but the mapper that consumes
/// the very same `FrameTimeQuantizer.seconds(from:)` readings substituted 30 fps
/// in two places (`init` and `resolvedFrameRate`). The two halves of one waveform
/// load therefore disagreed: the duration stayed at the exact source seconds
/// while the peak grid and every VAD edge were re-landed on a fabricated 30 fps
/// grid — a rate the source never declared.
///
/// Every assertion here is observable behaviour (durations, peak arrays, speech
/// edges), so the suite is a defect witness against the pre-fix code, not just a
/// pin on the new implementation.
final class AudioVideoAbsoluteFrameMapperFailClosedTests: XCTestCase {
    private static let rawDuration: TimeInterval = 180.017
    private static let pointsPerSecond = 96

    // MARK: - Fixtures

    /// Audio-only asset: `loadTracks(withMediaType: .video)` is empty, which is
    /// exactly the branch that used to `return 30`.
    private func makeAudioOnlyAsset() throws -> (AVAsset, AVAssetTrack) {
        let composition = AVMutableComposition()
        let track = try XCTUnwrap(
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        track.insertEmptyTimeRange(
            CMTimeRange(
                start: .zero,
                duration: CMTime(value: 180_017, timescale: 1_000)
            )
        )
        let snapshot = try XCTUnwrap(composition.copy() as? AVComposition)
        let snapshotTrack = try XCTUnwrap(
            snapshot.tracks(withMediaType: .audio).first
        )
        return (snapshot, snapshotTrack)
    }

    private func peaks(forDuration duration: TimeInterval) -> [Float] {
        let count = AudioWaveformExtractor.waveformPointCount(
            duration: duration,
            pointsPerSecond: Self.pointsPerSecond
        )
        return (0..<count).map { Float(($0 % 97) + 1) / 97 }
    }

    private var thirtyFPSGridDuration: TimeInterval {
        FrameClockSync.time(
            for: FrameClockSync.frameCount(duration: Self.rawDuration, fps: 30),
            fps: 30
        )
    }

    // MARK: - Resolved through the asset (no hint, no video track)

    func testAudioOnlySourceWithoutAnFPSHintDoesNotAdoptAThirtyFPSGrid() async throws {
        let (asset, track) = try makeAudioOnlyAsset()
        let mapper = await AudioVideoAbsoluteFrameMapper.resolve(
            for: asset,
            audioTrack: track,
            durationHint: Self.rawDuration,
            framesPerSecondHint: nil
        )

        let sourcePeaks = peaks(forDuration: Self.rawDuration)
        let normalized = mapper.normalizing(
            WaveformPeakResult(waveform: sourcePeaks, duration: Self.rawDuration),
            pointsPerSecond: Self.pointsPerSecond
        )

        XCTAssertEqual(
            normalized.duration,
            Self.rawDuration,
            accuracy: 1e-9,
            "the exact source seconds must survive an unresolved rate"
        )
        XCTAssertNotEqual(
            normalized.duration,
            thirtyFPSGridDuration,
            accuracy: 1e-9,
            "the forbidden behaviour: silently landing on the 30 fps grid"
        )
        XCTAssertEqual(
            normalized.waveform.count,
            sourcePeaks.count,
            "the peak grid must not be resized by a substituted rate"
        )
        XCTAssertEqual(
            normalized.waveform,
            sourcePeaks,
            "the tail must not be zero-padded by a substituted rate"
        )
    }

    func testAudioOnlySourceWithoutAnFPSHintLeavesSpeechEdgesUnquantized() async throws {
        let (asset, track) = try makeAudioOnlyAsset()
        let mapper = await AudioVideoAbsoluteFrameMapper.resolve(
            for: asset,
            audioTrack: track,
            durationHint: Self.rawDuration,
            framesPerSecondHint: nil
        )

        // 0.5117 s floors to frame 15 on a 30 fps grid (0.5 s) — an 11.7 ms
        // shift invented out of a rate the source never declared.
        let speechStart: TimeInterval = 0.5117
        let speechEnd: TimeInterval = 12.3456
        let normalized = mapper.normalizing(
            AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: speechStart, end: speechEnd)],
                duration: Self.rawDuration,
                detectorLabel: "test",
                detectorSource: "test"
            )
        )

        XCTAssertEqual(normalized.speechRanges.count, 1)
        XCTAssertEqual(
            normalized.speechRanges.first?.start ?? -1,
            speechStart,
            accuracy: 1e-9,
            "an unresolved rate must not floor the speech edge onto 30 fps"
        )
        XCTAssertEqual(
            normalized.speechRanges.first?.end ?? -1,
            speechEnd,
            accuracy: 1e-9,
            "an unresolved rate must not ceil the speech edge onto 30 fps"
        )
        XCTAssertEqual(
            normalized.duration,
            Self.rawDuration,
            accuracy: 1e-9
        )
    }

    /// Control: an explicit rate still produces the frame-exact projection the
    /// healthy path has always produced. This must pass before and after the fix.
    func testExplicitRateStillQuantizesOntoTheSourceGrid() async throws {
        let (asset, track) = try makeAudioOnlyAsset()
        let fps = 60_000.0 / 1_001.0
        let quantization = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: Self.rawDuration,
            framesPerSecondHint: fps
        )
        let mapper = await AudioVideoAbsoluteFrameMapper.resolve(
            for: asset,
            audioTrack: track,
            durationHint: quantization.duration,
            framesPerSecondHint: fps
        )

        XCTAssertEqual(mapper.framesPerSecond, fps, accuracy: 1e-12)
        XCTAssertEqual(Int(mapper.totalVideoFrames), quantization.frameCount)
        XCTAssertEqual(
            mapper.videoDuration,
            FrameClockSync.time(for: quantization.frameCount, fps: fps),
            accuracy: 1e-9
        )
        XCTAssertEqual(
            mapper.targetTime(forSourceTime: 0.5117, rounding: .floor),
            FrameClockSync.time(
                for: FrameTimeQuantizer.frame(for: 0.5117, fps: fps, mode: .floor),
                fps: fps
            ),
            accuracy: 1e-12
        )
    }

    // MARK: - Direct construction with an unusable rate

    func testInvalidRateFailsClosedInsteadOfSubstitutingThirty() {
        for badRate in [0, -60, Double.nan, Double.infinity] {
            let mapper = AudioVideoAbsoluteFrameMapper(
                sourceStart: 0,
                sourceEnd: Self.rawDuration,
                totalVideoFrames: 5_401,
                framesPerSecond: badRate
            )
            XCTAssertEqual(
                mapper.videoDuration,
                Self.rawDuration,
                accuracy: 1e-9,
                "rate=\(badRate) must keep the exact source seconds"
            )
            XCTAssertNotEqual(
                mapper.videoDuration,
                thirtyFPSGridDuration,
                accuracy: 1e-9,
                "rate=\(badRate) must not land on the 30 fps grid"
            )

            let sourcePeaks = peaks(forDuration: Self.rawDuration)
            let normalized = mapper.normalizing(
                WaveformPeakResult(waveform: sourcePeaks, duration: Self.rawDuration),
                pointsPerSecond: Self.pointsPerSecond
            )
            XCTAssertEqual(normalized.waveform, sourcePeaks, "rate=\(badRate)")
            XCTAssertEqual(
                normalized.duration,
                Self.rawDuration,
                accuracy: 1e-9,
                "rate=\(badRate)"
            )
        }
    }

    /// Round trip: on a resolved grid a frame-aligned instant survives
    /// seconds -> frame -> seconds unchanged, at NTSC rates too, and an
    /// unresolved mapper is the identity on the same instants.
    func testFrameAlignedInstantsRoundTripAtEveryRate() {
        let rates: [Double] = [23.976, 24, 25, 29.97, 30, 50, 59.94, 60]
        for fps in rates {
            let totalFrames = FrameClockSync.frameCount(
                duration: Self.rawDuration,
                fps: fps
            )
            let mapper = AudioVideoAbsoluteFrameMapper(
                sourceStart: 0,
                sourceEnd: FrameClockSync.time(for: totalFrames, fps: fps),
                totalVideoFrames: Int64(totalFrames),
                framesPerSecond: fps
            )
            for frame in [1, 17, 601, totalFrames - 1] {
                let seconds = FrameClockSync.time(for: frame, fps: fps)
                XCTAssertEqual(
                    mapper.targetFrame(forSourceTime: seconds),
                    Int64(frame),
                    "fps=\(fps) frame=\(frame) must round trip"
                )
                XCTAssertEqual(
                    mapper.targetTime(forSourceTime: seconds),
                    seconds,
                    accuracy: 1e-9,
                    "fps=\(fps) frame=\(frame) must round trip"
                )
            }
        }

        let unresolved = AudioVideoAbsoluteFrameMapper(
            sourceStart: 0,
            sourceEnd: Self.rawDuration,
            totalVideoFrames: 5_401,
            framesPerSecond: .nan
        )
        for seconds: TimeInterval in [0.5117, 12.3456, 179.9999] {
            XCTAssertEqual(
                unresolved.targetTime(forSourceTime: seconds),
                seconds,
                accuracy: 1e-12,
                "an unresolved grid must be the identity on source seconds"
            )
        }
    }
}
