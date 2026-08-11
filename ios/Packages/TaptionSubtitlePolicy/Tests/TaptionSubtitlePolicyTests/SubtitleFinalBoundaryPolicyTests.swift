import Testing
@testable import TaptionSubtitlePolicy

@Suite struct SubtitleFinalBoundaryPolicyTests {
    private func candidate(
        id: String = "candidate",
        status: SubtitleBoundaryModelStatus = .value,
        frame: Int? = 39,
        confidence: Double? = 0.9,
        strategyID: String = "fixture.boundary",
        purpose: String = SubtitleFinalBoundaryPolicy.boundaryModelPurpose,
        sourceFPS: Double? = 30,
        offline: Bool = true,
        artifactSHA256: String = String(repeating: "a", count: 64),
        codeLicense: String = "MIT",
        modelLicense: String = "MIT"
    ) -> SubtitleBoundaryModelCandidate {
        SubtitleBoundaryModelCandidate(
            id: id,
            status: status,
            boundaryFrame: frame,
            confidence: confidence,
            strategyID: strategyID,
            strategyVersion: "1",
            purpose: purpose,
            sourceFPS: sourceFPS,
            timingDomain: SubtitleFinalBoundaryPolicy.canonicalTimingDomain,
            offline: offline,
            components: [
                SubtitleBoundaryModelComponent(
                    engineID: "fixture.engine",
                    engineVersion: "1",
                    modelID: "fixture.model",
                    modelVersion: "1",
                    artifactSHA256: artifactSHA256,
                    codeLicense: codeLicense,
                    modelLicense: modelLicense
                )
            ]
        )
    }

    @Test func noModelUsesDeterministicIntegerThirtySeventyRatio() throws {
        let even = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 42,
            sourceFPS: 30,
            candidates: []
        ))
        #expect(even.boundaryFrame == 33)
        #expect(even.source == .vadRatioFallback)
        #expect(even.modelStatus == .notRun)

        let odd = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 41,
            sourceFPS: 30,
            candidates: []
        ))
        #expect(odd.boundaryFrame == 33)
    }

    @Test func highestConfidenceVerifiedLocalCandidateWinsDeterministically() throws {
        let result = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 42,
            sourceFPS: 30,
            candidates: [
                candidate(id: "low", frame: 34, confidence: 0.7, strategyID: "z"),
                candidate(id: "high", frame: 39, confidence: 0.9, strategyID: "b"),
                candidate(id: "tie", frame: 38, confidence: 0.9, strategyID: "a")
            ]
        ))

        #expect(result.boundaryFrame == 38)
        #expect(result.source == .boundaryModel)
        #expect(result.modelStatus == .value)
        #expect(result.selectedCandidateID == "tie")
        #expect(result.modelStrategyID == "a")
        #expect(result.confidence == 0.9)
    }

    @Test func restrictedOrUnverifiedCandidateFailsClosedToThirtySeventyRatio() throws {
        let blocked = [
            candidate(codeLicense: "AGPL-3.0"),
            candidate(modelLicense: "GPL-3.0"),
            candidate(modelLicense: "LGPL-3.0"),
            candidate(modelLicense: "CC-BY-NC-4.0"),
            candidate(codeLicense: "commercial-approval-pending"),
            candidate(artifactSHA256: "unverified"),
            candidate(confidence: nil),
            candidate(purpose: "wrong_purpose"),
            candidate(sourceFPS: 29.97),
            candidate(offline: false)
        ]

        for value in blocked {
            let result = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
                leftEndFrame: 30,
                rightStartFrame: 42,
                sourceFPS: 30,
                candidates: [value]
            ))
            #expect(result.boundaryFrame == 33)
            #expect(result.source == .vadRatioFallback)
            #expect(result.modelStatus == .invalid)
        }
    }

    @Test func unavailableAndCancelledStatusesRemainExplicit() throws {
        let unavailable = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 42,
            sourceFPS: 30,
            candidates: [candidate(status: .unavailable, frame: nil)]
        ))
        #expect(unavailable.modelStatus == .unavailable)

        let cancelled = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 42,
            sourceFPS: 30,
            candidates: [
                candidate(status: .unavailable, frame: nil),
                candidate(status: .cancelled, frame: nil)
            ]
        ))
        #expect(cancelled.modelStatus == .cancelled)
    }

    @Test func exactCutOverrideIsNearestInsideOriginalGapAndTiesChooseLowerFrame() {
        #expect(SubtitleFinalBoundaryPolicy.exactCutOverride(
            provisionalBoundaryFrame: 36,
            leftEndFrame: 30,
            rightStartFrame: 42,
            exactCutFrames: [29, 34, 38, 43]
        ) == 34)
        #expect(SubtitleFinalBoundaryPolicy.exactCutOverride(
            provisionalBoundaryFrame: 39,
            leftEndFrame: 30,
            rightStartFrame: 42,
            exactCutFrames: [41]
        ) == 41)
        #expect(SubtitleFinalBoundaryPolicy.exactCutOverride(
            provisionalBoundaryFrame: 36,
            leftEndFrame: 30,
            rightStartFrame: 42,
            exactCutFrames: [29, 43]
        ) == nil)
        #expect(SubtitleFinalBoundaryPolicy.exactCutOverride(
            provisionalBoundaryFrame: 30,
            leftEndFrame: 30,
            rightStartFrame: 42,
            exactCutFrames: [30]
        ) == nil)
    }

    @Test func smallestGapUsesOneFrameMinimumAndInvalidModelFallsBack() throws {
        let oneFrame = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 31,
            sourceFPS: 30,
            candidates: []
        ))
        #expect(oneFrame.boundaryFrame == 31)
        #expect(oneFrame.source == .vadRatioFallback)

        let modelAtLeftEdge = SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 42,
            sourceFPS: 30,
            candidates: [candidate(frame: 30)]
        )
        #expect(modelAtLeftEdge?.source == .vadRatioFallback)
        #expect(modelAtLeftEdge?.boundaryFrame == 33)
        #expect(modelAtLeftEdge?.modelStatus == .invalid)
    }

    @Test func thirtySeventyRatioIsOverflowSafeAcrossTheFullFrameDomain() throws {
        let result = try #require(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 0,
            rightStartFrame: Int.max,
            sourceFPS: 30,
            candidates: []
        ))
        let expected = (Int.max / 10) * 3 + ((Int.max % 10) * 3) / 10

        #expect(result.boundaryFrame == expected)
        #expect(result.source == .vadRatioFallback)
    }

    @Test func invalidFrameDomainHasNoResolution() {
        #expect(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 42,
            rightStartFrame: 30,
            sourceFPS: 30,
            candidates: []
        ) == nil)
        #expect(SubtitleFinalBoundaryPolicy.provisionalResolution(
            leftEndFrame: 30,
            rightStartFrame: 42,
            sourceFPS: .nan,
            candidates: []
        ) == nil)
        #expect(SubtitleFinalBoundaryPolicy.exactCutOverride(
            provisionalBoundaryFrame: 0,
            leftEndFrame: -1,
            rightStartFrame: 42,
            exactCutFrames: [30]
        ) == nil)
    }
}
