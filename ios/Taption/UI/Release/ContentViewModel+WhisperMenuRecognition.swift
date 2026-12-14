@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechRuntimeKit
import UIKit

nonisolated struct WhisperMenuSTT2PostpassResult: Sendable {
    let laneStatus: WhisperRecognitionEnsembleLaneStatus
    let fields: [String: AutomationLogValue]
    let finalPacket: WhisperRecognitionProgressiveSnapshotPacket?
    /// Raw STT2 decoder rows, before selective assembly. They are diagnostic
    /// evidence only and must never become the editable subtitle document.
    let rawSTT2Rows: [WhisperRecognitionDraftRow]?

    init(
        laneStatus: WhisperRecognitionEnsembleLaneStatus,
        fields: [String: AutomationLogValue],
        finalPacket: WhisperRecognitionProgressiveSnapshotPacket? = nil,
        rawSTT2Rows: [WhisperRecognitionDraftRow]? = nil
    ) {
        self.laneStatus = laneStatus
        self.fields = fields
        self.finalPacket = finalPacket
        self.rawSTT2Rows = rawSTT2Rows
    }
}

nonisolated struct WhisperMenuBatterySnapshot: Sendable {
    let level: Double?
    let state: String
}

nonisolated struct WhisperMenuSTT1ProgressiveResult: Sendable {
    let snapshotCount: Int
    let lastAudioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
    let lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
}

nonisolated enum WhisperMenuContinuedPreparationStage: CaseIterable, Sendable {
    case modelResolved
    case modelPreparationStarted
    case modelPrepared
    case audioPrepared
    case sttStarted

    var autoCaptionProgress: Double {
        switch self {
        case .modelResolved:
            return 0.01
        case .modelPreparationStarted:
            return 0.03
        case .modelPrepared:
            return 0.06
        case .audioPrepared:
            return 0.09
        case .sttStarted:
            return 0.12
        }
    }

    /// Progress published while the model is still loading. A cold Large load
    /// took 289 s on the iPad (PLYSTT1129 log) with the value fixed at
    /// `modelPreparationStarted`, which reads as a stall and lets the system
    /// expire a continued-processing task that reports no progress. The value
    /// rises with the wait and stays below `modelPrepared`.
    static func modelPreparationProgress(elapsed: TimeInterval) -> Double {
        let start = Self.modelPreparationStarted.autoCaptionProgress
        let ceiling = Self.modelPrepared.autoCaptionProgress - 0.001
        guard elapsed.isFinite, elapsed > 0 else { return start }
        let share = 1 - exp(-elapsed / modelPreparationProgressTimeConstant)
        return min(ceiling, start + (ceiling - start) * share)
    }

    static let modelPreparationProgressTimeConstant: TimeInterval = 90
    static let modelPreparationHeartbeatNanoseconds: UInt64 = 2_000_000_000
    static let modelPreparationWaitLogInterval: TimeInterval = 15
}

extension ContentViewModel {
    func selectWhisperRecognitionModel(_ modelID: WhisperRecognitionModelID) {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        guard WhisperRecognitionMenuPresentation.isModelSelectable(modelID) else {
            let availability = AppleSpeechTranscriberModelAvailability.currentStatus
            logAutomation(
                "whisper_menu_model_selection_rejected",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "availability": .string(availability.rawValue),
                    "reason": .string("platform_unavailable"),
                    "status": .string("rejected")
                ]
            )
            return
        }
        // STTUNI1213: only an installed Cohere checkpoint or a connected cloud
        // engine can take a lane. One that already holds a lane can always be
        // released, so a pick whose files or key are gone is never stuck.
        if modelID.isOptionalEngine,
           whisperRecognitionMenuState.slot(for: modelID) == nil,
           !SpeechRecognitionOptionalEngineStatus.current.isReady(modelID) {
            logAutomation(
                "whisper_menu_model_selection_rejected",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string(
                        modelID.listGroup == .cloud ? "cloud_not_connected" : "model_not_installed"
                    ),
                    "status": .string("rejected")
                ]
            )
            return
        }
        // Owner 2026-07-29: one unified model list. The tap order decides the
        // lane — first pick is STT1, second pick is STT2 — so a row tap toggles
        // slot membership instead of moving a single radio selection.
        // Owner 2026-07-30 (iPad 668 log: 6x `last_remaining_slot`, 11x
        // `unsupported_for_stt2`, STT1 pinned to Small across all 27 events):
        // both of those refusals are gone. A tap on a selected model always
        // releases it, and every model may take either slot.
        let previousSelection = whisperRecognitionMenuState.modelSlotSelection
        let outcome = SpeechRecognitionModelSlotOrderPolicy.toggling(modelID, in: previousSelection)
        guard case .updated(let selection) = outcome else {
            guard case .rejected(let reason) = outcome else { return }
            logAutomation(
                "whisper_menu_model_selection_rejected",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "stt1_model_id": .string(previousSelection.stt1?.rawValue ?? ""),
                    "stt2_model_id": .string(previousSelection.stt2?.rawValue ?? ""),
                    "reason": .string(reason.rawValue),
                    "status": .string("rejected")
                ]
            )
            // Keep the feedback on the panel's own status line, which is the
            // established carrier for Auto Caption operational text.
            updateWhisperRecognitionMenuState(
                phase: whisperRecognitionMenuState.phase,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: Self.whisperMenuSlotRejectionStatusText(reason)
            )
            return
        }
        let slot = selection.slot(for: modelID)
        // From here the selection is the user's, so launch hydration may no
        // longer complete it with whatever it finds on disk.
        whisperMenuUserChoseModelExplicitly = true
        updateWhisperRecognitionMenuState(
            modelSelectionOrder: selection.orderedModelIDs,
            phase: whisperRecognitionMenuState.phase.isBusy ? whisperRecognitionMenuState.phase : .idle,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: Self.whisperMenuSlotSelectionDetailText(
                modelName: descriptor?.displayName
                    ?? SpeechRecognitionModelList.displayName(for: modelID),
                slot: slot
            ),
            // A selection change re-states both recognition lanes from the new
            // selection. Carrying the previous STT1 status forward is what made
            // the status window print `STT1 off` for a selected model, and it
            // would equally carry a finished run's `complete` into a fresh pick.
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: selection.stt1 == nil ? .off : .on,
                stt2: selection.stt2 == nil ? .off : .queued,
                vad: whisperMenuCurrentLaneStatus(.vad, fallback: .on)
            )
        )
        logAutomation(
            "whisper_menu_model_selected",
            fields: [
                "model_id": .string(modelID.rawValue),
                "gate": .string(descriptor?.gate.rawValue ?? "unknown"),
                "assigned_slot": .string(slot?.rawValue ?? "none"),
                "stt1_model_id": .string(selection.stt1?.rawValue ?? ""),
                "stt2_model_id": .string(selection.stt2?.rawValue ?? ""),
                "selection_order": .string(selection.orderedModelIDs.map(\.rawValue).joined(separator: ",")),
                "stt2_lane_unavailable_reason": .string(
                    SpeechRecognitionEngineLaneCapability.stt2Unavailability(
                        stt1ModelID: selection.stt1,
                        stt2ModelID: selection.stt2
                    )?.rawValue ?? ""
                ),
                "status": .string("ok")
            ]
        )
        // STT2 is a post-pass. Selecting it must not cancel or replace the
        // in-flight STT1 prewarm that the primary recognition pass will reuse.
        switch slot {
        case .stt1:
            prewarmWhisperMenuModelIfAvailable(
                modelID,
                reason: "model_selected"
            )
        case .stt2:
            prewarmWhisperSTT2CandidateModelIfAvailable(reason: "stt2_slot_selected")
        case nil:
            break
        }
    }

    /// Pin `modelID` to the STT1 lane, keeping any STT2 pick that is still
    /// distinct. Panel taps go through `selectWhisperRecognitionModel`, which is
    /// order-based; automation and recovery paths that need one specific STT1
    /// model use this instead.
    func setWhisperRecognitionSTT1Model(_ modelID: WhisperRecognitionModelID) {
        updateWhisperRecognitionMenuState(
            selectedModelID: modelID,
            phase: whisperRecognitionMenuState.phase.isBusy ? whisperRecognitionMenuState.phase : .idle,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: Self.whisperMenuSlotSelectionDetailText(
                modelName: WhisperRecognitionModelCatalog.descriptor(for: modelID)?.displayName
                    ?? modelID.rawValue,
                slot: .stt1
            )
        )
        prewarmWhisperMenuModelIfAvailable(modelID, reason: "model_pinned_stt1")
    }

    static func whisperMenuSlotSelectionDetailText(
        modelName: String,
        slot: SpeechRecognitionModelSlot?
    ) -> String {
        guard let slot else { return "\(modelName) cleared" }
        return "\(modelName) · \(slot.rawValue)"
    }

    static func whisperMenuSlotRejectionStatusText(
        _ reason: SpeechRecognitionModelSlotOrderPolicy.RejectionReason
    ) -> String {
        switch reason {
        case .slotsFull:
            return "STT1 and STT2 are both set. Tap a selected model to free a slot."
        }
    }

    func prewarmSelectedWhisperRecognitionModelForMenu(
        fileManager: FileManager = .default
    ) {
        // The menu must open on a selection a run could actually execute, so
        // the resolution publishes BEFORE the popup renders its rows and its
        // start gate. This callback owns that publication; nothing here waits
        // for a later tick.
        resolveWhisperRecognitionSelectionForInstalledModels(reason: "menu_opened")
        prewarmWhisperMenuModelIfAvailable(
            whisperRecognitionMenuState.selectedModelID,
            reason: "popup_opened",
            fileManager: fileManager
        )
    }

    /// Rewrites the STT1/STT2 picks whose model is not on disk (owner
    /// 2026-08-05). A missing pick is replaced by the Apple engine rather than
    /// left pointing at a model that cannot run, and the downgrade is logged so
    /// the field log explains the switch. Returns whether anything changed.
    @discardableResult
    func resolveWhisperRecognitionSelectionForInstalledModels(reason: String) -> Bool {
        guard !whisperMenuSavedSelectionAwaitingModelRestore
                || !whisperRecognitionMenuState.installedModelIDs.isEmpty else {
            return false
        }
        let previousOrder = whisperRecognitionMenuState.modelSelectionOrder
        // STTUNI1213: an installed Cohere checkpoint and a connected cloud
        // engine are as ready as a downloaded Whisper model, so they keep
        // their lane; one that is no longer ready is replaced like any other.
        let resolution = SpeechRecognitionInstalledModelResolution.resolving(
            order: previousOrder,
            installedModelIDs: whisperRecognitionMenuState.installedModelIDs.union(
                previousOrder.contains(where: \.isOptionalEngine)
                    ? SpeechRecognitionOptionalEngineStatus.current.readyModelIDs
                    : []
            ),
            appleSpeechEnabled: AppleSpeechTranscriberModelAvailability.isEnabledOnCurrentDevice
        )
        guard resolution.didChange, resolution.orderedModelIDs != previousOrder else {
            return false
        }
        applyResolvedWhisperRecognitionSelection(
            resolution.orderedModelIDs,
            previousOrder: previousOrder,
            removedModelIDs: resolution.removedModelIDs,
            downgradeReason: resolution.downgradeReason?.rawValue ?? "",
            trigger: reason
        )
        return true
    }

    /// Completes the unresolved launch default once the disk scan says which
    /// models exist. It runs only while the user has not picked anything, so a
    /// download that lands later can never steal the lane.
    func adoptWhisperRecognitionLaunchDefaultForInstalledModels(reason: String) {
        guard !whisperMenuUserChoseModelExplicitly else {
            resolveWhisperRecognitionSelectionForInstalledModels(reason: reason)
            return
        }
        let previousOrder = whisperRecognitionMenuState.modelSelectionOrder
        let launchDefault = SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
            installedModelIDs: whisperRecognitionMenuState.installedModelIDs,
            appleSpeechEnabled: AppleSpeechTranscriberModelAvailability.isEnabledOnCurrentDevice
        )
        guard launchDefault != previousOrder else { return }
        applyResolvedWhisperRecognitionSelection(
            launchDefault,
            previousOrder: previousOrder,
            removedModelIDs: previousOrder.filter { !launchDefault.contains($0) },
            downgradeReason: "launch_default",
            trigger: reason
        )
    }

    private func applyResolvedWhisperRecognitionSelection(
        _ resolvedOrder: [WhisperRecognitionModelID],
        previousOrder: [WhisperRecognitionModelID],
        removedModelIDs: [WhisperRecognitionModelID],
        downgradeReason: String,
        trigger: String
    ) {
        updateWhisperRecognitionMenuState(
            modelSelectionOrder: resolvedOrder,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText,
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: resolvedOrder.isEmpty ? .off : .on,
                stt2: resolvedOrder.count > 1 ? .queued : .off,
                vad: whisperMenuCurrentLaneStatus(.vad, fallback: .on)
            )
        )
        logAutomation(
            "whisper_menu_model_selection_resolved",
            fields: [
                "trigger": .string(trigger),
                "reason": .string(downgradeReason),
                "previous_selection_order": .string(
                    previousOrder.map(\.rawValue).joined(separator: ",")
                ),
                "resolved_selection_order": .string(
                    resolvedOrder.map(\.rawValue).joined(separator: ",")
                ),
                "removed_model_ids": .string(
                    removedModelIDs.map(\.rawValue).joined(separator: ",")
                ),
                "stt1_model_id": .string(resolvedOrder.first?.rawValue ?? ""),
                "installed_model_count": .int(
                    whisperRecognitionMenuState.installedModelIDs.count
                ),
                "apple_speech_status": .string(
                    AppleSpeechTranscriberModelAvailability.currentStatus.rawValue
                ),
                "status": .string("ok")
            ]
        )
    }

    func prewarmSelectedWhisperRecognitionModelForEditorReady(
        environment: [String: String],
        fileManager: FileManager = .default
    ) {
        guard Self.whisperEditorReadyPrewarmIsEnabled(environment: environment) else { return }
        guard installedWhisperMenuModelURL(
            for: whisperRecognitionMenuState.selectedModelID,
            fileManager: fileManager
        ) != nil else { return }
        prewarmWhisperMenuModelIfAvailable(
            whisperRecognitionMenuState.selectedModelID,
            reason: "editor_ready",
            fileManager: fileManager
        )
    }

    func hydrateWhisperMenuInstalledModelsFromDisk(
        reason: String,
        fileManager: FileManager = .default
    ) {
        applyRestoredWhisperMenuModels(
            Self.restoredWhisperMenuModels(fileManager: fileManager),
            reason: reason
        )
    }

    /// Launch-only hydration that keeps the editor responsive immediately after
    /// appear. `restoredWhisperMenuModels` reads every installed Whisper model
    /// directory and SHA-256 hashes its full contents (large multilingual /
    /// turbo models are GB-scale); running it synchronously on `onAppear`
    /// hijacked the main actor at startup and stalled the first edit gestures.
    /// The heavy disk read + digest now runs off the main actor; only the
    /// menu-state apply (and the chained editor-ready prewarm, which depends on
    /// the installed set) run back on the main actor. Model integrity is still
    /// fully verified — just off the launch critical path.
    func hydrateWhisperMenuInstalledModelsFromDiskInBackground(
        reason: String,
        thenPrewarmWith prewarmEnvironment: [String: String],
        restore: @escaping @Sendable () async -> WhisperMenuRestoredModels = {
            ContentViewModel.restoredWhisperMenuModels(fileManager: .default)
        }
    ) {
        guard whisperMenuLaunchHydrationTask == nil else {
            logAutomation(
                "whisper_menu_model_cache_restore_skipped",
                fields: [
                    "reason": .string(reason),
                    "status": .string("already_in_flight")
                ]
            )
            return
        }
        let startingInstalledModelIDs = whisperRecognitionMenuState.installedModelIDs
        let startingInstallInfosByID = whisperRecognitionMenuState.modelInstallInfosByID
        whisperMenuLaunchHydrationTask = Task { @MainActor [weak self] in
            let restored = await Task.detached(priority: .utility) {
                await restore()
            }.value
            guard let self else { return }
            defer { self.whisperMenuLaunchHydrationTask = nil }
            guard self.whisperRecognitionMenuState.installedModelIDs == startingInstalledModelIDs,
                  self.whisperRecognitionMenuState.modelInstallInfosByID == startingInstallInfosByID else {
                // A download/delete/repair completed while the detached disk scan
                // was running. Applying its older snapshot could resurrect a
                // deleted model or overwrite newer install metadata, so retain the
                // live state and only continue the normal editor-ready prewarm.
                self.logAutomation(
                    "whisper_menu_model_cache_restore_skipped",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("storage_state_changed")
                    ]
                )
                self.whisperMenuSavedSelectionAwaitingModelRestore = false
                self.adoptWhisperRecognitionLaunchDefaultForInstalledModels(reason: reason)
                self.prewarmSelectedWhisperRecognitionModelForEditorReady(
                    environment: prewarmEnvironment
                )
                return
            }
            self.applyRestoredWhisperMenuModels(restored, reason: reason)
            self.prewarmSelectedWhisperRecognitionModelForEditorReady(
                environment: prewarmEnvironment
            )
        }
    }

    private func applyRestoredWhisperMenuModels(
        _ restored: WhisperMenuRestoredModels,
        reason: String
    ) {
        guard !restored.installedModelIDs.isEmpty else {
            whisperMenuSavedSelectionAwaitingModelRestore = false
            logAutomation(
                "whisper_menu_model_cache_restore_skipped",
                fields: [
                    "reason": .string(reason),
                    "restored_model_count": .int(0),
                    "checksum_mismatch_model_count": .int(restored.checksumMismatchModelIDs.count),
                    "checksum_mismatch_model_ids": .string(restored.checksumMismatchModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "checksum_mismatch_repaired_model_count": .int(restored.checksumMismatchRepairedModelIDs.count),
                    "checksum_mismatch_repaired_model_ids": .string(restored.checksumMismatchRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "checksum_unreadable_model_count": .int(restored.checksumUnreadableModelIDs.count),
                    "checksum_unreadable_model_ids": .string(restored.checksumUnreadableModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "partial_repaired_model_count": .int(restored.partialRepairedModelIDs.count),
                    "partial_repaired_model_ids": .string(restored.partialRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "partial_repair_failed_model_count": .int(restored.partialRepairFailedModelIDs.count),
                    "partial_repair_failed_model_ids": .string(restored.partialRepairFailedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "status": .string("empty")
                ]
            )
            adoptWhisperRecognitionLaunchDefaultForInstalledModels(reason: reason)
            return
        }

        whisperMenuModelURLsByID.merge(restored.modelURLsByID) { _, new in new }
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.formUnion(restored.installedModelIDs)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos.merge(restored.installInfosByID) { _, new in new }
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        logAutomation(
            "whisper_menu_model_cache_restored",
            fields: [
                "reason": .string(reason),
                "restored_model_count": .int(restored.installedModelIDs.count),
                "restored_model_ids": .string(restored.installedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "migrated_model_count": .int(restored.migratedModelIDs.count),
                "migrated_model_ids": .string(restored.migratedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_verified_model_count": .int(restored.checksumVerifiedModelIDs.count),
                "checksum_verified_model_ids": .string(restored.checksumVerifiedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_mismatch_model_count": .int(restored.checksumMismatchModelIDs.count),
                "checksum_mismatch_model_ids": .string(restored.checksumMismatchModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_mismatch_repaired_model_count": .int(restored.checksumMismatchRepairedModelIDs.count),
                "checksum_mismatch_repaired_model_ids": .string(restored.checksumMismatchRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_unreadable_model_count": .int(restored.checksumUnreadableModelIDs.count),
                "checksum_unreadable_model_ids": .string(restored.checksumUnreadableModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "partial_repaired_model_count": .int(restored.partialRepairedModelIDs.count),
                "partial_repaired_model_ids": .string(restored.partialRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "partial_repair_failed_model_count": .int(restored.partialRepairFailedModelIDs.count),
                "partial_repair_failed_model_ids": .string(restored.partialRepairFailedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "status": .string("ok")
            ]
        )
        whisperMenuSavedSelectionAwaitingModelRestore = false
        if didForceModelStorageFixture {
            // Launch hydration can finish after the UI-test fixture has pinned
            // its selected model. Keep that deterministic choice and never prewarm the fake
            // artifacts through the normal selection path.
            selectWhisperMenuModelForModelStorageFixture(
                Self.whisperModelStorageFixtureSelectedModelID
            )
        } else {
            // The disk scan is the first moment the app knows which models
            // exist, so complete the launch default while the user has picked
            // nothing.
            adoptWhisperRecognitionLaunchDefaultForInstalledModels(reason: reason)
        }
    }

    func setWhisperRecognitionSTT2CandidateEnabled(_ enabled: Bool) {
        guard showsWhisperSTT2CandidateControls else {
            var fields = Self.whisperMenuSTT2CandidateFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            )
            fields.merge(
                Self.whisperMenuRuntimeContextFields(
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "not_run"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields["requested_stt2_candidate_enabled"] = .bool(enabled)
            fields["current_stt2_candidate_enabled"] = .bool(whisperRecognitionMenuState.usesSTT2Candidate)
            fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
            fields["reason"] = .string("internal_only")
            logAutomation(
                "whisper_menu_stt2_candidate_toggle_ignored",
                fields: fields
            )
            return
        }

        guard !whisperRecognitionMenuState.phase.isBusy else {
            var fields = Self.whisperMenuSTT2CandidateFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            )
            fields.merge(
                Self.whisperMenuRuntimeContextFields(
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "not_run"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields["requested_stt2_candidate_enabled"] = .bool(enabled)
            fields["current_stt2_candidate_enabled"] = .bool(whisperRecognitionMenuState.usesSTT2Candidate)
            fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
            fields["reason"] = .string("busy")
            logAutomation(
                "whisper_menu_stt2_candidate_toggle_ignored",
                fields: fields
            )
            return
        }

        let candidate = WhisperRecognitionSTT2Candidate.fixed
        updateWhisperRecognitionMenuState(
            usesSTT2Candidate: enabled,
            usesFullSTT2Comparison: enabled ? nil : false,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: enabled ? "Selective STT2 enabled" : "STT2 disabled",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: whisperRecognitionMenuState.stt1ConfigurationStatus,
                stt2: enabled ? .queued : .off,
                vad: whisperMenuCurrentLaneStatus(.vad, fallback: .on)
            )
        )
        var fields = Self.whisperMenuSTT2CandidateFields(
            enabled: enabled,
            runtimeStatus: enabled ? "gated_not_run" : "off"
        )
        fields.merge(
            Self.whisperMenuRuntimeContextFields(
                resourceProfile: DeviceResourceManager.currentProfile(),
                vadRuntimeStatus: "not_run"
            ),
            uniquingKeysWith: { _, new in new }
        )
        fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
        fields["candidate_model_id"] = .string(candidate.runtimeModelID.rawValue)
        logAutomation("whisper_menu_stt2_candidate_toggled", fields: fields)
        if enabled {
            prewarmWhisperSTT2CandidateModelIfAvailable(reason: "stt2_candidate_queued")
        }
    }

    func setWhisperRecognitionSTT2FullComparisonEnabled(_ enabled: Bool) {
        guard showsWhisperSTT2CandidateControls else {
            logAutomation(
                "whisper_menu_stt2_full_comparison_toggle_ignored",
                fields: [
                    "requested_enabled": .bool(enabled),
                    "reason": .string("internal_only")
                ]
            )
            return
        }
        guard !whisperRecognitionMenuState.phase.isBusy else {
            logAutomation(
                "whisper_menu_stt2_full_comparison_toggle_ignored",
                fields: [
                    "requested_enabled": .bool(enabled),
                    "reason": .string("busy")
                ]
            )
            return
        }
        guard UIDevice.current.userInterfaceIdiom != .phone || !enabled else {
            logAutomation(
                "whisper_menu_stt2_full_comparison_toggle_ignored",
                fields: [
                    "requested_enabled": .bool(enabled),
                    "reason": .string("iphone_full_comparison_disabled")
                ]
            )
            return
        }
        updateWhisperRecognitionMenuState(
            usesSTT2Candidate: enabled ? true : whisperRecognitionMenuState.usesSTT2Candidate,
            usesFullSTT2Comparison: enabled,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: enabled ? "Full STT2 comparison enabled" : "Selective STT2 enabled"
        )
        logAutomation(
            "whisper_menu_stt2_full_comparison_toggled",
            fields: [
                "enabled": .bool(enabled),
                "stt2_enabled": .bool(enabled || whisperRecognitionMenuState.usesSTT2Candidate),
                "status": .string("ok")
            ]
        )
    }

    func downloadSelectedWhisperRecognitionModel(
        fileManager: FileManager = .default
    ) {
        downloadWhisperRecognitionModel(
            whisperRecognitionMenuState.selectedModelID,
            fileManager: fileManager
        )
    }

    func downloadWhisperRecognitionModel(
        _ modelID: WhisperRecognitionModelID,
        fileManager: FileManager = .default
    ) {
        // STTUNI1213: Cohere checkpoints download through their own pinned
        // installer and cloud engines download nothing; neither may enter the
        // WhisperKit download.
        guard !modelID.isOptionalEngine else {
            rejectWhisperMenuAction("download_model", modelID: modelID, reason: "not_a_whisperkit_model")
            return
        }
        guard canRunWhisperMenuModelOperation else { return }
        // A complete local directory is reused only when it also matches the
        // pinned manifest (restore applies the same rule); a drifted pinned
        // model falls through to a fresh download.
        var cachedCopy: (url: URL, checksum: String)?
        if let modelURL = installedWhisperMenuModelURL(for: modelID, fileManager: fileManager) {
            let installChecksum = (try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [Self.whisperMenuModelInstallInfoFilename]
            )) ?? whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.checksum ?? ""
            if Self.whisperMenuModelMatchesPinnedManifest(
                modelID: modelID,
                modelURL: modelURL,
                checksum: installChecksum
            ) {
                cachedCopy = (modelURL, installChecksum)
            }
        }
        if let (modelURL, installChecksum) = cachedCopy {
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: modelURL,
                checksum: installChecksum
            )
            Self.writeWhisperMenuModelInstallInfo(
                installInfo,
                modelURL: modelURL,
                fileManager: fileManager
            )
            whisperMenuModelURLsByID[modelID] = modelURL
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) ready",
                installInfo: installInfo
            )
            var fields = whisperMenuModelAvailabilityFields(modelID)
            fields.merge(
                [
                    "model_id": .string(modelID.rawValue),
                    "runtime_variant": .string(installInfo.runtimeVariant),
                    "installed_version": .string(installInfo.installedVersion),
                    "available_version": .string(installInfo.availableVersion),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "status": .string("ready")
                ],
                uniquingKeysWith: { _, new in new }
            )
            logAutomation(
                "whisper_menu_model_download_skipped_local_cache",
                fields: fields
            )
            prewarmWhisperMenuModelIfAvailable(
                modelID,
                reason: "local_cache_restored",
                fileManager: fileManager
            )
            return
        }
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("download_model", modelID: modelID, reason: "model_gate")
            return
        }
        if let shortfall = whisperMenuModelDownloadSpaceShortfall(modelID) {
            reportWhisperMenuModelDownloadSpaceShortfall(modelID: modelID, shortfall: shortfall)
            return
        }

        updateWhisperRecognitionMenuState(
            downloadingModelID: modelID,
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Downloading \(whisperMenuModelDisplayName(modelID))"
        )
        var fields = whisperMenuModelAvailabilityFields(modelID)
        fields.merge(
            [
                "model_id": .string(modelID.rawValue),
                "runtime_variant": .string(
                    WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                ),
                "status": .string("started")
            ],
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_menu_model_download_started", fields: fields)

        let requestID = beginWhisperModelDownloadRequest()
        startWhisperModelDownloadProgressTicker(modelID: modelID, requestID: requestID)
        whisperModelDownloadModelID = modelID
        whisperModelDownloadTask = Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDownload(modelID: modelID, requestID: requestID)
        }
    }

    func updateSelectedWhisperRecognitionModel() {
        updateWhisperRecognitionModel(whisperRecognitionMenuState.selectedModelID)
    }

    /// Per-row update from the unified model list: the row that owns the update
    /// action is not necessarily the STT1 pick anymore.
    func updateWhisperRecognitionModel(_ modelID: WhisperRecognitionModelID) {
        guard canRunWhisperMenuModelOperation else { return }
        guard whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.isUpdateAvailable == true else {
            logAutomation(
                "whisper_menu_model_update_ignored",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string("no_update_available"),
                    "status": .string("ignored")
                ]
            )
            return
        }
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("update_model", modelID: modelID, reason: "model_gate")
            return
        }
        updateWhisperRecognitionMenuState(
            downloadingModelID: modelID,
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Updating \(whisperMenuModelDisplayName(modelID))"
        )
        logAutomation(
            "whisper_menu_model_update_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "installed_version": .string(whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.installedVersion ?? ""),
                "available_version": .string(whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.availableVersion ?? ""),
                "status": .string("started")
            ]
        )
        let requestID = beginWhisperModelDownloadRequest()
        startWhisperModelDownloadProgressTicker(modelID: modelID, requestID: requestID)
        whisperModelDownloadModelID = modelID
        whisperModelDownloadTask = Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDownload(modelID: modelID, requestID: requestID)
        }
    }

    func cancelWhisperRecognitionModelDownload(
        fileManager: FileManager = .default
    ) {
        let modelID = whisperRecognitionMenuState.downloadingModelID
            ?? whisperModelDownloadModelID
            ?? whisperRecognitionMenuState.selectedModelID
        guard let task = whisperModelDownloadTask else {
            logAutomation(
                "whisper_menu_model_download_cancel_ignored",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string("not_downloading")
                ]
            )
            return
        }
        let requestID = whisperModelDownloadRequestID
        whisperModelDownloadRequestID = nil
        task.cancel()
        whisperModelDownloadTask = nil
        whisperModelDownloadModelID = nil
        if let requestID,
           whisperModelDownloadProgressRequestID == requestID {
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
            whisperModelDownloadProgressRequestID = nil
        }
        cleanupWhisperMenuPartialDownload(
            modelID: modelID,
            reason: "download_cancelled",
            fileManager: fileManager
        )
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: "Model download cancelled"
        )
        logAutomation(
            "whisper_menu_model_download_cancelled",
            fields: [
                "model_id": .string(modelID.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "status": .string("cancelled")
            ]
        )
    }

    func deleteSelectedWhisperRecognitionModel(
        fileManager: FileManager = .default
    ) {
        deleteWhisperRecognitionModel(
            whisperRecognitionMenuState.selectedModelID,
            fileManager: fileManager
        )
    }

    func deleteWhisperRecognitionModel(
        _ modelID: WhisperRecognitionModelID,
        fileManager: FileManager = .default
    ) {
        if whisperModelDownloadTask != nil {
            cancelWhisperRecognitionModelDownload(fileManager: fileManager)
        }
        if whisperRecognitionMenuState.isRecognitionRunning {
            stopWhisperRecognition()
        }
        guard whisperMenuModelCanDelete(modelID) else {
            rejectWhisperMenuAction("delete_model", modelID: modelID, reason: "model_gate")
            return
        }

        updateWhisperRecognitionMenuState(
            phase: .deleting,
            progressFraction: 0,
            detailText: "Deleting \(whisperMenuModelDisplayName(modelID))"
        )
        logAutomation(
            "whisper_menu_model_delete_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "runtime_download_supported": .bool(whisperMenuModelCanDownload(modelID)),
                "status": .string("started")
            ]
        )

        Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDelete(
                modelID: modelID,
                fileManager: fileManager
            )
        }
    }

    var canRunWhisperMenuModelOperation: Bool {
        guard !isWhisperDownloadCacheReclaimInProgress else {
            logAutomation(
                "whisper_menu_action_ignored",
                fields: [
                    "reason": .string("download_cache_cleanup"),
                    "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                ]
            )
            return false
        }
        guard !whisperRecognitionMenuState.phase.isBusy else {
            logAutomation(
                "whisper_menu_action_ignored",
                fields: [
                    "reason": .string("busy"),
                    "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                ]
            )
            return false
        }
        return true
    }

    private func prewarmWhisperMenuModelIfAvailable(
        _ modelID: WhisperRecognitionModelID,
        reason: String,
        fileManager: FileManager = .default
    ) {
        var predecessorTask: Task<WhisperKitRecognitionPreparationResult?, Never>?
        // STTUNI1213: a Cohere or cloud model has no WhisperKit runtime to warm.
        guard !modelID.isOptionalEngine else {
            logWhisperMenuModelPrewarmSkipped(
                modelID: modelID,
                reason: "not_a_whisperkit_model",
                trigger: reason
            )
            return
        }
        guard modelID != .appleSpeechTranscriber else {
            logWhisperMenuModelPrewarmSkipped(
                modelID: modelID,
                reason: "system_managed",
                trigger: reason
            )
            return
        }
        if let prewarmModelID = whisperModelPrewarmModelID,
           prewarmModelID != modelID {
            predecessorTask = requestCancelWhisperMenuModelPrewarm(
                reason: "selected_model_changed"
            )
        }
        guard whisperMenuModelIsReadyForRecognition(modelID) || whisperMenuModelCanDownload(modelID) else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "model_gate", trigger: reason)
            return
        }
        guard !whisperRecognitionMenuState.isRecognitionRunning else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "recognition_running", trigger: reason)
            return
        }
        guard let modelURL = installedWhisperMenuModelURL(
            for: modelID,
            fileManager: fileManager
        ) else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "model_missing", trigger: reason)
            return
        }
        guard Self.whisperMenuPassivePrewarmIsEnabled(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone
        ) else {
            logWhisperMenuModelPrewarmSkipped(
                modelID: modelID,
                reason: "phone_recognition_owned_prepare",
                trigger: reason
            )
            return
        }

        let modelPath = modelURL.standardizedFileURL.path
        if whisperModelPrewarmModelID == modelID,
           whisperModelPrewarmModelPath == modelPath,
           whisperModelPrewarmTask != nil {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "existing_task", trigger: reason)
            return
        }
        if whisperModelPrewarmTask != nil {
            predecessorTask = requestCancelWhisperMenuModelPrewarm(
                reason: "model_path_changed"
            )
        }

        whisperMenuModelURLsByID[modelID] = modelURL
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )

        logAutomation(
            "whisper_menu_model_prewarm_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "trigger": .string(reason),
                "queued_after_cancelled_prewarm": .bool(predecessorTask != nil),
                "status": .string("started")
            ]
        )

        let runtime = whisperRecognitionRuntime
        whisperModelPrewarmModelID = modelID
        whisperModelPrewarmModelPath = modelPath
        whisperModelPrewarmTask = Task(priority: .utility) { [weak self] in
            do {
                if let predecessorTask {
                    _ = await predecessorTask.value
                    try Task.checkCancellation()
                }
                while true {
                    try Task.checkCancellation()
                    let signals = AdaptiveResourceGovernor.shared.currentEffectiveSignals
                    if Self.whisperMenuPassivePrewarmIsEnabled(
                        isPhone: false,
                        isInteractionCritical: signals.isInteractionCritical,
                        editActive: self?.timelineDragSession != nil,
                        thermalState: signals.thermalState,
                        recognitionWaiting: self?.whisperModelPrewarmRecognitionDemand == true
                    ) { break }
                    try await Task.sleep(
                        nanoseconds: BackgroundAnalysisCheckpointPolicy.gateRetryNanoseconds
                    )
                }
                try Task.checkCancellation()
                let finalSignals = AdaptiveResourceGovernor.shared.currentEffectiveSignals
                guard Self.whisperMenuPassivePrewarmIsEnabled(
                    isPhone: false,
                    isInteractionCritical: finalSignals.isInteractionCritical,
                    editActive: self?.timelineDragSession != nil,
                    thermalState: finalSignals.thermalState,
                    recognitionWaiting: self?.whisperModelPrewarmRecognitionDemand == true
                ) else {
                    throw CancellationError()
                }
                let result = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                // Passive preparation only warms the installed model. The
                // recognition handoff still verifies every artifact byte once
                // before decoding; hashing here repeated the same IO there.
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_completed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "artifact_verification_status": .string("deferred_until_recognition"),
                            "trigger": .string(reason),
                            "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
                            "whisperkit_cache_hit": .bool(result.cacheHit),
                            "model_prepare_joined_in_flight": .bool(result.joinedInFlight),
                            "status": .string("ok")
                        ]
                    )
                }
                return result
            } catch is CancellationError {
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_cancelled",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "status": .string("cancelled")
                        ]
                    )
                }
                return nil
            } catch {
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_failed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "error": .string(String(describing: error)),
                            "status": .string("failed")
                        ]
                    )
                }
                return nil
            }
        }
    }

    static func whisperEditorReadyPrewarmIsEnabled(environment: [String: String]) -> Bool {
        guard environment["TAPTION_ENABLE_WHISPER_EDITOR_READY_PREWARM"] == "1" else {
            return false
        }
        let disabledFlags = [
            "TAPTION_WHISPER_DEVICE_PROOF",
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF",
            "TAPTION_BETA_DEVICE_TEST",
            "TAPTION_DISABLE_WHISPER_EDITOR_READY_PREWARM",
            // DEX-104: fixture model artifacts are fake — never prewarm them.
            whisperModelStorageFixtureEnvironmentKey
        ]
        return !disabledFlags.contains { environment[$0] == "1" }
    }

    nonisolated static func whisperMenuPassivePrewarmIsEnabled(
        isPhone: Bool,
        isInteractionCritical: Bool = false,
        editActive: Bool = false,
        thermalState: ProcessInfo.ThermalState = .nominal,
        recognitionWaiting: Bool = false
    ) -> Bool {
        guard !isPhone else { return false }
        // A recognition run that waits on this prewarm made the load required
        // work. The gates below hold back optional work only; with them still
        // applied the run sat at "model preparation started" for as long as
        // the device stayed hot or an edit stayed open (STT3PC1206).
        if recognitionWaiting { return true }
        // Heat: the THM018 ladder admits optional work below `.critical`.
        return !isInteractionCritical && !editActive
            && ThermalWorkloadPolicy.admitsNewOptionalWork(thermalState)
    }

    @discardableResult
    func requestCancelWhisperMenuModelPrewarm(
        modelID: WhisperRecognitionModelID? = nil,
        reason: String
    ) -> Task<WhisperKitRecognitionPreparationResult?, Never>? {
        guard let task = whisperModelPrewarmTask else { return nil }
        if let modelID, whisperModelPrewarmModelID != modelID {
            return nil
        }
        let cancelledModelID = whisperModelPrewarmModelID
        let cancelledModelPath = whisperModelPrewarmModelPath
        task.cancel()
        whisperModelPrewarmTask = nil
        whisperModelPrewarmModelID = nil
        whisperModelPrewarmModelPath = nil
        whisperModelPrewarmRecognitionDemand = false
        logAutomation(
            "whisper_menu_model_prewarm_cancel_requested",
            fields: [
                "model_id": .string(cancelledModelID?.rawValue ?? ""),
                "model_path_tail": .string(URL(fileURLWithPath: cancelledModelPath ?? "").lastPathComponent),
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
        return task
    }

    private func cancelWhisperMenuModelPrewarmAndWait(
        modelID: WhisperRecognitionModelID,
        reason: String
    ) async {
        guard let task = requestCancelWhisperMenuModelPrewarm(modelID: modelID, reason: reason) else {
            return
        }
        _ = await task.value
    }

    func prepareWhisperMenuModelForRecognition(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        requestID: UUID? = nil,
        activityReporter: (@Sendable (WhisperRecognitionRuntimeActivity) -> Void)? = nil
    ) async throws -> WhisperKitRecognitionPreparationResult {
        activityReporter?(.init(operation: .loadingModel))
        if let requestID {
            try checkWhisperRecognitionRequest(requestID)
        }
        let modelPath = modelURL.standardizedFileURL.path
        updateAutoCaptionContinuedAnalysis(
            .autoCaption,
            progress: WhisperMenuContinuedPreparationStage.modelPreparationStarted.autoCaptionProgress
        )
        let preparationHeartbeat = startWhisperMenuModelPreparationHeartbeat(
            modelID: modelID,
            requestID: requestID
        )
        defer { preparationHeartbeat.cancel() }
        if whisperModelPrewarmModelID == modelID,
           whisperModelPrewarmModelPath == modelPath,
           let prewarmTask = whisperModelPrewarmTask {
            if UIDevice.current.userInterfaceIdiom == .phone {
                _ = requestCancelWhisperMenuModelPrewarm(
                    modelID: modelID,
                    reason: "recognition_owned_prepare"
                )
                logAutomation(
                    "whisper_menu_model_prewarm_handed_off",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "recognition_prepare_source": .string("recognition_owned_prepare"),
                        "status": .string("cancelled_without_await")
                    ]
                )
            } else {
                logAutomation(
                    "whisper_menu_model_prewarm_await_started",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "status": .string("started")
                    ]
                )
                let recognitionPrepareAwaitStarted = ProcessInfo.processInfo.systemUptime
                whisperModelPrewarmRecognitionDemand = true
                let prewarmResult = await prewarmTask.value
                whisperModelPrewarmRecognitionDemand = false
                if let requestID {
                    try checkWhisperRecognitionRequest(requestID)
                }
                let recognitionPrepareWaitElapsed = max(
                    0,
                    ProcessInfo.processInfo.systemUptime - recognitionPrepareAwaitStarted
                )
                if whisperModelPrewarmModelID == modelID,
                   whisperModelPrewarmModelPath == modelPath {
                    whisperModelPrewarmTask = nil
                    whisperModelPrewarmModelID = nil
                    whisperModelPrewarmModelPath = nil
                }
                if let prewarmResult {
                    let checksumStarted = ProcessInfo.processInfo.systemUptime
                    let computedChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
                    let checksumElapsed = ProcessInfo.processInfo.systemUptime - checksumStarted
                    if let requestID {
                        try checkWhisperRecognitionRequest(requestID)
                    }
                    let installChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                        modelID: modelID,
                        modelURL: modelURL,
                        checksum: computedChecksum
                    )
                    let prepareFields: [String: AutomationLogValue] = [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "checksum": .string(installChecksum),
                        "recognition_prepare_source": .string("prewarm_task"),
                        "recognition_prepare_cache_hit": .bool(true),
                        "recognition_prepare_wait_elapsed_sec": .double(recognitionPrepareWaitElapsed),
                        "model_checksum_elapsed_sec": .double(checksumElapsed),
                        "model_prepare_joined_in_flight": .bool(prewarmResult.joinedInFlight),
                        "whisperkit_prepare_elapsed_sec": .double(prewarmResult.elapsed),
                        "whisperkit_cache_hit": .bool(prewarmResult.cacheHit),
                        "status": .string("ok")
                    ]
                    whisperMenuLastRecognitionPrepareProofFields = prepareFields
                    updateAutoCaptionContinuedAnalysis(
                        .autoCaption,
                        progress: WhisperMenuContinuedPreparationStage.modelPrepared.autoCaptionProgress
                    )
                    logAutomation(
                        "whisper_menu_model_prewarm_await_completed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "checksum": .string(installChecksum),
                            "whisperkit_prepare_elapsed_sec": .double(prewarmResult.elapsed),
                            "whisperkit_cache_hit": .bool(prewarmResult.cacheHit),
                            "status": .string("ok")
                        ]
                    )
                    logAutomation(
                        "whisper_menu_model_recognition_prepare_completed",
                        fields: prepareFields
                    )
                    var verifiedResult = prewarmResult
                    verifiedResult.recognitionWaitElapsed = recognitionPrepareWaitElapsed
                    verifiedResult.checksumElapsed = checksumElapsed
                    verifiedResult.recognitionSource = "prewarm_task"
                    return verifiedResult
                }
                logAutomation(
                    "whisper_menu_model_prewarm_await_fallback",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "status": .string("fallback")
                    ]
                )
            }
        }

        let recognitionPrepareStarted = ProcessInfo.processInfo.systemUptime
        logAutomation(
            "whisper_menu_model_recognition_prepare_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "recognition_prepare_source": .string("recognition_owned_prepare"),
                "status": .string("started")
            ]
        )
        let result = try await whisperRecognitionRuntime.prepareSmallModel(from: modelURL,
            activityReporter: activityReporter)
        if let requestID {
            try checkWhisperRecognitionRequest(requestID)
        }
        let recognitionPrepareWaitElapsed = max(
            0,
            ProcessInfo.processInfo.systemUptime - recognitionPrepareStarted
        )
        let checksumStarted = ProcessInfo.processInfo.systemUptime
        let computedChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
        let checksumElapsed = ProcessInfo.processInfo.systemUptime - checksumStarted
        if let requestID {
            try checkWhisperRecognitionRequest(requestID)
        }
        let installChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
            modelID: modelID,
            modelURL: modelURL,
            checksum: computedChecksum
        )
        let prepareFields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "model_folder": .string(modelURL.lastPathComponent),
            "checksum": .string(installChecksum),
            "recognition_prepare_source": .string("direct_prepare"),
            "recognition_prepare_cache_hit": .bool(result.cacheHit),
            "recognition_prepare_wait_elapsed_sec": .double(recognitionPrepareWaitElapsed),
            "model_checksum_elapsed_sec": .double(checksumElapsed),
            "model_prepare_joined_in_flight": .bool(result.joinedInFlight),
            "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
            "whisperkit_cache_hit": .bool(result.cacheHit),
            "status": .string("ok")
        ]
        whisperMenuLastRecognitionPrepareProofFields = prepareFields
        updateAutoCaptionContinuedAnalysis(
            .autoCaption,
            progress: WhisperMenuContinuedPreparationStage.modelPrepared.autoCaptionProgress
        )
        logAutomation(
            "whisper_menu_model_recognition_prepare_completed",
            fields: prepareFields
        )
        var verifiedResult = result
        verifiedResult.recognitionWaitElapsed = recognitionPrepareWaitElapsed
        verifiedResult.checksumElapsed = checksumElapsed
        verifiedResult.recognitionSource = "direct_prepare"
        return verifiedResult
    }

    /// Keeps the model-preparation wait visible and attributable. Progress
    /// moves inside the preparation band, and every
    /// `modelPreparationWaitLogInterval` one diagnostic names what the wait is
    /// behind: the prewarm task, the touch gate, heat or an open edit.
    private func startWhisperMenuModelPreparationHeartbeat(
        modelID: WhisperRecognitionModelID,
        requestID: UUID?
    ) -> Task<Void, Never> {
        let startedAt = ProcessInfo.processInfo.systemUptime
        return Task { @MainActor [weak self] in
            var nextLogElapsed = WhisperMenuContinuedPreparationStage.modelPreparationWaitLogInterval
            while !Task.isCancelled {
                try? await Task.sleep(
                    nanoseconds: WhisperMenuContinuedPreparationStage.modelPreparationHeartbeatNanoseconds
                )
                guard !Task.isCancelled, let self else { return }
                if let requestID, !self.isCurrentWhisperRecognitionRequest(requestID) {
                    // The run was stopped: the prewarm is optional work again.
                    self.whisperModelPrewarmRecognitionDemand = false
                    return
                }
                let elapsed = max(0, ProcessInfo.processInfo.systemUptime - startedAt)
                self.updateAutoCaptionContinuedAnalysis(
                    .autoCaption,
                    progress: WhisperMenuContinuedPreparationStage.modelPreparationProgress(elapsed: elapsed)
                )
                guard elapsed >= nextLogElapsed else { continue }
                nextLogElapsed += WhisperMenuContinuedPreparationStage.modelPreparationWaitLogInterval
                let signals = AdaptiveResourceGovernor.shared.currentEffectiveSignals
                self.logAutomation(
                    "whisper_menu_model_prepare_waiting",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "elapsed_sec": .double(elapsed),
                        "prewarm_task_present": .bool(self.whisperModelPrewarmTask != nil),
                        "prewarm_awaited_by_recognition": .bool(self.whisperModelPrewarmRecognitionDemand),
                        "interaction_gate_active": .bool(
                            BackgroundAnalysisInteractionGate.shared.isInteractionActive
                        ),
                        "interaction_critical": .bool(signals.isInteractionCritical),
                        "edit_active": .bool(self.timelineDragSession != nil),
                        "thermal_state": .int(signals.thermalState.rawValue),
                        "status": .string("waiting")
                    ]
                )
            }
        }
    }

    func installedWhisperMenuModelURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager = .default
    ) -> URL? {
        // STTUNI1213: a Cohere or cloud model owns no WhisperKit folder, and
        // no legacy folder may be migrated in its name.
        guard !modelID.isOptionalEngine else { return nil }
        let candidates = [
            whisperMenuModelURLsByID[modelID],
            Self.migrateLegacyWhisperMenuModelIfNeeded(for: modelID, fileManager: fileManager).modelURL,
            Self.legacyWhisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        ].compactMap { $0?.standardizedFileURL }
        var seen: Set<String> = []
        for candidate in candidates where !seen.contains(candidate.path) {
            seen.insert(candidate.path)
            if whisperMenuModelURLsByID[modelID]?.standardizedFileURL == candidate,
               whisperRecognitionMenuState.installedModelIDs.contains(modelID),
               whisperRecognitionMenuState.modelInstallInfosByID[modelID] != nil,
               Self.isCompleteWhisperMenuModelDirectory(candidate, fileManager: fileManager) {
                return candidate
            }
            if Self.verifiedWhisperMenuModelInstallInfo(
                for: modelID,
                modelURL: candidate,
                fileManager: fileManager
            ) != nil {
                return candidate
            }
        }
        return nil
    }

    private func logWhisperMenuModelPrewarmSkipped(
        modelID: WhisperRecognitionModelID,
        reason: String,
        trigger: String
    ) {
        logAutomation(
            "whisper_menu_model_prewarm_skipped",
            fields: [
                "model_id": .string(modelID.rawValue),
                "trigger": .string(trigger),
                "reason": .string(reason),
                "status": .string("skipped")
            ]
        )
    }

    private func prewarmWhisperSTT2CandidateModelIfAvailable(reason: String) {
        let modelID = whisperRecognitionMenuState.stt2ModelID
            ?? WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
        guard showsWhisperSTT2CandidateControls else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "internal_only", trigger: reason)
            return
        }
        guard !whisperRecognitionMenuState.isRecognitionRunning else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "recognition_running", trigger: reason)
            return
        }
        guard let modelURL = installedWhisperMenuModelURL(for: modelID) else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "model_missing", trigger: reason)
            return
        }
        logWhisperSTT2CandidatePrewarmSkipped(
            modelID: modelID,
            reason: "deferred_until_stt1_complete",
            trigger: "\(reason):\(modelURL.lastPathComponent)"
        )
    }

    private func logWhisperSTT2CandidatePrewarmSkipped(
        modelID: WhisperRecognitionModelID,
        reason: String,
        trigger: String
    ) {
        logAutomation(
            "whisper_menu_stt2_candidate_prewarm_skipped",
            fields: [
                "model_id": .string(modelID.rawValue),
                "trigger": .string(trigger),
                "reason": .string(reason),
                "stt2_prepare_mitigation_policy": .string("sequential_after_stt1"),
                "stt2_prepare_mitigation_status": .string("source_internal_stt2_load_deferred_until_stt1_complete"),
                "status": .string("skipped")
            ]
        )
    }

    @discardableResult
    func beginWhisperModelDownloadRequest() -> UUID {
        let requestID = UUID()
        whisperModelDownloadRequestID = requestID
        return requestID
    }

    func isCurrentWhisperModelDownloadRequest(_ requestID: UUID) -> Bool {
        whisperModelDownloadRequestID == requestID
    }

    func finishWhisperModelDownloadRequest(_ requestID: UUID) {
        guard isCurrentWhisperModelDownloadRequest(requestID) else { return }
        whisperModelDownloadRequestID = nil
        whisperModelDownloadTask = nil
        whisperModelDownloadModelID = nil
    }

    private func performWhisperMenuModelDownload(
        modelID: WhisperRecognitionModelID,
        requestID: UUID
    ) async {
        let ownedProgressTask = whisperModelDownloadProgressRequestID == requestID
            ? whisperModelDownloadProgressTask
            : nil
        defer {
            ownedProgressTask?.cancel()
            if whisperModelDownloadProgressRequestID == requestID {
                whisperModelDownloadProgressTask = nil
                whisperModelDownloadProgressRequestID = nil
            }
            finishWhisperModelDownloadRequest(requestID)
        }
        do {
            let record = try await downloadWhisperMenuModel(modelID)
            try Task.checkCancellation()
            guard isCurrentWhisperModelDownloadRequest(requestID) else { return }
            guard let modelURL = record.localURL else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            whisperMenuModelURLsByID[modelID] = modelURL
            updateWhisperRecognitionMenuState(
                downloadingModelID: modelID,
                phase: .downloading,
                progressFraction: max(whisperRecognitionMenuState.progressFraction, 0.985),
                detailText: "Preparing \(whisperMenuModelDisplayName(modelID))"
            )
            logAutomation(
                "whisper_menu_model_prepare_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "reason": .string("after_download"),
                    "status": .string("started")
                ]
            )
            let whisperKitPrepare = try await whisperRecognitionRuntime.prepareSmallModel(from: modelURL)
            try Task.checkCancellation()
            guard isCurrentWhisperModelDownloadRequest(requestID) else { return }
            let computedChecksum = await Self.whisperMenuModelArtifactChecksum(
                for: modelURL,
                fallbackChecksum: record.checksum ?? ""
            )
            guard isCurrentWhisperModelDownloadRequest(requestID) else { return }
            let preparedChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                modelID: modelID,
                modelURL: modelURL,
                checksum: computedChecksum
            )
            let preparedInstallInfo = whisperRecognitionMenuState.modelInstallInfosByID[modelID]
                ?? Self.whisperMenuModelInstallInfo(
                    for: modelID,
                    modelURL: modelURL,
                    checksum: preparedChecksum
                )
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) ready",
                installInfo: preparedInstallInfo
            )
            logAutomation(
                "whisper_menu_model_download_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "checksum": .string(preparedChecksum),
                    "installed_version": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion ?? ""
                    ),
                    "available_version": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion ?? ""
                    ),
                    "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                    "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                    "model_prepare_reason": .string("after_download"),
                    "status": .string("ok")
                ]
            )
        } catch is CancellationError {
            guard isCurrentWhisperModelDownloadRequest(requestID) else { return }
            cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "download_cancelled")
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Model download cancelled"
            )
            logAutomation(
                "whisper_menu_model_download_cancelled",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "status": .string("cancelled")
                ]
            )
        } catch {
            guard isCurrentWhisperModelDownloadRequest(requestID) else { return }
            rollbackWhisperMenuModelDownloadFailure(modelID: modelID)
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: whisperMenuDownloadFailureDetail(modelID: modelID, error: error)
            )
            logAutomation(
                "whisper_menu_model_download_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "runtime_variant": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                    ),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    @discardableResult
    func rollbackWhisperMenuModelDownloadFailure(
        modelID: WhisperRecognitionModelID,
        fileManager: FileManager = .default
    ) -> Int {
        let removedCount = cleanupWhisperMenuPartialDownload(
            modelID: modelID,
            reason: "download_failed",
            fileManager: fileManager
        )
        logAutomation(
            "whisper_menu_model_download_rollback_completed",
            fields: [
                "model_id": .string(modelID.rawValue),
                "removed_artifact_count": .int(removedCount),
                "reason": .string("download_failed"),
                "status": .string("ok")
            ]
        )
        return removedCount
    }

    @discardableResult
    private func startWhisperModelDownloadProgressTicker(
        modelID: WhisperRecognitionModelID,
        requestID: UUID? = nil
    ) -> Task<Void, Never> {
        whisperModelDownloadProgressTask?.cancel()
        whisperModelDownloadProgressRequestID = requestID
        let task = Task { @MainActor [weak self] in
            var progress = 0.08
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard let self else { return }
                if let requestID,
                   self.whisperModelDownloadProgressRequestID != requestID {
                    return
                }
                // Any catalog model can be fetched from the unified list, so the
                // in-flight download is tracked explicitly instead of being
                // inferred from the STT1 pick.
                guard self.whisperRecognitionMenuState.phase == .downloading,
                      (self.whisperRecognitionMenuState.downloadingModelID
                        ?? self.whisperRecognitionMenuState.selectedModelID) == modelID
                else {
                    return
                }
                progress = Self.nextWhisperMenuDownloadDisplayProgress(
                    current: max(progress, self.whisperRecognitionMenuState.progressFraction)
                )
                let displayStage = Self.whisperMenuDownloadDisplayStage(progress)
                self.updateWhisperRecognitionMenuState(
                    downloadingModelID: modelID,
                    phase: .downloading,
                    progressFraction: progress,
                    detailText: "\(displayStage) \(self.whisperMenuModelDisplayName(modelID))"
                )
                self.logAutomation(
                    "whisper_menu_model_download_progress",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "progress_fraction": .double(progress),
                        "display_stage": .string(displayStage.lowercased()),
                        "status": .string("running")
                    ]
                )
            }
        }
        whisperModelDownloadProgressTask = task
        return task
    }

    @discardableResult
    func cleanupWhisperMenuPartialDownload(
        modelID: WhisperRecognitionModelID,
        reason: String = "partial_download",
        fileManager: FileManager = .default
    ) -> Int {
        guard !whisperRecognitionMenuState.installedModelIDs.contains(modelID) else { return 0 }
        // Owner (2026-08-05, medium 이어받기 기능 제거): an interrupted attempt
        // leaves nothing behind. Every delete candidate is removed — the
        // HuggingFace staging tree (`.cache/huggingface/download/<variant>`)
        // and the partial model tree alike — so a cancel, a failure, an
        // explicit delete and the storage-pressure reclaim all reclaim the
        // same bytes and the next Download starts clean.
        let directoryURL = Self.whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        let deleteURLs = Self.whisperMenuModelDeleteCandidateURLs(
            for: modelID,
            recordedURL: whisperMenuModelURLsByID[modelID],
            fileManager: fileManager
        )
        .filter { fileManager.fileExists(atPath: $0.path) }
        guard !deleteURLs.isEmpty || fileManager.fileExists(atPath: directoryURL.path) else { return 0 }

        do {
            var deletedParentURLs: [URL] = []
            var deletedPathTails: [String] = []
            for deleteURL in deleteURLs {
                try fileManager.removeItem(at: deleteURL)
                deletedParentURLs.append(deleteURL.deletingLastPathComponent())
                deletedPathTails.append(deleteURL.lastPathComponent)
                Task { await whisperRecognitionRuntime.clearCachedModel(at: deleteURL) }
            }
            if deleteURLs.isEmpty {
                try fileManager.removeItem(at: directoryURL)
                deletedParentURLs.append(directoryURL.deletingLastPathComponent())
                deletedPathTails.append(directoryURL.lastPathComponent)
                Task { await whisperRecognitionRuntime.clearCachedModel(at: directoryURL) }
            }
            let prunedParentDirectoryCount = Self.pruneEmptyWhisperMenuParentDirectories(
                startingAt: deletedParentURLs,
                baseURLs: Self.whisperMenuModelDeleteBaseURLs(fileManager: fileManager),
                fileManager: fileManager
            )
            whisperMenuModelURLsByID[modelID] = nil
            logAutomation(
                "whisper_menu_model_partial_download_removed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string(reason),
                    "path_tail": .string(deletedPathTails.joined(separator: ",")),
                    "deleted_artifact_count": .int(deletedPathTails.count),
                    "pruned_parent_directory_count": .int(prunedParentDirectoryCount),
                    "status": .string("ok")
                ]
            )
            return deletedPathTails.count
        } catch {
            logAutomation(
                "whisper_menu_model_partial_download_remove_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string(reason),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
            return 0
        }
    }

    /// Storage summary for the settings "모델 저장 공간" row (owner-approved
    /// storage-cleanup UI): installed model count/bytes plus which installed
    /// models are unused (installed but not the currently selected one).
    var whisperModelStorageSummary: WhisperModelStorageSummary {
        let state = whisperRecognitionMenuState
        var totalBytes = 0
        var unused: [WhisperRecognitionModelID] = []
        for modelID in WhisperRecognitionModelID.allCases where state.installedModelIDs.contains(modelID) {
            totalBytes += state.modelInstallInfosByID[modelID]?.installedByteCount ?? 0
            if modelID != state.selectedModelID {
                unused.append(modelID)
            }
        }
        return WhisperModelStorageSummary(
            installedModelCount: state.installedModelIDs.count,
            totalInstalledByteCount: totalBytes,
            unusedModelIDs: unused
        )
    }

    /// Deletes every installed model except the currently selected one
    /// (owner-approved explicit cleanup — never automatic). Sequential so the
    /// existing per-model delete path (which also removes HF download staging and
    /// prunes empty parents) is reused unchanged.
    func deleteUnusedWhisperRecognitionModels(
        fileManager: FileManager = .default
    ) {
        guard canRunWhisperMenuModelOperation else {
            rejectWhisperMenuAction(
                "delete_unused_models",
                modelID: whisperRecognitionMenuState.selectedModelID,
                reason: "busy"
            )
            return
        }
        let unusedModelIDs = whisperModelStorageSummary.unusedModelIDs
        guard !unusedModelIDs.isEmpty else { return }
        logAutomation(
            "whisper_menu_unused_models_delete_started",
            fields: [
                "unused_model_ids": .string(unusedModelIDs.map(\.rawValue).joined(separator: ",")),
                "unused_model_count": .int(unusedModelIDs.count),
                "selected_model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "status": .string("started")
            ]
        )
        Task { @MainActor [weak self] in
            for modelID in unusedModelIDs {
                guard let self else { return }
                await self.performWhisperMenuModelDelete(
                    modelID: modelID,
                    fileManager: fileManager
                )
            }
        }
    }

    private func performWhisperMenuModelDelete(
        modelID: WhisperRecognitionModelID,
        fileManager: FileManager = .default
    ) async {
        do {
            await cancelWhisperMenuModelPrewarmAndWait(modelID: modelID, reason: "delete_model")
            let deleteURLs = Self.whisperMenuModelDeleteCandidateURLs(
                for: modelID,
                recordedURL: whisperMenuModelURLsByID[modelID],
                fileManager: fileManager
            )
            var deletedPathTails: [String] = []
            var deletedParentURLs: [URL] = []
            for deleteURL in deleteURLs where fileManager.fileExists(atPath: deleteURL.path) {
                try fileManager.removeItem(at: deleteURL)
                deletedPathTails.append(deleteURL.lastPathComponent)
                deletedParentURLs.append(deleteURL.deletingLastPathComponent())
                await whisperRecognitionRuntime.clearCachedModel(at: deleteURL)
            }
            let prunedParentDirectoryCount = Self.pruneEmptyWhisperMenuParentDirectories(
                startingAt: deletedParentURLs,
                baseURLs: Self.whisperMenuModelDeleteBaseURLs(fileManager: fileManager),
                fileManager: fileManager
            )
            whisperMenuModelURLsByID[modelID] = nil
            var installed = whisperRecognitionMenuState.installedModelIDs
            installed.remove(modelID)
            var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
            installInfos.removeValue(forKey: modelID)
            updateWhisperRecognitionMenuState(
                installedModelIDs: installed,
                modelInstallInfosByID: installInfos,
                phase: .idle,
                progressFraction: 0,
                detailText: "\(whisperMenuModelDisplayName(modelID)) deleted"
            )
            logAutomation(
                "whisper_menu_model_delete_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "deleted_path_tail": .string(deletedPathTails.joined(separator: ",")),
                    "deleted_artifact_count": .int(deletedPathTails.count),
                    "delete_candidate_count": .int(deleteURLs.count),
                    "pruned_parent_directory_count": .int(prunedParentDirectoryCount),
                    "runtime_download_supported": .bool(whisperMenuModelCanDownload(modelID)),
                    "status": .string("ok")
                ]
            )
            // Deleting the model a lane points at must not leave that lane
            // pointing at nothing; the Apple engine takes STT1 immediately.
            resolveWhisperRecognitionSelectionForInstalledModels(reason: "model_deleted")
        } catch {
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: "Model delete failed"
            )
            logAutomation(
                "whisper_menu_model_delete_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    func fallbackWhisperRecognitionModelID(
        after error: Error,
        failedModelID: WhisperRecognitionModelID,
        fallbackDepth: Int
    ) -> WhisperRecognitionModelID? {
        guard fallbackDepth == 0,
              failedModelID != .smallMultilingual,
              Self.whisperRecognitionErrorCanFallbackToSmall(error),
              whisperMenuModelIsReadyForRecognition(.smallMultilingual) || whisperMenuModelCanDownload(.smallMultilingual) else {
            return nil
        }
        return .smallMultilingual
    }

    nonisolated private static func whisperRecognitionErrorCanFallbackToSmall(_ error: Error) -> Bool {
        let message = String(describing: error).lowercased()
        return message.contains("failed to build the model execution plan")
            || message.contains("error code: -14")
            || (message.contains("coreml") && message.contains("model.mil"))
            || (message.contains("core ml") && message.contains("model.mil"))
    }

    func fallbackWhisperRecognitionPerformanceProfile(
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval
    ) -> WhisperRecognitionPerformanceProfile {
        let resourceProfile = DeviceResourceManager.currentProfile()
        let liveProfile = WhisperRecognitionPerformanceProfile.adaptiveRuntimeProgressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: duration
        ).accuracyFirstLiveDraftPublishing(modelID: modelID)
        let adaptiveGovernor = AdaptiveResourceGovernor.shared
        let effectiveSignals = adaptiveGovernor.currentEffectiveSignals
        let state = WhisperRecognitionResourceGovernorState(
            playbackActive: isPlaying || playbackController.isPlaying,
            editActive: timelineDragSession != nil,
            interactionActive: BackgroundAnalysisInteractionGate.shared.isInteractionActive,
            thermalState: effectiveSignals.thermalState,
            lowPowerModeEnabled: effectiveSignals.lowPowerModeEnabled,
            memoryPressureStage: effectiveSignals.memoryPressureStage,
            prefersMaximumPerformance: cutBoundaryDetectionTask != nil
        )
        return WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: liveProfile,
            modelID: modelID,
            state: state
        ).profile
    }

    func ensureWhisperMenuModelDownloaded(
        _ modelID: WhisperRecognitionModelID,
        requestID: UUID
    ) async throws -> WhisperRecognitionModelRecord {
        try checkWhisperRecognitionRequest(requestID)
        // The directory digest reads the whole model (Medium is 1.5 GB), so it
        // runs off the main actor: this path runs on every recognition start.
        if let modelURL = whisperMenuModelURLsByID[modelID],
           let installInfo = await Task.detached(priority: .utility, operation: {
               Self.verifiedWhisperMenuModelInstallInfo(
                   for: modelID,
                   modelURL: modelURL,
                   fileManager: .default
               )
           }).value {
            try checkWhisperRecognitionRequest(requestID)
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_existing_url",
                installInfo: installInfo
            )
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .installed,
                localURL: modelURL,
                checksum: installInfo.checksum,
                checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
                updatedAt: Date()
            )
        }
        if let modelURL = installedWhisperMenuModelURL(for: modelID),
           let installInfo = Self.verifiedWhisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            fileManager: .default
           ) {
            whisperMenuModelURLsByID[modelID] = modelURL
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_disk_cache",
                installInfo: installInfo
            )
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .installed,
                localURL: modelURL,
                checksum: installInfo.checksum,
                checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
                updatedAt: Date()
            )
        }
        guard whisperMenuModelCanDownload(modelID) else {
            throw WhisperKitRecognitionRuntimeError.unsupportedModel
        }
        updateWhisperRecognitionMenuState(
            downloadingModelID: modelID,
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Downloading \(whisperMenuModelDisplayName(modelID))"
        )
        let progressTask = startWhisperModelDownloadProgressTicker(
            modelID: modelID,
            requestID: requestID
        )
        defer {
            progressTask.cancel()
            if whisperModelDownloadProgressRequestID == requestID {
                whisperModelDownloadProgressTask = nil
                whisperModelDownloadProgressRequestID = nil
            }
        }
        let record = try await downloadWhisperMenuModel(modelID)
        try checkWhisperRecognitionRequest(requestID)
        if let modelURL = record.localURL,
           Self.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: .default) {
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: modelURL,
                checksum: record.checksum ?? ""
            )
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_download_completed",
                installInfo: installInfo
            )
        }
        return record
    }

    private func restoreWhisperMenuModelState(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        reason: String,
        installInfo providedInstallInfo: WhisperRecognitionModelInstallInfo? = nil
    ) {
        let installInfo = providedInstallInfo
            ?? Self.verifiedWhisperMenuModelInstallInfo(for: modelID, modelURL: modelURL, fileManager: .default)
            ?? Self.whisperMenuModelInstallInfo(for: modelID, modelURL: modelURL, checksum: "")
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos[modelID] = installInfo
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        logAutomation(
            "whisper_menu_model_cache_restored",
            fields: [
                "reason": .string(reason),
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "installed_version": .string(installInfo.installedVersion),
                "available_version": .string(installInfo.availableVersion),
                "status": .string("ok")
            ]
        )
    }

    private func downloadWhisperMenuModel(_ modelID: WhisperRecognitionModelID) async throws -> WhisperRecognitionModelRecord {
        try Task.checkCancellation()
        try await waitForWhisperDownloadCacheReclaimBeforeDownload()
        let downloadBase = Self.whisperMenuModelBaseURL(fileManager: .default)
        try? FileManager.default.createDirectory(at: downloadBase, withIntermediateDirectories: true)
        Self.markWhisperMenuStorageUserVisible(at: downloadBase.deletingLastPathComponent())
        let record = try await whisperRecognitionRuntime.downloadModel(
            modelID,
            downloadBase: downloadBase
        )
        try Task.checkCancellation()
        if let modelURL = record.localURL {
            let migrated = Self.migrateLegacyWhisperMenuModelIfNeeded(
                for: modelID,
                fileManager: .default
            )
            let finalModelURL = Self.isCompleteWhisperMenuModelDirectory(
                migrated.modelURL,
                fileManager: .default
            ) ? migrated.modelURL : modelURL
            whisperMenuModelURLsByID[modelID] = finalModelURL
            let installChecksum = await Self.whisperMenuModelArtifactChecksum(
                for: finalModelURL,
                fallbackChecksum: record.checksum ?? ""
            )
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: finalModelURL,
                checksum: installChecksum
            )
            // DEX-194: a cancel that arrives during the async checksum computation
            // above already ran `cancelWhisperRecognitionModelDownload` →
            // `cleanupWhisperMenuPartialDownload`, which removed the model directory.
            // Writing the install-info sidecar now would re-create ONE residual file
            // (`taption-model-install.json`) that outlives that cleanup. Bail before
            // the write so a cancelled download persists nothing; the cancellation
            // then propagates to `performWhisperMenuModelDownload`'s CancellationError
            // path, which is a no-op because the directory is already gone.
            try Task.checkCancellation()
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: finalModelURL, fileManager: .default)
            return WhisperRecognitionModelRecord(
                modelID: record.modelID,
                state: record.state,
                localURL: finalModelURL,
                checksum: installChecksum,
                checksumSource: record.checksumSource,
                updatedAt: record.updatedAt
            )
        }
        return record
    }

    private func markWhisperMenuModelInstalled(
        _ modelID: WhisperRecognitionModelID,
        detailText: String,
        installInfo: WhisperRecognitionModelInstallInfo? = nil
    ) {
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        if let installInfo {
            installInfos[modelID] = installInfo
        }
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: .installed,
            progressFraction: 1,
            detailText: detailText
        )
    }

    @discardableResult
    func refreshWhisperMenuModelInstallInfoAfterPrepare(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        checksum: String
    ) -> String {
        guard !checksum.isEmpty else { return "" }
        let installInfo = Self.whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: checksum
        )
        Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
        whisperMenuModelURLsByID[modelID] = modelURL
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos[modelID] = installInfo
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        return checksum
    }

    static func reusableWhisperMenuModelInstallInfoChecksum(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL,
        installInfo: WhisperRecognitionModelInstallInfo?
    ) -> String? {
        guard let installInfo,
              !installInfo.checksum.isEmpty else {
            return nil
        }
        let currentInstallInfo = whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: installInfo.checksum,
            installedVersion: installInfo.installedVersion,
            installedAtISO8601: installInfo.installedAtISO8601
        )
        guard installInfo == currentInstallInfo else {
            return nil
        }
        return installInfo.checksum
    }

    func whisperMenuModelInstallChecksumForRefresh(
        modelID: WhisperRecognitionModelID,
        modelURL: URL
    ) async -> WhisperMenuInstallChecksumRefreshResult {
        if let checksum = Self.reusableWhisperMenuModelInstallInfoChecksum(
            for: modelID,
            modelURL: modelURL,
            installInfo: whisperRecognitionMenuState.modelInstallInfosByID[modelID]
        ) {
            return WhisperMenuInstallChecksumRefreshResult(
                checksum: checksum,
                source: "cached_install_info"
            )
        }
        let checksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
        return WhisperMenuInstallChecksumRefreshResult(
            checksum: checksum,
            source: "artifact_digest"
        )
    }

    @discardableResult
    func refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(
        modelID: WhisperRecognitionModelID,
        requestID: UUID? = nil
    ) async -> WhisperMenuInstallChecksumRefreshResult {
        if let requestID,
           !isCurrentWhisperRecognitionRequest(requestID) {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "stale_request")
        }
        guard let modelURL = whisperMenuModelURLsByID[modelID] else {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "missing_model_url")
        }
        let refresh = await whisperMenuModelInstallChecksumForRefresh(
            modelID: modelID,
            modelURL: modelURL
        )
        if let requestID,
           !isCurrentWhisperRecognitionRequest(requestID) {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "stale_request")
        }
        let appliedChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
            modelID: modelID,
            modelURL: modelURL,
            checksum: refresh.checksum
        )
        guard !appliedChecksum.isEmpty else {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "empty_checksum")
        }
        return WhisperMenuInstallChecksumRefreshResult(
            checksum: appliedChecksum,
            source: refresh.source
        )
    }

    nonisolated private static func whisperMenuModelArtifactChecksum(
        for modelURL: URL,
        fallbackChecksum: String = ""
    ) async -> String {
        await Task.detached(priority: .utility) {
            (try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
            )) ?? fallbackChecksum
        }.value
    }

    func rejectWhisperMenuAction(
        _ action: String,
        modelID: WhisperRecognitionModelID,
        reason: String
    ) {
        let detail: String
        switch reason {
        // 665: the media preflight reasons reuse the existing "no usable media"
        // message. They are distinct only in the log (the dedicated
        // `whisper_menu_recognition_media_preflight_rejected` record carries the
        // exact reason); the user-facing ask is the same one Taption already
        // ships for a run with no playable video.
        case "missing_video",
             WhisperRecognitionMediaSourcePreflight.Rejection.projectDocument.rawValue,
             WhisperRecognitionMediaSourcePreflight.Rejection.nonMediaDocument.rawValue,
             WhisperRecognitionMediaSourcePreflight.Rejection.unresolvedSource.rawValue,
             // D-7: the open project has no usable media of its own — the same
             // ask as any other "no usable media" refusal. The precise cause
             // (`media_url_not_in_open_project`) stays in the log only.
             WhisperRecognitionMediaSourcePreflight.Rejection.foreignProjectMedia.rawValue:
            detail = "Open a video before Auto Caption"
        case "model_missing":
            detail = "Download \(whisperMenuModelDisplayName(modelID)) before Auto Caption"
        case "model_gate":
            detail = whisperMenuModelGateDetail(modelID)
        case "no_model_selected":
            detail = AppUIStrings.autoCaptionNoModelSelectedStatus
        default:
            detail = "Auto Caption action unavailable"
        }
        updateWhisperRecognitionMenuState(
            phase: .failed,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: detail
        )
        statusMessage = detail
        var fields = whisperMenuModelAvailabilityFields(modelID)
        fields.merge(
            [
                "action": .string(action),
                "model_id": .string(modelID.rawValue),
                "reason": .string(reason),
                "runtime_download_supported": .bool(
                    WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
                ),
                "runtime_variant": .string(
                    WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                ),
                "status": .string("rejected")
            ],
            uniquingKeysWith: { _, new in new }
        )
        logAutomation(
            "whisper_menu_action_rejected",
            fields: fields
        )
    }

    nonisolated static func whisperRecognitionVADSpeechRanges(
        from ranges: [WaveformSpeechRange],
        duration: TimeInterval
    ) -> [RecognitionTimeRange] {
        let clampedDuration = max(0, duration)
        guard clampedDuration > 0 else { return [] }
        var converted: [RecognitionTimeRange] = []
        converted.reserveCapacity(ranges.count)
        for range in ranges {
            let start = max(0, min(clampedDuration, range.start))
            let end = max(0, min(clampedDuration, range.end))
            if end > start {
                converted.append(RecognitionTimeRange(start: start, end: end))
            }
        }
        converted.sort { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }
        return converted
    }

    func whisperMenuModelCanDownload(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
    }

    private func whisperMenuModelCanDelete(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionMenuPresentation.canDeleteModel(modelID)
    }

    private func whisperMenuCurrentLaneStatus(
        _ lane: WhisperRecognitionEnsembleLane,
        fallback: WhisperRecognitionEnsembleLaneStatus
    ) -> WhisperRecognitionEnsembleLaneStatus {
        whisperRecognitionMenuState.ensembleIndicators.first { $0.lane == lane }?.status ?? fallback
    }

    func whisperMenuModelIsReadyForRecognition(_ modelID: WhisperRecognitionModelID) -> Bool {
        if modelID == .appleSpeechTranscriber {
            return AppleSpeechTranscriberModelAvailability.isEnabledOnCurrentDevice
        }
        if modelID.isOptionalEngine {
            return SpeechRecognitionOptionalEngineStatus.current.isReady(modelID)
        }
        guard whisperRecognitionMenuState.installedModelIDs.contains(modelID) else {
            return false
        }
        if let modelURL = whisperMenuModelURLsByID[modelID],
           Self.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: .default) {
            return true
        }
        return installedWhisperMenuModelURL(for: modelID) != nil
    }

    func whisperMenuModelAvailabilityFields(
        _ modelID: WhisperRecognitionModelID
    ) -> [String: AutomationLogValue] {
        if modelID == .appleSpeechTranscriber {
            let availability = AppleSpeechTranscriberModelAvailability.currentStatus
            return [
                "model_gate_reason": .string(availability.rawValue),
                "model_installed_usable": .bool(availability.isEnabled),
                "manifest_gate_reason": .string("system_managed"),
                "manifest_gate_original_reason": .string("system_managed"),
                "manifest_gate_scope": .string("apple_speech_assets"),
                "manifest_gate_blocks_current_operation": .bool(!availability.isEnabled),
                "runtime_download_supported": .bool(false)
            ]
        }
        let installedUsable = whisperMenuModelIsReadyForRecognition(modelID)
        let manifestDecision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        let runtimeDownloadSupported = WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
        let manifestGateReason = installedUsable
            ? "local_model_installed_manifest_not_required"
            : manifestDecision.reason
        let manifestGateBlocksCurrentOperation = !installedUsable && !runtimeDownloadSupported
        return [
            "model_gate_reason": .string(whisperMenuModelGateReason(modelID)),
            "model_installed_usable": .bool(installedUsable),
            "manifest_gate_reason": .string(manifestGateReason),
            "manifest_gate_original_reason": .string(manifestDecision.reason),
            "manifest_gate_scope": .string(
                installedUsable ? "remote_download_or_update_only" : "runtime_catalog_or_remote_manifest"
            ),
            "manifest_gate_blocks_current_operation": .bool(manifestGateBlocksCurrentOperation),
            "runtime_download_supported": .bool(runtimeDownloadSupported)
        ]
    }

    func whisperMenuModelDisplayName(_ modelID: WhisperRecognitionModelID) -> String {
        SpeechRecognitionModelList.displayName(for: modelID)
    }

    /// KPD-241: free-space preflight for the current device. Returns `nil` when
    /// the download may start.
    func whisperMenuModelDownloadSpaceShortfall(
        _ modelID: WhisperRecognitionModelID
    ) -> ContentViewModel.WhisperMenuModelDownloadSpaceShortfall? {
        Self.whisperMenuModelDownloadSpaceShortfall(
            for: modelID,
            availableByteCount: Self.whisperMenuModelStoreAvailableByteCount(fileManager: .default)
        )
    }

    private func reportWhisperMenuModelDownloadSpaceShortfall(
        modelID: WhisperRecognitionModelID,
        shortfall: ContentViewModel.WhisperMenuModelDownloadSpaceShortfall
    ) {
        let requiredText = ByteCountFormatter.string(
            fromByteCount: shortfall.requiredByteCount,
            countStyle: .file
        )
        let availableText = ByteCountFormatter.string(
            fromByteCount: shortfall.availableByteCount,
            countStyle: .file
        )
        updateWhisperRecognitionMenuState(
            phase: .failed,
            progressFraction: 0,
            detailText: AppUIStrings.speechModelDownloadNeedsFreeSpaceMessage(
                model: whisperMenuModelDisplayName(modelID),
                requiredSize: requiredText,
                availableSize: availableText
            )
        )
        var fields = whisperMenuModelAvailabilityFields(modelID)
        fields.merge(
            [
                "model_id": .string(modelID.rawValue),
                "reason": .string("insufficient_free_space"),
                "required_byte_count": .int(Int(shortfall.requiredByteCount)),
                "available_byte_count": .int(Int(shortfall.availableByteCount)),
                "status": .string("blocked")
            ],
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_menu_model_download_space_blocked", fields: fields)
    }

    private func whisperMenuDownloadFailureDetail(
        modelID: WhisperRecognitionModelID,
        error: Error
    ) -> String {
        let displayName = whisperMenuModelDisplayName(modelID)
        if let runtimeError = error as? WhisperKitRecognitionRuntimeError {
            switch runtimeError {
            case .unsupportedModel, .unsupportedRuntimeVariant:
                return "\(displayName) download failed · unsupported model variant"
            case .artifactManifestMissing:
                return "\(displayName) download failed · artifact manifest missing"
            case .artifactIntegrityMismatch:
                return AppUIStrings.speechModelDownloadVerificationFailedMessage(model: displayName)
            }
        }
        // KPD-241: name the real failure category instead of one generic
        // "download failed" for a full volume and a dropped connection alike.
        if Self.whisperMenuDownloadErrorIsOutOfSpace(error) {
            return AppUIStrings.speechModelDownloadOutOfSpaceMessage(model: displayName)
        }
        if error is URLError {
            return AppUIStrings.speechModelDownloadInterruptedMessage(model: displayName)
        }
        return "\(displayName) download failed"
    }

    nonisolated static func whisperMenuDownloadErrorIsOutOfSpace(_ error: Error) -> Bool {
        if let cocoaError = error as? CocoaError,
           cocoaError.code == .fileWriteOutOfSpace || cocoaError.code == .fileWriteVolumeReadOnly {
            return true
        }
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain, nsError.code == Int(ENOSPC) {
            return true
        }
        if nsError.domain == NSCocoaErrorDomain,
           nsError.code == NSFileWriteOutOfSpaceError {
            return true
        }
        return false
    }

    private func whisperMenuModelGateDetail(_ modelID: WhisperRecognitionModelID) -> String {
        let displayName = whisperMenuModelDisplayName(modelID)
        if modelID == .appleSpeechTranscriber {
            switch AppleSpeechTranscriberModelAvailability.currentStatus {
            case .available:
                return "\(displayName) is available"
            case .requiresIOS26:
                return "\(displayName) requires iOS 26 or later"
            case .frameworkUnavailable:
                return "\(displayName) is unavailable on this device"
            }
        }
        if whisperRecognitionMenuState.installedModelIDs.contains(modelID),
           !whisperMenuModelIsReadyForRecognition(modelID) {
            return "\(displayName) installed model is incomplete · delete it and install again"
        }
        let decision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        switch decision.reason {
        case "medium_manifest_missing", "medium_manifest_entry_invalid", "medium_download_proof_missing":
            return "\(displayName) is not enabled yet · manifest/checksum proof required"
        case "large_requires_small_pipeline_proof":
            return "\(displayName) is not enabled yet · Small pipeline proof required"
        default:
            guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
                return "\(displayName) is not available for runtime download in this build"
            }
            return "\(displayName) is not enabled yet"
        }
    }

    private func whisperMenuModelGateReason(_ modelID: WhisperRecognitionModelID) -> String {
        if modelID == .appleSpeechTranscriber {
            return AppleSpeechTranscriberModelAvailability.currentStatus.rawValue
        }
        if whisperMenuModelIsReadyForRecognition(modelID) {
            return "installed_usable"
        }
        if whisperRecognitionMenuState.installedModelIDs.contains(modelID) {
            return "installed_artifact_missing"
        }
        let decision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        switch decision.reason {
        case "medium_manifest_missing", "medium_manifest_entry_invalid", "medium_download_proof_missing":
            return decision.reason
        default:
            break
        }
        guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
            return "runtime_download_unsupported"
        }
        return "runtime_download_supported"
    }

    /// DEX-104 model-storage fixture: pins the selected model without the
    /// prewarm side effect of `selectWhisperRecognitionModel` (the fixture
    /// artifacts are fake and must never be loaded by WhisperKit).
    func selectWhisperMenuModelForModelStorageFixture(_ modelID: WhisperRecognitionModelID) {
        updateWhisperRecognitionMenuState(
            selectedModelID: modelID,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
    }

    func updateWhisperRecognitionMenuState(
        selectedModelID: WhisperRecognitionModelID? = nil,
        modelSelectionOrder: [WhisperRecognitionModelID]? = nil,
        installedModelIDs: Set<WhisperRecognitionModelID>? = nil,
        modelInstallInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo]? = nil,
        downloadingModelID: WhisperRecognitionModelID? = nil,
        usesSTT2Candidate: Bool? = nil,
        usesFullSTT2Comparison: Bool? = nil,
        phase: WhisperRecognitionMenuPhase,
        progressFraction: Double,
        detailText: String,
        ensembleIndicators: [WhisperRecognitionEnsembleIndicator]? = nil
    ) {
        let currentOrder = whisperRecognitionMenuState.modelSelectionOrder
        var resolvedOrder = modelSelectionOrder ?? currentOrder
        // `selectedModelID:` keeps its historical meaning: replace the STT1
        // lane while leaving the STT2 lane pick untouched.
        if let selectedModelID {
            resolvedOrder = [selectedModelID] + resolvedOrder.dropFirst()
        }
        if let usesSTT2Candidate {
            resolvedOrder = SpeechRecognitionModelSlotOrderPolicy.applyingSTT2Candidate(
                usesSTT2Candidate,
                to: resolvedOrder,
                defaultSTT2: WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
            )
        }
        whisperRecognitionMenuState = WhisperRecognitionMenuState(
            modelSelectionOrder: resolvedOrder,
            installedModelIDs: installedModelIDs ?? whisperRecognitionMenuState.installedModelIDs,
            modelInstallInfosByID: modelInstallInfosByID ?? whisperRecognitionMenuState.modelInstallInfosByID,
            downloadingModelID: downloadingModelID
                ?? whisperRecognitionMenuState.downloadingModelID
                ?? whisperModelDownloadModelID,
            usesFullSTT2Comparison: usesFullSTT2Comparison ?? whisperRecognitionMenuState.usesFullSTT2Comparison,
            phase: phase,
            progressFraction: progressFraction,
            detailText: detailText,
            ensembleIndicators: ensembleIndicators ?? whisperRecognitionMenuState.ensembleIndicators
        )
    }

    static func whisperMenuEnsembleIndicators(
        stt1: WhisperRecognitionEnsembleLaneStatus,
        stt2: WhisperRecognitionEnsembleLaneStatus = .off,
        vad: WhisperRecognitionEnsembleLaneStatus = .on
    ) -> [WhisperRecognitionEnsembleIndicator] {
        [
            WhisperRecognitionEnsembleIndicator(lane: .stt1, status: stt1),
            WhisperRecognitionEnsembleIndicator(lane: .stt2, status: stt2),
            WhisperRecognitionEnsembleIndicator(lane: .vad, status: vad)
        ]
    }

    static func whisperMenuEnsembleFields(
        stt1: WhisperRecognitionEnsembleLaneStatus,
        stt2: WhisperRecognitionEnsembleLaneStatus = .off,
        vad: WhisperRecognitionEnsembleLaneStatus = .on
    ) -> [String: AutomationLogValue] {
        [
            "stt1_status": .string(stt1.rawValue),
            "stt2_status": .string(stt2.rawValue),
            "vad_status": .string(vad.rawValue)
        ]
    }

    static func whisperMenuRecognitionRuntimeFields(
        stt2CandidateEnabled: Bool,
        resourceProfile: DeviceResourceProfile,
        vadRuntimeStatus: String = "not_run"
    ) -> [String: AutomationLogValue] {
        var fields = whisperMenuSTT2CandidateFields(
            enabled: stt2CandidateEnabled,
            runtimeStatus: "not_run"
        )
        fields.merge(
            whisperMenuRuntimeContextFields(
                resourceProfile: resourceProfile,
                vadRuntimeStatus: vadRuntimeStatus
            ),
            uniquingKeysWith: { _, new in new }
        )
        return fields
    }

    nonisolated static func whisperMenuRecognitionComputeFields(
        workerCount: Int
    ) -> [String: AutomationLogValue] {
        let policy = WhisperKitRecognitionRuntime.recognitionComputePolicy
        return [
            "whisper_compute_mel": .string(policy.melCompute),
            "whisper_compute_audio_encoder": .string(policy.audioEncoderCompute),
            "whisper_compute_text_decoder": .string(policy.textDecoderCompute),
            "whisper_parallel_worker_count": .int(workerCount),
            "whisper_compute_policy_status": .string("continued_analysis_background_safe"),
            "whisper_compute_uses_gpu": .bool(false),
            "background_gpu_capability_required": .bool(false)
        ]
    }

    private static func whisperMenuRuntimeContextFields(
        resourceProfile: DeviceResourceProfile,
        vadRuntimeStatus: String
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [:]
        fields["recognition_runtime_mode"] = .string("single_whisperkit_progressive")
        fields["vad_candidate_enabled"] = .bool(true)
        fields["vad_runtime_status"] = .string(vadRuntimeStatus)
        fields["device_performance_tier"] = .string(resourceProfile.performanceTier.rawValue)
        fields["physical_memory_bytes"] = .int(Int(min(resourceProfile.physicalMemoryBytes, UInt64(Int.max))))
        fields["active_processor_count"] = .int(resourceProfile.activeProcessorCount)
        fields["low_power_mode_enabled"] = .bool(resourceProfile.lowPowerModeEnabled)
        fields["thermal_state"] = .string(thermalStateName(resourceProfile.thermalState))
        fields.merge(whisperMenuBatteryFields(), uniquingKeysWith: { _, new in new })
        return fields
    }

    private static func whisperMenuSTT2CandidateFields(
        enabled: Bool,
        runtimeStatus: String
    ) -> [String: AutomationLogValue] {
        let candidate = WhisperRecognitionSTT2Candidate.fixed
        return [
            "stt2_candidate_enabled": .bool(enabled),
            "stt2_candidate_source_model_id": .string(candidate.sourceModelID),
            "stt2_candidate_source_model_card_url": .string(candidate.sourceModelCardURL),
            "stt2_candidate_source_license": .string(candidate.sourceLicense),
            "stt2_candidate_model_id": .string(candidate.runtimeModelID.rawValue),
            "stt2_candidate_runtime_variant": .string(candidate.runtimeVariant),
            "stt2_candidate_model_repository": .string(candidate.modelRepository),
            "stt2_license_metadata_status": .string(candidate.licenseMetadataStatus),
            "stt2_release_gate": .string(candidate.releaseGate),
            "stt2_runtime_status": .string(runtimeStatus),
            "stt2_candidate_count": .int(enabled ? 1 : 0),
            "stt2_coverage_ratio": .double(0),
            "stt2_selected_source_ratio": .double(0),
            "stt2_latency_sec": .double(0),
            "stt2_memory_bytes_peak": .int(0),
            "stt2_cancellation_status": .string("not_started"),
            "stt2_prepare_mitigation_policy": .string(enabled ? "explicit_queued_ui" : "off"),
            "stt2_prepare_mitigation_status": .string(
                enabled ? "source_ui_queue_only_no_public_exposure" : "off"
            )
        ]
    }

    private static func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }

    private static func whisperMenuBatteryFields() -> [String: AutomationLogValue] {
        let snapshot = whisperMenuBatterySnapshot()
        return [
            "battery_level": .double(snapshot.level ?? -1),
            "battery_level_status": .string(snapshot.level == nil ? "unavailable" : "sampled"),
            "battery_state": .string(snapshot.state)
        ]
    }

    static func whisperMenuBatterySnapshot() -> WhisperMenuBatterySnapshot {
        let device = UIDevice.current
        let wasBatteryMonitoringEnabled = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        let batteryLevel = Double(device.batteryLevel)
        let batteryLevelIsAvailable = batteryLevel >= 0
        let batteryState = whisperMenuBatteryStateName(device.batteryState)
        if !wasBatteryMonitoringEnabled {
            device.isBatteryMonitoringEnabled = false
        }
        return WhisperMenuBatterySnapshot(
            level: batteryLevelIsAvailable ? batteryLevel : nil,
            state: batteryState
        )
    }

    private static func whisperMenuBatteryStateName(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unknown:
            return "unknown"
        case .unplugged:
            return "unplugged"
        case .charging:
            return "charging"
        case .full:
            return "full"
        @unknown default:
            return "unknown"
        }
    }
}
