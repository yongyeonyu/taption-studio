import XCTest
@testable import TaptionCutAnalysisKit

final class PrimaryEdgeFlowGateTests: XCTestCase {
    func testGlobalTopologyBreakPassesProductionGate() {
        var evidence = zeros()
        evidence[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.80,
            badTileFraction: 0.80,
            flowTemporalInnovationSupport: 0,
            globalVectorDelta: 0,
            edgeSupport: 0.50
        )
        evidence[6] = .evaluatedZero

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowDiscontinuity, 1)
        XCTAssertEqual(metrics[5].edgeFlowRegionalDiscontinuity, 0)
    }

    func testTrajectoryJumpWithContinuouslyWarpableEdgesIsRejected() {
        var evidence = zeros()
        evidence[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.20,
            badTileFraction: 0.10,
            flowTemporalInnovationSupport: 0.80,
            globalVectorDelta: 1.50,
            edgeSupport: 0.50
        )

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowDiscontinuity, 0)
    }

    func testSparseEdgesCannotCreateGlobalBoundary() {
        var evidence = zeros()
        evidence[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.90,
            badTileFraction: 0.90,
            flowTemporalInnovationSupport: 0.90,
            globalVectorDelta: 2,
            edgeSupport: 0.005
        )

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowDiscontinuity, 0)
    }

    func testIsolatedRegionalBreakPassesWithoutBecomingGlobal() {
        var evidence = zeros()
        evidence[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.10,
            badTileFraction: 0.02,
            flowTemporalInnovationSupport: 0.10,
            globalVectorDelta: 0.10,
            edgeSupport: 0.10,
            regionalEdgeWarpFailure: 0.60,
            regionalFlowTemporalInnovationSupport: 0.50,
            regionalEdgeSupport: 0.40,
            regionalCoverage: 0.80,
            regionalTopologyEdgeSupport: 0.40,
            regionalTopologyCoverage: 0.80,
            regionalTrajectoryEdgeSupport: 0.40,
            regionalTrajectoryCoverage: 0.80
        )

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowDiscontinuity, 0)
        XCTAssertEqual(metrics[5].edgeFlowRegionalDiscontinuity, 1)
    }

    func testRegionalTopologyDoesNotRequireTrajectoryCoverage() {
        var evidence = zeros()
        evidence[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.10,
            badTileFraction: 0.02,
            flowTemporalInnovationSupport: 0.05,
            globalVectorDelta: 0.05,
            edgeSupport: 0.10,
            regionalEdgeWarpFailure: 0.60,
            regionalFlowTemporalInnovationSupport: 0.05,
            regionalEdgeSupport: 0.40,
            regionalCoverage: 0.80,
            regionalTopologyEdgeSupport: 0.40,
            regionalTopologyCoverage: 0.80
        )

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowRegionalDiscontinuity, 1)
        XCTAssertEqual(metrics[5].edgeFlowRegionalTrajectoryCoverage, 0)
    }

    func testRegionalTrajectoryDoesNotRequireTopologyCoverage() {
        var evidence = zeros()
        evidence[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.10,
            badTileFraction: 0.02,
            flowTemporalInnovationSupport: 0.05,
            globalVectorDelta: 0.05,
            edgeSupport: 0.10,
            regionalEdgeWarpFailure: 0.05,
            regionalFlowTemporalInnovationSupport: 0.60,
            regionalEdgeSupport: 0.40,
            regionalCoverage: 0.80,
            regionalTrajectoryEdgeSupport: 0.40,
            regionalTrajectoryCoverage: 0.80
        )

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowRegionalDiscontinuity, 1)
        XCTAssertEqual(metrics[5].edgeFlowRegionalTopologyCoverage, 0)
    }

    func testSmoothRegionalMotionFailsTemporalIsolation() {
        let sustained = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.10,
            badTileFraction: 0.02,
            flowTemporalInnovationSupport: 0.10,
            globalVectorDelta: 0.10,
            edgeSupport: 0.10,
            regionalEdgeWarpFailure: 0.60,
            regionalFlowTemporalInnovationSupport: 0.50,
            regionalEdgeSupport: 0.40,
            regionalCoverage: 0.80,
            regionalTopologyEdgeSupport: 0.40,
            regionalTopologyCoverage: 0.80,
            regionalTrajectoryEdgeSupport: 0.40,
            regionalTrajectoryCoverage: 0.80
        )

        let metrics = makeMetrics(Array(repeating: sustained, count: 11))

        XCTAssertEqual(metrics[5].edgeFlowRegionalDiscontinuity, 0)
    }

    func testSkippedNeighborsAreExcludedInsteadOfBecomingMeasuredZeros() {
        let sustained = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.10,
            badTileFraction: 0.02,
            flowTemporalInnovationSupport: 0.10,
            globalVectorDelta: 0.10,
            edgeSupport: 0.10,
            regionalEdgeWarpFailure: 0.60,
            regionalFlowTemporalInnovationSupport: 0.50,
            regionalEdgeSupport: 0.40,
            regionalCoverage: 0.80,
            regionalTopologyEdgeSupport: 0.40,
            regionalTopologyCoverage: 0.80,
            regionalTrajectoryEdgeSupport: 0.40,
            regionalTrajectoryCoverage: 0.80
        )
        var evidence = zeros()
        evidence[1] = sustained
        evidence[5] = sustained
        evidence[9] = sustained

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowRegionalDiscontinuity, 0)
        XCTAssertFalse(DenseEdgeFlowEvidence.zero.wasEvaluated)
        XCTAssertTrue(DenseEdgeFlowEvidence.evaluatedZero.wasEvaluated)
    }

    func testWholeFieldImpulseUsesLocalFlowAndEdgeOnset() {
        let baseline = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.20,
            badTileFraction: 0.10,
            flowTemporalInnovationSupport: 0.20,
            globalVectorDelta: 0.20,
            edgeSupport: 0.20,
            edgeTurnoverCoverage: 0.10
        )
        var evidence = Array(repeating: baseline, count: 11)
        evidence[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: 0.80,
            badTileFraction: 0.60,
            flowTemporalInnovationSupport: 1,
            globalVectorDelta: 1,
            edgeSupport: 0.40,
            edgeTurnoverCoverage: 0.40
        )

        let metrics = makeMetrics(evidence)

        XCTAssertGreaterThanOrEqual(metrics[5].edgeFlowImpulseScore, 0.30)
        XCTAssertEqual(metrics[4].edgeFlowImpulseScore, 0)
        XCTAssertEqual(metrics[6].edgeFlowImpulseScore, 0)
    }

    func testGlobalTopologyStrengthMapsTheFourFastestLevels() {
        let representativeScores: [(score: Float, level: Int)] = [
            (2.10, -10), (1.90, -9), (1.70, -8), (1.55, -7),
        ]

        for representative in representativeScores {
            var evidence = zeros()
            evidence[5] = DenseEdgeFlowEvidence(
                edgeWarpFailure:
                    DenseEdgeFlowAnalyzer.topologyFailureThreshold
                        * representative.score,
                badTileFraction:
                    DenseEdgeFlowAnalyzer.topologyTileThreshold
                        * representative.score,
                flowTemporalInnovationSupport: 0,
                globalVectorDelta: 0,
                edgeSupport: 0.50
            )
            evidence[6] = .evaluatedZero
            let metric = makeMetrics(evidence)[5]

            XCTAssertEqual(
                CutBoundaryDetector.flowTopologyMinimumLevel(metric: metric),
                CutAnalysisLevel(rawValue: representative.level),
                "topology score \(representative.score)"
            )
        }

        var belowBand = zeros()
        belowBand[5] = DenseEdgeFlowEvidence(
            edgeWarpFailure: DenseEdgeFlowAnalyzer.topologyFailureThreshold * 1.40,
            badTileFraction: DenseEdgeFlowAnalyzer.topologyTileThreshold * 1.40,
            flowTemporalInnovationSupport: 0,
            globalVectorDelta: 0,
            edgeSupport: 0.50
        )
        XCTAssertNil(
            CutBoundaryDetector.flowTopologyMinimumLevel(
                metric: makeMetrics(belowBand)[5]
            )
        )
    }

    func testHardTopologyPassesDespiteHighContinuousCheapPreBaseline() {
        let continuous = topologyEvidence(score: 1.20, cheapScore: 0.75)
        var evidence = Array(repeating: continuous, count: 11)
        evidence[5] = topologyEvidence(score: 2.50, cheapScore: 0.75)
        evidence[6] = topologyEvidence(score: 0.40, cheapScore: 0.75)

        let metric = makeMetrics(evidence)[5]

        XCTAssertEqual(metric.edgeFlowDiscontinuity, 1)
        XCTAssertEqual(
            CutBoundaryDetector.flowTopologyMinimumLevel(metric: metric),
            CutAnalysisLevel(rawValue: -10)
        )
    }

    func testSustainedWhipTopologyFailsImmediatePostCollapse() {
        let metrics = makeMetrics(
            Array(repeating: topologyEvidence(score: 2.20, cheapScore: 0.80), count: 11)
        )

        XCTAssertEqual(metrics[5].edgeFlowDiscontinuity, 0)
        XCTAssertNil(CutBoundaryDetector.flowTopologyMinimumLevel(metric: metrics[5]))
    }

    func testOneFrameFlashTopologyRejectsEntryAndRebound() {
        var evidence = Array(
            repeating: topologyEvidence(score: 0.30, cheapScore: 0.10),
            count: 11
        )
        evidence[4] = topologyEvidence(score: 2.40, cheapScore: 0.80)
        evidence[5] = topologyEvidence(score: 2.40, cheapScore: 0.80)

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[4].edgeFlowDiscontinuity, 0)
        XCTAssertEqual(metrics[5].edgeFlowDiscontinuity, 0)
    }

    func testTrajectoryThresholdsMapExactlyAcrossAllTwentyOneLevels() {
        for expectedLevel in CutAnalysisLevel.allCases {
            let expectedThreshold = 0.27
                * pow(1.23, Double(10 - expectedLevel.rawValue))
            XCTAssertEqual(
                CutBoundaryDetector.flowTrajectoryThreshold(for: expectedLevel),
                expectedThreshold,
                accuracy: 1e-12
            )
            XCTAssertEqual(
                CutBoundaryDetector.flowTrajectoryMinimumLevel(
                    score: expectedThreshold
                ),
                expectedLevel,
                "threshold \(expectedThreshold)"
            )
        }
        XCTAssertNil(CutBoundaryDetector.flowTrajectoryMinimumLevel(score: 0.269_999))
    }

    func testConstantPanHasNoThreePointTrajectoryOutlier() {
        let metrics = makeMetrics(
            Array(repeating: trajectoryEvidence(vectorX: 12), count: 7)
        )

        XCTAssertTrue(metrics.allSatisfy { $0.edgeFlowTrajectoryImpulseScore == 0 })
    }

    func testSmoothAccelerationHasNoThreePointTrajectoryOutlier() {
        let metrics = makeMetrics(
            [-3, -2, -1, 0, 1, 2, 3].map {
                trajectoryEvidence(vectorX: Float($0))
            }
        )

        XCTAssertTrue(metrics.allSatisfy { $0.edgeFlowTrajectoryImpulseScore == 0 })
    }

    func testPersistentVelocityStepHasNoThreePointTrajectoryOutlier() {
        let metrics = makeMetrics(
            [0, 0, 0, 8, 8, 8, 8].map {
                trajectoryEvidence(vectorX: Float($0))
            }
        )

        XCTAssertTrue(metrics.allSatisfy { $0.edgeFlowTrajectoryImpulseScore == 0 })
    }

    func testConstantAlternatingCadenceHasNoIsolatedTrajectoryImpulse() {
        let metrics = makeMetrics(
            (0 ..< 17).map {
                trajectoryEvidence(vectorX: $0.isMultiple(of: 2) ? 0 : 1)
            }
        )

        XCTAssertTrue(metrics.contains { $0.edgeFlowTrajectoryImpulseScore >= 0.90 })
        XCTAssertTrue(
            metrics.allSatisfy { $0.edgeFlowEffectiveTrajectoryImpulseScore == 0 }
        )
    }

    func testSmoothOscillatingAccelerationHasNoIsolatedTrajectoryImpulse() {
        let cycle: [Float] = [0, 0.707, 1, 0.707, 0, -0.707, -1, -0.707]
        let metrics = makeMetrics(
            (cycle + cycle + cycle).map {
                trajectoryEvidence(vectorX: $0)
            }
        )

        XCTAssertTrue(metrics.contains { $0.edgeFlowTrajectoryImpulseScore >= 0.27 })
        XCTAssertTrue(
            metrics.allSatisfy {
                $0.edgeFlowEffectiveTrajectoryImpulseScore < 0.27
            }
        )
    }

    func testIsolatedGlobalJumpKeepsExactFrameAndRejectsRebound() {
        let metrics = makeMetrics(
            [0, 0, 0, 8, 0, 0, 0].map {
                trajectoryEvidence(vectorX: Float($0))
            }
        )

        XCTAssertEqual(metrics[3].edgeFlowTrajectoryImpulseScore, 8, accuracy: 1e-12)
        XCTAssertEqual(
            metrics[3].edgeFlowEffectiveTrajectoryImpulseScore,
            8,
            accuracy: 1e-12
        )
        XCTAssertEqual(metrics[4].edgeFlowTrajectoryImpulseScore, 0, accuracy: 1e-12)
        XCTAssertNotNil(
            CutBoundaryDetector.flowTrajectoryMinimumLevel(
                score: metrics[3].edgeFlowTrajectoryImpulseScore
            )
        )
    }

    func testIsolatedGlobalJumpPublishesOnlyTheExactTransitionFrame() async throws {
        let evidence = [0, 0, 0, 8, 0, 0, 0].map {
            trajectoryEvidence(vectorX: Float($0))
        }
        let cache = CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: evidence.count + 1,
            durationSeconds: Double(evidence.count + 1) / 30,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: nil,
            frames: features(count: evidence.count + 1),
            edgeFlowEvidence: evidence
        )
        let result = try await TaptionCutAnalyzer().analyze(
            prepared: cache,
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 10))
        )

        XCTAssertEqual(result.boundaries.map(\.frame), [4])
    }

    func testTwoTrueTrajectoryImpulsesTwoOrFourFramesApartBothStayExact() async throws {
        for distance in [2, 4] {
            let first = 8
            let second = first + distance
            var vectors = Array(repeating: Float.zero, count: 24)
            vectors[first] = 8
            vectors[second] = 8

            let metrics = makeMetrics(vectors.map { trajectoryEvidence(vectorX: $0) })
            XCTAssertGreaterThan(
                metrics[first].edgeFlowEffectiveTrajectoryImpulseScore,
                0.27
            )
            XCTAssertGreaterThan(
                metrics[second].edgeFlowEffectiveTrajectoryImpulseScore,
                0.27
            )
            if distance == 2 {
                XCTAssertEqual(
                    metrics[first + 1].edgeFlowEffectiveTrajectoryImpulseScore,
                    0
                )
            }

            let result = try await analyzeTrajectoryVectors(vectors)
            XCTAssertEqual(
                result.boundaries.map(\.frame),
                [first + 1, second + 1],
                "distance \(distance)"
            )
        }
    }

    func testPeriodicWholeFieldImpulsesAtFiveAndNineFrameCadenceReject() async throws {
        for period in [5, 9] {
            var vectors = Array(repeating: Float.zero, count: period * 4 + 8)
            let impulses = (0 ..< 4).map { 3 + $0 * period }
            for impulse in impulses { vectors[impulse] = 1 }

            let metrics = makeMetrics(vectors.map { trajectoryEvidence(vectorX: $0) })
            XCTAssertTrue(
                impulses.allSatisfy {
                    metrics[$0].edgeFlowTrajectoryPeriodicMotionFit > 0
                        && metrics[$0].edgeFlowEffectiveTrajectoryImpulseScore == 0
                },
                "period \(period)"
            )
            let result = try await analyzeTrajectoryVectors(vectors)
            XCTAssertTrue(result.boundaries.isEmpty, "period \(period)")
        }
    }

    func testLowBandOwnerContextRejectsUnnominatedPeriodFiveAndNinePulses() async throws {
        for period in [5, 9] {
            let owner = 2
            var evidence = Array(repeating: DenseEdgeFlowEvidence.zero, count: 22)
            for index in (owner + 1) ..< evidence.count {
                evidence[index] = trajectoryEvidence(
                    vectorX: 0,
                    wasIndependentlyNominated: false,
                    nominationMinimumLevel: 11,
                    trajectoryContextMinimumLevel: -10
                )
            }
            evidence[owner] = trajectoryEvidence(
                vectorX: 20,
                priorContextVectorX: 0,
                nominationMinimumLevel: -10,
                trajectoryContextMinimumLevel: -10
            )
            for pulse in [owner + period, owner + period * 2] {
                evidence[pulse] = trajectoryEvidence(
                    vectorX: 20,
                    wasIndependentlyNominated: false,
                    nominationMinimumLevel: 11,
                    trajectoryContextMinimumLevel: -10
                )
            }

            let metrics = makeMetrics(evidence)
            XCTAssertGreaterThan(
                metrics[owner].edgeFlowTrajectoryPeriodicMotionFit,
                0,
                "period \(period)"
            )
            XCTAssertEqual(
                metrics[owner].edgeFlowEffectiveTrajectoryImpulseScore,
                0,
                "period \(period)"
            )
            let cache = CutAnalysisFeatureCache(
                sourceFPS: 30,
                totalFrames: evidence.count + 1,
                durationSeconds: Double(evidence.count + 1) / 30,
                decodeSeconds: 0,
                featureExtractionSeconds: 0,
                preparedLevel: nil,
                frames: features(count: evidence.count + 1),
                edgeFlowEvidence: evidence
            )
            let result = try await TaptionCutAnalyzer().analyze(
                prepared: cache,
                level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
            )
            XCTAssertTrue(result.boundaries.isEmpty, "period \(period)")
        }
    }

    func testBackfilledAlternatingPeriodNineTailRejectsInLowerAndHigherColdCaches() async throws {
        let pulses: [(index: Int, vector: Float)] = [
            (2, 1), (11, -1), (20, 1),
        ]
        for preparedLevel in [-10, 10] {
            var evidence = Array(
                repeating: DenseEdgeFlowEvidence.zero,
                count: 22
            )
            for index in 2 ... 21 {
                let independentlyNominated = preparedLevel == 10 || index == 20
                let nominationLevel = index == 20 ? -10 : 10
                evidence[index] = trajectoryEvidence(
                    vectorX: 0,
                    priorContextVectorX: index == 2 ? 0 : nil,
                    wasIndependentlyNominated: independentlyNominated,
                    nominationMinimumLevel: nominationLevel,
                    trajectoryContextMinimumLevel: index == 21
                        ? (independentlyNominated ? nominationLevel : 11)
                        : -10
                )
            }
            for pulse in pulses {
                let independentlyNominated = preparedLevel == 10
                    || pulse.index == 20
                evidence[pulse.index] = trajectoryEvidence(
                    vectorX: pulse.vector,
                    priorContextVectorX: pulse.index == 2 ? 0 : nil,
                    wasIndependentlyNominated: independentlyNominated,
                    nominationMinimumLevel: pulse.index == 20 ? -10 : 10,
                    trajectoryContextMinimumLevel: -10
                )
            }

            let metrics = makeMetrics(evidence)
            XCTAssertGreaterThan(
                metrics[20].edgeFlowTrajectoryPeriodicMotionFit,
                0,
                "prepared \(preparedLevel)"
            )
            XCTAssertEqual(
                metrics[20].edgeFlowEffectiveTrajectoryImpulseScore,
                0,
                "prepared \(preparedLevel)"
            )
            let cache = CutAnalysisFeatureCache(
                sourceFPS: 30,
                totalFrames: evidence.count + 1,
                durationSeconds: Double(evidence.count + 1) / 30,
                decodeSeconds: 0,
                featureExtractionSeconds: 0,
                preparedLevel: CutAnalysisLevel(rawValue: preparedLevel),
                frames: features(count: evidence.count + 1),
                edgeFlowEvidence: evidence
            )
            let result = try await TaptionCutAnalyzer().analyze(
                prepared: cache,
                level: try XCTUnwrap(CutAnalysisLevel(rawValue: preparedLevel))
            )
            XCTAssertTrue(result.boundaries.isEmpty, "prepared \(preparedLevel)")
        }
    }

    func testMidstreamThirdPulseUsesImmediatePastContextAndQuietTailRejects() async throws {
        let pulses: [(index: Int, vector: Float)] = [
            (2, 0.40114546), (11, -0.43059885), (20, 0.57284764),
        ]
        var evidence = Array(
            repeating: DenseEdgeFlowEvidence.zero,
            count: 42
        )
        for index in 2 ... 40 {
            evidence[index] = trajectoryEvidence(
                vectorX: 0,
                priorContextVectorX: index == 2 ? 0 : nil,
                wasIndependentlyNominated: index == 20,
                nominationMinimumLevel: index == 20 ? 7 : 10,
                trajectoryContextMinimumLevel: index == 40 ? 11 : 7
            )
        }
        for pulse in pulses {
            evidence[pulse.index] = trajectoryEvidence(
                vectorX: pulse.vector,
                priorContextVectorX: pulse.index == 2 ? 0 : nil,
                wasIndependentlyNominated: pulse.index == 20,
                nominationMinimumLevel: pulse.index == 20 ? 7 : 10,
                trajectoryContextMinimumLevel: 7
            )
        }

        let metrics = makeMetrics(evidence)
        XCTAssertGreaterThan(metrics[20].edgeFlowTrajectoryPeriodicMotionFit, 0)
        XCTAssertEqual(metrics[20].edgeFlowEffectiveTrajectoryImpulseScore, 0)
        let result = try await analyzeTrajectoryEvidence(evidence, level: 10)
        XCTAssertTrue(result.boundaries.isEmpty)
    }

    func testBackfilledIsolatedTailImpulseRemainsExact() async throws {
        var evidence = Array(
            repeating: DenseEdgeFlowEvidence.zero,
            count: 22
        )
        for index in 2 ... 21 {
            evidence[index] = trajectoryEvidence(
                vectorX: index == 20 ? 20 : 0,
                priorContextVectorX: index == 2 ? 0 : nil,
                wasIndependentlyNominated: index == 20,
                nominationMinimumLevel: index == 20 ? -10 : 10,
                trajectoryContextMinimumLevel: index == 21 ? 11 : -10
            )
        }
        let metrics = makeMetrics(evidence)
        XCTAssertGreaterThan(metrics[20].edgeFlowEffectiveTrajectoryImpulseScore, 0.27)
        XCTAssertEqual(metrics[21].edgeFlowEffectiveTrajectoryImpulseScore, 0)

        let cache = CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: evidence.count + 1,
            durationSeconds: Double(evidence.count + 1) / 30,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: try XCTUnwrap(CutAnalysisLevel(rawValue: -10)),
            frames: features(count: evidence.count + 1),
            edgeFlowEvidence: evidence
        )
        let result = try await TaptionCutAnalyzer().analyze(
            prepared: cache,
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        XCTAssertEqual(result.boundaries.map(\.frame), [21])
    }

    func testCorroboratedMontageCannotSeedCadenceSuppression() async throws {
        let montage = [3, 8, 13]
        let isolatedJump = 18
        var evidence = (0 ..< 24).map { _ in
            trajectoryEvidence(vectorX: 0)
        }
        for index in montage {
            evidence[index] = trajectoryEvidence(
                vectorX: 20,
                topologyScore: 2.0
            )
        }
        evidence[isolatedJump] = trajectoryEvidence(vectorX: 20)

        let metrics = makeMetrics(evidence)
        XCTAssertTrue(
            montage.allSatisfy {
                metrics[$0].edgeFlowTrajectoryPeriodicMotionFit == 0
                    && metrics[$0].edgeFlowDiscontinuity > 0
            }
        )
        XCTAssertEqual(
            metrics[isolatedJump].edgeFlowTrajectoryPeriodicMotionFit,
            0
        )
        XCTAssertGreaterThan(
            metrics[isolatedJump].edgeFlowEffectiveTrajectoryImpulseScore,
            0.27
        )
        let result = try await analyzeTrajectoryEvidence(evidence, level: 10)
        XCTAssertEqual(
            result.boundaries.map(\.frame),
            (montage + [isolatedJump]).map { $0 + 1 }
        )
    }

    func testHigherOnlyCadenceSeedCannotSuppressExistingLowBandCandidate() async throws {
        let highOnlyCadence = [5, 10, 15]
        let lowCandidate = 24
        for preparedLevel in [-10, 10] {
            var evidence = (0 ..< 30).map { _ in
                trajectoryEvidence(
                    vectorX: 0,
                    wasIndependentlyNominated: preparedLevel == 10,
                    nominationMinimumLevel: 10,
                    trajectoryContextMinimumLevel: -10
                )
            }
            for index in highOnlyCadence {
                evidence[index] = trajectoryEvidence(
                    vectorX: 20,
                    wasIndependentlyNominated: preparedLevel == 10,
                    nominationMinimumLevel: 10,
                    trajectoryContextMinimumLevel: -10
                )
            }
            evidence[lowCandidate] = trajectoryEvidence(
                vectorX: 20,
                nominationMinimumLevel: -10,
                trajectoryContextMinimumLevel: -10
            )

            let metrics = makeMetrics(evidence)
            XCTAssertEqual(
                metrics[lowCandidate].edgeFlowTrajectoryPeriodicMotionFit,
                0,
                "prepared \(preparedLevel)"
            )
            let result = try await analyzeTrajectoryEvidence(
                evidence,
                level: -10
            )
            XCTAssertTrue(
                result.boundaries.map(\.frame).contains(lowCandidate + 1),
                "prepared \(preparedLevel)"
            )
        }
    }

    func testPostOnlyTopologyCannotBackdateWhenHigherCacheAddsNextPair() async throws {
        let terminalPost = 5
        for evaluatesNext in [false, true] {
            var evidence = Array(
                repeating: DenseEdgeFlowEvidence.zero,
                count: 8
            )
            evidence[terminalPost] = DenseEdgeFlowEvidence(
                wasIndependentlyNominated: false,
                nominationMinimumLevel: 10,
                trajectoryContextMinimumLevel: 11,
                edgeWarpFailure:
                    DenseEdgeFlowAnalyzer.topologyFailureThreshold * 1.8,
                badTileFraction:
                    DenseEdgeFlowAnalyzer.topologyTileThreshold * 1.8,
                flowTemporalInnovationSupport: 0,
                globalVectorDelta: 0,
                cheapEdgeWarpFailure: 0.8,
                cheapChangedTileFraction: 0.8,
                cheapEdgeSupport: 0.4,
                edgeSupport: 0.5
            )
            if evaluatesNext { evidence[terminalPost + 1] = .evaluatedZero }
            let result = try await analyzeTrajectoryEvidence(
                evidence,
                level: 10
            )
            XCTAssertFalse(
                result.boundaries.map(\.frame).contains(terminalPost + 1),
                "evaluatesNext \(evaluatesNext)"
            )
        }
    }

    func testTerminalStrongTopologyBreakIsAcceptedWithoutPost() async throws {
        var evidence = zeros()
        let terminal = evidence.count - 1
        evidence[terminal] = topologyEvidence(score: 2.1, cheapScore: 0.9)

        let metrics = makeMetrics(evidence)
        XCTAssertEqual(metrics[terminal].edgeFlowDiscontinuity, 1)
        let result = try await analyzeTrajectoryEvidence(evidence, level: -10)
        XCTAssertEqual(result.boundaries.map(\.frame), [terminal + 1])
    }

    func testTerminalTrajectoryOnlyImpulseIsConservativelyRejected() async throws {
        var evidence = (0 ..< 11).map { _ in trajectoryEvidence(vectorX: 0) }
        let terminal = evidence.count - 1
        evidence[terminal] = trajectoryEvidence(vectorX: 20)

        let metrics = makeMetrics(evidence)
        XCTAssertEqual(metrics[terminal].edgeFlowTrajectoryImpulseScore, 0)
        let result = try await analyzeTrajectoryEvidence(evidence, level: 10)
        XCTAssertFalse(result.boundaries.map(\.frame).contains(terminal + 1))
    }

    func testLongUnmatchedTrajectoryConstructionStaysLinear() throws {
        let count = 120_000
        let templateMetric = try XCTUnwrap(
            makeMetrics([
                trajectoryEvidence(vectorX: 0, nominationMinimumLevel: 10),
                trajectoryEvidence(vectorX: 0, nominationMinimumLevel: 10),
            ]).first
        )
        let metrics = Array(repeating: templateMetric, count: count)
        let evidence = (0 ..< count).map { index in
            let angle = Double((index * 7919) % 10_007) / 10_007 * .pi * 2
            return CutBoundaryDetector.FlowTrajectoryImpulseEvidence(
                score: 1,
                consensusScore: 1,
                consensusCoverage: 1,
                affineScore: 0,
                motionSignature: CutBoundaryDetector.FlowTrajectoryMotionSignature(
                    translationX: cos(angle),
                    translationY: sin(angle),
                    horizontalX: 0,
                    horizontalY: 0,
                    verticalX: 0,
                    verticalY: 0
                )
            )
        }
        let started = ProcessInfo.processInfo.systemUptime
        let fits = try CutBoundaryDetector.trajectoryCadenceRunExtensionFits(
            baseFits: Array(repeating: 0, count: count),
            evidence: evidence,
            metrics: metrics,
            topologyVerdicts: Array(repeating: 0, count: count),
            cancellationToken: nil
        )
        let elapsed = ProcessInfo.processInfo.systemUptime - started

        XCTAssertEqual(fits.count, count)
        XCTAssertTrue(fits.allSatisfy { $0 == 0 })
        XCTAssertLessThan(elapsed, 15, "elapsed \(elapsed)s")
    }

    func testNineFrameCadenceClusterMatchingRealWindowRejectsAll() async throws {
        var vectors = Array(repeating: Float.zero, count: 60)
        let cadence: [(index: Int, value: Float)] = [
            (15, 0.4011), (24, 1.1755), (33, 0.4666), (42, 0.3383),
        ]
        for sample in cadence { vectors[sample.index] = sample.value }

        let metrics = makeMetrics(vectors.map { trajectoryEvidence(vectorX: $0) })
        XCTAssertTrue(
            cadence.allSatisfy {
                metrics[$0.index].edgeFlowTrajectoryPeriodicMotionFit > 0
                    && metrics[$0.index].edgeFlowEffectiveTrajectoryImpulseScore == 0
            }
        )
        let result = try await analyzeTrajectoryVectors(vectors)
        XCTAssertTrue(result.boundaries.isEmpty)
    }

    func testRealCadenceRunExtendsThroughFramesFortyAndFortyTwo() async throws {
        // Exact raw scores and signed phase sequence from the captured
        // continuous-window regression. The established run ends at relative
        // frame 33, then matching phase events continue after gaps of seven
        // and two transitions.
        let samples: [(frame: Int, signedScore: Float)] = [
            (15, 0.40114546), (17, -0.43059885), (19, 0.34695662),
            (22, 0.57284766), (24, -1.1755340), (26, 0.90878570),
            (29, 0.31132502), (31, -0.30841422), (33, 0.46663356),
            (40, 0.33723742), (42, -0.33830854),
        ]
        var vectors = Array(repeating: Float.zero, count: 46)
        for sample in samples { vectors[sample.frame] = sample.signedScore }
        let evidence = vectors.map {
            trajectoryEvidence(vectorX: 0, vectorY: $0)
        }
        let metrics = makeMetrics(evidence)

        for sample in samples {
            XCTAssertEqual(
                metrics[sample.frame].edgeFlowTrajectoryImpulseScore,
                Double(abs(sample.signedScore)),
                accuracy: 0.01,
                "frame \(sample.frame)"
            )
        }
        XCTAssertGreaterThan(metrics[22].edgeFlowTrajectoryPeriodicMotionFit, 0)
        XCTAssertEqual(metrics[22].edgeFlowEffectiveTrajectoryImpulseScore, 0)
        XCTAssertGreaterThan(metrics[33].edgeFlowTrajectoryPeriodicMotionFit, 0)
        XCTAssertGreaterThan(metrics[40].edgeFlowTrajectoryPeriodicMotionFit, 0)
        XCTAssertGreaterThan(metrics[42].edgeFlowTrajectoryPeriodicMotionFit, 0)
        XCTAssertEqual(metrics[40].edgeFlowEffectiveTrajectoryImpulseScore, 0)
        XCTAssertEqual(metrics[42].edgeFlowEffectiveTrajectoryImpulseScore, 0)

        let cache = CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: evidence.count + 1,
            durationSeconds: Double(evidence.count + 1) / 30,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: nil,
            frames: features(count: evidence.count + 1),
            edgeFlowEvidence: evidence
        )
        let result = try await TaptionCutAnalyzer().analyze(
            prepared: cache,
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 10))
        )
        XCTAssertTrue(result.boundaries.isEmpty)
    }

    func testRealFrameTwentyTwoMotionPersistenceIsNotIndependentCutCorroboration() {
        XCTAssertFalse(
            CutBoundaryDetector.hasIndependentTrajectoryCutCorroboration(
                topologyVerdict: 0,
                hard: 0.0233657970110653,
                structural: 0.0161418787077576,
                subjectGeometry: 0,
                structuralPersistence: 0.02861216605156699,
                structuralPersistentArea: 0.7421875,
                persistentChange: 0.11684597018514603,
                detailBoundaryAgreement: 0.5598357102362869,
                lowTexturePersistentAppearance: 0.04925764606142058,
                lowTexturePersistentArea: 0,
                primaryFlowUnavailable: false
            )
        )
    }

    func testTwentyOneColdTrajectoryCachesRemainCumulativeWithFixedContextBand() async throws {
        let candidate = 5
        let laterCadence = [15, 20, 25]
        var previousFrames = Set<Int>()
        for level in CutAnalysisLevel.allCases {
            var evidence = (0 ..< 32).map { _ in
                trajectoryEvidence(
                    vectorX: 0,
                    wasIndependentlyNominated: false,
                    nominationMinimumLevel: 11
                )
            }
            evidence[candidate] = trajectoryEvidence(
                vectorX: 20,
                nominationMinimumLevel: -10
            )
            if level.rawValue == 10 {
                for frame in laterCadence {
                    evidence[frame] = trajectoryEvidence(
                        vectorX: 20,
                        nominationMinimumLevel: 10
                    )
                }
            }
            let cache = CutAnalysisFeatureCache(
                sourceFPS: 30,
                totalFrames: evidence.count + 1,
                durationSeconds: Double(evidence.count + 1) / 30,
                decodeSeconds: 0,
                featureExtractionSeconds: 0,
                preparedLevel: nil,
                frames: features(count: evidence.count + 1),
                edgeFlowEvidence: evidence
            )
            let result = try await TaptionCutAnalyzer().analyze(
                prepared: cache,
                level: level
            )
            let currentFrames = Set(result.boundaries.map(\.frame))
            XCTAssertTrue(
                previousFrames.isSubset(of: currentFrames),
                "level \(level.rawValue): \(previousFrames) -> \(currentFrames)"
            )
            XCTAssertTrue(currentFrames.contains(candidate + 1))
            previousFrames = currentFrames
        }
    }

    func testHigherOnlyStrongTrajectoryCannotBackdateItsMinimumLevel() async throws {
        let candidate = 5
        var evidence = (0 ..< 12).map { _ in
            trajectoryEvidence(
                vectorX: 0,
                nominationMinimumLevel: 10,
                trajectoryContextMinimumLevel: -10
            )
        }
        evidence[candidate] = trajectoryEvidence(
            vectorX: 20,
            nominationMinimumLevel: 10,
            trajectoryContextMinimumLevel: -10
        )
        let cache = CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: evidence.count + 1,
            durationSeconds: Double(evidence.count + 1) / 30,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: nil,
            frames: features(count: evidence.count + 1),
            edgeFlowEvidence: evidence
        )

        for level in CutAnalysisLevel.allCases.dropLast() {
            let result = try await TaptionCutAnalyzer().analyze(
                prepared: cache,
                level: level
            )
            XCTAssertTrue(result.boundaries.isEmpty, "level \(level.rawValue)")
        }
        let plusTen = try await TaptionCutAnalyzer().analyze(
            prepared: cache,
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 10))
        )
        XCTAssertEqual(plusTen.boundaries.map(\.frame), [candidate + 1])
        XCTAssertEqual(plusTen.boundaries.first?.minimumLevel.rawValue, 10)
    }

    func testLargeButCoherentMagnitudeHasNoThreePointTrajectoryOutlier() {
        let metrics = makeMetrics(
            Array(repeating: trajectoryEvidence(vectorX: 48), count: 7)
        )

        XCTAssertTrue(metrics.allSatisfy { $0.edgeFlowTrajectoryImpulseScore == 0 })
    }

    func testHiddenPriorContextCompletesExactThreePointTrajectory() {
        var evidence = zeros()
        evidence[5] = trajectoryEvidence(
            vectorX: 6,
            priorContextVectorX: 0
        )
        evidence[6] = trajectoryEvidence(vectorX: 0)

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[5].edgeFlowTrajectoryImpulseScore, 6, accuracy: 1e-12)
        XCTAssertEqual(metrics[6].edgeFlowTrajectoryImpulseScore, 0, accuracy: 1e-12)
    }

    func testThreePointTrajectoryRequiresWholeFieldSpatialCoverage() {
        var evidence = [0, 0, 6, 0, 0].map {
            trajectoryEvidence(vectorX: Float($0))
        }
        evidence[2] = trajectoryEvidence(vectorX: 6, spatialCoverage: 0.49)

        XCTAssertEqual(
            makeMetrics(evidence)[2].edgeFlowTrajectoryImpulseScore,
            0
        )
    }

    func testLocalizedForegroundImpulseCannotBecomeWholeFieldTrajectory() {
        let background = uniformGrid(vector: .zero)
        let localized = DenseFlowTileGrid(
            vectors: (0 ..< DenseFlowTileGrid.tileCount).map { index in
                Optional(index < DenseFlowTileGrid.tileCount / 4
                    ? SIMD2<Float>(8, 0)
                    : .zero)
            }
        )
        let evidence = [background, background, localized, background, background].map {
            trajectoryEvidence(vectorX: 0, tileGrid: $0)
        }

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[2].edgeFlowTrajectoryImpulseScore, 0)
        XCTAssertLessThan(metrics[2].edgeFlowTrajectoryConsensusCoverage, 0.50)
    }

    func testWholeFieldSmallImpulsePassesConsensusAtExactFrameOnly() {
        let evidence = [0, 0, 0, 0.40, 0, 0, 0].map {
            trajectoryEvidence(vectorX: Float($0))
        }

        let metrics = makeMetrics(evidence)

        XCTAssertEqual(metrics[3].edgeFlowTrajectoryImpulseScore, 0.40, accuracy: 0.02)
        XCTAssertEqual(
            metrics[3].edgeFlowEffectiveTrajectoryImpulseScore,
            0.40,
            accuracy: 0.02
        )
        XCTAssertGreaterThanOrEqual(metrics[3].edgeFlowTrajectoryConsensusCoverage, 0.50)
        XCTAssertEqual(metrics[4].edgeFlowTrajectoryImpulseScore, 0, accuracy: 1e-12)
    }

    func testIrregularTrackableMotionBurstIsRejectedAsOneContinuousTrack() {
        var evidence = (0 ..< 28).map { _ in
            trajectoryEvidence(vectorX: 0, nominationMinimumLevel: 10)
        }
        let events = [5, 16, 20]
        evidence[events[0]] = trajectoryEvidence(
            vectorX: 0.36,
            nominationMinimumLevel: 10
        )
        evidence[events[1]] = trajectoryEvidence(
            vectorX: 0,
            vectorY: 0.44,
            nominationMinimumLevel: 10
        )
        evidence[events[2]] = trajectoryEvidence(
            vectorX: -0.33,
            nominationMinimumLevel: 10
        )

        let metrics = makeMetrics(evidence)

        for event in events {
            XCTAssertGreaterThan(metrics[event].edgeFlowTrajectoryImpulseScore, 0.27)
            XCTAssertGreaterThan(
                metrics[event].edgeFlowTrajectoryPeriodicMotionFit,
                0
            )
            XCTAssertEqual(
                metrics[event].edgeFlowEffectiveTrajectoryImpulseScore,
                0
            )
        }
    }

    func testTwoNearbyTrajectoryEditsAreNotSuppressedAsTrackedMotion() {
        var evidence = (0 ..< 28).map { _ in
            trajectoryEvidence(vectorX: 0, nominationMinimumLevel: 10)
        }
        evidence[5] = trajectoryEvidence(
            vectorX: 0.36,
            nominationMinimumLevel: 10
        )
        evidence[20] = trajectoryEvidence(
            vectorX: -0.33,
            nominationMinimumLevel: 10
        )

        let metrics = makeMetrics(evidence)

        XCTAssertGreaterThan(metrics[5].edgeFlowEffectiveTrajectoryImpulseScore, 0.27)
        XCTAssertGreaterThan(metrics[20].edgeFlowEffectiveTrajectoryImpulseScore, 0.27)
    }

    func testTopologyCorroboratedBurstRemainsThreeRealCuts() {
        var evidence = (0 ..< 28).map { _ in
            trajectoryEvidence(vectorX: 0, nominationMinimumLevel: 10)
        }
        let events = [5, 16, 20]
        evidence[events[0]] = trajectoryEvidence(
            vectorX: 0.36,
            nominationMinimumLevel: 10,
            topologyScore: 2.1
        )
        evidence[events[1]] = trajectoryEvidence(
            vectorX: 0,
            vectorY: 0.44,
            nominationMinimumLevel: 10,
            topologyScore: 2.1
        )
        evidence[events[2]] = trajectoryEvidence(
            vectorX: -0.33,
            nominationMinimumLevel: 10,
            topologyScore: 2.1
        )

        let metrics = makeMetrics(evidence)

        for event in events {
            XCTAssertEqual(metrics[event].edgeFlowDiscontinuity, 1)
            XCTAssertEqual(metrics[event].edgeFlowTrajectoryPeriodicMotionFit, 0)
            XCTAssertGreaterThan(
                metrics[event].edgeFlowEffectiveTrajectoryImpulseScore,
                0.27
            )
        }
    }

    func testPersonDisappearanceRequiresBroadRegionalTrackBreak() throws {
        func metric(coverage: Float) -> CutTransitionMetric {
            var evidence = zeros()
            evidence[5] = DenseEdgeFlowEvidence(
                edgeWarpFailure: 0.10,
                badTileFraction: 0.02,
                flowTemporalInnovationSupport: 0.05,
                globalVectorDelta: 0.05,
                edgeSupport: 0.10,
                regionalEdgeWarpFailure: 0.82,
                regionalFlowTemporalInnovationSupport: 0.05,
                regionalEdgeSupport: 0.40,
                regionalCoverage: coverage,
                regionalTopologyEdgeSupport: 0.40,
                regionalTopologyCoverage: coverage
            )
            return makeMetrics(evidence)[5]
        }
        let levelZero = try XCTUnwrap(CutAnalysisLevel(rawValue: 0))
        let levelTwo = try XCTUnwrap(CutAnalysisLevel(rawValue: 2))

        XCTAssertFalse(
            CutBoundaryDetector.primaryEdgeFlowPasses(
                metric: metric(coverage: 0.50),
                detector: .localChange,
                level: levelZero
            )
        )
        XCTAssertTrue(
            CutBoundaryDetector.primaryEdgeFlowPasses(
                metric: metric(coverage: 0.80),
                detector: .localChange,
                level: levelZero
            )
        )
        XCTAssertTrue(
            CutBoundaryDetector.primaryEdgeFlowPasses(
                metric: metric(coverage: 0.50),
                detector: .localChange,
                level: levelTwo
            ),
            "tiny-object level keeps its narrower regional path"
        )
    }

    func testPersistentRegionalStateBreakUsesAppearanceAsSecondaryEvidence() {
        XCTAssertTrue(
            CutBoundaryDetector.highConfidenceRegionalStateBreak(
                regionalCoverage: 1,
                regionalWarpFailure: 0.808,
                hard: 0.0125,
                structural: 0.0041,
                persistentChange: 0.047,
                detailBoundaryAgreement: 0.697,
                detailChangedArea: 0.048
            )
        )
        XCTAssertFalse(
            CutBoundaryDetector.highConfidenceRegionalStateBreak(
                regionalCoverage: 0.50,
                regionalWarpFailure: 0.808,
                hard: 0.0125,
                structural: 0.0041,
                persistentChange: 0.047,
                detailBoundaryAgreement: 0.697,
                detailChangedArea: 0.048
            ),
            "a narrow subtitle/object fade is not a subject disappearance"
        )
        XCTAssertFalse(
            CutBoundaryDetector.highConfidenceRegionalStateBreak(
                regionalCoverage: 1,
                regionalWarpFailure: 0.808,
                hard: 0.08,
                structural: 0.04,
                persistentChange: 0.047,
                detailBoundaryAgreement: 0.697,
                detailChangedArea: 0.048
            ),
            "scene-wide histogram and spatial changes use the global cut path"
        )
    }

    func testConstantAndSmoothZoomRotationHaveNoAffineOutlier() {
        let constantZoom = makeMetrics(
            Array(repeating: affineGrid(scale: 4), count: 7).map {
                trajectoryEvidence(vectorX: 0, tileGrid: $0)
            }
        )
        let smoothRotation = makeMetrics(
            [-3, -2, -1, 0, 1, 2, 3].map {
                trajectoryEvidence(
                    vectorX: 0,
                    tileGrid: affineGrid(rotation: Float($0))
                )
            }
        )

        XCTAssertTrue(constantZoom.allSatisfy { $0.edgeFlowTrajectoryImpulseScore == 0 })
        XCTAssertTrue(smoothRotation.allSatisfy { $0.edgeFlowTrajectoryImpulseScore == 0 })
    }

    func testIsolatedZoomAndRotationAcceptExactFrameAndRejectRebound() {
        for isolatedGrid in [affineGrid(scale: 3), affineGrid(rotation: 3)] {
            let still = affineGrid()
            let metrics = makeMetrics(
                [still, still, still, isolatedGrid, still, still, still].map {
                    trajectoryEvidence(vectorX: 0, tileGrid: $0)
                }
            )

            XCTAssertGreaterThan(metrics[3].edgeFlowAffineImpulseScore, 0.27)
            XCTAssertGreaterThan(metrics[3].edgeFlowTrajectoryImpulseScore, 0.27)
            XCTAssertEqual(metrics[4].edgeFlowTrajectoryImpulseScore, 0, accuracy: 1e-12)
        }
    }

    func testLowTexturePersistentHardCutFallsBackWithoutFlow() async throws {
        let frames = (0 ..< 30).map {
            feature(
                frame: $0,
                value: $0 < 15 ? 0.10 : 0.90,
                verificationValue: 0.5
            )
        }
        let cache = CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: frames.count,
            durationSeconds: Double(frames.count) / 30,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: nil,
            frames: frames,
            edgeFlowEvidence: Array(repeating: .zero, count: frames.count - 1)
        )

        let result = try await TaptionCutAnalyzer().analyze(
            prepared: cache,
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )

        XCTAssertEqual(result.boundaries.map(\.frame), [15])
    }

    func testSingleFrameLowTextureExposurePulseDoesNotFallback() async throws {
        let frames = (0 ..< 41).map {
            feature(
                frame: $0,
                value: $0 == 20 ? 0.90 : 0.10,
                verificationValue: 0.5
            )
        }
        let cache = CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: frames.count,
            durationSeconds: Double(frames.count) / 30,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: nil,
            frames: frames,
            edgeFlowEvidence: Array(repeating: .zero, count: frames.count - 1)
        )

        let result = try await TaptionCutAnalyzer().analyze(
            prepared: cache,
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )

        XCTAssertTrue(result.boundaries.isEmpty)
    }

    func testTwentyOneColdCachesRemainCumulativeAsFlowWorkIncreases() async throws {
        let candidateIndex = 5
        let neighborIndices = [1, 2, 3, 7, 8, 9]
        var previousFrames = Set<Int>()
        for (ordinal, level) in CutAnalysisLevel.allCases.enumerated() {
            var evidence = (0 ..< 11).map { index in
                DenseEdgeFlowEvidence(
                    wasEvaluated: false,
                    edgeWarpFailure: 0,
                    badTileFraction: 0,
                    flowTemporalInnovationSupport: 0,
                    globalVectorDelta: 0,
                    cheapEdgeWarpFailure: index == candidateIndex ? 0.80 : 0.20,
                    cheapChangedTileFraction: index == candidateIndex ? 0.80 : 0.20,
                    cheapEdgeSupport: 0.30,
                    edgeSupport: 0
                )
            }
            evidence[candidateIndex] = DenseEdgeFlowEvidence(
                edgeWarpFailure: DenseEdgeFlowAnalyzer.topologyFailureThreshold * 2.10,
                badTileFraction: DenseEdgeFlowAnalyzer.topologyTileThreshold * 2.10,
                flowTemporalInnovationSupport: 0,
                globalVectorDelta: 0,
                cheapEdgeWarpFailure: 0.80,
                cheapChangedTileFraction: 0.80,
                cheapEdgeSupport: 0.30,
                edgeSupport: 0.50
            )
            for neighbor in neighborIndices.prefix(min(neighborIndices.count, ordinal)) {
                evidence[neighbor] = DenseEdgeFlowEvidence(
                    edgeWarpFailure: DenseEdgeFlowAnalyzer.topologyFailureThreshold * 1.90,
                    badTileFraction: DenseEdgeFlowAnalyzer.topologyTileThreshold * 1.90,
                    flowTemporalInnovationSupport: 0,
                    globalVectorDelta: 0,
                    cheapEdgeWarpFailure: 0.20,
                    cheapChangedTileFraction: 0.20,
                    cheapEdgeSupport: 0.30,
                    edgeSupport: 0.50
                )
            }
            evidence[candidateIndex + 1] = .evaluatedZero
            let cache = CutAnalysisFeatureCache(
                sourceFPS: 30,
                totalFrames: evidence.count + 1,
                durationSeconds: Double(evidence.count + 1) / 30,
                decodeSeconds: 0,
                featureExtractionSeconds: 0,
                preparedLevel: nil,
                frames: features(count: evidence.count + 1),
                edgeFlowEvidence: evidence
            )
            let result = try await TaptionCutAnalyzer().analyze(
                prepared: cache,
                level: level
            )
            let currentFrames = Set(result.boundaries.map(\.frame))
            XCTAssertTrue(
                previousFrames.isSubset(of: currentFrames),
                "level \(level.rawValue): \(previousFrames) -> \(currentFrames)"
            )
            XCTAssertTrue(currentFrames.contains(candidateIndex + 1))
            previousFrames = currentFrames
        }
    }

    func testLevelScaledVerificationLatticeCannotChangeHardScore() {
        let canonicalPrevious = feature(frame: 0, value: 0.20, verificationValue: 0.20)
        let canonicalCurrent = feature(frame: 1, value: 0.70, verificationValue: 0.20)
        let differentVerificationCurrent = feature(
            frame: 1,
            value: 0.70,
            verificationValue: 0.95
        )

        let reference = CutBoundaryDetector.makeTransitionMetrics(
            for: [canonicalPrevious, canonicalCurrent]
        )
        let independentlyScaled = CutBoundaryDetector.makeTransitionMetrics(
            for: [canonicalPrevious, differentVerificationCurrent]
        )

        XCTAssertEqual(reference[0].hard, independentlyScaled[0].hard)
    }

    private func zeros() -> [DenseEdgeFlowEvidence] {
        Array(repeating: .zero, count: 11)
    }

    private func trajectoryEvidence(
        vectorX: Float,
        vectorY: Float = 0,
        priorContextVectorX: Float? = nil,
        spatialCoverage: Float = 1,
        tileGrid: DenseFlowTileGrid? = nil,
        priorContextTileGrid: DenseFlowTileGrid? = nil,
        wasIndependentlyNominated: Bool = true,
        nominationMinimumLevel: Int = -10,
        trajectoryContextMinimumLevel: Int? = nil,
        topologyScore: Float = 0
    ) -> DenseEdgeFlowEvidence {
        let grid = tileGrid ?? uniformGrid(
            vector: SIMD2(vectorX, vectorY),
            coverage: spatialCoverage
        )
        let priorGrid = priorContextTileGrid ?? priorContextVectorX.map {
            uniformGrid(vector: SIMD2($0, 0))
        } ?? .empty
        return DenseEdgeFlowEvidence(
            wasIndependentlyNominated: wasIndependentlyNominated,
            nominationMinimumLevel: nominationMinimumLevel,
            trajectoryContextMinimumLevel: trajectoryContextMinimumLevel
                ?? (wasIndependentlyNominated ? nominationMinimumLevel : 11),
            edgeWarpFailure: max(
                0.10,
                DenseEdgeFlowAnalyzer.topologyFailureThreshold * topologyScore
            ),
            badTileFraction: max(
                0.02,
                DenseEdgeFlowAnalyzer.topologyTileThreshold * topologyScore
            ),
            flowTemporalInnovationSupport: 0,
            globalVectorDelta: 0,
            globalVectorX: vectorX,
            globalVectorY: vectorY,
            flowSpatialTileCoverage: spatialCoverage,
            priorContextGlobalVectorX: priorContextVectorX ?? 0,
            priorContextGlobalVectorY: 0,
            priorContextSpatialTileCoverage: priorContextVectorX == nil ? 0 : 1,
            flowTileGrid: grid,
            priorContextFlowTileGrid: priorGrid,
            edgeSupport: 0.25
        )
    }

    private func topologyEvidence(
        score: Float,
        cheapScore: Float
    ) -> DenseEdgeFlowEvidence {
        DenseEdgeFlowEvidence(
            edgeWarpFailure: DenseEdgeFlowAnalyzer.topologyFailureThreshold * score,
            badTileFraction: DenseEdgeFlowAnalyzer.topologyTileThreshold * score,
            flowTemporalInnovationSupport: 0,
            globalVectorDelta: 0,
            cheapEdgeWarpFailure: cheapScore,
            cheapChangedTileFraction: cheapScore,
            cheapEdgeSupport: 0.40,
            edgeSupport: 0.50
        )
    }

    private func uniformGrid(
        vector: SIMD2<Float>,
        coverage: Float = 1
    ) -> DenseFlowTileGrid {
        let supportedCount = min(
            DenseFlowTileGrid.tileCount,
            max(0, Int((Float(DenseFlowTileGrid.tileCount) * coverage).rounded(.down)))
        )
        return DenseFlowTileGrid(
            vectors: (0 ..< DenseFlowTileGrid.tileCount).map {
                $0 < supportedCount ? vector : nil
            }
        )
    }

    private func affineGrid(
        scale: Float = 0,
        rotation: Float = 0
    ) -> DenseFlowTileGrid {
        DenseFlowTileGrid(
            vectors: (0 ..< DenseFlowTileGrid.tileCount).map { index in
                let column = index % DenseFlowTileGrid.columns
                let row = index / DenseFlowTileGrid.columns
                let x = (Float(column) + 0.5) * 2
                    / Float(DenseFlowTileGrid.columns) - 1
                let y = (Float(row) + 0.5) * 2
                    / Float(DenseFlowTileGrid.rows) - 1
                return SIMD2(
                    scale * x - rotation * y,
                    rotation * x + scale * y
                )
            }
        )
    }

    private func makeMetrics(_ evidence: [DenseEdgeFlowEvidence]) -> [CutTransitionMetric] {
        CutBoundaryDetector.makeTransitionMetrics(
            for: features(count: evidence.count + 1),
            edgeFlowEvidence: evidence
        )
    }

    private func analyzeTrajectoryVectors(
        _ vectors: [Float]
    ) async throws -> CutAnalysisResult {
        let evidence = vectors.map { trajectoryEvidence(vectorX: $0) }
        return try await analyzeTrajectoryEvidence(evidence, level: 10)
    }

    private func analyzeTrajectoryEvidence(
        _ evidence: [DenseEdgeFlowEvidence],
        level: Int
    ) async throws -> CutAnalysisResult {
        let cache = CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: evidence.count + 1,
            durationSeconds: Double(evidence.count + 1) / 30,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: nil,
            frames: features(count: evidence.count + 1),
            edgeFlowEvidence: evidence
        )
        return try await TaptionCutAnalyzer().analyze(
            prepared: cache,
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: level))
        )
    }

    private func features(count: Int) -> [CutFrameFeature] {
        (0 ..< count).map {
            feature(frame: $0, value: 0.5, verificationValue: 0.5)
        }
    }

    private func feature(
        frame: Int,
        value: Float,
        verificationValue: Float
    ) -> CutFrameFeature {
        func histogram(_ value: Float) -> [Float] {
            var result = Array(repeating: Float.zero, count: 16)
            result[min(15, max(0, Int(value * 16)))] = 1
            return result
        }
        let byte = UInt8(clamping: Int((value * 255).rounded()))
        return CutFrameFeature(
            frame: frame,
            presentationSeconds: Double(frame) / 30,
            meanLuma: value,
            edgeEnergy: value * 0.4,
            lumaHistogram: histogram(value),
            chromaHistogram: histogram(value),
            spatialLuma: Array(repeating: value, count: 64),
            detailLuma: Array(repeating: byte, count: 576),
            faceLuma: Array(repeating: byte, count: 1_728),
            verificationLumaHistogram: histogram(verificationValue),
            verificationChromaHistogram: histogram(verificationValue),
            verificationEdgeEnergy: verificationValue,
            centralSkinRatio: 0,
            subjectCenterX: 0.5,
            subjectCenterY: 0.5,
            subjectSpreadX: 0.1,
            subjectSpreadY: 0.1
        )
    }
}
