import SwiftUI
import TaptionSpeechPolicy
import UIKit

extension Notification.Name {
    static let betaDeviceTestVideoAnalysisTabRequested = Notification.Name(
        "BetaDeviceTestVideoAnalysisTabRequested"
    )
}

private struct SilenceCutTimingControl: View {
    let title: String
    let detail: String
    let value: Double
    let range: ClosedRange<Double>
    let accessibilityID: String
    let normalize: (Double) -> Double
    let onCommit: (Double) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var draftValue: Double
    @State private var isDragging = false

    init(title: String, detail: String, value: Double, range: ClosedRange<Double>,
         accessibilityID: String, normalize: @escaping (Double) -> Double,
         onCommit: @escaping (Double) -> Void) {
        self.title = title
        self.detail = detail
        self.value = value
        self.range = range
        self.accessibilityID = accessibilityID
        self.normalize = normalize
        self.onCommit = onCommit
        self._draftValue = State(initialValue: normalize(value))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize,
                                      weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(detail)
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(formattedValue)
                    .font(.system(size: TaptionTypographyMetrics.timecodeFontSize,
                                  weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    // UIS015B F18: the readout wears the shared slider value
                    // badge. The slider itself stays here because it commits
                    // once on release and the shared control has no such hook.
                    .settingsPopupValueChrome()
            }
            Slider(value: $draftValue, in: range, step: 0.1) { editing in
                isDragging = editing
                if !editing {
                    let committed = normalize(draftValue)
                    draftValue = committed
                    onCommit(committed)
                }
            }
            .tint(editorInterfaceSettings.palette.accentPrimary)
            .accessibilityLabel(title)
            .accessibilityValue(formattedValue)
            .accessibilityIdentifier(accessibilityID)
        }
        .padding(TaptionDesignMetrics.snugSpacing)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(RoundedRectangle(
            cornerRadius: TaptionDesignMetrics.cardCornerRadius,
            style: .continuous
        ))
        .onChange(of: value) { _, newValue in
            if !isDragging { draftValue = normalize(newValue) }
        }
    }

    private var formattedValue: String {
        appUILocalization.text(
            AppUIStrings.silenceCutSecondsValue,
            replacements: ["{value1}": String(format: "%.1f", draftValue)]
        )
    }
}

/// The merged 자동 자막 (Auto Caption) menu.
///
/// One menu now owns all analysis functions. The 영상 분석 popup's settings
/// layout and top-tab structure were kept as-is and the Auto Caption tab was
/// added in FRONT of them, while Noise Filter lives inside VAD, so the tabs read
/// `자동 자막 | VAD | 컷 분석 | 화자 인식 | 자동 번역`. Each tab keeps its own
/// start; the pinned bottom bar's 시작 runs all enabled stages as one
/// combined run and 정지 stops whatever is running, from any tab.
///
/// The type and file names are unchanged on purpose: `popup.waveform_vad_run`,
/// `button.video_analysis.tab.*` and `button.waveform_vad_run.*` are already
/// targeted by device automation, and the source-path guards in
/// `TaptionStudioSoftVisualSystemTests` name this file.
struct WaveformVADRunPopupView: View {
    enum Tab: String, CaseIterable {
        case autoCaption = "auto_caption"
        case vad
        case cut
        case speaker
        case translation
    }

    let settings: EditorInterfaceSettings
    let loadState: WaveformSpeechRegionLoadState
    let hasLoadedMedia: Bool
    let precisionStep: Int
    let subtitleAutoSnapEnabled: Bool
    let silenceCutSplitEnabled: Bool
    let silenceCutAutoDeleteEnabled: Bool
    let silenceCutMinimumSeconds: Double
    let silenceCutSpeechGuardSeconds: Double
    /// True from the press on 「무음 컷 삭제 시작」 until the delete (and any VAD
    /// run it needed first) settles. Not derived from `loadState`, because the
    /// apply that follows a VAD run outlives the loading state.
    let silenceCutDeleteInProgress: Bool
    let clipAnalysisProgress: Double?
    let clipAnalysisProgressDetail: VideoClipAnalysisProgressDetail?
    let canStartSpeakerRecognition: Bool
    var hasSourceSubtitlesForTranslation: Bool = false
    /// Owner gate, relocated from 설정 › 음성 into the 화자 인식 tab. When off the
    /// tab stays visible and offers the switch, but no run can start the engine.
    let isSpeakerRecognitionEnabled: Bool
    let isSpeakerLearningEnabled: Bool
    let speakerDiarizationProgress: Double?
    let autoCaptionMenuRunState: AutoCaptionMenuRunState
    let subtitleTranslationState: SubtitleTranslationProjectState
    let subtitleTranslationPresentation: AutoCaptionTranslationPresentation
    let subtitleTranslationLanguageCandidates: [SubtitleTranslationLanguageCandidate]
    let subtitleTranslationSearchText: String
    let subtitleTranslationSourceLanguageTag: String
    let subtitleTranslationProviderPresentation: SubtitleTranslationProviderPresentation
    /// The 자동 자막 tab's content, built by the canvas so this menu does not
    /// re-thread the whole recognition surface through its own parameter list.
    let autoCaptionTab: STTRecognitionPopupView
    let whisperRecognitionMenuState: WhisperRecognitionMenuState
    @ObservedObject var audioEnhancementCoordinator: AudioEnhancementFeatureCoordinator
    let onRunAudioEnhancement: (AudioEnhancementSettings) -> Void
    let onApplyAudioEnhancement: () -> Void
    let onBypassAudioEnhancement: () -> Void
    let onSetAudioEnhancementApplyFilter: (Bool) -> Void
    let onCancelAudioEnhancement: () -> Void
    let audioEnhancementProgress: Double?
    /// Save project settings without starting, resetting clips or dismissing.
    let onApply: (EditorInterfaceSettings) -> Void
    /// Explicit Save persists the next launch's defaults and reports success.
    let onSaveUserDefault: (EditorInterfaceSettings, Int, Bool, AutoCaptionMenuSaveReport) -> Bool
    /// Apply settings and start the VAD run.
    let onStart: (EditorInterfaceSettings) -> Void
    /// Apply the VAD tab's settings and start the COMBINED run across
    /// 자동 자막 + VAD + 컷 분석 + 화자 인식.
    let onStartCombinedRun: (
        EditorInterfaceSettings,
        AutoCaptionPowerRunAuthorization?
    ) -> Void
    /// Stops whatever is running, from any tab.
    let onStopRun: () -> Void
    let onChangePrecision: (Int) -> Void
    let onChangeSubtitleAutoSnap: (Bool) -> Void
    let onChangeSilenceCutSplit: (Bool) -> Void
    let onChangeSilenceCutAutoDelete: (Bool) -> Void
    let onChangeSilenceCutMinimumSeconds: (Double) -> Void
    let onChangeSilenceCutSpeechGuardSeconds: (Double) -> Void
    /// The 컷 분석 tab's delete button: delete silence now, running VAD first
    /// when there is no result yet. Deliberately not gated on
    /// `silenceCutSplitEnabled` — the press turns the switch on itself.
    let onStartSilenceCutDelete: () -> Void
    let onStartClipAnalysis: () -> Void
    let onStartSpeakerRecognition: () -> Void
    let onSetVADEnabled: (Bool) -> Void
    let onSetCutAnalysisEnabled: (Bool) -> Void
    let onSetSpeakerRecognitionEnabled: (Bool) -> Void
    let onSetSpeakerRecognitionMaximumSpeakerCount: (Int) -> Void
    let onSetSpeakerLearningEnabled: (Bool) -> Void
    let onSetSpeakerDiarizationEngine: (SpeakerDiarizationEngineID) -> Void
    let onSetTranslationEnabled: (Bool) -> Void
    let onSetTranslationOutputStyle: (SubtitleTranslationOutputStyle) -> Void
    let onUpdateTranslationSearch: (String) -> Void
    let onRefreshTranslationLanguages: () -> Void
    let onAddTranslationTarget: (String) -> Void
    let onRemoveTranslationTarget: (String) -> Void
    let onSelectTranslationTrack: (UUID?) -> Void
    let onStartTranslation: () -> Void
    let onCancelTranslation: () -> Void
    let onExportTranslationSRT: () -> Void
    let onSelectTranslationProvider: (SubtitleTranslationPresentationProvider) -> Void
    let onSelectTranslationLocalModel: (String) -> Void
    let onInstallTranslationLocalModel: () -> Void
    let onCancelTranslationLocalModelDownload: () -> Void
    let onDeleteTranslationLocalModel: () -> Void
    let onPrepareExternalAIRequest: () -> Void
    let onCopyExternalAIRequest: () -> Void
    let onImportExternalAIResult: () -> Void
    let onApplyExternalAIProposal: () -> Void
    let onClearExternalAIExchange: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.batchCaptionQueueDocumentLocked) private var isDocumentEditingBlocked
    @Environment(\.batchCaptionQueueMode) private var isBatchCaptionQueueMode
    @Environment(\.batchCaptionQueueCanStart) private var canStartBatchCaptionQueue
    @Environment(\.batchCaptionQueueRunning) private var isBatchCaptionQueueRunning
    @State private var selectedTab: Tab
    @State private var draftPresetLevel: Int
    @State private var savedMenuSettingsSnapshot: AutoCaptionMenuSettingsSnapshot?
    /// 화자 인식 engine picker. Device-global persisted preference, so it is
    /// read from and written to its own store rather than threaded through the
    /// document's settings pipeline.
    @State private var selectedSpeakerEngine: SpeakerDiarizationEngineID =
        SpeakerDiarizationEngineSelectionStore.loadSelectedEngine()
    @State private var speakerEngineInstallStates:
        [SpeakerDiarizationEngineID: WhisperRecognitionModelInstallState] = [:]
    @State private var downloadingSpeakerEngineID: SpeakerDiarizationEngineID?
    @State private var speakerEngineDownloadTask: Task<Void, Never>?
    @State private var speakerEngineDownloadProgress: Double?
    @State private var speakerEngineErrorText: String?

    init(
        settings: EditorInterfaceSettings,
        loadState: WaveformSpeechRegionLoadState,
        hasLoadedMedia: Bool = false,
        initialTab: Tab = .autoCaption,
        precisionStep: Int = 0,
        subtitleAutoSnapEnabled: Bool = true,
        silenceCutSplitEnabled: Bool = false,
        silenceCutAutoDeleteEnabled: Bool = false,
        silenceCutMinimumSeconds: Double = SilenceCutFramePolicy.defaultMinimumSilenceSeconds,
        silenceCutSpeechGuardSeconds: Double = SilenceCutFramePolicy.defaultSpeechGuardSeconds,
        // Deliberately has no default. Every other parameter here does, which
        // means an omitted one compiles and silently falls back — the same
        // shape of bug that hid the restore chip in landscape edit mode
        // (FEAT-027). This one is required so the canvas has to hand it over.
        silenceCutDeleteInProgress: Bool,
        clipAnalysisProgress: Double? = nil,
        clipAnalysisProgressDetail: VideoClipAnalysisProgressDetail? = nil,
        canStartSpeakerRecognition: Bool = false,
        hasSourceSubtitlesForTranslation: Bool = false,
        isSpeakerRecognitionEnabled: Bool = EditorInterfaceSettings.defaultSpeakerRecognitionEnabled,
        isSpeakerLearningEnabled: Bool = EditorInterfaceSettings.defaultSpeakerLearningEnabled,
        speakerDiarizationProgress: Double? = nil,
        autoCaptionMenuRunState: AutoCaptionMenuRunState = .idle,
        subtitleTranslationState: SubtitleTranslationProjectState = .initial,
        subtitleTranslationPresentation: AutoCaptionTranslationPresentation = .idle,
        subtitleTranslationLanguageCandidates: [SubtitleTranslationLanguageCandidate] = [],
        subtitleTranslationSearchText: String = "",
        subtitleTranslationSourceLanguageTag: String = Locale.current.identifier,
        subtitleTranslationProviderPresentation: SubtitleTranslationProviderPresentation = .initial,
        autoCaptionTab: STTRecognitionPopupView,
        whisperRecognitionMenuState: WhisperRecognitionMenuState,
        audioEnhancementCoordinator: AudioEnhancementFeatureCoordinator,
        onRunAudioEnhancement: @escaping (AudioEnhancementSettings) -> Void = { _ in },
        onApplyAudioEnhancement: @escaping () -> Void = {},
        onBypassAudioEnhancement: @escaping () -> Void = {},
        onSetAudioEnhancementApplyFilter: @escaping (Bool) -> Void = { _ in },
        onCancelAudioEnhancement: @escaping () -> Void = {},
        audioEnhancementProgress: Double? = nil,
        onApply: @escaping (EditorInterfaceSettings) -> Void = { _ in },
        onSaveUserDefault: @escaping (EditorInterfaceSettings, Int, Bool, AutoCaptionMenuSaveReport) -> Bool = { _, _, _, _ in false },
        onStart: @escaping (EditorInterfaceSettings) -> Void,
        onStartCombinedRun: @escaping (
            EditorInterfaceSettings,
            AutoCaptionPowerRunAuthorization?
        ) -> Void = { _, _ in },
        onStopRun: @escaping () -> Void = {},
        onChangePrecision: @escaping (Int) -> Void = { _ in },
        onChangeSubtitleAutoSnap: @escaping (Bool) -> Void = { _ in },
        onChangeSilenceCutSplit: @escaping (Bool) -> Void = { _ in },
        onChangeSilenceCutAutoDelete: @escaping (Bool) -> Void = { _ in },
        onChangeSilenceCutMinimumSeconds: @escaping (Double) -> Void = { _ in },
        onChangeSilenceCutSpeechGuardSeconds: @escaping (Double) -> Void = { _ in },
        // Non-defaulted for the same reason as `silenceCutDeleteInProgress`: a
        // no-op default would render a button that looks live and does nothing.
        onStartSilenceCutDelete: @escaping () -> Void,
        onStartClipAnalysis: @escaping () -> Void = {},
        onStartSpeakerRecognition: @escaping () -> Void = {},
        onSetVADEnabled: @escaping (Bool) -> Void = { _ in },
        onSetCutAnalysisEnabled: @escaping (Bool) -> Void = { _ in },
        onSetSpeakerRecognitionEnabled: @escaping (Bool) -> Void = { _ in },
        onSetSpeakerRecognitionMaximumSpeakerCount: @escaping (Int) -> Void = { _ in },
        onSetSpeakerLearningEnabled: @escaping (Bool) -> Void = { _ in },
        onSetSpeakerDiarizationEngine: @escaping (SpeakerDiarizationEngineID) -> Void = {
            SpeakerDiarizationEngineSelectionStore.saveSelectedEngine($0)
        },
        onSetTranslationEnabled: @escaping (Bool) -> Void = { _ in },
        onSetTranslationOutputStyle: @escaping (SubtitleTranslationOutputStyle) -> Void = { _ in },
        onUpdateTranslationSearch: @escaping (String) -> Void = { _ in },
        onRefreshTranslationLanguages: @escaping () -> Void = {},
        onAddTranslationTarget: @escaping (String) -> Void = { _ in },
        onRemoveTranslationTarget: @escaping (String) -> Void = { _ in },
        onSelectTranslationTrack: @escaping (UUID?) -> Void = { _ in },
        onStartTranslation: @escaping () -> Void = {},
        onCancelTranslation: @escaping () -> Void = {},
        onExportTranslationSRT: @escaping () -> Void = {},
        onSelectTranslationProvider: @escaping (SubtitleTranslationPresentationProvider) -> Void = { _ in },
        onSelectTranslationLocalModel: @escaping (String) -> Void = { _ in },
        onInstallTranslationLocalModel: @escaping () -> Void = {},
        onCancelTranslationLocalModelDownload: @escaping () -> Void = {},
        onDeleteTranslationLocalModel: @escaping () -> Void = {},
        onPrepareExternalAIRequest: @escaping () -> Void = {},
        onCopyExternalAIRequest: @escaping () -> Void = {},
        onImportExternalAIResult: @escaping () -> Void = {},
        onApplyExternalAIProposal: @escaping () -> Void = {},
        onClearExternalAIExchange: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void
    ) {
        let normalized = settings.normalized
        self.settings = normalized
        self.loadState = loadState
        self.hasLoadedMedia = hasLoadedMedia
        self.precisionStep = precisionStep
        self.subtitleAutoSnapEnabled = subtitleAutoSnapEnabled
        self.silenceCutSplitEnabled = silenceCutSplitEnabled
        self.silenceCutAutoDeleteEnabled = silenceCutAutoDeleteEnabled
        self.silenceCutMinimumSeconds = silenceCutMinimumSeconds
        self.silenceCutSpeechGuardSeconds = silenceCutSpeechGuardSeconds
        self.silenceCutDeleteInProgress = silenceCutDeleteInProgress
        self.clipAnalysisProgress = clipAnalysisProgress
        self.clipAnalysisProgressDetail = clipAnalysisProgressDetail
        self.canStartSpeakerRecognition = canStartSpeakerRecognition
        self.hasSourceSubtitlesForTranslation = hasSourceSubtitlesForTranslation
        self.isSpeakerRecognitionEnabled = isSpeakerRecognitionEnabled
        self.isSpeakerLearningEnabled = isSpeakerLearningEnabled
        self.speakerDiarizationProgress = speakerDiarizationProgress
        self.autoCaptionMenuRunState = autoCaptionMenuRunState
        self.subtitleTranslationState = subtitleTranslationState
        self.subtitleTranslationPresentation = subtitleTranslationPresentation
        self.subtitleTranslationLanguageCandidates = subtitleTranslationLanguageCandidates
        self.subtitleTranslationSearchText = subtitleTranslationSearchText
        self.subtitleTranslationSourceLanguageTag = subtitleTranslationSourceLanguageTag
        self.subtitleTranslationProviderPresentation = subtitleTranslationProviderPresentation
        self.autoCaptionTab = autoCaptionTab
        self.whisperRecognitionMenuState = whisperRecognitionMenuState
        self.audioEnhancementCoordinator = audioEnhancementCoordinator
        self.onRunAudioEnhancement = onRunAudioEnhancement
        self.onApplyAudioEnhancement = onApplyAudioEnhancement
        self.onBypassAudioEnhancement = onBypassAudioEnhancement
        self.onSetAudioEnhancementApplyFilter = onSetAudioEnhancementApplyFilter
        self.onCancelAudioEnhancement = onCancelAudioEnhancement
        self.audioEnhancementProgress = audioEnhancementProgress
        self.onApply = onApply
        self.onSaveUserDefault = onSaveUserDefault
        self.onStart = onStart
        self.onStartCombinedRun = onStartCombinedRun
        self.onStopRun = onStopRun
        self.onChangePrecision = onChangePrecision
        self.onChangeSubtitleAutoSnap = onChangeSubtitleAutoSnap
        self.onChangeSilenceCutSplit = onChangeSilenceCutSplit
        self.onChangeSilenceCutAutoDelete = onChangeSilenceCutAutoDelete
        self.onChangeSilenceCutMinimumSeconds = onChangeSilenceCutMinimumSeconds
        self.onChangeSilenceCutSpeechGuardSeconds = onChangeSilenceCutSpeechGuardSeconds
        self.onStartSilenceCutDelete = onStartSilenceCutDelete
        self.onStartClipAnalysis = onStartClipAnalysis
        self.onStartSpeakerRecognition = onStartSpeakerRecognition
        self.onSetVADEnabled = onSetVADEnabled
        self.onSetCutAnalysisEnabled = onSetCutAnalysisEnabled
        self.onSetSpeakerRecognitionEnabled = onSetSpeakerRecognitionEnabled
        self.onSetSpeakerRecognitionMaximumSpeakerCount =
            onSetSpeakerRecognitionMaximumSpeakerCount
        self.onSetSpeakerLearningEnabled = onSetSpeakerLearningEnabled
        self.onSetSpeakerDiarizationEngine = onSetSpeakerDiarizationEngine
        self.onSetTranslationEnabled = onSetTranslationEnabled
        self.onSetTranslationOutputStyle = onSetTranslationOutputStyle
        self.onUpdateTranslationSearch = onUpdateTranslationSearch
        self.onRefreshTranslationLanguages = onRefreshTranslationLanguages
        self.onAddTranslationTarget = onAddTranslationTarget
        self.onRemoveTranslationTarget = onRemoveTranslationTarget
        self.onSelectTranslationTrack = onSelectTranslationTrack
        self.onStartTranslation = onStartTranslation
        self.onCancelTranslation = onCancelTranslation
        self.onExportTranslationSRT = onExportTranslationSRT
        self.onSelectTranslationProvider = onSelectTranslationProvider
        self.onSelectTranslationLocalModel = onSelectTranslationLocalModel
        self.onInstallTranslationLocalModel = onInstallTranslationLocalModel
        self.onCancelTranslationLocalModelDownload = onCancelTranslationLocalModelDownload
        self.onDeleteTranslationLocalModel = onDeleteTranslationLocalModel
        self.onPrepareExternalAIRequest = onPrepareExternalAIRequest
        self.onCopyExternalAIRequest = onCopyExternalAIRequest
        self.onImportExternalAIResult = onImportExternalAIResult
        self.onApplyExternalAIProposal = onApplyExternalAIProposal
        self.onClearExternalAIExchange = onClearExternalAIExchange
        self.onDismiss = onDismiss
        _selectedTab = State(initialValue: initialTab)
        _draftPresetLevel = State(initialValue: normalized.waveformVADPresetLevel)
    }

    private var isLoading: Bool {
        if case .loading = loadState { return true }
        return false
    }

    private var isAnalyzing: Bool { clipAnalysisProgress != nil }

    private var canStartVAD: Bool {
        !isBatchCaptionQueueMode && !isDocumentEditingBlocked
            && hasLoadedMedia && settings.waveformVADEnabled && !isLoading
    }

    /// The silence-cut delete needs media and a free run slot, but it does
    /// *not* need a VAD result or the split switch: the press runs the former
    /// and turns on the latter. `isAnyNonAudioRunActive` is what keeps it from
    /// joining a VAD load or an Auto Caption run that is already under way.
    private var canStartSilenceCutDelete: Bool {
        !isBatchCaptionQueueMode && !isDocumentEditingBlocked
            && hasLoadedMedia && !isAnyNonAudioRunActive
            && !silenceCutDeleteInProgress
    }

    /// Anything the merged menu can start is currently running, so 정지 is live
    /// on every tab.
    private var isAnyRunActive: Bool {
        isAnyNonAudioRunActive || isAudioEnhancementRunning
    }

    private var isAnyNonAudioRunActive: Bool {
        isBatchCaptionQueueRunning
            || autoCaptionMenuRunState.isRunning
            || isLoading
            || isAnalyzing
            || speakerDiarizationProgress != nil
            || whisperRecognitionMenuState.isRecognitionRunning
            || subtitleTranslationPresentation.isRunning
    }

    private var isAudioEnhancementRunning: Bool {
        if case .running = audioEnhancementCoordinator.state.phase {
            return true
        }
        return false
    }

    private var canStartCombinedRun: Bool {
        (isBatchCaptionQueueMode || hasLoadedMedia)
            && (!isBatchCaptionQueueMode || canStartBatchCaptionQueue)
            && (isBatchCaptionQueueMode || !isDocumentEditingBlocked)
            && !isAnyRunActive
            && !AutoCaptionMenuRunStage.plan(
                for: appliedSettings,
                translationEnabled: subtitleTranslationState.isEnabled
            ).isEmpty
    }

    /// Single source of truth for the speaker run button so the enabled state
    /// and the tap guard can never disagree.
    private var canRunSpeakerRecognition: Bool {
        !isBatchCaptionQueueMode && !isDocumentEditingBlocked
            && isSpeakerRecognitionEnabled
            && canStartSpeakerRecognition
            && speakerDiarizationProgress == nil
            && speakerEngineDownloadProgress == nil
            && speakerEngineReadiness(selectedSpeakerEngine).canStart
    }

    private func speakerEngineReadiness(
        _ engine: SpeakerDiarizationEngineID
    ) -> SpeakerDiarizationEngineReadiness {
        SpeakerDiarizationEngineStartPolicy.readiness(
            for: engine,
            installState: speakerEngineInstallStates[engine]
                ?? SpeakerDiarizationEngineModelInstaller.installState(for: engine)
        )
    }

    private func refreshSpeakerEngineInstallStates() {
        var states: [SpeakerDiarizationEngineID: WhisperRecognitionModelInstallState] = [:]
        for descriptor in SpeakerDiarizationEngineCatalog.selectableDescriptors {
            states[descriptor.id] = SpeakerDiarizationEngineModelInstaller
                .installState(for: descriptor.id)
        }
        speakerEngineInstallStates = states
    }

    private var appliedSettings: EditorInterfaceSettings {
        var copy = settings
        copy.waveformVADPresetLevel = draftPresetLevel
        return copy.normalized
    }

    private var menuSettingsSnapshot: AutoCaptionMenuSettingsSnapshot {
        let value = appliedSettings
        let pipeline = audioEnhancementCoordinator.state.pipeline
        let noiseTitle = uiText(key: "audioEnhancementNoiseReductionTitle", source: "Noise reduction")
        let speechTitle = uiText(key: "audioEnhancementSpeechEnhancementTitle", source: "Speech enhancement")
        let providerTitle: String
        switch subtitleTranslationProviderPresentation.selectedProvider {
        case .apple: providerTitle = AppUIStrings.autoTranslationAppleProviderTitle
        case .downloadedLocalLLM: providerTitle = AppUIStrings.settingsAIProviderDownloadedLocalLLMModelSectionTitle
        case .chatGPTManual: providerTitle = AppUIStrings.autoTranslationManualChatGPTTitle
        }
        return AutoCaptionMenuSettingsSnapshot(entries: [
            .init("auto_caption", AppUIStrings.sttMenuTitle, value.autoCaptionEnabled),
            .init("lora", AppUIStrings.sttUsesLoRATitle, value.autoCaptionUsesLoRA),
            .init("dl", AppUIStrings.sttUsesDLTitle, value.autoCaptionUsesDL),
            .init("stt1", "STT1", whisperRecognitionMenuState.stt1ModelID?.rawValue ?? "–"),
            .init("stt2", "STT2", whisperRecognitionMenuState.stt2ModelID?.rawValue ?? "–"),
            .init("stt2_comparison", AppUIStrings.sttSTT2CrossValidationTitle, whisperRecognitionMenuState.usesFullSTT2Comparison),
            .init("align_cuts_gaps", AppUIStrings.sttAlignCutsAndGapsTitle, autoCaptionTab.alignsCutsAndGapsOnStart),
            .init("vad", AppUIStrings.vadSectionTitle, value.waveformVADEnabled),
            .init("vad_preset", AppUIStrings.settingsWaveformVADPresetTitle, String(value.waveformVADPresetLevel)),
            .init("vad_noise", AppUIStrings.vadNoiseSuppressionTitle, value.waveformVADNoiseSuppressionEnabled),
            .init("webrtc_enabled", "WebRTC APM", pipeline.webRTC.enabled),
            .init("webrtc_noise", "WebRTC APM · \(noiseTitle)", String(AudioEnhancementEngineID.webRTCAudioProcessing.noiseReductionStep(for: pipeline.webRTC.noiseReductionLevel))),
            .init("webrtc_speech", "WebRTC APM · \(speechTitle)", String(pipeline.webRTC.speechEnhancementLevel)),
            .init("clear_voice_enabled", "FINALiER Clear Voice", pipeline.clearVoice.enabled),
            .init("clear_voice_noise", "FINALiER Clear Voice · \(noiseTitle)", String(AudioEnhancementEngineID.taptionClearVoice.noiseReductionStep(for: pipeline.clearVoice.noiseReductionLevel))),
            .init("clear_voice_speech", "FINALiER Clear Voice · \(speechTitle)", String(pipeline.clearVoice.speechEnhancementLevel)),
            .init("cut_analysis", AppUIStrings.cutAnalysisSectionTitle, value.clipAnalysisEnabled),
            .init("cut_precision", AppUIStrings.cutAnalysisPrecisionTitle, String(ClipAnalysisSettingsStore.displayStep(forRawPrecision: precisionStep))),
            .init("subtitle_snap", AppUIStrings.cutAnalysisSubtitleAutoSnapTitle, subtitleAutoSnapEnabled),
            .init("silence_split", AppUIStrings.silenceCutSplitTitle, silenceCutSplitEnabled),
            .init("silence_delete", AppUIStrings.silenceCutAutoDeleteTitle, silenceCutAutoDeleteEnabled),
            .init("silence_minimum", AppUIStrings.silenceCutMinimumTitle, String(format: "%.1f", silenceCutMinimumSeconds)),
            .init("speech_margin", AppUIStrings.silenceCutSpeechMarginTitle, String(format: "%.1f", silenceCutSpeechGuardSeconds)),
            .init("speaker", AppUIStrings.speakerRecognitionSectionTitle, isSpeakerRecognitionEnabled),
            .init("speaker_count", AppUIStrings.speakerRecognitionLimitTitle, String(value.speakerRecognitionMaximumSpeakerCount)),
            .init("speaker_learning", AppUIStrings.settingsSpeakerLearningTitle, isSpeakerLearningEnabled),
            .init("speaker_engine", AppUIStrings.speakerEngineSectionTitle, selectedSpeakerEngine.rawValue),
            .init("translation", AppUIStrings.autoTranslationTitle, subtitleTranslationState.isEnabled),
            .init("translation_provider", AppUIStrings.settingsAIProvidersSectionTitle, providerTitle),
            .init("translation_model", AppUIStrings.settingsAIProviderDownloadedLocalLLMModelSectionTitle,
                subtitleTranslationProviderPresentation.localModel.selectedModelID ?? "–"),
            .init("translation_style", AppUIStrings.autoTranslationOutputStyleTitle,
                subtitleTranslationState.outputStyle == .translatedOnly
                    ? AppUIStrings.autoTranslationTranslatedOnlyTitle : AppUIStrings.autoTranslationWithOriginalTitle),
            .init("translation_targets", AppUIStrings.autoTranslationTargetLanguagesTitle,
                subtitleTranslationState.targetLanguageTags.joined(separator: ", "))
        ])
    }

    var body: some View {
        ZStack {
            PrimaryEditorPopupScrim(
                color: editorInterfaceSettings.palette.overlayScrim,
                onDismiss: onDismiss
            )

            GeometryReader { proxy in
                // Subtitle, Auto Caption, Settings and Chapters share one
                // measured outer frame. Every tab scrolls inside this frame.
                let layout = PopupViewportPolicy.primaryEditorLayout(
                    compact: horizontalSizeClass == .compact,
                    viewport: proxy.size,
                    phoneSheet: UIDevice.current.userInterfaceIdiom == .phone
                )
                VStack(alignment: .leading, spacing: layout.stackSpacing) {
                    header
                    tabBar
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 12) {
                            switch selectedTab {
                            case .autoCaption:
                                // STTUNI1213 (owner 2026-12-13): the Cohere
                                // checkpoints are rows of the tab's own model
                                // list now, so no separate section follows it.
                                autoCaptionTab
                            case .vad:
                                vadTab
                            case .cut:
                                cutTab
                            case .speaker:
                                speakerTab
                            case .translation:
                                translationTab
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        // Rounded cards and model rows must stay one physical
                        // pixel inside the scroll viewport on both sides. At
                        // x=0 their antialiased stroke was clipped into a flat
                        // vertical edge on iPad.
                        .padding(.horizontal, TaptionDesignMetrics.hairlineSpacing)
                        .disabled(isDocumentEditingBlocked)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    // IPHN019A1: a hairline marks where the scrolling tab ends
                    // and the pinned run bar begins, so a half-scrolled row no
                    // longer reads as sitting under the run summary.
                    Divider()
                        .overlay(editorInterfaceSettings.palette.decorativeDivider)
                    runControlBar
                }
                .padding(layout.panelInset)
                .frame(
                    width: layout.panelSize.width,
                    height: layout.panelSize.height,
                    alignment: .top
                )
                .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                .taptionPhoneSheetPlacement(
                    isActive: UIDevice.current.userInterfaceIdiom == .phone,
                    palette: editorInterfaceSettings.palette,
                    onDismiss: onDismiss
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.waveform_vad_run")
        .accessibilityValue(loadState.accessibilityValue)
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            if savedMenuSettingsSnapshot == nil { savedMenuSettingsSnapshot = menuSettingsSnapshot }
        }
        .onReceive(NotificationCenter.default.publisher(for: .betaDeviceTestVideoAnalysisTabRequested)) { notification in
            guard ProcessInfo.processInfo.environment["TAPTION_BETA_DEVICE_TEST_PLAN"] == "video_analysis",
                  let rawTab = notification.userInfo?["tab"] as? String,
                  let tab = Tab(rawValue: rawTab) else {
                return
            }
            selectedTab = tab
        }
    }

    /// UXD015H C20: the short tab/stage label for the speech-region (VAD)
    /// analysis, localized instead of the hard-coded "VAD".
    private var voiceSegmentsTitle: String {
        uiText(key: "uxd.c3.autocaption.tab.voice_segments", source: "Voice segments")
    }

    /// One-line height of the 18 pt title; the close button's 44 pt hit area
    /// overflows into the panel inset instead of growing the row.
    private static let headerRowHeight: CGFloat = 22

    private var header: some View {
        HStack {
            Text(uiText(key: "menu.stt", source: AppUIStrings.sttMenuTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer()
            // UXD015H C14: the same 44-pt close control the project menu has,
            // routed through the scrim's own dismiss path.
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(
                width: TaptionControlMetrics.minimumTouchTargetHeight,
                height: Self.headerRowHeight
            )
            .accessibilityLabel(uiText(AppUIStrings.chapterExportCloseTitle))
            .accessibilityIdentifier("button.auto_caption_menu.close")
        }
        .frame(height: Self.headerRowHeight)
    }

    private var tabBar: some View {
        CompactPopupSegmentedControl(
            items: Tab.allCases,
            selectedItem: selectedTab,
            title: { tab in
            switch tab {
                case .autoCaption:
                    return uiText(key: "menu.stt", source: AppUIStrings.sttMenuTitle)
                case .vad: return voiceSegmentsTitle
                case .cut: return uiText(AppUIStrings.videoAnalysisCutTabTitle)
                case .speaker: return uiText(AppUIStrings.videoAnalysisSpeakerTabTitle)
                case .translation: return uiText(AppUIStrings.autoTranslationTitle)
                }
            },
            showsPremiumBadge: { _ in false },
            accessibilityIdentifier: {
                "button.video_analysis.tab.\($0.rawValue)"
            },
            progress: { tabProgress(for: $0) },
            progressTint: .blue,
            onSelect: { selectedTab = $0 }
        )
    }

    private func tabProgress(for tab: Tab) -> Double? {
        let stage: AutoCaptionMenuRunStage
        let liveProgress: Double?
        switch tab {
        case .autoCaption:
            stage = .autoCaption
            liveProgress = whisperRecognitionMenuState.isRecognitionRunning
                ? whisperRecognitionMenuState.progressFraction
                : nil
        case .vad:
            stage = .vad
            if case .loading(_, let progress) = loadState {
                liveProgress = progress
            } else {
                liveProgress = nil
            }
        case .cut:
            stage = .cutAnalysis
            // Engine phases have different costs; the weighted fraction is an
            // internal coordinator hint, not a measured percent complete.
            if isAnalyzing { return nil }
            liveProgress = nil
        case .speaker:
            stage = .speakerRecognition
            liveProgress = speakerDiarizationProgress
        case .translation:
            stage = .translation
            liveProgress = subtitleTranslationPresentation.isRunning
                ? subtitleTranslationPresentation.overallProgress
                : nil
        }
        if let liveProgress { return liveProgress }
        guard autoCaptionMenuRunState.plannedStages.contains(stage) else { return nil }
        if autoCaptionMenuRunState.completedStages.contains(stage)
            || autoCaptionMenuRunState.failures.contains(where: { $0.stage == stage }) {
            return 1
        }
        return autoCaptionMenuRunState.isRunning ? 0 : nil
    }

    // MARK: - Combined run bar

    /// Start/stop stay on the left and project Save stays on the right on every
    /// tab. Save commits the current menu settings without dismissing the menu.
    private var runControlBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(runPlanStatusText)
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .lineLimit(2)
                .accessibilityIdentifier("text.auto_caption_menu.run_plan")
            if !autoCaptionMenuRunState.failures.isEmpty {
                Text(runFailureStatusText)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                    .lineLimit(3)
                    .accessibilityIdentifier("text.auto_caption_menu.run_failures")
            }
            switch overallProgressDisplay {
            case .hidden:
                EmptyView()
            case .indeterminateCut:
                ProgressView(uiText(AppUIStrings.cutAnalysisAnalyzingTitle))
                    .tint(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .accessibilityIdentifier("progress.auto_caption_menu.cut_indeterminate")
            case .determinate(let progress):
                combinedRunProgressRow(
                    title: uiText(AppUIStrings.autoCaptionOverallProgressTitle),
                    progress: progress
                )
            }
            if autoCaptionMenuRunState.isRunning {
                combinedRunTimingRow
            }
            if shouldShowDetailedRunLog {
                detailedRunLog
            }
            HStack(spacing: 8) {
                footerButton(
                    title: uiText(AppUIStrings.autoCaptionStartAllButtonTitle),
                    systemImage: "waveform.badge.mic",
                    accessibilityID: "button.auto_caption_menu.start",
                    isProminent: true,
                    isEnabled: canStartCombinedRun
                ) {
                    guard canStartCombinedRun else { return }
                    requestAuthorizedCombinedRunStart()
                }
                footerButton(
                    title: uiText(AppUIStrings.autoCaptionStopAllButtonTitle),
                    accessibilityID: "button.auto_caption_menu.stop",
                    isProminent: false,
                    isEnabled: isAnyRunActive
                ) {
                    guard isAnyRunActive else { return }
                    if isAudioEnhancementRunning {
                        onCancelAudioEnhancement()
                    }
                    if isAnyNonAudioRunActive {
                        onStopRun()
                    }
                }
                Spacer(minLength: 0)
                footerButton(
                    title: uiText(AppUIStrings.settingsSaveTitle),
                    accessibilityID: "button.auto_caption_menu.save",
                    isProminent: true,
                    isEnabled: !isAnyRunActive && !isDocumentEditingBlocked
                ) {
                    guard !isAnyRunActive, !isDocumentEditingBlocked else { return }
                    let snapshot = menuSettingsSnapshot
                    let report = snapshot.report(
                        since: savedMenuSettingsSnapshot ?? snapshot, localization: appUILocalization
                    )
                    onApply(appliedSettings)
                    if onSaveUserDefault(appliedSettings, precisionStep, subtitleAutoSnapEnabled, report) {
                        savedMenuSettingsSnapshot = snapshot
                    }
                }
            }
        }
    }

    private func requestAuthorizedCombinedRunStart() {
        guard configuredRunStages.contains(.autoCaption) else {
            onStartCombinedRun(
                appliedSettings,
                nil
            )
            return
        }
        let authorization = AutoCaptionPowerRunPolicy.authorization(
            route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
            requestedCutPrecisionStep: precisionStep
        )
        onStartCombinedRun(
            appliedSettings,
            authorization
        )
    }

    private var configuredRunStages: [AutoCaptionMenuRunStage] {
        AutoCaptionMenuRunStage.plan(
            for: appliedSettings,
            translationEnabled: subtitleTranslationState.isEnabled
        )
    }

    private var runPlanStatusText: String {
        let stages = autoCaptionMenuRunState.isRunning || autoCaptionMenuRunState.hasResults
            ? autoCaptionMenuRunState.plannedStages
            : configuredRunStages
        let value = stages.isEmpty
            ? uiText(AppUIStrings.autoCaptionNoFunctionsSelectedTitle)
            : stages.map(stageTitle).joined(separator: " + ")
        return appUILocalization.text(
            AppUIStrings.autoCaptionRunPlanTemplate,
            replacements: ["{value1}": value]
        )
    }

    private var runFailureStatusText: String {
        let value = autoCaptionMenuRunState.failures.map { failure in
            let reason = failure.detail.map(uiText) ?? failureReasonTitle(failure.reason)
            return "\(stageTitle(failure.stage)): \(reason)"
        }.joined(separator: " · ")
        return appUILocalization.text(
            AppUIStrings.autoCaptionRunFailuresTemplate,
            replacements: ["{value1}": value]
        )
    }

    enum OverallProgressDisplay: Equatable {
        case hidden
        case indeterminateCut
        case determinate(Double)
    }

    static func overallProgressDisplay(
        runState: AutoCaptionMenuRunState,
        activeStageProgress: Double?,
        isAnalyzing: Bool,
        isRecognitionRunning: Bool,
        recognitionProgress: Double,
        isVADLoading: Bool,
        vadProgress: Double?,
        speakerProgress: Double?,
        isTranslationRunning: Bool,
        translationProgress: Double
    ) -> OverallProgressDisplay {
        if runState.isRunning
            || !runState.completedStages.isEmpty
            || !runState.failures.isEmpty {
            if isAnalyzing && !isRecognitionRunning && runState.activeStage == .cutAnalysis {
                return .indeterminateCut
            }
            return .determinate(runState.overallProgress(activeStageProgress: activeStageProgress))
        }
        if isRecognitionRunning {
            return .determinate(min(1, max(0, recognitionProgress)))
        }
        if isVADLoading {
            return .determinate(min(1, max(0, vadProgress ?? 0)))
        }
        if let speakerProgress {
            return .determinate(min(1, max(0, speakerProgress)))
        }
        if isTranslationRunning {
            return .determinate(min(1, max(0, translationProgress)))
        }
        if isAnalyzing {
            return .indeterminateCut
        }
        return .hidden
    }

    private var overallProgressDisplay: OverallProgressDisplay {
        let vadProgress: Double?
        if case .loading(_, let progress) = loadState {
            vadProgress = progress
        } else {
            vadProgress = nil
        }
        return Self.overallProgressDisplay(
            runState: autoCaptionMenuRunState,
            activeStageProgress: activeStageProgress,
            isAnalyzing: isAnalyzing,
            isRecognitionRunning: whisperRecognitionMenuState.isRecognitionRunning,
            recognitionProgress: whisperRecognitionMenuState.progressFraction,
            isVADLoading: isLoading,
            vadProgress: vadProgress,
            speakerProgress: speakerDiarizationProgress,
            isTranslationRunning: subtitleTranslationPresentation.isRunning,
            translationProgress: subtitleTranslationPresentation.overallProgress
        )
    }

    private var shouldShowOverallProgress: Bool {
        overallProgressDisplay != .hidden
    }

    private var detailedLogStages: [AutoCaptionMenuRunStage] {
        if autoCaptionMenuRunState.isRunning || autoCaptionMenuRunState.hasResults {
            return autoCaptionMenuRunState.plannedStages
        }
        var stages: [AutoCaptionMenuRunStage] = []
        if isLoading { stages.append(.vad) }
        if whisperRecognitionMenuState.isRecognitionRunning {
            stages.append(.autoCaption)
        }
        if isAnalyzing { stages.append(.cutAnalysis) }
        if speakerDiarizationProgress != nil { stages.append(.speakerRecognition) }
        if subtitleTranslationPresentation.isRunning { stages.append(.translation) }
        return stages
    }

    private var shouldShowDetailedRunLog: Bool {
        !detailedLogStages.isEmpty
    }

    private var activeStageProgress: Double? {
        guard let activeStage = autoCaptionMenuRunState.activeStage else { return nil }
        switch activeStage {
        case .vad:
            if case .loading(_, let progress) = loadState { return progress }
            return 0
        case .autoCaption:
            return whisperRecognitionMenuState.progressFraction
        case .cutAnalysis:
            return clipAnalysisProgress ?? 0
        case .speakerRecognition:
            return speakerDiarizationProgress ?? 0
        case .translation:
            return subtitleTranslationPresentation.overallProgress
        }
    }

    private var overallRunProgress: Double {
        autoCaptionMenuRunState.overallProgress(
            activeStageProgress: activeStageProgress
        )
    }

    private var combinedRunTimingRow: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let uptime = ProcessInfo.processInfo.systemUptime
            let elapsedValue = AutoCaptionMenuRunTimingPolicy.formattedElapsedTime(
                autoCaptionMenuRunState.timing.elapsedSeconds(at: uptime) ?? 0
            )
            let remainingValue = autoCaptionMenuRunState.timing
                .projectedRemainingSeconds(at: uptime)
                .map(AutoCaptionMenuRunTimingPolicy.formattedRemainingTime)
            let elapsedText = appUILocalization.text(
                AppUIStrings.autoCaptionElapsedTimeTemplate,
                replacements: ["{value1}": elapsedValue]
            )
            let remainingText = remainingValue.map { value in
                appUILocalization.text(
                    AppUIStrings.autoCaptionEstimatedTimeRemainingTemplate,
                    replacements: ["{value1}": value]
                )
            } ?? uiText(AppUIStrings.autoCaptionCalculatingEstimatedTimeTitle)
            let accessibilityText = appUILocalization.text(
                AppUIStrings.autoCaptionRunTimingAccessibilityTemplate,
                replacements: [
                    "{value1}": elapsedValue,
                    "{value2}": remainingValue
                        ?? uiText(AppUIStrings.autoCaptionCalculatingEstimatedTimeTitle)
                ]
            )

            HStack(spacing: 8) {
                Text(elapsedText)
                Spacer(minLength: 4)
                Text(remainingText)
            }
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .semibold,
                design: .monospaced
            ))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.68)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .padding(.vertical, 5)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
            .accessibilityIdentifier("text.auto_caption_menu.run_timing")
        }
    }

    private var detailedRunLog: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(uiText(AppUIStrings.autoCaptionDetailedProgressTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            ForEach(detailedLogStages, id: \.self) { stage in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(stageTitle(stage))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(detailedStageStatusText(stage))
                    }
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular,
                            design: .monospaced
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(
                    "text.auto_caption_menu.detail_log.\(stage.rawValue)"
                )
            }
        }
        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
        .padding(.vertical, TaptionDesignMetrics.tightSpacing)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.auto_caption_menu.detail_log")
    }

    private func detailedStageStatusText(_ stage: AutoCaptionMenuRunStage) -> String {
        if let failure = autoCaptionMenuRunState.failures.first(where: { $0.stage == stage }) {
            return failure.detail.map(uiText) ?? failureReasonTitle(failure.reason)
        }
        if autoCaptionMenuRunState.completedStages.contains(stage) {
            return uiText(AppUIStrings.autoCaptionRunCompletedReason)
        }
        guard isDetailedStageActive(stage) else {
            return uiText(AppUIStrings.autoCaptionRunWaitingReason)
        }
        switch stage {
        case .vad:
            return runningStatusText(progress: activeStageProgress)
        case .autoCaption:
            let detail = uiText(whisperRecognitionMenuState.detailText)
            let percent = Int((whisperRecognitionMenuState.progressFraction * 100).rounded())
            return "\(detail) · \(percent)%"
        case .cutAnalysis:
            if let clipAnalysisProgressDetail {
                return cutAnalysisProgressText(
                    clipAnalysisProgressDetail,
                    includesPrecision: true
                )
            }
            return runningStatusText(progress: clipAnalysisProgress)
        case .speakerRecognition:
            return runningStatusText(progress: speakerDiarizationProgress)
        case .translation:
            return runningStatusText(
                progress: subtitleTranslationPresentation.overallProgress
            )
        }
    }

    private func isDetailedStageActive(_ stage: AutoCaptionMenuRunStage) -> Bool {
        if autoCaptionMenuRunState.isRunning {
            return autoCaptionMenuRunState.activeStage == stage
        }
        switch stage {
        case .vad:
            return isLoading
        case .autoCaption:
            return whisperRecognitionMenuState.isRecognitionRunning
        case .cutAnalysis:
            return isAnalyzing
        case .speakerRecognition:
            return speakerDiarizationProgress != nil
        case .translation:
            return subtitleTranslationPresentation.isRunning
        }
    }

    private func runningStatusText(progress: Double?) -> String {
        let title = uiText(AppUIStrings.autoCaptionRunRunningReason)
        guard let progress else { return title }
        return "\(title) · \(Int((min(1, max(0, progress)) * 100).rounded()))%"
    }

    private func stageTitle(_ stage: AutoCaptionMenuRunStage) -> String {
        switch stage {
        case .vad:
            return voiceSegmentsTitle
        case .autoCaption:
            return uiText(key: "menu.stt", source: AppUIStrings.sttMenuTitle)
        case .cutAnalysis:
            return uiText(AppUIStrings.videoAnalysisCutTabTitle)
        case .speakerRecognition:
            return uiText(AppUIStrings.videoAnalysisSpeakerTabTitle)
        case .translation:
            return uiText(AppUIStrings.autoTranslationTitle)
        }
    }

    private func failureReasonTitle(_ reason: AutoCaptionMenuRunFailureReason) -> String {
        switch reason {
        case .unavailable:
            return uiText(AppUIStrings.autoCaptionRunUnavailableReason)
        case .externalPowerRequired:
            return uiText(AppUIStrings.cutAnalysisExternalPowerRequiredMessage)
        case .failed:
            return uiText(AppUIStrings.autoCaptionRunFailedReason)
        case .cancelled:
            return uiText(AppUIStrings.autoCaptionRunCancelledReason)
        }
    }

    private func combinedRunProgressRow(title: String, progress: Double) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .lineLimit(1)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(editorInterfaceSettings.palette.subtleControlFill)
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                        .frame(
                            width: max(0, min(1, progress)) * geometry.size.width
                        )
                }
            }
            .frame(height: 6)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
            Text("\(Int((progress * 100).rounded()))%")
                .font(.system(
                    size: TaptionTypographyMetrics.timecodeFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
        }
        .accessibilityIdentifier("progress.auto_caption_menu.run")
    }

    // MARK: - VAD tab

    private var vadTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            tabDescription(
                title: uiText(AppUIStrings.vadSectionTitle),
                detail: uiText(AppUIStrings.vadSectionDetail),
                isOn: settings.waveformVADEnabled,
                accessibilityID: "text.auto_caption_menu.description.vad",
                toggleAccessibilityID: "toggle.auto_caption_menu.vad"
            ) {
                onSetVADEnabled(!settings.waveformVADEnabled)
            }
            Group {
                presetRow
                vadFooter
            }
            .disabled(!settings.waveformVADEnabled)
            .taptionDisabledAppearance(!settings.waveformVADEnabled)
            audioEnhancementTab
        }
    }

    private var audioEnhancementTab: some View {
        AudioEnhancementView(
            coordinator: audioEnhancementCoordinator,
            hasLoadedMedia: hasLoadedMedia,
            onSetApplyFilter: onSetAudioEnhancementApplyFilter,
            onCancel: onCancelAudioEnhancement,
            progress: audioEnhancementProgress
        )
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.settingsWaveformVADPresetTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.settingsWaveformVADPresetDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 8)
            stepButton(
                title: "-",
                accessibilityID: "button.waveform_vad_run.preset.decrease",
                isEnabled: draftPresetLevel > WaveformVADSensitivitySettings.minimumPresetLevel
            ) {
                draftPresetLevel -= 1
            }
            Text("\(draftPresetLevel)")
                .accessibilityIdentifier("value.waveform_vad_run.preset")
                .font(.system(
                    size: TaptionTypographyMetrics.timecodeFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(minWidth: 40, minHeight: 30)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
            stepButton(
                title: "+",
                accessibilityID: "button.waveform_vad_run.preset.increase",
                isEnabled: draftPresetLevel < WaveformVADSensitivitySettings.maximumPresetLevel
            ) {
                draftPresetLevel += 1
            }
        }
        .padding(TaptionDesignMetrics.snugSpacing)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
    }

    /// This tab keeps only its own VAD 시작. 적용 moved to the pinned bar's
    /// bottom-left, because one press now commits every tab's settings.
    private var vadFooter: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            footerButton(
                title: uiText(AppUIStrings.vadStartButtonTitle),
                accessibilityID: "button.waveform_vad_run.start",
                isProminent: true,
                isEnabled: canStartVAD
            ) {
                guard canStartVAD else { return }
                onStart(appliedSettings)
            }
        }
    }

    // MARK: - Cut analysis tab

    private var cutTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
            tabDescription(
                title: uiText(AppUIStrings.cutAnalysisSectionTitle),
                detail: uiText(AppUIStrings.cutAnalysisSectionDetail),
                isOn: settings.clipAnalysisEnabled,
                accessibilityID: "text.auto_caption_menu.description.cut",
                toggleAccessibilityID: "toggle.auto_caption_menu.cut_analysis"
            ) {
                onSetCutAnalysisEnabled(!settings.clipAnalysisEnabled)
            }
            Group {
                precisionRow
                subtitleAutoSnapRow
                cutFooter
            }
            .disabled(!settings.clipAnalysisEnabled)
            .taptionDisabledAppearance(!settings.clipAnalysisEnabled)
            }
            .padding(TaptionPopupMetrics.actionSpacing)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.cardCornerRadius))

            VStack(alignment: .leading, spacing: 12) {
            tabDescription(
                title: uiText(AppUIStrings.silenceCutSplitTitle),
                detail: uiText(AppUIStrings.silenceCutSplitDetail),
                isOn: silenceCutSplitEnabled,
                accessibilityID: "text.auto_caption_menu.description.silence_cut_split",
                toggleAccessibilityID: "toggle.auto_caption_menu.silence_cut_split"
            ) {
                onChangeSilenceCutSplit(!silenceCutSplitEnabled)
            }
            .disabled(isAnalyzing)
            // The delete button sits directly under 무음 컷 분할 because it acts
            // on the same cuts: the switch above decides whether silence is
            // edited at all, and this press does it now instead of waiting for
            // the next Auto Caption run. It is not disabled by that switch —
            // pressing it turns the switch on.
            VStack(alignment: .leading, spacing: 6) {
                footerButton(
                    title: uiText(
                        silenceCutDeleteInProgress
                            ? AppUIStrings.silenceCutDeleteRunningTitle
                            : AppUIStrings.silenceCutDeleteStartButtonTitle
                    ),
                    systemImage: "scissors",
                    accessibilityID: "button.waveform_vad_run.silence_cut_delete",
                    isProminent: false,
                    isEnabled: canStartSilenceCutDelete
                ) {
                    guard canStartSilenceCutDelete else { return }
                    onStartSilenceCutDelete()
                }
                Text(uiText(AppUIStrings.silenceCutDeleteDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(isAnalyzing)
            tabDescription(
                title: uiText(AppUIStrings.silenceCutAutoDeleteTitle),
                detail: uiText(AppUIStrings.silenceCutAutoDeleteDetail),
                isOn: silenceCutAutoDeleteEnabled,
                accessibilityID: "text.auto_caption_menu.description.silence_cut_delete",
                toggleAccessibilityID: "toggle.auto_caption_menu.silence_cut_delete"
            ) {
                onChangeSilenceCutAutoDelete(!silenceCutAutoDeleteEnabled)
            }
            .disabled(isAnalyzing)
            SilenceCutTimingControl(
                title: uiText(AppUIStrings.silenceCutMinimumTitle),
                detail: uiText(AppUIStrings.silenceCutMinimumDetail),
                value: silenceCutMinimumSeconds,
                range: 0.1...3.0,
                accessibilityID: "slider.auto_caption_menu.silence_minimum",
                normalize: SilenceCutFramePolicy.normalizedMinimumSilenceSeconds,
                onCommit: onChangeSilenceCutMinimumSeconds
            )
            .disabled(isAnyNonAudioRunActive)
            SilenceCutTimingControl(
                title: uiText(AppUIStrings.silenceCutSpeechMarginTitle),
                detail: uiText(AppUIStrings.silenceCutSpeechMarginDetail),
                value: silenceCutSpeechGuardSeconds,
                range: 0.1...1.0,
                accessibilityID: "slider.auto_caption_menu.speech_margin",
                normalize: SilenceCutFramePolicy.normalizedSpeechGuardSeconds,
                onCommit: onChangeSilenceCutSpeechGuardSeconds
            )
            .disabled(isAnyNonAudioRunActive)
            }
            .padding(TaptionPopupMetrics.actionSpacing)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.cardCornerRadius))
        }
    }

    private var precisionRow: some View {
        let displayStep = ClipAnalysisSettingsStore.displayStep(forRawPrecision: precisionStep)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(uiText(AppUIStrings.cutAnalysisPrecisionTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.panelTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(uiText(AppUIStrings.cutAnalysisPrecisionDetail))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                Spacer(minLength: 8)
                stepButton(
                    title: "-",
                    accessibilityID: "button.clip_analysis.precision.decrease",
                    isEnabled: ClipAnalysisSettingsStore.nextPrecisionStep(from: displayStep, increasing: false) != nil && !isAnalyzing
                ) {
                    if let next = ClipAnalysisSettingsStore.nextPrecisionStep(from: displayStep, increasing: false) {
                        onChangePrecision(ClipAnalysisSettingsStore.rawPrecision(forDisplayStep: next))
                    }
                }
                Text("\(displayStep > 0 ? "+" : "")\(displayStep)")
                    .accessibilityIdentifier("label.clip_analysis.precision.value")
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 44, minHeight: 30)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                    )
                stepButton(
                    title: "+",
                    accessibilityID: "button.clip_analysis.precision.increase",
                    isEnabled: ClipAnalysisSettingsStore.nextPrecisionStep(from: displayStep, increasing: true) != nil && !isAnalyzing
                ) {
                    if let next = ClipAnalysisSettingsStore.nextPrecisionStep(from: displayStep, increasing: true) {
                        onChangePrecision(ClipAnalysisSettingsStore.rawPrecision(forDisplayStep: next))
                    }
                }
            }
            if let clipAnalysisProgressDetail {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(cutAnalysisProgressText(clipAnalysisProgressDetail, includesPrecision: false))
                }
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("text.clip_analysis.estimated_remaining")
            }
        }
        .padding(TaptionDesignMetrics.snugSpacing)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
    }

    private func cutAnalysisProgressText(
        _ detail: VideoClipAnalysisProgressDetail,
        includesPrecision: Bool
    ) -> String {
        var components: [String] = []
        if includesPrecision {
            let displayStep = ClipAnalysisSettingsStore.displayStep(
                forRawPrecision: detail.precisionStep
            )
            let value = "\(displayStep > 0 ? "+" : "")\(displayStep)"
            components.append("\(uiText(AppUIStrings.cutAnalysisPrecisionTitle)) \(value)")
        }
        components.append(cutAnalysisStageTitle(detail.stage))
        if detail.stage == .decoding, detail.totalUnits > 0 {
            components.append(appUILocalization.text(
                AppUIStrings.cutAnalysisFrameProgressTemplate,
                replacements: [
                    "{value1}": "\(min(detail.completedUnits, detail.totalUnits))",
                    "{value2}": "\(detail.totalUnits)"
                ]
            ))
        }
        let elapsed = Int(detail.currentElapsedSeconds())
        components.append(appUILocalization.text(
            AppUIStrings.autoCaptionElapsedTimeTemplate,
            replacements: ["{value1}": String(format: "%02d:%02d", elapsed / 60, elapsed % 60)]
        ))
        return components.joined(separator: " · ")
    }

    private func cutAnalysisStageTitle(_ stage: VideoClipAnalysisDisplayStage) -> String {
        switch stage {
        case .preparing:
            return uiText(AppUIStrings.cutAnalysisPreparingStageTitle)
        case .decoding:
            return uiText(AppUIStrings.cutAnalysisDecodingStageTitle)
        case .analyzing:
            return uiText(AppUIStrings.cutAnalysisAnalyzingStageTitle)
        case .refining:
            return uiText(AppUIStrings.cutAnalysisRefiningStageTitle)
        case .recovering:
            return uiText(AppUIStrings.cutAnalysisRecoveryStageTitle)
        case .complete:
            return uiText(AppUIStrings.autoCaptionRunCompletedReason)
        }
    }

    private func cutAnalysisRemainingTimeText(
        _ detail: VideoClipAnalysisProgressDetail
    ) -> String {
        guard let lower = detail.estimatedRemainingLowerSeconds,
              let upper = detail.estimatedRemainingUpperSeconds else {
            return uiText(AppUIStrings.cutAnalysisEstimatingRemainingTitle)
        }
        if upper < 90 {
            return appUILocalization.text(
                AppUIStrings.cutAnalysisRemainingSecondsTemplate,
                replacements: [
                    "{value1}": "\(max(1, Int(lower.rounded(.down))))",
                    "{value2}": "\(max(1, Int(upper.rounded(.up))))"
                ]
            )
        }
        return appUILocalization.text(
            AppUIStrings.cutAnalysisRemainingMinutesTemplate,
            replacements: [
                "{value1}": "\(max(1, Int((lower / 60).rounded(.down))))",
                "{value2}": "\(max(1, Int((upper / 60).rounded(.up))))"
            ]
        )
    }

    private var subtitleAutoSnapRow: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.cutAnalysisSubtitleAutoSnapTitle),
            detail: subtitleAutoSnapEnabled
                ? uiText(AppUIStrings.cutAnalysisSubtitleAutoSnapOnDetail)
                : uiText(AppUIStrings.cutAnalysisSubtitleAutoSnapOffDetail),
            isOn: subtitleAutoSnapEnabled,
            accessibilityID: "toggle.clip_analysis.subtitle_auto_snap"
        ) {
            onChangeSubtitleAutoSnap(!subtitleAutoSnapEnabled)
        }
    }

    private var cutFooter: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            footerButton(
                title: isAnalyzing ? uiText(AppUIStrings.cutAnalysisAnalyzingTitle) : uiText(AppUIStrings.cutAnalysisStartButtonTitle),
                accessibilityID: "button.waveform_vad_run.clip_analysis",
                isProminent: true,
                isEnabled: !isBatchCaptionQueueMode && !isDocumentEditingBlocked
                    && settings.clipAnalysisEnabled && !isLoading && !isAnalyzing
            ) {
                guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked,
                      settings.clipAnalysisEnabled, !isLoading, !isAnalyzing else { return }
                onStartClipAnalysis()
            }
        }
    }

    // MARK: - Speaker recognition tab

    private var speakerTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            tabDescription(
                title: uiText(AppUIStrings.speakerRecognitionSectionTitle),
                detail: uiText(AppUIStrings.speakerRecognitionSectionDetail),
                isOn: isSpeakerRecognitionEnabled,
                accessibilityID: "text.auto_caption_menu.description.speaker",
                toggleAccessibilityID: "toggle.auto_caption_menu.speaker_recognition"
            ) {
                onSetSpeakerRecognitionEnabled(!isSpeakerRecognitionEnabled)
            }

            Group {
                speakerLimitSettingRow
                speakerLearningSettingRow
                speakerEngineSection

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.speakerRecognitionPrivacyDetail))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if !canStartSpeakerRecognition {
                        Text(uiText(AppUIStrings.speakerRecognitionNeedsSubtitlesDetail))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    footerButton(
                        title: speakerDiarizationProgress == nil
                            ? uiText(AppUIStrings.speakerRecognitionStartButtonTitle)
                            : uiText(AppUIStrings.speakerRecognitionAnalyzingTitle),
                        accessibilityID: "button.video_analysis.speaker_recognition",
                        isProminent: true,
                        isEnabled: canRunSpeakerRecognition
                    ) {
                        guard canRunSpeakerRecognition else { return }
                        onStartSpeakerRecognition()
                    }
                }
            }
            .disabled(!isSpeakerRecognitionEnabled)
            .taptionDisabledAppearance(!isSpeakerRecognitionEnabled)

        }
    }

    private var speakerLimitSettingRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.speakerRecognitionLimitTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.speakerRecognitionLimitDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 8)
            stepButton(
                title: "-",
                accessibilityID: "button.speaker_recognition.limit.decrease",
                isEnabled: settings.speakerRecognitionMaximumSpeakerCount
                    > EditorInterfaceSettings.minimumSpeakerRecognitionMaximumSpeakerCount
                    && speakerDiarizationProgress == nil
            ) {
                onSetSpeakerRecognitionMaximumSpeakerCount(
                    settings.speakerRecognitionMaximumSpeakerCount - 1
                )
            }
            Text("\(settings.speakerRecognitionMaximumSpeakerCount)")
                .font(.system(
                    size: TaptionTypographyMetrics.timecodeFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(minWidth: 44, minHeight: 30)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .accessibilityLabel(uiText(AppUIStrings.speakerRecognitionLimitTitle))
                .accessibilityValue("\(settings.speakerRecognitionMaximumSpeakerCount)")
                .accessibilityIdentifier("value.speaker_recognition.limit")
            stepButton(
                title: "+",
                accessibilityID: "button.speaker_recognition.limit.increase",
                isEnabled: settings.speakerRecognitionMaximumSpeakerCount
                    < EditorInterfaceSettings.maximumSpeakerRecognitionMaximumSpeakerCount
                    && speakerDiarizationProgress == nil
            ) {
                onSetSpeakerRecognitionMaximumSpeakerCount(
                    settings.speakerRecognitionMaximumSpeakerCount + 1
                )
            }
        }
        .padding(TaptionDesignMetrics.snugSpacing)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
    }

    /// STT-style engine picker. Rows come from
    /// `SpeakerDiarizationEngineCatalog.selectableDescriptors`, so an engine
    /// whose artifacts are not digest-pinned can never appear here at all.
    private var speakerEngineSection: some View {
        VStack(spacing: 6) {
            ForEach(SpeakerDiarizationEngineCatalog.selectableDescriptors, id: \.id) { descriptor in
                let state = speakerEngineInstallStates[descriptor.id] ?? .missing
                let isDownloading = downloadingSpeakerEngineID == descriptor.id
                let isInstalled = !descriptor.requiresModelDownload || state == .installed
                STTManagedModelRow(
                    title: descriptor.displayName,
                    subtitle: speakerEngineDetailText(descriptor, state: state),
                    isSelected: selectedSpeakerEngine == descriptor.id,
                    trailingText: isInstalled
                        ? AppUIStrings.speakerEngineReadyDetail
                        : nil,
                    isInstalled: isInstalled,
                    isDownloading: isDownloading,
                    canDownload: descriptor.requiresModelDownload,
                    canDelete: descriptor.requiresModelDownload,
                    isSelectionEnabled: true,
                    accessibilityID: "row.video_analysis.speaker_engine.\(descriptor.id.rawValue)",
                    isBusy: speakerDiarizationProgress != nil
                        || speakerEngineDownloadTask != nil,
                    hasUpdate: false,
                    onSelect: {
                        selectedSpeakerEngine = descriptor.id
                        onSetSpeakerDiarizationEngine(descriptor.id)
                        refreshSpeakerEngineInstallStates()
                    },
                    onDownload: { startSpeakerEngineDownload(descriptor.id) },
                    onUpdate: { startSpeakerEngineDownload(descriptor.id) },
                    onCancel: cancelSpeakerEngineDownload,
                    onDelete: {
                        SpeakerDiarizationEngineModelInstaller.delete(descriptor.id)
                        refreshSpeakerEngineInstallStates()
                    },
                    downloadProgress: isDownloading ? speakerEngineDownloadProgress : nil
                )
            }
            if let speakerEngineErrorText {
                Text(speakerEngineErrorText)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { refreshSpeakerEngineInstallStates() }
    }

    private func speakerEngineDetailText(
        _ descriptor: SpeakerDiarizationEngineDescriptor,
        state: WhisperRecognitionModelInstallState
    ) -> String {
        guard descriptor.requiresModelDownload else {
            return uiText(AppUIStrings.speakerEngineBuiltInDetail)
        }
        let megabytes = max(1, descriptor.expectedByteCount / (1024 * 1024))
        switch state {
        case .installed:
            return uiText(AppUIStrings.speakerEngineReadyDetail)
        default:
            return uiText(AppUIStrings.speakerEngineDownloadDetail)
                .replacingOccurrences(of: "{size}", with: "\(megabytes)")
        }
    }

    private func startSpeakerEngineDownload(_ id: SpeakerDiarizationEngineID) {
        guard speakerEngineDownloadTask == nil else { return }
        speakerEngineErrorText = nil
        downloadingSpeakerEngineID = id
        speakerEngineDownloadProgress = 0
        speakerEngineDownloadTask = Task { @MainActor in
            do {
                _ = try await SpeakerDiarizationEngineModelInstaller.download(id) { fraction in
                    Task { @MainActor in
                        guard downloadingSpeakerEngineID == id else { return }
                        speakerEngineDownloadProgress = fraction
                    }
                }
                guard !Task.isCancelled else { return }
                speakerEngineDownloadProgress = nil
                downloadingSpeakerEngineID = nil
                speakerEngineDownloadTask = nil
                refreshSpeakerEngineInstallStates()
            } catch {
                speakerEngineDownloadProgress = nil
                downloadingSpeakerEngineID = nil
                speakerEngineDownloadTask = nil
                if !Task.isCancelled {
                    speakerEngineErrorText = error.localizedDescription
                }
                refreshSpeakerEngineInstallStates()
            }
        }
    }

    private func cancelSpeakerEngineDownload() {
        speakerEngineDownloadTask?.cancel()
        speakerEngineDownloadTask = nil
        downloadingSpeakerEngineID = nil
        speakerEngineDownloadProgress = nil
        refreshSpeakerEngineInstallStates()
    }

    /// A remembered voice is only ever produced by a recognition run, so the
    /// learning switch stays disabled while 화자 인식 is off.
    private var speakerLearningSettingRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.settingsSpeakerLearningTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.settingsSpeakerLearningDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 8)
            Button {
                onSetSpeakerLearningEnabled(!isSpeakerLearningEnabled)
            } label: {
                TaptionStandardToggleSwitch(isOn: isSpeakerLearningEnabled)
            }
            .buttonStyle(.plain)
            .disabled(!isSpeakerRecognitionEnabled)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(uiText(AppUIStrings.settingsSpeakerLearningTitle))
            .accessibilityHint(uiText(AppUIStrings.settingsSpeakerLearningDetail))
            .accessibilityValue(isSpeakerLearningEnabled ? "on" : "off")
            .accessibilityIdentifier("toggle.settings.speaker_learning_enabled")
        }
        .padding(TaptionDesignMetrics.snugSpacing)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
    }

    // MARK: - Translation tab

    private var translationTab: some View {
        SubtitleTranslationTabView(
            state: subtitleTranslationState,
            presentation: subtitleTranslationPresentation,
            languageCandidates: subtitleTranslationLanguageCandidates,
            searchText: subtitleTranslationSearchText,
            sourceLanguageTag: subtitleTranslationSourceLanguageTag,
            hasSourceSubtitles: hasSourceSubtitlesForTranslation,
            onSetEnabled: onSetTranslationEnabled,
            onSetOutputStyle: onSetTranslationOutputStyle,
            onUpdateSearch: onUpdateTranslationSearch,
            onRefreshLanguages: onRefreshTranslationLanguages,
            onAddTarget: onAddTranslationTarget,
            onRemoveTarget: onRemoveTranslationTarget,
            onSelectTrack: onSelectTranslationTrack,
            onStart: {
                guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                onStartTranslation()
            },
            onCancel: onCancelTranslation,
            onExport: onExportTranslationSRT,
            providerPresentation: subtitleTranslationProviderPresentation,
            onSelectProvider: onSelectTranslationProvider,
            onSelectLocalModel: onSelectTranslationLocalModel,
            onInstallLocalModel: onInstallTranslationLocalModel,
            onCancelLocalModelDownload: onCancelTranslationLocalModelDownload,
            onDeleteLocalModel: onDeleteTranslationLocalModel,
            onPrepareExternalAIRequest: onPrepareExternalAIRequest,
            onCopyExternalAIRequest: onCopyExternalAIRequest,
            onImportExternalAIResult: onImportExternalAIResult,
            onApplyExternalAIProposal: onApplyExternalAIProposal,
            onClearExternalAIExchange: onClearExternalAIExchange
        )
    }

    // MARK: - Shared controls

    /// Owner 2026-08-05 ("각 탭별로 설명을 추가 … 컷분석 스타일에 설명으로
    /// 변경"): every tab introduces itself with the same plain title + detail
    /// the 컷 분석 tab already used. No card, no border — a description is not
    /// a control, and boxing it made the 화자 인식 tab read as two panels.
    private func tabDescription(
        title: String,
        detail: String,
        isOn: Bool,
        accessibilityID: String,
        toggleAccessibilityID: String,
        onToggle: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(detail)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(accessibilityID)
            Spacer(minLength: 8)
            AutoCaptionFeatureToggle(
                title: title,
                isOn: isOn,
                isEnabled: !isAnyRunActive,
                accessibilityID: toggleAccessibilityID,
                action: onToggle
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func settingToggleRow(
        title: String,
        detail: String?,
        isOn: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                if let detail {
                    Text(detail)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 8)
            Button(action: action) {
                TaptionStandardToggleSwitch(isOn: isOn)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(isOn ? "on" : "off")
            .accessibilityIdentifier(accessibilityID)
        }
        .padding(TaptionDesignMetrics.snugSpacing)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
    }

    private func stepButton(
        title: String,
        accessibilityID: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                // Owner (build 38) button audit: 32x30 was the smallest control
                // in any popup. The family's visible box is 36pt and the finger
                // target below lifts it to 44.
                .frame(
                    width: TaptionButtonFamily.compactStep.metrics.visibleHeight,
                    height: TaptionButtonFamily.compactStep.metrics.visibleHeight
                )
                .background(
                    isEnabled
                        ? editorInterfaceSettings.palette.subtleControlFill
                        : editorInterfaceSettings.palette.subtleControlFill.opacity(0.65)
                )
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                    .stroke(
                        editorInterfaceSettings.palette.border.opacity(
                            isEnabled ? 1 : 0.6
                        ),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
        .taptionButtonFamilyHitTarget(.compactStep)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    private func footerButton(
        title: String,
        systemImage: String? = nil,
        accessibilityID: String,
        isProminent: Bool,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        PrimaryEditorFooterActionButton(
            title: title,
            systemImage: systemImage,
            isProminent: isProminent,
            isEnabled: isEnabled,
            action: action
        )
        .accessibilityIdentifier(accessibilityID)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private func uiText(key: String, source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }
}
