import Foundation
import TaptionCutAnalysisKit
import Testing
@testable import Taption

/// Mechanical integration boundary for the sealed cut-analysis runtimes.
/// v1.0 remains an immutable retained artifact while explicit app analysis
/// selects v1.1. Automatic prescan and concurrent Auto Caption keep their
/// separate app-owned detectors.
struct TaptionCutAnalysisRuntimeBoundaryTests {
    @Test func projectReferencesOnlyV1_1RuntimeAsActiveProduct() throws {
        let project = try Self.sourceText("taption.xcodeproj/project.pbxproj")
        #expect(
            project.contains(
                "relativePath = Packages/TaptionCutAnalysisRuntimeV1_1;"
            )
        )
        #expect(
            !project.contains(
                "relativePath = Packages/TaptionCutAnalysisRuntime;"
            )
        )
    }

    @Test func explicitAdapterUsesV1_1WhileAutomaticRoutesStayBounded() throws {
        let manual = try Self.sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        #expect(manual.contains("import TaptionCutAnalysisKit"))
        #expect(manual.contains("let analyzer = try TaptionCutAnalyzer()"))
        #expect(manual.contains("let cache = try await analyzer.prepare("))
        #expect(manual.contains("try analyzer.transitionDiagnostics("))
        #expect(manual.contains("CutAnalysisLevel(validating: precisionStep)"))
        #expect(manual.contains("if !intent.usesSealedV1_1Runtime"))
        #expect(manual.contains("VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts("))
        #expect(manual.contains("intent: .automaticConcurrent") == false)

        let prescan = try Self.sourceText(
            "Taption/UI/Release/ContentViewModel+MediaCutBoundaryPrescan.swift"
        )
        #expect(prescan.contains("VideoCutBoundaryBackgroundDetector.detect("))
        #expect(prescan.contains("maximumSampleCount:"))
        #expect(!prescan.contains("TaptionCutAnalyzer"))
    }

    @Test func zeroCandidateRecoveryRequiresACompleteSealedDecode() {
        #expect(VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
            candidateCount: 0,
            decodedFrameCount: 236,
            totalFrames: 236
        ))
        #expect(!VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
            candidateCount: 1,
            decodedFrameCount: 236,
            totalFrames: 236
        ))
        #expect(!VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
            candidateCount: 0,
            decodedFrameCount: 100,
            totalFrames: 236
        ))
        #expect(!VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
            candidateCount: 0,
            decodedFrameCount: 224,
            totalFrames: 236
        ))
        #expect(VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
            candidateCount: 0,
            decodedFrameCount: 225,
            totalFrames: 236
        ))
        #expect(VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
            candidateCount: 1,
            decodedFrameCount: 236,
            totalFrames: 236,
            unexplainedTransitionPeakCount: 1
        ))
        #expect(!VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
            candidateCount: 1,
            decodedFrameCount: 236,
            totalFrames: 236,
            unexplainedTransitionPeakCount: 0
        ))
    }

    @Test func preciseRecoveryAdmitsTheAttachedRedGreenHardPeakWithoutRelaxingDetection() {
        #expect(VideoClipAnalysisZeroCandidateRecoveryPolicy.qualifiesForPreciseRecovery(
            hardScore: 0.411_794_247_693_906_16,
            strongestOtherScore: 0.077_663_390_972_497_5
        ))
        #expect(!VideoClipAnalysisZeroCandidateRecoveryPolicy.qualifiesForPreciseRecovery(
            hardScore: 0.349,
            strongestOtherScore: 0.549
        ))
        #expect(VideoClipAnalysisZeroCandidateRecoveryPolicy.qualifiesForPreciseRecovery(
            hardScore: 0.1,
            strongestOtherScore: 0.55
        ))
    }

    @Test func immutableV1_0DistributionRemainsPresentBesideV1_1() {
        let fileManager = FileManager.default
        for relativePath in [
            "Packages/TaptionCutAnalysisRuntime/Package.swift",
            "Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.xcframework/Info.plist",
            "Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.binary.sha256",
            "Packages/TaptionCutAnalysisRuntimeV1_1/Package.swift",
            "Packages/TaptionCutAnalysisRuntimeV1_1/TaptionCutAnalysisKit.xcframework/Info.plist",
            "Packages/TaptionCutAnalysisRuntimeV1_1/TaptionCutAnalysisKit.binary.sha256"
        ] {
            #expect(
                fileManager.fileExists(
                    atPath: Self.iosRootURL.appendingPathComponent(relativePath).path
                ),
                "missing sealed cut-analysis artifact: \(relativePath)"
            )
        }
    }

    @Test func sealedRuntimeProgressMapsStageLocalFractionsMonotonically() {
        let samples: [CutAnalysisProgress] = [
            .init(stage: .preparing, completedUnits: 0, totalUnits: 1),
            .init(stage: .decoding, completedUnits: 1, totalUnits: 2),
            .init(stage: .decoding, completedUnits: 2, totalUnits: 2),
            .init(stage: .hardCuts, completedUnits: 0, totalUnits: 10),
            .init(stage: .structuralCuts, completedUnits: 0, totalUnits: 10),
            .init(stage: .localChanges, completedUnits: 0, totalUnits: 10),
            .init(stage: .motionJumps, completedUnits: 0, totalUnits: 10),
            .init(stage: .faceCandidates, completedUnits: 0, totalUnits: 10),
            .init(stage: .gradualTransitions, completedUnits: 0, totalUnits: 10),
            .init(stage: .refining, completedUnits: 0, totalUnits: 10),
            .init(stage: .complete, completedUnits: 0, totalUnits: 0)
        ]
        let mapped = samples.map(VideoClipAnalysisProgressMapper.overallFraction(for:))

        #expect(mapped == mapped.sorted())
        #expect(mapped.first == 0)
        #expect(mapped.last == 1)
    }

    @Test func cutAnalysisETAWaitsForEvidenceThenReturnsABoundedRange() throws {
        let progress = CutAnalysisProgress(
            stage: .decoding,
            completedUnits: 250,
            totalUnits: 1_000
        )
        let early = VideoClipAnalysisProgressEstimator.detail(
            for: progress,
            precisionStep: 7,
            totalFrames: 1_000,
            elapsedSeconds: 2,
            minimumOverallFraction: 0
        )
        #expect(early.stage == .decoding)
        #expect(early.precisionStep == 7)
        #expect(early.completedUnits == 250)
        #expect(early.totalUnits == 1_000)
        #expect(!early.hasEstimatedRemainingRange)

        let sampled = VideoClipAnalysisProgressEstimator.detail(
            for: progress,
            precisionStep: 7,
            totalFrames: 1_000,
            elapsedSeconds: 10,
            minimumOverallFraction: 0
        )
        let lower = try #require(sampled.estimatedRemainingLowerSeconds)
        let upper = try #require(sampled.estimatedRemainingUpperSeconds)
        #expect(lower > 0)
        #expect(upper > lower)
        #expect(sampled.overallFraction > 0.17)
        #expect(sampled.overallFraction < 0.18)

        let monotonic = VideoClipAnalysisProgressEstimator.detail(
            for: progress,
            precisionStep: 7,
            totalFrames: 1_000,
            elapsedSeconds: 10,
            minimumOverallFraction: 0.8
        )
        #expect(monotonic.overallFraction == 0.8)
    }

    private static func sourceText(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRootURL.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
