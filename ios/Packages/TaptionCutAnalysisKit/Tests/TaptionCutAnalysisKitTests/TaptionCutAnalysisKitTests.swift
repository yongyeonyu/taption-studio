import AVFoundation
import XCTest
@_spi(Tuning) @testable import TaptionCutAnalysisKit

final class TaptionCutAnalysisKitTests: XCTestCase {
    func testPackageContractVersionIsStable() {
        XCTAssertEqual(TaptionCutAnalysisKitVersion.current, "1.3.2")
    }

    func testLevelQualifiedPreparationUsesTheExistingDecoderFailureContract() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let source = CutAnalysisAssetSource(
            asset: AVMutableComposition(),
            metadata: CutAnalysisSourceMetadata(
                sourceFPS: 30,
                totalFrames: 1,
                durationSeconds: 1.0 / 30.0
            )
        )

        do {
            _ = try await analyzer.prepare(
                source: source,
                level: CutAnalysisLevel(validating: -10)
            )
            XCTFail("A source without a video track must fail closed.")
        } catch {
            XCTAssertNotNil(error as? CutAnalysisError)
        }
    }

    func testLevelRangeIsExactlyMinusTenThroughPlusTen() throws {
        XCTAssertEqual(CutAnalysisLevel.allCases.map(\.rawValue), Array(-10 ... 10))
        XCTAssertNil(CutAnalysisLevel(rawValue: -11))
        XCTAssertNil(CutAnalysisLevel(rawValue: 11))
        XCTAssertThrowsError(try CutAnalysisLevel(validating: 12))
    }

    func testBuiltInProfileIsCompleteCumulativeAndLinearCost() throws {
        let profile = try CutAnalysisProfile.bundled()
        XCTAssertNoThrow(try profile.validate())
        XCTAssertEqual(profile.levels.map(\.costUnits), Array(1 ... 21))

        var previous = Set<CutDetectorKind>()
        for level in CutAnalysisLevel.allCases {
            let current = Set(profile.profile(for: level).enabledDetectors)
            XCTAssertTrue(previous.isSubset(of: current), "detectors disappeared at \(level.rawValue)")
            previous = current
        }
        XCTAssertEqual(
            Set(profile.profile(for: CutAnalysisLevel(rawValue: 10)!).enabledDetectors),
            Set(CutDetectorKind.allCases)
        )
    }

    func testLockedProfileResourceMatchesCompiledDefaults() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let resourceURL = packageRoot
            .appendingPathComponent("Sources/TaptionCutAnalysisKit/Resources")
            .appendingPathComponent("default-cut-analysis-profile-v1.json")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let resource = try decoder.decode(
            CutAnalysisProfile.self,
            from: Data(contentsOf: resourceURL)
        )
        XCTAssertEqual(resource, try CutAnalysisProfile.bundled())
    }

    func testExternalProfileRoundTripAndMonotonicValidation() throws {
        let profile = try CutAnalysisProfile.bundled()
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
        defer { try? FileManager.default.removeItem(at: url) }
        try encoder.encode(profile).write(to: url)
        XCTAssertEqual(try CutAnalysisProfile.load(from: url), profile)

        var levels = profile.levels
        let original = levels[1]
        levels[1] = CutAnalysisLevelProfile(
            level: original.level,
            costUnits: original.costUnits,
            enabledDetectors: original.enabledDetectors,
            hardThreshold: 0.79,
            structuralThreshold: original.structuralThreshold,
            localChangeThreshold: original.localChangeThreshold,
            motionJumpThreshold: original.motionJumpThreshold,
            faceCandidateThreshold: original.faceCandidateThreshold,
            gradualTransitionThreshold: original.gradualTransitionThreshold,
            minimumDistanceFrames: original.minimumDistanceFrames,
            refinementRadiusFrames: original.refinementRadiusFrames
        )
        XCTAssertThrowsError(try CutAnalysisProfile(levels: levels))
    }

    func testHigherLevelsNeverLoseLowerLevelBoundaries() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let cache = syntheticCache()
        var previous = Set<Int>()
        for level in CutAnalysisLevel.allCases {
            let result = try await analyzer.analyze(prepared: cache, level: level)
            let current = Set(result.detectedFrames)
            XCTAssertTrue(previous.isSubset(of: current), "level \(level.rawValue) lost \(previous.subtracting(current))")
            previous = current
        }
        XCTAssertTrue(previous.contains(10))
        XCTAssertTrue(previous.contains(20))
        XCTAssertTrue(previous.contains(30))
    }

    func testResolvedCallbackIsOrderedAndDrainedBeforeReturn() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let recorder = BoundaryRecorder()
        let result = try await analyzer.analyze(
            prepared: syntheticCache(),
            level: CutAnalysisLevel(rawValue: 10)!,
            boundaryResolved: { boundary, index in
                await recorder.append(frame: boundary.frame, index: index)
            }
        )
        let recorded = await recorder.values
        XCTAssertEqual(recorded.map(\.frame), result.detectedFrames)
        XCTAssertEqual(recorded.map(\.index), Array(result.detectedFrames.indices))
        XCTAssertEqual(recorded.map(\.frame), recorded.map(\.frame).sorted())
    }

    func testPreparedTuningTelemetryPreservesExactOutput() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let cache = syntheticCache()
        let level = CutAnalysisLevel(rawValue: 10)!
        let baseline = try await analyzer.analyze(prepared: cache, level: level)
        let tuning = try await analyzer.analyzeWithTuningTelemetry(
            prepared: cache,
            level: level
        )

        XCTAssertEqual(tuning.result.level, baseline.level)
        XCTAssertEqual(tuning.result.sourceFPS, baseline.sourceFPS)
        XCTAssertEqual(tuning.result.totalFrames, baseline.totalFrames)
        XCTAssertEqual(tuning.result.decodedFrameCount, baseline.decodedFrameCount)
        XCTAssertEqual(tuning.result.candidateCount, baseline.candidateCount)
        XCTAssertEqual(tuning.result.verifiedCount, baseline.verifiedCount)
        XCTAssertEqual(tuning.result.rejectedCount, baseline.rejectedCount)
        XCTAssertEqual(tuning.result.boundaries, baseline.boundaries)
        XCTAssertEqual(tuning.telemetry.callbackCount, baseline.boundaries.count)
        XCTAssertGreaterThan(tuning.telemetry.cacheBytes, 0)
        XCTAssertGreaterThanOrEqual(
            tuning.telemetry.gradualFullWindowCount,
            tuning.telemetry.gradualEvaluatedWindowCount
        )
        XCTAssertGreaterThanOrEqual(
            tuning.telemetry.gradualEvaluatedWindowCount,
            tuning.telemetry.gradualSeedCount
        )
        XCTAssertGreaterThanOrEqual(tuning.telemetry.totalWallSeconds, 0)
        XCTAssertEqual(
            tuning.telemetry.visionRequestCount,
            tuning.telemetry.independentVisionRequestCount
                + tuning.telemetry.forcedContextVisionRequestCount
        )
        if baseline.boundaries.isEmpty {
            XCTAssertNil(tuning.telemetry.timeToFirstBoundarySeconds)
        } else {
            XCTAssertNotNil(tuning.telemetry.timeToFirstBoundarySeconds)
        }
    }

    func testTuningTelemetrySeparatesIndependentAndForcedVisionRequests() {
        let collector = CutAnalysisTuningTelemetryCollector(startedUptime: 0)
        collector.recordVisionRequest(kind: .independentNomination, seconds: 0.1)
        collector.recordVisionRequest(kind: .forcedContext, seconds: 0.2)
        let telemetry = collector.snapshot(cacheBytes: 10, totalWallSeconds: 1)

        XCTAssertEqual(telemetry.visionRequestCount, 2)
        XCTAssertEqual(telemetry.independentVisionRequestCount, 1)
        XCTAssertEqual(telemetry.forcedContextVisionRequestCount, 1)
        XCTAssertEqual(telemetry.visionSeconds, 0.3, accuracy: 1e-12)
        XCTAssertEqual(telemetry.cacheBytes, 10)
    }

    func testCancellationStopsPreparedAnalysis() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let token = CutAnalysisCancellationToken()
        token.cancel()
        do {
            _ = try await analyzer.analyze(
                prepared: syntheticCache(),
                level: CutAnalysisLevel(rawValue: 0)!,
                cancellationToken: token
            )
            XCTFail("expected cancellation")
        } catch {
            XCTAssertEqual(error as? CutAnalysisError, .cancelled)
        }
    }

    func testCancellationFromResolvedCallbackPreventsSuccessfulCompletion() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let token = CutAnalysisCancellationToken()

        do {
            _ = try await analyzer.analyze(
                prepared: syntheticCache(),
                level: CutAnalysisLevel(rawValue: 10)!,
                boundaryResolved: { _, _ in token.cancel() },
                cancellationToken: token
            )
            XCTFail("expected callback cancellation")
        } catch {
            XCTAssertEqual(error as? CutAnalysisError, .cancelled)
        }
    }

    func testCancellationInterruptsLongGradualTransitionScan() throws {
        let token = CutAnalysisCancellationToken()
        let base = syntheticCache().frames[0]
        let frames = Array(repeating: base, count: 30_000)
        let edgeFlowEvidence = Array(
            repeating: DenseEdgeFlowEvidence.zero,
            count: frames.count - 1
        )
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.005) {
            token.cancel()
        }

        XCTAssertThrowsError(
            try GradualTransitionDetector.detect(
                in: frames,
                edgeFlowEvidence: edgeFlowEvidence,
                cancellationToken: token
            )
        ) { error in
            XCTAssertEqual(error as? CutAnalysisError, .cancelled)
        }
    }

    func testRecoveryDiagnosticsCanSkipGradualScanWithoutChangingRecoveryEvidence() throws {
        let analyzer = try TaptionCutAnalyzer()
        let cache = syntheticCache()
        let full = try analyzer.transitionDiagnostics(prepared: cache)
        let recovery = try analyzer.transitionDiagnostics(
            prepared: cache,
            includesGradualTransitions: false
        )

        XCTAssertEqual(recovery.count, full.count)
        for (bounded, complete) in zip(recovery, full) {
            XCTAssertEqual(bounded.frame, complete.frame)
            XCTAssertEqual(bounded.hard, complete.hard)
            XCTAssertEqual(bounded.structural, complete.structural)
            XCTAssertEqual(bounded.localChange, complete.localChange)
            XCTAssertEqual(bounded.edgeFlowImpulseScore, complete.edgeFlowImpulseScore)
            XCTAssertEqual(
                bounded.edgeFlowRegionalTopologySupport,
                complete.edgeFlowRegionalTopologySupport
            )
            XCTAssertEqual(
                bounded.edgeFlowRegionalTrajectorySupport,
                complete.edgeFlowRegionalTrajectorySupport
            )
            XCTAssertEqual(bounded.gradualTransition, 0)
        }
    }

    func testRecoveryDiagnosticsRejectLevelQualifiedCacheWithoutExplicitOptIn() throws {
        let analyzer = try TaptionCutAnalyzer()
        let cache = syntheticCache(
            preparedLevel: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )

        XCTAssertThrowsError(try analyzer.transitionDiagnostics(prepared: cache)) { error in
            XCTAssertEqual(
                error as? CutAnalysisError,
                .insufficientFeatureCache(preparedLevel: -10, requestedLevel: 10)
            )
        }

        XCTAssertNoThrow(
            try analyzer.incompleteTransitionDiagnosticsForEvaluation(
                prepared: cache,
                includesGradualTransitions: true
            )
        )
    }

    func testBoundaryTimeIsQuantizedFromFrameTruth() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let result = try await analyzer.analyze(
            prepared: syntheticCache(presentationOffset: 0.01),
            level: CutAnalysisLevel(rawValue: 10)!
        )

        XCTAssertFalse(result.boundaries.isEmpty)
        for boundary in result.boundaries {
            XCTAssertEqual(
                boundary.timeSeconds,
                Double(boundary.frame) / result.sourceFPS,
                accuracy: 1e-12
            )
        }
    }

    func testGradualTransitionProgressIsMonotonicAndCompletes() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let recorder = CutProgressRecorder()

        _ = try await analyzer.analyze(
            prepared: syntheticCache(),
            level: CutAnalysisLevel(rawValue: 10)!,
            progress: { progress in
                if progress.stage == .gradualTransitions {
                    recorder.append(progress.fractionCompleted)
                }
            }
        )

        let fractions = recorder.values
        XCTAssertFalse(fractions.isEmpty)
        XCTAssertEqual(fractions.last, 1)
        for pair in zip(fractions, fractions.dropFirst()) {
            XCTAssertLessThanOrEqual(pair.0, pair.1)
        }
    }

    func testCancellationInterruptsLongTransitionMetricConstruction() {
        let token = CutAnalysisCancellationToken()
        let base = syntheticCache().frames[0]
        let frames = Array(repeating: base, count: 10_000)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.005) {
            token.cancel()
        }

        XCTAssertThrowsError(
            try CutBoundaryDetector.makeTransitionMetrics(
                for: frames,
                cancellationToken: token
            )
        ) { error in
            XCTAssertEqual(error as? CutAnalysisError, .cancelled)
        }
    }

    func testLevelSpecificCacheCannotBeReusedAtAnotherLevel() async throws {
        let analyzer = try TaptionCutAnalyzer()
        let preparedLevel = CutAnalysisLevel(rawValue: -10)!
        let cache = syntheticCache(preparedLevel: preparedLevel)
        do {
            _ = try await analyzer.analyze(
                prepared: cache,
                level: CutAnalysisLevel(rawValue: -9)!
            )
            XCTFail("expected cache-level rejection")
        } catch {
            XCTAssertEqual(
                error as? CutAnalysisError,
                .insufficientFeatureCache(preparedLevel: -10, requestedLevel: -9)
            )
        }
    }

    private func syntheticCache(
        preparedLevel: CutAnalysisLevel? = nil,
        presentationOffset: Double = 0
    ) -> CutAnalysisFeatureCache {
        let cuts: [Int: Float] = [0: 0.05, 10: 0.95, 20: 0.15, 30: 0.85]
        var current: Float = 0.05
        var features: [CutFrameFeature] = []
        for frame in 0 ..< 40 {
            if let replacement = cuts[frame] { current = replacement }
            let bin = min(15, Int(current * 16))
            var lumaHistogram = Array(repeating: Float.zero, count: 16)
            lumaHistogram[bin] = 1
            var chromaHistogram = Array(repeating: Float.zero, count: 16)
            let chromaBin = current > 0.5 ? 7 : 0
            chromaHistogram[chromaBin] = 1
            chromaHistogram[8 + chromaBin] = 1
            features.append(
                CutFrameFeature(
                    frame: frame,
                    presentationSeconds: Double(frame) / 30 + presentationOffset,
                    meanLuma: current,
                    edgeEnergy: current > 0.5 ? 0.8 : 0.05,
                    lumaHistogram: lumaHistogram,
                    chromaHistogram: chromaHistogram,
                    spatialLuma: Array(repeating: current, count: 64),
                    detailLuma: Array(repeating: UInt8(clamping: Int(current * 255)), count: 576),
                    faceLuma: Array(repeating: UInt8(clamping: Int(current * 255)), count: 1_728),
                    verificationLumaHistogram: lumaHistogram,
                    verificationChromaHistogram: chromaHistogram,
                    verificationEdgeEnergy: current > 0.5 ? 0.8 : 0.05,
                    centralSkinRatio: current > 0.5 ? 0.6 : 0.05,
                    subjectCenterX: current,
                    subjectCenterY: 0.5,
                    subjectSpreadX: 0.05,
                    subjectSpreadY: 0.08
                )
            )
        }
        var edgeFlowEvidence = Array(
            repeating: DenseEdgeFlowEvidence.zero,
            count: features.count - 1
        )
        for boundaryFrame in [10, 20, 30] {
            edgeFlowEvidence[boundaryFrame - 1] = DenseEdgeFlowEvidence(
                edgeWarpFailure: 0.80,
                badTileFraction: 0.80,
                flowTemporalInnovationSupport: 0.80,
                globalVectorDelta: 1.50,
                edgeSupport: 0.50
            )
        }
        return CutAnalysisFeatureCache(
            sourceFPS: 30,
            totalFrames: features.count,
            durationSeconds: Double(features.count) / 30,
            decodeSeconds: 0.01,
            featureExtractionSeconds: 0.005,
            preparedLevel: preparedLevel,
            frames: features,
            edgeFlowEvidence: edgeFlowEvidence
        )
    }
}

private actor BoundaryRecorder {
    private(set) var values: [(frame: Int, index: Int)] = []

    func append(frame: Int, index: Int) {
        values.append((frame, index))
    }
}

private final class CutProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Double] = []

    var values: [Double] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ value: Double) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }
}
