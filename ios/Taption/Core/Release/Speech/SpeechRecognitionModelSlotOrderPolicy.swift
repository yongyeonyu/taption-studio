import Foundation

/// Which Auto Caption lane a selected recognition model drives.
nonisolated enum SpeechRecognitionModelSlot: String, Equatable, Codable, CaseIterable, Sendable {
    case stt1 = "STT1"
    case stt2 = "STT2"
}

/// Owner 2026-07-29: the Auto Caption panel exposes ONE model list and the slot
/// a model occupies is decided by the order the user picked it in — first pick
/// is STT1, second pick is STT2.
///
/// Owner 2026-07-30 (iPad 668): two follow-ups to that contract.
/// 1. Tapping an already-selected model releases it, including the last one.
///    The selection may be empty; nothing is pinned to a lane. Releasing STT1
///    shifts the STT2 pick up into STT1, because "the order names the slot" is
///    the whole rule — removing an element from an ordered list moves the rest.
/// 2. EVERY recognition model can occupy EITHER slot. Slot assignment carries
///    no engine-specific restriction at all. What an engine can actually
///    *execute* in a lane today is a separate question, answered by
///    `SpeechRecognitionEngineLaneCapability`; that distinction is deliberate so
///    a runtime gap can never masquerade as a selection rule again.
///
/// This type is engine-neutral on purpose: it governs Apple SpeechTranscriber
/// exactly as it governs the WhisperKit models, so it must not be named after
/// one engine. No model, runtime or third-party dependency is introduced here —
/// the selectable set is exactly `WhisperRecognitionModelCatalog.descriptors`.
nonisolated enum SpeechRecognitionModelSlotOrderPolicy {
    /// STT1 + STT2. There is no third lane.
    static let slotCapacity = 2

    /// The ordered picks. `orderedModelIDs` is the single source of truth:
    /// index 0 drives STT1, index 1 drives STT2, and an empty list means no
    /// model is selected at all.
    nonisolated struct Selection: Equatable, Sendable {
        let orderedModelIDs: [WhisperRecognitionModelID]

        init(orderedModelIDs: [WhisperRecognitionModelID]) {
            self.orderedModelIDs = SpeechRecognitionModelSlotOrderPolicy
                .normalized(orderedModelIDs)
        }

        init(
            stt1: WhisperRecognitionModelID?,
            stt2: WhisperRecognitionModelID? = nil
        ) {
            self.init(orderedModelIDs: [stt1, stt2].compactMap { $0 })
        }

        /// The STT1 lane model, or `nil` when nothing is selected.
        var stt1: WhisperRecognitionModelID? { orderedModelIDs.first }

        /// The STT2 lane model, or `nil` when fewer than two models are picked.
        var stt2: WhisperRecognitionModelID? {
            orderedModelIDs.count > 1 ? orderedModelIDs[1] : nil
        }

        var isEmpty: Bool { orderedModelIDs.isEmpty }

        func slot(for modelID: WhisperRecognitionModelID) -> SpeechRecognitionModelSlot? {
            guard let index = orderedModelIDs.firstIndex(of: modelID) else { return nil }
            return index == 0 ? .stt1 : .stt2
        }
    }

    nonisolated enum RejectionReason: String, Equatable, CaseIterable, Sendable {
        /// Both lanes already hold a model; free one before picking another.
        /// This is the only reason a row tap can be refused — every model is
        /// eligible for every slot.
        case slotsFull = "slots_full"
    }

    nonisolated enum Outcome: Equatable, Sendable {
        case updated(Selection)
        case rejected(RejectionReason)
    }

    /// Tapping a model row. An already-slotted model is released — including
    /// the last remaining one, which leaves an empty selection — and releasing
    /// STT1 promotes the STT2 pick. An unselected model takes the next free
    /// slot regardless of which engine it belongs to.
    static func toggling(
        _ modelID: WhisperRecognitionModelID,
        in selection: Selection
    ) -> Outcome {
        var order = selection.orderedModelIDs
        if let index = order.firstIndex(of: modelID) {
            order.remove(at: index)
            return .updated(Selection(orderedModelIDs: order))
        }
        guard order.count < slotCapacity else {
            return .rejected(.slotsFull)
        }
        order.append(modelID)
        return .updated(Selection(orderedModelIDs: order))
    }

    /// De-duplicates and caps at `slotCapacity`, preserving pick order. An
    /// empty result is legal: it means the user deselected everything.
    static func normalized(
        _ order: [WhisperRecognitionModelID]
    ) -> [WhisperRecognitionModelID] {
        var seen: Set<WhisperRecognitionModelID> = []
        var deduplicated: [WhisperRecognitionModelID] = []
        for modelID in order where seen.insert(modelID).inserted {
            deduplicated.append(modelID)
            if deduplicated.count == slotCapacity { break }
        }
        return deduplicated
    }

    /// Applies the legacy "use STT2 / don't use STT2" switch to an ordered
    /// selection. Enabling adopts the fixed Turbo candidate as the second pick,
    /// which is what that switch always meant. With nothing selected there is
    /// no STT1 to pair with, so the switch is a no-op.
    static func applyingSTT2Candidate(
        _ enabled: Bool,
        to order: [WhisperRecognitionModelID],
        defaultSTT2: WhisperRecognitionModelID
    ) -> [WhisperRecognitionModelID] {
        let current = normalized(order)
        guard enabled else { return Array(current.prefix(1)) }
        guard current.count < slotCapacity else { return current }
        guard let stt1 = current.first, stt1 != defaultSTT2 else { return current }
        return normalized([stt1, defaultSTT2])
    }
}

/// Slot *assignment* is unrestricted (owner 2026-07-30). What is restricted is
/// what each engine can currently *execute* once recognition starts, and that
/// restriction is real, not a policy choice:
///
/// - The STT2 lane is implemented as a post-pass over the already-extracted
///   audio, driven by the WhisperKit runtime against an installed model folder
///   (`ContentViewModel.performWhisperMenuSTT2Postpass`). Apple
///   SpeechTranscriber is system-managed: it ships no model folder and exposes
///   no post-pass entry point, so it cannot drive that lane yet.
/// - When Apple SpeechTranscriber holds STT1, `startWhisperRecognition()`
///   hands off to `startAppleSpeechTranscriberRecognition()`, which has no
///   post-pass stage at all, so no model can run STT2 behind it yet.
///
/// Both gaps are runtime wiring, not product policy. The user may still make
/// the selection; the lane reports itself blocked with an accurate reason
/// instead of silently doing nothing or claiming the model is not installed.
/// Deleting this type once the Apple post-pass runtime lands is the intended
/// end state.
nonisolated enum SpeechRecognitionEngineLaneCapability {
    nonisolated enum STT2Unavailability: String, Equatable, Sendable {
        /// The model parked in STT2 is system-managed and has no post-pass lane.
        case systemManagedEngineHasNoPostPass = "system_managed_engine_has_no_post_pass"
        /// STT1 is system-managed, so the run never reaches the post-pass stage.
        case systemManagedSTT1RunsWithoutPostPass = "system_managed_stt1_runs_without_post_pass"
    }

    /// Engines whose recognition is managed by the OS rather than by a model
    /// folder this app downloads.
    static func isSystemManagedEngine(_ modelID: WhisperRecognitionModelID) -> Bool {
        modelID == .appleSpeechTranscriber
    }

    /// Every model may be assigned to every slot. This exists so the intent is
    /// greppable and so no caller reintroduces an assignment-time engine gate.
    static func canAssign(
        _ modelID: WhisperRecognitionModelID,
        to slot: SpeechRecognitionModelSlot
    ) -> Bool {
        _ = modelID
        _ = slot
        return true
    }

    /// `nil` when the selected STT2 lane can actually run today.
    static func stt2Unavailability(
        stt1ModelID: WhisperRecognitionModelID?,
        stt2ModelID: WhisperRecognitionModelID?
    ) -> STT2Unavailability? {
        guard let stt2ModelID else { return nil }
        if isSystemManagedEngine(stt2ModelID) {
            return .systemManagedEngineHasNoPostPass
        }
        if let stt1ModelID, isSystemManagedEngine(stt1ModelID) {
            return .systemManagedSTT1RunsWithoutPostPass
        }
        return nil
    }
}
