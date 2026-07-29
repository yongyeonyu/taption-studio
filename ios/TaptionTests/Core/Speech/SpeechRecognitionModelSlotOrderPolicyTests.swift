import Testing
import UIKit
@testable import Taption

/// Owner 2026-07-29 Auto Caption panel contract: ONE model list, and the slot a
/// model holds is decided purely by the order the user selected it in.
struct WhisperRecognitionModelSlotOrderPolicyTests {
    private typealias Policy = WhisperRecognitionModelSlotOrderPolicy
    private typealias Selection = WhisperRecognitionModelSlotOrderPolicy.Selection

    @Test func firstPickOwnsSTT1AndSecondPickOwnsSTT2() {
        let start = Selection(stt1: .smallMultilingual)
        #expect(start.slot(for: .smallMultilingual) == .stt1)
        #expect(start.slot(for: .largeV3TurboSTT2) == nil)

        guard case .updated(let next) = Policy.toggling(.largeV3TurboSTT2, in: start) else {
            Issue.record("second pick should be accepted")
            return
        }
        #expect(next.stt1 == .smallMultilingual)
        #expect(next.stt2 == .largeV3TurboSTT2)
        #expect(next.slot(for: .largeV3TurboSTT2) == .stt2)
        #expect(next.orderedModelIDs == [.smallMultilingual, .largeV3TurboSTT2])
    }

    /// Order is the whole contract: swapping which model is picked first swaps
    /// which lane each model drives.
    @Test func reversingSelectionOrderReversesTheSlots() {
        guard case .updated(let forward) = Policy.toggling(
            .largeV3TurboSTT2,
            in: Selection(stt1: .smallMultilingual)
        ) else {
            Issue.record("forward pick should be accepted")
            return
        }
        guard case .updated(let reversed) = Policy.toggling(
            .smallMultilingual,
            in: Selection(stt1: .largeV3TurboSTT2)
        ) else {
            Issue.record("reversed pick should be accepted")
            return
        }

        #expect(forward.slot(for: .smallMultilingual) == .stt1)
        #expect(forward.slot(for: .largeV3TurboSTT2) == .stt2)
        #expect(reversed.slot(for: .smallMultilingual) == .stt2)
        #expect(reversed.slot(for: .largeV3TurboSTT2) == .stt1)
        #expect(forward.orderedModelIDs == reversed.orderedModelIDs.reversed())
    }

    @Test func releasingSTT1PromotesSTT2AndReleasingSTT2ClearsTheLane() {
        let both = Selection(stt1: .smallMultilingual, stt2: .largeV3TurboSTT2)

        guard case .updated(let promoted) = Policy.toggling(.smallMultilingual, in: both) else {
            Issue.record("releasing STT1 should be accepted")
            return
        }
        #expect(promoted.stt1 == .largeV3TurboSTT2)
        #expect(promoted.stt2 == nil)

        guard case .updated(let clearedSTT2) = Policy.toggling(.largeV3TurboSTT2, in: both) else {
            Issue.record("releasing STT2 should be accepted")
            return
        }
        #expect(clearedSTT2.stt1 == .smallMultilingual)
        #expect(clearedSTT2.stt2 == nil)
    }

    @Test func thirdPickIsRefusedAndLastRemainingModelCannotBeCleared() {
        let both = Selection(stt1: .smallMultilingual, stt2: .largeV3TurboSTT2)
        #expect(Policy.toggling(.mediumMultilingual, in: both) == .rejected(.slotsFull))

        let single = Selection(stt1: .smallMultilingual)
        #expect(Policy.toggling(.smallMultilingual, in: single) == .rejected(.lastRemainingSlot))
    }

    /// Fail-closed: the system-managed transcriber has no WhisperKit post-pass
    /// lane, so it can never be parked in STT2.
    @Test func systemManagedTranscriberIsRefusedForTheSTT2Lane() {
        #expect(!Policy.canOccupySTT2(.appleSpeechTranscriber))
        #expect(Policy.canOccupySTT2(.largeV3TurboSTT2))

        let single = Selection(stt1: .smallMultilingual)
        #expect(
            Policy.toggling(.appleSpeechTranscriber, in: single) == .rejected(.unsupportedForSTT2)
        )

        // It is still a valid STT1 pick.
        guard case .updated(let asSTT1) = Policy.toggling(
            .smallMultilingual,
            in: Selection(stt1: .appleSpeechTranscriber, stt2: .smallMultilingual)
        ) else {
            Issue.record("releasing the STT2 lane should be accepted")
            return
        }
        #expect(asSTT1.stt1 == .appleSpeechTranscriber)
        #expect(asSTT1.stt2 == nil)
    }

    @Test func normalizationDeduplicatesCapsAtTwoAndNeverReturnsAnEmptyOrder() {
        #expect(Policy.slotCapacity == 2)
        #expect(
            Policy.normalized(
                [.smallMultilingual, .smallMultilingual, .largeV3TurboSTT2, .mediumMultilingual],
                fallbackSTT1: .smallMultilingual
            ) == [.smallMultilingual, .largeV3TurboSTT2]
        )
        #expect(Policy.normalized([], fallbackSTT1: .largeMultilingual) == [.largeMultilingual])
        #expect(
            Policy.normalized(
                [.smallMultilingual, .appleSpeechTranscriber],
                fallbackSTT1: .smallMultilingual
            ) == [.smallMultilingual]
        )
    }

    /// The legacy "use STT2" switch still maps onto the ordered selection.
    @Test func legacySTT2SwitchMapsOntoTheOrderedSelection() {
        let enabled = Policy.applyingSTT2Candidate(
            true,
            to: [.smallMultilingual],
            fallbackSTT1: .smallMultilingual,
            defaultSTT2: .largeV3TurboSTT2
        )
        #expect(enabled == [.smallMultilingual, .largeV3TurboSTT2])

        let disabled = Policy.applyingSTT2Candidate(
            false,
            to: enabled,
            fallbackSTT1: .smallMultilingual,
            defaultSTT2: .largeV3TurboSTT2
        )
        #expect(disabled == [.smallMultilingual])
    }

    /// The panel shows one list containing every catalog model, Turbo included.
    @Test func unifiedCatalogListContainsEveryModelIncludingTurbo() {
        let unified = WhisperRecognitionModelCatalog.unifiedDescriptors.map(\.id)
        #expect(unified == WhisperRecognitionModelCatalog.descriptors.map(\.id))
        #expect(unified.contains(.largeV3TurboSTT2))
        #expect(unified.count == WhisperRecognitionModelID.allCases.count)
    }

    /// Menu state derives both lanes and the full-comparison clamp from order.
    @Test func menuStateDerivesLanesAndClampsFullComparisonToTheSTT2Slot() {
        let single = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)
        #expect(single.stt2ModelID == nil)
        #expect(!single.usesSTT2Candidate)
        #expect(!single.usesFullSTT2Comparison)

        let clamped = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            usesFullSTT2Comparison: true
        )
        #expect(!clamped.usesFullSTT2Comparison)

        let paired = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            stt2ModelID: .largeV3TurboSTT2,
            installedModelIDs: [.smallMultilingual, .largeV3TurboSTT2],
            usesFullSTT2Comparison: true
        )
        #expect(paired.usesSTT2Candidate)
        #expect(paired.usesFullSTT2Comparison)
        #expect(paired.isSTT2SlotModelInstalled)
        #expect(paired.slot(for: .largeV3TurboSTT2) == .stt2)

        // Legacy flag path still resolves to the fixed Turbo candidate.
        let legacy = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            usesSTT2Candidate: true
        )
        #expect(legacy.stt2ModelID == WhisperRecognitionSTT2Candidate.fixed.runtimeModelID)
    }

    /// "전체 STT2 비교" must keep working after the switch removal: an ordered
    /// two-model selection still arms the full-comparison lane on an eligible
    /// iPad, and a one-model selection still leaves it off.
    @Test func fullSTT2ComparisonStaysArmedBySelectionOrder() {
        let eligibleIPad = DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: WhisperStubDevice(idiom: .pad, systemVersion: "18.0")
        )

        let paired = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            stt2ModelID: .largeV3TurboSTT2,
            installedModelIDs: [.smallMultilingual, .largeV3TurboSTT2],
            usesFullSTT2Comparison: true
        )
        let armed = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: paired.usesSTT2Candidate,
            fullComparisonRequested: paired.usesFullSTT2Comparison,
            internalBuild: true,
            profile: eligibleIPad,
            batteryState: "charging",
            memoryPressureStage: "normal"
        )
        #expect(armed.mode == .fullComparison)
        #expect(armed.reason == "eligible_ipad_full_comparison")

        let singlePick = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual],
            usesFullSTT2Comparison: true
        )
        let off = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: singlePick.usesSTT2Candidate,
            fullComparisonRequested: singlePick.usesFullSTT2Comparison,
            internalBuild: true,
            profile: eligibleIPad,
            batteryState: "charging",
            memoryPressureStage: "normal"
        )
        #expect(off.mode == .off)
        #expect(off.reason == "user_disabled")
    }
}
