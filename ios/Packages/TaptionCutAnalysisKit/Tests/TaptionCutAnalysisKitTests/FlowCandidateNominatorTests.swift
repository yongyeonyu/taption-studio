import XCTest
@_spi(Tuning) @testable import TaptionCutAnalysisKit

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

    /// v1.4.0: an edge-stable pair reaches Vision only at +10; positional
    /// cadence sampling no longer manufactures level-proportional work.
    func testV140EdgeStablePairsReachVisionOnlyAtPlusTen() {
        let edgeStable = evidence(score: 0)
        for level in CutAnalysisLevel.allCases {
            let nominator = CutFlowCandidateNominator(level: level)
            let nominated = (0 ..< 64).filter {
                nominator.requiresOpticalFlow(edgeEvidence: edgeStable, transitionOrdinal: $0)
            }
            XCTAssertEqual(nominated.count, level.rawValue == 10 ? 64 : 0, "level \(level.rawValue)")
        }
    }

    /// v1.4.0 fast tier: -10...-2 share the 0.60 edge prefilter; -1 resumes
    /// the linear schedule, so nominations remain nested by level.
    func testV140FastTierPrefilterIsNestedAndOnlyRaisesLowLevels() throws {
        let scores: [Float] = [0.25, 0.42, 0.59, 0.60, 0.73, 0.95]
        var previous: Set<Float> = []
        for level in CutAnalysisLevel.allCases {
            let nominator = CutFlowCandidateNominator(level: level)
            let nominated = Set(scores.filter {
                nominator.requiresOpticalFlow(edgeEvidence: evidence(score: $0), transitionOrdinal: 1)
            })
            XCTAssertTrue(previous.isSubset(of: nominated), "level \(level.rawValue) lost a pair")
            previous = nominated
        }
        let minusTwo = CutFlowCandidateNominator(level: try XCTUnwrap(CutAnalysisLevel(rawValue: -2)))
        XCTAssertFalse(minusTwo.requiresOpticalFlow(edgeEvidence: evidence(score: 0.59), transitionOrdinal: 1))
        XCTAssertTrue(minusTwo.requiresOpticalFlow(edgeEvidence: evidence(score: 0.60), transitionOrdinal: 1))
        let minusOne = CutFlowCandidateNominator(level: try XCTUnwrap(CutAnalysisLevel(rawValue: -1)))
        XCTAssertTrue(minusOne.requiresOpticalFlow(edgeEvidence: evidence(score: 0.25), transitionOrdinal: 1))
    }

    func testLegacyV134CadenceGivesStrictlyNestedVisionWork() {
        let edgeStable = evidence(score: 0)
        let pairOrdinals = Array(0 ..< 64)
        let requiredSets = CutAnalysisLevel.allCases.map { level in
            let nominator = CutFlowCandidateNominator(level: level, options: .legacyV134)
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
