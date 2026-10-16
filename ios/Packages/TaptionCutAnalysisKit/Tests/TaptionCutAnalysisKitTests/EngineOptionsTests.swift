import CoreGraphics
import XCTest
@_spi(Tuning) @testable import TaptionCutAnalysisKit

/// CUT015E engine knobs. Each knob removes one cost source; these tests pin
/// what the knob may and may not change.
final class EngineOptionsTests: XCTestCase {
    private let lean = CutAnalysisEngineOptions(
        verificationLattice: false,
        cadenceAudit: false,
        plusTenEveryPair: true,
        decodeMaximumLongSide: nil
    )

    func testWithoutCadenceOnlyEdgeEvidenceNominatesBelowPlusTen() throws {
        let stable = CutCheapEdgeEvidence(warpFailure: 0, changedTileFraction: 0, edgeSupport: 0.5)
        for raw in -10 ... 9 {
            let nominator = CutFlowCandidateNominator(
                level: try XCTUnwrap(CutAnalysisLevel(rawValue: raw)),
                options: lean
            )
            for ordinal in 0 ..< 128 {
                XCTAssertFalse(
                    nominator.requiresOpticalFlow(edgeEvidence: stable, transitionOrdinal: ordinal),
                    "level \(raw) nominated edge-stable pair \(ordinal) without cadence"
                )
            }
        }
        let plusTen = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 10)),
            options: lean
        )
        XCTAssertTrue(plusTen.requiresOpticalFlow(edgeEvidence: stable, transitionOrdinal: 3))
    }

    func testEdgeNominationStaysNestedWithoutCadence() throws {
        let scores: [Float] = [0, 0.03, 0.05, 0.1, 0.2, 0.3, 0.41, 0.42, 0.8]
        var previous: Set<Float> = []
        for level in CutAnalysisLevel.allCases {
            let nominator = CutFlowCandidateNominator(level: level, options: lean)
            let nominated = Set(scores.filter {
                nominator.requiresOpticalFlow(
                    edgeEvidence: CutCheapEdgeEvidence(
                        warpFailure: $0,
                        changedTileFraction: $0,
                        edgeSupport: 0.5
                    ),
                    transitionOrdinal: 7
                )
            })
            XCTAssertTrue(previous.isSubset(of: nominated), "level \(level.rawValue) lost a nomination")
            previous = nominated
        }
    }

    func testAtLevelKeepsThePolicy() throws {
        let stable = CutCheapEdgeEvidence(warpFailure: 0, changedTileFraction: 0, edgeSupport: 0.5)
        let base = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 10)),
            options: lean
        )
        let lowered = base.atLevel(try XCTUnwrap(CutAnalysisLevel(rawValue: 9)))
        // With the legacy cadence, ordinal 0 is an audit slot at +9.
        XCTAssertFalse(lowered.requiresOpticalFlow(edgeEvidence: stable, transitionOrdinal: 0))
        let legacy = CutFlowCandidateNominator(
            level: try XCTUnwrap(CutAnalysisLevel(rawValue: 9)),
            options: .legacyV134
        )
        XCTAssertTrue(legacy.requiresOpticalFlow(edgeEvidence: stable, transitionOrdinal: 0))
    }

    func testVerificationLatticeOffDoesNotDependOnLevel() throws {
        let low = CutFeaturePlan(level: CutAnalysisLevel(rawValue: -10), options: lean)
        let high = CutFeaturePlan(level: CutAnalysisLevel(rawValue: 10), options: lean)
        XCTAssertEqual(low.verificationWidth, 0)
        XCTAssertEqual(high.verificationWidth, 0)
        // The detector lattice and feature families are unchanged by the knob.
        let legacyHigh = CutFeaturePlan(level: CutAnalysisLevel(rawValue: 10), options: .legacyV134)
        XCTAssertEqual(high.sampleWidth, legacyHigh.sampleWidth)
        XCTAssertEqual(high.sampleHeight, legacyHigh.sampleHeight)
        XCTAssertEqual(high.includesDetail, legacyHigh.includesDetail)
        XCTAssertEqual(high.includesMotionTracking, legacyHigh.includesMotionTracking)
        XCTAssertGreaterThan(legacyHigh.verificationWidth, 0)
    }

    func testDecodedSizeKeepsAspectAndEvenDimensions() {
        XCTAssertNil(CutAnalysisFeatureDecoder.decodedSize(
            naturalSize: CGSize(width: 3840, height: 2160), maximumLongSide: nil))
        XCTAssertNil(CutAnalysisFeatureDecoder.decodedSize(
            naturalSize: CGSize(width: 640, height: 360), maximumLongSide: 960))
        let uhd = CutAnalysisFeatureDecoder.decodedSize(
            naturalSize: CGSize(width: 3840, height: 2160), maximumLongSide: 960)
        XCTAssertEqual(uhd?.width, 960)
        XCTAssertEqual(uhd?.height, 540)
        let portrait = CutAnalysisFeatureDecoder.decodedSize(
            naturalSize: CGSize(width: 1080, height: 1920), maximumLongSide: 960)
        XCTAssertEqual(portrait?.width, 540)
        XCTAssertEqual(portrait?.height, 960)
        let odd = CutAnalysisFeatureDecoder.decodedSize(
            naturalSize: CGSize(width: 4096, height: 2160), maximumLongSide: 1000)
        XCTAssertEqual(odd.map { $0.width % 2 }, 0)
        XCTAssertEqual(odd.map { $0.height % 2 }, 0)
    }
}
