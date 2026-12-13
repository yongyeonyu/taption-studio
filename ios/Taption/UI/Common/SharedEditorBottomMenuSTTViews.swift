import SwiftUI
import TaptionBottomMenuKit
import TaptionCoreEngine
import TaptionSpeechPolicy
import UIKit

/// The 자동 자막 (Auto Caption) TAB of the merged Auto Caption menu.
///
/// This was the standalone Auto Caption popup. The menu merge moved the scrim,
/// the popup sizing and the pinned 시작/정지 bar to `WaveformVADRunPopupView`,
/// which now hosts this view as its FIRST tab. The Auto Caption settings
/// themselves are unchanged: one unified model list with download gating, the
/// STT2 cross-validation switch, the cut-gap alignment switch and this tab's
/// own "start only Auto Caption" command.
struct STTRecognitionPopupView: View {
    let state: WhisperRecognitionMenuState
    var showsSTT2CandidateControls = false
    var isFeatureEnabled = EditorInterfaceSettings.defaultAutoCaptionEnabled
    var isFeatureToggleEnabled = true
    var onSetFeatureEnabled: (Bool) -> Void = { _ in }
    let onSelectModel: (WhisperRecognitionModelID) -> Void
    let onDownloadModel: () -> Void
    let onUpdateModel: () -> Void
    let onCancelDownload: () -> Void
    let onDeleteModel: () -> Void
    /// Per-row file actions for the unified model list. The row that owns a
    /// download/update/delete is no longer implied by the STT1 pick, so these
    /// carry the model explicitly; `nil` keeps the legacy select-then-act path.
    var onDownloadModelID: ((WhisperRecognitionModelID) -> Void)?
    var onUpdateModelID: ((WhisperRecognitionModelID) -> Void)?
    var onDeleteModelID: ((WhisperRecognitionModelID) -> Void)?
    var onToggleSTT2FullComparison: (Bool) -> Void = { _ in }
    var usesLoRA = EditorInterfaceSettings.defaultAutoCaptionUsesLoRA
    var onSetUsesLoRA: (Bool) -> Void = { _ in }
    var usesDL = EditorInterfaceSettings.defaultAutoCaptionUsesDL
    var onSetUsesDL: (Bool) -> Void = { _ in }
    /// Owner 2026-08-04 item 4: cut-gap alignment is a persisted switch that
    /// Auto Caption reads when it starts, not a one-shot command button.
    var alignsCutsAndGapsOnStart = false
    var onSetAlignCutsAndGapsOnStart: (Bool) -> Void = { _ in }
    var cutAnalysisPrecisionStep = 0
    /// Individual start for THIS function only (the merged menu's bottom bar
    /// owns the combined 시작 across all four functions).
    let onStartRecognition: (AutoCaptionPowerRunAuthorization) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.batchCaptionQueueMode) private var isBatchCaptionQueueMode
    @Environment(\.batchCaptionQueueDocumentLocked) private var isDocumentEditingBlocked
    @State private var guidance: STTPopupGuidance?
    /// STTUNI1213: the Cohere rows read their download state from the shared
    /// owner, so a download keeps going when the popup closes.
    @ObservedObject private var cohereDownloads = CohereTranscribeDownloadCenter.shared

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var canStartRecognition: Bool {
        !isBatchCaptionQueueMode && !isDocumentEditingBlocked
            && WhisperRecognitionMenuPresentation.canStartRecognition(state)
    }

    var body: some View {
        popupContent
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.stt_recognition")
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
        }
        .alert(item: $guidance) { guidance in
            Alert(
                title: Text(appUILocalization.text(guidance.title)),
                message: Text(appUILocalization.text(
                    guidance.message,
                    replacements: guidance.replacements
                )),
                primaryButton: .default(Text(appUILocalization.text(
                    guidance.action.isBatteryContinuation
                        ? AppUIStrings.autoCaptionPowerContinueButtonTitle
                        : "OK"
                ))) {
                    switch guidance.action {
                    case .downloadSTT1:
                        onDownloadModel()
                    case .downloadModel(let modelID):
                        downloadModel(modelID)
                    case .acknowledge:
                        break
                    case .continueOnBattery(let authorization):
                        guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                        onStartRecognition(authorization)
                    }
                },
                secondaryButton: guidance.action == .acknowledge
                    ? .cancel(Text(appUILocalization.text("Close")))
                    : .cancel(Text(appUILocalization.text(
                        guidance.action.isBatteryContinuation
                            ? AppUIStrings.autoCaptionPowerCancelButtonTitle
                            : "Cancel"
                    )))
            )
        }
    }

    private var popupContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Group {
                // Owner 2026-07-29: ONE model list. The tap order assigns the
                // lanes (first pick = STT1, second pick = STT2).
                modelRows
                if showsSTT2CandidateControls {
                    stt2Controls
                }
                subtitleTimingControls
                recognitionControls
            }
            .disabled(!isFeatureEnabled)
            .opacity(isFeatureEnabled ? 1 : 0.4)
        }
    }

    /// The tab's own title card, matching the sibling tabs of the merged menu
    /// (each one names itself and states its current condition). The close
    /// button moved to the shared popup, which owns dismissal for every tab.
    ///
    /// Owner 2026-08-05 ("각 탭별로 설명을 추가"): the description line uses the
    /// same plain title + detail the 컷 분석 tab established — no card, no
    /// border — so every tab of the merged menu introduces itself the same way.
    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            // UXD015H T8: the popup header and the first tab already say
            // "자동 자막"; this row names the function the switch controls,
            // like its sibling tabs do.
            Text(appUILocalization.text(
                key: "uxd.c1.autocaption.section_title",
                source: "On-Device Speech Recognition"
            ))
                .font(.system(
                    size: TaptionTypographyMetrics.panelTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer(minLength: 8)
            AutoCaptionFeatureToggle(
                title: appUILocalization.text(
                    key: "menu.stt",
                    source: AppUIStrings.sttMenuTitle
                ),
                isOn: isFeatureEnabled,
                isEnabled: isFeatureToggleEnabled,
                accessibilityID: "toggle.auto_caption_menu.auto_caption"
            ) {
                onSetFeatureEnabled(!isFeatureEnabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var modelRows: some View {
        // STTUNI1213: measured once per body evaluation and shared by every
        // Cohere and cloud row.
        let optionalEngines = SpeechRecognitionOptionalEngineStatus.current
        return VStack(spacing: 6) {
            // UXD015H C21: rows assign STT1/STT2 by tap order; say so once.
            Text(appUILocalization.text(
                key: "uxd.c1.stt.slot_helper",
                source: "The first model you pick becomes STT1, the second becomes STT2."
            ))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("text.stt_popup.slot_helper")
            modelGroupHeader(.onDevice)
            ForEach(WhisperRecognitionModelCatalog.unifiedDescriptors, id: \.id) { descriptor in
                let isModelReady = WhisperRecognitionMenuPresentation.isModelReady(
                    descriptor.id,
                    state: state
                )
                let isRowDownloading = isDownloading(descriptor.id)
                STTManagedModelRow(
                    title: descriptor.displayName,
                    subtitle: modelRowSubtitle(for: descriptor),
                    isSelected: state.slot(for: descriptor.id) != nil,
                    slotBadge: state.slot(for: descriptor.id)?.rawValue,
                    trailingText: modelRowTrailingText(for: descriptor),
                    isInstalled: isModelReady,
                    isDownloading: isRowDownloading,
                    canDownload: WhisperRecognitionMenuPresentation.canDownloadModel(descriptor.id),
                    canDelete: WhisperRecognitionMenuPresentation.canDeleteModel(descriptor.id),
                    isSelectionEnabled: WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                        descriptor.id,
                        state: state
                    ),
                    accessibilityID: "row.stt_model.\(descriptor.id.rawValue)",
                    isBusy: state.phase.isBusy || state.isRecognitionRunning,
                    hasUpdate: state.modelInstallInfosByID[descriptor.id]?.isUpdateAvailable == true,
                    onSelect: { onSelectModel(descriptor.id) },
                    onDownload: { downloadModel(descriptor.id) },
                    onUpdate: { updateModel(descriptor.id) },
                    onCancel: onCancelDownload,
                    onDelete: { deleteModel(descriptor.id) },
                    downloadProgress: isRowDownloading ? state.progressFraction : nil
                )
            }
            // STTUNI1213: the Cohere checkpoints use the same row as the
            // Whisper models: download, progress, installed, delete, and a
            // tap that takes STT1/STT2.
            optionalModelRows(
                SpeechRecognitionModelList.optionalOnDeviceModelIDs,
                optionalEngines: optionalEngines
            )
            modelGroupHeader(.cloud)
            optionalModelRows(
                SpeechRecognitionModelList.cloudModelIDs,
                optionalEngines: optionalEngines
            )
        }
    }

    private func modelGroupHeader(_ group: SpeechRecognitionModelGroup) -> some View {
        Text(appUILocalization.text(SpeechRecognitionModelList.groupTitle(group)))
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("header.stt_model_group.\(group.rawValue)")
    }

    private func optionalModelRows(
        _ modelIDs: [WhisperRecognitionModelID],
        optionalEngines: SpeechRecognitionOptionalEngineStatus
    ) -> some View {
        ForEach(modelIDs, id: \.self) { modelID in
            if let row = SpeechRecognitionOptionalModelRow.row(
                for: modelID,
                state: state,
                optionalEngines: optionalEngines,
                cohereDownloadProgress: cohereDownloadProgress
            ) {
                STTManagedModelRow(
                    title: SpeechRecognitionModelList.displayName(for: modelID),
                    subtitle: optionalModelRowSubtitle(for: row),
                    isSelected: row.slot != nil,
                    slotBadge: row.slot?.rawValue,
                    trailingText: Self.optionalModelRowTrailingText(for: row),
                    isInstalled: row.isInstalled,
                    isDownloading: row.isDownloading,
                    canDownload: row.canDownload,
                    canDelete: row.canDelete,
                    isSelectionEnabled: row.isSelectionEnabled,
                    accessibilityID: "row.stt_model.\(modelID.rawValue)",
                    isBusy: state.phase.isBusy || state.isRecognitionRunning,
                    hasUpdate: false,
                    onSelect: { onSelectModel(modelID) },
                    onDownload: { downloadModel(modelID) },
                    onUpdate: {},
                    onCancel: { cancelOptionalModelDownload(modelID) },
                    onDelete: { deleteModel(modelID) },
                    downloadProgress: row.downloadProgress,
                    isLocked: row.isLocked
                )
            }
        }
    }

    /// Progress of the checkpoints downloading now, keyed the way the row
    /// rule takes it. A checkpoint without an entry is not downloading.
    private var cohereDownloadProgress: [CohereTranscribeModelID: Double] {
        var progress: [CohereTranscribeModelID: Double] = [:]
        for id in CohereTranscribeModelID.allCases where cohereDownloads.isDownloading(id) {
            progress[id] = cohereDownloads.progress[id] ?? 0
        }
        return progress
    }

    private func optionalModelRowSubtitle(for row: SpeechRecognitionOptionalModelRow) -> String {
        if let cohereModelID = row.modelID.cohereModelID,
           !row.isDownloading,
           let failure = cohereDownloads.failureMessage[cohereModelID] {
            return appUILocalization.text(failure)
        }
        return Self.optionalModelRowSubtitle(for: row, localization: appUILocalization)
    }

    static func optionalModelRowSubtitle(
        for row: SpeechRecognitionOptionalModelRow,
        localization: AppUILocalization
    ) -> String {
        switch row.detail {
        case .none:
            return ""
        case .connectInSettings:
            return localization.text(AppUIStrings.sttModelCloudConnectInSettings)
        case let .downloadSize(byteCount):
            return localization.text(
                AppUIStrings.cohereModelDownloadSize,
                replacements: ["{size}": optionalModelSizeText(byteCount: byteCount)]
            )
        case let .unavailable(availability):
            switch availability {
            case let .insufficientMemory(nominalGigabytes):
                return localization.text(
                    AppUIStrings.cohereUnavailableMemory,
                    replacements: ["{memory}": String(nominalGigabytes)]
                )
            case let .requiresNewerOS(minimumMajorVersion):
                return localization.text(
                    AppUIStrings.cohereUnavailableOS,
                    replacements: ["{version}": String(minimumMajorVersion)]
                )
            case .artifactsNotPinned, .available:
                return localization.text(AppUIStrings.cohereUnavailableGeneric)
            }
        }
    }

    static func optionalModelRowTrailingText(for row: SpeechRecognitionOptionalModelRow) -> String? {
        switch row.status {
        case .none: return nil
        case .downloaded: return "Downloaded"
        case .unavailable: return "Unavailable"
        case .connected: return AppUIStrings.sttModelCloudConnectedStatus
        }
    }

    static func optionalModelSizeText(byteCount: Int) -> String {
        let megabytes = Double(byteCount) / 1_000_000
        if megabytes >= 1_000 {
            return String(format: "%.1f GB", megabytes / 1_000)
        }
        return String(format: "%.0f MB", megabytes)
    }

    private func cancelOptionalModelDownload(_ modelID: WhisperRecognitionModelID) {
        guard let cohereModelID = modelID.cohereModelID else { return }
        cohereDownloads.cancelDownload(cohereModelID)
    }

    /// This tab's individual start (owner: every tab also starts just its own
    /// function). The unchanged start guard still lives here: an undownloaded
    /// or unselected STT1 routes the tap to its guidance instead of a run.
    private var recognitionControls: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            PrimaryEditorFooterActionButton(
                title: appUILocalization.text(AppUIStrings.autoCaptionStartButtonTitle),
                isEnabled: canStartRecognition,
                action: {
                    guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                    switch STTRecognitionPopupInteractionPolicy.startTap(state: state) {
                    case .startRecognition:
                        requestAuthorizedRecognitionStart()
                    case .promptSTT1Download:
                        guidance = missingSTT1Guidance
                    case .promptModelSelection:
                        guidance = .noModelSelected
                    case .setSTT2, .promptSTT2Download:
                        break
                    }
                }
            )
            .accessibilityIdentifier("button.stt_popup.start")
        }
    }

    /// STTUNI1213: a Cohere STT1 that is not installed downloads through its
    /// own installer, and a cloud STT1 that is no longer connected points at
    /// Settings; neither goes through the Whisper download.
    private var missingSTT1Guidance: STTPopupGuidance {
        let modelID = state.selectedModelID
        let name = SpeechRecognitionModelList.displayName(for: modelID)
        if modelID.cloudEngine != nil {
            return .cloudNotConnected(modelName: name)
        }
        if modelID.cohereModelID != nil {
            return .missingOptionalSTT1(modelName: name, modelID: modelID)
        }
        return .missingSTT1(selectedModelName: selectedDescriptor?.displayName ?? "Whisper")
    }

    private func requestAuthorizedRecognitionStart() {
        guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
        let authorization = AutoCaptionPowerRunPolicy.authorization(
            route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
            requestedCutPrecisionStep: cutAnalysisPrecisionStep
        )
        onStartRecognition(authorization)
    }

    /// Owner 2026-08-04 item 4: the one-shot "align now" command became a
    /// persisted switch. The alignment itself is unchanged — Auto Caption reads
    /// this value when it starts and applies the same pass to the run's result.
    private var subtitleTimingControls: some View {
        VStack(alignment: .leading, spacing: 7) {
            Toggle(
                appUILocalization.text(AppUIStrings.sttUsesLoRATitle),
                isOn: Binding(
                    get: { usesLoRA },
                    set: { onSetUsesLoRA($0) }
                )
            )
            .accessibilityIdentifier("toggle.stt_popup.use_lora")
            Toggle(
                appUILocalization.text(AppUIStrings.sttUsesDLTitle),
                isOn: Binding(
                    get: { usesDL },
                    set: { onSetUsesDL($0) }
                )
            )
            .accessibilityIdentifier("toggle.stt_popup.use_dl")
            Toggle(
                appUILocalization.text(AppUIStrings.sttAlignCutsAndGapsTitle),
                isOn: Binding(
                    get: { alignsCutsAndGapsOnStart },
                    set: { onSetAlignCutsAndGapsOnStart($0) }
                )
            )
            .accessibilityIdentifier("toggle.stt_popup.align_cuts_and_gaps")
        }
        .toggleStyle(.taptionStandard)
        .font(.system(
            size: TaptionTypographyMetrics.bodyFontSize,
            weight: .regular
        ))
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        .disabled(state.phase.isBusy)
    }

    // Owner 2026-07-29: the "Use STT2" switch is gone — picking a second model
    // in the unified list IS enabling STT2. The cross-validation switch stays
    // (owner 2026-08-04 item 3 renamed it from "전체 STT2 비교" to
    // "STT2 교차 검증"; the run it arms is unchanged).
    private var stt2Controls: some View {
        VStack(alignment: .leading, spacing: 7) {
            Toggle(
                appUILocalization.text(AppUIStrings.sttSTT2CrossValidationTitle),
                isOn: Binding(
                    get: { state.usesFullSTT2Comparison },
                    set: { enabled in
                        if enabled, let missingSTT2Guidance {
                            guidance = missingSTT2Guidance
                        } else if enabled, let reason = fullSTT2UnavailableReason {
                            guidance = .fullSTT2Unavailable(reason: reason)
                        } else {
                            onToggleSTT2FullComparison(enabled)
                        }
                    }
                )
            )
            .accessibilityIdentifier("toggle.stt_popup.full_stt2_comparison")
        }
        .toggleStyle(.taptionStandard)
        .font(.system(
            size: TaptionTypographyMetrics.bodyFontSize,
            weight: .regular
        ))
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        .disabled(state.phase.isBusy)
    }

    /// `nil` when the STT2 slot holds a ready model; otherwise the guidance to
    /// show instead of arming full comparison.
    private var missingSTT2Guidance: STTPopupGuidance? {
        guard let stt2ModelID = state.stt2ModelID else {
            return .missingSTT2Selection
        }
        guard !state.isSTT2SlotModelInstalled else { return nil }
        return .missingSTT2Model(
            name: WhisperRecognitionModelCatalog.descriptor(for: stt2ModelID)?.displayName
                ?? stt2ModelID.rawValue,
            modelID: stt2ModelID
        )
    }

    /// The refusal reasons name the renamed control (owner 2026-08-04 item 3).
    /// Performance tier is intentionally not a cross-validation gate.
    private var fullSTT2UnavailableReason: String? {
        let profile = DeviceResourceManager.currentProfile()
        if profile.idiom == .phone {
            return AppUIStrings.sttSTT2CrossValidationPhoneUnavailableReason
        }
        if profile.physicalMemoryBytes < WhisperRecognitionSTT2ExecutionPolicy.minimumPhysicalMemoryBytes {
            return AppUIStrings.sttSTT2CrossValidationMemoryReason
        }
        if profile.lowPowerModeEnabled {
            return AppUIStrings.sttSTT2CrossValidationLowPowerReason
        }
        if !ThermalWorkloadPolicy.admitsNewOptionalWork(profile.thermalState) {
            return AppUIStrings.sttSTT2CrossValidationThermalReason
        }
        return nil
    }

    private func modelRowTrailingText(for descriptor: WhisperRecognitionModelDescriptor) -> String? {
        Self.modelRowTrailingText(for: descriptor, state: state)
    }

    static func modelRowTrailingText(
        for descriptor: WhisperRecognitionModelDescriptor,
        state: WhisperRecognitionMenuState
    ) -> String? {
        if descriptor.id == .appleSpeechTranscriber,
           AppleSpeechTranscriberModelAvailability.currentStatus == .available {
            return nil
        }
        return WhisperRecognitionMenuPresentation.rowTrailingText(
            for: descriptor,
            state: state
        )
    }

    private func modelRowSubtitle(for descriptor: WhisperRecognitionModelDescriptor) -> String {
        Self.modelRowSubtitle(
            for: descriptor,
            installInfo: state.modelInstallInfosByID[descriptor.id]
        )
    }

    static func modelRowSubtitle(
        for descriptor: WhisperRecognitionModelDescriptor,
        installInfo: WhisperRecognitionModelInstallInfo? = nil
    ) -> String {
        let subtitle = switch descriptor.id {
        case .appleSpeechTranscriber:
            "On-device · iOS 26+"
        case .largeV3TurboSTT2:
            "632 MB"
        case .smallMultilingual, .mediumMultilingual, .largeMultilingual:
            // The release gate is an internal catalog fact, not row copy.
            ""
        case .cohereTranscribe2Nano, .cohereTranscribe2, .deepgram, .elevenLabsScribe, .cartesiaInk:
            // STTUNI1213: these have no catalog descriptor; their second
            // line comes from `optionalModelRowSubtitle`.
            ""
        }
        guard let installedSizeText = installInfo?.installedSizeText else { return subtitle }
        return subtitle.isEmpty ? installedSizeText : "\(subtitle) · \(installedSizeText)"
    }

    private func isDownloading(_ modelID: WhisperRecognitionModelID) -> Bool {
        state.phase == .downloading
            && (state.downloadingModelID ?? state.selectedModelID) == modelID
    }

    private func downloadModel(_ modelID: WhisperRecognitionModelID) {
        // STTUNI1213: a Cohere checkpoint has its own pinned installer; a
        // cloud engine has nothing to download.
        if let cohereModelID = modelID.cohereModelID {
            guard CohereTranscribeDevicePolicy.currentAvailability(for: cohereModelID).isAvailable else {
                return
            }
            cohereDownloads.download(cohereModelID)
            return
        }
        guard !modelID.isOptionalEngine else { return }
        if let onDownloadModelID {
            onDownloadModelID(modelID)
        } else {
            onSelectModel(modelID)
            onDownloadModel()
        }
    }

    private func updateModel(_ modelID: WhisperRecognitionModelID) {
        if let onUpdateModelID {
            onUpdateModelID(modelID)
        } else {
            onSelectModel(modelID)
            onUpdateModel()
        }
    }

    private func deleteModel(_ modelID: WhisperRecognitionModelID) {
        if let cohereModelID = modelID.cohereModelID {
            // A deleted checkpoint cannot keep a lane: the same tap that
            // releases a slot releases it first.
            if state.slot(for: modelID) != nil {
                onSelectModel(modelID)
            }
            cohereDownloads.delete(cohereModelID)
            return
        }
        guard !modelID.isOptionalEngine else { return }
        if let onDeleteModelID {
            onDeleteModelID(modelID)
        } else {
            onSelectModel(modelID)
            onDeleteModel()
        }
    }

    /// Text candidates cover every changing/localized row value of the widest
    /// tab. The merged menu measures those once per SwiftUI body evaluation,
    /// outside all input callbacks, and clamps to the current safe viewport, so
    /// switching tabs never resizes the shared popup.
    static func measuredTexts(
        state: WhisperRecognitionMenuState,
        localization: AppUILocalization
    ) -> [String] {
        [
            localization.text(key: "menu.stt", source: AppUIStrings.sttMenuTitle),
            localization.text(AppUIStrings.sttAlignCutsAndGapsTitle),
            localization.text(AppUIStrings.sttSTT2CrossValidationTitle),
            localization.text(AppUIStrings.autoCaptionStartButtonTitle)
        ]
            + WhisperRecognitionModelCatalog.unifiedDescriptors.flatMap { descriptor in
                [
                    descriptor.displayName,
                    modelRowSubtitle(
                        for: descriptor,
                        installInfo: state.modelInstallInfosByID[descriptor.id]
                    ),
                    modelRowTrailingText(
                        for: descriptor,
                        state: state
                    ) ?? ""
                ]
            }
            + measuredOptionalModelTexts(state: state, localization: localization)
    }

    /// STTUNI1213: the Cohere and cloud rows' texts, in every state a row can
    /// show, so the popup width does not change when one finishes downloading
    /// or connects.
    private static func measuredOptionalModelTexts(
        state: WhisperRecognitionMenuState,
        localization: AppUILocalization
    ) -> [String] {
        SpeechRecognitionModelGroup.allCases.map {
            localization.text(SpeechRecognitionModelList.groupTitle($0))
        }
            + [
                localization.text(AppUIStrings.sttModelCloudConnectInSettings),
                localization.text(AppUIStrings.sttModelCloudConnectedStatus)
            ]
            + (SpeechRecognitionModelList.optionalOnDeviceModelIDs + SpeechRecognitionModelList.cloudModelIDs)
            .map { localization.text(SpeechRecognitionModelList.displayName(for: $0)) }
            + CohereTranscribeEngineCatalog.descriptors.map { descriptor in
                localization.text(
                    AppUIStrings.cohereModelDownloadSize,
                    replacements: ["{size}": optionalModelSizeText(byteCount: descriptor.expectedByteCount)]
                )
            }
    }
}

/// Measures the merged Auto Caption menu from the content its widest tab
/// actually presents. The iPad has enough room for a model row's title,
/// metadata and actions on one line; iPhone preserves its compact width. Long
/// localized text is capped at the safe viewport and uses the popup's internal
/// vertical scroll rather than expanding beyond the dismissal scrim.
nonisolated enum STTRecognitionPopupLayoutPolicy {
    static let safeHorizontalInset: CGFloat = 18
    static let compactPreferredWidth: CGFloat = 336
    static let regularMinimumWidth: CGFloat = 520
    static let regularMaximumWidth: CGFloat = 720
    static let horizontalContentInset: CGFloat = 36
    static let safeVerticalInset: CGFloat = 18
    static let initialContentFallbackHeight: CGFloat = 360
    /// Selection badge plus the download/update/delete command group in a
    /// unified model row. This is layout chrome, not a duplicated text guess.
    static let unifiedModelRowAccessoryWidth: CGFloat = 188

    static func idealWidth(
        availableWidth: CGFloat,
        isCompact: Bool,
        measuredTexts: [String]
    ) -> CGFloat {
        let safeWidth = max(1, availableWidth - safeHorizontalInset * 2)
        guard !isCompact else {
            return min(safeWidth, compactPreferredWidth)
        }
        let widestText = measuredTexts.reduce(CGFloat.zero) { current, text in
            max(current, measuredWidth(of: text))
        }
        let contentDrivenWidth = widestText
            + unifiedModelRowAccessoryWidth
            + horizontalContentInset
        return min(
            safeWidth,
            min(regularMaximumWidth, max(regularMinimumWidth, contentDrivenWidth))
        )
    }

    /// The sheet grows to its actual content first.  Only an over-height
    /// localized/model state becomes a scrolling surface, and it never grows
    /// beyond the dismissal-scrim safe viewport.
    static func idealHeight(
        availableHeight: CGFloat,
        contentHeight: CGFloat
    ) -> CGFloat {
        min(safeHeight(availableHeight: availableHeight), max(1, ceil(contentHeight)))
    }

    static func isVerticallyConstrained(
        availableHeight: CGFloat,
        contentHeight: CGFloat
    ) -> Bool {
        contentHeight > safeHeight(availableHeight: availableHeight)
    }

    static func unmeasuredContentFallbackHeight(availableHeight: CGFloat) -> CGFloat {
        min(safeHeight(availableHeight: availableHeight), initialContentFallbackHeight)
    }

    private static func safeHeight(availableHeight: CGFloat) -> CGFloat {
        max(1, availableHeight - safeVerticalInset * 2)
    }

    private static func measuredWidth(of text: String) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let font = UIFont.systemFont(
            ofSize: TaptionTypographyMetrics.bodyFontSize,
            weight: .semibold
        )
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
}

private struct STTPopupGuidance: Identifiable {
    enum Action: Equatable {
        case downloadSTT1
        case downloadModel(WhisperRecognitionModelID)
        case acknowledge
        case continueOnBattery(AutoCaptionPowerRunAuthorization)

        var isBatteryContinuation: Bool {
            if case .continueOnBattery = self { return true }
            return false
        }
    }

    let id: String
    let title: String
    let message: String
    let action: Action
    var replacements: [String: String] = [:]

    /// STTUNI1213: a Cohere checkpoint holding STT1 whose files are gone.
    static func missingOptionalSTT1(
        modelName: String,
        modelID: WhisperRecognitionModelID
    ) -> Self {
        Self(
            id: "missing_optional_stt1",
            title: AppUIStrings.sttGuidanceRecognitionModelRequiredTitle,
            message: AppUIStrings.sttGuidanceDownloadBeforeAutoCaptionTemplate,
            action: .downloadModel(modelID),
            replacements: ["{value1}": modelName]
        )
    }

    /// STTUNI1213: a cloud engine holding STT1 that is no longer connected.
    static func cloudNotConnected(modelName: String) -> Self {
        Self(
            id: "cloud_not_connected",
            title: modelName,
            message: AppUIStrings.sttModelCloudConnectInSettings,
            action: .acknowledge
        )
    }

    static func missingSTT1(selectedModelName: String) -> Self {
        Self(
            id: "missing_stt1",
            title: AppUIStrings.sttGuidanceWhisperModelRequiredTitle,
            message: AppUIStrings.sttGuidanceDownloadBeforeAutoCaptionTemplate,
            action: .downloadSTT1,
            replacements: ["{value1}": selectedModelName]
        )
    }

    /// Every model was deselected, so no lane can start.
    static let noModelSelected = Self(
        id: "no_model_selected",
        title: AppUIStrings.sttGuidanceRecognitionModelRequiredTitle,
        message: AppUIStrings.sttGuidanceSelectModelBeforeAutoCaptionMessage,
        action: .acknowledge
    )

    /// No second model picked yet, so there is no STT2 lane to compare against.
    static let missingSTT2Selection = Self(
        id: "missing_stt2_selection",
        title: AppUIStrings.sttGuidanceSTT2ModelRequiredTitle,
        message: AppUIStrings.sttGuidanceSelectSecondModelMessage,
        action: .acknowledge
    )

    static func missingSTT2Model(
        name: String,
        modelID: WhisperRecognitionModelID
    ) -> Self {
        Self(
            id: "missing_stt2_model",
            title: AppUIStrings.sttGuidanceSTT2ModelRequiredTitle,
            message: AppUIStrings.sttGuidanceDownloadBeforeSTT2Template,
            action: .downloadModel(modelID),
            replacements: ["{value1}": name]
        )
    }

    /// Same guidance, renamed with the control it refuses (owner 2026-08-04
    /// item 3). The id stays stable so existing diagnostics keep matching.
    static func fullSTT2Unavailable(reason: String) -> Self {
        Self(
            id: "full_stt2_unavailable",
            title: AppUIStrings.sttSTT2CrossValidationUnavailableTitle,
            message: reason,
            action: .acknowledge
        )
    }

    static func batteryAuthorization(
        _ authorization: AutoCaptionPowerRunAuthorization
    ) -> Self {
        let message = authorization.didClampCutPrecision
            ? AppUIStrings.autoCaptionPowerBatteryClampMessageTemplate
            : AppUIStrings.autoCaptionPowerBatteryMessage
        return Self(
            id: "auto_caption_battery_authorization",
            title: AppUIStrings.autoCaptionPowerPromptTitle,
            message: message,
            action: .continueOnBattery(authorization),
            replacements: [
                "{value1}": "+\(authorization.requestedCutPrecisionStep)",
                "{value2}": "\(authorization.effectiveCutPrecisionStep)"
            ]
        )
    }
}

/// Shared On/Off control for the four merged Auto Caption feature headers.
/// The switch remains interactive while the lower settings are dimmed.
struct AutoCaptionFeatureToggle: View {
    let title: String
    let isOn: Bool
    var isEnabled = true
    let accessibilityID: String
    let action: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Button(action: action) {
            TaptionStandardToggleSwitch(isOn: isOn)
        }
        .buttonStyle(.plain)
        .taptionButtonFamilyLayoutNeutralHitTarget(
            .compactStep,
            visibleHeight: TaptionToggleMetrics.trackHeight
        )
        .disabled(!isEnabled)
        .accessibilityLabel(title)
        .accessibilityValue(appUILocalization.text(isOn ? "On" : "Off"))
        .accessibilityIdentifier(accessibilityID)
    }
}

struct STTManagedModelRow: View {
    let title: String
    let subtitle: String
    let isSelected: Bool
    /// "STT1"/"STT2" once the model holds a lane. Selection order decides this.
    var slotBadge: String? = nil
    let trailingText: String?
    let isInstalled: Bool
    let isDownloading: Bool
    let canDownload: Bool
    var canDelete = true
    var isSelectionEnabled = true
    var accessibilityID: String? = nil
    let isBusy: Bool
    let hasUpdate: Bool
    let onSelect: () -> Void
    let onDownload: () -> Void
    let onUpdate: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void
    /// 0…1 while THIS row's model is downloading — the whole row box fills
    /// left-to-right as the progress bar (owner request; replaces the
    /// main-menu download bar).
    var downloadProgress: Double? = nil
    /// STTUNI1213: a cloud engine that is not connected. The row is greyed
    /// and carries a lock; its second line says how to connect.
    var isLocked = false

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                HStack(spacing: 8) {
                    if isLocked {
                        // Decorative: the row's second line carries the meaning.
                        Image(systemName: "lock.fill")
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(appUILocalization.text(title))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .medium
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if !subtitle.isEmpty {
                            Text(appUILocalization.text(subtitle))
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                    if let slotBadge {
                        Text(slotBadge)
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                            .frame(minWidth: 48, minHeight: 27)
                            .background(editorInterfaceSettings.palette.accentPrimary.opacity(0.10))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(
                                        editorInterfaceSettings.palette.accentPrimary.opacity(0.85),
                                        lineWidth: 1
                                    )
                            )
                            .accessibilityIdentifier("badge.stt_model_slot")
                    }
                    Spacer(minLength: 2)
                    if let trailingText {
                        Text(appUILocalization.text(trailingText))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
                // Owner 2026-08-04 item 1: only the selection block carries the
                // disabled dim. The row's Download action stays fully legible
                // for an undownloaded model, which is the whole point of the
                // gate; every disabled action still dims itself.
                .opacity(isSelectionEnabled ? 1 : 0.58)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            .disabled(!isSelectionEnabled || (isBusy && !isDownloading))
            .accessibilityValue(slotBadge ?? "unassigned")
            .accessibilityHint(appUILocalization.text(
                key: "uxd.c1.stt.row_hint",
                source: "Tap to assign this model to STT1 or STT2. Tap again to release it."
            ))
            .accessibilityIdentifier(accessibilityID ?? "row.stt_model")

            // UXD015H C22: only the actions that apply to this model's state
            // are drawn (Download/Update when it can be fetched, Cancel while it
            // downloads, Delete once it is installed).
            if canDownload && !isDownloading && (!isInstalled || hasUpdate) {
                rowAction(
                    title: appUILocalization.text(hasUpdate ? "Update" : "Download"),
                    systemImage: hasUpdate ? "arrow.triangle.2.circlepath" : "arrow.down.circle",
                    enabled: canDownload && !isBusy && (!isInstalled || hasUpdate),
                    action: hasUpdate ? onUpdate : onDownload
                )
            }
            if isDownloading {
                rowAction(
                    title: appUILocalization.text("Cancel"),
                    systemImage: "xmark.circle",
                    enabled: isDownloading,
                    action: onCancel
                )
            }
            if canDelete && isInstalled {
                rowAction(
                    title: appUILocalization.text("Delete"),
                    systemImage: "trash",
                    enabled: canDelete && isInstalled && !isBusy,
                    destructive: true,
                    action: onDelete
                )
            }
        }
        .padding(.horizontal, 9)
        .frame(minHeight: 54)
        .background(isSelected ? editorInterfaceSettings.palette.accentPrimary.opacity(0.13) : editorInterfaceSettings.palette.chromeWash(0.035))
        .background(
            GeometryReader { proxy in
                if isDownloading, let downloadProgress {
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.chromeInk(0.28))
                        .frame(
                            width: proxy.size.width
                                * CGFloat(min(max(downloadProgress, 0), 1))
                        )
                        .accessibilityIdentifier("progress.stt_model_row_fill")
                }
            }
        )
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
    }

    private func rowAction(
        title: String,
        systemImage: String,
        enabled: Bool,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: systemImage)
                    .font(TaptionButtonFamily.listRowAction.metrics.font())
                // Owner 2026-08-04 item 2: one point under the shared metadata
                // token, local to this row's command labels.
                Text(title)
                    .font(.system(
                        size: WhisperRecognitionMenuPresentation.modelRowActionLabelFontSize,
                        weight: .semibold
                    ))
            }
            .foregroundStyle(
                enabled
                    ? (destructive ? editorInterfaceSettings.palette.destructiveAccent : editorInterfaceSettings.palette.primaryText)
                    : editorInterfaceSettings.palette.mutedText.opacity(0.58)
            )
            .frame(width: 54)
            .frame(minHeight: TaptionButtonFamily.listRowAction.metrics.visibleHeight)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

struct STTPopupCommandButton: View {
    let title: String
    var systemImage: String? = nil
    var isEnabled = true
    var showsDisabledAppearance = false
    var isDestructive = false
    let action: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        TaptionPopupCommandRow(
            title: appUILocalization.text(title),
            systemImage: systemImage,
            isEnabled: isEnabled,
            showsDisabledAppearance: showsDisabledAppearance,
            isDestructive: isDestructive,
            action: action
        )
    }
}
