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
                onOpenProjectFile: { model.presentProjectBrowser() },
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
                .overlay(alignment: .topTrailing) {
                    Button {
                        model.dismissLaunchInterstitialBlockingOverlay()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close ad")
                    .padding(.top, 18)
                    .padding(.trailing, 18)
                }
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

    private var importPickerPresentationBinding: Binding<Bool> {
        model.previewMode ? .constant(false) : $model.isImportPickerPresented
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

    private var projectBrowserSheet: some View {
        ProjectBrowserView(
            entries: model.projectBrowserEntries,
            onOpenProject: { entry in
                model.dismissProjectBrowser()
                model.openRecentProject(entry)
            },
            onDeleteProject: { entry in
                model.deleteManagedProject(entry)
            },
            onImportProjectFile: {
                model.dismissProjectBrowser()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    model.presentProjectFilePicker()
                }
            },
            onDismiss: {
                model.dismissProjectBrowser()
            }
        )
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
        adConsentManager.refreshConsentStatusIfNeeded()
        model.onAppear()
        applyAppUILanguage(currentAppLanguage)
        presentForcedHelpIfNeeded()
    }

    private var mainNavigationStack: some View {
        NavigationStack {
            mainViewContent
                .environment(\.appUILocalization, appUILocalization)
                .toolbar(.hidden, for: .navigationBar)
                .background(Color.black)
                .overlay { launchOverlay }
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
                .modifier(
                    FileOpenPickerPresenter(
                        isPresented: importPickerPresentationBinding,
                        allowedContentTypes: model.importPickerAllowedContentTypes,
                        allowsMultipleSelection: model.importPickerAllowsMultipleSelection,
                        onCompletion: model.handleImportPickerResult
                    )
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
                    InteractionDiagnosticsLogger.shared.flush()
                    model.prepareForBackgroundEnergySaving()
                }
                .onDisappear {
                    model.tearDownPlaybackObservers()
                }
        }
    }

    var body: some View {
        mainNavigationStack
            .sheet(
                isPresented: model.previewMode ? .constant(false) : $model.isProjectBrowserPresented
            ) {
                projectBrowserSheet
            }
    }

    private func applyAppUILanguage(_ language: HelpLanguage) {
        appUILocalization = AppUILocalization(language: language)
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
        let activeSubtitlePresentation = model.activeSubtitlePresentation
        EditorCanvasView(
            statusMessage: model.statusMessage,
            editorSubtitles: model.editorSubtitles,
            editorPanelSubtitles: model.editorPanelSubtitles,
            timelineSubtitles: model.timelineSubtitles,
            activeSubtitleID: activeSubtitlePresentation.id,
            selectedSubtitleID: model.selectedSubtitleID,
            restoredLastEditedSubtitleID: model.restoredLastEditedSubtitleID,
            subtitleEditHistoryFocusTarget: model.subtitleEditHistoryFocusTarget,
            overlappingSubtitleIDs: model.overlappingSubtitleIDs,
            unsavedSubtitleChanges: model.unsavedSubtitleChanges,
            timelineTotalFrames: model.timelineTotalFrames,
            timelineDuration: model.timelineDurationFrameTime,
            timelineRenderFingerprint: model.timelineRenderFingerprint,
            isHomeScreen: model.isHomeScreen,
            recentProjects: model.recentProjects,
            homeBannerAdPresentation: model.homeBannerAdPresentation,
            srtExportAdGatePresentation: model.srtExportAdGatePresentation,
            subtitleVideoExportAdGatePresentation: model.subtitleVideoExportAdGatePresentation,
            subtitleAutosaveRecoveryPrompt: model.subtitleAutosaveRecoveryPrompt,
            subtitleImportRepairPrompt: model.subtitleImportRepairPrompt,
            subtitleSpeakerSavePrompt: model.subtitleSpeakerSavePrompt,
            av1TranscodingPrompt: model.av1TranscodingPrompt,
            isAV1TranscodingInProgress: model.isAV1TranscodingInProgress,
            av1TranscodingProgress: model.av1TranscodingProgress,
            onConfirmAV1Transcoding: {
                model.confirmAV1Transcoding()
            },
            onCancelAV1Transcoding: {
                model.cancelAV1Transcoding()
            },
            onCancelAV1TranscodingActive: {
                model.cancelAV1TranscodingActive()
            },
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
            onSplitSilenceSegmentAtFrame: { silence, splitFrame in
                model.splitSilenceSegment(silence, splitFrame: splitFrame)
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
            editorCanvasActions: EditorCanvasActions.make(router: model),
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
            waveformSpeechRegionDisplayProgress: model.waveformSpeechRegionDisplayProgress,
            waveformSpeechRanges: model.waveformSpeechRanges,
            isPlayheadSnapped: model.isPlayheadSnapped,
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
            activeSubtitleText: activeSubtitlePresentation.text,
            activeSubtitleSegment: activeSubtitlePresentation.segment,
            onOpenFiles: { model.presentFilePicker() },
            onOpenVideo: {
                Task { @MainActor in
                    guard await model.preparePhotoLibraryVideoImport() else { return }
                    isPhotoVideoPickerPresented = true
                }
            },
            onOpenProjectFile: { model.presentProjectBrowser() },
            onOpenRecentProject: { entry in
                model.openRecentProject(entry)
            },
            onJumpBackward: { model.jumpToPreviousBoundary() },
            onStepBackwardFrame: { model.stepFrame(-1) },
            onTogglePlayback: { model.togglePlayback() },
            onTogglePlaybackPreservingEditing: {
                model.togglePlayback(preservingSelectionForEditing: true)
            },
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
            onScrubTimelineNavigationToFrame: { frame, finished, timelineIsExpanded, avoidEdgeSubtitleSelection, isTrackpadPlayheadScrub, syncSelectionDuringPreview in
                model.scrubTimelineNavigation(
                    toFrame: frame,
                    finished: finished,
                    timelineIsExpanded: timelineIsExpanded,
                    avoidEdgeSubtitleSelection: avoidEdgeSubtitleSelection,
                    isTrackpadPlayheadScrub: isTrackpadPlayheadScrub,
                    syncSelectionDuringPreview: syncSelectionDuringPreview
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
                model.requestSubtitleAutosaveRecoveryRestore()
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
            onToggleAdminMode: {
                model.toggleAdminMode()
            },
            temporaryWorkspaceUsage: model.temporaryWorkspaceUsage,
            onRefreshTemporaryWorkspaceUsage: {
                model.refreshTemporaryWorkspaceUsage()
            },
            onClearTemporaryWorkspace: {
                model.clearTemporaryWorkspace()
            },
            onPrepareDiagnosticsLogPackage: {
                try model.exportDiagnosticsLogPackageToICloud().destinationURL
            },
            onOpenAdPrivacyOptions: {
                adConsentManager.presentPrivacyOptionsForm()
            },
            onHelp: { presentHelp() },
            onExit: { model.handleExitRequest() },
            onAdjustSubtitleBoundary: { segmentID, edge, targetFrame in
                return model.adjustSubtitleBoundary(segmentID: segmentID, edge: edge, targetFrame: targetFrame)
            },
            onTabPressed: {
                model.handleTabShortcutPressed()
            },
            timelineZoomScale: model.timelineZoomScale,
            onTimelineZoomScaleChanged: { scale in
                model.timelineZoomScale = scale
            },
            onPlayheadSnapChanged: { snapped in
                model.isPlayheadSnapped = snapped
            }
        )
    }
}

private struct FileOpenPickerView: UIViewControllerRepresentable {
    let allowedContentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onCompletion: (Result<[URL], Error>) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: allowedContentTypes,
            asCopy: false
        )
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
        uiViewController.allowsMultipleSelection = allowsMultipleSelection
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

private struct FileOpenPickerPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let allowedContentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onCompletion: (Result<[URL], Error>) -> Void

    func body(content: Content) -> some View {
        content.background {
            Color.clear.sheet(isPresented: $isPresented) {
                FileOpenPickerView(
                    allowedContentTypes: allowedContentTypes,
                    allowsMultipleSelection: allowsMultipleSelection,
                    onCompletion: onCompletion
                )
            }
        }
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
