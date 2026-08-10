import XCTest
@testable import TaptionCutAnalysisKit

final class FlowCandidateNominatorTests: XCTestCase {
    func testMinusTenNominatesOnlyObviousEdgeTopologyDifference() throws {
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )

        XCTAssertFalse(
            nominator.requiresOpticalFlow(
                edgeEvidence: evidence(score: 0.41),
                transitionOrdinal: 63
            )
        )
        XCTAssertTrue(
            nominator.requiresOpticalFlow(
                edgeEvidence: evidence(score: 0.80),
                transitionOrdinal: 63
            )
        )
    }

    func testSparseOrMissingEdgesCannotNominateByAppearanceProxy() throws {
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 0))
        )
        let sparse = CutCheapEdgeEvidence(
            warpFailure: 1,
            changedTileFraction: 1,
            edgeSupport: 0.005
        )

        XCTAssertFalse(
            nominator.requiresOpticalFlow(
                edgeEvidence: sparse,
                transitionOrdinal: 63
            )
        )
    }

    func testSubtleEdgeBreakIsNominatedOnlyAtHigherSensitivity() throws {
        let low = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: -10))
        )
        let high = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 9))
        )
        let subtle = evidence(score: 0.08)

        XCTAssertFalse(low.requiresOpticalFlow(edgeEvidence: subtle, transitionOrdinal: 63))
        XCTAssertTrue(high.requiresOpticalFlow(edgeEvidence: subtle, transitionOrdinal: 63))
    }

    func testPlusTenEvaluatesEveryAdjacentPairIncludingGradualSteps() throws {
        let nominator = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 10))
        )
        let edgeStable = evidence(score: 0)

        for ordinal in 0 ..< 256 {
            XCTAssertTrue(
                nominator.requiresOpticalFlow(
                    edgeEvidence: edgeStable,
                    transitionOrdinal: ordinal
                ),
                "missing adjacent pair \(ordinal)"
            )
        }
    }

    func testAllTwentyOneLevelsHaveStrictlyNestedVisionWork() {
        let edgeStable = evidence(score: 0)
        let pairOrdinals = Array(0 ..< 64)
        let requiredSets = CutAnalysisLevel.allCases.map { level in
            let nominator = CutFlowCandidateNominator(level: level)
            return Set(pairOrdinals.filter {
                nominator.requiresOpticalFlow(
                    edgeEvidence: edgeStable,
                    transitionOrdinal: $0
                )
            })
        }

        for index in 1 ..< requiredSets.count {
            XCTAssertTrue(
                requiredSets[index - 1].isStrictSubset(of: requiredSets[index]),
                "levels \(CutAnalysisLevel.allCases[index - 1].rawValue) and "
                    + "\(CutAnalysisLevel.allCases[index].rawValue) are not strict subsets"
            )
        }
        for (rank, required) in requiredSets.enumerated() {
            let linearTarget = Double(rank) * Double(pairOrdinals.count) / 20
            XCTAssertEqual(
                Double(required.count),
                linearTarget,
                accuracy: 0.5,
                "rank \(rank) is not approximately linear"
            )
        }
        XCTAssertEqual(requiredSets.first?.count, 0)
        XCTAssertEqual(requiredSets.last?.count, pairOrdinals.count)
    }

    func testSuppliedTotalFrameMismatchFailsClosed() {
        XCTAssertNoThrow(
            try CutDecodedFrameExtent.validateAgainstSuppliedTotal(
                frame: 99,
                suppliedTotalFrames: 100
            )
        )
        XCTAssertThrowsError(
            try CutDecodedFrameExtent.validateAgainstSuppliedTotal(
                frame: 100,
                suppliedTotalFrames: 100
            )
        ) { error in
            guard case let CutAnalysisError.decodeFailed(message) = error else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertTrue(message.contains("frame index 100"))
            XCTAssertTrue(message.contains("frame count 100"))
        }
    }

    private func evidence(score: Float) -> CutCheapEdgeEvidence {
        CutCheapEdgeEvidence(
            warpFailure: score,
            changedTileFraction: score,
            edgeSupport: 0.50
        )
    }
}
