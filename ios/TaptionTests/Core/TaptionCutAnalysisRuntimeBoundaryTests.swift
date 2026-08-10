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
