import PhotosUI
import SwiftUI
import Translation
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var model: ContentViewModel
    @StateObject private var adConsentManager = AdMobConsentManager.shared
    @State private var isHelpPresented = false
    @State private var didForceHelpPresentation = false
    @State private var appUILocalization = AppUILocalization.english
    @State private var pendingAppUITranslationLanguage: HelpLanguage?
    @State private var appUITranslationConfiguration: TranslationSession.Configuration?
    @State private var isPhotoVideoPickerPresented = false
    @State private var selectedPhotoVideoItem: PhotosPickerItem?
    @State private var isLumaExportActionSheetPresented = false
    @Environment(\.scenePhase) private var scenePhase

    init(previewMode: Bool = false) {
        _model = StateObject(wrappedValue: ContentViewModel(previewMode: previewMode))
    }

    private var forceHelpScreen: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_HELP_SCREEN"] == "1"
    }

    private var currentAppLanguage: HelpLanguage {
        HelpLanguage.resolved(
            forVoiceInputLocaleIdentifier: model.editorInterfaceSettings.voiceInputLocaleIdentifier
        )
    }

    private var usesCompactPhoneHome: Bool {
        model.isHomeScreen && UIDevice.current.userInterfaceIdiom == .phone
    }

    @ViewBuilder
    private var mainViewContent: some View {
        if usesCompactPhoneHome {
            CompactPhoneHomeView(
                recentProjects: model.recentProjects,
                onOpenFiles: { model.presentFilePicker() },
                onOpenVideo: {
                    Task { @MainActor in
                        guard await model.preparePhotoLibraryVideoImport() else { return }
                        isPhotoVideoPickerPresented = true
                    }
                },
                onHelp: { presentHelp() },
                onOpenProject: { entry in
                    model.openRecentProject(entry)
                }
            )
        } else {
            editorCanvasView
        }
    }

    @ViewBuilder
    private var launchOverlay: some View {
        if model.isLaunchInterstitialBlocking {
            Color.black
                .ignoresSafeArea()
                .overlay(
                    ProgressView()
                        .tint(.white)
                        .progressViewStyle(.circular)
                )
        }
    }

    @ViewBuilder
    private var helpScreenCover: some View {
        HelpScreenView(
            language: currentAppLanguage,
            isPremiumActive: model.monetizationState.removesAds,
            isBetaMode: model.surfaceMode == .beta
        ) {
            isHelpPresented = false
        }
    }

    private var companionAccessSheet: some View {
        CompanionFolderAccessPickerView(
            initialDirectoryURL: model.companionAccessInitialDirectoryURL,
            onCompletion: model.handleCompanionFolderImportResult
        )
    }

    @ViewBuilder
    private var subtitleVideoExportPickerSheet: some View {
        if let exportURL = model.subtitleVideoExportPreparedURL {
            SubtitleVideoExportPickerView(
                exportURL: exportURL,
                onCompletion: model.handleSubtitleVideoExportPickerCompletion
            )
        }
    }

    @ViewBuilder
    private var fcpxmlExportPickerSheet: some View {
        if let exportURL = model.fcpxmlExportPreparedURL {
            FCPXMLExportPickerView(
                exportURLs: model.fcpxmlExportPreparedExportURLs.isEmpty
                    ? [exportURL]
                    : model.fcpxmlExportPreparedExportURLs,
                onCompletion: model.handleFCPXMLExportPickerCompletion
            )
        }
    }

    @ViewBuilder
    private var lumaExportPickerSheet: some View {
        if let exportURL = model.lumaPreparedPrimaryURL {
            LumaProjectExportPickerView(
                exportURLs: model.lumaPreparedExportURLs.isEmpty
                    ? [exportURL]
                    : model.lumaPreparedExportURLs,
                onCompletion: model.handleLumaExportPickerCompletion
            )
        }
    }



    private var lumaPromptTitle: String {
        guard let prompt = model.lumaTrackPrompt else {
            return appUILocalization.text(AppUIStrings.lumaProjectChooseOverlayPromptTitle)
        }
        if prompt.options.count == 1 {
            return prompt.options[0].createsNewTrack
                ? appUILocalization.text(AppUIStrings.lumaProjectCreateRowPromptTitle)
                : appUILocalization.text(AppUIStrings.lumaProjectConfirmRowPromptTitle)
        }
        return appUILocalization.text(AppUIStrings.lumaProjectChooseOverlayPromptTitle)
    }

    private func lumaPromptMessage(for prompt: LumaProjectTrackPromptState) -> String {
        let lead: String
        if prompt.options.count == 1 {
            lead = prompt.options[0].createsNewTrack
                ? appUILocalization.text(AppUIStrings.lumaProjectCreateRowPromptMessage)
                : appUILocalization.text(AppUIStrings.lumaProjectConfirmRowPromptMessage)
        } else {
            lead = appUILocalization.text(AppUIStrings.lumaProjectChooseOverlayPromptMessage)
        }
        return "\(prompt.projectTitle)\n\n\(lead)"
    }

    private func handlePhotoVideoSelection(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task { @MainActor in
            await model.handlePhotoLibraryVideoSelection(localIdentifier: item.itemIdentifier)
            selectedPhotoVideoItem = nil
        }
    }

    private func handleOnAppear() {
        model.onAppear()
        applyAppUILanguage(currentAppLanguage)
        adConsentManager.refreshConsentStatusIfNeeded()
        presentForcedHelpIfNeeded()
    }

    var body: some View {
        NavigationStack {
            mainViewContent
                .environment(\.appUILocalization, appUILocalization)
                .toolbar(.hidden, for: .navigationBar)
                .background(Color.black)
                .overlay { launchOverlay }
                .translationTask(appUITranslationConfiguration) { session in
                    await translateAppUI(with: session)
                }
                .fullScreenCover(isPresented: $isHelpPresented) {
                    helpScreenCover
                }
                .fileExporter(
                    isPresented: $model.isSRTExportPresented,
                    document: model.srtExportDocument,
                    contentType: UTType(filenameExtension: "srt") ?? .plainText,
                    defaultFilename: model.srtExportFilename
                ) { result in
                    model.handleSRTExportCompletion(result)
                }
                .fileImporter(
                    isPresented: model.previewMode ? .constant(false) : $model.isImportPickerPresented,
                    allowedContentTypes: model.importPickerAllowedContentTypes,
                    allowsMultipleSelection: model.importPickerAllowsMultipleSelection,
                    onCompletion: model.handleImportPickerResult
                )
                .background {
                    Color.clear.sheet(
                        isPresented: model.previewMode ? .constant(false) : $model.isCompanionAccessPickerPresented
                    ) {
                        companionAccessSheet
                    }
                }
                .background {
                    Color.clear.sheet(
                        isPresented: model.previewMode ? .constant(false) : $model.isSubtitleVideoExportPickerPresented
                    ) {
                        subtitleVideoExportPickerSheet
                    }
                }
                .background {
                    Color.clear.sheet(
                        isPresented: model.previewMode ? .constant(false) : $model.isFCPXMLExportPickerPresented
                    ) {
                        fcpxmlExportPickerSheet
                    }
                }
                .background {
                    Color.clear.sheet(
                        isPresented: model.previewMode ? .constant(false) : $model.isLumaExportPickerPresented
                    ) {
                        lumaExportPickerSheet
                    }
                }
                .confirmationDialog(
                    lumaPromptTitle,
                    isPresented: Binding(
                        get: { model.lumaTrackPrompt != nil },
                        set: { isPresented in
                            if !isPresented {
                                model.cancelLumaTrackPrompt()
                            }
                        }
                    ),
                    titleVisibility: .visible,
                    presenting: model.lumaTrackPrompt
                ) { prompt in
                    ForEach(prompt.options) { option in
                        Button(option.title) {
                            model.confirmLumaTrackPrompt(optionID: option.id)
                        }
                    }
                    Button(appUILocalization.text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                        model.cancelLumaTrackPrompt()
                    }
                } message: { prompt in
                    Text(lumaPromptMessage(for: prompt))
                }
                .alert(
                    appUILocalization.text(AppUIStrings.lumaExportConfirmTitle),
                    isPresented: $isLumaExportActionSheetPresented
                ) {
                    Button(appUILocalization.text(AppUIStrings.lumaExportConfirmButton)) {
                        model.requestLumaExport(action: .newProject)
                    }
                    Button(appUILocalization.text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {}
                } message: {
                    Text(appUILocalization.text(AppUIStrings.lumaExportConfirmMessage))
                }
                .photosPicker(
                    isPresented: model.previewMode ? .constant(false) : $isPhotoVideoPickerPresented,
                    selection: $selectedPhotoVideoItem,
                    matching: .videos,
                    photoLibrary: .shared()
                )
                .onChange(of: selectedPhotoVideoItem) { _, item in
                    handlePhotoVideoSelection(item)
                }
                .onAppear {
                    handleOnAppear()
                }
                .onChange(of: model.editorInterfaceSettings.voiceInputLocaleIdentifier) { _, _ in
                    applyAppUILanguage(currentAppLanguage)
                }
                .onChange(of: scenePhase) { _, nextPhase in
                    guard nextPhase == .background else { return }
                    model.prepareForBackgroundEnergySaving()
                }
                .onDisappear {
                    model.tearDownPlaybackObservers()
                }
        }
    }

    private func applyAppUILanguage(_ language: HelpLanguage) {
        guard language.needsTranslation else {
            pendingAppUITranslationLanguage = nil
            appUITranslationConfiguration = nil
            appUILocalization = .english
            return
        }

        let seed = AppUIBundledTranslationSource.seed(for: language)
        let seedValues = seed.valuesBySource

        if let cached = AppUITranslationCache.cachedLocalization(for: language) {
            pendingAppUITranslationLanguage = nil
            appUITranslationConfiguration = nil
            let valuesBySource = cached.valuesBySource.merging(seedValues) { _, seed in seed }
            appUILocalization = AppUILocalization(
                language: language,
                valuesBySource: valuesBySource,
                valuesByKey: seed.valuesByKey
            )
            return
        }

        pendingAppUITranslationLanguage = language
        appUILocalization = AppUILocalization(
            language: language,
            valuesBySource: seedValues,
            valuesByKey: seed.valuesByKey
        )
        appUITranslationConfiguration = TranslationSession.Configuration(
            source: HelpLanguage.english.localeLanguage,
            target: language.localeLanguage
        )
    }

    private func translateAppUI(with session: TranslationSession) async {
        guard let language = pendingAppUITranslationLanguage else { return }
        let seed = AppUIBundledTranslationSource.seed(for: language)
        let seedValues = seed.valuesBySource
        let entries = AppUITranslationCatalog.entries.filter { seedValues[$0.source] == nil }
        var translatedValues = seedValues

        do {
            guard !entries.isEmpty else {
                AppUITranslationCache.store(valuesBySource: translatedValues, for: language)
                if currentAppLanguage == language {
                    appUILocalization = AppUILocalization(
                        language: language,
                        valuesBySource: translatedValues,
                        valuesByKey: seed.valuesByKey
                    )
                }
                if pendingAppUITranslationLanguage == language {
                    pendingAppUITranslationLanguage = nil
                }
                return
            }

            let requests = entries.map {
                TranslationSession.Request(
                    sourceText: $0.source,
                    clientIdentifier: $0.id
                )
            }
            let responses = try await session.translations(from: requests)
            let entriesByID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
            for response in responses {
                guard let identifier = response.clientIdentifier,
                      let entry = entriesByID[identifier] else {
                    continue
                }
                translatedValues[entry.source] = response.targetText
            }

            AppUITranslationCache.store(valuesBySource: translatedValues, for: language)
            if currentAppLanguage == language {
                appUILocalization = AppUILocalization(
                    language: language,
                    valuesBySource: translatedValues,
                    valuesByKey: seed.valuesByKey
                )
            }
        } catch {
            if currentAppLanguage == language {
                appUILocalization = AppUILocalization(
                    language: language,
                    valuesBySource: [:],
                    valuesByKey: seed.valuesByKey
                )
            }
        }

        if pendingAppUITranslationLanguage == language {
            pendingAppUITranslationLanguage = nil
        }
    }

    private func presentHelp() {
        model.openHelp()
        isHelpPresented = true
    }

    private func presentForcedHelpIfNeeded() {
        guard forceHelpScreen, !didForceHelpPresentation else { return }
        didForceHelpPresentation = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            presentHelp()
        }
    }

    @ViewBuilder
    private var editorCanvasView: some View {
        EditorCanvasView(
            statusMessage: model.statusMessage,
            editorSubtitles: model.editorSubtitles,
            editorPanelSubtitles: model.editorPanelSubtitles,
            timelineSubtitles: model.timelineSubtitles,
            activeSubtitleID: model.activeSubtitleID,
            selectedSubtitleID: model.selectedSubtitleID,
            subtitleEditHistoryFocusTarget: model.subtitleEditHistoryFocusTarget,
            overlappingSubtitleIDs: model.overlappingSubtitleIDs,
            unsavedSubtitleChanges: model.unsavedSubtitleChanges,
            timelineTotalFrames: model.timelineTotalFrames,
            timelineDuration: model.timelineDurationFrameTime,
            isHomeScreen: model.isHomeScreen,
            recentProjects: model.recentProjects,
            homeBannerAdPresentation: model.homeBannerAdPresentation,
            srtExportAdGatePresentation: model.srtExportAdGatePresentation,
            subtitleVideoExportAdGatePresentation: model.subtitleVideoExportAdGatePresentation,
            subtitleAutosaveRecoveryPrompt: model.subtitleAutosaveRecoveryPrompt,
            subtitleImportRepairPrompt: model.subtitleImportRepairPrompt,
            subtitleSpeakerSavePrompt: model.subtitleSpeakerSavePrompt,
            voiceInputSpeechSessionState: model.voiceInputSpeechSessionState,
            voiceInputLiveVADSessionState: model.voiceInputLiveVADSessionState,
            voiceScriptState: model.voiceScriptState,
            onSelectSubtitle: { segmentID in
                model.selectSubtitle(segmentID)
            },
            onSelectSubtitleWithPlayhead: { segmentID, preferredFrame in
                model.selectSubtitleAndSyncPlayback(segmentID, preferredFrame: preferredFrame)
            },
            onAssignNextSpeaker: { segmentID, lineIndex, lineCount in
                model.assignNextSpeaker(to: segmentID, lineIndex: lineIndex, lineCount: lineCount)
            },
            onEditSubtitleText: { segmentID, newText in
                model.updateSubtitleText(for: segmentID, to: newText)
            },
            onEditSubtitleTiming: { segmentID, startText, endText in
                model.updateSubtitleTiming(for: segmentID, startText: startText, endText: endText)
            },
            onAddSubtitleRow: {
                model.addSubtitleRow()
            },
            onDeleteSubtitleRow: { segmentID in
                model.deleteSubtitleRow(for: segmentID)
            },
            onDeleteSilenceSegment: { silence in
                model.deleteSilenceSegment(silence)
            },
            onSplitSilenceSegment: { silence in
                model.splitSilenceSegment(silence)
            },
            onSplitSubtitleSegment: { segmentID, splitFrame, leftText, rightText in
                model.splitSubtitleSegment(
                    segmentID: segmentID,
                    splitFrame: splitFrame,
                    leftText: leftText,
                    rightText: rightText
                )
            },
            onAddSubtitleFromSilenceSegment: { silence in
                model.addSubtitleFromSilenceSegment(silence)
            },
            onCreateTemporaryVoiceInputSegment: { startFrame, endFrame in
                model.createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
            },
            onPresentVoiceInputSpeechSession: { segmentID in
                model.presentVoiceInputSpeechSession(for: segmentID)
            },
            onPresentVoiceInputLiveVADSession: {
                model.presentVoiceInputLiveVADSession()
            },
            onStartVoiceInputSpeechSession: {
                model.startVoiceInputSpeechSession()
            },
            onStopVoiceInputSpeechSession: {
                model.stopVoiceInputSpeechSession()
            },
            onConfirmVoiceInputSpeechSession: {
                model.confirmVoiceInputSpeechSession()
            },
            onCancelVoiceInputSpeechSession: {
                model.cancelVoiceInputSpeechSession()
            },
            onStartVoiceInputLiveVADSession: {
                model.startVoiceInputLiveVADSession()
            },
            onStopVoiceInputLiveVADSession: {
                model.stopVoiceInputLiveVADSession()
            },
            onCancelVoiceInputLiveVADSession: {
                model.cancelVoiceInputLiveVADSession()
            },
            onStartVoiceScriptAuthoring: {
                model.startVoiceScriptAuthoring()
            },
            onStopVoiceScriptAuthoring: {
                model.stopVoiceScriptAuthoring()
            },
            onSelectPreviousVoiceScriptSegment: {
                if model.surfaceMode == .beta {
                    model.selectAdjacentVoiceScriptSegment(direction: -1)
                } else {
                    model.selectAdjacentSubtitleSegment(direction: -1)
                }
            },
            onSelectNextVoiceScriptSegment: {
                if model.surfaceMode == .beta {
                    model.selectAdjacentVoiceScriptSegment(direction: 1)
                } else {
                    model.selectAdjacentSubtitleSegment(direction: 1)
                }
            },
            onRestartVoiceScriptRecording: {
                model.restartVoiceScriptRecordingFromSpecialArea()
            },
            onToggleVoiceScriptRecording: {
                model.toggleVoiceScriptRecordingFromSpecialArea()
            },
            onBeginSubtitleBoundaryDrag: { segmentID, edge, behavior in
                model.beginSubtitleBoundaryDrag(segmentID: segmentID, edge: edge, behavior: behavior)
            },
            onFinishSubtitleBoundaryDrag: { segmentID, edge, behavior, targetFrame in
                model.finishSubtitleBoundaryDrag(segmentID: segmentID, edge: edge, behavior: behavior, targetFrame: targetFrame)
            },
            onCancelSubtitleBoundaryDrag: {
                model.cancelSubtitleBoundaryDrag()
            },
            onMergeSubtitleSegments: { proposal in
                model.mergeSubtitleSegments(proposal)
            },
            onOverwriteSubtitleMergeProposal: { proposal in
                model.deleteCoveredSubtitleSegment(proposal)
            },
            onDeleteSubtitleMergeProposal: { proposal in
                model.deleteSubtitleMergeProposal(proposal)
            },
            onMergeSubtitleSelection: { selection in
                model.mergeSubtitleSelection(selection)
            },
            onOverwriteSubtitleSelection: { selection in
                model.overwriteSubtitleSelection(selection)
            },
            onRequestSubtitleSelectionActionFromDrag: { _ in
                // SubtitleSegmentsPanel manages this selection popup internally
                // while the editor canvas routes confirm actions back to the model.
            },
            onBeginSubtitleSelectionMove: { selection in
                model.beginSubtitleSelectionMove(selection)
            },
            onUpdateSubtitleSelectionMove: { selection, targetStartFrame in
                model.updateSubtitleSelectionMove(selection, targetStartFrame: targetStartFrame)
            },
            onFinishSubtitleSelectionMove: { selection, targetStartFrame in
                model.finishSubtitleSelectionMove(selection, targetStartFrame: targetStartFrame)
            },
            onDeleteSubtitleSelection: { selection in
                model.deleteSubtitleSelection(selection)
            },
            onBeginSubtitleSegmentMove: { segmentID in
                model.beginSubtitleSegmentMove(segmentID: segmentID)
            },
            onFinishSubtitleSegmentMove: { segmentID, targetStartFrame in
                model.finishSubtitleSegmentMove(segmentID: segmentID, targetStartFrame: targetStartFrame)
            },
            canUndoSubtitleEdit: model.canUndoSubtitleEdit,
            onUndoSubtitleEdit: {
                model.undoSubtitleEdit()
            },
            canRedoSubtitleEdit: model.canRedoSubtitleEdit,
            onRedoSubtitleEdit: {
                model.redoSubtitleEdit()
            },
            player: model.player,
            videoState: model.canvasVideoState,
            waveformCache: model.waveformCache,
            waveformLoadState: model.waveformLoadState,
            waveformSpeechRegionLoadState: model.waveformSpeechRegionLoadState,
            waveformSpeechRanges: model.waveformSpeechRanges,
            subtitleStyleSettings: model.subtitleStyleSettings,
            isPremiumActive: model.monetizationState.removesAds,
            featureAccessSnapshot: model.featureAccessSnapshot,
            internalBuildConfiguration: model.internalBuildConfiguration,
            externalPremiumFeaturePrompt: model.requestedPremiumFeaturePrompt,
            premiumProductPresentation: model.premiumProductPresentation,
            isPremiumPurchaseInProgress: model.isPremiumPurchaseInProgress,
            isPremiumRestoreInProgress: model.isPremiumRestoreInProgress,
            onPurchasePremium: {
                model.purchaseRemoveAdsEntitlement()
            },
            onRestorePremium: {
                model.restoreRemoveAdsEntitlement()
            },
            onDismissExternalPremiumFeaturePrompt: {
                model.dismissRequestedPremiumFeaturePrompt()
            },
            editorInterfaceSettings: model.editorInterfaceSettings,
            isAdPrivacyOptionsRequired: adConsentManager.isPrivacyOptionsRequired,
            isVideoLoaded: model.isVideoLoaded,
            isSubtitleVideoExportInProgress: model.isSubtitleVideoExportInProgress,
            subtitleVideoExportOperation: model.subtitleVideoExportOperation,
            subtitleVideoExportProgress: model.subtitleVideoExportProgress,
            isPlaying: model.isPlaying,
            isSelectedSubtitleLoopPlaybackActive: model.isSelectedSubtitleLoopPlaybackActive,
            activeSubtitleText: model.activeSubtitleText,
            onOpenFiles: { model.presentFilePicker() },
            onOpenVideo: {
                Task { @MainActor in
                    guard await model.preparePhotoLibraryVideoImport() else { return }
                    isPhotoVideoPickerPresented = true
                }
            },
            onOpenRecentProject: { entry in
                model.openRecentProject(entry)
            },
            onJumpBackward: { model.jumpToPreviousBoundary() },
            onStepBackwardFrame: { model.stepFrame(-1) },
            onTogglePlayback: { model.togglePlayback() },
            onToggleSelectedSubtitleLoopPlayback: { model.toggleSelectedSubtitleLoopPlayback() },
            onStepForwardFrame: { model.stepFrame(1) },
            onJumpForward: { model.jumpToNextBoundary() },
            onSeekZero: { model.seekZero() },
            onPreviewFrameJump: { frame in model.previewFrameJump(to: frame) },
            onCancelPreviewedFrameJump: { frame in model.rollbackPreviewedFrameJump(to: frame) },
            onSeekToFrame: { frame in model.jumpToFrame(frame) },
            onOpenVideoInfo: { model.openVideoInfo() },
            onPausePlaybackForTimelineInteraction: { model.pausePlaybackForTimelineInteraction() },
            onScrubWaveformToFrame: { frame, finished, timelineIsExpanded in
                model.scrubWaveform(toFrame: frame, finished: finished, timelineIsExpanded: timelineIsExpanded)
            },
            onScrubTimelineNavigationToFrame: { frame, finished, timelineIsExpanded, avoidEdgeSubtitleSelection in
                model.scrubTimelineNavigation(
                    toFrame: frame,
                    finished: finished,
                    timelineIsExpanded: timelineIsExpanded,
                    avoidEdgeSubtitleSelection: avoidEdgeSubtitleSelection
                )
            },
            onSaveSRT: { model.requestSRTExport() },
            onExportFCPXML: { mode in model.requestFCPXMLExport(videoMode: mode) },
            onExportLuma: { isLumaExportActionSheetPresented = true },
            onContinueSRTExportAdGate: { model.continueSRTExportAfterAdGate() },
            onContinueSRTSaveAsAdGate: { model.continueSRTSaveAsAfterAdGate() },
            onCancelSRTExportAdGate: { model.cancelSRTExportAdGate() },
            onContinueSubtitleVideoExportAdGate: { model.continueSubtitleVideoExportAfterAdGate() },
            onCancelSubtitleVideoExportAdGate: { model.cancelSubtitleVideoExportAdGate() },
            onCancelSubtitleVideoExport: { model.cancelActiveSubtitleVideoExport() },
            onConfirmSpeakerTaggedSRTSave: { useSpeakerColors in
                model.confirmSpeakerTaggedSRTSave(useSpeakerColors: useSpeakerColors)
            },
            onCancelSpeakerTaggedSRTSave: {
                model.cancelSpeakerTaggedSRTSavePrompt()
            },
            onRestoreSubtitleAutosaveRecovery: {
                model.restoreSubtitleAutosaveRecovery()
            },
            onDismissSubtitleAutosaveRecovery: {
                model.dismissSubtitleAutosaveRecoveryPrompt()
            },
            onConfirmSubtitleImportRepair: {
                model.dismissSubtitleImportRepairInfo()
            },
            onCancelSubtitleImportRepair: {
                model.dismissSubtitleImportRepairInfo()
            },
            onApplySubtitleStyle: { settings in
                model.applySubtitleStyleSettings(settings)
            },
            onLoadSubtitleStyleUserSettings: {
                model.savedSubtitleStyleUserSettings()
            },
            onSaveSubtitleStyleUserSettings: { settings in
                model.saveSubtitleStyleUserSettings(settings)
            },
            onExportSubtitleVideo: { settings, widthMode, customWidth in
                model.requestSubtitleVideoExport(
                    styleSettings: settings,
                    widthMode: widthMode,
                    customWidth: customWidth
                )
            },
            onExportVideoWithSubtitles: { settings in
                model.requestVideoWithSubtitlesExport(styleSettings: settings)
            },
            onApplyEditorInterfaceSettings: { settings in
                model.applyEditorInterfaceSettings(settings)
            },
            onRefreshEditorInterfaceUserSettings: {
                model.refreshEditorInterfaceUserSettingsForSettingsEntry()
            },
            onLoadEditorInterfaceUserSettings: {
                model.loadEditorInterfaceUserSettingsFromSavedDefault()
            },
            onSaveEditorInterfaceUserSettings: { settings in
                model.saveEditorInterfaceUserSettings(settings)
            },
            onUpdateInternalProductSurfaceMode: { mode in
                model.updateInternalProductSurfaceMode(mode)
            },
            onUpdateInternalAccessMode: { mode in
                model.updateInternalAccessMode(mode)
            },
            onResetInternalBuildConfiguration: {
                model.resetInternalBuildConfiguration()
            },
            temporaryWorkspaceUsage: model.temporaryWorkspaceUsage,
            onRefreshTemporaryWorkspaceUsage: {
                model.refreshTemporaryWorkspaceUsage()
            },
            onClearTemporaryWorkspace: {
                model.clearTemporaryWorkspace()
            },
            onOpenAdPrivacyOptions: {
                adConsentManager.presentPrivacyOptionsForm()
            },
            onHelp: { presentHelp() },
            onExit: { model.handleExitRequest() }
        )
    }
}

private struct CompanionFolderAccessPickerView: UIViewControllerRepresentable {
    let initialDirectoryURL: URL?
    let onCompletion: (Result<[URL], Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.folder],
            asCopy: false
        )
        picker.allowsMultipleSelection = false
        picker.directoryURL = initialDirectoryURL
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
        uiViewController.directoryURL = initialDirectoryURL
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onCompletion: (Result<[URL], Error>) -> Void

        init(onCompletion: @escaping (Result<[URL], Error>) -> Void) {
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

private struct SubtitleVideoExportPickerView: UIViewControllerRepresentable {
    let exportURL: URL
    let onCompletion: (Result<URL, Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: [exportURL],
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURL: exportURL, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURL: URL
        private let onCompletion: (Result<URL, Error>) -> Void

        init(exportURL: URL, onCompletion: @escaping (Result<URL, Error>) -> Void) {
            self.exportURL = exportURL
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls.first ?? exportURL))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

private struct FCPXMLExportPickerView: UIViewControllerRepresentable {
    let exportURLs: [URL]
    let onCompletion: (Result<[URL], Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: exportURLs,
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURLs: exportURLs, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURLs: [URL]
        private let onCompletion: (Result<[URL], Error>) -> Void

        init(exportURLs: [URL], onCompletion: @escaping (Result<[URL], Error>) -> Void) {
            self.exportURLs = exportURLs
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls.isEmpty ? exportURLs : urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

private struct LumaProjectExportPickerView: UIViewControllerRepresentable {
    let exportURLs: [URL]
    let onCompletion: (Result<[URL], Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forExporting: exportURLs,
            asCopy: true
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(exportURLs: exportURLs, onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let exportURLs: [URL]
        private let onCompletion: (Result<[URL], Error>) -> Void

        init(exportURLs: [URL], onCompletion: @escaping (Result<[URL], Error>) -> Void) {
            self.exportURLs = exportURLs
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls.isEmpty ? exportURLs : urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(.failure(CocoaError(.userCancelled)))
        }
    }
}

#Preview {
    ContentView(previewMode: true)
}
