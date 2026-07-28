import AVFoundation
import XCTest
@testable import Taption

/// Contract 13/14 (owner directive A-1): the waveform's length is the video's
/// length, on the same integer frame grid the timeline uses for `totalFrames`.
///
/// Before the fix the extractor took `FrameTimeQuantizer.seconds(from:)` — a
/// validated `CMTimeGetSeconds`, NOT a quantizer — as its canonical duration, so
/// the peak grid described a real-valued second count while the timeline
/// described an integer frame count.
final class WaveformSourceDurationQuantizationTests: XCTestCase {
    private static let rates: [Double] = [23.976, 24, 25, 29.97, 30, 50, 59.94, 60]

    // MARK: - Frame-grid landing

    func testSnappedDurationLandsOnAnExactFrameBoundaryAtEveryRate() {
        // Deliberately non-boundary source lengths, including the owner's
        // reported 30 fps / 180.017 s case.
        let rawDurations: [TimeInterval] = [180.017, 1.0 / 3.0, 59.9994, 1_800.4271, 0.5117]

        for fps in Self.rates {
            for rawDuration in rawDurations {
                let resolution = SourceDurationQuantization.frameAlignedDuration(
                    rawDuration: rawDuration,
                    framesPerSecondHint: fps
                )
                XCTAssertTrue(
                    resolution.isFrameAligned,
                    "fps=\(fps) raw=\(rawDuration) must quantize"
                )
                XCTAssertEqual(
                    FrameClockSync.frameCount(
                        duration: resolution.duration,
                        fps: fps
                    ),
                    resolution.frameCount,
                    "fps=\(fps) raw=\(rawDuration) round trip"
                )
                XCTAssertEqual(
                    resolution.duration,
                    FrameClockSync.time(for: resolution.frameCount, fps: fps),
                    accuracy: 1e-12,
                    "fps=\(fps) raw=\(rawDuration) exact grid value"
                )
                // Nearest rounding: never further than half a frame from source.
                let halfFrame = FrameTimeQuantizer.time(for: 1, fps: fps) / 2
                XCTAssertLessThanOrEqual(
                    abs(resolution.deltaSeconds),
                    halfFrame + 1e-9,
                    "fps=\(fps) raw=\(rawDuration) stays within half a frame"
                )
            }
        }
    }

    func testAlreadyFrameAlignedDurationIsIdempotent() {
        for fps in Self.rates {
            for frameCount in [1, 2, 750, 5_401, 108_000] {
                let boundary = FrameClockSync.time(for: frameCount, fps: fps)
                let resolution = SourceDurationQuantization.frameAlignedDuration(
                    rawDuration: boundary,
                    framesPerSecondHint: fps
                )
                XCTAssertEqual(resolution.frameCount, frameCount, "fps=\(fps)")
                XCTAssertEqual(
                    resolution.duration,
                    boundary,
                    accuracy: 1e-12,
                    "fps=\(fps) frames=\(frameCount) must not move"
                )
                XCTAssertEqual(resolution.deltaSeconds, 0, accuracy: 1e-12)
            }
        }
    }

    func testOwnerReportedThirtyFPSDriftCaseSnapsToTheFinalFrame() {
        let rawDuration: TimeInterval = 180.017
        let resolution = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: 30
        )
        // 180.017 s x 30 = 5400.51 frames — 0.51 of a frame past 5400, so the
        // unquantized waveform end could never land on a frame boundary.
        XCTAssertEqual(resolution.frameCount, 5_401)
        XCTAssertEqual(resolution.duration, 5_401.0 / 30.0, accuracy: 1e-12)
        let driftFrames = abs(rawDuration - resolution.duration) * 30
        XCTAssertEqual(driftFrames, 0.49, accuracy: 0.01)
        XCTAssertEqual(
            FrameClockSync.frameCount(duration: resolution.duration, fps: 30),
            5_401
        )
    }

    // MARK: - No default-rate substitution

    func testMissingOrInvalidFPSHintFailsClosedToTheExactRawDuration() {
        let rawDuration: TimeInterval = 180.017
        let hints: [Double?] = [nil, 0, -30, Double.nan, Double.infinity]
        for hint in hints {
            let resolution = SourceDurationQuantization.frameAlignedDuration(
                rawDuration: rawDuration,
                framesPerSecondHint: hint
            )
            XCTAssertFalse(
                resolution.isFrameAligned,
                "hint=\(String(describing: hint)) must fail closed"
            )
            XCTAssertEqual(
                resolution.duration,
                rawDuration,
                accuracy: 1e-12,
                "hint=\(String(describing: hint)) must preserve the exact source seconds"
            )
            // The forbidden behaviour: silently quantizing on a 30 fps default.
            XCTAssertNotEqual(
                resolution.duration,
                FrameClockSync.time(
                    for: FrameClockSync.frameCount(duration: rawDuration, fps: 30),
                    fps: 30
                ),
                accuracy: 1e-9
            )
        }
    }

    func testSixtyFPSSourceDoesNotAdoptTheThirtyFPSGrid() {
        let rawDuration: TimeInterval = 180.017
        let sixty = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: 60
        )
        let thirty = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: 30
        )
        XCTAssertEqual(sixty.frameCount, 10_801)
        XCTAssertEqual(thirty.frameCount, 5_401)
        XCTAssertNotEqual(sixty.duration, thirty.duration, accuracy: 1e-9)
        // The finer grid is strictly closer to the true source length.
        XCTAssertLessThan(abs(sixty.deltaSeconds), abs(thirty.deltaSeconds))
    }

    func testNTSCRateUsesTheExactRationalGridNotTheDecimalApproximation() {
        let rawDuration: TimeInterval = 180.017
        let resolution = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: 29.97
        )
        XCTAssertEqual(FrameTimeQuantizer.rateSignature(fps: 29.97), "30000/1001")
        // 180.017 s x 30000/1001 = 5395.11 frames -> nearest 5395.
        XCTAssertEqual(resolution.frameCount, 5_395)
        XCTAssertEqual(
            resolution.duration,
            5_395.0 * 1_001.0 / 30_000.0,
            accuracy: 1e-12
        )
        // The decimal 29.97 grid would land ~0.18 ms away — the exact rational
        // rate is what keeps a long timeline from drifting.
        XCTAssertNotEqual(
            resolution.duration,
            5_395.0 / 29.97,
            accuracy: 1e-9
        )
    }

    func testMixedSourceTimelineQuantizesOnTheMaximumFPSGrid() {
        // Owner rule: a mixed-source timeline uses the maximum source FPS.
        let rawDuration: TimeInterval = 180.017
        let sourceRates: [Double] = [23.976, 30, 59.94]
        let timelineFPS = sourceRates.max() ?? 0
        let resolution = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: timelineFPS
        )
        XCTAssertTrue(resolution.isFrameAligned)
        XCTAssertEqual(
            FrameClockSync.frameCount(duration: resolution.duration, fps: timelineFPS),
            resolution.frameCount
        )
        for slowerRate in sourceRates where slowerRate < timelineFPS {
            let slower = SourceDurationQuantization.frameAlignedDuration(
                rawDuration: rawDuration,
                framesPerSecondHint: slowerRate
            )
            XCTAssertLessThanOrEqual(
                abs(resolution.deltaSeconds),
                abs(slower.deltaSeconds) + 1e-12,
                "max-fps grid must not be coarser than \(slowerRate)"
            )
        }
    }

    func testZeroDurationStaysZeroAndIsNotReportedAsAligned() {
        for fps in Self.rates {
            let resolution = SourceDurationQuantization.frameAlignedDuration(
                rawDuration: 0,
                framesPerSecondHint: fps
            )
            XCTAssertFalse(resolution.isFrameAligned, "fps=\(fps)")
            XCTAssertEqual(resolution.duration, 0)
        }
        let nonFinite = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: .nan,
            framesPerSecondHint: 30
        )
        XCTAssertFalse(nonFinite.isFrameAligned)
        XCTAssertEqual(nonFinite.duration, 0)
    }

    // MARK: - Peak grid identity (no truncate / zero-pad on normalize)

    func testSnappedGridMakesTheAbsoluteFrameMapperNormalizeAnIdentity() {
        let pointsPerSecond = 96
        for fps in Self.rates {
            for rawDuration: TimeInterval in [180.017, 59.9994, 612.3337] {
                let resolution = SourceDurationQuantization.frameAlignedDuration(
                    rawDuration: rawDuration,
                    framesPerSecondHint: fps
                )
                let pointCount = AudioWaveformExtractor.waveformPointCount(
                    duration: resolution.duration,
                    pointsPerSecond: pointsPerSecond
                )
                let peaks = (0..<pointCount).map { index in
                    Float((index % 97) + 1) / 97
                }
                let mapper = AudioVideoAbsoluteFrameMapper(
                    sourceStart: 0,
                    sourceEnd: resolution.duration,
                    totalVideoFrames: Int64(resolution.frameCount),
                    framesPerSecond: fps
                )
                let normalized = mapper.normalizing(
                    WaveformPeakResult(
                        waveform: peaks,
                        duration: resolution.duration
                    ),
                    pointsPerSecond: pointsPerSecond
                )
                XCTAssertEqual(
                    normalized.waveform.count,
                    peaks.count,
                    "fps=\(fps) raw=\(rawDuration) must not resize the peak grid"
                )
                XCTAssertEqual(
                    normalized.waveform,
                    peaks,
                    "fps=\(fps) raw=\(rawDuration) must not truncate or zero-pad"
                )
                XCTAssertEqual(
                    normalized.duration,
                    resolution.duration,
                    accuracy: 1e-12,
                    "fps=\(fps) raw=\(rawDuration) duration must survive normalize"
                )
            }
        }
    }

    func testUnsnappedGridStillNeededTrailingRepairBeforeTheFix() {
        // Regression witness for the defect: with the raw duration the decoded
        // grid and the mapper's frame-exact grid disagree, so normalize had to
        // pad the tail — i.e. the last waveform points were synthetic.
        let pointsPerSecond = 96
        let rawDuration: TimeInterval = 180.017
        let fps: Double = 30
        let resolution = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: fps
        )
        let rawPointCount = AudioWaveformExtractor.waveformPointCount(
            duration: rawDuration,
            pointsPerSecond: pointsPerSecond
        )
        let snappedPointCount = AudioWaveformExtractor.waveformPointCount(
            duration: resolution.duration,
            pointsPerSecond: pointsPerSecond
        )
        XCTAssertNotEqual(rawPointCount, snappedPointCount)

        let mapper = AudioVideoAbsoluteFrameMapper(
            sourceStart: 0,
            sourceEnd: resolution.duration,
            totalVideoFrames: Int64(resolution.frameCount),
            framesPerSecond: fps
        )
        let repaired = mapper.normalizing(
            WaveformPeakResult(
                waveform: Array(repeating: Float(0.5), count: rawPointCount),
                duration: rawDuration
            ),
            pointsPerSecond: pointsPerSecond
        )
        XCTAssertEqual(repaired.waveform.count, snappedPointCount)
        XCTAssertEqual(repaired.waveform.last, 0)
    }

    // MARK: - waveform_length_delta_frames

    func testWaveformLengthDeltaFramesIsZeroForAFrameAlignedDescriptor() {
        let pointsPerSecond: Double = 96
        for fps in Self.rates {
            let resolution = SourceDurationQuantization.frameAlignedDuration(
                rawDuration: 180.017,
                framesPerSecondHint: fps
            )
            let peakCount = AudioWaveformExtractor.waveformPointCount(
                duration: resolution.duration,
                pointsPerSecond: Int(pointsPerSecond)
            )
            let diagnostics = WaveformTimelineCoverageDiagnostics.evaluate(
                peaks: Array(repeating: Float(0.4), count: peakCount),
                descriptorDuration: resolution.duration,
                sourcePointsPerSecond: Double(peakCount) / resolution.duration,
                totalFrames: resolution.frameCount,
                fps: fps,
                speechRanges: []
            )
            XCTAssertEqual(
                diagnostics.waveformLengthDeltaFrames,
                0,
                "fps=\(fps) waveform length must equal the timeline length"
            )
            XCTAssertEqual(
                diagnostics.endpointDeltaFrames,
                0,
                "fps=\(fps) peak coverage must end on the final frame"
            )
            XCTAssertTrue(diagnostics.isWaveformCoverageExact, "fps=\(fps)")
        }
    }

    func testWaveformLengthDeltaFramesReportsAMisalignedDescriptor() {
        let fps: Double = 30
        let totalFrames = 5_401
        let oneFrameLong = FrameClockSync.time(for: totalFrames + 1, fps: fps)
        let diagnostics = WaveformTimelineCoverageDiagnostics.evaluate(
            peaks: Array(repeating: Float(0.4), count: 128),
            descriptorDuration: oneFrameLong,
            sourcePointsPerSecond: 128 / oneFrameLong,
            totalFrames: totalFrames,
            fps: fps,
            speechRanges: []
        )
        XCTAssertEqual(diagnostics.waveformLengthDeltaFrames, 1)
    }

    // MARK: - Extractor wiring

    func testWaveformExtractorReturnsAFrameAlignedDurationForTheFixtureSource() async throws {
        let bundle = Bundle(for: Self.self)
        let fixture = try XCTUnwrap(
            bundle.url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov",
                subdirectory: "Fixtures/WaveformFrameAlignment"
            ) ?? bundle.url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov"
            ),
            "Missing generated waveform frame fixture"
        )
        let fps = 60_000.0 / 1_001.0
        let asset = AVURLAsset(
            url: fixture,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )
        let rawDuration = FrameTimeQuantizer.seconds(
            from: try await asset.load(.duration)
        )
        let expectedFrameCount = FrameClockSync.frameCount(
            duration: rawDuration,
            fps: fps
        )
        let waveform = await AudioWaveformExtractor.load(
            from: asset,
            framesPerSecondHint: fps,
            extractionPolicyOverride: .init(pointsPerSecond: 96, frameStride: 1)
        )
        XCTAssertEqual(
            waveform.duration,
            FrameClockSync.time(for: expectedFrameCount, fps: fps),
            accuracy: 1e-9
        )
        XCTAssertEqual(
            FrameClockSync.frameCount(duration: waveform.duration, fps: fps),
            expectedFrameCount
        )
        XCTAssertEqual(
            waveform.waveform.count,
            AudioWaveformExtractor.waveformPointCount(
                duration: waveform.duration,
                pointsPerSecond: 96
            )
        )
    }

    // MARK: - Project bundle compatibility

    /// The snap changes the extracted duration (and, by at most a couple of
    /// points, the peak grid). A project bundle written by an earlier build
    /// carries the OLD unquantized duration, so this proves the restore path
    /// cannot start failing closed — which would re-decode a 30-minute source
    /// on every reopen. Identity is file path/size/mtime plus payload hash;
    /// duration is recorded but never compared.
    func testProjectBundleSavedWithTheOldUnquantizedDurationStillRestores() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-quantization-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }
        let projectURL = directory.appendingPathComponent("Sample.fcpxml")

        let fps: Double = 30
        let rawDuration: TimeInterval = 180.017
        let snapped = SourceDurationQuantization.frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: fps
        )
        XCTAssertNotEqual(snapped.duration, rawDuration, accuracy: 1e-9)

        // Legacy write: unquantized duration and the unquantized peak grid.
        let legacyPeakCount = AudioWaveformExtractor.waveformPointCount(
            duration: rawDuration,
            pointsPerSecond: 96
        )
        let legacyPeaks = (0..<legacyPeakCount).map { Float(($0 % 89) + 1) / 89 }
        let fingerprint = "timeline_pts_v2|file|/tmp/quantization.mov|4242|1600000000"
        XCTAssertTrue(
            AISSProjectWaveformPeakAssetStore.save(
                peaks: legacyPeaks,
                duration: rawDuration,
                canonicalMediaFingerprint: fingerprint,
                projectURL: projectURL
            )
        )

        // Current-build restore: same identity, no re-extraction.
        let outcome = AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            expectedFingerprint: fingerprint
        )
        guard case .restored(let restored) = outcome else {
            return XCTFail("legacy bundle must still restore, got \(outcome)")
        }
        XCTAssertEqual(restored.waveform.count, legacyPeaks.count)
        XCTAssertEqual(restored.duration, rawDuration, accuracy: 1e-6)

        // And the presented descriptor is rebuilt from the frame-exact timeline
        // duration, so the restored legacy payload still reports zero length
        // delta against the timeline.
        let cache = WaveformLowResolutionCache.build(
            peaks: restored.waveform,
            duration: snapped.duration,
            fps: fps,
            sourceID: "quantization.mov",
            maxLevels: 1
        )
        let diagnostics = WaveformTimelineCoverageDiagnostics.evaluate(
            peaks: restored.waveform,
            descriptorDuration: cache.descriptor.duration,
            sourcePointsPerSecond: cache.descriptor.sourcePointsPerSecond,
            totalFrames: snapped.frameCount,
            fps: fps,
            speechRanges: []
        )
        XCTAssertEqual(diagnostics.waveformLengthDeltaFrames, 0)
        XCTAssertEqual(diagnostics.endpointDeltaFrames, 0)
    }

    func testSpeechRegionLoadRequestsCarryTheSourceFPSHint() {
        let fileRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/fps-hint.mov"),
            sourceID: "fps-hint.mov",
            durationHint: 180,
            fps: 59.94
        )
        XCTAssertEqual(fileRequest.fps, 59.94)

        let defaultedRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/fps-hint.mov"),
            sourceID: "fps-hint.mov"
        )
        // Fail-closed default: absent, never a substituted 30.
        XCTAssertNil(defaultedRequest.fps)
    }
}
