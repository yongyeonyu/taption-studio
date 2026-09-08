import XCTest
@_spi(Tuning) @testable import TaptionCutAnalysisKit

final class GradualTransitionDetectorTests: XCTestCase {
    func testFindsShortAndLongDissolvesAtOneMidpointEach() {
        let sceneA = pattern(seed: 3)
        let sceneB = shifted(pattern(seed: 17), x: 2, y: 0)
        let sceneC = shifted(pattern(seed: 29), x: -1, y: 1)
        var grids = Array(repeating: sceneA, count: 7)

        let shortStart = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneA, to: sceneB, steps: 8))
        let shortEnd = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 31))

        let longStart = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneB, to: sceneC, steps: 14))
        let longEnd = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneC, count: 7))

        let frameFeatures = features(grids)
        let photometricCandidates = GradualTransitionDetector.detect(in: frameFeatures)
        let results = GradualTransitionDetector.detect(
            in: frameFeatures,
            edgeFlowEvidence: flowEvidence(
                frameCount: grids.count,
                spans: [
                    FlowSpan(range: shortStart ..< shortEnd, birth: 0.075, death: 0.070),
                    FlowSpan(range: longStart ..< longEnd, birth: 0.052, death: 0.049),
                ]
            )
        )

        XCTAssertEqual(photometricCandidates.count, 2, "compatibility candidate API changed")
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results.map(\.midpointFrame), [
            (shortStart + shortEnd) / 2,
            (longStart + longEnd) / 2,
        ])
        XCTAssertTrue(results.allSatisfy { $0.score > 0.35 })
    }

    func testFindsHalfSecondSixtyFPSDissolveAtItsMidpoint() {
        let sceneA = pattern(seed: 67)
        let sceneB = pattern(seed: 83)
        var grids = Array(repeating: sceneA, count: 7)
        let start = grids.count - 1
        grids.append(contentsOf: linearPath(from: sceneA, to: sceneB, steps: 30))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 7))

        let frameFeatures = features(
            grids,
            fps: 60,
            includesGlobalAppearance: true
        )
        let photometricCandidates = GradualTransitionDetector.detect(in: frameFeatures)
        let results = GradualTransitionDetector.detect(
            in: frameFeatures,
            edgeFlowEvidence: flowEvidence(
                frameCount: grids.count,
                spans: [
                    FlowSpan(
                        range: start ..< end,
                        birth: 0.050,
                        death: 0.044,
                        coverage: 0.24
                    ),
                ]
            )
        )

        XCTAssertEqual(photometricCandidates.count, 1)
        XCTAssertEqual(results.count, 1, "candidates: \(photometricCandidates)")
        XCTAssertEqual(results.first?.midpointFrame, (start + end) / 2)
    }

    func testMovingShotDissolveUsesDistributedRawEdgeTurnover() {
        let sceneA = pattern(seed: 71)
        let sceneB = pattern(seed: 97)
        var grids = Array(repeating: sceneA, count: 7)
        let start = grids.count - 1
        grids.append(contentsOf: linearPath(from: sceneA, to: sceneB, steps: 30))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 7))

        let results = GradualTransitionDetector.detect(
            in: features(
                grids,
                fps: 60,
                includesGlobalAppearance: true
            ),
            edgeFlowEvidence: flowEvidence(
                frameCount: grids.count,
                baselineBirth: 0.050,
                baselineDeath: 0.040,
                baselineCoverage: 0.18,
                spans: [
                    FlowSpan(
                        range: start ..< end,
                        birth: 0.065,
                        death: 0.040,
                        coverage: 0.26
                    ),
                ]
            )
        )

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.midpointFrame, (start + end) / 2)
    }

    func testLongMovingShotWithHighPlateauTurnoverIsRejected() {
        let sceneA = pattern(seed: 71)
        let sceneB = pattern(seed: 97)
        var grids = Array(repeating: sceneA, count: 7)
        let start = grids.count - 1
        grids.append(contentsOf: linearPath(from: sceneA, to: sceneB, steps: 30))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 7))

        let results = GradualTransitionDetector.detect(
            in: features(
                grids,
                fps: 60,
                includesGlobalAppearance: true
            ),
            edgeFlowEvidence: flowEvidence(
                frameCount: grids.count,
                baselineBirth: 0.08,
                baselineDeath: 0.08,
                baselineCoverage: 0.70,
                spans: [
                    FlowSpan(
                        range: start ..< end,
                        birth: 0.12,
                        death: 0.11,
                        coverage: 0.70
                    ),
                ]
            )
        )

        XCTAssertTrue(results.isEmpty)
    }

    func testMovingShotWithoutTurnoverAboveNeighboringMotionIsRejected() {
        let sceneA = pattern(seed: 71)
        let sceneB = pattern(seed: 97)
        var grids = Array(repeating: sceneA, count: 7)
        grids.append(contentsOf: linearPath(from: sceneA, to: sceneB, steps: 30))
        grids.append(contentsOf: Array(repeating: sceneB, count: 7))
        let results = GradualTransitionDetector.detect(
            in: features(grids, fps: 60, includesGlobalAppearance: true),
            edgeFlowEvidence: flowEvidence(
                frameCount: grids.count,
                baselineBirth: 0.065,
                baselineDeath: 0.040,
                baselineCoverage: 0.26
            )
        )
        XCTAssertTrue(results.isEmpty)
    }

    func testMovingShotWithOneSidedEdgeReplacementIsRejected() {
        let sceneA = pattern(seed: 71)
        let sceneB = pattern(seed: 97)
        var grids = Array(repeating: sceneA, count: 7)
        let start = grids.count - 1
        grids.append(contentsOf: linearPath(from: sceneA, to: sceneB, steps: 30))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 7))

        let results = GradualTransitionDetector.detect(
            in: features(grids, fps: 60, includesGlobalAppearance: true),
            edgeFlowEvidence: flowEvidence(
                frameCount: grids.count,
                baselineBirth: 0.050,
                baselineDeath: 0.040,
                baselineCoverage: 0.18,
                spans: [FlowSpan(range: start ..< end, birth: 0.080, death: 0.044, coverage: 0.26)]
            )
        )

        XCTAssertTrue(results.isEmpty)
    }

    func testPhotometricGainAndOffsetDoNotHideDissolve() {
        let sceneA = pattern(seed: 5)
        let sceneB = pattern(seed: 41)
        var grids = Array(repeating: sceneA, count: 6)
        let start = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneA, to: sceneB, steps: 10))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 6))
        grids = grids.enumerated().map { index, grid in
            applyPhotometricTransform(
                grid,
                gain: 0.82 + Double(index % 5) * 0.035,
                offset: Double((index % 3) - 1) * 7
            )
        }

        let frameFeatures = features(grids)
        let results = GradualTransitionDetector.detect(
            in: frameFeatures,
            edgeFlowEvidence: flowEvidence(
                frameCount: grids.count,
                spans: [FlowSpan(range: start ..< end, birth: 0.064, death: 0.058)]
            )
        )

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].midpointFrame, (start + end) / 2)
    }

    func testExposurePulseIsRejected() {
        let scene = pattern(seed: 11)
        let gains = [1.0, 1.0, 1.0, 1.04, 1.10, 1.16, 1.10, 1.04, 1.0, 1.0, 1.0]
        let grids = gains.map { applyPhotometricTransform(scene, gain: $0, offset: 6 * ($0 - 1)) }

        let frameFeatures = features(grids)
        XCTAssertTrue(
            GradualTransitionDetector.detect(
                in: frameFeatures,
                edgeFlowEvidence: flowEvidence(frameCount: grids.count)
            ).isEmpty
        )
    }

    func testHardCutIsRejectedBecauseChangeIsNotDistributed() {
        let sceneA = pattern(seed: 7)
        let sceneB = pattern(seed: 37)
        let grids = Array(repeating: sceneA, count: 8)
            + Array(repeating: sceneB, count: 8)

        let frameFeatures = features(grids)
        var evidence = flowEvidence(frameCount: grids.count)
        evidence[grids.count / 2 - 1] = evidenceValue(
            birth: 0.80,
            death: 0.76,
            coverage: 0.90,
            support: 0.40
        )
        XCTAssertTrue(
            GradualTransitionDetector.detect(
                in: frameFeatures,
                edgeFlowEvidence: evidence
            ).isEmpty
        )
    }

    func testContinuousPanZoomAndCameraShakeAreRejected() {
        let scene = pattern(seed: 23)
        let panOffsets = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 5, 5]
        let pan = panOffsets.map { shifted(scene, x: $0, y: 0) }
        let zoomInsets = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 4, 4]
        let zoom = zoomInsets.map { zoomed(scene, inset: $0) }
        let shakeOffsets = [(0, 0), (0, 0), (0, 0), (1, 0), (-1, 1), (2, -1),
                            (-2, 0), (1, 1), (-1, -1), (0, 0), (0, 0), (0, 0)]
        let shake = shakeOffsets.map { shifted(scene, x: $0.0, y: $0.1) }

        for grids in [pan, zoom, shake] {
            XCTAssertTrue(
                GradualTransitionDetector.detect(
                    in: features(grids),
                    edgeFlowEvidence: flowEvidence(
                        frameCount: grids.count,
                        baselineBirth: 0.004,
                        baselineDeath: 0.004,
                        baselineCoverage: 0.08
                    )
                ).isEmpty
            )
        }
    }

    func testLowEnergyContinuousSubjectDriftIsNotMisclassifiedAsDissolve() {
        let scene = pattern(seed: 31)
        let before = addingLocalizedSubject(to: scene, x: 12)
        let after = addingLocalizedSubject(to: scene, x: 13)
        var grids = Array(repeating: before, count: 6)
        grids.append(contentsOf: linearPath(from: before, to: after, steps: 10))
        grids.append(contentsOf: Array(repeating: after, count: 6))
        let frameFeatures = features(grids)

        let permissiveResults = GradualTransitionDetector.detect(
            in: frameFeatures,
            configuration: GradualTransitionDetector.Configuration(
                minimumEndpointDistance: 0.01
            )
        )

        XCTAssertEqual(permissiveResults.count, 1, "the fixture must exercise the old false positive")
        XCTAssertTrue(GradualTransitionDetector.detect(in: frameFeatures).isEmpty)
        XCTAssertTrue(
            GradualTransitionDetector.detect(
                in: frameFeatures,
                edgeFlowEvidence: flowEvidence(
                    frameCount: grids.count,
                    spans: [
                        FlowSpan(
                            range: 5 ..< 15,
                            birth: 0.12,
                            death: 0.11,
                            coverage: 0.04
                        ),
                    ]
                ),
                configuration: GradualTransitionDetector.Configuration(
                    minimumEndpointDistance: 0.01
                )
            ).isEmpty
        )
    }

    func testPhotometricCandidateAloneCannotBecomeGradualVerdict() {
        let sceneA = pattern(seed: 13)
        let sceneB = pattern(seed: 43)
        var grids = Array(repeating: sceneA, count: 6)
        grids.append(contentsOf: blendPath(from: sceneA, to: sceneB, steps: 10))
        grids.append(contentsOf: Array(repeating: sceneB, count: 6))
        let frameFeatures = features(grids)

        XCTAssertEqual(GradualTransitionDetector.detect(in: frameFeatures).count, 1)
        XCTAssertTrue(
            GradualTransitionDetector.detect(
                in: frameFeatures,
                edgeFlowEvidence: flowEvidence(frameCount: grids.count)
            ).isEmpty
        )
    }

    func testConcentratedTurnoverIsRejectedAsHardCutLikeEvidence() {
        let sceneA = pattern(seed: 19)
        let sceneB = pattern(seed: 53)
        var grids = Array(repeating: sceneA, count: 6)
        let start = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneA, to: sceneB, steps: 10))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 6))
        var evidence = flowEvidence(frameCount: grids.count)
        evidence[(start + end) / 2] = evidenceValue(
            birth: 0.90,
            death: 0.86,
            coverage: 0.92,
            support: 0.42
        )

        XCTAssertEqual(GradualTransitionDetector.detect(in: features(grids)).count, 1)
        XCTAssertTrue(
            GradualTransitionDetector.detect(
                in: features(grids),
                edgeFlowEvidence: evidence
            ).isEmpty
        )
    }

    func testPlateauBalanceCoverageAndSupportGatesRejectFalseIntervals() {
        let sceneA = pattern(seed: 27)
        let sceneB = pattern(seed: 61)
        var grids = Array(repeating: sceneA, count: 6)
        let start = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneA, to: sceneB, steps: 10))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 6))
        let frameFeatures = features(grids)
        XCTAssertEqual(GradualTransitionDetector.detect(in: frameFeatures).count, 1)

        let highPlateau = flowEvidence(
            frameCount: grids.count,
            baselineBirth: 0.08,
            baselineDeath: 0.08,
            baselineCoverage: 0.70
        )
        let imbalanced = flowEvidence(
            frameCount: grids.count,
            spans: [FlowSpan(range: start ..< end, birth: 0.12, death: 0.008)]
        )
        let localOnly = flowEvidence(
            frameCount: grids.count,
            spans: [FlowSpan(range: start ..< end, birth: 0.12, death: 0.11, coverage: 0.14)]
        )
        let unsupported = flowEvidence(
            frameCount: grids.count,
            spans: [
                FlowSpan(
                    range: start ..< end,
                    birth: 0.09,
                    death: 0.085,
                    coverage: 0.70,
                    support: 0.01
                ),
            ]
        )

        for evidence in [highPlateau, imbalanced, localOnly, unsupported] {
            XCTAssertTrue(
                GradualTransitionDetector.detect(
                    in: frameFeatures,
                    edgeFlowEvidence: evidence
                ).isEmpty
            )
        }
    }

    func testPrecomputedAppearanceChangesPreserveExactIntervalsAndScores() throws {
        let sceneA = pattern(seed: 73)
        let sceneB = pattern(seed: 101)
        var grids = Array(repeating: sceneA, count: 7)
        let start = grids.count - 1
        grids.append(contentsOf: linearPath(from: sceneA, to: sceneB, steps: 30))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 7))
        let frameFeatures = features(grids, fps: 60, includesGlobalAppearance: true)
        let evidence = flowEvidence(
            frameCount: grids.count,
            spans: [
                FlowSpan(
                    range: start ..< end,
                    birth: 0.052,
                    death: 0.047,
                    coverage: 0.25
                ),
            ]
        )
        let baseline = GradualTransitionDetector.detect(
            in: frameFeatures,
            edgeFlowEvidence: evidence
        )
        let appearanceChanges = zip(frameFeatures, frameFeatures.dropFirst()).map {
            CutBoundaryDetector.canonicalHardScore(previous: $0.0, current: $0.1)
        }
        let telemetry = CutAnalysisTuningTelemetryCollector()
        let reused = try GradualTransitionDetector.detect(
            in: frameFeatures,
            edgeFlowEvidence: evidence,
            appearanceChanges: appearanceChanges,
            cancellationToken: CutAnalysisCancellationToken(),
            tuningTelemetry: telemetry
        )
        let snapshot = telemetry.snapshot(cacheBytes: 0, totalWallSeconds: 0)

        XCTAssertEqual(reused, baseline)
        XCTAssertEqual(reused.count, 1)
        XCTAssertEqual(reused.first?.startFrame, start)
        XCTAssertEqual(reused.first?.endFrame, end)
        XCTAssertEqual(reused.first?.midpointFrame, (start + end) / 2)
        XCTAssertGreaterThan(snapshot.gradualFullWindowCount, 0)
        XCTAssertGreaterThan(
            snapshot.gradualFullWindowCount,
            snapshot.gradualEvaluatedWindowCount
        )
        XCTAssertGreaterThanOrEqual(
            snapshot.gradualEvaluatedWindowCount,
            snapshot.gradualSeedCount
        )
        XCTAssertEqual(snapshot.gradualAcceptedIntervalCount, reused.count)

        let stableFeatures = features(
            Array(repeating: sceneA, count: 12),
            fps: 60,
            includesGlobalAppearance: true
        )
        let stable = try GradualTransitionDetector.detect(
            in: stableFeatures,
            edgeFlowEvidence: flowEvidence(frameCount: stableFeatures.count),
            appearanceChanges: Array(repeating: 0, count: stableFeatures.count - 1),
            cancellationToken: CutAnalysisCancellationToken()
        )
        XCTAssertTrue(stable.isEmpty)
    }

    private let width = 32
    private let height = 18

    private struct FlowSpan {
        let range: Range<Int>
        let birth: Float
        let death: Float
        let coverage: Float
        let support: Float

        init(
            range: Range<Int>,
            birth: Float,
            death: Float,
            coverage: Float = 0.70,
            support: Float = 0.32
        ) {
            self.range = range
            self.birth = birth
            self.death = death
            self.coverage = coverage
            self.support = support
        }
    }

    private func pattern(seed: Int) -> [UInt8] {
        (0 ..< height).flatMap { y in
            (0 ..< width).map { x in
                let field = (x * (11 + seed % 7) + y * (17 + seed % 5) + x * y * 3 + seed * 19) % 151
                let ridge = abs(y - (4 + (x + seed) % 5)) <= 1 ? 48 : 0
                let subject = (12 ... 18).contains(x) && (7 ... 15).contains(y) ? 37 + seed % 23 : 0
                return UInt8(clamping: 30 + field + ridge + subject)
            }
        }
    }

    /// Returns only the new samples after the already-present alpha-zero frame.
    private func blendPath(from: [UInt8], to: [UInt8], steps: Int) -> [[UInt8]] {
        (1 ... steps).map { step in
            let alpha = Double(step) / Double(steps)
            let blended = zip(from, to).map { left, right in
                UInt8(clamping: Int(
                    (Double(left) * (1 - alpha) + Double(right) * alpha).rounded()
                ))
            }
            return applyPhotometricTransform(
                blended,
                gain: 0.91 + 0.06 * sin(Double(step) * 0.7),
                offset: 4 * cos(Double(step) * 0.5)
            )
        }
    }

    private func linearPath(from: [UInt8], to: [UInt8], steps: Int) -> [[UInt8]] {
        (1 ... steps).map { step in
            let alpha = Double(step) / Double(steps)
            return zip(from, to).map { left, right in
                UInt8(clamping: Int(
                    (Double(left) * (1 - alpha) + Double(right) * alpha).rounded()
                ))
            }
        }
    }

    private func addingLocalizedSubject(to grid: [UInt8], x: Int) -> [UInt8] {
        var result = grid
        for y in 8 ... 12 {
            for subjectX in x ... (x + 2) {
                let index = y * width + subjectX
                result[index] = UInt8(clamping: Int(result[index]) + 18)
            }
        }
        return result
    }

    private func applyPhotometricTransform(
        _ grid: [UInt8],
        gain: Double,
        offset: Double
    ) -> [UInt8] {
        grid.map { sample in
            UInt8(clamping: Int((Double(sample) * gain + offset).rounded()))
        }
    }

    private func shifted(_ grid: [UInt8], x: Int, y: Int) -> [UInt8] {
        var result = Array(repeating: UInt8.zero, count: grid.count)
        for outputY in 0 ..< height {
            for outputX in 0 ..< width {
                let sourceX = min(width - 1, max(0, outputX - x))
                let sourceY = min(height - 1, max(0, outputY - y))
                result[outputY * width + outputX] = grid[sourceY * width + sourceX]
            }
        }
        return result
    }

    private func zoomed(_ grid: [UInt8], inset: Int) -> [UInt8] {
        guard inset > 0 else { return grid }
        var result = Array(repeating: UInt8.zero, count: grid.count)
        let sourceWidth = max(1, width - inset * 2)
        let sourceHeight = max(1, height - inset * 2)
        for outputY in 0 ..< height {
            for outputX in 0 ..< width {
                let sourceX = min(
                    width - 1,
                    inset + outputX * max(0, sourceWidth - 1) / max(1, width - 1)
                )
                let sourceY = min(
                    height - 1,
                    inset + outputY * max(0, sourceHeight - 1) / max(1, height - 1)
                )
                result[outputY * width + outputX] = grid[sourceY * width + sourceX]
            }
        }
        return result
    }

    private func flowEvidence(
        frameCount: Int,
        baselineBirth: Float = 0.001,
        baselineDeath: Float = 0.001,
        baselineCoverage: Float = 0.01,
        spans: [FlowSpan] = []
    ) -> [DenseEdgeFlowEvidence] {
        guard frameCount >= 2 else { return [] }
        var values = Array(
            repeating: evidenceValue(
                birth: baselineBirth,
                death: baselineDeath,
                coverage: baselineCoverage,
                support: 0.32
            ),
            count: frameCount - 1
        )
        for span in spans {
            for index in span.range where values.indices.contains(index) {
                values[index] = evidenceValue(
                    birth: span.birth,
                    death: span.death,
                    coverage: span.coverage,
                    support: span.support
                )
            }
        }
        return values
    }

    private func evidenceValue(
        birth: Float,
        death: Float,
        coverage: Float,
        support: Float
    ) -> DenseEdgeFlowEvidence {
        DenseEdgeFlowEvidence(
            edgeWarpFailure: 0,
            badTileFraction: 0,
            flowTemporalInnovationSupport: 0,
            globalVectorDelta: 0,
            edgeSupport: support,
            edgeBirth: birth,
            edgeDeath: death,
            edgeTurnoverCoverage: coverage
        )
    }

    private func features(
        _ grids: [[UInt8]],
        fps: Double = 30,
        includesGlobalAppearance: Bool = false
    ) -> [CutFrameFeature] {
        grids.enumerated().map { frame, grid in
            var histogram = Array(repeating: Float.zero, count: 16)
            if includesGlobalAppearance {
                for sample in grid {
                    histogram[min(15, Int(sample) * 16 / 256)] += 1
                }
                let divisor = Float(max(1, grid.count))
                histogram = histogram.map { $0 / divisor }
            }
            let spatialLuma: [Float] = if includesGlobalAppearance {
                (0 ..< 64).map { index in
                    let x = (index % 8) * (width - 1) / 7
                    let y = (index / 8) * (height - 1) / 7
                    return Float(grid[y * width + x]) / 255
                }
            } else {
                Array(repeating: 0, count: 64)
            }
            return CutFrameFeature(
                frame: frame,
                presentationSeconds: Double(frame) / fps,
                meanLuma: Float(grid.reduce(0) { $0 + Int($1) }) / Float(max(1, grid.count * 255)),
                edgeEnergy: 0,
                lumaHistogram: histogram,
                chromaHistogram: histogram,
                spatialLuma: spatialLuma,
                detailLuma: grid,
                faceLuma: Array(repeating: 0, count: 1_728),
                verificationLumaHistogram: Array(repeating: 0, count: 16),
                verificationChromaHistogram: Array(repeating: 0, count: 16),
                verificationEdgeEnergy: 0,
                centralSkinRatio: 0,
                subjectCenterX: 0.5,
                subjectCenterY: 0.5,
                subjectSpreadX: 0,
                subjectSpreadY: 0
            )
        }
    }
}
