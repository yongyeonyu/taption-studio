import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var model: ContentViewModel
    @StateObject private var adConsentManager = AdMobConsentManager.shared
    @State private var isHelpPresented = false
    @State private var didForceHelpPresentation = false
    @State private var isPhotoVideoPickerPresented = false
    @State private var selectedPhotoVideoItem: PhotosPickerItem?
    @Environment(\.scenePhase) private var scenePhase

    init(previewMode: Bool = false) {
        _model = StateObject(wrappedValue: ContentViewModel(previewMode: previewMode))
    }

    private var forceHelpScreen: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_HELP_SCREEN"] == "1"
    }

    var body: some View {
        NavigationStack {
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
                subtitleAutosaveRecoveryPrompt: model.subtitleAutosaveRecoveryPrompt,
                subtitleImportRepairPrompt: model.subtitleImportRepairPrompt,
                voiceInputSpeechSessionState: model.voiceInputSpeechSessionState,
                voiceInputLiveVADSessionState: model.voiceInputLiveVADSessionState,
                voiceScriptState: model.voiceScriptState,
                onSelectSubtitle: { segmentID in
                    model.selectSubtitle(segmentID)
                },
                onSelectSubtitleWithPlayhead: { segmentID, preferredFrame in
                    model.selectSubtitleAndSyncPlayback(segmentID, preferredFrame: preferredFrame)
                },
                onAssignNextSpeaker: { segmentID in
                    model.assignNextSpeaker(to: segmentID)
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
                    model.selectAdjacentVoiceScriptSegment(direction: -1)
                },
                onSelectNextVoiceScriptSegment: {
                    model.selectAdjacentVoiceScriptSegment(direction: 1)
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
                subtitleStyleSettings: model.subtitleStyleSettings,
                isPremiumActive: model.monetizationState.removesAds,
                onPurchasePremium: {
                    model.purchaseRemoveAdsEntitlement()
                },
                onRestorePremium: {
                    model.restoreRemoveAdsEntitlement()
                },
                editorInterfaceSettings: model.editorInterfaceSettings,
                isAdPrivacyOptionsRequired: adConsentManager.isPrivacyOptionsRequired,
                isVideoLoaded: model.isVideoLoaded,
                isPlaying: model.isPlaying,
                isSelectedSubtitleLoopPlaybackActive: model.isSelectedSubtitleLoopPlaybackActive,
                activeSubtitleText: model.activeSubtitleText,
                onOpenFiles: { model.presentFilePicker() },
                onOpenVideo: { isPhotoVideoPickerPresented = true },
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
                onContinueSRTExportAdGate: { model.continueSRTExportAfterAdGate() },
                onContinueSRTSaveAsAdGate: { model.continueSRTSaveAsAfterAdGate() },
                onCancelSRTExportAdGate: { model.cancelSRTExportAdGate() },
                onRestoreSubtitleAutosaveRecovery: {
                    model.restoreSubtitleAutosaveRecovery()
                },
                onDismissSubtitleAutosaveRecovery: {
                    model.dismissSubtitleAutosaveRecoveryPrompt()
                },
                onConfirmSubtitleImportRepair: {
                    model.confirmSubtitleImportRepair()
                },
                onCancelSubtitleImportRepair: {
                    model.cancelSubtitleImportRepairPrompt()
                },
                onApplySubtitleStyle: { settings in
                    model.applySubtitleStyleSettings(settings)
                },
                onApplyEditorInterfaceSettings: { settings in
                    model.applyEditorInterfaceSettings(settings)
                },
                onOpenAdPrivacyOptions: {
                    adConsentManager.presentPrivacyOptionsForm()
                },
                onHelp: { presentHelp() },
                onExit: { model.handleExitRequest() }
            )
            .toolbar(.hidden, for: .navigationBar)
            .background(Color.black)
            .fullScreenCover(isPresented: $isHelpPresented) {
                HelpScreenView {
                    isHelpPresented = false
                }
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
            .sheet(
                isPresented: model.previewMode ? .constant(false) : $model.isCompanionAccessPickerPresented
            ) {
                CompanionFolderAccessPickerView(
                    initialDirectoryURL: model.companionAccessInitialDirectoryURL,
                    onCompletion: model.handleCompanionFolderImportResult
                )
            }
            .photosPicker(
                isPresented: model.previewMode ? .constant(false) : $isPhotoVideoPickerPresented,
                selection: $selectedPhotoVideoItem,
                matching: .videos,
                photoLibrary: .shared()
            )
            .onChange(of: selectedPhotoVideoItem) { _, item in
                guard let item else { return }
                Task { @MainActor in
                    await model.handlePhotoLibraryVideoSelection(localIdentifier: item.itemIdentifier)
                    selectedPhotoVideoItem = nil
                }
            }
            .onAppear {
                model.onAppear()
                adConsentManager.refreshConsentStatusIfNeeded()
                presentForcedHelpIfNeeded()
            }
            .onChange(of: scenePhase) { _, nextPhase in
                guard nextPhase == .background else { return }
                model.flushAutosaveBackupIfNeeded()
            }
            .onDisappear {
                model.tearDownPlaybackObservers()
            }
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

#Preview {
    ContentView(previewMode: true)
}
