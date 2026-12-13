import Testing
import UIKit
@testable import Taption

/// Owner 2026-07-29 Auto Caption panel contract: ONE model list, and the slot a
/// model holds is decided purely by the order the user selected it in.
///
/// Owner 2026-07-30 (iPad 668): the two defects that contract shipped with are
/// pinned here. The device log for build 668 recorded, over eight minutes,
/// 6x `whisper_menu_model_selection_rejected reason=last_remaining_slot
/// model_id=small_multilingual` and 11x `reason=unsupported_for_stt2
/// model_id=apple_speech_transcriber`, with `stt1_model_id=small_multilingual`
/// on all 27 selection events — STT1 was literally immovable. Neither refusal
/// may come back.
struct SpeechRecognitionModelSlotOrderPolicyTests {
    private typealias Policy = SpeechRecognitionModelSlotOrderPolicy
    private typealias Selection = SpeechRecognitionModelSlotOrderPolicy.Selection
    private typealias Capability = SpeechRecognitionEngineLaneCapability

    private func updated(
        _ modelID: WhisperRecognitionModelID,
        in selection: Selection,
        _ comment: Comment
    ) -> Selection? {
        guard case .updated(let next) = Policy.toggling(modelID, in: selection) else {
            Issue.record(comment)
            return nil
        }
        return next
    }

    @Test func firstPickOwnsSTT1AndSecondPickOwnsSTT2() {
        let start = Selection(stt1: .smallMultilingual)
        #expect(start.slot(for: .smallMultilingual) == .stt1)
        #expect(start.slot(for: .largeV3TurboSTT2) == nil)

        guard let next = updated(
            .largeV3TurboSTT2,
            in: start,
            "second pick should be accepted"
        ) else { return }
        #expect(next.stt1 == .smallMultilingual)
        #expect(next.stt2 == .largeV3TurboSTT2)
        #expect(next.slot(for: .largeV3TurboSTT2) == .stt2)
        #expect(next.orderedModelIDs == [.smallMultilingual, .largeV3TurboSTT2])
    }

    /// `7067eb3a8` regression guard: order is the whole contract, so swapping
    /// which model is picked first swaps which lane each model drives.
    @Test func reversingSelectionOrderReversesTheSlots() {
        guard let forward = updated(
            .largeV3TurboSTT2,
            in: Selection(stt1: .smallMultilingual),
            "forward pick should be accepted"
        ) else { return }
        guard let reversed = updated(
            .smallMultilingual,
            in: Selection(stt1: .largeV3TurboSTT2),
            "reversed pick should be accepted"
        ) else { return }

        #expect(forward.slot(for: .smallMultilingual) == .stt1)
        #expect(forward.slot(for: .largeV3TurboSTT2) == .stt2)
        #expect(reversed.slot(for: .smallMultilingual) == .stt2)
        #expect(reversed.slot(for: .largeV3TurboSTT2) == .stt1)
        #expect(forward.orderedModelIDs == reversed.orderedModelIDs.reversed())
    }

    @Test func releasingSTT1PromotesSTT2AndReleasingSTT2ClearsTheLane() {
        let both = Selection(stt1: .smallMultilingual, stt2: .largeV3TurboSTT2)

        guard let promoted = updated(
            .smallMultilingual,
            in: both,
            "releasing STT1 should be accepted"
        ) else { return }
        #expect(promoted.stt1 == .largeV3TurboSTT2)
        #expect(promoted.stt2 == nil)
        #expect(promoted.slot(for: .largeV3TurboSTT2) == .stt1)

        guard let clearedSTT2 = updated(
            .largeV3TurboSTT2,
            in: both,
            "releasing STT2 should be accepted"
        ) else { return }
        #expect(clearedSTT2.stt1 == .smallMultilingual)
        #expect(clearedSTT2.stt2 == nil)
    }

    /// Owner defect 1, from the 668 log: tapping the only selected model must
    /// clear it. `last_remaining_slot` no longer exists.
    @Test func tappingTheLastRemainingSelectionClearsItInsteadOfBeingRejected() {
        for modelID in WhisperRecognitionModelID.allCases {
            let single = Selection(stt1: modelID)
            guard case .updated(let cleared) = Policy.toggling(modelID, in: single) else {
                Issue.record("releasing the last selection must be accepted for \(modelID)")
                continue
            }
            #expect(cleared.isEmpty)
            #expect(cleared.stt1 == nil)
            #expect(cleared.stt2 == nil)
            #expect(cleared.slot(for: modelID) == nil)
            #expect(cleared.orderedModelIDs.isEmpty)
        }

        // And the cleared state is re-fillable: the next pick becomes STT1.
        guard let refilled = updated(
            .appleSpeechTranscriber,
            in: Selection(orderedModelIDs: []),
            "picking into an empty selection should be accepted"
        ) else { return }
        #expect(refilled.stt1 == .appleSpeechTranscriber)
        #expect(refilled.slot(for: .appleSpeechTranscriber) == .stt1)
    }

    /// Owner defect 1 continued: two taps empty both lanes, and STT1 is never
    /// pinned to Small (the exact 668 symptom).
    @Test func bothLanesCanBeClearedAndSTT1IsNotPinnedToSmall() {
        let both = Selection(stt1: .smallMultilingual, stt2: .mediumMultilingual)
        guard let afterFirst = updated(.smallMultilingual, in: both, "release STT1") else { return }
        #expect(afterFirst.stt1 == .mediumMultilingual)
        guard let afterSecond = updated(
            .mediumMultilingual,
            in: afterFirst,
            "release the promoted lane"
        ) else { return }
        #expect(afterSecond.isEmpty)
        #expect(afterSecond.stt1 == nil)
    }

    /// A third pick is still refused — that is the ONLY refusal left.
    @Test func thirdPickIsTheOnlyRemainingRejection() {
        let both = Selection(stt1: .smallMultilingual, stt2: .largeV3TurboSTT2)
        #expect(Policy.toggling(.mediumMultilingual, in: both) == .rejected(.slotsFull))
        #expect(Policy.RejectionReason.allCases == [.slotsFull])

        // Freeing a lane immediately makes the same third pick succeed, so the
        // user is never stuck the way the 668 owner was.
        guard let freed = updated(.largeV3TurboSTT2, in: both, "free STT2") else { return }
        guard let accepted = updated(
            .mediumMultilingual,
            in: freed,
            "third pick after freeing"
        ) else { return }
        #expect(accepted.stt2 == .mediumMultilingual)
    }

    /// Owner defect 2, from the 668 log: EVERY model may occupy EITHER slot.
    /// One failure anywhere in the matrix fails the test.
    @Test func everyModelCanOccupyEitherSlot() {
        let allModels = WhisperRecognitionModelID.allCases
        #expect(allModels.contains(.appleSpeechTranscriber))

        for modelID in allModels {
            // STT1: picking into an empty selection.
            guard case .updated(let asSTT1) = Policy.toggling(
                modelID,
                in: Selection(orderedModelIDs: [])
            ) else {
                Issue.record("\(modelID) must be assignable to STT1")
                continue
            }
            #expect(asSTT1.slot(for: modelID) == .stt1)
            #expect(Capability.canAssign(modelID, to: .stt1))

            // STT2: picking second, behind every other model in the catalog.
            for partner in allModels where partner != modelID {
                guard case .updated(let pair) = Policy.toggling(
                    modelID,
                    in: Selection(stt1: partner)
                ) else {
                    Issue.record("\(modelID) must be assignable to STT2 behind \(partner)")
                    continue
                }
                #expect(pair.stt1 == partner)
                #expect(pair.stt2 == modelID)
                #expect(pair.slot(for: modelID) == .stt2)
                #expect(pair.slot(for: partner) == .stt1)
                #expect(pair.orderedModelIDs == [partner, modelID])
                #expect(Capability.canAssign(modelID, to: .stt2))
            }
        }
    }

    /// The specific pair the owner tapped 11 times on 668.
    @Test func appleSpeechTranscriberTakesTheSTT2SlotBehindSmall() {
        guard let pair = updated(
            .appleSpeechTranscriber,
            in: Selection(stt1: .smallMultilingual),
            "Apple SpeechTranscriber must be accepted into STT2"
        ) else { return }
        #expect(pair.stt1 == .smallMultilingual)
        #expect(pair.stt2 == .appleSpeechTranscriber)
        #expect(pair.slot(for: .appleSpeechTranscriber) == .stt2)

        // ...and the reverse pairing, which the owner could never reach at all
        // because STT1 was immovable.
        guard let reversed = updated(
            .smallMultilingual,
            in: Selection(stt1: .appleSpeechTranscriber),
            "Small must be accepted into STT2 behind Apple SpeechTranscriber"
        ) else { return }
        #expect(reversed.stt1 == .appleSpeechTranscriber)
        #expect(reversed.stt2 == .smallMultilingual)
    }

    /// Assignment freedom must not be confused with execution capability. The
    /// runtime gap is reported here, separately, so it can never be re-encoded
    /// as a selection rule.
    @Test func executionCapabilityIsSeparateFromSlotAssignment() {
        // Whisper pairs execute.
        #expect(Capability.stt2Unavailability(
            stt1ModelID: .smallMultilingual,
            stt2ModelID: .largeV3TurboSTT2
        ) == nil)
        // No STT2 pick at all is not an unavailability.
        #expect(Capability.stt2Unavailability(
            stt1ModelID: .smallMultilingual,
            stt2ModelID: nil
        ) == nil)
        // Apple SpeechTranscriber now executes through the system-managed STT2
        // post-pass over the shared audio.
        #expect(Capability.stt2Unavailability(
            stt1ModelID: .smallMultilingual,
            stt2ModelID: .appleSpeechTranscriber
        ) == nil)
        // System-managed STT1 routes to an entry point with no post-pass stage.
        #expect(Capability.stt2Unavailability(
            stt1ModelID: .appleSpeechTranscriber,
            stt2ModelID: .largeV3TurboSTT2
        ) == .systemManagedSTT1RunsWithoutPostPass)
        #expect(Capability.isSystemManagedEngine(.appleSpeechTranscriber))
        #expect(!Capability.isSystemManagedEngine(.largeV3TurboSTT2))

        // Assignment stays unrestricted across the whole matrix.
        for modelID in WhisperRecognitionModelID.allCases {
            for slot in SpeechRecognitionModelSlot.allCases {
                #expect(Capability.canAssign(modelID, to: slot))
            }
        }
    }

    @Test func normalizationDeduplicatesCapsAtTwoAndAllowsAnEmptyOrder() {
        #expect(Policy.slotCapacity == 2)
        #expect(
            Policy.normalized(
                [.smallMultilingual, .smallMultilingual, .largeV3TurboSTT2, .mediumMultilingual]
            ) == [.smallMultilingual, .largeV3TurboSTT2]
        )
        // Owner 2026-07-30: empty is a legal selection, not something to
        // backfill with a default model.
        #expect(Policy.normalized([]).isEmpty)
        // The system-managed engine is no longer stripped out of STT2.
        #expect(
            Policy.normalized([.smallMultilingual, .appleSpeechTranscriber])
                == [.smallMultilingual, .appleSpeechTranscriber]
        )
        #expect(
            Policy.normalized([.appleSpeechTranscriber, .smallMultilingual])
                == [.appleSpeechTranscriber, .smallMultilingual]
        )
    }

    /// The legacy "use STT2" switch still maps onto the ordered selection.
    @Test func legacySTT2SwitchMapsOntoTheOrderedSelection() {
        let enabled = Policy.applyingSTT2Candidate(
            true,
            to: [.smallMultilingual],
            defaultSTT2: .largeV3TurboSTT2
        )
        #expect(enabled == [.smallMultilingual, .largeV3TurboSTT2])

        let disabled = Policy.applyingSTT2Candidate(
            false,
            to: enabled,
            defaultSTT2: .largeV3TurboSTT2
        )
        #expect(disabled == [.smallMultilingual])

        // With nothing selected there is no STT1 to pair with, so the switch
        // must not invent one.
        #expect(
            Policy.applyingSTT2Candidate(true, to: [], defaultSTT2: .largeV3TurboSTT2).isEmpty
        )
        #expect(
            Policy.applyingSTT2Candidate(false, to: [], defaultSTT2: .largeV3TurboSTT2).isEmpty
        )
    }

    /// The panel shows one list containing every catalog model, Turbo included.
    @Test func unifiedCatalogListContainsEveryModelIncludingTurbo() {
        let unified = WhisperRecognitionModelCatalog.unifiedDescriptors.map(\.id)
        #expect(unified == WhisperRecognitionModelCatalog.descriptors.map(\.id))
        #expect(unified.contains(.largeV3TurboSTT2))
        // STTUNI1213: the Cohere checkpoints and the cloud engines are rows of
        // the same list without being WhisperKit catalog descriptors. The
        // whole list, not the catalog, covers every model ID.
        #expect(Set(SpeechRecognitionModelList.allModelIDs) == Set(WhisperRecognitionModelID.allCases))
        #expect(SpeechRecognitionModelList.allModelIDs.count == WhisperRecognitionModelID.allCases.count)
    }

    /// Menu state derives both lanes and the full-comparison clamp from order.
    @Test func menuStateDerivesLanesAndClampsFullComparisonToTheSTT2Slot() {
        let single = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)
        #expect(single.stt1ModelID == .smallMultilingual)
        #expect(single.hasSelectedModel)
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
        #expect(paired.stt2LaneUnavailability == nil)

        // Legacy flag path still resolves to the fixed Turbo candidate.
        let legacy = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            usesSTT2Candidate: true
        )
        #expect(legacy.stt2ModelID == WhisperRecognitionSTT2Candidate.fixed.runtimeModelID)
    }

    /// An empty selection survives round-tripping through the menu state and
    /// fails closed at the start gate instead of quietly running Small.
    @Test func emptySelectionIsRepresentableAndCannotStartRecognition() {
        let empty = WhisperRecognitionMenuState(
            modelSelectionOrder: [],
            installedModelIDs: Set(WhisperRecognitionModelID.allCases)
        )
        #expect(empty.modelSelectionOrder.isEmpty)
        #expect(!empty.hasSelectedModel)
        #expect(empty.stt1ModelID == nil)
        #expect(empty.stt2ModelID == nil)
        #expect(!empty.usesSTT2Candidate)
        for modelID in WhisperRecognitionModelID.allCases {
            #expect(empty.slot(for: modelID) == nil)
        }
        // Fail closed: every model is installed, yet there is nothing to run.
        #expect(!WhisperRecognitionMenuPresentation.canStartRecognition(
            empty,
            appleSpeechStatus: .available
        ))
        #expect(STTRecognitionPopupInteractionPolicy.startTap(
            state: empty,
            appleSpeechStatus: .available
        ) == .promptModelSelection)
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: empty,
                descriptor: nil
            ) == AppUIStrings.autoCaptionNoModelSelectedStatus
        )

        // One pick restores a runnable state.
        let filled = WhisperRecognitionMenuState(
            modelSelectionOrder: [.smallMultilingual],
            installedModelIDs: [.smallMultilingual]
        )
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(
            filled,
            appleSpeechStatus: .available
        ))
        #expect(STTRecognitionPopupInteractionPolicy.startTap(
            state: filled,
            appleSpeechStatus: .available
        ) == .startRecognition)
    }

    /// The panel tells the user only when an assignable STT2 pair cannot
    /// execute. Apple now drives STT2 behind Whisper, while Apple as STT1 still
    /// lacks a secondary post-pass stage.
    @Test func panelAnnouncesAnUnexecutableSTT2LaneInsteadOfFailingSilently() {
        let appleInSTT2 = WhisperRecognitionMenuState(
            modelSelectionOrder: [.smallMultilingual, .appleSpeechTranscriber],
            installedModelIDs: [.smallMultilingual]
        )
        #expect(appleInSTT2.slot(for: .appleSpeechTranscriber) == .stt2)
        #expect(appleInSTT2.stt2LaneUnavailability == nil)
        #expect(WhisperRecognitionMenuPresentation.stt2LaneNoticeText(state: appleInSTT2) == nil)

        let appleInSTT1 = WhisperRecognitionMenuState(
            modelSelectionOrder: [.appleSpeechTranscriber, .largeV3TurboSTT2],
            installedModelIDs: [.largeV3TurboSTT2]
        )
        #expect(appleInSTT1.stt2LaneUnavailability == .systemManagedSTT1RunsWithoutPostPass)
        #expect(
            WhisperRecognitionMenuPresentation.stt2LaneNoticeText(state: appleInSTT1)
                == AppUIStrings.autoCaptionSTT2SkippedBehindSystemSTT1Notice
        )

        // A runnable Whisper pair shows no notice at all.
        let whisperPair = WhisperRecognitionMenuState(
            modelSelectionOrder: [.smallMultilingual, .largeV3TurboSTT2],
            installedModelIDs: [.smallMultilingual, .largeV3TurboSTT2]
        )
        #expect(WhisperRecognitionMenuPresentation.stt2LaneNoticeText(state: whisperPair) == nil)

        // Assignment still succeeds in both cases. Only the remaining
        // Apple-as-STT1 runtime gap reports a blocked lane.
        #expect(appleInSTT2.usesSTT2Candidate)
        #expect(appleInSTT1.usesSTT2Candidate)
    }

    /// "STT2 교차 검증" (renamed from "전체 STT2 비교", owner 2026-08-04 item 3)
    /// must keep working after the switch removal: an ordered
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
            memoryPressureStage: "normal"
        )
        #expect(off.mode == .off)
        #expect(off.reason == "user_disabled")
    }
}
