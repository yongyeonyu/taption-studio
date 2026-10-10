import AVFoundation
import CryptoKit
import XCTest
@testable import Taption

final class VideoCutBoundaryBackgroundDetectorTests: XCTestCase {
    func testRecoveryRejectsSingleFrameLightingPulseBeforeHardCutFallback() {
        func shot(_ frame: Int, _ layout: [Double], _ bucket: Int) -> VideoCutBoundaryDetectionSample {
            var histogram = Array(repeating: 0.0, count: 8)
            histogram[bucket] = 1
            return .init(frame: frame, luma: layout.reduce(0, +) / Double(layout.count),
                edge: 0.1, lumaHistogram: histogram, spatialSignature: layout)
        }
        let normal = [0.1, 0.3, 0.2, 0.4]
        let bright = normal.map { $0 + 0.4 }
        let flash = [shot(98, normal, 2), shot(99, normal, 2), shot(100, bright, 5),
                     shot(101, normal, 2), shot(102, normal, 2)]
        for seed in [100, 101] {
            let result = VideoCutBoundaryVerificationPolicy.verify(
                provisionalFrame: seed, samples: flash, sourceFPS: 60_000.0 / 1_001,
                totalFrames: 200, recoverySeedFrame: seed
            )
            XCTAssertEqual(result.status, .rejected)
            XCTAssertEqual(result.rejectionReason, .transientIlluminationVeto)
        }
        // Independent contrasts: a sustained edit and a one-frame different
        // spatial shot must not be rejected as an illumination pulse.
        for changed in [[0.8, 0.1, 0.7, 0.2], bright] {
            let sustained = [shot(98, normal, 2), shot(99, normal, 2), shot(100, changed, 5),
                             shot(101, changed, 5), shot(102, changed, 5)]
            XCTAssertEqual(VideoCutBoundaryVerificationPolicy.verify(
                provisionalFrame: 100, samples: sustained, sourceFPS: 30, totalFrames: 200
            ).status, .confirmed)
        }
        let inserted = [shot(98, normal, 2), shot(99, normal, 2), shot(100, [0.8, 0.1, 0.7, 0.2], 5),
                        shot(101, normal, 2), shot(102, normal, 2)]
        XCTAssertNotEqual(VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 100, samples: inserted, sourceFPS: 30, totalFrames: 200
        ).rejectionReason, .transientIlluminationVeto)
    }

    func testTemporalVerificationFindsEqualHistogramSpatialCutButRejectsFlashAndMotion() {
        func spatial(_ frame: Int, _ amount: Double, edge: Double = 0.1) -> VideoCutBoundaryDetectionSample {
            VideoCutBoundaryDetectionSample(
                frame: frame, luma: 0.5, edge: edge,
                lumaHistogram: [0.5, 0, 0, 0, 0, 0, 0, 0.5],
                spatialSignature: [amount, 1 - amount, amount, 1 - amount]
            )
        }
        let cut = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 100,
            samples: [spatial(98, 0.1), spatial(99, 0.1), spatial(100, 0.9), spatial(101, 0.9), spatial(102, 0.9)],
            sourceFPS: 59.94, totalFrames: 200
        )
        XCTAssertEqual(cut.status, .confirmed)
        XCTAssertEqual(cut.frame, 100)
        let flash = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 100,
            samples: [spatial(98, 0.1), spatial(99, 0.1), spatial(100, 0.9), spatial(101, 0.1), spatial(102, 0.1)],
            sourceFPS: 59.94, totalFrames: 200
        )
        XCTAssertEqual(flash.status, .rejected)
        let motion = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 100,
            samples: (98...102).map { spatial($0, Double($0 - 98) * 0.2) },
            sourceFPS: 59.94, totalFrames: 200
        )
        XCTAssertEqual(motion.status, .rejected)
        let settledShake = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 100,
            samples: [spatial(98, 0.1), spatial(99, 0.1),
                      spatial(100, 0.9, edge: 0.5), spatial(101, 0.9, edge: 0.5),
                      spatial(102, 0.9, edge: 0.5)],
            sourceFPS: 59.94, totalFrames: 200
        )
        XCTAssertEqual(settledShake.status, .rejected)
        XCTAssertEqual(settledShake.rejectionReason, .cameraMotionVeto)
    }

    func testOverlappingRecoveryWindowsReuseExactFramesAndPublishEachCutOnce() async throws {
        actor ResolvedFrames {
            var frames: [Int] = []
            func append(_ frame: Int) { frames.append(frame) }
        }
        let resolved = ResolvedFrames()
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(
                forResource: "taption_test_sample_subtitled", withExtension: "mp4"
            )
        )
        let result = await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
            in: AVURLAsset(url: url), fps: 30, totalFrames: 236,
            duration: 236.0 / 30.0, precisionStep: 0,
            recoverySeedFrames: [89, 90, 91, 179, 180, 181],
            onResolvedBoundary: { frame, _ in await resolved.append(frame) }
        )
        XCTAssertEqual(result.frames, [90, 180])
        let publishedFrames = await resolved.frames
        XCTAssertEqual(publishedFrames, [90, 180])
        XCTAssertEqual(result.confirmedFrames, [90, 180])
    }

    func testBundledRedGreenBlueFixturePreciseFallbackFindsBothExactCuts() async throws {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(
                forResource: "taption_test_sample_subtitled",
                withExtension: "mp4"
            )
        )
        let digest = SHA256.hash(data: try Data(contentsOf: url))
            .map { String(format: "%02x", $0) }
            .joined()
        XCTAssertEqual(
            digest,
            "996eca8bce8a764902502d25d31aa336698f584c0df902b02f6193fc87df75d2"
        )
        let result = await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
            in: AVURLAsset(url: url),
            fps: 30,
            totalFrames: 236,
            duration: 236.0 / 30.0,
            precisionStep: 0,
            recoverySeedFrames: [90, 180]
        )

        XCTAssertGreaterThanOrEqual(result.verificationSampleCount, 4)
        XCTAssertEqual(result.frames, [90, 180])
        XCTAssertEqual(result.verificationResults.map(\.frame), [90, 180])
        XCTAssertEqual(result.verificationResults.map(\.rejectionReason), [nil, nil])
        XCTAssertEqual(result.verificationResults.map(\.status), [.confirmed, .confirmed])
    }

    func testBundledRedGreenBlueFixtureLowPrecisionRecoveryPreservesExactCutFrames() async throws {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(
                forResource: "taption_test_sample_subtitled",
                withExtension: "mp4"
            )
        )
        let result = await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
            in: AVURLAsset(url: url),
            fps: 30,
            totalFrames: 236,
            duration: 236.0 / 30.0,
            precisionStep: -10,
            recoverySeedFrames: [90, 180]
        )

        XCTAssertEqual(result.frames, [90, 180])
        XCTAssertEqual(result.verificationResults.map(\.frame), [90, 180])
        XCTAssertEqual(result.verificationResults.map(\.status), [.confirmed, .confirmed])
    }

    func testPolicyDetectsAbruptLumaHistogramAndEdgeCut() {
        let samples = [
            sample(frame: 0, luma: 0.12, edge: 0.08, bucket: 1),
            sample(frame: 30, luma: 0.13, edge: 0.08, bucket: 1),
            sample(frame: 60, luma: 0.84, edge: 0.32, bucket: 6),
            sample(frame: 90, luma: 0.85, edge: 0.31, bucket: 6),
            sample(frame: 120, luma: 0.86, edge: 0.30, bucket: 6)
        ]

        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: 150,
            minimumDistanceFrames: 12
        )

        XCTAssertEqual(frames, [60])
    }

    func testSpatialSignatureCatchesCutWhenHistogramAndLumaMatch() {
        // Two shots with IDENTICAL histogram, mean luma, and edge, but spatially
        // rearranged (left-bright↔right-bright) — the dashboard→face case that
        // histogram/luma-only detection missed. The spatial frame difference must
        // still surface the cut.
        func shot(frame: Int, leftBright: Bool) -> VideoCutBoundaryDetectionSample {
            let side = VideoCutBoundaryDetectionSample.spatialSignatureSide
            var grid = [Double](repeating: 0, count: side * side)
            for y in 0..<side {
                for x in 0..<side {
                    let bright = x < side / 2 ? leftBright : !leftBright
                    grid[y * side + x] = bright ? 0.8 : 0.2
                }
            }
            // Same balanced histogram (half dark, half bright) for both shots.
            var histogram = [Double](repeating: 0, count: 8)
            histogram[1] = 0.5
            histogram[6] = 0.5
            return VideoCutBoundaryDetectionSample(
                frame: frame, luma: 0.5, edge: 0.1, lumaHistogram: histogram, spatialSignature: grid
            )
        }
        let samples = [
            shot(frame: 0, leftBright: true),
            shot(frame: 30, leftBright: true),
            shot(frame: 60, leftBright: false),
            shot(frame: 90, leftBright: false),
            shot(frame: 120, leftBright: false)
        ]
        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: 150,
            minimumDistanceFrames: 12
        )
        XCTAssertEqual(frames, [60])
    }

    func testMeanAbsoluteDifferenceHandlesEmptyAndMatched() {
        XCTAssertEqual(VideoCutBoundaryDetectionPolicy.meanAbsoluteDifference([], []), 0)
        XCTAssertEqual(VideoCutBoundaryDetectionPolicy.meanAbsoluteDifference([0.2, 0.8], []), 0)
        XCTAssertEqual(
            VideoCutBoundaryDetectionPolicy.meanAbsoluteDifference([0.2, 0.8], [0.8, 0.2]),
            0.6,
            accuracy: 0.0001
        )
    }

    func testPolicyIgnoresGradualLumaRamp() {
        let samples = [
            sample(frame: 0, luma: 0.10, edge: 0.08, bucket: 1),
            sample(frame: 30, luma: 0.16, edge: 0.09, bucket: 1),
            sample(frame: 60, luma: 0.22, edge: 0.10, bucket: 2),
            sample(frame: 90, luma: 0.28, edge: 0.11, bucket: 2),
            sample(frame: 120, luma: 0.34, edge: 0.12, bucket: 3)
        ]

        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: 150,
            minimumDistanceFrames: 12
        )

        XCTAssertEqual(frames, [])
    }

    func testPolicyKeepsStrongestCandidateWithinMinimumDistance() {
        let samples = [
            sample(frame: 0, luma: 0.12, edge: 0.08, bucket: 1),
            sample(frame: 30, luma: 0.84, edge: 0.28, bucket: 6),
            sample(frame: 36, luma: 0.10, edge: 0.10, bucket: 1),
            sample(frame: 90, luma: 0.11, edge: 0.11, bucket: 1)
        ]

        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: 120,
            minimumDistanceFrames: 12
        )

        XCTAssertEqual(frames.count, 1)
        XCTAssertTrue([30, 36].contains(frames[0]))
    }

    func testPlusTenPrecisionKeepsTunedVisualAcceptanceThreshold() {
        XCTAssertEqual(
            VideoCutBoundaryBackgroundDetector.detectionSensitivityScale(precisionStep: 0),
            1.0,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            VideoCutBoundaryBackgroundDetector.detectionSensitivityScale(precisionStep: 10),
            1.0,
            accuracy: 0.000_001
        )

        let weakCut = transitionSamples(
            histogramDelta: 0.05035,
            lumaDelta: 0.01250,
            edgeDelta: 0.00311,
            spatialDelta: 0.03889
        )
        let motion = transitionSamples(
            histogramDelta: 0.07465,
            lumaDelta: 0.01682,
            edgeDelta: 0.00948,
            spatialDelta: 0.01710
        )
        XCTAssertEqual(
            VideoCutBoundaryDetectionPolicy.detectedFrames(
                from: weakCut,
                totalFrames: 3,
                minimumDistanceFrames: 1,
                sensitivityScale: 1.0
            ),
            []
        )
        XCTAssertEqual(
            VideoCutBoundaryDetectionPolicy.detectedFrames(
                from: motion,
                totalFrames: 3,
                minimumDistanceFrames: 1,
                sensitivityScale: 1.0
            ),
            []
        )
    }

    func testVerificationPolicyConfirmsHardCutAtFirstPostCutFrame() {
        let samples = [
            sample(frame: 118, luma: 0.12, edge: 0.06, bucket: 1),
            sample(frame: 119, luma: 0.13, edge: 0.06, bucket: 1),
            sample(frame: 120, luma: 0.84, edge: 0.24, bucket: 6),
            sample(frame: 121, luma: 0.85, edge: 0.24, bucket: 6),
            sample(frame: 122, luma: 0.85, edge: 0.24, bucket: 6)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 59.94,
            totalFrames: 600
        )

        XCTAssertEqual(result.status, .confirmed)
        XCTAssertNil(result.rejectionReason)
        XCTAssertEqual(result.frame, 120)
        XCTAssertEqual(
            result.timelineSeconds,
            FrameTimeQuantizer.time(for: 120, fps: 59.94),
            accuracy: 0.000_001
        )
    }

    func testVerificationPolicyRejectsGradualFade() {
        let samples = [
            sample(frame: 118, luma: 0.12, edge: 0.06, bucket: 1),
            sample(frame: 119, luma: 0.24, edge: 0.07, bucket: 2),
            sample(frame: 120, luma: 0.36, edge: 0.08, bucket: 3),
            sample(frame: 121, luma: 0.48, edge: 0.09, bucket: 4),
            sample(frame: 122, luma: 0.60, edge: 0.10, bucket: 5)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300,
            recoverySeedFrame: 120
        )

        XCTAssertEqual(result.status, .rejected)
        XCTAssertEqual(result.rejectionReason, .fadeVeto)
        XCTAssertEqual(result.frame, 120)
    }

    func testVerificationPolicyConfirmsCrossSceneDissolveAtMidpoint() {
        // Same monotonic luma ramp as the fade-veto case, but the spatial
        // layout morphs from left-bright to right-bright across the ramp —
        // a cross-scene dissolve, not a lighting fade. The cut must be
        // confirmed at the ramp's luma midpoint instead of vetoed.
        let samples = [
            dissolveSample(frame: 118, alpha: 0.00, luma: 0.12, bucket: 1),
            dissolveSample(frame: 119, alpha: 0.25, luma: 0.24, bucket: 2),
            dissolveSample(frame: 120, alpha: 0.50, luma: 0.36, bucket: 3),
            dissolveSample(frame: 121, alpha: 0.75, luma: 0.48, bucket: 4),
            dissolveSample(frame: 122, alpha: 1.00, luma: 0.60, bucket: 5)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300,
            recoverySeedFrame: 120
        )

        XCTAssertEqual(result.status, .confirmed)
        XCTAssertNil(result.rejectionReason)
        XCTAssertEqual(result.frame, 120)
    }

    func testVerificationPolicyStillVetoesLightingFadeWithStaticLayout() {
        // Identical luma ramp with spatial signatures PRESENT but static
        // (exposure/lighting change only) — the fade veto must hold.
        let samples = [
            dissolveSample(frame: 118, alpha: 0, luma: 0.12, bucket: 1),
            dissolveSample(frame: 119, alpha: 0, luma: 0.24, bucket: 2),
            dissolveSample(frame: 120, alpha: 0, luma: 0.36, bucket: 3),
            dissolveSample(frame: 121, alpha: 0, luma: 0.48, bucket: 4),
            dissolveSample(frame: 122, alpha: 0, luma: 0.60, bucket: 5)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300,
            recoverySeedFrame: 120
        )

        XCTAssertEqual(result.status, .rejected)
        XCTAssertEqual(result.rejectionReason, .fadeVeto)
    }

    func testVerificationPolicyRejectsCameraMotionWithoutSceneChange() {
        let samples = [
            sample(frame: 118, luma: 0.42, edge: 0.06, bucket: 3),
            sample(frame: 119, luma: 0.43, edge: 0.07, bucket: 3),
            sample(frame: 120, luma: 0.44, edge: 0.31, bucket: 3),
            sample(frame: 121, luma: 0.43, edge: 0.29, bucket: 3),
            sample(frame: 122, luma: 0.42, edge: 0.28, bucket: 3)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300,
            recoverySeedFrame: 120
        )

        XCTAssertEqual(result.status, .rejected)
        XCTAssertEqual(result.rejectionReason, .cameraMotionVeto)
    }

    func testVerificationPolicyRejectsSameSceneLowDelta() {
        let samples = [
            sample(frame: 119, luma: 0.42, edge: 0.08, bucket: 3),
            sample(frame: 120, luma: 0.47, edge: 0.09, bucket: 3)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300,
            recoverySeedFrame: 120
        )

        XCTAssertEqual(result.status, .rejected)
        XCTAssertEqual(result.rejectionReason, .sameSceneVeto)
    }

    func testVerificationPolicyAudioConfirmsSameSceneOnSpeechEdge() {
        // Same visual scene (would be sameSceneVeto), but a speech region ends at
        // 4.0s = frame 120 (a pause / real edit cut) — audio rescues the boundary.
        let samples = [
            sample(frame: 119, luma: 0.42, edge: 0.08, bucket: 3),
            sample(frame: 120, luma: 0.47, edge: 0.09, bucket: 3)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300,
            speechRanges: [WaveformSpeechRange(start: 2.0, end: 4.0)]
        )

        XCTAssertEqual(result.status, .audioConfirmed)
        XCTAssertNil(result.rejectionReason)
        XCTAssertEqual(result.frame, 120)
    }

    func testVerificationPolicySameSceneStaysRejectedWithoutNearbySpeechEdge() {
        let samples = [
            sample(frame: 119, luma: 0.42, edge: 0.08, bucket: 3),
            sample(frame: 120, luma: 0.47, edge: 0.09, bucket: 3)
        ]

        // Speech edges far from frame 120 → no rescue, boundary stays vetoed.
        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300,
            speechRanges: [WaveformSpeechRange(start: 0.5, end: 1.0)]
        )

        XCTAssertEqual(result.status, .rejected)
        XCTAssertEqual(result.rejectionReason, .sameSceneVeto)
    }

    func testVerificationPolicyRejectsInsufficientVisualDelta() {
        let samples = [
            sample(frame: 119, luma: 0.42, edge: 0.08, bucket: 3),
            sample(frame: 120, luma: 0.56, edge: 0.12, bucket: 3)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300
        )

        XCTAssertEqual(result.status, .rejected)
        XCTAssertEqual(result.rejectionReason, .insufficientVisualDelta)
    }

    func testVerificationPolicyLeavesUnsampledCandidatePending() {
        let samples = [
            sample(frame: 80, luma: 0.12, edge: 0.06, bucket: 1),
            sample(frame: 84, luma: 0.84, edge: 0.24, bucket: 6)
        ]

        let result = VideoCutBoundaryVerificationPolicy.verify(
            provisionalFrame: 120,
            samples: samples,
            sourceFPS: 30,
            totalFrames: 300
        )

        XCTAssertEqual(result.status, .refinePending)
        XCTAssertNil(result.rejectionReason)
        XCTAssertEqual(result.frame, 120)
        XCTAssertEqual(result.timelineSeconds, 4.0, accuracy: 0.000_001)
    }

    func testDetectionResultSeparatesConfirmedPendingAndRejectedCandidates() {
        let result = VideoCutBoundaryDetectionResult(
            frames: [45],
            sampleCount: 12,
            verificationSampleCount: 9,
            verificationResults: [
                VideoCutBoundaryVerificationResult(
                    frame: 45,
                    provisionalFrame: 45,
                    timelineSeconds: 1.5,
                    status: .confirmed,
                    rejectionReason: nil
                ),
                VideoCutBoundaryVerificationResult(
                    frame: 90,
                    provisionalFrame: 90,
                    timelineSeconds: 3,
                    status: .refinePending,
                    rejectionReason: nil
                ),
                VideoCutBoundaryVerificationResult(
                    frame: 135,
                    provisionalFrame: 135,
                    timelineSeconds: 4.5,
                    status: .rejected,
                    rejectionReason: .sameSceneVeto
                )
            ],
            durationSeconds: 0.25
        )

        XCTAssertEqual(result.confirmedFrames, [45])
        XCTAssertEqual(result.refinePendingFrames, [90])
        XCTAssertEqual(result.rejectedResults.map(\.frame), [135])
        XCTAssertEqual(result.verificationSampleCount, 9)
    }

    func testRefinedCutFrameSnapsToPeakTransitionFrame() {
        // Dense per-frame window: shot A (frames 58-60) then shot B (61-63).
        // The exact cut is at frame 61 where the histogram/luma jump.
        let window = [
            sample(frame: 58, luma: 0.12, edge: 0.08, bucket: 1),
            sample(frame: 59, luma: 0.13, edge: 0.08, bucket: 1),
            sample(frame: 60, luma: 0.12, edge: 0.09, bucket: 1),
            sample(frame: 61, luma: 0.85, edge: 0.31, bucket: 6),
            sample(frame: 62, luma: 0.86, edge: 0.30, bucket: 6),
            sample(frame: 63, luma: 0.85, edge: 0.31, bucket: 6)
        ]
        XCTAssertEqual(VideoCutBoundaryDetectionPolicy.refinedCutFrame(from: window), 61)
    }

    func testRefinedCutFrameUsesFirstChangedFrameAcrossFixtureBoundary() {
        let window = [
            sample(frame: 89, luma: 0.22, edge: 0.08, bucket: 6),
            sample(frame: 90, luma: 0.72, edge: 0.28, bucket: 2),
            sample(frame: 91, luma: 0.72, edge: 0.28, bucket: 2)
        ]

        XCTAssertEqual(VideoCutBoundaryDetectionPolicy.refinedCutFrame(from: window), 90)
    }

    func testNonMaximumSuppressionStaysConservativeAtHigherPrecision() {
        // Default precision keeps ~0.45s spacing; +10 permits deliberate fast
        // cuts but no longer collapses the guard to one 0.1s coarse sample.
        XCTAssertEqual(VideoCutBoundaryBackgroundDetector.nonMaximumSuppressionFrames(fps: 60, precisionStep: 0), 27)
        XCTAssertEqual(VideoCutBoundaryBackgroundDetector.nonMaximumSuppressionFrames(fps: 60, precisionStep: 10), 15)
        // High precision must allow closer cuts than the default.
        XCTAssertLessThan(
            VideoCutBoundaryBackgroundDetector.nonMaximumSuppressionFrames(fps: 60, precisionStep: 10),
            VideoCutBoundaryBackgroundDetector.nonMaximumSuppressionFrames(fps: 60, precisionStep: 0)
        )
    }

    func testRefinedCutFrameReturnsNilForFlatWindow() {
        let window = (58...63).map { frame in
            sample(frame: frame, luma: 0.30, edge: 0.10, bucket: 2)
        }
        XCTAssertNil(VideoCutBoundaryDetectionPolicy.refinedCutFrame(from: window))
    }

    private func sample(
        frame: Int,
        luma: Double,
        edge: Double,
        bucket: Int
    ) -> VideoCutBoundaryDetectionSample {
        var histogram = [Double](repeating: 0, count: 8)
        histogram[bucket] = 1
        return VideoCutBoundaryDetectionSample(
            frame: frame,
            luma: luma,
            edge: edge,
            lumaHistogram: histogram
        )
    }

    /// A sample mid-dissolve: spatial layout blends left-bright → right-bright
    /// by `alpha` (0 = scene A layout, 1 = scene B layout).
    private func dissolveSample(
        frame: Int,
        alpha: Double,
        luma: Double,
        bucket: Int
    ) -> VideoCutBoundaryDetectionSample {
        let side = VideoCutBoundaryDetectionSample.spatialSignatureSide
        var grid = [Double](repeating: 0, count: side * side)
        for y in 0..<side {
            for x in 0..<side {
                let sceneA = x < side / 2 ? 0.8 : 0.2
                let sceneB = x < side / 2 ? 0.2 : 0.8
                grid[y * side + x] = sceneA * (1 - alpha) + sceneB * alpha
            }
        }
        var histogram = [Double](repeating: 0, count: 8)
        histogram[bucket] = 1
        return VideoCutBoundaryDetectionSample(
            frame: frame,
            luma: luma,
            edge: 0.1,
            lumaHistogram: histogram,
            spatialSignature: grid
        )
    }


    private func transitionSamples(
        histogramDelta: Double,
        lumaDelta: Double,
        edgeDelta: Double,
        spatialDelta: Double
    ) -> [VideoCutBoundaryDetectionSample] {
        var beforeHistogram = [Double](repeating: 0, count: 8)
        beforeHistogram[0] = 1
        var afterHistogram = beforeHistogram
        afterHistogram[0] -= histogramDelta
        afterHistogram[1] += histogramDelta
        let side = VideoCutBoundaryDetectionSample.spatialSignatureSide
        return [
            VideoCutBoundaryDetectionSample(
                frame: 0,
                luma: 0.5,
                edge: 0.1,
                lumaHistogram: beforeHistogram,
                spatialSignature: [Double](repeating: 0.5, count: side * side)
            ),
            VideoCutBoundaryDetectionSample(
                frame: 1,
                luma: 0.5 + lumaDelta,
                edge: 0.1 + edgeDelta,
                lumaHistogram: afterHistogram,
                spatialSignature: [Double](repeating: 0.5 + spatialDelta, count: side * side)
            )
        ]
    }
}
