import Foundation
import TaptionCutAnalysisKit
import Testing
@testable import Taption

/// Mechanical integration boundary for the canonical sealed cut-analysis runtime.
/// Explicit analysis uses the reusable all-level plan; concurrent Auto Caption
/// uses the measured-equivalent level-qualified plan. The lightweight import
/// prescan remains an app-owned detector.
struct TaptionCutAnalysisRuntimeBoundaryTests {
    @Test func photoIdentitySurvivesProgressiveSplitWithFractionalMediaTail() throws {
        let fps = 60_000.0 / 1_001
        let original = try #require(NLEMulticlipTimelinePlanner.appendedClips(
            after: [],
            mediaDrafts: [.init(
                sourceURL: URL(string: "ph:///11111111-1111-4111-8111-111111111111%2FL0%2F001"),
                displayName: "fractional-tail.mov",
                duration: 1_796.272,
                fps: fps,
                sourceSize: nil,
                kind: .video
            )],
            timelineFPS: fps
        ).first)
        #expect(original.sourceMediaFrameCount == 107_669)
        let sourceKey = try #require(NLEWaveformSourceIdentity.photoLibrary(for: original))
        guard case let .success(.cutAdded(result)) = NLESingleVideoTrackEditor.apply(
            .addCut(clipID: original.id, timelineFrame: 2_030, minimumSideFrames: 1),
            to: [original], timelineFPS: fps
        ) else {
            Issue.record("The valid source should split at its authored frame")
            return
        }
        #expect(result.clips.map(\.timelineStartFrame) == [0, 2_030])
        #expect(result.clips.last?.timelineEndFrame == 107_669)
        #expect(Set(result.clips.compactMap {
            NLEWaveformSourceIdentity.photoLibrary(for: $0)
        }) == [sourceKey])
        #expect(result.clips.allSatisfy {
            $0.sourceMediaDuration == original.sourceMediaDuration
        })
        var clips = result.clips
        for frame in [4_096, 8_192, 107_668] {
            let target = try #require(clips.first {
                $0.timelineStartFrame < frame && frame < $0.timelineEndFrame
            })
            guard case let .success(.cutAdded(next)) = NLESingleVideoTrackEditor.apply(
                .addCut(clipID: target.id, timelineFrame: frame, minimumSideFrames: 1),
                to: clips, timelineFPS: fps
            ) else {
                Issue.record("A repeated cut should retain its source")
                return
            }
            clips = next.clips
        }
        let restored = try JSONDecoder().decode(
            [AISSProjectMappedClip].self, from: JSONEncoder().encode(clips)
        )
        #expect(restored == clips)
        #expect(restored.map(\.timelineStartFrame) == [0, 2_030, 4_096, 8_192, 107_668])
        #expect(restored.last?.sourceEnd == original.sourceMediaDuration)
        #expect(restored.allSatisfy {
            NLEWaveformSourceIdentity.photoLibrary(for: $0) == sourceKey
                && $0.sourceInstanceID == original.sourceInstanceID
                && $0.sourceMediaFrameCount == 107_669
                && $0.fps == original.fps
        })
    }

    @Test func projectReferencesOnlyCanonicalRuntimeAsActiveProduct() throws {
        let project = try Self.sourceText("taption.xcodeproj/project.pbxproj")
        #expect(
            project.contains(
                "relativePath = Packages/TaptionCutAnalysisRuntime;"
            )
        )
        #expect(
            !project.contains(
                "relativePath = Packages/TaptionCutAnalysisRuntimeV1_1;"
            )
        )
    }

    @Test func concurrentAutoCaptionAndFastestManualTiersUseTheLevelQualifiedSealedPlan() {
        #expect(VideoClipAnalysisRunIntent.automaticConcurrent.usesLevelQualifiedSealedRuntime)
        #expect(!VideoClipAnalysisRunIntent.standaloneManual.usesLevelQualifiedSealedRuntime)
        #expect(!VideoClipAnalysisRunIntent.combinedExplicitStage.usesLevelQualifiedSealedRuntime)
        #expect(!VideoClipAnalysisRunIntent.deviceValidation.usesLevelQualifiedSealedRuntime)
        // CUT015E: every product step below the most sensitive one prepares
        // only its own engine level; the top step keeps the all-level cache
        // for recovery diagnostics.
        for raw in [-10, -8, -3, 0, 5, 6, 8] {
            #expect(VideoClipAnalysisFeaturePlanPolicy.usesLevelQualifiedCache(
                intent: .standaloneManual, rawPrecisionStep: raw
            ))
        }
        for raw in [9, 10] {
            #expect(!VideoClipAnalysisFeaturePlanPolicy.usesLevelQualifiedCache(
                intent: .standaloneManual, rawPrecisionStep: raw
            ))
            #expect(VideoClipAnalysisFeaturePlanPolicy.usesLevelQualifiedCache(
                intent: .automaticConcurrent, rawPrecisionStep: raw
            ))
        }
    }

    @Test func explicitAndConcurrentAdaptersUseTheirBoundedSealedRuntimePlans() throws {
        let manual = try Self.sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        #expect(manual.contains("import TaptionCutAnalysisKit"))
        #expect(manual.contains("let analyzer = try TaptionCutAnalyzer()"))
        #expect(manual.contains("VideoCutAnalysisWorkExecutor.run("))
        #expect(manual.contains("return try await analyzer.prepare("))
        #expect(manual.contains("try analyzer.transitionDiagnostics("))
        #expect(manual.contains("includesGradualTransitions: false"))
        #expect(manual.contains("recovery_full_no_gradual_runtime_v1_3"))
        #expect(manual.contains("CutAnalysisLevel(validating: precisionStep)"))
        #expect(manual.contains("usesLevelQualifiedSealedRuntime"))
        #expect(manual.contains("sealed_runtime_single_level"))
        #expect(manual.contains("source: source,\n                                    level: level,"))
        #expect(!manual.contains("if !intent.usesSealedRuntime"))
        #expect(manual.contains("VideoCutAnalysisWindowedRunner"))
        #expect(manual.contains(".recover("))
        let windowed = try Self.sourceText("Taption/Core/Release/Media/VideoCutAnalysisWindowedRunner.swift")
        #expect(windowed.contains("VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts("))
        #expect(manual.contains("intent: .automaticConcurrent") == false)
        #expect(manual.contains("case .backgroundCPUOvercommitted:"))
        #expect(manual.contains("errorCode: \"background_cpu_overcommitted\""))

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

    @Test func preciseRecoveryTreatsFrames89And91AsDriftFromTheExactFrame90() {
        #expect(VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRecoverTransitionPeak(
            at: 90,
            detectedFrames: [91, 180],
            totalFrames: 236
        ))
        #expect(VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRecoverTransitionPeak(
            at: 90,
            detectedFrames: [89, 180],
            totalFrames: 236
        ))
        #expect(!VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRecoverTransitionPeak(
            at: 90,
            detectedFrames: [90, 180],
            totalFrames: 236
        ))
    }

    @Test func preciseRecoveryReplacesOnlyTheLocalProvisionalFrame() {
        #expect(
            VideoClipAnalysisZeroCandidateRecoveryPolicy.reconciledConfirmedFrames(
                detectedFrames: [30, 91, 180, 220],
                recoveredFrames: [90, 180],
                totalFrames: 236
            ) == [30, 90, 180, 220]
        )
        #expect(
            VideoClipAnalysisZeroCandidateRecoveryPolicy.reconciledConfirmedFrames(
                detectedFrames: [],
                recoveredFrames: [90, 180],
                totalFrames: 236
            ) == [90, 180]
        )
    }

    @Test func appRebuildsProgressiveTopologyWhenPreciseRecoveryReplacesAFrame() throws {
        let source = try Self.sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        let progressive = try Self.sourceText(
            "Taption/UI/Release/ContentViewModel+NLEProgressiveClipAnalysis.swift"
        )
        #expect(source.contains("if confirmedFrames != provisionalUnion"))
        #expect(source.contains("reconcileProgressiveClipAnalysisCutsForPreciseRecovery("))
        #expect(progressive.contains("restoreProgressiveClipAnalysisBaselineForPreciseRecovery("))
        #expect(source.contains("precise_recovery_reconciliation_failed"))
        #expect(progressive.contains("if !intent.resetsExistingSplits"))
        #expect(progressive.contains("timelineCutBoundaryCandidates = candidatesBefore"))
        #expect(source.contains("superseded_by_precise_recovery"))
    }

    @Test func preciseRecoveryPreservesPreexistingManualAndSilenceCuts() {
        func mayRebuild(_ intent: VideoClipAnalysisRunIntent, clips: Int?,
                        boundaries: Int?, candidates: Int?) -> Bool {
            VideoClipAnalysisPreciseRecoveryPolicy.mayRebuildProgressiveSplits(
                intent: intent, baselineVideoClipCount: clips,
                baselineCutBoundaryCount: boundaries, baselineCandidateCount: candidates
            )
        }
        #expect(mayRebuild(.standaloneManual, clips: 3, boundaries: 2, candidates: 2))
        #expect(mayRebuild(.combinedAfterSilence, clips: 1, boundaries: 0, candidates: 0))
        #expect(mayRebuild(.editedQueueReanalysis, clips: 1, boundaries: 0, candidates: 0))
        #expect(!mayRebuild(.combinedAfterSilence, clips: 3, boundaries: 2, candidates: 2))
        #expect(!mayRebuild(.editedQueueReanalysis, clips: 2, boundaries: 1, candidates: 1))
        #expect(!mayRebuild(.automaticConcurrent, clips: 1, boundaries: 1, candidates: 0))
        #expect(!mayRebuild(.combinedAfterSilence, clips: 1, boundaries: 0, candidates: 1))
        #expect(!mayRebuild(.combinedAfterSilence, clips: nil, boundaries: nil, candidates: nil))
    }

    @Test func sealedAnalysisYieldsToEditingAndHeatBeforeEveryRuntimePhase() throws {
        let source = try Self.sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        let checkpoint = "BackgroundAnalysisCheckpointPolicy.checkpoint()"
        for phase in [
            "analyzer.prepare(",
            "analyzer.analyze(",
            "analyzer.transitionDiagnostics("
        ] {
            guard let phaseRange = source.range(of: phase) else {
                Issue.record("missing sealed runtime phase: \(phase)")
                continue
            }
            let preceding = source[source.startIndex..<phaseRange.lowerBound]
            #expect(
                preceding.contains(checkpoint),
                "no interaction/thermal checkpoint before \(phase)"
            )
        }
    }

    @Test func onlyDeviceValidationRunsSkipPacingBecauseTheirTimingIsMeasured() {
        #expect(!VideoClipAnalysisRunIntent.deviceValidation.pacesForInteractionAndHeat)
        #expect(VideoClipAnalysisRunIntent.standaloneManual.pacesForInteractionAndHeat)
        #expect(VideoClipAnalysisRunIntent.combinedExplicitStage.pacesForInteractionAndHeat)
        #expect(VideoClipAnalysisRunIntent.automaticConcurrent.pacesForInteractionAndHeat)
    }

    @Test func canonicalV1_3DistributionIsTheOnlyActivePackage() throws {
        let fileManager = FileManager.default
        for relativePath in [
            "Packages/TaptionCutAnalysisRuntime/Package.swift",
            "Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.xcframework/Info.plist",
            "Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.binary.sha256",
            "Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.distribution.sha256"
        ] {
            #expect(
                fileManager.fileExists(
                    atPath: Self.iosRootURL.appendingPathComponent(relativePath).path
                ),
                "missing sealed cut-analysis artifact: \(relativePath)"
            )
        }
        #expect(!fileManager.fileExists(
            atPath: Self.iosRootURL.appendingPathComponent(
                "Packages/TaptionCutAnalysisRuntimeV1_1"
            ).path
        ))
        let metadata = try Self.sourceText(
            "Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.lock.plist"
        )
        #expect(metadata.contains("1.4.0"))
        #expect(metadata.contains("cut-analysis-v1.4.0"))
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

    @Test func progressUsesPublishedFractionAndElapsedTimeWithoutInventingUnits() {
        let detail = VideoClipAnalysisProgressEstimator.detail(
            for: .init(stage: .decoding, completedUnits: 4_320, totalUnits: 4_352),
            precisionStep: 10, totalFrames: 107_669, elapsedSeconds: 30,
            minimumOverallFraction: 0.02, maximumOverallFraction: 0.9,
            overallFraction: 0.02
        )
        #expect(detail.overallFraction == 0.02)
        #expect(detail.completedUnits == 4_320)
        #expect(detail.totalUnits == 4_352)
        #expect(detail.currentElapsedSeconds(uptime: detail.observedUptime + 15) == 45)
        #expect(detail.currentElapsedSeconds(uptime: detail.observedUptime - 15) == 30)
        let recovery = VideoClipAnalysisProgressEstimator.recoveryDetail(
            overallFraction: 0.9, precisionStep: 10, totalFrames: 107_669, elapsedSeconds: 60
        )
        #expect(recovery.stage == .recovering)
        #expect(recovery.totalUnits == 0)
        let windowComplete = VideoClipAnalysisProgressEstimator.detail(
            for: .init(stage: .complete, completedUnits: 1, totalUnits: 1),
            precisionStep: 10, totalFrames: 107_669, elapsedSeconds: 40,
            minimumOverallFraction: 0.03, maximumOverallFraction: 0.9,
            overallFraction: 0.03
        )
        #expect(windowComplete.stage != .complete)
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
