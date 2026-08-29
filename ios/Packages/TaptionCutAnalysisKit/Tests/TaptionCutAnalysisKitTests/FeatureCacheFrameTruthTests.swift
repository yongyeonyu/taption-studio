import XCTest
@testable import TaptionCutAnalysisKit

final class FeatureCacheFrameTruthTests: XCTestCase {
    func testFrameIndexQuantizationFailsClosedBeforeIntegerOverflow() throws {
        XCTAssertEqual(
            try CutAnalysisFeatureDecoder.estimatedFrameCount(
                durationSeconds: 3,
                sourceFPS: 60_000.0 / 1_001.0
            ),
            180
        )
        XCTAssertEqual(
            try CutAnalysisFeatureDecoder.quantizedFrame(
                relativeTime: 1_001.0 * 90 / 60_000.0,
                sourceFPS: 60_000.0 / 1_001.0
            ),
            90
        )
        XCTAssertThrowsError(
            try CutAnalysisFeatureDecoder.estimatedFrameCount(
                durationSeconds: .greatestFiniteMagnitude,
                sourceFPS: 240
            )
        )
        XCTAssertThrowsError(
            try CutAnalysisFeatureDecoder.quantizedFrame(
                relativeTime: .greatestFiniteMagnitude,
                sourceFPS: 240
            )
        )
    }

    func testTrackedSubjectTieBreakIsDeterministic() {
        let left = (48 ... 51).map { (x: 58, y: $0) }
        let right = (48 ... 51).map { (x: 70, y: $0) }
        let input = Array(zip(left, right).flatMap { [$0.1, $0.0] }.reversed())

        for _ in 0 ..< 20 {
            let selected = CutFrameFeatureExtractor.trackedSubjectComponent(
                from: input,
                sampleWidth: 128,
                sampleHeight: 72
            )
            XCTAssertEqual(selected.count, left.count)
            XCTAssertTrue(selected.allSatisfy { $0.x == 58 })
        }
    }

    func testPendingSingletonFlushesFirstFrameExactlyOnce() throws {
        var pending = CutDecodedFramePending<String>()

        guard case .held = pending.ingest(frame: 4, value: "only") else {
            return XCTFail("the first decoded frame must remain pending")
        }
        let flushed = try XCTUnwrap(pending.flush())
        XCTAssertEqual(flushed.frame, 4)
        XCTAssertEqual(flushed.value, "only")
        XCTAssertEqual(flushed.missingFrameCountBefore, 0)
        XCTAssertNil(pending.flush())
    }

    func testDuplicatePTSLastSampleWinsWithoutChangingGapOrFlowOrder() throws {
        var pending = CutDecodedFramePending<String>()

        guard case .held = pending.ingest(frame: 4, value: "first-4") else {
            return XCTFail("expected the first frame to be held")
        }
        guard case .replaced = pending.ingest(frame: 4, value: "last-4") else {
            return XCTFail("expected duplicate PTS replacement")
        }
        let firstCommitted: CutDecodedFramePending<String>.Entry
        switch pending.ingest(frame: 7, value: "first-7") {
        case let .committed(entry):
            firstCommitted = entry
        default:
            return XCTFail("a distinct PTS must commit its predecessor")
        }
        XCTAssertEqual(firstCommitted.frame, 4)
        XCTAssertEqual(firstCommitted.value, "last-4")
        XCTAssertEqual(firstCommitted.missingFrameCountBefore, 0)
        XCTAssertEqual(pending.pending?.missingFrameCountBefore, 2)

        guard case .replaced = pending.ingest(frame: 7, value: "last-7") else {
            return XCTFail("expected the last sample at a duplicate PTS to win")
        }
        guard case .ignoredOutOfOrder = pending.ingest(frame: 6, value: "late-6") else {
            return XCTFail("an out-of-order PTS must not disturb pending truth")
        }
        XCTAssertEqual(pending.pending?.frame, 7)
        XCTAssertEqual(pending.pending?.value, "last-7")
        XCTAssertEqual(pending.pending?.missingFrameCountBefore, 2)

        let secondCommitted: CutDecodedFramePending<String>.Entry
        switch pending.ingest(frame: 8, value: "last-8") {
        case let .committed(entry):
            secondCommitted = entry
        default:
            return XCTFail("the next distinct PTS must commit the pending winner")
        }
        XCTAssertEqual(secondCommitted.frame, 7)
        XCTAssertEqual(secondCommitted.value, "last-7")
        XCTAssertEqual(secondCommitted.missingFrameCountBefore, 2)

        let finalCommitted = try XCTUnwrap(pending.flush())
        XCTAssertEqual(finalCommitted.frame, 8)
        XCTAssertEqual(finalCommitted.value, "last-8")
        XCTAssertEqual(finalCommitted.missingFrameCountBefore, 0)
        XCTAssertNil(pending.flush())
    }

    func testColdFeaturePlanCostGrowsAndSharedTuneMatchesPlusTen() throws {
        let plans = CutAnalysisLevel.allCases.map(CutFeaturePlan.init(level:))
        let sampleCounts = plans.map { $0.verificationWidth * $0.verificationHeight }
        for pair in zip(sampleCounts, sampleCounts.dropFirst()) {
            XCTAssertLessThan(pair.0, pair.1)
        }
        XCTAssertEqual(plans.last?.verificationWidth, 256)
        XCTAssertEqual(plans.last?.verificationHeight, 144)

        let minusTen = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -10).map(CutFeaturePlan.init(level:))
        )
        XCTAssertTrue(minusTen.includesChroma)
        XCTAssertFalse(minusTen.includesDetail)
        XCTAssertFalse(minusTen.includesMotionTracking)
        XCTAssertFalse(minusTen.includesSkinCandidate)

        let minusThree = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -3).map(CutFeaturePlan.init(level:))
        )
        XCTAssertFalse(minusThree.includesDetail)
        XCTAssertFalse(minusThree.includesMotionTracking)
        XCTAssertFalse(minusThree.includesSkinCandidate)

        let minusTwo = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -2).map(CutFeaturePlan.init(level:))
        )
        XCTAssertFalse(minusTwo.includesDetail)
        XCTAssertTrue(minusTwo.includesMotionTracking)
        XCTAssertTrue(minusTwo.includesSkinCandidate)

        let minusOne = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -1).map(CutFeaturePlan.init(level:))
        )
        XCTAssertTrue(minusOne.includesDetail)
        XCTAssertTrue(minusOne.includesMotionTracking)
        XCTAssertTrue(minusOne.includesSkinCandidate)

        let plusTen = try XCTUnwrap(plans.last)
        let sharedTune = CutFeaturePlan(level: nil)
        XCTAssertEqual(sharedTune.sampleWidth, plusTen.sampleWidth)
        XCTAssertEqual(sharedTune.sampleHeight, plusTen.sampleHeight)
        XCTAssertEqual(sharedTune.verificationWidth, plusTen.verificationWidth)
        XCTAssertEqual(sharedTune.verificationHeight, plusTen.verificationHeight)
        XCTAssertEqual(sharedTune.includesChroma, plusTen.includesChroma)
        XCTAssertEqual(sharedTune.includesDetail, plusTen.includesDetail)
        XCTAssertEqual(sharedTune.includesMotionTracking, plusTen.includesMotionTracking)
        XCTAssertEqual(sharedTune.includesSkinCandidate, plusTen.includesSkinCandidate)
    }
}
