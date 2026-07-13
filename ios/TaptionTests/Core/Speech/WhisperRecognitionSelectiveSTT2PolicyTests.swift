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
            batteryState: "charging",
            memoryPressureStage: "normal"
        )
        let internalDecision = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: phone,
            batteryState: "charging",
            memoryPressureStage: "normal"
        )

        #expect(publicDecision.mode == .off)
        #expect(publicDecision.reason == "internal_build_gate")
        #expect(internalDecision.mode == .selective)
        #expect(internalDecision.reason == "iphone_full_comparison_disabled_selective_only")
    }

    @Test func fullComparisonRequiresHighTierChargingNominalIPad() {
        let eligible = profile(idiom: .pad, memory: 12_000_000_000, thermal: .nominal)
        let warm = profile(idiom: .pad, memory: 12_000_000_000, thermal: .fair)

        let allowed = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: eligible,
            batteryState: "charging",
            memoryPressureStage: "normal"
        )
        let unplugged = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: true,
            internalBuild: true,
            profile: eligible,
            batteryState: "unplugged",
            memoryPressureStage: "normal"
        )
        let thermal = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: true,
            fullComparisonRequested: false,
            internalBuild: true,
            profile: warm,
            batteryState: "full",
            memoryPressureStage: "normal"
        )

        #expect(allowed.mode == .fullComparison)
        #expect(unplugged.reason == "ipad_external_power_gate")
        #expect(thermal.reason == "ipad_nominal_thermal_gate")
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
        #expect(full.finalRows == [primary])
        #expect(full.replacedRowCount == 0)
    }

    private func profile(
        idiom: UIUserInterfaceIdiom,
        memory: UInt64,
        thermal: ProcessInfo.ThermalState
    ) -> DeviceResourceProfile {
        DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: memory,
                processorCount: 10,
                activeProcessorCount: 8,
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
}
