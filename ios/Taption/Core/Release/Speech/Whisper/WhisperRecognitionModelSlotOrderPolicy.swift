import Foundation

/// Which Auto Caption lane a selected recognition model drives.
nonisolated enum WhisperRecognitionModelSlot: String, Equatable, Codable, CaseIterable, Sendable {
    case stt1 = "STT1"
    case stt2 = "STT2"
}

/// Owner 2026-07-29: the Auto Caption panel exposes ONE model list and the slot
/// a model occupies is decided by the order the user picked it in — first pick
/// is STT1, second pick is STT2. This is the pure, device-free source of truth
/// for that mapping so the panel, the view model and the recognition lanes can
/// never disagree.
///
/// No new model, runtime or third-party dependency is introduced here: the
/// selectable set is exactly `WhisperRecognitionModelCatalog.descriptors`.
nonisolated enum WhisperRecognitionModelSlotOrderPolicy {
    /// STT1 + STT2. There is no third lane.
    static let slotCapacity = 2

    nonisolated struct Selection: Equatable, Sendable {
        let stt1: WhisperRecognitionModelID
        let stt2: WhisperRecognitionModelID?

        init(stt1: WhisperRecognitionModelID, stt2: WhisperRecognitionModelID? = nil) {
            self.stt1 = stt1
            self.stt2 = stt2 == stt1 ? nil : stt2
        }

        var orderedModelIDs: [WhisperRecognitionModelID] {
            stt2.map { [stt1, $0] } ?? [stt1]
        }

        func slot(for modelID: WhisperRecognitionModelID) -> WhisperRecognitionModelSlot? {
            if modelID == stt1 { return .stt1 }
            if let stt2, modelID == stt2 { return .stt2 }
            return nil
        }
    }

    nonisolated enum RejectionReason: String, Equatable, Sendable {
        /// Both lanes already hold a model; free one before picking another.
        case slotsFull = "slots_full"
        /// STT1 must always hold a model, so the last pick cannot be cleared.
        case lastRemainingSlot = "last_remaining_slot"
        /// The model has no STT2 post-pass lane (system-managed transcriber).
        case unsupportedForSTT2 = "unsupported_for_stt2"
    }

    nonisolated enum Outcome: Equatable, Sendable {
        case updated(Selection)
        case rejected(RejectionReason)
    }

    /// The STT2 lane is a WhisperKit post-pass over the same extracted audio.
    /// The system-managed Apple transcriber has no post-pass entry point, so it
    /// is fail-closed to the STT1 lane instead of being silently ignored.
    static func canOccupySTT2(_ modelID: WhisperRecognitionModelID) -> Bool {
        modelID != .appleSpeechTranscriber
    }

    /// Tapping a model row. Already-slotted models are released (releasing STT1
    /// promotes STT2), otherwise the model takes the next free slot.
    static func toggling(_ modelID: WhisperRecognitionModelID, in selection: Selection) -> Outcome {
        if modelID == selection.stt1 {
            guard let promoted = selection.stt2 else {
                return .rejected(.lastRemainingSlot)
            }
            return .updated(Selection(stt1: promoted, stt2: nil))
        }
        if modelID == selection.stt2 {
            return .updated(Selection(stt1: selection.stt1, stt2: nil))
        }
        guard selection.stt2 == nil else {
            return .rejected(.slotsFull)
        }
        guard canOccupySTT2(modelID) else {
            return .rejected(.unsupportedForSTT2)
        }
        return .updated(Selection(stt1: selection.stt1, stt2: modelID))
    }

    /// De-duplicates, caps at `slotCapacity` and guarantees a non-empty order so
    /// STT1 always resolves to a real model.
    static func normalized(
        _ order: [WhisperRecognitionModelID],
        fallbackSTT1: WhisperRecognitionModelID
    ) -> [WhisperRecognitionModelID] {
        var seen: Set<WhisperRecognitionModelID> = []
        var deduplicated: [WhisperRecognitionModelID] = []
        for modelID in order where seen.insert(modelID).inserted {
            deduplicated.append(modelID)
            if deduplicated.count == slotCapacity { break }
        }
        guard let stt1 = deduplicated.first else { return [fallbackSTT1] }
        guard deduplicated.count > 1 else { return [stt1] }
        let stt2 = deduplicated[1]
        // A model that cannot run the post-pass lane must not be parked in STT2.
        return canOccupySTT2(stt2) ? [stt1, stt2] : [stt1]
    }

    /// Applies the legacy "use STT2 / don't use STT2" switch to an ordered
    /// selection. Enabling with both lanes free adopts the fixed Turbo
    /// candidate, which is what that switch always meant.
    static func applyingSTT2Candidate(
        _ enabled: Bool,
        to order: [WhisperRecognitionModelID],
        fallbackSTT1: WhisperRecognitionModelID,
        defaultSTT2: WhisperRecognitionModelID
    ) -> [WhisperRecognitionModelID] {
        let current = normalized(order, fallbackSTT1: fallbackSTT1)
        guard enabled else { return Array(current.prefix(1)) }
        guard current.count < slotCapacity else { return current }
        guard let stt1 = current.first, stt1 != defaultSTT2 else { return current }
        return normalized([stt1, defaultSTT2], fallbackSTT1: fallbackSTT1)
    }
}
