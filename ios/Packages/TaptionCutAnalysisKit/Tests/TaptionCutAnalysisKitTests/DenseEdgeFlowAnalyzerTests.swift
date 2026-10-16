import CoreVideo
import XCTest
@_spi(Tuning) @testable import TaptionCutAnalysisKit

final class DenseEdgeFlowAnalyzerTests: XCTestCase {
    func testBackgroundSafePreferenceConfiguresVisionForCPUExecution() throws {
        let cancellationToken = CutAnalysisCancellationToken()
        XCTAssertFalse(cancellationToken.prefersBackgroundSafeCompute)
        cancellationToken.setPrefersBackgroundSafeCompute(true)
        XCTAssertTrue(cancellationToken.prefersBackgroundSafeCompute)

        let request = DenseEdgeFlowAnalyzer.makeRequest(
            targetedCVPixelBuffer: try frame(seed: 5, analysisShiftX: 0),
            backgroundSafe: cancellationToken.prefersBackgroundSafeCompute
        )
        XCTAssertTrue(request.usesCPUOnly)
        XCTAssertTrue(request.preferBackgroundProcessing)
    }

    func testBackgroundTransitionRetriesTheWholeFlowOperationOnce() throws {
        enum ReadFailure: Error { case missingResult }
        let cancellationToken = CutAnalysisCancellationToken()
        var routes: [Bool] = []

        let result: Int = try DenseEdgeFlowAnalyzer.performWithBackgroundSafeRetry(
            cancellationToken: cancellationToken
        ) { backgroundSafe in
            routes.append(backgroundSafe)
            if !backgroundSafe {
                cancellationToken.setPrefersBackgroundSafeCompute(true)
                throw ReadFailure.missingResult
            }
            return 42
        }

        XCTAssertEqual(result, 42)
        XCTAssertEqual(routes, [false, true])
    }

    func testBackgroundCPUThrottleTargetsSixtyPercentDutyCycleOnlyWhenPreferred() throws {
        var wallSeconds = 0.0
        var processCPUSeconds = 0.0
        var sleeps: [TimeInterval] = []
        let cancellationToken = CutAnalysisCancellationToken()
        try cancellationToken.paceBackgroundCPU(
            after: nil,
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds },
            sleep: {
                sleeps.append($0)
                wallSeconds += $0
            }
        )
        XCTAssertTrue(sleeps.isEmpty)

        cancellationToken.setPrefersBackgroundSafeCompute(true)
        let started = cancellationToken.backgroundCPUUsageSnapshot(
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds }
        )
        wallSeconds = 0.6
        processCPUSeconds = 0.6
        try cancellationToken.paceBackgroundCPU(
            after: started,
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds },
            sleep: {
                sleeps.append($0)
                wallSeconds += $0
            }
        )
        XCTAssertEqual(sleeps.reduce(0, +), 0.4, accuracy: 0.000_001)
        XCTAssertTrue(sleeps.allSatisfy { $0 <= 0.05 })
    }

    func testBackgroundCPUThrottleIncludesParallelProcessWorkDuringVision() throws {
        var wallSeconds = 0.0
        var processCPUSeconds = 0.0
        var sleptSeconds = 0.0
        let cancellationToken = CutAnalysisCancellationToken()
        cancellationToken.setPrefersBackgroundSafeCompute(true)
        let started = cancellationToken.backgroundCPUUsageSnapshot(
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds }
        )
        wallSeconds = 0.5
        processCPUSeconds = 0.9
        try cancellationToken.paceBackgroundCPU(
            after: started,
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds },
            sleep: {
                sleptSeconds += $0
                wallSeconds += $0
            }
        )

        XCTAssertEqual(sleptSeconds, 1.0, accuracy: 0.000_001)
    }

    func testBackgroundCPUThrottleRechecksParallelWorkWhileSleeping() throws {
        var wallSeconds = 0.0
        var processCPUSeconds = 0.0
        var sleptSeconds = 0.0
        let cancellationToken = CutAnalysisCancellationToken()
        cancellationToken.setPrefersBackgroundSafeCompute(true)
        let started = cancellationToken.backgroundCPUUsageSnapshot(
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds }
        )
        wallSeconds = 0.5
        processCPUSeconds = 0.9
        try cancellationToken.paceBackgroundCPU(
            after: started,
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds },
            sleep: {
                sleptSeconds += $0
                wallSeconds += $0
                processCPUSeconds += $0 * 0.5
            }
        )

        XCTAssertEqual(sleptSeconds, 6.0, accuracy: 0.000_001)
    }

    func testBackgroundCPUThrottleBoundsSustainedParallelLoad() throws {
        var wallSeconds = 0.0
        var processCPUSeconds = 0.0
        var sleptSeconds = 0.0
        let cancellationToken = CutAnalysisCancellationToken()
        cancellationToken.setPrefersBackgroundSafeCompute(true)
        let started = cancellationToken.backgroundCPUUsageSnapshot(
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds }
        )
        wallSeconds = 0.5
        processCPUSeconds = 0.9
        XCTAssertThrowsError(
            try cancellationToken.paceBackgroundCPU(
                after: started,
                wallClock: { wallSeconds },
                processCPUClock: { processCPUSeconds },
                sleep: {
                    sleptSeconds += $0
                    wallSeconds += $0
                    processCPUSeconds += $0 * 0.8
                }
            )
        ) { error in
            XCTAssertEqual(error as? CutAnalysisError, .backgroundCPUOvercommitted)
        }

        XCTAssertEqual(sleptSeconds, 10.0, accuracy: 0.000_001)
    }

    func testBackgroundCPUThrottleFailsSafeWhenProcessCPUIsUnavailable() throws {
        var wallSeconds = 0.0
        var sleptSeconds = 0.0
        let cancellationToken = CutAnalysisCancellationToken()
        cancellationToken.setPrefersBackgroundSafeCompute(true)
        let started = cancellationToken.backgroundCPUUsageSnapshot(
            wallClock: { wallSeconds },
            processCPUClock: { .nan }
        )
        wallSeconds = 0.6
        try cancellationToken.paceBackgroundCPU(
            after: started,
            wallClock: { wallSeconds },
            processCPUClock: { .nan },
            sleep: {
                sleptSeconds += $0
                wallSeconds += $0
            }
        )

        XCTAssertEqual(sleptSeconds, 0.4, accuracy: 0.000_001)
    }

    func testBackgroundCPUThrottleStopsWhenAppReturnsToForeground() throws {
        var wallSeconds = 0.0
        var processCPUSeconds = 0.0
        var sleepCount = 0
        let cancellationToken = CutAnalysisCancellationToken()
        cancellationToken.setPrefersBackgroundSafeCompute(true)
        let started = cancellationToken.backgroundCPUUsageSnapshot(
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds }
        )
        wallSeconds = 0.6
        processCPUSeconds = 0.6
        try cancellationToken.paceBackgroundCPU(
            after: started,
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds },
            sleep: { _ in
                sleepCount += 1
                cancellationToken.setPrefersBackgroundSafeCompute(false)
            }
        )

        XCTAssertEqual(sleepCount, 1)
    }

    func testBackgroundCPUThrottleStopsWhenCancelled() throws {
        var wallSeconds = 0.0
        var processCPUSeconds = 0.0
        var sleepCount = 0
        let cancellationToken = CutAnalysisCancellationToken()
        cancellationToken.setPrefersBackgroundSafeCompute(true)
        let started = cancellationToken.backgroundCPUUsageSnapshot(
            wallClock: { wallSeconds },
            processCPUClock: { processCPUSeconds }
        )
        wallSeconds = 0.6
        processCPUSeconds = 0.6
        XCTAssertThrowsError(
            try cancellationToken.paceBackgroundCPU(
                after: started,
                wallClock: { wallSeconds },
                processCPUClock: { processCPUSeconds },
                sleep: { _ in
                    sleepCount += 1
                    cancellationToken.cancel()
                }
            )
        ) { error in
            XCTAssertEqual(error as? CutAnalysisError, .cancelled)
        }
        XCTAssertEqual(sleepCount, 1)
    }

    func testCancellationStopsBeforeAnotherVisionRequest() throws {
        let cancellationToken = CutAnalysisCancellationToken()
        let analyzer = try DenseEdgeFlowAnalyzer(
            cancellationToken: cancellationToken
        )
        _ = try analyzer.append(
            pixelBuffer: frame(seed: 7, analysisShiftX: 0)
        )
        cancellationToken.cancel()

        XCTAssertThrowsError(
            try analyzer.append(
                pixelBuffer: frame(seed: 11, analysisShiftX: 0)
            )
        ) { error in
            XCTAssertEqual(error as? CutAnalysisError, .cancelled)
        }
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 0)
    }

    func testContinuousLargeTranslationIsRejected() throws {
        let evidence = try analyze(
            frames: [
                frame(seed: 11, analysisShiftX: 0),
                frame(seed: 11, analysisShiftX: 6),
                frame(seed: 11, analysisShiftX: 12),
                frame(seed: 11, analysisShiftX: 18),
            ]
        )

        let last = try XCTUnwrap(evidence.last)
        XCTAssertFalse(last.isBoundary, description(last))
        XCTAssertLessThan(last.globalVectorDelta, DenseEdgeFlowAnalyzer.globalVectorDeltaThreshold)
        XCTAssertLessThan(last.edgeWarpFailure, DenseEdgeFlowAnalyzer.topologyFailureThreshold)
    }

    func testOnePixelGlobalTrajectoryJumpIsAccepted() throws {
        let evidence = try analyze(
            frames: [
                frame(seed: 17, analysisShiftX: 0),
                frame(seed: 17, analysisShiftX: 0),
                frame(seed: 17, analysisShiftX: 0),
                frame(seed: 17, analysisShiftX: 1),
            ]
        )

        let jump = try XCTUnwrap(evidence.last)
        XCTAssertTrue(jump.isBoundary, description(jump))
        XCTAssertGreaterThanOrEqual(
            jump.globalVectorDelta,
            DenseEdgeFlowAnalyzer.globalVectorDeltaThreshold
        )
        XCTAssertGreaterThanOrEqual(
            jump.flowTemporalInnovationSupport,
            DenseEdgeFlowAnalyzer.temporalSupportThreshold
        )
    }

    func testDifferentTopologyHardCutIsAccepted() throws {
        let evidence = try analyze(
            frames: [
                frame(seed: 23, analysisShiftX: 0),
                frame(seed: 23, analysisShiftX: 0),
                frame(seed: 71, analysisShiftX: 0),
            ]
        )

        let cut = try XCTUnwrap(evidence.last)
        XCTAssertTrue(cut.isBoundary, description(cut))
        XCTAssertGreaterThanOrEqual(
            cut.edgeWarpFailure,
            DenseEdgeFlowAnalyzer.topologyFailureThreshold
        )
        XCTAssertGreaterThanOrEqual(
            cut.badTileFraction,
            DenseEdgeFlowAnalyzer.topologyTileThreshold
        )
    }

    func testLocalizedChangeIsRejected() throws {
        let evidence = try analyze(
            frames: [
                frame(seed: 31, analysisShiftX: 0),
                frame(seed: 31, analysisShiftX: 0),
                frame(seed: 31, analysisShiftX: 0, localPatchSeed: 97),
            ]
        )

        let localChange = try XCTUnwrap(evidence.last)
        XCTAssertFalse(localChange.isBoundary, description(localChange))
        XCTAssertLessThan(localChange.badTileFraction, DenseEdgeFlowAnalyzer.topologyTileThreshold)
        XCTAssertLessThan(
            localChange.flowTemporalInnovationSupport,
            DenseEdgeFlowAnalyzer.temporalSupportThreshold
        )
    }

    func testCompactAbruptRegionalChangeIsAccepted() throws {
        let compactRegion = LocalPatch(
            seed: 109,
            analysisX: 120,
            analysisY: 60,
            analysisWidth: 60,
            analysisHeight: 60
        )
        let evidence = try analyze(
            frames: [
                frame(seed: 37, analysisShiftX: 0),
                frame(seed: 37, analysisShiftX: 0),
                frame(seed: 37, analysisShiftX: 0, localPatch: compactRegion),
            ]
        )

        let abrupt = try XCTUnwrap(evidence.last)
        XCTAssertTrue(abrupt.isBoundary, description(abrupt))
        XCTAssertGreaterThanOrEqual(
            abrupt.regionalEdgeWarpFailure,
            DenseEdgeFlowAnalyzer.regionalTopologyFailureThreshold
        )
        XCTAssertGreaterThanOrEqual(
            abrupt.regionalFlowTemporalInnovationSupport,
            DenseEdgeFlowAnalyzer.regionalTemporalSupportThreshold
        )
        XCTAssertGreaterThanOrEqual(
            abrupt.regionalEdgeSupport,
            DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport
        )
        XCTAssertGreaterThanOrEqual(
            abrupt.regionalCoverage,
            DenseEdgeFlowAnalyzer.minimumRegionalCoverage
        )
    }

    func testSmoothLocalMotionIsRejectedByRegionalEvidence() throws {
        func movingPatch(at x: Int) -> LocalPatch {
            LocalPatch(
                seed: 127,
                analysisX: x,
                analysisY: 60,
                analysisWidth: 60,
                analysisHeight: 60
            )
        }
        let evidence = try analyze(
            frames: [
                frame(seed: 41, analysisShiftX: 0, localPatch: movingPatch(at: 96)),
                frame(seed: 41, analysisShiftX: 0, localPatch: movingPatch(at: 100)),
                frame(seed: 41, analysisShiftX: 0, localPatch: movingPatch(at: 104)),
                frame(seed: 41, analysisShiftX: 0, localPatch: movingPatch(at: 108)),
            ]
        )

        let smoothMotion = try XCTUnwrap(evidence.last)
        XCTAssertFalse(smoothMotion.isBoundary, description(smoothMotion))
        XCTAssertTrue(
            smoothMotion.regionalEdgeWarpFailure
                < DenseEdgeFlowAnalyzer.regionalTopologyFailureThreshold
                || smoothMotion.regionalFlowTemporalInnovationSupport
                    < DenseEdgeFlowAnalyzer.regionalTemporalSupportThreshold
                || smoothMotion.regionalCoverage
                    < DenseEdgeFlowAnalyzer.minimumRegionalCoverage,
            description(smoothMotion)
        )
    }

    func testExposureGainDoesNotCreateEdgeTurnoverBoundary() throws {
        let evidence = try analyze(
            frames: [
                frame(seed: 47, analysisShiftX: 0, exposureGain: 1),
                frame(seed: 47, analysisShiftX: 0, exposureGain: 1.12),
                frame(seed: 47, analysisShiftX: 0, exposureGain: 1.24),
            ]
        )

        let exposure = try XCTUnwrap(evidence.last)
        XCTAssertFalse(exposure.isBoundary, description(exposure))
        XCTAssertLessThan(exposure.edgeBirth, 0.10, description(exposure))
        XCTAssertLessThan(exposure.edgeDeath, 0.10, description(exposure))
        XCTAssertLessThan(exposure.edgeTurnoverCoverage, 0.10, description(exposure))
    }

    func testContinuousPanDoesNotCreateEdgeTurnoverBoundary() throws {
        let evidence = try analyze(
            frames: [
                frame(seed: 53, analysisShiftX: 0),
                frame(seed: 53, analysisShiftX: 5),
                frame(seed: 53, analysisShiftX: 10),
                frame(seed: 53, analysisShiftX: 15),
            ]
        )

        let pan = try XCTUnwrap(evidence.last)
        XCTAssertFalse(pan.isBoundary, description(pan))
        XCTAssertLessThan(pan.edgeBirth, 0.10, description(pan))
        XCTAssertLessThan(pan.edgeDeath, 0.10, description(pan))
        XCTAssertLessThan(pan.edgeTurnoverCoverage, 0.10, description(pan))
    }

    func testFalseHintSkipsVisionAndReturnsZeroTransition() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 59, analysisShiftX: 0),
                requiresOpticalFlow: false
            )
        )
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 0)

        let skipped = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 59, analysisShiftX: 4),
                requiresOpticalFlow: false
            )
        )
        XCTAssertEqual(skipped, .zero)
        XCTAssertFalse(skipped.wasEvaluated)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 0)
    }

    func testTrueHintMatchesCompatibilityPairEvidence() throws {
        let first = try frame(seed: 61, analysisShiftX: 0)
        let second = try frame(seed: 131, analysisShiftX: 0)
        let compatibilityAnalyzer = try DenseEdgeFlowAnalyzer()
        let hintedAnalyzer = try DenseEdgeFlowAnalyzer()

        XCTAssertNil(try compatibilityAnalyzer.append(pixelBuffer: first))
        let compatibility = try XCTUnwrap(
            compatibilityAnalyzer.append(pixelBuffer: second)
        )
        XCTAssertNil(
            try hintedAnalyzer.append(
                pixelBuffer: first,
                requiresOpticalFlow: false
            )
        )
        let hinted = try XCTUnwrap(
            hintedAnalyzer.append(
                pixelBuffer: second,
                requiresOpticalFlow: true
            )
        )

        XCTAssertEqual(hinted, compatibility)
        XCTAssertTrue(hinted.wasEvaluated)
        XCTAssertTrue(hinted.isBoundary, description(hinted))
        XCTAssertEqual(compatibilityAnalyzer.opticalFlowRequestCountForTesting, 1)
        XCTAssertEqual(hintedAnalyzer.opticalFlowRequestCountForTesting, 1)
    }

    func testSkippedPairIsNotRetroactivelyEvaluatedAsTemporalHistory() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 67, analysisShiftX: 0),
                requiresOpticalFlow: true
            )
        )
        _ = try analyzer.append(
            pixelBuffer: frame(seed: 67, analysisShiftX: 0),
            requiresOpticalFlow: true
        )
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 1)

        let skipped = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 67, analysisShiftX: 6),
                requiresOpticalFlow: false
            )
        )
        XCTAssertEqual(skipped, .zero)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 1)

        let resumed = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 67, analysisShiftX: 12),
                requiresOpticalFlow: true
            )
        )
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 2)
        XCTAssertTrue(resumed.wasEvaluated)
        XCTAssertFalse(resumed.isBoundary, description(resumed))
        XCTAssertLessThan(
            resumed.globalVectorDelta,
            DenseEdgeFlowAnalyzer.globalVectorDeltaThreshold
        )
        XCTAssertLessThan(
            resumed.flowTemporalInnovationSupport,
            DenseEdgeFlowAnalyzer.temporalSupportThreshold
        )
        XCTAssertEqual(resumed.flowTemporalInnovationSupport, 0)
        XCTAssertEqual(resumed.globalVectorDelta, 0)
    }

    func testProductionSparseNominationBuildsHiddenPriorAndForcesOnePostPair() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        // Positional cadence nominations are sealed v1.3.4 behaviour.
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10)),
            options: .legacyV134
        )
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 67, analysisShiftX: 0),
                nominator: nominator
            )
        )
        let skipped = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 67, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertFalse(skipped.wasEvaluated)
        XCTAssertFalse(skipped.wasIndependentlyNominated)
        XCTAssertEqual(skipped.nominationMinimumLevel, -9)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 0)

        let nominated = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 173, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(nominated.wasEvaluated)
        XCTAssertTrue(nominated.wasIndependentlyNominated)
        XCTAssertEqual(nominated.nominationMinimumLevel, -10)
        XCTAssertTrue(nominated.hasPriorContextTopology)
        XCTAssertGreaterThanOrEqual(
            nominated.priorContextSpatialTileCoverage,
            Float(CutBoundaryDetector.minimumTrajectorySpatialCoverage)
        )
        XCTAssertGreaterThanOrEqual(
            nominated.flowSpatialTileCoverage,
            Float(CutBoundaryDetector.minimumTrajectorySpatialCoverage)
        )
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 2)

        let forcedPost = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 173, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(forcedPost.wasEvaluated)
        XCTAssertFalse(forcedPost.wasIndependentlyNominated)
        XCTAssertEqual(forcedPost.nominationMinimumLevel, -9)
        XCTAssertEqual(forcedPost.trajectoryContextMinimumLevel, -10)
        XCTAssertGreaterThanOrEqual(
            forcedPost.flowSpatialTileCoverage,
            Float(CutBoundaryDetector.minimumTrajectorySpatialCoverage)
        )
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 3)

        let following = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 173, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(following.wasEvaluated)
        XCTAssertEqual(following.trajectoryContextMinimumLevel, -10)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 4)
    }

    func testLocalizedNonprovisionalNominationForcesOnlyOnePostPair() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        // Positional cadence nominations are sealed v1.3.4 behaviour.
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10)),
            options: .legacyV134
        )
        let localized = LocalPatch(
            seed: 109,
            analysisX: 0,
            analysisY: 0,
            analysisWidth: 150,
            analysisHeight: 180
        )
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 37, analysisShiftX: 0),
                nominator: nominator
            )
        )
        _ = try analyzer.append(
            pixelBuffer: frame(seed: 37, analysisShiftX: 0),
            nominator: nominator
        )
        let owner = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(
                    seed: 37,
                    analysisShiftX: 0,
                    localPatch: localized
                ),
                nominator: nominator
            )
        )
        XCTAssertTrue(owner.wasIndependentlyNominated)
        let forcedPost = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(
                    seed: 37,
                    analysisShiftX: 0,
                    localPatch: localized
                ),
                nominator: nominator
            )
        )
        XCTAssertTrue(forcedPost.wasEvaluated)
        XCTAssertFalse(forcedPost.wasIndependentlyNominated)
        XCTAssertEqual(forcedPost.trajectoryContextMinimumLevel, 11)
        let following = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(
                    seed: 37,
                    analysisShiftX: 0,
                    localPatch: localized
                ),
                nominator: nominator
            )
        )
        XCTAssertFalse(following.wasEvaluated)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 3)
    }

    func testNominatedPairWithEvaluatedPreStillForcesItsPost() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 67, analysisShiftX: 0),
                nominator: nominator
            )
        )
        _ = try analyzer.append(
            pixelBuffer: frame(seed: 173, analysisShiftX: 0),
            nominator: nominator
        )
        _ = try analyzer.append(
            pixelBuffer: frame(seed: 173, analysisShiftX: 0),
            nominator: nominator
        )
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 2)

        let nominated = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 71, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(nominated.wasEvaluated)
        XCTAssertEqual(nominated.priorContextSpatialTileCoverage, 0)
        XCTAssertFalse(nominated.hasPriorContextTopology)

        let forcedPost = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 71, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(forcedPost.wasEvaluated)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 4)

        let following = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 71, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(following.wasEvaluated)
        XCTAssertEqual(following.trajectoryContextMinimumLevel, -10)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 5)
    }

    func testForcedPostThatIsIndependentlyNominatedForcesAnotherPost() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 67, analysisShiftX: 0),
                nominator: nominator
            )
        )
        _ = try analyzer.append(
            pixelBuffer: frame(seed: 173, analysisShiftX: 0),
            nominator: nominator
        )
        let forcedAndNominated = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 71, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(forcedAndNominated.wasEvaluated)

        let chainedPost = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 71, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(chainedPost.wasEvaluated)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 3)

        let following = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 71, analysisShiftX: 0),
                nominator: nominator
            )
        )
        XCTAssertTrue(following.wasEvaluated)
        XCTAssertEqual(following.trajectoryContextMinimumLevel, -10)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 4)
    }

    func testOwnerContextMaterializesPeriodNineThirdEventAndItsPost() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 0),
                nominator: nominator
            )
        )
        _ = try analyzer.append(
            pixelBuffer: frame(seed: 17, analysisShiftX: 0),
            nominator: nominator
        )
        let owner = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
        )
        XCTAssertTrue(owner.wasIndependentlyNominated)
        XCTAssertEqual(owner.trajectoryContextMinimumLevel, -10)

        var context: [DenseEdgeFlowEvidence] = []
        for _ in 1 ... 19 {
            context.append(
                try XCTUnwrap(
                    analyzer.append(
                        pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                        nominator: nominator
                    )
                )
            )
        }
        for offset in [8, 17] {
            XCTAssertTrue(context[offset].wasEvaluated)
            XCTAssertFalse(context[offset].wasIndependentlyNominated)
            XCTAssertEqual(context[offset].trajectoryContextMinimumLevel, -10)
        }
        XCTAssertTrue(context[18].wasEvaluated)
        XCTAssertFalse(context[18].wasIndependentlyNominated)
        XCTAssertEqual(context[18].trajectoryContextMinimumLevel, 11)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 21)

        let afterOwnerWindow = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
        )
        XCTAssertFalse(afterOwnerWindow.wasEvaluated)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 21)
    }

    func testEOFShiftsIncompleteOwnerWindowBackwardAndKeepsTerminalPostOnly() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 0),
                nominator: nominator
            )
        )
        for _ in 1 ... 20 {
            let skipped = try XCTUnwrap(
                analyzer.append(
                    pixelBuffer: frame(seed: 17, analysisShiftX: 0),
                    nominator: nominator
                )
            )
            XCTAssertFalse(skipped.wasEvaluated)
        }
        let owner = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
        )
        XCTAssertTrue(owner.wasIndependentlyNominated)
        let post = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
        )
        XCTAssertTrue(post.wasEvaluated)
        XCTAssertEqual(post.trajectoryContextMinimumLevel, -10)

        let patches = try analyzer.finalizeTrajectoryContext(
            nominator: nominator
        )
        XCTAssertEqual(patches.count, 20)
        let byOffset = Dictionary(
            uniqueKeysWithValues: patches.map {
                ($0.transitionOffsetFromEnd, $0.evidence)
            }
        )
        for offset in 1 ... 19 {
            let evidence = try XCTUnwrap(byOffset[offset])
            XCTAssertTrue(evidence.wasEvaluated, "offset \(offset)")
            XCTAssertEqual(
                evidence.trajectoryContextMinimumLevel,
                -10,
                "offset \(offset)"
            )
        }
        let terminalPost = try XCTUnwrap(byOffset[0])
        XCTAssertTrue(terminalPost.wasEvaluated)
        XCTAssertFalse(terminalPost.wasIndependentlyNominated)
        XCTAssertEqual(terminalPost.trajectoryContextMinimumLevel, 11)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 21)

        // The decoder uses this same finalize boundary before a missing CFR
        // gap, then reseeds a fresh segment. No owner provenance may leak.
        analyzer.reset()
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
        )
        let freshSegment = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
        )
        XCTAssertFalse(freshSegment.wasEvaluated)
        XCTAssertEqual(freshSegment.trajectoryContextMinimumLevel, 11)
    }

    func testConfirmedOwnerImmediatelyMaterializesPastCadenceWindow() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        var position = 0
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: position),
                nominator: nominator
            )
        )
        var evidence: [DenseEdgeFlowEvidence] = []
        for transition in 0 ... 40 {
            if transition == 20 { position += 6 }
            let current = try XCTUnwrap(
                analyzer.append(
                    pixelBuffer: frame(seed: 17, analysisShiftX: position),
                    nominator: nominator
                )
            )
            evidence.append(current)
            for patch in analyzer.drainTrajectoryContextPatches() {
                let patchedTransition = transition
                    - patch.transitionOffsetFromEnd
                if evidence.indices.contains(patchedTransition) {
                    evidence[patchedTransition] = patch.evidence
                }
            }
            if transition == 21 {
                XCTAssertFalse(evidence[2].wasIndependentlyNominated)
                XCTAssertFalse(evidence[11].wasIndependentlyNominated)
                XCTAssertTrue(evidence[2].wasEvaluated)
                XCTAssertTrue(evidence[11].wasEvaluated)
                XCTAssertEqual(evidence[2].trajectoryContextMinimumLevel, -10)
                XCTAssertEqual(evidence[11].trajectoryContextMinimumLevel, -10)
            }
        }
        XCTAssertTrue(evidence[20].wasIndependentlyNominated)
        XCTAssertTrue(evidence[2 ... 39].allSatisfy(\.wasEvaluated))
    }

    func testProvisionalOwnerVisionWorkNeverDecreasesAcrossLevels() throws {
        var requestCounts: [Int] = []
        for level in CutAnalysisLevel.allCases {
            let analyzer = try DenseEdgeFlowAnalyzer()
            let nominator = CutFlowCandidateNominator(level: level)
            XCTAssertNil(
                try analyzer.append(
                    pixelBuffer: frame(seed: 17, analysisShiftX: 0),
                    nominator: nominator
                )
            )
            for _ in 1 ... 20 {
                _ = try analyzer.append(
                    pixelBuffer: frame(seed: 17, analysisShiftX: 0),
                    nominator: nominator
                )
                _ = analyzer.drainTrajectoryContextPatches()
            }
            _ = try analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
            _ = analyzer.drainTrajectoryContextPatches()
            _ = try analyzer.append(
                pixelBuffer: frame(seed: 17, analysisShiftX: 6),
                nominator: nominator
            )
            _ = analyzer.drainTrajectoryContextPatches()
            _ = try analyzer.finalizeTrajectoryContext(nominator: nominator)
            requestCounts.append(analyzer.opticalFlowRequestCountForTesting)
        }

        for index in 1 ..< requestCounts.count {
            XCTAssertGreaterThanOrEqual(
                requestCounts[index],
                requestCounts[index - 1],
                "levels \(index - 11) -> \(index - 10): \(requestCounts)"
            )
        }
    }

    func testOrderStatisticSelectionMatchesSortWithDuplicateHeavySamples() {
        let count = DenseEdgeFlowAnalyzer.analysisWidth * DenseEdgeFlowAnalyzer.analysisHeight
        var generator = SystemRandomNumberGenerator()
        let inputs: [[Float]] = [
            Array(repeating: 0, count: count),
            (0 ..< count).map { $0.isMultiple(of: 10) ? Float($0 % 97) * 0.01 : 0 },
            (0 ..< count).map { Float($0 % 4) },
            (0 ..< 4_096).map { _ in Float.random(in: -3 ... 3, using: &generator) },
            [2, 1],
            [5],
        ]
        for input in inputs {
            let sorted = input.sorted()
            for rank in Set([0, input.count / 2, input.count - 1]) {
                var buffer = input
                let selected = DenseEdgeFlowAnalyzer.selectOrderStatistic(&buffer, rank: rank)
                XCTAssertEqual(selected, sorted[rank])
                XCTAssertTrue(buffer[..<rank].allSatisfy { $0 <= selected })
                XCTAssertEqual(buffer.sorted(), sorted)
            }
        }
    }

    func testPlusTenNominatorRunsVisionForEveryAdjacentPair() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 10))
        )
        for shift in 0 ..< 5 {
            _ = try analyzer.append(
                pixelBuffer: frame(seed: 69, analysisShiftX: shift),
                nominator: nominator
            )
        }

        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 4)
    }

    func testStableSceneVisionWorkIncreasesStrictlyAcrossAllTwentyOneLevels() throws {
        let stableFrame = try frame(seed: 69, analysisShiftX: 0)
        var requestCounts: [Int] = []
        var shippingRequestCounts: [Int] = []
        for level in CutAnalysisLevel.allCases {
            // Strictly increasing stable-scene work came from v1.3.4 cadence
            // nominations; v1.4.0 shares cost between equal-evidence levels.
            let analyzer = try DenseEdgeFlowAnalyzer()
            let nominator = CutFlowCandidateNominator(level: level, options: .legacyV134)
            let shippingAnalyzer = try DenseEdgeFlowAnalyzer()
            let shippingNominator = CutFlowCandidateNominator(level: level)
            for _ in 0 ... 64 {
                _ = try shippingAnalyzer.append(
                    pixelBuffer: stableFrame,
                    nominator: shippingNominator
                )
            }
            shippingRequestCounts.append(shippingAnalyzer.opticalFlowRequestCountForTesting)
            for _ in 0 ... 64 {
                _ = try analyzer.append(
                    pixelBuffer: stableFrame,
                    nominator: nominator
                )
            }
            requestCounts.append(analyzer.opticalFlowRequestCountForTesting)
        }

        XCTAssertEqual(requestCounts.first, 0)
        XCTAssertEqual(requestCounts.last, 64)
        for index in 1 ..< requestCounts.count {
            XCTAssertGreaterThan(
                requestCounts[index],
                requestCounts[index - 1],
                "levels \(index - 11) -> \(index - 10): \(requestCounts)"
            )
        }
        let plusFourIndex = 14
        for index in (plusFourIndex + 1) ..< requestCounts.count {
            XCTAssertGreaterThan(requestCounts[index], requestCounts[index - 1])
        }
        XCTAssertEqual(shippingRequestCounts.first, 0)
        XCTAssertEqual(shippingRequestCounts.last, 64)
        for index in 1 ..< shippingRequestCounts.count {
            XCTAssertGreaterThanOrEqual(
                shippingRequestCounts[index],
                shippingRequestCounts[index - 1],
                "levels \(index - 11) -> \(index - 10): \(shippingRequestCounts)"
            )
        }
    }

    func testMinusTenEdgeNominatorStillVerifiesObviousHardCut() throws {
        let analyzer = try DenseEdgeFlowAnalyzer()
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        XCTAssertNil(
            try analyzer.append(
                pixelBuffer: frame(seed: 71, analysisShiftX: 0),
                nominator: nominator
            )
        )
        let evidence = try XCTUnwrap(
            analyzer.append(
                pixelBuffer: frame(seed: 173, analysisShiftX: 0),
                nominator: nominator
            )
        )

        XCTAssertTrue(evidence.wasEvaluated)
        XCTAssertEqual(analyzer.opticalFlowRequestCountForTesting, 1)
        XCTAssertTrue(evidence.isBoundary, description(evidence))
    }

    func testPreferredRightPortraitMatchesUprightAspectPreservedEvidence() throws {
        let rawPrevious = try frame(seed: 79, analysisShiftX: 0)
        let rawCurrent = try frame(seed: 157, analysisShiftX: 0)
        let uprightPrevious = try rotatedClockwise(rawPrevious)
        let uprightCurrent = try rotatedClockwise(rawCurrent)
        let transformed = try DenseEdgeFlowAnalyzer(orientation: .right)
        let upright = try DenseEdgeFlowAnalyzer(orientation: .up)

        XCTAssertNil(try transformed.append(pixelBuffer: rawPrevious))
        let transformedEvidence = try XCTUnwrap(
            transformed.append(pixelBuffer: rawCurrent)
        )
        XCTAssertNil(try upright.append(pixelBuffer: uprightPrevious))
        let uprightEvidence = try XCTUnwrap(
            upright.append(pixelBuffer: uprightCurrent)
        )

        XCTAssertTrue(transformedEvidence.isBoundary, description(transformedEvidence))
        XCTAssertTrue(uprightEvidence.isBoundary, description(uprightEvidence))
        XCTAssertEqual(
            transformedEvidence.edgeWarpFailure,
            uprightEvidence.edgeWarpFailure,
            accuracy: 0.06
        )
        XCTAssertEqual(
            transformedEvidence.badTileFraction,
            uprightEvidence.badTileFraction,
            accuracy: 0.06
        )
        XCTAssertEqual(
            transformedEvidence.edgeSupport,
            uprightEvidence.edgeSupport,
            accuracy: 0.03
        )
    }

    func testPreferredRightPortraitContinuousTranslationMatchesUprightRejection() throws {
        let rawFrames = try [0, 6, 12, 18].map {
            try frame(seed: 83, analysisShiftX: $0)
        }
        let uprightFrames = try rawFrames.map(rotatedClockwise)
        let transformed = try DenseEdgeFlowAnalyzer(orientation: .right)
        let upright = try DenseEdgeFlowAnalyzer(orientation: .up)
        let transformedEvidence = try rawFrames.compactMap {
            try transformed.append(pixelBuffer: $0)
        }
        let uprightEvidence = try uprightFrames.compactMap {
            try upright.append(pixelBuffer: $0)
        }
        let transformedLast = try XCTUnwrap(transformedEvidence.last)
        let uprightLast = try XCTUnwrap(uprightEvidence.last)

        XCTAssertFalse(transformedLast.isBoundary, description(transformedLast))
        XCTAssertFalse(uprightLast.isBoundary, description(uprightLast))
        XCTAssertEqual(
            transformedLast.edgeWarpFailure,
            uprightLast.edgeWarpFailure,
            accuracy: 0.06
        )
        XCTAssertEqual(
            transformedLast.badTileFraction,
            uprightLast.badTileFraction,
            accuracy: 0.06
        )
    }

    func testDistributedCrossfadeProducesSoftTurnoverAcrossMultiplePairs() throws {
        let crossfade = try analyze(
            frames: (0 ... 8).map { step in
                try frame(
                    seed: 73,
                    analysisShiftX: 0,
                    blendSeed: 149,
                    blendProgress: Float(step) / 8
                )
            }
        ).map(turnover)
        let hardCut = try analyze(
            frames: [
                frame(seed: 73, analysisShiftX: 0),
                frame(seed: 73, analysisShiftX: 0),
                frame(seed: 149, analysisShiftX: 0),
                frame(seed: 149, analysisShiftX: 0),
            ]
        ).map(turnover)
        let exposure = try analyze(
            frames: [
                frame(seed: 73, analysisShiftX: 0, exposureGain: 1),
                frame(seed: 73, analysisShiftX: 0, exposureGain: 1.08),
                frame(seed: 73, analysisShiftX: 0, exposureGain: 1.16),
                frame(seed: 73, analysisShiftX: 0, exposureGain: 1.24),
            ]
        ).map(turnover)
        let pan = try analyze(
            frames: [
                frame(seed: 73, analysisShiftX: 0),
                frame(seed: 73, analysisShiftX: 4),
                frame(seed: 73, analysisShiftX: 8),
                frame(seed: 73, analysisShiftX: 12),
            ]
        ).map(turnover)
        let summary = "crossfade=\(crossfade), hard=\(hardCut), "
            + "exposure=\(exposure), pan=\(pan)"
        let meaningfulFloor: Float = 0.005

        XCTAssertGreaterThanOrEqual(
            crossfade.filter { $0 >= meaningfulFloor }.count,
            5,
            summary
        )
        XCTAssertGreaterThan(
            crossfade.filter { $0 >= meaningfulFloor }.count,
            hardCut.filter { $0 >= meaningfulFloor }.count,
            summary
        )
        XCTAssertGreaterThan(mean(crossfade), mean(exposure) * 2, summary)
        XCTAssertGreaterThan(mean(crossfade), mean(pan) * 2, summary)
        XCTAssertLessThan(concentration(crossfade), concentration(hardCut), summary)
    }

    private func analyze(frames: [CVPixelBuffer]) throws -> [DenseEdgeFlowEvidence] {
        let analyzer = try DenseEdgeFlowAnalyzer()
        return try frames.compactMap { try analyzer.append(pixelBuffer: $0) }
    }

    private func turnover(_ evidence: DenseEdgeFlowEvidence) -> Float {
        (evidence.edgeBirth + evidence.edgeDeath) * 0.5
            * sqrt(evidence.edgeTurnoverCoverage)
    }

    private func mean(_ values: [Float]) -> Float {
        values.reduce(0, +) / Float(max(1, values.count))
    }

    private func concentration(_ values: [Float]) -> Float {
        (values.max() ?? 0) / max(0.000_001, values.reduce(0, +))
    }

    private func description(_ evidence: DenseEdgeFlowEvidence) -> String {
        "warp=\(evidence.edgeWarpFailure), tiles=\(evidence.badTileFraction), "
            + "temporal=\(evidence.flowTemporalInnovationSupport), "
            + "globalDelta=\(evidence.globalVectorDelta), edges=\(evidence.edgeSupport), "
            + "regionalWarp=\(evidence.regionalEdgeWarpFailure), "
            + "regionalTemporal=\(evidence.regionalFlowTemporalInnovationSupport), "
            + "regionalEdges=\(evidence.regionalEdgeSupport), "
            + "regionalCoverage=\(evidence.regionalCoverage), "
            + "birth=\(evidence.edgeBirth), death=\(evidence.edgeDeath), "
            + "turnover=\(evidence.edgeTurnoverCoverage), "
            + "score=\(evidence.discontinuityScore)"
    }

    private let sourceWidth = DenseEdgeFlowAnalyzer.analysisWidth * 2
    private let sourceHeight = DenseEdgeFlowAnalyzer.analysisHeight * 2

    private struct LocalPatch {
        let seed: Int
        let analysisX: Int
        let analysisY: Int
        let analysisWidth: Int
        let analysisHeight: Int
    }

    private func frame(
        seed: Int,
        analysisShiftX: Int,
        localPatchSeed: Int? = nil,
        localPatch: LocalPatch? = nil,
        exposureGain: Float = 1,
        blendSeed: Int? = nil,
        blendProgress: Float = 0
    ) throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            sourceWidth,
            sourceHeight,
            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            attributes as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let pixelBuffer else {
            throw NSError(
                domain: "DenseEdgeFlowAnalyzerTests",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "NV12 allocation failed"]
            )
        }

        XCTAssertEqual(CVPixelBufferLockBaseAddress(pixelBuffer, []), kCVReturnSuccess)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let yBase = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0),
              let uvBase = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1) else {
            throw NSError(
                domain: "DenseEdgeFlowAnalyzerTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "NV12 planes are unavailable"]
            )
        }

        let yBytes = yBase.assumingMemoryBound(to: UInt8.self)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        let sourceShift = analysisShiftX * 2
        for y in 0 ..< sourceHeight {
            for x in 0 ..< sourceWidth {
                let shiftedX = positiveModulo(x - sourceShift, sourceWidth)
                var value = patternValue(x: shiftedX, y: y, seed: seed)
                if let blendSeed {
                    let target = patternValue(x: shiftedX, y: y, seed: blendSeed)
                    let progress = min(1, max(0, blendProgress))
                    value = UInt8(clamping: Int(
                        (Float(value) * (1 - progress) + Float(target) * progress).rounded()
                    ))
                }
                if let localPatchSeed,
                   (sourceWidth * 9 / 20 ..< sourceWidth * 11 / 20).contains(x),
                   (sourceHeight * 9 / 20 ..< sourceHeight * 11 / 20).contains(y) {
                    value = patternValue(x: x, y: y, seed: localPatchSeed)
                }
                if let localPatch {
                    let patchX = localPatch.analysisX * 2
                    let patchY = localPatch.analysisY * 2
                    let patchWidth = localPatch.analysisWidth * 2
                    let patchHeight = localPatch.analysisHeight * 2
                    if (patchX ..< patchX + patchWidth).contains(x),
                       (patchY ..< patchY + patchHeight).contains(y) {
                        value = patternValue(
                            x: x - patchX,
                            y: y - patchY,
                            seed: localPatch.seed
                        )
                    }
                }
                if exposureGain != 1 {
                    let exposed = (Float(value) - 16) * exposureGain + 16
                    value = UInt8(clamping: min(235, max(16, Int(exposed.rounded()))))
                }
                yBytes[y * yStride + x] = value
            }
        }

        let uvBytes = uvBase.assumingMemoryBound(to: UInt8.self)
        let uvWidth = CVPixelBufferGetWidthOfPlane(pixelBuffer, 1)
        let uvHeight = CVPixelBufferGetHeightOfPlane(pixelBuffer, 1)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)
        for y in 0 ..< uvHeight {
            for x in 0 ..< uvWidth {
                let offset = y * uvStride + x * 2
                uvBytes[offset] = 128
                uvBytes[offset + 1] = 128
            }
        }
        return pixelBuffer
    }

    private func rotatedClockwise(_ source: CVPixelBuffer) throws -> CVPixelBuffer {
        let inputWidth = CVPixelBufferGetWidthOfPlane(source, 0)
        let inputHeight = CVPixelBufferGetHeightOfPlane(source, 0)
        var output: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            inputHeight,
            inputWidth,
            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary,
            &output
        )
        guard status == kCVReturnSuccess, let output else {
            throw NSError(
                domain: "DenseEdgeFlowAnalyzerTests",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "portrait NV12 allocation failed"]
            )
        }
        XCTAssertEqual(CVPixelBufferLockBaseAddress(source, .readOnly), kCVReturnSuccess)
        defer { CVPixelBufferUnlockBaseAddress(source, .readOnly) }
        XCTAssertEqual(CVPixelBufferLockBaseAddress(output, []), kCVReturnSuccess)
        defer { CVPixelBufferUnlockBaseAddress(output, []) }
        guard let inputY = CVPixelBufferGetBaseAddressOfPlane(source, 0),
              let outputY = CVPixelBufferGetBaseAddressOfPlane(output, 0),
              let outputUV = CVPixelBufferGetBaseAddressOfPlane(output, 1) else {
            throw NSError(
                domain: "DenseEdgeFlowAnalyzerTests",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "portrait NV12 planes unavailable"]
            )
        }
        let inputBytes = inputY.assumingMemoryBound(to: UInt8.self)
        let outputBytes = outputY.assumingMemoryBound(to: UInt8.self)
        let inputStride = CVPixelBufferGetBytesPerRowOfPlane(source, 0)
        let outputStride = CVPixelBufferGetBytesPerRowOfPlane(output, 0)
        for y in 0 ..< inputWidth {
            for x in 0 ..< inputHeight {
                outputBytes[y * outputStride + x] = inputBytes[
                    (inputHeight - 1 - x) * inputStride + y
                ]
            }
        }
        memset(
            outputUV,
            128,
            CVPixelBufferGetBytesPerRowOfPlane(output, 1)
                * CVPixelBufferGetHeightOfPlane(output, 1)
        )
        return output
    }

    private func patternValue(x: Int, y: Int, seed: Int) -> UInt8 {
        let blockX = x / 10
        let blockY = y / 10
        var hash = UInt32(truncatingIfNeeded: blockX &* 73_856_093)
        hash ^= UInt32(truncatingIfNeeded: blockY &* 19_349_663)
        hash ^= UInt32(truncatingIfNeeded: seed &* 83_492_791)
        hash ^= hash >> 13
        hash &*= 1_274_126_177
        let block = Int((hash >> 24) & 0x7f)
        let diagonal = positiveModulo(x + y * 2 + seed * 7, 74) < 8 ? 54 : 0
        let vertical = positiveModulo(x + seed * 11, 106) < 6 ? 38 : 0
        return UInt8(clamping: min(235, 28 + block + diagonal + vertical))
    }

    private func positiveModulo(_ value: Int, _ modulus: Int) -> Int {
        let remainder = value % modulus
        return remainder >= 0 ? remainder : remainder + modulus
    }
}
