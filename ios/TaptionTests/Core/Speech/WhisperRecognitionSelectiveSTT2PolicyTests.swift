import Foundation
import Testing
import UIKit
@testable import Taption

struct WhisperRecognitionSelectiveSTT2PolicyTests {
    @Test func laneHandoffReleasesSTT1BeforeGateOnlyForDistinctInstalledTurbo() {
        #expect(
            WhisperRecognitionSTT2LaneHandoffPolicy.shouldReleasePrimaryCacheBeforeResourceGate(
                stt2Enabled: true,
                primaryModelID: .smallMultilingual,
                candidateModelID: .largeV3TurboSTT2,
                candidateInstalled: true
            )
        )
        #expect(
            !WhisperRecognitionSTT2LaneHandoffPolicy.shouldReleasePrimaryCacheBeforeResourceGate(
                stt2Enabled: false,
                primaryModelID: .smallMultilingual,
                candidateModelID: .largeV3TurboSTT2,
                candidateInstalled: true
            )
        )
        #expect(
            !WhisperRecognitionSTT2LaneHandoffPolicy.shouldReleasePrimaryCacheBeforeResourceGate(
                stt2Enabled: true,
                primaryModelID: .largeV3TurboSTT2,
                candidateModelID: .largeV3TurboSTT2,
                candidateInstalled: true
            )
        )
        #expect(
            !WhisperRecognitionSTT2LaneHandoffPolicy.shouldReleasePrimaryCacheBeforeResourceGate(
                stt2Enabled: true,
                primaryModelID: .smallMultilingual,
                candidateModelID: .largeV3TurboSTT2,
                candidateInstalled: false
            )
        )
        #expect(
            WhisperRecognitionSTT2LaneHandoffPolicy.requiresBoundedRecoveryPoll(
                didReleasePrimaryLane: true,
                memoryPressureStage: "warning"
            )
        )
        #expect(
            !WhisperRecognitionSTT2LaneHandoffPolicy.requiresBoundedRecoveryPoll(
                didReleasePrimaryLane: false,
                memoryPressureStage: "warning"
            )
        )
        #expect(
            !WhisperRecognitionSTT2LaneHandoffPolicy.requiresBoundedRecoveryPoll(
                didReleasePrimaryLane: true,
                memoryPressureStage: "normal"
            )
        )
    }

    @Test func executionPolicyKeepsPublicOffAndIPhoneSelectiveOnly() {
        let phone = profile(idiom: .phone, memory: 8_000_000_000, thermal: .nominal)

        let publicDecision = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: false,
            internalBuild: false,
            profile: phone,
            memoryPressureStage: "normal"
        )
        let internalDecision = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: phone,
            memoryPressureStage: "normal"
        )

        #expect(publicDecision.mode == .off)
        #expect(publicDecision.reason == "internal_build_gate")
        #expect(internalDecision.mode == .selective)
        #expect(internalDecision.reason == "iphone_full_comparison_disabled_selective_only")
    }

    @Test func fullComparisonIgnoresPerformanceTierAndRefusesOnlyCriticalHeat() {
        let eligible = profile(idiom: .pad, memory: 12_000_000_000, thermal: .nominal)
        let mediumTier = profile(
            idiom: .pad,
            memory: 8_000_000_000,
            thermal: .nominal,
            activeProcessorCount: 4
        )
        let lowTier = profile(
            idiom: .pad,
            memory: 8_000_000_000,
            thermal: .nominal,
            activeProcessorCount: 3
        )
        let warm = profile(idiom: .pad, memory: 12_000_000_000, thermal: .serious)
        let hot = profile(idiom: .pad, memory: 12_000_000_000, thermal: .critical)

        let allowed = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: eligible,
            memoryPressureStage: "normal"
        )
        let sameDecisionOnBattery = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: eligible,
            memoryPressureStage: "normal"
        )
        let allowedOnMediumTier = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: mediumTier,
            memoryPressureStage: "normal"
        )
        let allowedOnLowTier = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: lowTier,
            memoryPressureStage: "normal"
        )
        let thermal = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: warm,
            memoryPressureStage: "normal"
        )
        let critical = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: hot,
            memoryPressureStage: "normal"
        )

        #expect(allowed.mode == .fullComparison)
        #expect(sameDecisionOnBattery == allowed)
        #expect(mediumTier.performanceTier == .medium)
        #expect(allowedOnMediumTier.mode == .fullComparison)
        #expect(allowedOnMediumTier.reason == "eligible_ipad_full_comparison")
        #expect(lowTier.performanceTier == .low)
        #expect(allowedOnLowTier.mode == .fullComparison)
        #expect(allowedOnLowTier.reason == "eligible_ipad_full_comparison")
        // THM018 ladder: `.serious` still admits the second model; only
        // `.critical` refuses it.
        #expect(thermal.mode == .fullComparison)
        #expect(thermal.reason == "eligible_ipad_full_comparison")
        #expect(critical.mode == .off)
        #expect(critical.reason == "thermal_gate")
    }

    @Test func selectivePlannerPortsDesktopThresholdPaddingAndBudgetShape() {
        let lowID = UUID()
        let rows = [
            row(id: lowID, start: 0.5, end: 1.5, text: "low", confidence: 0.42),
            row(start: 8.0, end: 9.0, text: "stable", confidence: 0.92)
        ]
        let plan = WhisperRecognitionSelectiveSTT2Planner.plan(
            stt1Rows: rows,
            vadRanges: [
                RecognitionTimeRange(start: 0.4, end: 1.6),
                RecognitionTimeRange(start: 3.0, end: 7.2)
            ],
            mediaDuration: 10
        )

        #expect(WhisperRecognitionSelectiveSTT2Planner.lowConfidenceThreshold == 0.64)
        #expect(WhisperRecognitionSelectiveSTT2Planner.recheckPadding == 0.45)
        #expect(WhisperRecognitionSelectiveSTT2Planner.maximumRangeCount == 8)
        #expect(WhisperRecognitionSelectiveSTT2Planner.maximumAudioDuration == 45)
        #expect(plan.ranges.contains {
            $0.reasons.contains(.lowConfidence) && $0.sourceRowIDs.contains(lowID)
        })
        #expect(plan.ranges.contains {
            $0.reasons.contains(.missingSpeech) && $0.reasons.contains(.longGap)
        })
        #expect(plan.ranges.count <= 8)
        #expect(plan.totalAudioDuration <= 45)
    }

    @Test func selectiveAssemblyKeepsSTT1TimingAndPublishesOnlyBetterCandidates() {
        let primaryID = UUID()
        let primary = row(
            id: primaryID,
            start: 1,
            end: 3,
            text: "primary",
            confidence: 0.40
        )
        let better = row(start: 0.95, end: 3.05, text: "better", confidence: 0.82)
        let missing = row(start: 5.0, end: 6.0, text: "missing", confidence: 0.88)
        let plan = WhisperRecognitionSTT2RecheckPlan(
            ranges: [
                WhisperRecognitionSTT2RecheckRange(
                    start: 0.5,
                    end: 3.5,
                    reasons: [.lowConfidence],
                    sourceRowIDs: [primaryID],
                    primaryConfidence: 0.40
                ),
                WhisperRecognitionSTT2RecheckRange(
                    start: 4.5,
                    end: 6.5,
                    reasons: [.missingSpeech],
                    sourceRowIDs: [],
                    primaryConfidence: nil
                )
            ],
            rawRangeCount: 2,
            totalAudioDuration: 5
        )

        let selective = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [primary],
            stt2Rows: [better, missing],
            recheckPlan: plan,
            mode: .selective
        )
        let full = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [primary],
            stt2Rows: [better, missing],
            recheckPlan: plan,
            mode: .fullComparison
        )

        let replaced = selective.finalRows.first { $0.id == primaryID }
        #expect(replaced?.text == "better")
        #expect(replaced?.start == primary.start)
        #expect(replaced?.end == primary.end)
        #expect(selective.replacedRowCount == 1)
        #expect(selective.insertedRowCount == 1)
        #expect(selective.stt2SelectedRowIDs == [primaryID, missing.id])
        #expect(selective.diagnostics.stt1InputRowCount == 1)
        #expect(selective.diagnostics.stt1RetainedRowCount == 1)
        #expect(selective.diagnostics.stt1DroppedRowCount == 0)
        #expect(selective.diagnostics.stt2ValidCandidateRowCount == 2)
        #expect(selective.diagnostics.finalRowCount == 2)
        #expect(selective.diagnostics.finalCoverageSeconds == 3)
        #expect(full.finalRows == [primary])
        #expect(full.replacedRowCount == 0)
    }

    @Test func emptySTT2RetainsEverySTT1CueAndCoverage() {
        let first = row(start: 1, end: 2, text: "first", confidence: 0.42)
        let second = row(start: 4, end: 5.5, text: "second", confidence: 0.88)
        let baseline = WhisperRecognitionSelectiveSTT2AssemblyPolicy.baselineDiagnostics(
            stt1Rows: [first, second]
        )
        let result = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [first, second],
            stt2Rows: [],
            recheckPlan: emptyPlan,
            mode: .selective
        )

        #expect(result.finalRows == [first, second])
        #expect(result.replacedRowCount == 0)
        #expect(result.insertedRowCount == 0)
        #expect(result.diagnostics.stt1RetainedRowCount == 2)
        #expect(result.diagnostics.stt1DroppedRowCount == 0)
        #expect(result.diagnostics.stt1InputCoverageSeconds == 2.5)
        #expect(result.diagnostics.finalCoverageSeconds == 2.5)
        #expect(baseline.stt1InputRowCount == 2)
        #expect(baseline.stt1RetainedRowCount == 2)
        #expect(baseline.stt1DroppedRowCount == 0)
        #expect(baseline.stt2CandidateRowCount == 0)
        #expect(baseline.finalCoverageSeconds == 2.5)
    }

    @Test func partialSTT2OverlapCannotReplaceOrDeleteSTT1Cue() {
        let primaryID = UUID()
        let primary = row(id: primaryID, start: 10, end: 12, text: "primary", confidence: 0.40)
        let partial = row(start: 11.7, end: 12.4, text: "partial", confidence: 0.99)
        let plan = WhisperRecognitionSTT2RecheckPlan(
            ranges: [WhisperRecognitionSTT2RecheckRange(
                start: 9.5,
                end: 12.5,
                reasons: [.lowConfidence],
                sourceRowIDs: [primaryID],
                primaryConfidence: 0.40
            )],
            rawRangeCount: 1,
            totalAudioDuration: 3
        )

        let result = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [primary],
            stt2Rows: [partial],
            recheckPlan: plan,
            mode: .selective
        )

        #expect(result.finalRows == [primary])
        #expect(result.replacedRowCount == 0)
        #expect(result.diagnostics.stt1RetainedRowCount == 1)
        #expect(result.diagnostics.stt1DroppedRowCount == 0)
    }

    @Test func invalidSTT2IntervalsAreRejectedWithoutChangingSTT1() {
        let primary = row(start: 2, end: 3, text: "primary", confidence: 0.40)
        let invalid = row(start: 3, end: 2, text: "invalid", confidence: 0.99)
        let result = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [primary],
            stt2Rows: [invalid],
            recheckPlan: emptyPlan,
            mode: .selective
        )

        #expect(result.finalRows == [primary])
        #expect(result.diagnostics.stt2CandidateRowCount == 1)
        #expect(result.diagnostics.stt2ValidCandidateRowCount == 0)
        #expect(result.diagnostics.stt2RejectedCandidateRowCount == 1)
        #expect(result.diagnostics.stt1DroppedRowCount == 0)
    }

    @Test func selectiveAssemblySplicesRawWordEvidenceByExclusiveSTT2Ownership() {
        let retained = row(start: 0, end: 1, text: "retained", confidence: 0.9)
        let replaced = row(start: 1, end: 3, text: "replacement", confidence: 0.9)
        let inserted = row(start: 4, end: 5, text: "inserted", confidence: 0.9)
        let finalRows = [retained, replaced, inserted]
        let stt1Words = [
            word("stt1-retained", start: 0.2, end: 1.1, strategy: "stt1"),
            word("stt1-crossing", start: 0.8, end: 1.4, strategy: "stt1"),
            word("stt1-replaced", start: 1.5, end: 2.0, strategy: "stt1"),
            word("stt1-raw-outside-cues", start: 6.0, end: 6.5, strategy: "stt1")
        ]
        let duplicate = word("stt2-replaced", start: 1.5, end: 2.0, strategy: "stt2")
        let stt2Words = [
            word("stt2-crossing", start: 0.7, end: 1.3, strategy: "stt2"),
            duplicate,
            duplicate,
            word("stt2-inserted", start: 4.2, end: 4.6, strategy: "stt2"),
            word("stt2-outside", start: 5.5, end: 5.9, strategy: "stt2")
        ]

        let assembled = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assembledWordTimings(
            stt1WordTimings: stt1Words,
            stt2WordTimings: stt2Words,
            finalRows: finalRows,
            stt2SelectedRowIDs: [replaced.id, inserted.id]
        )

        #expect(assembled.map(\.text) == [
            "stt1-retained",
            "stt2-crossing",
            "stt2-replaced",
            "stt2-inserted",
            "stt1-raw-outside-cues"
        ])
        #expect(assembled.map(\.provenanceStrategyID) == ["stt1", "stt2", "stt2", "stt2", "stt1"])
    }

    private func profile(
        idiom: UIUserInterfaceIdiom,
        memory: UInt64,
        thermal: ProcessInfo.ThermalState,
        activeProcessorCount: Int = 8
    ) -> DeviceResourceProfile {
        DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: memory,
                processorCount: 10,
                activeProcessorCount: activeProcessorCount,
                lowPowerModeEnabled: false,
                thermalState: thermal
            ),
            device: WhisperStubDevice(idiom: idiom, systemVersion: "18.0")
        )
    }

    private func row(
        id: UUID = UUID(),
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        confidence: Double
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: id,
            start: start,
            end: end,
            text: text,
            confidence: confidence,
            state: .stableDraft,
            sourceWindowID: UUID()
        )
    }

    private func word(
        _ text: String,
        start: TimeInterval,
        end: TimeInterval,
        strategy: String
    ) -> SubtitleWordTiming {
        SubtitleWordTiming(
            text: text,
            tokenIDs: [],
            provenanceStrategyID: strategy,
            start: start,
            end: end,
            probability: 0.9
        )
    }

    private var emptyPlan: WhisperRecognitionSTT2RecheckPlan {
        WhisperRecognitionSTT2RecheckPlan(
            ranges: [],
            rawRangeCount: 0,
            totalAudioDuration: 0
        )
    }
}
