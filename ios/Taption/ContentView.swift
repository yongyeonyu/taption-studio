import GameController
import PhotosUI
import SwiftUI
import TaptionCoreEngine
import TaptionSpeechPolicy
import Translation
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var finalierAISettingsRequest: UUID?
    @State private var showHomeAISettings = false
    @StateObject private var model: ContentViewModel
    @StateObject private var srtDocumentPreview = SRTDocumentPreviewCoordinator()
    @StateObject private var subtitleTranslationCoordinator: AutoCaptionTranslationCoordinator
    @StateObject private var aiTranslationProviderCoordinator: AITranslationProviderCoordinator
    @StateObject private var batchQueueTranslationCoordinator = AutoCaptionTranslationCoordinator()
    @StateObject private var batchQueueAITranslationCoordinator = AITranslationProviderCoordinator(preferences: .standard)
    @StateObject private var batchCaptionQueue = BatchCaptionQueueCoordinator()
    @StateObject private var collectionCutExport = CollectionCutExportCoordinator()
    @StateObject private var collectionQueueOutput = CollectionQueueOutputCoordinator()
    @StateObject private var captionOutputChoice = SubtitleVideoCaptionChoiceCoordinator()
    @State private var batchCaptionQueueAdapter: BatchCaptionQueueProcessingAdapter?
    @State private var selectedQueuePhotoItems: [PhotosPickerItem] = []
    @ObservedObject private var backgroundBurnedExportCoordinator =
        BackgroundBurnedExportCoordinator.shared
    @State private var clipReorderModeCoordinator: ClipReorderModeCoordinator
    @Environment(\.isLaunchSplashComplete) private var isLaunchSplashComplete
    @Environment(\.launchDocumentInbox) private var launchDocumentInbox
    @State private var isHelpPresented = false
    @State private var isCoreTutorialPresented = false
    @State private var isCoreTourWaitingForHome = false
    @State private var coreTourStepIndex = 0
    /// Home's tour targets: Home sits outside the canvas that gathers the others.
    @State private var homeTutorialAnchors: [HelpCoreTutorialAnchor: CGRect] = [:]
    @State private var isHelpPracticePresented = false
    @State private var isHelpPracticeWaitingForHome = false
    @State private var isHelpWelcomePresented = false
    /// What the coach walks: the first start's six, or one Help chapter.
    @State private var helpPracticeSteps: [HelpTourStep] = HelpTourCatalog.practice
    @State private var helpPracticeIsFirstRun = false
    /// The hands-on chapter on screen; nil for the first run's short path.
    @State private var helpPracticeChapter: HelpTourChapter?
    @State private var helpPracticeRestore: (settings: EditorInterfaceSettings, searchMode: PlaybackSearchMode, style: SubtitleStyleSettings)?
    @State private var tutorialAnchors: [HelpCoreTutorialAnchor: CGRect] = [:]
    @State private var didForceHelpPresentation = false
    @State private var appUILocalization = AppUILocalization.english
    @State private var appUIAutomaticTranslations: [HelpLanguage: [String: String]] = [:]
    @State private var pendingAppUITranslationLanguage: HelpLanguage?
    @State private var appUITranslationConfiguration: TranslationSession.Configuration?
    @State private var isPhotoVideoPickerPresented = false
    @State private var selectedPhotoVideoItems: [PhotosPickerItem] = []
    @State private var isLumaExportActionSheetPresented = false
    @State private var translationSRTExportPreparedURLs: [URL] = []
    @State private var translationSRTExportPreparedRootURL: URL?
    @State private var isTranslationSRTExportPresented = false
    /// The chapter list is a navigation level. Keep a chapter memo editor as a
    /// child overlay instead of dismissing the list before editing so Cancel
    /// reliably returns to that list first.
    @State private var pendingChapterMarkerMemo: TimelineMarker?
    @State private var pendingClipReorderTransitionRemovalCount: Int?
    @State private var adaptivePresentationQualityRevision = 0
    @Environment(\.scenePhase) private var scenePhase
    @State private var phoneQueueTransportFrames: [CGRect] = []

    init(previewMode: Bool = false) {
        _model = StateObject(wrappedValue: ContentViewModel(previewMode: previewMode))
        _subtitleTranslationCoordinator = StateObject(
            wrappedValue: AutoCaptionTranslationCoordinator()
        )
        _aiTranslationProviderCoordinator = StateObject(
            wrappedValue: AITranslationProviderCoordinator(preferences: .standard)
        )
        _clipReorderModeCoordinator = State(initialValue: ClipReorderModeCoordinator())
    }

    private func cancelNLEClipReorderModeIfNeeded() {
        guard clipReorderModeCoordinator.presentation.isActive else { return }
        clipReorderModeCoordinator.cancelScheduledDocumentPreview()
        if let snapshot = clipReorderModeCoordinator.documentSnapshot,
           snapshot.documentIdentity == model.nleClipReorderDocumentIdentity() {
            if clipReorderModeCoordinator.hasDocumentConflict(
                currentDocumentIdentity: model.nleClipReorderDocumentIdentity(),
                timelineRevision: model.nleTimelineClipsRevision,
                subtitleSourceRevision: model.subtitleSourceRevision
            ) {
                guard model.cancelNLEClipReorderPreservingConcurrentChanges(
                    from: snapshot
                ) else {
                    return
                }
            } else {
                model.cancelNLEClipReorder(from: snapshot)
            }
        }
        clipReorderModeCoordinator.finish()
        model.endNLEClipReorderPreviewSession()
    }

    /// A failed settle has already restored the entry document; only the mode
    /// presentation is left to close. Routing through the conflict cancel here
    /// would re-derive captions against an identity order.
    private func endNLEClipReorderModeAfterDocumentRestore() {
        clipReorderModeCoordinator.cancelScheduledDocumentPreview()
        clipReorderModeCoordinator.finish()
        model.endNLEClipReorderPreviewSession()
    }

    /// LAYDRG1205: a held clip body opens the same cancelable reorder session
    /// Clip Edit used, without its mode presentation.
    private func beginNLEClipInPlaceReorder(clipID: String) -> Bool {
        guard !batchCaptionQueue.isForegroundDocumentLocked,
              !model.isSubtitleVideoExportInProgress else {
            return false
        }
        guard clipReorderModeCoordinator.begin(
            documentSnapshot: model.makeNLEClipReorderDocumentSnapshot(),
            clips: model.nleTimelineDrawnClips,
            preferredClipID: clipID,
            projectionCache: model.nleClipEditProjectionCache,
            speechTimelineAnalysis: model.transcriptStore.snapshot.analysis,
            expectedTimelineRevision: model.nleTimelineClipsRevision
        ) else {
            return false
        }
        model.recordNLEClipEditProjectionCacheUse(
            used: clipReorderModeCoordinator.usedProjectionCache
        )
        if let snapshot = clipReorderModeCoordinator.documentSnapshot {
            model.beginNLEClipReorderPreviewSession(from: snapshot)
        }
        return true
    }

    private func moveNLEClipInPlaceReorder(clipID: String, to targetIndex: Int) -> Bool {
        guard !batchCaptionQueue.isForegroundDocumentLocked,
              clipReorderModeCoordinator.moveForLivePreview(
                  clipID: clipID,
                  to: targetIndex
              ) else {
            return false
        }
        clipReorderModeCoordinator.scheduleCurrentDocumentOrderPreview {
            orderedClipIDs,
            activeClipID in
            applyScheduledNLEClipReorderPreview(
                orderedClipIDs: orderedClipIDs,
                activeClipID: activeClipID
            )
        }
        return true
    }

    /// Release commits the displayed order once. A cancelled gesture, a lift
    /// that returned to its entry slot, and a conflict all restore the entry
    /// document; a lift that never moved closes without touching it.
    private func endNLEClipInPlaceReorder(cancelled: Bool) {
        guard clipReorderModeCoordinator.presentation.isActive else {
            return
        }
        guard clipReorderModeCoordinator.didApplyMove else {
            endNLEClipReorderModeAfterDocumentRestore()
            return
        }
        guard !cancelled, !batchCaptionQueue.isForegroundDocumentLocked else {
            cancelNLEClipReorderModeIfNeeded()
            return
        }
        clipReorderModeCoordinator.flushScheduledDocumentPreview()
        guard clipReorderModeCoordinator.presentation.isActive else { return }
        clipReorderModeCoordinator.endDrag()
        guard clipReorderModeCoordinator.presentation.hasChanges,
              let snapshot = clipReorderModeCoordinator.documentSnapshot else {
            cancelNLEClipReorderModeIfNeeded()
            return
        }
        guard model.settleNLEClipReorderPreview(from: snapshot) else {
            endNLEClipReorderModeAfterDocumentRestore()
            return
        }
        clipReorderModeCoordinator.recordExpectedSubtitleSourceRevision(
            model.subtitleSourceRevision
        )
        guard !clipReorderModeCoordinator.hasDocumentConflict(
            currentDocumentIdentity: model.nleClipReorderDocumentIdentity(),
            timelineRevision: model.nleTimelineClipsRevision,
            subtitleSourceRevision: model.subtitleSourceRevision
        ) else {
            cancelNLEClipReorderModeIfNeeded()
            return
        }
        let invalidatedTransitionCount = model
            .invalidatedNLEClipTransitionCount(afterReorderFrom: snapshot)
        if invalidatedTransitionCount > 0 {
            pendingClipReorderTransitionRemovalCount = invalidatedTransitionCount
        } else {
            commitNLEClipReorderModeIfPossible()
        }
    }

    private func commitNLEClipReorderModeIfPossible() {
        guard let snapshot = clipReorderModeCoordinator.documentSnapshot else {
            clipReorderModeCoordinator.finish()
            model.endNLEClipReorderPreviewSession()
            return
        }
        guard !clipReorderModeCoordinator.hasDocumentConflict(
            currentDocumentIdentity: model.nleClipReorderDocumentIdentity(),
            timelineRevision: model.nleTimelineClipsRevision,
            subtitleSourceRevision: model.subtitleSourceRevision
        ) else {
            cancelNLEClipReorderModeIfNeeded()
            return
        }
        guard model.confirmNLEClipReorder(from: snapshot) else { return }
        clipReorderModeCoordinator.finish()
        model.endNLEClipReorderPreviewSession()
    }

    /// Runs at most once per display refresh. The immediate input callback has
    /// already published the latest thumbnail permutation; this stage carries
    /// that newest order into the transient clip array. Subtitle and waveform
    /// state materialize once when the lift settles, so a 240 Hz pointer stream
    /// cannot queue whole-document remaps.
    private func applyScheduledNLEClipReorderPreview(
        orderedClipIDs: [String],
        activeClipID: String?
    ) {
        guard clipReorderModeCoordinator.presentation.isActive,
              let snapshot = clipReorderModeCoordinator.documentSnapshot else {
            return
        }
        guard !clipReorderModeCoordinator.hasDocumentConflict(
            currentDocumentIdentity: model.nleClipReorderDocumentIdentity(),
            timelineRevision: model.nleTimelineClipsRevision,
            subtitleSourceRevision: model.subtitleSourceRevision
        ) else {
            cancelNLEClipReorderModeIfNeeded()
            return
        }
        guard model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: orderedClipIDs,
            activeClipID: activeClipID
        ) else {
            cancelNLEClipReorderModeIfNeeded()
            return
        }
        clipReorderModeCoordinator.recordExpectedTimelineRevision(
            model.nleTimelineClipsRevision
        )
        clipReorderModeCoordinator.recordExpectedSubtitleSourceRevision(
            model.subtitleSourceRevision
        )
    }

    private func applyScheduledNLEClipReorderPreview(
        _ plan: NLEClipEditSessionEngineAdapter.PreviewPlan
    ) {
        guard clipReorderModeCoordinator.presentation.isActive,
              let snapshot = clipReorderModeCoordinator.documentSnapshot,
              !clipReorderModeCoordinator.hasDocumentConflict(
                  currentDocumentIdentity: model.nleClipReorderDocumentIdentity(),
                  timelineRevision: model.nleTimelineClipsRevision,
                  subtitleSourceRevision: model.subtitleSourceRevision
              ),
              model.previewNLEClipEdit(plan, from: snapshot) else {
            cancelNLEClipReorderModeIfNeeded()
            return
        }
        clipReorderModeCoordinator.recordExpectedTimelineRevision(
            model.nleTimelineClipsRevision
        )
        clipReorderModeCoordinator.recordExpectedSubtitleSourceRevision(
            model.subtitleSourceRevision
        )
    }

    private func refreshNLEClipReorderThumbnailsIfNeeded() {
        guard clipReorderModeCoordinator.presentation.isActive else { return }
        clipReorderModeCoordinator.refreshThumbnails(
            clips: model.nleTimelineClips,
            resolvedSourceURLByClipID: model.nleClipReorderResolvedSourceURLByClipID(),
            presentationSubtitles: model.effectiveSubtitlePresentationSubtitles(
                for: model.subtitles
            )
        )
    }

    private var currentNLEClipReorderDocumentIdentity: ClipReorderDocumentIdentity {
        model.nleClipReorderDocumentIdentity()
    }

    private var forceHelpScreen: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_HELP_SCREEN"] == "1"
    }

    /// Skip the launch splash when a Help-screenshot scenario is driving the
    /// app. The runner publishes the marker from `onAppear()`; if the splash is
    /// still overlaid, XCUITest captures the animation frame instead of the
    /// intended target screen. See DEX-176 / MGR-036.
    private var isHelpScreenshotCaptureRequested: Bool {
        ProcessInfo.processInfo.environment["TAPTION_HELP_SHOT"] != nil
    }

    /// The language the Help UI (and the rest of the app chrome) is READ in.
    ///
    /// Owner 2026-09-17 ([S3]): this MUST come from the DEVICE language, not
    /// from `EditorInterfaceSettings.voiceInputLocaleIdentifier`. That value is
    /// a *speech-recognition* preference a user can legitimately pin to a
    /// foreign locale (e.g. a Korean user pinning `en-US`), and when it was set
    /// `HelpLanguage.resolved(forVoiceInputLocaleIdentifier:)` never consulted
    /// the device — so Help stayed English and the automatic-translation task
    /// was never even started. `resolvedForDisplay()` walks
    /// `Locale.preferredLanguages` and is what the on-device `Translation`
    /// task keys off of.
    private var currentAppLanguage: HelpLanguage {
        HelpLanguage.resolvedForDisplay()
    }

    private var usesCompactPhoneHome: Bool {
        model.isHomeScreen && UIDevice.current.userInterfaceIdiom == .phone
    }

    @ViewBuilder
    private var mainViewContent: some View {
        if usesCompactPhoneHome {
            CompactPhoneHomeView(
                recentProjects: model.recentProjects,
                onOpenFiles: { batchCaptionQueue.isImportMenuPresented = true },
                onOpenVideo: {
                    guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                    Task { @MainActor in
                        guard await model.preparePhotoLibraryVideoImport() else { return }
                        isPhotoVideoPickerPresented = true
                    }
                },
                onOpenProjectFile: {
                    guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                    model.presentProjectBrowser()
                },
                onHelp: { presentHelp() },
                onExit: {
                    guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                    model.handleExitRequest(source: "home_menu_exit")
                },
                onOpenProject: { entry in
                    guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                    model.openRecentProject(entry)
                },
                onRemoveMediaSession: { entry in
                    guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                    model.removeRecentMediaSessionFromHistory(entry)
                }
            )
        } else {
            editorCanvasView
        }
    }

    private var helpExampleProjectName: String {
        appUILocalization.text(key: "help.tutorial.core.exampleProjectName", source: "")
    }

    /// The tour starts on Home, where it shows how to open a project. A project in progress
    /// goes through the normal exit first, which saves it.
    private func beginCoreTour() {
        if model.isHomeScreen {
            presentCoreTour()
        } else {
            isCoreTourWaitingForHome = true
            model.handleExitRequest(source: "help_tour")
        }
    }

    private func presentCoreTour() {
        isCoreTourWaitingForHome = false
        model.prepareHelpExampleProject(displayName: helpExampleProjectName)
        coreTourStepIndex = 0
        isCoreTutorialPresented = true
    }

    private func beginHelpPractice(chapter: HelpTourChapter) {
        beginHelpPractice(
            steps: HelpTourCatalog.handsOn.filter { $0.chapter == chapter },
            isFirstRun: false,
            chapter: chapter
        )
    }

    /// The practice chapter after `chapter` (the first chapter for nil), among the
    /// steps this device can do. The shortcut chapters follow the touch widget only
    /// with a hardware keyboard connected.
    private func helpPracticeChapter(after chapter: HelpTourChapter?) -> HelpTourChapter? {
        let hasHardwareKeyboard = GCKeyboard.coalesced != nil
        let available = HelpTourCatalog.available(
            HelpTourCatalog.handOnSteps(after: chapter, hasHardwareKeyboard: hasHardwareKeyboard),
            isPad: UIDevice.current.userInterfaceIdiom == .pad,
            hasHardwareKeyboard: hasHardwareKeyboard
        )
        return HelpTourCatalog.chapter(after: chapter, in: available)
    }

    /// A project in progress goes through the normal exit, which saves it, before the
    /// sample opens; the practice itself saves nothing.
    private func beginHelpPractice(steps: [HelpTourStep], isFirstRun: Bool, chapter: HelpTourChapter? = nil) {
        helpPracticeSteps = steps
        helpPracticeIsFirstRun = isFirstRun
        helpPracticeChapter = chapter
        if model.isHomeScreen {
            openHelpPractice()
        } else {
            isHelpPracticeWaitingForHome = true
            model.handleExitRequest(source: "help_practice")
        }
    }

    /// Opens the sample under the coach. Returns whether it opened; a failed open leaves
    /// Home as it was and the model's status line says why.
    @discardableResult
    private func openHelpPractice() -> Bool {
        isHelpPracticeWaitingForHome = false
        let restore = (
            model.editorInterfaceSettings,
            TimelinePlayheadKnobModeStore.shared.playbackSearchMode,
            model.subtitleStyleSettings
        )
        guard model.openHelpPracticeSample() else { return false }
        helpPracticeRestore = restore
        model.resetHelpPracticeToolTargets()
        isHelpPracticePresented = true
        return true
    }

    private var helpFirstStartContext: HelpFirstStartPolicy.Context {
        HelpFirstStartPolicy.Context(
            isSplashComplete: isLaunchSplashComplete,
            isPreview: model.previewMode,
            isCaptureRequested: isHelpScreenshotCaptureRequested,
            isSuppressedForAutomation: HelpScreenshotForceState.value("AISS_SUPPRESS_CORE_TUTORIAL") == "1",
            forcesTour: HelpScreenshotForceState.value("AISS_FORCE_CORE_TUTORIAL") == "1",
            isHomeScreen: model.isHomeScreen,
            hasSeenPractice: !HelpPracticeStore.shouldAutoStart(),
            isWelcomePresented: isHelpWelcomePresented,
            isPracticePresented: isHelpPracticePresented,
            isTourPresented: isCoreTutorialPresented
        )
    }

    /// The first start: splash, then the welcome, from Home only and the same on iPhone.
    /// `HelpFirstStartPolicy` decides; this only presents.
    private func presentFirstStartIfNeeded() {
        switch HelpFirstStartPolicy.decision(helpFirstStartContext) {
        case .none: break
        case .showWelcome: isHelpWelcomePresented = true
        case .showTour: isCoreTutorialPresented = true
        }
    }

    private func chooseFirstStart(_ choice: HelpFirstStartPolicy.Choice) {
        var didOpenSample = false
        if choice == .learnOnSample {
            model.prepareHelpExampleProject(displayName: helpExampleProjectName)
            helpPracticeSteps = HelpTourCatalog.firstRun
            helpPracticeIsFirstRun = true
            didOpenSample = openHelpPractice()
        }
        if HelpFirstStartPolicy.marksSeen(after: choice, didOpenSample: didOpenSample) {
            HelpPracticeStore.markSeen()
        }
        isHelpWelcomePresented = false
    }

    private func endHelpPractice() {
        isHelpPracticePresented = false
        guard let restore = helpPracticeRestore else { return }
        helpPracticeRestore = nil
        model.endHelpPractice(restoring: restore.settings, searchMode: restore.searchMode, style: restore.style)
    }

    @ViewBuilder
    private var betaDeviceTestAccessibilityOverlay: some View {
        #if DEBUG
        // The visible title can be a project name and disappears on compact
        // screens. Expose only the loaded source in an explicit fixture run.
        if ProcessInfo.processInfo.environment["TAPTION_XCUI_STAGED_FIXTURE"] == "1",
           let source = model.selectedVideoURL, model.videoState.totalFrames > 0 {
            Color.clear
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("status.fixture.loaded_media")
                .accessibilityLabel(Text(verbatim: source.lastPathComponent))
        }
        if !model.betaDeviceTestAccessibilityStatus.isEmpty {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("status.beta_device_test")
                .accessibilityValue(model.betaDeviceTestAccessibilityStatus)
        }
        #endif
    }

    @ViewBuilder
    private var helpScreenCover: some View {
        HelpScreenView(
            language: currentAppLanguage,
            keyboardShortcutOverrides: model.keyboardShortcutOverrides,
            keyboardShortcutProjectChords: model.editorInterfaceSettings.specialButtonKeyBindings.map(\.chord),
            onSetKeyboardShortcutOverride: model.setKeyboardShortcutOverride,
            onResetKeyboardShortcutOverrides: model.resetKeyboardShortcutOverrides,
            onOpenCoreTutorial: {
                isHelpPresented = false
                beginCoreTour()
            },
            onOpenPractice: { chapter in
                isHelpPresented = false
                beginHelpPractice(chapter: chapter)
            },
            onOpenShortcutPractice: {
                isHelpPresented = false
                beginHelpPractice(
                    chapter: HelpTourCatalog.shortcutResumeChapter(completed: HelpTourProgressStore.completedStepIDs())
                )
            }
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
                onCompletion: { result in
                    model.handleSubtitleVideoExportPickerCompletion(
                        result,
                        preparedURL: exportURL
                    )
                }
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
                onCompletion: { result in
                    model.handleFCPXMLExportPickerCompletion(
                        result,
                        preparedURL: exportURL
                    )
                }
            )
        }
    }

    @ViewBuilder
    private var taptionProjectExportPickerSheet: some View {
        if let exportURL = model.taptionProjectExportPreparedURL {
            TaptionProjectExportPickerView(
                exportURL: exportURL,
                onCompletion: model.handleTaptionProjectExportPickerCompletion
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
                onCompletion: { result in
                    model.handleLumaExportPickerCompletion(
                        result,
                        preparedURL: exportURL
                    )
                }
            )
        }
    }

    private var projectBrowserSheet: some View {
        ProjectBrowserView(
            entries: model.projectBrowserEntries,
            onOpenProject: { entry in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.recordProjectBrowserDismissStarted(for: entry, surface: "project_browser")
                var dismissTransaction = Transaction()
                dismissTransaction.disablesAnimations = true
                withTransaction(dismissTransaction) {
                    model.dismissProjectBrowser()
                }
                // Let SwiftUI commit the overlay removal before publishing a
                // large project's editor graph. Doing both in the row-button
                // transaction left the full-screen browser hit surface alive
                // through the expensive first editor render, so an immediate
                // drag was ignored even though frame sidecars were ready.
                DispatchQueue.main.asyncAfter(deadline: .now() + (1.0 / 120.0)) {
                    model.openRecentProject(entry)
                }
            },
            onOpenProjectFromFiles: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.presentProjectFilePicker()
            },
            onStartTutorial: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.dismissProjectBrowser()
                beginHelpPractice(steps: HelpTourCatalog.firstRun, isFirstRun: true)
            },
            onDeleteProject: { entry, trace in
                model.deleteProjectBrowserEntry(entry, trace: trace)
            },
            onDeleteProjects: { entries, trace in
                model.deleteProjectBrowserEntries(entries, trace: trace)
            },
            isDeletingProjects: model.projectBrowserDeletionTask != nil,
            onEditProject: { entry, newName, memo in
                model.editProjectBrowserEntry(entry, title: newName, memo: memo)
            },
            onDuplicateProject: { entry in
                model.duplicateProjectBrowserEntry(entry)
            }
        )
        .environment(\.projectOpenRowTouchDownHandler) { entry, surface in
            model.recordProjectRowTouchDown(entry, surface: surface)
        }
        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
        .environment(\.appUILocalization, appUILocalization)
        .environment(
            \.colorScheme,
            model.editorInterfaceSettings.whiteModeEnabled ? .light : .dark
        )
    }

    @ViewBuilder
    private var finalierMediaRelinkOverlay: some View {
        if !model.previewMode, model.finalierMediaRelinkRequest != nil {
            ZStack {
                Color.black.opacity(TaptionDesignMetrics.modalScrimOpacity)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                FinalierMediaRelinkView(model: model)
                    .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
                    .environment(\.appUILocalization, appUILocalization)
            }
            .stackErased()
        }
    }

    /// Media Manager (`MEDMGR1104`): model-driven like the export popup; the
    /// overlay observes the feature coordinator itself so nothing is added to
    /// `EditorCanvasView`'s stored properties.
    private var finalierMediaManagerOverlay: some View {
        FinalierMediaManagerOverlayView(
            coordinator: model.finalierMediaManager,
            isEnabled: !model.previewMode,
            cacheUsage: model.temporaryWorkspaceUsage,
            onPresent: { model.presentFinalierMediaManager() },
            onClearCache: {
                Task { @MainActor in
                    await model.clearTemporaryWorkspace(additionalWorkActive: {
                        batchCaptionQueue.isRunning || batchCaptionQueue.isStopping
                    })
                }
            }
        )
        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
        .environment(\.appUILocalization, appUILocalization)
        .zIndex(1_100)
    }

    /// Filler/silence cleanup (`AIASST1128`): same model-driven mount.
    private var speechCleanupOverlay: some View {
        SpeechCleanupOverlayView(
            coordinator: model.speechCleanup,
            isEnabled: !model.previewMode,
            onPresent: { model.presentSpeechCleanup() }
        )
        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
        .environment(\.appUILocalization, appUILocalization)
        .zIndex(1_100)
    }

    /// Review Package (`REVPKG1104`): same model-driven mount as the Media Manager.
    private var reviewPackageOverlay: some View {
        ReviewPackageOverlayView(
            coordinator: model.reviewPackage,
            isEnabled: !model.previewMode,
            onPresent: { model.presentReviewPackage() }
        )
        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
        .environment(\.appUILocalization, appUILocalization)
        .zIndex(1_100)
    }

    /// Avatar Packs (`AVTPCK1104`): same model-driven mount as the Media Manager.
    private var avatarPackManagerOverlay: some View {
        AvatarPackManagerOverlayView(
            coordinator: model.avatarPackManager,
            isEnabled: !model.previewMode,
            onPresent: { model.presentAvatarPackManager() }
        )
        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
        .environment(\.appUILocalization, appUILocalization)
        .zIndex(1_100)
    }

    @ViewBuilder
    private var projectExportPopupOverlay: some View {
        ContentViewProjectExportPopupHost(
            exportPresentationStore: model.exportPresentationStore,
            previewMode: model.previewMode,
            isForegroundDocumentLocked: batchCaptionQueue.isForegroundDocumentLocked,
            editorInterfaceSettings: model.editorInterfaceSettings,
            appUILocalization: appUILocalization,
            onExportTaption: { model.exportCurrentTaptionProject() },
            onExportLuma: { model.exportProjectAsLuma() },
            onExportFinalCut: { model.exportProjectAsFinalCut() },
            onDismiss: { model.dismissProjectExportPopup() }
        )
    }

    @ViewBuilder
    private var projectBrowserOverlay: some View {
        if !model.previewMode, model.isProjectBrowserPresented {
            GeometryReader { proxy in
                // Owner (07-29, 667): "전체 가로폭을 늘려도 된다". The whole
                // screen -> panel -> row -> card -> filmstrip width chain lives
                // in ProjectBrowserPanelLayout so it can be asserted without a
                // device; the panel still keeps a margin to the container edge
                // in both orientations.
                let panelWidth = ProjectBrowserPanelLayout.panelWidth(
                    containerWidth: proxy.size.width
                )
                let panelHeight = ProjectBrowserPanelLayout.panelHeight(
                    containerHeight: proxy.size.height
                )
                ZStack {
                    model.editorInterfaceSettings.palette.overlayScrim
                        .ignoresSafeArea()
                        .onTapGesture { model.dismissProjectBrowser() }

                    projectBrowserSheet
                        .frame(width: panelWidth, height: panelHeight)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .transition(.opacity)
            .zIndex(1_000)
        }
    }

    /// Project-open damage repair OFFER.
    ///
    /// Owner batch 2026-08-04 (L): this was the last popup presented as a system
    /// alert, so it was the only one that ignored the app's popup chrome and the
    /// selected theme. It now presents like the Learning popup — one centered
    /// card on the shared palette scrim — while the offer itself is unchanged.
    ///
    /// The prompt travels in as a value, so `[Repair]`/`[Later]` still carry the
    /// presented state and no dismissal write can swallow the repair. The scrim
    /// deliberately has no tap-to-dismiss: as with the alert it replaced, this
    /// offer is closed by exactly one of its two decisions.
    @ViewBuilder
    private var subtitleDamageRepairPopupOverlay: some View {
        if let prompt = model.subtitleDamageRepairPrompt {
            ZStack {
                model.editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()

                SubtitleDamageRepairPopupView(
                    prompt: prompt,
                    onRepair: { model.confirmSubtitleDamageRepair(prompt) },
                    onLater: { model.declineSubtitleDamageRepair(prompt) }
                )
                .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
                .environment(\.appUILocalization, appUILocalization)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .zIndex(1_200)
        }
    }

    /// A chapter row edits the same marker surface used by the editor canvas.
    /// It deliberately sits above (not in place of) the chapter list so its
    /// Cancel has exactly one navigation effect: hide this editor and reveal
    /// the still-present list.
    @ViewBuilder
    private var chapterMarkerMemoPopupOverlay: some View {
        if let marker = pendingChapterMarkerMemo {
            TimelineMarkerMemoPopupView(
                marker: marker,
                fps: model.videoState.normalizedFPS,
                // This root overlay follows SwiftUI's keyboard-safe container
                // size. It must not borrow EditorCanvas's editor-only keyboard
                // state, which would make a chapter cancel mutate that mode.
                keyboardHeight: 0,
                onCancel: {
                    pendingChapterMarkerMemo = nil
                },
                onSave: { memo, chapterTitle in
                    model.updateMarkerMemo(
                        id: marker.id,
                        memo: memo,
                        chapterTitle: chapterTitle
                    )
                    pendingChapterMarkerMemo = nil
                },
                onDelete: {
                    model.removeMarker(id: marker.id)
                    pendingChapterMarkerMemo = nil
                }
            )
            .id(marker.id)
            .zIndex(1)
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

    private var lumaTrackPromptPresentedBinding: Binding<Bool> {
        Binding(
            get: { model.lumaTrackPrompt != nil },
            set: dismissLumaTrackPromptIfNeeded
        )
    }

    private func dismissLumaTrackPromptIfNeeded(_ isPresented: Bool) {
        if !isPresented {
            model.cancelLumaTrackPrompt()
        }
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

    private func handlePhotoVideoSelection(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty, !batchCaptionQueue.isForegroundDocumentLocked else { return }
        Task { @MainActor in
            if items.count == 1 {
                await model.handlePhotoLibraryVideoSelection(localIdentifier: items[0].itemIdentifier)
            } else {
                await model.handlePhotoLibraryVideoSelections(
                    localIdentifiers: items.compactMap(\.itemIdentifier)
                )
            }
            selectedPhotoVideoItems = []
        }
    }

    private var photoLibraryAccessDeniedPromptBinding: Binding<Bool> {
        Binding(
            get: { model.photoLibraryAccessDeniedPromptContext != nil },
            set: { presented in
                if !presented {
                    model.photoLibraryAccessDeniedPromptContext = nil
                }
            }
        )
    }

    private var finalierConflictPresentedBinding: Binding<Bool> {
        Binding(
            get: { model.finalierConflictPrompt != nil },
            set: { presented in
                if !presented { model.finalierConflictPrompt = nil }
            }
        )
    }

    private var projectImportErrorPresentedBinding: Binding<Bool> {
        Binding(
            get: { model.projectImportErrorMessage != nil },
            set: dismissProjectImportErrorIfNeeded
        )
    }

    private func dismissProjectImportErrorIfNeeded(_ isPresented: Bool) {
        if !isPresented {
            model.projectImportErrorMessage = nil
        }
    }

    private var localizedProjectImportErrorMessage: String {
        appUILocalization.text(
            model.projectImportErrorMessage ?? AppUIStrings.projectImportEmptyMessage
        )
    }

    private var unsupportedMediaFormatPresentedBinding: Binding<Bool> {
        Binding(
            get: { model.unsupportedMediaFormatPrompt != nil },
            set: { isPresented in
                if !isPresented {
                    model.unsupportedMediaFormatPrompt = nil
                }
            }
        )
    }

    private var localizedUnsupportedMediaFormatMessage: String {
        guard let prompt = model.unsupportedMediaFormatPrompt else {
            return appUILocalization.text(AppUIStrings.unsupportedMediaFormatTemplate)
        }
        return appUILocalization.text(prompt.template, replacements: prompt.replacements)
    }

    private func openExternalDocument(_ url: URL) {
        if FinalierBYOASettingsRoute.accepts(url) {
            if model.isHomeScreen {
                showHomeAISettings = true
            } else {
                finalierAISettingsRequest = UUID()
            }
            return
        }
        // Open In / Files: a `.finalier` package opens through the same
        // guarded path as the project browser.
        if TaptionFinalierDocumentType.isProjectPackage(url) {
            guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
            isHelpPresented = false
            model.openFinalierProjectFromExternalURL(url)
            return
        }
        guard SRTDocumentPreview.supports(url) else { return }
        isHelpPresented = false
        // The external document owns presentation. Cancel automatic
        // UI-copy translation so its system consent/error sheet cannot
        // cover the read-only preview or its Close button.
        pendingAppUITranslationLanguage = nil
        appUITranslationConfiguration = nil
        srtDocumentPreview.open(url)
    }

    private func handleOnAppear() {
        removeStaleSubtitleTranslationSRTExports()
        model.onAppear()
        model.recoverInterruptedHelpPracticeIfNeeded()
        subtitleTranslationCoordinator.onCheckpointUpdated = { [weak model] translationCheckpoint in
            model?.persistPeriodicAnalysisCheckpoint(translationCheckpoint: translationCheckpoint)
        }
        if !model.previewMode {
            Task { await backgroundBurnedExportCoordinator.recoverPendingJob() }
        }
        model.runSubtitleLearningDeviceProbeIfRequested()
        model.checkPhotoLibraryAccessAtLaunchIfNeeded()
        applyAppUILanguage(currentAppLanguage)
        presentForcedHelpIfNeeded()
        launchDocumentInbox?.takeAll().forEach(openExternalDocument)
    }

    // Debug (-Onone) builds keep every nested modifier temporary alive, so this
    // chain plus `editorCanvasView` exceeded the 1 MB main-thread stack on device
    // (launch crash, build 340/341). Release overflowed the same way on opening media
    // (build 360), so every configuration erases the type per layer.
    private var mainNavigationPresentationBase: some View {
        mainNavigationPresentationBaseUnerased.stackErased()
    }

    private var mainNavigationPresentationBaseUnerased: some View {
        mainViewContent
                .environment(\.finalierAISettingsRequest, $finalierAISettingsRequest)
                // `fullScreenCover` blocks normal SwiftUI controls, but this
                // editor also owns window-level UIKit recognizers. Disable the
                // underlying tree as a second line of defence while Help owns
                // the screen; the recognizers receive the same state through
                // `EditorCanvasView` below.
                .allowsHitTesting(!isHelpPresented && srtDocumentPreview.session == nil)
                .environment(\.appUILocalization, appUILocalization)
                .environment(\.projectOpenRowTouchDownHandler) { entry, surface in
                    model.recordProjectRowTouchDown(entry, surface: surface)
                }
                .toolbar(.hidden, for: .navigationBar)
                .background(model.editorInterfaceSettings.palette.appBackground)
                .overlay(alignment: (backgroundBurnedExportCoordinator.isProjectLocked(
                    model.backgroundBurnedExportProjectIdentifier)
                    && !backgroundBurnedExportCoordinator.isMinimizedToBackgroundChip)
                    ? .center : .topTrailing) {
                    if !model.previewMode {
                        BackgroundBurnedExportStatusView(
                            coordinator: backgroundBurnedExportCoordinator,
                            isCurrentProjectLocked: backgroundBurnedExportCoordinator
                                .isProjectLocked(model.backgroundBurnedExportProjectIdentifier),
                            onSwitchProjects: {
                                model.handleExitRequest(
                                    source: "background_burned_export_project_lock"
                                )
                            }
                        )
                        .padding(TaptionDesignMetrics.compactSpacing)
                    }
                }
                .overlay(alignment: .top) {
                    if !model.previewMode && !model.isHomeScreen {
                        AnalysisResumeBannerView(
                            coordinator: model.analysisResumeCoordinator,
                            onResume: { checkpoint in
                                model.resumeFromColdRecoveryBanner(
                                    checkpoint,
                                    translationCoordinator: subtitleTranslationCoordinator
                                )
                            },
                            onDismiss: {
                                model.dismissAnalysisResumeBanner()
                            }
                        )
                        .padding(.top, TaptionDesignMetrics.compactSpacing)
                        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                    }
                }
                .overlay(alignment: .topLeading) { betaDeviceTestAccessibilityOverlay }
                // The editor stays live beneath the popup; its window gestures must not act
                // on the popup or on the dimmed area around it.
                .overlay {
                    if isHelpPresented {
                        VideoSurfaceControlExclusion()
                            .ignoresSafeArea()
                            .allowsHitTesting(false)
                        helpScreenCover
                            .transition(.opacity)
                    }
                }
                .overlay {
                    if isCoreTutorialPresented {
                        HelpCoreTutorialOverlay(
                            anchors: tutorialAnchors.merging(homeTutorialAnchors) { canvas, _ in canvas },
                            index: $coreTourStepIndex,
                            onOpenExample: {
                                guard model.isHomeScreen else { return true }
                                return model.openHelpExampleProject(displayName: helpExampleProjectName)
                            },
                            onPracticeTouchWidget: {
                                if let first = helpPracticeChapter(after: nil) {
                                    beginHelpPractice(chapter: first)
                                }
                            }
                        ) {
                            HelpCoreTutorialStore.markSeen(currentVersion: AppVersion.current)
                            isCoreTutorialPresented = false
                        }
                        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
                        .environment(
                            \.colorScheme,
                            model.editorInterfaceSettings.whiteModeEnabled ? .light : .dark
                        )
                    }
                }
                .overlay {
                    if isHelpPracticePresented {
                        HelpPracticeOverlay(
                            model: model,
                            anchors: tutorialAnchors,
                            steps: helpPracticeSteps,
                            completedStepIDs: HelpTourProgressStore.completedStepIDs(),
                            isFirstRun: helpPracticeIsFirstRun,
                            nextChapter: helpPracticeIsFirstRun ? nil : helpPracticeChapter(after: helpPracticeChapter),
                            onNextChapter: { next in
                                // Stays in the sample; the new id restarts the coach's step state.
                                helpPracticeSteps = HelpTourCatalog.handsOn.filter { $0.chapter == next }
                                helpPracticeIsFirstRun = false
                                helpPracticeChapter = next
                            },
                            onStepComplete: { _ = HelpTourProgressStore.markCompleted($0) },
                            onFinish: endHelpPractice
                        )
                        .id(helpPracticeChapter?.rawValue ?? "firstRun")
                        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
                        .environment(
                            \.colorScheme,
                            model.editorInterfaceSettings.whiteModeEnabled ? .light : .dark
                        )
                    }
                }
                .overlay {
                    if isHelpWelcomePresented {
                        HelpWelcomeView(
                            onLearnOnSample: { chooseFirstStart(.learnOnSample) },
                            onStartWithOwnVideo: { chooseFirstStart(.startWithOwnVideo) }
                        )
                        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
                        .environment(
                            \.colorScheme,
                            model.editorInterfaceSettings.whiteModeEnabled ? .light : .dark
                        )
                    }
                }
                .onChange(of: model.isHomeScreen) { _, isHome in
                    FinalierAnalytics.screen(isHome ? .home : .editor)
                    guard isHome else { return }
                    if isCoreTourWaitingForHome {
                        presentCoreTour()
                    } else if isHelpPracticeWaitingForHome {
                        openHelpPractice()
                    } else {
                        presentFirstStartIfNeeded()
                    }
                }
                .onPreferenceChange(HelpCoreTutorialAnchorKey.self) { anchors in
                    tutorialAnchors = anchors
                }
                .onPreferenceChange(HelpCoreTutorialGlobalFrameKey.self) { frames in
                    let home = frames.filter { [.recentExample, .openProject, .autoCaption].contains($0.key) }
                    if home != homeTutorialAnchors { homeTutorialAnchors = home }
                }
                .onAppear(perform: presentFirstStartIfNeeded)
                .onAppear { FinalierAnalytics.screen(model.isHomeScreen ? .home : .editor) }
                .onChange(of: isLaunchSplashComplete) { _, _ in presentFirstStartIfNeeded() }
                .modifier(
                    ContentViewExportPresentationHost(
                        exportPresentationStore: model.exportPresentationStore,
                        previewMode: model.previewMode,
                        srtExportDocumentProvider: { model.srtExportDocument },
                        srtExportFilename: model.srtExportFilename,
                        onSRTExportCompletion: { model.handleSRTExportCompletion($0) },
                        webVTTExportDocumentProvider: { model.webVTTExportDocument },
                        webVTTExportFilename: model.webVTTExportFilename,
                        onWebVTTExportCompletion: { model.handleWebVTTExportCompletion($0) },
                        textReportExportDocumentProvider: { model.textReportExportDocument },
                        textReportExportContentType: model.textReportExportContentType,
                        textReportExportFilename: model.textReportExportFilename,
                        onTextReportExportCompletion: { model.handleTextReportExportCompletion($0) },
                        subtitleVideoExportPickerSheet: { subtitleVideoExportPickerSheet },
                        fcpxmlExportPickerSheet: { fcpxmlExportPickerSheet },
                        taptionProjectExportPickerSheet: { taptionProjectExportPickerSheet },
                        lumaExportPickerSheet: { lumaExportPickerSheet }
                    )
                )
                .fileImporter(
                    isPresented: model.previewMode ? .constant(false) : $model.isImportPickerPresented,
                    allowedContentTypes: model.importPickerAllowedContentTypes,
                    allowsMultipleSelection: model.importPickerAllowsMultipleSelection,
                    onCompletion: { result in
                        guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                        model.handleImportPickerResult(result)
                    }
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
                        isPresented: model.previewMode
                            ? .constant(false)
                            : $isTranslationSRTExportPresented
                    ) {
                        translationSRTExportPickerSheet
                    }
                }
    }

    private var mainNavigationLumaPromptBase: some View {
        mainNavigationLumaPromptBaseUnerased.stackErased()
    }

    private var mainNavigationLumaPromptBaseUnerased: some View {
        mainNavigationPresentationBase
            .taptionConfirmationMenu(
                lumaPromptTitle,
                isPresented: lumaTrackPromptPresentedBinding,
                titleVisibility: .visible,
                presenting: model.lumaTrackPrompt,
                actions: lumaPromptActions,
                message: { prompt in
                    Text(lumaPromptMessage(for: prompt))
                }
            )
    }

    @ViewBuilder
    private func lumaPromptActions(prompt: LumaProjectTrackPromptState) -> some View {
        ForEach(prompt.options) { option in
            Button(option.title) {
                model.confirmLumaTrackPrompt(optionID: option.id)
            }
        }
        Button(appUILocalization.text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
            model.cancelLumaTrackPrompt()
        }
    }

    private var mainNavigationAlertBase: some View {
        mainNavigationAlertBaseUnerased.stackErased()
    }

    /// FNR1207A01: the summary the user confirms before audio is sent.
    private var mainNavigationCartesiaSendPromptBase: some View {
        mainNavigationLumaPromptBase
            .alert(
                appUILocalization.text(
                    (model.cartesiaInkSendPrompt?.provider ?? .cartesiaInk).copy.sendPromptTitle
                ),
                isPresented: Binding(
                    get: { model.cartesiaInkSendPrompt != nil },
                    set: { if !$0, model.cartesiaInkSendPrompt != nil { model.cancelCartesiaInkSendPrompt() } }
                )
            ) {
                Button(appUILocalization.text(AppUIStrings.cartesiaSendPromptSendButton)) {
                    model.confirmCartesiaInkSend()
                }
                Button(appUILocalization.text(AppUIStrings.cartesiaSendPromptOnDeviceButton)) {
                    model.runOnDeviceInsteadOfCartesiaInk()
                }
                Button(appUILocalization.text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                    model.cancelCartesiaInkSendPrompt()
                }
            } message: {
                Text(
                    appUILocalization.text(
                        (model.cartesiaInkSendPrompt?.provider ?? .cartesiaInk).copy.sendPromptMessage,
                        replacements: [
                            "{minutes}": String(model.cartesiaInkSendPrompt?.roundedMinutes ?? 1)
                        ]
                    )
                )
            }
            .stackErased()
    }

    private var mainNavigationAlertBaseUnerased: some View {
        mainNavigationCartesiaSendPromptBase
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
                // Owner 2026-11-30 20:02: an automatic engine fallback and a
                // pinned engine this build cannot run are both announced in
                // the app rather than changing the engine silently.
                .alert(
                    model.sttEngineNotice.map {
                        appUILocalization.text($0.titleSource)
                    } ?? "",
                    isPresented: Binding(
                        get: { model.sttEngineNotice != nil },
                        set: { if !$0 { model.dismissSTTEngineNotice() } }
                    ),
                    presenting: model.sttEngineNotice
                ) { _ in
                    Button(appUILocalization.text(AppUIStrings.commonOKTitle)) {
                        model.dismissSTTEngineNotice()
                    }
                } message: { notice in
                    Text(
                        appUILocalization.text(
                            notice.messageSource,
                            replacements: notice.replacements
                        )
                    )
                }
                // The external AI policy's per-send summary: the user sees the
                // actual duration and size of this send before any audio
                // leaves the device.
                .alert(
                    appUILocalization.text(AppUIStrings.sttEngineSendConsentTitle),
                    isPresented: Binding(
                        get: { model.sttEngineConsentRequest != nil },
                        set: {
                            if !$0 {
                                model.resolveSTTEngineSendConsent(false)
                            }
                        }
                    )
                ) {
                    Button(appUILocalization.text(AppUIStrings.sttEngineSendConsentConfirmTitle)) {
                        model.resolveSTTEngineSendConsent(true)
                    }
                    Button(appUILocalization.text(AppUIStrings.commonCancelTitle), role: .cancel) {
                        model.resolveSTTEngineSendConsent(false)
                    }
                } message: {
                    if let request = model.sttEngineConsentRequest {
                        Text(sttEngineConsentMessage(request))
                    }
                }
                .alert(
                    appUILocalization.text(AppUIStrings.clipReorderTransitionRemovalTitle),
                    isPresented: Binding(
                        get: { pendingClipReorderTransitionRemovalCount != nil },
                        set: { if !$0 { pendingClipReorderTransitionRemovalCount = nil } }
                    )
                ) {
                    Button(
                        appUILocalization.text(AppUIStrings.clipReorderTransitionRemovalConfirmTitle),
                        role: .destructive
                    ) {
                        pendingClipReorderTransitionRemovalCount = nil
                        commitNLEClipReorderModeIfPossible()
                    }
                    Button(
                        appUILocalization.text(AppUIStrings.deleteNLEClipCancelButtonTitle),
                        role: .cancel
                    ) {
                        pendingClipReorderTransitionRemovalCount = nil
                        cancelNLEClipReorderModeIfNeeded()
                    }
                } message: {
                    Text(
                        appUILocalization.text(
                            AppUIStrings.clipReorderTransitionRemovalMessage,
                            replacements: [
                                "{count}": String(
                                    pendingClipReorderTransitionRemovalCount ?? 0
                                )
                            ]
                        )
                    )
                }
                .alert(
                    appUILocalization.text(AppUIStrings.unsupportedTransitionImportTitle),
                    isPresented: Binding(
                        get: { !model.unsupportedTransitionImportLocations.isEmpty },
                        set: { if !$0 { model.unsupportedTransitionImportLocations = [] } }
                    )
                ) {
                    Button(appUILocalization.text(AppUIStrings.projectCardRenameConfirmTitle)) {
                        model.unsupportedTransitionImportLocations = []
                    }
                } message: {
                    let locations = model.unsupportedTransitionImportLocations
                        .map { "F \($0)" }
                        .joined(separator: ", ")
                    Text(
                        appUILocalization.text(
                            AppUIStrings.unsupportedTransitionImportMessage,
                            replacements: [
                                "{count}": String(model.unsupportedTransitionImportLocations.count),
                                "{locations}": locations
                            ]
                        )
                    )
                }
                .alert(
                    appUILocalization.text(AppUIStrings.finalierConflictTitle),
                    isPresented: finalierConflictPresentedBinding
                ) {
                    Button(appUILocalization.text(AppUIStrings.finalierConflictOpenCopyButton)) {
                        model.openFinalierConflictVersionAsCopy()
                    }
                    Button(appUILocalization.text(AppUIStrings.finalierConflictKeepButton), role: .cancel) {
                        model.finalierConflictPrompt = nil
                    }
                } message: {
                    Text(appUILocalization.text(AppUIStrings.finalierConflictMessage))
                }
                .alert(
                    appUILocalization.text(AppUIStrings.projectImportEmptyTitle),
                    isPresented: projectImportErrorPresentedBinding
                ) {
                    Button(appUILocalization.text(AppUIStrings.projectCardRenameConfirmTitle)) {
                        model.projectImportErrorMessage = nil
                    }
                } message: {
                    Text(localizedProjectImportErrorMessage)
                }
                // A refused source must say so on BOTH idioms. The phone Home
                // screen has no status footer, so a silent return would read as
                // "the app ignored my file".
                .alert(
                    appUILocalization.text(AppUIStrings.unsupportedMediaFormatTitle),
                    isPresented: unsupportedMediaFormatPresentedBinding
                ) {
                    Button(appUILocalization.text(AppUIStrings.projectCardRenameConfirmTitle)) {
                        model.unsupportedMediaFormatPrompt = nil
                    }
                } message: {
                    Text(localizedUnsupportedMediaFormatMessage)
                }
                .alert(
                    appUILocalization.text(AppUIStrings.photoLibraryAccessDeniedAlertTitle),
                    isPresented: photoLibraryAccessDeniedPromptBinding
                ) {
                    Button(appUILocalization.text(AppUIStrings.photoLibraryAccessOpenSettingsButton)) {
                        model.openPhotoLibraryAccessSettings()
                    }
                    Button(appUILocalization.text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                        model.photoLibraryAccessDeniedPromptContext = nil
                    }
                } message: {
                    Text(appUILocalization.text(AppUIStrings.photoLibraryAccessDeniedAlertMessage))
                }
                .alert(
                    appUILocalization.text(AppUIStrings.editorExitSaveFailureTitle),
                    isPresented: Binding(
                        get: { model.editorExitSaveFailurePrompt != nil },
                        set: { if !$0 { model.resolveEditorExitSaveFailure(.cancel) } }
                    ),
                    presenting: model.editorExitSaveFailurePrompt
                ) { _ in
                    Button(appUILocalization.text(AppUIStrings.editorExitSaveFailureRetryTitle)) {
                        model.resolveEditorExitSaveFailure(.retry)
                    }
                    Button(
                        appUILocalization.text(
                            AppUIStrings.editorExitSaveFailureHomeWithoutSaveTitle
                        ),
                        role: .destructive
                    ) {
                        model.resolveEditorExitSaveFailure(.homeWithoutSave)
                    }
                    Button(
                        appUILocalization.text(AppUIStrings.editorExitSaveFailureCancelTitle),
                        role: .cancel
                    ) {
                        model.resolveEditorExitSaveFailure(.cancel)
                    }
                } message: { prompt in
                    Text(
                        appUILocalization.text(
                            AppUIStrings.editorExitSaveFailureMessageTemplate,
                            replacements: ["{reason}": prompt.failureDetail]
                        )
                    )
                }
    }

    private var batchCaptionQueueImportBase: some View {
        batchCaptionQueueImportBaseUnerased.stackErased()
    }

    private var batchCaptionQueueImportBaseUnerased: some View {
        mainNavigationAlertBase
            .alert(
                appUILocalization.text(BatchCaptionQueueStrings.createProjectFolderTitle),
                isPresented: $batchCaptionQueue.isProjectFolderCreationPresented
            ) {
                Button(appUILocalization.text(BatchCaptionQueueStrings.createProjectFolder)) {
                    batchCaptionQueue.confirmProjectFolderCreation()
                }
                .accessibilityIdentifier("button.batch_caption_queue.project_folder.create")
                Button(appUILocalization.text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                    batchCaptionQueue.cancelProjectFolderCreation()
                }
                .accessibilityIdentifier("button.batch_caption_queue.project_folder.cancel")
            } message: {
                Text(appUILocalization.text(BatchCaptionQueueStrings.createProjectFolderMessage))
            }
            .sheet(item: $batchCaptionQueue.pickerPurpose) { purpose in
                let outputIntentID = batchCaptionQueue.outputRun.intentID
                BatchCaptionQueuePickerView(
                    purpose: purpose,
                    initialDirectoryURL: batchCaptionQueue.requestedFolderURL,
                    onPick: { urls in
                        batchCaptionQueue.pickerPurpose = nil
                        Task { @MainActor in
                            switch purpose {
                            case .files: await batchCaptionQueue.addFiles(urls)
                            case .folder: if let url = urls.first { await batchCaptionQueue.addFolder(url) }
                            case .photosOutput: if let url = urls.first { batchCaptionQueue.setPhotosOutputFolder(url) }
                            case .grantFolder:
                                if let url = urls.first {
                                    batchCaptionQueue.grantFolder(url)
                                    batchCaptionQueue.outputRun.continueProcessing()
                                }
                            case .collectionFolder: if let url = urls.first { await batchCaptionQueue.setCollectionFolder(url) }
                            case .unifiedFolder: if let url = urls.first { await batchCaptionQueue.setUnifiedFolder(url) }
                            case .cutOutputFolder:
                                if let url = urls.first { startCollectionCutExport(directory: url) }
                            case .queueOutputFolder:
                                if let url = urls.first {
                                    if let outputIntentID {
                                        if batchCaptionQueue.outputRun.intentID == outputIntentID {
                                            batchCaptionQueue.outputRun.chooseFolder(url)
                                        }
                                    }
                                    else { startCollectionQueueOutput(directory: url) }
                                }
                            }
                            previewFirstQueueVideoIfNeeded()
                        }
                    }, onCancel: {
                        batchCaptionQueue.pickerPurpose = nil
                        if purpose == .grantFolder { batchCaptionQueue.outputRun.cancel() }
                        if purpose == .cutOutputFolder { collectionCutExport.pendingScope = nil }
                        if purpose == .queueOutputFolder {
                            collectionQueueOutput.pendingRequest = nil
                            batchCaptionQueue.outputRun.cancel()
                        }
                    }
                )
                .interactiveDismissDisabled(batchCaptionQueue.outputRun.isChoosingFolder)
            }
            .photosPicker(isPresented: $batchCaptionQueue.isPhotosPickerPresented,
                selection: $selectedQueuePhotoItems, selectionBehavior: .ordered, matching: .videos)
            .onChange(of: selectedQueuePhotoItems) { _, items in
                guard !items.isEmpty else { return }
                selectedQueuePhotoItems = []
                Task { @MainActor in
                    let identifiers = items.compactMap(\.itemIdentifier)
                    if identifiers.count != items.count { batchCaptionQueue.message = BatchCaptionQueueStrings.unavailable }
                    await batchCaptionQueue.addPhotos(identifiers)
                    previewFirstQueueVideoIfNeeded()
                }
            }
            .task {
                configureBatchCaptionQueue()
                await batchCaptionQueue.restoreIfNeeded()
                previewFirstQueueVideoIfNeeded()
            }
            .overlay(alignment: .bottomLeading) {
                if UIDevice.current.userInterfaceIdiom == .phone, batchCaptionQueue.isPanelPresentedInEditor {
                    GeometryReader { proxy in
                        let screen = proxy.frame(in: .global)
                        let bottom = max(screen.minY, screen.maxY - TaptionControlMetrics.minimumTouchTargetHeight)
                        let height = min(260, bottom - screen.minY)
                        let container = CGRect(x: screen.minX, y: bottom - height,
                                               width: screen.width, height: height)
                        let layout = BatchCaptionQueuePanelLayout.resolve(
                            container: container,
                            transportFrames: phoneQueueTransportFrames,
                            controlColumnWidth: 0,
                            prefersTrailing: model.editorInterfaceSettings.trackpadToolColumnSide == .left,
                            isCollapsed: batchCaptionQueue.isCollapsed,
                            gap: TaptionPopupMetrics.actionSpacing,
                            minimumTouchHeight: TaptionControlMetrics.minimumTouchTargetHeight
                        )
                        if !layout.frame.isEmpty {
                            BatchCaptionQueuePanelView(
                                coordinator: batchCaptionQueue,
                                collapsedHeight: layout.collapsedHeight,
                                availableHeight: layout.frame.height,
                                availableWidth: layout.frame.width,
                                cutExportIsRunning: collectionCutExport.isRunning,
                                cutExportProgress: collectionCutExport.progress,
                                onCancelCutExport: { collectionCutExport.cancel() },
                                outputIsRunning: collectionQueueOutput.isRunning,
                                outputProgress: collectionQueueOutput.progress,
                                onCancelOutput: { collectionQueueOutput.cancel() }
                            )
                            .frame(width: layout.frame.width, height: layout.frame.height, alignment: .top)
                            .contentShape(Rectangle())
                            .position(x: layout.frame.midX - screen.minX, y: layout.frame.midY - screen.minY)
                        }
                    }
                }
            }
            .onPreferenceChange(PlaybackTransportFramePreferenceKey.self) { frames in
                guard UIDevice.current.userInterfaceIdiom == .phone else { return }
                if phoneQueueTransportFrames != frames { phoneQueueTransportFrames = frames }
            }
            .overlay { batchCaptionQueueImportMenu }
            .overlay { CollectionQueueOutputStatusView(output: collectionQueueOutput) }
    }

    @ViewBuilder
    private var batchCaptionQueueImportMenu: some View {
        if batchCaptionQueue.isImportMenuPresented || batchCaptionQueue.isSourceMenuPresented {
            GeometryReader { proxy in
            ZStack(alignment: ProjectMenuPopupPlacement.alignment) {
                model.editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                EditorTapDismissOverlay(onDismiss: dismissBatchCaptionQueueImportMenu)
                    .ignoresSafeArea()
                ScrollView(.vertical) {
                    BatchCaptionQueueImportMenuView(
                    mode: batchCaptionQueue.isSourceMenuPresented ? .source : .open,
                    cardWidth: ProjectMenuPopupPlacement.cardWidth(containerWidth: proxy.size.width),
                    onOpenFiles: {
                        dismissBatchCaptionQueueImportMenu()
                        guard !batchCaptionQueue.isDocumentLocked else { return }
                        model.presentFilePicker()
                    },
                    onOpenSource: { source in
                        dismissBatchCaptionQueueImportMenu()
                        guard batchCaptionQueue.canEditQueue else { return }
                        switch source {
                        case .photos:
                            Task { @MainActor in
                                guard await model.preparePhotoLibraryVideoImport(),
                                      batchCaptionQueue.canEditQueue else { return }
                                batchCaptionQueue.isPhotosPickerPresented = true
                            }
                        case .files: batchCaptionQueue.pickerPurpose = .files
                        case .folder: batchCaptionQueue.pickerPurpose = .folder
                        }
                    },
                    onChooseQueue: {
                        guard !batchCaptionQueue.isDocumentLocked else { return }
                        batchCaptionQueue.isImportMenuPresented = false
                        batchCaptionQueue.isSourceMenuPresented = true
                    },
                    onCancel: { dismissBatchCaptionQueueImportMenu() }
                )
                .frame(
                    width: ProjectMenuPopupPlacement.cardWidth(containerWidth: proxy.size.width),
                    alignment: .topLeading
                )
                }
                .defaultScrollAnchor(.bottom, for: .alignment)
                .accessibilityIdentifier("scroll.batch_caption_queue.import")
                .frame(width: ProjectMenuPopupPlacement.cardWidth(containerWidth: proxy.size.width),
                       height: max(TaptionControlMetrics.minimumTouchTargetHeight,
                                   proxy.size.height - ProjectMenuPopupPlacement.bottomInset))
                .padding(.leading, ProjectMenuPopupPlacement.leadingInset)
                .padding(.bottom, ProjectMenuPopupPlacement.bottomInset)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Canvas-owned project/output menus use the full container height.
            // Match that bottom anchor before applying their shared menu inset.
            .ignoresSafeArea(.container, edges: .bottom)
            .accessibilityAddTraits(.isModal)
        }
    }

    private func dismissBatchCaptionQueueImportMenu() {
        batchCaptionQueue.isImportMenuPresented = false
        batchCaptionQueue.isSourceMenuPresented = false
    }

    private func configureBatchCaptionQueue() {
        guard batchCaptionQueueAdapter == nil else { return }
        let adapter = BatchCaptionQueueProcessingAdapter(model: model, queue: batchCaptionQueue,
            translationRunner: { request in
                request.providerID == .localLLM
                    ? await batchQueueAITranslationCoordinator.runLocal(request)
                    : await batchQueueTranslationCoordinator.run(request)
            }, translationProgress: { batchQueueTranslationCoordinator.presentation.overallProgress },
            translationCancellation: { batchQueueTranslationCoordinator.cancel() },
            selectTranslationModel: { batchQueueAITranslationCoordinator.selectModel($0) })
        batchCaptionQueueAdapter = adapter
        batchCaptionQueue.runner = { job, item, checkpoint in
            try await adapter.run(job: job, item: item, checkpoint: checkpoint)
        }
        batchCaptionQueue.cancelProcessing = { adapter.cancel() }
        batchCaptionQueue.cancelForegroundPreview = { adapter.cancelForegroundPreview() }
        batchCaptionQueue.canContinueWithoutBackgroundGPU = { adapter.canContinueWithoutBackgroundGPU }
        batchCaptionQueue.canBeginProcessing = {
            !model.autoCaptionMenuRunState.isRunning
                && !model.isSubtitleVideoExportInProgress
                && !backgroundBurnedExportCoordinator.isProjectLocked(model.backgroundBurnedExportProjectIdentifier)
                && !collectionCutExport.isRunning && !collectionQueueOutput.isRunning
        }
        batchCaptionQueue.onStart = { retryFailed in startBatchCaptionQueue(retryFailed: retryFailed) }
        batchCaptionQueue.latestSettings = { currentBatchCaptionQueueSettings() }
        batchCaptionQueue.prepareCollectionTransition = { try await adapter.protectCurrentEditor() }
        batchCaptionQueue.onCollectionProjectsChanged = { entries in model.registerCollectionProjects(entries) }
        model.deleteGroupProjectHandler = { url, jobID, childID, trace in
            guard !collectionCutExport.isRunning, !collectionQueueOutput.isRunning else {
                trace.log("delete_admission", "rejected", fields: ["reason": .string("output_running")])
                throw BatchCaptionQueueError.stageFailed(BatchCaptionQueueStrings.unavailable)
            }
            return try await batchCaptionQueue.deleteCollectionProject(at: url, expectedID: jobID, childID: childID, trace: trace)
        }
        model.openGroupProjectHandler = { url, childID in
            guard !collectionCutExport.isRunning, !collectionQueueOutput.isRunning,
                  batchCaptionQueue.canEditQueue else {
                model.statusMessage = BatchCaptionQueueStrings.unavailable
                return
            }
            await batchCaptionQueue.openCollection(url, selectedItemID: childID)
        }
        batchCaptionQueue.onExportCuts = { scope in
            guard batchCaptionQueue.canEditQueue, batchCaptionQueue.canBeginProcessing(),
                  !collectionCutExport.isRunning, !collectionQueueOutput.isRunning else { return }
            collectionCutExport.pendingScope = scope
            collectionCutExport.pendingPhotosDelivery = false
            batchCaptionQueue.pickerPurpose = .cutOutputFolder
        }
        batchCaptionQueue.onExportCutPhotos = { scope in
            guard batchCaptionQueue.canEditQueue, batchCaptionQueue.canBeginProcessing(),
                  !collectionCutExport.isRunning, !collectionQueueOutput.isRunning else { return }
            let directory = TaptionTemporaryWorkspace.exportDirectory()
                .appendingPathComponent("queue-cut-" + UUID().uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                collectionCutExport.pendingScope = scope
                collectionCutExport.pendingPhotosDelivery = true
                startCollectionCutExport(directory: directory)
            } catch { batchCaptionQueue.message = error.localizedDescription }
        }
        batchCaptionQueue.onExportOutput = { request in
            guard batchCaptionQueue.canEditQueue, batchCaptionQueue.canBeginProcessing(),
                  !collectionCutExport.isRunning, !collectionQueueOutput.isRunning else { return }
            collectionQueueOutput.pendingRequest = request
            if request.destination == .files {
                batchCaptionQueue.pickerPurpose = .queueOutputFolder
            } else {
                startCollectionQueueOutput(directory: nil)
            }
        }
        batchCaptionQueue.outputRun.cancelExport = {
            collectionQueueOutput.cancel()
            collectionCutExport.cancel()
        }
        batchCaptionQueue.outputRun.protectEditorBeforeRegeneration = {
            try await adapter.protectCurrentEditor()
        }
        batchCaptionQueue.outputRun.export = { delivery, completion in
            switch delivery.output {
            case .video(.cutVideo):
                do {
                    let directory = try delivery.directory ?? TaptionTemporaryWorkspace.makeScopedDirectory(
                        in: TaptionTemporaryWorkspace.exportDirectory(), prefix: "queue-cut")
                    collectionCutExport.pendingScope = .individual
                    collectionCutExport.pendingPhotosDelivery = delivery.destination == .photos
                    return startCollectionCutExport(directory: directory, completion: completion)
                } catch {
                    batchCaptionQueue.message = error.localizedDescription
                    completion(.failure(error))
                    return true
                }
            case .srt, .video:
                let kind: CollectionQueueOutputCoordinator.Kind
                switch delivery.output {
                case .srt: kind = .srt
                case .video(.subtitleVideo): kind = .subtitleVideo
                default: kind = .burnedVideo
                }
                collectionQueueOutput.pendingRequest = .init(scope: .individual, kind: kind,
                    destination: delivery.destination)
                return startCollectionQueueOutput(directory: delivery.directory, completion: completion)
            }
        }
        batchCaptionQueue.onRestartItem = { item in
            Task { @MainActor in
                do {
                    guard batchCaptionQueue.canBeginProcessing() else { return }
                    guard batchCaptionQueue.job.collectionFolder != nil else {
                        batchCaptionQueue.pickerPurpose = .collectionFolder
                        return
                    }
                    let input = try await adapter.prepareReanalysis(item, job: batchCaptionQueue.job)
                    guard batchCaptionQueue.isPanelVisible else { return }
                    batchCaptionQueue.restartItem(item.id, editedProject: input.url, inputProofs: input.proofs)
                } catch is CancellationError { }
                catch {
                    guard batchCaptionQueue.isPanelVisible else { return }
                    batchCaptionQueue.message = error.localizedDescription
                }
            }
        }
        batchCaptionQueue.onOpenItem = { item in
            guard item.canOpen || (item.phase == .ready && batchCaptionQueue.canEditQueue),
                  !model.isSubtitleVideoExportInProgress,
                  !backgroundBurnedExportCoordinator.isProjectLocked(model.backgroundBurnedExportProjectIdentifier) else { return }
            adapter.preview(item, job: batchCaptionQueue.job)
        }
    }

    @discardableResult
    private func startCollectionCutExport(directory: URL,
        completion: @escaping BatchCaptionQueueRunCoordinator.Completion = { _ in }) -> Bool {
        guard let adapter = batchCaptionQueueAdapter else { return false }
        let preparationSession = batchCaptionQueue.outputRun.preparationSession
        return collectionCutExport.start(queue: batchCaptionQueue, directory: directory,
            prepare: { try await adapter.prepareCutExport(job: $0, item: $1,
                preparationSession: preparationSession) },
            protectEditor: { try await adapter.protectCurrentEditor() },
            canvas: model.videoCanvasDisplaySettings, completion: completion)
    }

    @discardableResult
    private func startCollectionQueueOutput(directory: URL?,
        completion: @escaping BatchCaptionQueueRunCoordinator.Completion = { _ in }) -> Bool {
        guard let adapter = batchCaptionQueueAdapter else { return false }
        let subtitleOnly = collectionQueueOutput.pendingRequest?.kind != .burnedVideo
        let preparationSession = batchCaptionQueue.outputRun.preparationSession
        return collectionQueueOutput.start(queue: batchCaptionQueue, directory: directory,
            prepare: { try await adapter.prepareCutExport(job: $0, item: $1,
                prefersSubtitleSnapshot: subtitleOnly, preparationSession: preparationSession) },
            prefetch: { job, item in
                preparationSession?.prefetch(itemID: item.id) { [weak adapter, weak preparationSession] in
                    guard let adapter, let preparationSession else { throw CancellationError() }
                    try await adapter.prefetchCutExportSnapshot(job: job, item: item, session: preparationSession)
                }
            },
            protectEditor: { try await adapter.protectCurrentEditor() },
            style: model.subtitleStyleSettings,
            canvas: model.videoCanvasDisplaySettings, completion: completion)
    }

    private func previewFirstQueueVideoIfNeeded() {
        // UITSEAM019: a UI test's staged/preloaded fixture must win over the
        // restored queue's first job; inert without the test-only seam.
        guard !ContentViewModel.shouldSkipQueuePreviewForUITests() else { return }
        guard batchCaptionQueue.isPanelVisible, model.isHomeScreen, batchCaptionQueue.canEditQueue,
              let item = batchCaptionQueue.job.items.first else { return }
        batchCaptionQueueAdapter?.preview(item, job: batchCaptionQueue.job)
    }

    private func startBatchCaptionQueue(retryFailed: Bool = false) {
        guard batchCaptionQueue.outputRun.canStart(queue: batchCaptionQueue, retryFailed: retryFailed),
              !batchCaptionQueue.isRunning, !batchCaptionQueue.isStopping, !batchCaptionQueue.isForegroundOpening,
              !model.autoCaptionMenuRunState.isRunning,
              !model.isSubtitleVideoExportInProgress,
              !backgroundBurnedExportCoordinator.isProjectLocked(model.backgroundBurnedExportProjectIdentifier) else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        cancelNLEClipReorderModeIfNeeded()
        let settings = currentBatchCaptionQueueSettings()
        batchCaptionQueue.outputRun.requestStart(queue: batchCaptionQueue, retryFailed: retryFailed) { retry in
            let run = batchCaptionQueue.outputRun
            batchCaptionQueue.start(settings: run.captionChoice == .regenerate ? settings.enablingCaptionGeneration : settings,
                retryFailed: retry, regenerationInputs: run.regenerationInputs)
        }
    }

    private func currentBatchCaptionQueueSettings() -> BatchCaptionQueueSettings {
        let audio = model.audioEnhancementSessionOwner.featureCoordinator.state
        return BatchCaptionQueueSettings(project: model.currentProjectUserSettingsAsset,
            audioPipeline: audio.pipeline, applyAudioFilter: audio.isApplyRequested,
            translation: model.subtitleTranslationState,
            recognitionModelIDs: model.whisperRecognitionMenuState.modelSelectionOrder,
            usesFullSTT2Comparison: model.whisperRecognitionMenuState.usesFullSTT2Comparison,
            translationLocalModelID: aiTranslationProviderCoordinator.presentation.localModel.selectedModelID,
            wordCorrectionNote: model.wordCorrectionNoteStore.load(),
            autoApplyWordCorrections: SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition)
    }

    private var batchCaptionQueueOverrideMessage: String? {
        guard batchCaptionQueue.isPanelPresentedInEditor, batchCaptionQueue.job.phase != .draft else { return nil }
        let job = batchCaptionQueue.job
        let item = job.items.first { $0.id == batchCaptionQueue.activeItemID }
        let elapsed = batchCaptionQueue.elapsedSeconds
        let remaining = batchCaptionQueue.estimatedRemainingSeconds
        let calculating = appUILocalization.text(BatchCaptionQueueStrings.calculating)
        return appUILocalization.text(BatchCaptionQueueStrings.summaryTemplate, replacements: [
            "{filename}": item?.displayName ?? "",
            "{current}": String(batchCaptionQueue.successfulCount + batchCaptionQueue.failedCount), "{total}": String(batchCaptionQueue.totalCount),
            "{remaining}": String(batchCaptionQueue.remainingCount),
            "{stage}": appUILocalization.text(item?.phase.title ?? (job.phase == .completed
                ? BatchCaptionQueueStrings.completed : BatchCaptionQueueStrings.paused)),
            "{elapsed}": AutoCaptionMenuRunTimingPolicy.formattedElapsedTime(elapsed),
            "{eta}": remaining.map(AutoCaptionMenuRunTimingPolicy.formattedRemainingTime) ?? calculating,
            "{totalEstimate}": remaining.map { AutoCaptionMenuRunTimingPolicy.formattedRemainingTime($0 + elapsed) } ?? calculating
        ])
    }

    private var mainNavigationInteractionBase: some View {
        mainNavigationInteractionBaseUnerased.stackErased()
    }

    private var mainNavigationInteractionBaseUnerased: some View {
        batchCaptionQueueImportBase
                .overlay {
                    if let presentation = model.nleClipTransitionEditPresentation {
                        ClipTransitionEditorView(
                            presentation: presentation,
                            previewPlayer: model.player,
                            previewIsPlaying: model.isPlaying,
                            onSetEffect: model.setNLEClipTransitionEffect,
                            onSetDurationSeconds: model.setNLEClipTransitionDuration,
                            onSetAudioEnabled: model.setNLEClipTransitionAudioEnabled,
                            onSetAlignment: model.setNLEClipTransitionAlignment,
                            onSetSidesLinked: model.setNLEClipTransitionSidesLinked,
                            onSetSideFrames: {
                                model.setNLEClipTransitionSideFrames(
                                    $0,
                                    frames: $1
                                )
                            },
                            onSetEffectParameter: {
                                model.setNLEClipTransitionEffectParameter(
                                    key: $0,
                                    value: $1
                                )
                            },
                            onSetPreviewPlaying:
                                model.setNLEClipTransitionPreviewPlaying,
                            onSetPreviewProgress:
                                model.setNLEClipTransitionPreviewProgress,
                            onCancel: model.cancelNLEClipTransitionEdit,
                            onApply: model.applyNLEClipTransitionEdit
                        )
                        .zIndex(1_000)
                    }
                }
                .photosPicker(
                    isPresented: model.previewMode ? .constant(false) : $isPhotoVideoPickerPresented,
                    selection: $selectedPhotoVideoItems,
                    matching: .videos,
                    photoLibrary: .shared()
                )
                .onChange(of: selectedPhotoVideoItems) { _, items in
                    handlePhotoVideoSelection(items)
                }
                .onAppear {
                    handleOnAppear()
                }
                .onChange(of: model.metadataRequestID) { _, _ in
                    model.inspectAnalysisResumeCheckpointForLoadedMedia()
                }
                .onChange(of: model.editorInterfaceSettings.voiceInputLocaleIdentifier) { _, _ in
                    applyAppUILanguage(currentAppLanguage)
                }
                .onChange(of: scenePhase) { _, nextPhase in
                    if nextPhase == .background {
                        batchCaptionQueue.applicationDidEnterBackground()
                        Task {
                            await backgroundBurnedExportCoordinator
                                .applicationDidEnterBackground()
                        }
                    } else if nextPhase == .active {
                        model.pruneUnavailableRecentProjects(reason: "scene_active")
                        batchCaptionQueue.applicationWillEnterForeground()
                        Task {
                            await backgroundBurnedExportCoordinator
                                .applicationWillEnterForeground()
                        }
                    }
                    AppForegroundState.shared.update(
                        isActive: nextPhase == .active,
                        isBackground: nextPhase == .background
                    )
                    // `.inactive` (Control Center, notification shade) is
                    // still foreground and may use the GPU; only a real
                    // background switches clip analysis to CPU-only Vision.
                    model.setVideoClipAnalysisBackgroundSafeComputePreferred(
                        nextPhase == .background
                    )
                    if nextPhase != .active {
                        cancelNLEClipReorderModeIfNeeded()
                    }
                    let continuedAnalysisCoordinator = ContinuedAnalysisTaskCoordinator.shared
                    continuedAnalysisCoordinator.handleScenePhaseChanged(
                        isActive: nextPhase == .active,
                        isBackground: nextPhase == .background
                    )
                    if nextPhase == .active {
                        model.handleForegroundReturnAutoResumeIfNeeded(
                            translationCoordinator: subtitleTranslationCoordinator
                        )
                    }
                    if ProcessInfo.processInfo.environment[
                        "TAPTION_BACKGROUND_ANALYSIS_PROOF"
                    ] == "1"
                        || continuedAnalysisCoordinator.isActive
                        || continuedAnalysisCoordinator.hasExpiredBackgroundContinuation {
                        model.logAutomation(
                            "continued_analysis_scene_phase_changed",
                            fields: [
                                "scene_phase": .string(String(describing: nextPhase)),
                                "continued_analysis_active": .bool(
                                    continuedAnalysisCoordinator.isActive
                                ),
                                "background_continuation_expired": .bool(
                                    continuedAnalysisCoordinator.hasExpiredBackgroundContinuation
                                )
                            ]
                        )
                    }
                    guard nextPhase == .background else { return }
                    if continuedAnalysisCoordinator.hasExpiredBackgroundContinuation {
                        model.handleContinuedAnalysisBackgroundPause(
                            translationCoordinator: subtitleTranslationCoordinator
                        )
                    }
                    InteractionDiagnosticsLogger.shared.flush()
                    model.prepareForBackgroundEnergySaving()
                }
    }

    private var mainNavigationNotificationBase: some View {
        mainNavigationNotificationBaseUnerased.stackErased()
    }

    private var mainNavigationNotificationBaseUnerased: some View {
        mainNavigationInteractionBase
                #if TAPTION_TESTS_APP
                .onReceive(
                    NotificationCenter.default.publisher(
                        for: .betaDeviceTestBackgroundTranslationRequested
                    )
                ) { _ in
                    guard ProcessInfo.processInfo.environment[
                        "TAPTION_BACKGROUND_ANALYSIS_COMPONENT"
                    ] == "translation" else { return }
                    let sourceLanguage = SubtitleSourceLanguageProvenance(
                        languageTag: "ko",
                        origin: .recognitionMetadata
                    )
                    let targetTag = "en"
                    model.setSubtitleTranslationEnabled(true)
                    _ = model.addSubtitleTranslationTarget(targetTag)
                    let state = model.subtitleTranslationState
                    let request = SubtitleTranslationRunRequest(
                        sourceSegments: model.subtitles,
                        sourceRevision: model.subtitleSourceRevision,
                        sourceLanguage: sourceLanguage,
                        targetLanguageTags: [targetTag],
                        outputStyle: state.outputStyle,
                        providerID: state.providerID
                    )
                    guard request.validationError() == nil else {
                        model.betaDeviceTestAccessibilityStatus =
                            "translation_background_failed_request"
                        return
                    }
                    Task { @MainActor in
                        let result = await subtitleTranslationCoordinator.run(request)
                        guard subtitleTranslationCoordinator.presentation.generationID
                            == result.generationID,
                            subtitleTranslationCoordinator.presentation.phase != .cancelled,
                            model.installSubtitleTranslationRunResult(result) else {
                            model.betaDeviceTestAccessibilityStatus =
                                "translation_background_failed_result"
                            return
                        }
                        model.betaDeviceTestAccessibilityStatus =
                            "translation_background_completed"
                    }
                }
                .onChange(of: subtitleTranslationCoordinator.presentation.phase) {
                    _, phase in
                    guard ProcessInfo.processInfo.environment[
                        "TAPTION_BACKGROUND_ANALYSIS_COMPONENT"
                    ] == "translation" else { return }
                    switch phase {
                    case .translating:
                        model.betaDeviceTestAccessibilityStatus =
                            "translation_background_started"
                    case .cancelled, .failed(_):
                        model.betaDeviceTestAccessibilityStatus =
                            "translation_background_failed_terminal"
                    case .idle, .loadingLanguages, .completed:
                        break
                    }
                }
                #endif
                .onReceive(
                    NotificationCenter.default.publisher(
                        for: .taptionContinuedAnalysisExpired
                    )
                ) { _ in
                    model.handleContinuedAnalysisBackgroundPause(
                        translationCoordinator: subtitleTranslationCoordinator
                    )
                }
                // Owner (07-26): the subtitle editor row's speaker badge picker
                // publishes its selection over a typed notification (the row
                // cannot reach the model through the panel's concurrently
                // owned callback signature). Apply it through the direct
                // single-row speaker setter, which records undo and never
                // touches subtitle timing, text or row count.
                .onReceive(
                    NotificationCenter.default.publisher(
                        for: SubtitleRowSpeakerAssignmentNotification.name
                    )
                ) { notification in
                    guard let payload = SubtitleRowSpeakerAssignmentNotification.payload(
                        from: notification.userInfo
                    ) else { return }
                    model.assignSpeaker(
                        payload.speakerID,
                        to: payload.segmentID,
                        lineIndex: payload.lineIndex,
                        lineCount: payload.lineCount
                    )
                }
                // JAM1125A01: typing-effect commands from a timeline segment's
                // typewriter icon.
                .onReceive(
                    NotificationCenter.default.publisher(
                        for: SubtitleTypingEffectCommandNotification.name
                    )
                ) { notification in
                    guard !batchCaptionQueue.isForegroundDocumentLocked,
                          let payload = SubtitleTypingEffectCommandNotification.payload(
                              from: notification.userInfo
                          ) else { return }
                    switch payload.command {
                    case .setEnabled(let enabled):
                        model.setSubtitleTypingEffect(enabled, for: payload.segmentID)
                    case .setSpeed(let speed):
                        model.setSubtitleTypingEffectSpeed(speed)
                    }
                }
                .onDisappear {
                    cancelNLEClipReorderModeIfNeeded()
                    subtitleTranslationCoordinator.cancel()
                    model.tearDownPlaybackObservers()
                }
    }

    private var mainNavigationStack: some View {
        NavigationStack {
            #if TAPTION_TESTS_APP
            // Keep the test-only sheet/marker wrappers from expanding the
            // editor's already large navigation content type at startup.
            AnyView(mainNavigationNotificationBase)
                .modifier(HelpScreenshotScenarioMarkerModifier())
                // DEX-175: owner-free launch autorun for the Test Console. On an
                // internal test build with `TAPTION_TEST_CONSOLE_AUTORUN` set,
                // this presents the real console sheet (and optionally runs one
                // plan) without an owner tap.
                .modifier(TestConsoleAutorunModifier(channel: model.appEnvironment.channel))
                // Q12 = A: seed the batch caption queue from the runner's staged
                // fixture so a physical-device queue test has rows to assert on.
                .task { await seedBatchCaptionQueueFromStagedFixturesIfRequested() }
            #else
            mainNavigationNotificationBase
            #endif
        }
    }

    #if TAPTION_TESTS_APP
    /// Q12 = A: physical-device batch-caption-queue seam.
    ///
    /// A device XCUITest cannot reach the repository: `#filePath` resolves to a
    /// Mac path that does not exist on the iPad, which is why every
    /// `...OnSimulator` queue test skips there and the queue panel had no
    /// device gate at all. The queue is therefore seeded from files the runner
    /// staged into the container (`Scripts/run_queue_device_test.sh`,
    /// `Documents/test`), and the names arrive through the environment so the
    /// test and the staged tree cannot drift apart.
    ///
    /// Compiled only into the `Taption Tests` host; the shipping app never
    /// contains this code.
    @MainActor
    private func seedBatchCaptionQueueFromStagedFixturesIfRequested() async {
        let environment = ProcessInfo.processInfo.environment
        guard let rawNames = environment["TAPTION_QUEUE_SEED_STAGED_FILES"],
              !rawNames.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        let directory = environment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] ?? "Documents/test"
        guard let documents = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else { return }
        let relativeDirectory = directory.hasPrefix("Documents/")
            ? String(directory.dropFirst("Documents/".count))
            : directory
        let stagedDirectory = documents.appendingPathComponent(
            relativeDirectory,
            isDirectory: true
        )

        var urls: [URL] = []
        for rawName in rawNames.split(separator: ",") {
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let url = stagedDirectory.appendingPathComponent(name, isDirectory: false)
            guard FileManager.default.fileExists(atPath: url.path) else {
                // Fail loudly in the proof log instead of silently seeding a
                // shorter queue, which would turn a staging bug into a
                // mysterious assertion failure on the row count.
                model.betaDeviceTestAccessibilityStatus = "queue_seed_missing_\(name)"
                return
            }
            urls.append(url)
        }
        guard !urls.isEmpty else { return }

        model.betaDeviceTestAccessibilityStatus = "queue_seed_requested_\(urls.count)"
        await batchCaptionQueue.addFiles(urls)
        model.betaDeviceTestAccessibilityStatus =
            "queue_seed_completed_\(batchCaptionQueue.job.items.count)"
    }
    #endif

    private var localizedMainNavigationStack: some View {
        mainNavigationStack
            .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
            // Presentation modifiers attached outside `mainViewContent`
            // (including the chapter list overlay) must receive the same
            // selected interface language as the editor itself.
            .environment(\.appUILocalization, appUILocalization)
            .environment(\.subtitleBulkTextEdit, SubtitleBulkTextEditBridge(
                model: model,
                isLocked: { batchCaptionQueue.isForegroundDocumentLocked }
            ))
            .environment(\.subtitleBulkSpeakerEdit, SubtitleBulkSpeakerEditBridge(
                model: model,
                isLocked: { batchCaptionQueue.isForegroundDocumentLocked }
            ))
            .environment(\.soundEventAudioSource, SoundEventAudioSourceBridge(model: model))
            .environment(\.proposedChapterMarkers, ProposedChapterMarkerBridge(
                model: model,
                isLocked: { batchCaptionQueue.isForegroundDocumentLocked }
            ))
            .environment(\.subtitleTranslationReview, SubtitleTranslationReviewBridge(
                projectURL: model.loadedAISSProjectURL
            ) { [weak model] track in
                guard let model, !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.replaceReviewedSubtitleTranslationTrack(track)
            })
            .environment(\.locale, Locale(identifier: currentAppLanguage.id))
            .onChange(of: currentNLEClipReorderDocumentIdentity) { _, currentIdentity in
                guard let snapshot = clipReorderModeCoordinator.documentSnapshot,
                      currentIdentity != snapshot.documentIdentity else { return }
                cancelNLEClipReorderModeIfNeeded()
            }
            .onChange(of: model.nleTimelineClipsRevision) { _, _ in
                guard clipReorderModeCoordinator.presentation.isActive,
                      let expectedRevision = clipReorderModeCoordinator.expectedTimelineRevision else {
                    return
                }
                guard model.nleTimelineClipsRevision != expectedRevision else { return }
                cancelNLEClipReorderModeIfNeeded()
            }
            .onChange(of: model.subtitleSourceRevision) { _, currentRevision in
                guard clipReorderModeCoordinator.presentation.isActive,
                      let expectedRevision =
                        clipReorderModeCoordinator.expectedSubtitleSourceRevision,
                      currentRevision != expectedRevision else {
                    return
                }
                cancelNLEClipReorderModeIfNeeded()
            }
            .onChange(of: model.nleRuntimeMediaRevision) { _, _ in
                refreshNLEClipReorderThumbnailsIfNeeded()
            }
            .onChange(of: model.subtitleTranslationPresentationRevision) { _, _ in
                refreshNLEClipReorderThumbnailsIfNeeded()
            }
    }

    private var decoratedMainNavigationStack: some View {
        localizedMainNavigationStack
            // STKOVL1129: these overlays are built in their own later body
            // pass. Built here, each one's value (with its copied settings
            // and localization) sat in this getter's frame while the editor
            // below was still being built, and the Release app overflowed the
            // device main stack (`check_release_stack.sh`, 896 KB).
            .stackDeferredOverlay { AnyView(projectBrowserOverlay) }
            .stackDeferredOverlay { AnyView(projectExportPopupOverlay) }
            .stackDeferredOverlay { AnyView(finalierMediaRelinkOverlay) }
            .stackDeferredOverlay { AnyView(finalierMediaManagerOverlay) }
            .stackDeferredOverlay { AnyView(reviewPackageOverlay) }
            .stackDeferredOverlay { AnyView(speechCleanupOverlay) }
            .stackDeferredOverlay { AnyView(avatarPackManagerOverlay) }
            .overlay { chapterMarkerMemoPopupOverlay }
            .stackDeferredOverlay { AnyView(subtitleDamageRepairPopupOverlay) }
            // `TGL8S4M2Q7`: every shipping SwiftUI Toggle inherits the same
            // 44x24 settings-switch visual unless a platform-owned surface
            // explicitly opts out in its own host.
            .toggleStyle(.taptionStandard)
            .background {
                ZStack {
                    Color.clear
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .translationTask(appUITranslationConfiguration) { session in
                            await translateMissingAppUIStrings(with: session)
                        }
                    Color.clear
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .translationTask(
                            subtitleTranslationCoordinator.translationConfiguration
                        ) { session in
                            await subtitleTranslationCoordinator.consumeTranslationSession(
                                session
                            )
                        }
                    Color.clear
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .translationTask(batchQueueTranslationCoordinator.translationConfiguration) { session in
                            await batchQueueTranslationCoordinator.consumeTranslationSession(session)
                        }
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .taptionAdaptiveEditorPresentationQualityDidChange
                )
            ) { _ in
                adaptivePresentationQualityRevision &+= 1
            }
    }

    var body: some View {
        let _ = adaptivePresentationQualityRevision
        #if DEBUG
        let _ = NLEReactiveBodyInstrumentationPolicy.logReactiveBodyEval(
            surface: "contentView",
            playbackClockIsPlaying: model.isPlaying
        )
        #endif
        decoratedMainNavigationStack
            // JAM1125A01 + EMPHDS1213: typing effect and emphasis for the
            // editor rows, timeline and player overlay, in one modifier.
            .modifier(SubtitleTextLayersEnvironment(
                typingEffect: model.subtitleTypingEffect,
                emphasis: model.subtitleEmphasis
            ))
            .taptionPopupMenu(title: appUILocalization.text(BatchCaptionQueueStrings.captionChoiceTitle),
                systemImage: "captions.bubble",
                isPresented: Binding(get: { captionOutputChoice.isPresented }, set: { presented in
                    if !presented {
                        Task { @MainActor in
                            if captionOutputChoice.isPresented { captionOutputChoice.cancel() }
                        }
                    }
                }), identifier: "caption_output.choice", anchorsToSource: false) {
                    SubtitleVideoCaptionChoiceMenu(isQueue: false, choose: captionOutputChoice.choose,
                        cancel: captionOutputChoice.cancel)
                        .environment(\.appUILocalization, appUILocalization)
                        .environment(\.editorInterfaceSettings, model.editorInterfaceSettings)
                }
            .onChange(of: model.selectedVideoURL) { _, _ in captionOutputChoice.cancel() }
            .onChange(of: model.loadedAISSProjectURL) { _, _ in captionOutputChoice.cancel() }
            .onChange(of: model.isHomeScreen) { _, home in if home { captionOutputChoice.cancel() } }
            .onDisappear { captionOutputChoice.cancel() }
            .onOpenURL(perform: openExternalDocument)
            .sheet(isPresented: $showHomeAISettings) {
                NavigationStack {
                    EditorAgentConnectionView(dispatch: { _, _ in false })
                        .environment(\.appUILocalization, appUILocalization)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(appUILocalization.text(AppUIStrings.commonCancelTitle)) {
                                    showHomeAISettings = false
                                }
                            }
                        }
                }
            }
            .sheet(isPresented: Binding(
                get: { srtDocumentPreview.session != nil },
                set: { if !$0 { srtDocumentPreview.close() } }
            )) {
                SRTDocumentPreviewView(coordinator: srtDocumentPreview,
                    palette: model.editorInterfaceSettings.palette)
                    .environment(\.appUILocalization, appUILocalization)
            }
    }

    private func applyAppUILanguage(_ language: HelpLanguage) {
        let cached = appUIAutomaticTranslations[language]
            ?? AppLanguageTranslationCache.load(language: language)
        appUIAutomaticTranslations[language] = cached
        let localization = AppUILocalization(
            language: language,
            automaticTranslations: cached
        )
        appUILocalization = localization
        ContinuedAnalysisTaskCoordinator.shared.updateLocalization(localization)

        let requests = AppLanguageCatalog.automaticTranslationRequests(
            for: language,
            excluding: Set(cached.keys)
        )
        guard language != .english, !requests.isEmpty,
              srtDocumentPreview.session == nil else {
            pendingAppUITranslationLanguage = nil
            appUITranslationConfiguration = nil
            return
        }

        pendingAppUITranslationLanguage = language
        appUITranslationConfiguration = TranslationSession.Configuration(
            source: HelpLanguage.english.localeLanguage,
            target: language.localeLanguage
        )
    }

    private func translateMissingAppUIStrings(
        with session: TranslationSession
    ) async {
        guard let language = pendingAppUITranslationLanguage else { return }
        var values = appUIAutomaticTranslations[language]
            ?? AppLanguageTranslationCache.load(language: language)
        let pending = AppLanguageCatalog.automaticTranslationRequests(
            for: language,
            excluding: Set(values.keys)
        )
        guard !pending.isEmpty else {
            pendingAppUITranslationLanguage = nil
            appUITranslationConfiguration = nil
            return
        }

        do {
            let batchSize = 100
            var startIndex = 0
            while startIndex < pending.count {
                guard pendingAppUITranslationLanguage == language else { return }
                let endIndex = min(startIndex + batchSize, pending.count)
                let batch = pending[startIndex..<endIndex]
                // Placeholder guard: `{value1}`-style template tokens are masked
                // with untranslatable sentinels before translation and restored
                // afterwards, so the translator can never localize the token
                // itself (the cached `{값1}` bug). A damaged restoration is
                // skipped entirely — English fallback, nothing cached.
                let sourceTextByVariable = Dictionary(
                    batch.map { ($0.variable, $0.sourceText) },
                    uniquingKeysWith: { first, _ in first }
                )
                let requests = batch.map {
                    TranslationSession.Request(
                        sourceText: AppLanguageTranslationPlaceholderGuard
                            .maskedSourceText($0.sourceText),
                        clientIdentifier: $0.variable
                    )
                }
                let responses = try await session.translations(from: requests)
                for response in responses {
                    guard let variable = response.clientIdentifier,
                          let sourceText = sourceTextByVariable[variable],
                          let restored = AppLanguageTranslationPlaceholderGuard
                            .restoredTranslation(
                                response.targetText,
                                source: sourceText
                            ),
                          !restored.trimmingCharacters(
                            in: .whitespacesAndNewlines
                          ).isEmpty else {
                        continue
                    }
                    values[variable] = restored
                }
                startIndex = endIndex
            }

            appUIAutomaticTranslations[language] = values
            AppLanguageTranslationCache.store(values, language: language)
            if currentAppLanguage == language {
                appUILocalization = AppUILocalization(
                    language: language,
                    automaticTranslations: values
                )
            }
        } catch {
            // English remains visible when an on-device language pack is
            // unavailable or translation fails. A later language application
            // retries only the still-missing catalog entries.
        }

        if pendingAppUITranslationLanguage == language {
            pendingAppUITranslationLanguage = nil
            appUITranslationConfiguration = nil
        }
    }

    private func presentHelp() {
        model.openHelp()
        isHelpPresented = true
    }

    private func presentSubtitleTranslationSRTExporter() {
        var scopedDirectory: URL?
        do {
            let plans = try model.subtitleTranslationSRTPlans(
                displayLocaleIdentifier: currentAppLanguage.rawValue
            )
            let exportRoot = TaptionTemporaryWorkspace.exportDirectory()
            let preparedParent = try TaptionTemporaryWorkspace.makeScopedDirectory(
                in: exportRoot,
                prefix: "SubtitleTranslation"
            )
            scopedDirectory = preparedParent
            let filesDirectory = preparedParent.appendingPathComponent(
                "files",
                isDirectory: true
            )
            let fileURLs = try SubtitleTranslationSRTExporter.writeIndividualFilesAtomically(
                plans,
                to: filesDirectory
            )
            translationSRTExportPreparedRootURL = preparedParent
            translationSRTExportPreparedURLs = fileURLs
            isTranslationSRTExportPresented = true
        } catch {
            if let scopedDirectory {
                try? FileManager.default.removeItem(at: scopedDirectory)
            }
            translationSRTExportPreparedRootURL = nil
            translationSRTExportPreparedURLs = []
            isTranslationSRTExportPresented = false
            model.logAutomation(
                "subtitle_translation_srt_export_failed",
                fields: [
                    "reason": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
            model.statusMessage = AppUIStrings.autoCaptionRunFailedReason
        }
    }

    private func removeStaleSubtitleTranslationSRTExports() {
        guard translationSRTExportPreparedURLs.isEmpty else { return }
        let exportRoot = TaptionTemporaryWorkspace.exportDirectory()
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: exportRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for url in contents where url.lastPathComponent.hasPrefix(
            "SubtitleTranslation-"
        ) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    @ViewBuilder
    private var translationSRTExportPickerSheet: some View {
        if !translationSRTExportPreparedURLs.isEmpty {
            let stagedURLs = translationSRTExportPreparedURLs
            let stagedRootURL = translationSRTExportPreparedRootURL
            TranslationSRTExportPickerView(
                exportURLs: stagedURLs,
                onCompletion: { result in
                    translationSRTExportPreparedURLs = []
                    translationSRTExportPreparedRootURL = nil
                    isTranslationSRTExportPresented = false
                    if let stagedRootURL {
                        try? FileManager.default.removeItem(at: stagedRootURL)
                    }
                    switch result {
                    case .success:
                        model.noteSubtitleTranslationSRTExportSaved(
                            fileCount: stagedURLs.count,
                            filenames: stagedURLs.map(\.lastPathComponent)
                        )
                    case .failure(let error):
                        let cocoaError = error as NSError
                        if cocoaError.domain != NSCocoaErrorDomain
                            || cocoaError.code != CocoaError.Code.userCancelled.rawValue {
                            model.logAutomation(
                                "subtitle_translation_srt_export_failed",
                                fields: [
                                    "reason": .string(error.localizedDescription),
                                    "status": .string("failed")
                                ]
                            )
                            model.statusMessage = AppUIStrings.autoCaptionRunFailedReason
                        }
                    }
                }
            )
        }
    }

    private func presentForcedHelpIfNeeded() {
        guard forceHelpScreen, !didForceHelpPresentation else { return }
        didForceHelpPresentation = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            presentHelp()
        }
    }

    // This bridge constructs the editor's intentionally broad dependency
    // surface. Debug device builds otherwise reserve an oversized unoptimized
    // stack frame while SwiftUI is already evaluating its AttributeGraph,
    // which can trip the iPad main-thread guard page before the editor appears.
    // Keep this one construction boundary optimized; behavior and view identity
    // remain unchanged.
    @_optimize(speed)
    private var editorCanvasView: some View {
        let timelineSnapshot = model.subtitleTimingPreviewTimelineCache
            ?? model.nleClipTransitionResizePreviewTimelineCache
            ?? model.timelineDerivedState()
        let subtitleTimingPreview = model.subtitleTimingPreviewPresentation
        let presentedCanvasVideoState: VideoPresentationState = {
            guard let subtitleTimingPreview else {
                return model.canvasVideoState
            }
            var state = model.canvasVideoState
            let translatedFrame = min(
                max(0, subtitleTimingPreview.totalFrames - 1),
                max(
                    0,
                    state.currentFrame
                        + subtitleTimingPreview.leadingTranslationFrames
                )
            )
            state.currentFrame = translatedFrame
            state.currentTime = FrameClockSync.time(
                for: translatedFrame,
                fps: state.normalizedFPS
            )
            state.totalFrames = max(
                state.totalFrames,
                subtitleTimingPreview.totalFrames
            )
            state.duration = FrameClockSync.time(
                for: state.totalFrames,
                fps: state.normalizedFPS
            )
            return state
        }()
        // A time-edit draft intentionally leaves the canonical subtitle
        // revision untouched until Apply. Retained timeline/transcript
        // surfaces key their materialized rows by this presentation token, so
        // give the live draft its own fingerprint instead of letting them
        // reuse the pre-popup rows while the preview array changes.
        let rawSubtitlePresentationRevision =
            model.subtitleTimingPreviewTimelineCache?.signature.sourceFingerprint
            ?? model.subtitleTranslationPresentationRevision
            ?? model.subtitleSourceRevision
        let baseSubtitlePresentationRevision =
            model.drawnTimelineSubtitlePresentationRevision(
                baseRevision: rawSubtitlePresentationRevision,
                hasTimingPreview: subtitleTimingPreview != nil
            )
        let voiceSpeechSession = model.voiceInputSpeechSessionState
        let presentsVoiceTranscript = voiceSpeechSession?.presentsTranscriptInEditor == true
        let voiceTranscriptSegmentID = presentsVoiceTranscript
            ? voiceSpeechSession?.segmentID
            : nil
        let voiceTranscript = presentsVoiceTranscript
            ? voiceSpeechSession?.transcript
            : nil
        let subtitlePresentationRevision: Int
        let presentedEditorSubtitles: [SubtitleSegment]
        let presentedEditorPanelSubtitles: [SubtitleSegment]
        let presentedTimelineSubtitles: [SubtitleSegment]
        let presentedTimelineSubtitleFrameIndex: FrameClockSegmentIndex
        let canonicalEditorPanelSubtitles = model.editorPanelSubtitles(using: timelineSnapshot)
        let editorRowsForPresentation = subtitleTimingPreview == nil
            ? model.timelineSubtitlesOnDrawnTimeline
            : (subtitleTimingPreview?.projectedSubtitles ?? timelineSnapshot.editorSubtitles)
        let translatedEditorSubtitles = model.subtitlesApplyingPreparedBilingualTrack(
            editorRowsForPresentation
        )
        let translatedEditorPanelSubtitles = model.subtitlesApplyingPreparedBilingualTrack(
            canonicalEditorPanelSubtitles
        )
        // The drawn rows, not the stored ones (FEAT-027). Everything this canvas
        // draws sits on the drawn timeline — the clips are projected, the
        // waveform is projected, the length is the drawn one — so a row left at
        // stored time would sit under footage that is no longer there. A timing
        // preview is its own transient timeline and keeps its own rows.
        let timelineRowsForPresentation = subtitleTimingPreview == nil
            ? model.timelineSubtitlesOnDrawnTimeline
            : (subtitleTimingPreview?.projectedSubtitles ?? timelineSnapshot.timelineSubtitles)
        let translatedTimelineSubtitles = model.subtitlesApplyingPreparedBilingualTrack(
            timelineRowsForPresentation
        )
        let translatedTimelineSubtitleFrameIndex =
            model.subtitleTranslationPresentationRevision == nil
            ? (subtitleTimingPreview == nil
                ? model.timelineSubtitleFrameIndexOnDrawnTimeline
                : timelineSnapshot.timelineSubtitleFrameIndex)
            : FrameClockSegmentIndex(
                subtitles: translatedTimelineSubtitles,
                fps: model.canvasVideoState.normalizedFPS
            )
        if let voiceTranscriptSegmentID,
           let voiceTranscript,
           let voiceSpeechSession {
            subtitlePresentationRevision = baseSubtitlePresentationRevision
                &* 1_000_003
                &+ voiceSpeechSession.transcriptPresentationRevision
                &+ 1
            presentedEditorSubtitles = translatedEditorSubtitles.map { segment in
                segment.id == voiceTranscriptSegmentID
                    ? segment.updatingText(voiceTranscript)
                    : segment
            }
            presentedEditorPanelSubtitles = translatedEditorPanelSubtitles.map { segment in
                segment.id == voiceTranscriptSegmentID
                    ? segment.updatingText(voiceTranscript)
                    : segment
            }
            presentedTimelineSubtitles = translatedTimelineSubtitles.map { segment in
                segment.id == voiceTranscriptSegmentID
                    ? segment.updatingText(voiceTranscript)
                    : segment
            }
            presentedTimelineSubtitleFrameIndex =
                translatedTimelineSubtitleFrameIndex.replacingText(
                    segmentID: voiceTranscriptSegmentID,
                    with: voiceTranscript
                ) ?? translatedTimelineSubtitleFrameIndex
        } else {
            subtitlePresentationRevision = baseSubtitlePresentationRevision
            presentedEditorSubtitles = translatedEditorSubtitles
            presentedEditorPanelSubtitles = translatedEditorPanelSubtitles
            presentedTimelineSubtitles = translatedTimelineSubtitles
            presentedTimelineSubtitleFrameIndex = translatedTimelineSubtitleFrameIndex
        }
        let hasTransientSubtitlePresentation =
            model.subtitleTimingPreviewTimelineCache != nil
            || model.subtitleTranslationPresentationRevision != nil
            || presentsVoiceTranscript
        let activeSubtitleID = subtitleTimingPreview == nil
            ? model.activeSubtitleID(using: timelineSnapshot)
            : PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: presentedTimelineSubtitleFrameIndex,
                currentFrame: presentedCanvasVideoState.currentFrame,
                selectedSubtitleID: model.selectedSubtitleID,
                isPlaying: model.playbackVisualIsPlaying
            )
        let canonicalActiveSubtitleText = model.activeSubtitleText(
            using: timelineSnapshot,
            activeSubtitleID: activeSubtitleID
        )
        let canonicalActiveSubtitleSegment = model.activeSubtitleSegment(
            using: timelineSnapshot,
            activeSubtitleID: activeSubtitleID
        )
        let activeSubtitleSegment: SubtitleSegment?
        let activeSubtitleText: String
        if let voiceTranscriptSegmentID,
           let voiceTranscript,
           canonicalActiveSubtitleSegment?.id == voiceTranscriptSegmentID,
           let canonicalActiveSubtitleSegment {
            let presentedSegment = canonicalActiveSubtitleSegment.updatingText(voiceTranscript)
            activeSubtitleSegment = presentedSegment
            activeSubtitleText = SubtitleLineDisplayPolicy.activeSubtitleText(for: presentedSegment)
        } else if let translatedActive = presentedTimelineSubtitles.first(where: {
            $0.id == activeSubtitleID
        }) {
            activeSubtitleSegment = translatedActive
            activeSubtitleText = SubtitleLineDisplayPolicy.activeSubtitleText(
                for: translatedActive
            )
        } else {
            activeSubtitleSegment = canonicalActiveSubtitleSegment
            activeSubtitleText = canonicalActiveSubtitleText
        }
        // The drawn clips, not the stored ones (FEAT-027). Everything this canvas
        // draws — the clip strip, the viewport, the transition projection — is on
        // the drawn timeline, where a hidden clip takes no width. Identical to the
        // stored clips while nothing is deleted.
        let presentedNLEClips = subtitleTimingPreview?.clips ?? model.nleTimelineDrawnClips
        let presentedWaveformSpeechRanges = subtitleTimingPreview?.speechRanges
            ?? model.waveformSpeechRangesOnDrawnTimeline
        let presentedCutBoundaryCandidates = subtitleTimingPreview?.cutBoundaryCandidates
            ?? model.timelineCutBoundaryCandidates
        let presentedTimelineMarkers = subtitleTimingPreview?.markers
            ?? model.timelineMarkers.markers
        let presentedNLETimelineRevision = subtitleTimingPreview.map {
            model.nleTimelineClipsRevision &* 1_000_003 &+ $0.revision
        } ?? model.nleTimelineClipsRevision
        let previewClipTransitions =
            model.nleClipTransitionResizePreviewTransitions
            ?? model.nleClipTransitionPreviewTransitions
        let activeClipTransitionProjection: NLEClipTransitionProjectionSnapshot
        if previewClipTransitions != nil || subtitleTimingPreview != nil {
            activeClipTransitionProjection =
                NLEClipTransitionProjectionSnapshotResolver.resolve(
                    clips: presentedNLEClips,
                    transitions: previewClipTransitions ?? model.nleClipTransitions,
                    detailsByPair:
                        model.nleClipTransitionPreviewDetailsByPair
                            ?? model.nleClipTransitionDetailsByPair,
                    topologyRevision: presentedNLETimelineRevision,
                    transitionRevision: model.nleClipTransitionsRevision
                )
        } else if let cached = model.nleClipTransitionDrawnProjectionSnapshot
            ?? model.nleClipTransitionProjectionSnapshot {
            // The model publishes these snapshots in the same didSet callback as
            // either revision. Reuse the drawn one directly so an unrelated
            // 240 Hz playhead/body update never fingerprints the complete clip
            // list. The stored one is only a fallback for the frame where the
            // coordinator has not published the drawn one yet; it is the same
            // snapshot while nothing is hidden.
            activeClipTransitionProjection = cached
        } else {
            // No transitions at all, so the model caches no snapshot and this is
            // the path a hard-cut timeline takes. It has to resolve from the
            // *drawn* clips: `NLEClipTransitionStripProjection` rewrites every
            // block's frames from `projection.clips`, so a projection built from
            // the stored clips would put a surviving clip back at its stored
            // start. On a compressed timeline that draws a hole exactly the
            // width of the hidden clip, and the hidden-clip chip — which sits on
            // the join the delete created — ends up pointing at nothing.
            activeClipTransitionProjection =
                NLEClipTransitionProjectionSnapshotResolver.resolve(
                    clips: presentedNLEClips,
                    transitions: model.nleClipTransitions,
                    detailsByPair: model.nleClipTransitionDetailsByPair,
                    topologyRevision: presentedNLETimelineRevision,
                transitionRevision: model.nleClipTransitionsRevision
                )
        }
        let activeClipTransitions = activeClipTransitionProjection.transitions

        return EditorCanvasView(
            playTimePublisher: model.playTimePublisher,
            committedSubtitlePresentationCoordinator:
                model.committedSubtitlePresentationCoordinator,
            statusMessageStore: model.statusMessageStore,
            statusMessageOverride: batchCaptionQueueOverrideMessage,
            subtitleSourceFilename: model.subtitleEditorFilename,
            editorSubtitles: presentedEditorSubtitles,
            editorPanelSubtitles: presentedEditorPanelSubtitles,
            timelineSubtitles: presentedTimelineSubtitles,
            timelineSubtitleFrameIndex: presentedTimelineSubtitleFrameIndex,
            subtitleSourceRevision: subtitlePresentationRevision,
            canonicalSubtitleSourceRevision: model.subtitleSourceRevision,
            hasTransientSubtitlePresentation: hasTransientSubtitlePresentation,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: model.selectedSubtitleID,
            subtitleEditHistoryFocusTarget: model.subtitleEditHistoryFocusTarget,
            overlappingSubtitleIDs: timelineSnapshot.overlappingSubtitleIDs,
            subtitleLintStore: model.subtitleLintStore,
            lowConfidenceSubtitleIDs: model.whisperLowConfidenceSegmentIDs,
            onShowSubtitleWarnings: { segmentID, displayIndex, warningMessages in
                model.presentSubtitleWarningDetails(
                    segmentID: segmentID,
                    displayIndex: displayIndex,
                    warningMessages: warningMessages
                )
            },
            unsavedSubtitleChanges: model.unsavedSubtitleChanges,
            hasUnsavedPersistenceMetadataChanges: model.hasUnsavedPersistenceMetadataChanges,
            timelineTotalFrames: timelineSnapshot.timelineTotalFrames,
            subtitleTimeEditTotalFrames: model.nleTimelineDisplay.isCompressed
                ? timelineSnapshot.timelineTotalFrames
                : model.storedTimelineTotalFrames,
            timelineDuration: timelineSnapshot.timelineDurationFrameTime,
            nleTimelineClipsRevision: presentedNLETimelineRevision,
            keyboardShortcutOverrides: model.effectiveKeyboardShortcutOverrides,
            isHomeScreen: model.isHomeScreen,
            recentProjects: model.recentProjects,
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
            whisperRecognitionMenuState: model.whisperRecognitionMenuState,
            audioEnhancementCoordinator: model.audioEnhancementSessionOwner.featureCoordinator,
            onRunAudioEnhancement: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.runAudioEnhancement(settings: settings)
            },
            onApplyAudioEnhancement: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.applyAudioEnhancement()
            },
            onBypassAudioEnhancement: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.bypassAudioEnhancement()
            },
            onSetAudioEnhancementApplyFilter: { isOn in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.setAudioEnhancementApplyFilter(isOn)
            },
            onCancelAudioEnhancement: {
                model.stopAudioEnhancement()
            },
            audioEnhancementProgress: model.audioEnhancementProgress,
            autoCaptionMenuRunState: model.autoCaptionMenuRunState,
            subtitleTranslationState: model.subtitleTranslationState,
            subtitleTranslationPresentation:
                subtitleTranslationCoordinator.presentation,
            subtitleTranslationLanguageCandidates:
                subtitleTranslationCoordinator.filteredLanguageCandidates,
            subtitleTranslationSearchText:
                subtitleTranslationCoordinator.languageSearchText,
            subtitleTranslationSourceLanguageTag:
                model.effectiveSubtitleTranslationSourceLanguage.languageTag,
            subtitleTranslationProviderPresentation:
                aiTranslationProviderCoordinator.presentation,
            hasExportableSubtitleTranslationTracks:
                model.hasExportableSubtitleTranslationTracks,
            onSetSubtitleTranslationEnabled: { enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                if !enabled {
                    subtitleTranslationCoordinator.cancel()
                }
                model.setSubtitleTranslationEnabled(enabled)
            },
            onSetSubtitleTranslationOutputStyle: { style in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                subtitleTranslationCoordinator.cancel()
                model.setSubtitleTranslationOutputStyle(style)
            },
            onUpdateSubtitleTranslationSearch: { value in
                subtitleTranslationCoordinator.updateLanguageSearchText(value)
            },
            onRefreshSubtitleTranslationLanguages: {
                let sourceTag = model.effectiveSubtitleTranslationSourceLanguage
                    .languageTag
                Task { @MainActor in
                    await subtitleTranslationCoordinator.refreshLanguageCandidates(
                        sourceLanguageTag: sourceTag,
                        displayLocaleIdentifier: currentAppLanguage.rawValue
                    )
                }
            },
            onAddSubtitleTranslationTarget: { languageTag in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                _ = model.addSubtitleTranslationTarget(languageTag)
            },
            onRemoveSubtitleTranslationTarget: { languageTag in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                subtitleTranslationCoordinator.cancel()
                model.removeSubtitleTranslationTarget(languageTag)
            },
            onSelectSubtitleTranslationTrack: { trackID in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                _ = model.selectSubtitleTranslationTrack(trackID)
            },
            onStartSubtitleTranslation: {
                guard !batchCaptionQueue.isPanelPresentedInEditor && !batchCaptionQueue.isForegroundDocumentLocked else {
                    return false
                }
                let request: SubtitleTranslationRunRequest
                switch model.subtitleTranslationRunRequestOrError() {
                case .success(let validRequest):
                    request = validRequest
                case .failure(let error):
                    subtitleTranslationCoordinator.reportValidationFailure(error)
                    return false
                }
                Task { @MainActor in
                    let result = request.providerID == .localLLM
                        ? await aiTranslationProviderCoordinator.runLocal(request)
                        : await subtitleTranslationCoordinator.run(
                            request, recoverInterruptedProject: model.loadedAISSProjectURL != nil
                        )
                    _ = model.installSubtitleTranslationRunResult(result)
                }
                return true
            },
            onCancelSubtitleTranslation: {
                subtitleTranslationCoordinator.cancel()
                aiTranslationProviderCoordinator.cancelLocalRun()
            },
            onExportSubtitleTranslationSRT: {
                presentSubtitleTranslationSRTExporter()
            },
            onSelectTranslationProvider: { provider in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                aiTranslationProviderCoordinator.selectProvider(provider)
                let providerID: SubtitleTranslationProviderID
                switch provider {
                case .apple: providerID = .apple
                case .downloadedLocalLLM: providerID = .localLLM
                case .chatGPTManual: providerID = .externalManual
                }
                model.setSubtitleTranslationProvider(providerID)
            },
            onSelectTranslationLocalModel: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                aiTranslationProviderCoordinator.selectModel($0)
            },
            onInstallTranslationLocalModel: { aiTranslationProviderCoordinator.installSelectedModel() },
            onCancelTranslationLocalModelDownload: { aiTranslationProviderCoordinator.cancelModelDownload() },
            onDeleteTranslationLocalModel: { aiTranslationProviderCoordinator.deleteSelectedModel() },
            externalAIProjectURL: model.loadedAISSProjectURL,
            onPrepareExternalAIRequest: {
                guard let request = model.subtitleTranslationRunRequest() else { return }
                aiTranslationProviderCoordinator.prepareExternalRequest(request)
            },
            onCopyExternalAIRequest: {
                UIPasteboard.general.string = aiTranslationProviderCoordinator.copyableExternalRequest()
            },
            onImportExternalAIResult: {
                guard let text = UIPasteboard.general.string else { return }
                aiTranslationProviderCoordinator.importExternalResult(
                    text, currentSegments: model.subtitles, sourceRevision: model.subtitleSourceRevision
                )
            },
            onApplyExternalAIProposal: {
                guard let result = aiTranslationProviderCoordinator.applyExternalProposal(
                    currentSegments: model.subtitles, sourceRevision: model.subtitleSourceRevision
                ) else { return }
                _ = model.installSubtitleTranslationRunResult(result)
            },
            onClearExternalAIExchange: {
                UIPasteboard.general.items = []
                aiTranslationProviderCoordinator.clearExternalExchange()
            },
            onSelectWhisperRecognitionModel: { modelID in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.selectWhisperRecognitionModel(modelID)
            },
            onDownloadWhisperRecognitionModel: {
                model.downloadSelectedWhisperRecognitionModel()
            },
            onUpdateWhisperRecognitionModel: {
                model.updateSelectedWhisperRecognitionModel()
            },
            onCancelWhisperRecognitionModelDownload: {
                model.cancelWhisperRecognitionModelDownload()
            },
            onDeleteWhisperRecognitionModel: {
                model.deleteSelectedWhisperRecognitionModel()
            },
            onDownloadWhisperRecognitionModelID: { modelID in
                model.downloadWhisperRecognitionModel(modelID)
            },
            onUpdateWhisperRecognitionModelID: { modelID in
                model.updateWhisperRecognitionModel(modelID)
            },
            onDeleteWhisperRecognitionModelID: { modelID in
                model.deleteWhisperRecognitionModel(modelID)
            },
            onToggleWhisperRecognitionSTT2FullComparison: { enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.setWhisperRecognitionSTT2FullComparisonEnabled(enabled)
            },
            onPrewarmWhisperRecognitionModel: {
                model.prewarmSelectedWhisperRecognitionModelForMenu()
            },
            autoCaptionAlignsCutsAndGapsOnStart: model.autoCaptionAlignsCutsAndGapsOnStart,
            onSetAutoCaptionAlignsCutsAndGapsOnStart: { enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateAutoCaptionAlignsCutsAndGapsOnStart(enabled)
            },
            onStartWhisperRecognition: { authorization in
                guard !batchCaptionQueue.isPanelPresentedInEditor && !batchCaptionQueue.isForegroundDocumentLocked else { return }
                // STTENG1130 (owner 2026-11-30 20:02): the Settings engine
                // choice decides which recognition engine this start runs.
                // STTUNI1213: a Cohere or cloud model in STT1 decides the
                // engine for this start too.
                model.startTabOnlyAutoCaptionRecognition(
                    powerAuthorization: authorization
                )
            },
            // The menu's 정지 stops every lane the run started, so the
            // recognition-only stop is reached through it.
            onStartCombinedAutoCaptionRun: { authorization in
                if batchCaptionQueue.isPanelPresentedInEditor {
                    startBatchCaptionQueue()
                    return
                }
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                // FNR1207A01: asks before a cloud send when the user chose the
                // cloud engine; otherwise starts the run as before.
                model.startCombinedAutoCaptionRunThroughCloudGate {
                    model.startCombinedAutoCaptionMenuRun(
                        powerAuthorization: authorization,
                        translationRunner: { request in
                            request.providerID == .localLLM
                                ? await aiTranslationProviderCoordinator.runLocal(request)
                                : await subtitleTranslationCoordinator.run(request)
                        },
                        translationProgress: {
                            subtitleTranslationCoordinator.presentation.overallProgress
                        },
                        translationCancellation: {
                            subtitleTranslationCoordinator.cancel()
                        }
                    )
                }
            },
            onStartSilencePreparedAutoCaption: { authorization in
                guard !batchCaptionQueue.isPanelPresentedInEditor,
                      !batchCaptionQueue.isForegroundDocumentLocked else { return }
                var stages: [AutoCaptionMenuRunStage] = [.vad, .autoCaption]
                if model.editorInterfaceSettings.clipAnalysisEnabled {
                    stages.append(.cutAnalysis)
                }
                model.startCombinedAutoCaptionMenuRun(
                    powerAuthorization: authorization,
                    stagesOverride: stages
                )
            },
            onStopCombinedAutoCaptionRun: {
                if batchCaptionQueue.isRunning { batchCaptionQueue.stop(); return }
                subtitleTranslationCoordinator.cancel()
                model.stopCombinedAutoCaptionMenuRun()
            },
            onApplyAutoCaptionMenuSettings: {
                model.applyAutoCaptionMenuSettings()
            },
            onSaveAutoCaptionMenuUserSettings: { settings, precisionStep, subtitleAutoSnapEnabled, report in
                let saved = model.saveAutoCaptionMenuUserSettings(
                    settings,
                    precisionStep: precisionStep,
                    subtitleAutoSnapEnabled: subtitleAutoSnapEnabled,
                    report: report
                )
                if saved { aiTranslationProviderCoordinator.saveSelection() }
                return saved
            },
            onStartWaveformVADDetection: {
                guard !batchCaptionQueue.isPanelPresentedInEditor && !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.startFilteredWaveformSpeechRegionDetection()
            },
            onStartVideoClipAnalysis: {
                guard !batchCaptionQueue.isPanelPresentedInEditor && !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.startVideoClipAnalysisDetection(intent: .standaloneManual)
            },
            clipAnalysisPrecisionStep: model.clipAnalysisPrecisionStep,
            autoCutBoundaryDuringVADEnabled: model.autoCutBoundaryDuringVADEnabled,
            silenceCutSplitEnabled: model.silenceCutSplitEnabled,
            silenceCutAutoDeleteEnabled: model.silenceCutAutoDeleteEnabled,
            silenceCutMinimumSeconds: model.silenceCutMinimumSeconds,
            silenceCutSpeechGuardSeconds: model.silenceCutSpeechGuardSeconds,
            silenceCutDeleteInProgress: model.silenceCutDeleteInProgress,
            subtitleAutoSnapToCutEnabled: model.subtitleAutoSnapToCutEnabled,
            clipAnalysisProgress: model.clipAnalysisProgress,
            clipAnalysisProgressDetail: model.clipAnalysisProgressDetail,
            speakerDiarizationProgress: model.speakerDiarizationProgress,
            onChangeClipAnalysisPrecision: { step in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateClipAnalysisPrecisionStep(step)
            },
            onChangeAutoCutBoundaryDuringVAD: { enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateAutoCutBoundaryDuringVADEnabled(enabled)
            },
            onChangeSilenceCutSplit: { enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateSilenceCutSplitEnabled(enabled)
            },
            onChangeSilenceCutAutoDelete: { enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateSilenceCutAutoDeleteEnabled(enabled)
            },
            onChangeSilenceCutMinimumSeconds: { seconds in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateSilenceCutMinimumSeconds(seconds)
            },
            onChangeSilenceCutSpeechGuardSeconds: { seconds in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateSilenceCutSpeechGuardSeconds(seconds)
            },
            onStartSilenceCutDelete: {
                guard !batchCaptionQueue.isPanelPresentedInEditor
                    && !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.startSilenceCutDeleteFromCutAnalysis()
            },
            onChangeSubtitleAutoSnapToCut: { enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateSubtitleAutoSnapToCutEnabled(enabled)
            },
            onResetNLETimelineForFreshVAD: {
                guard !batchCaptionQueue.isPanelPresentedInEditor && !batchCaptionQueue.isForegroundDocumentLocked else { return }
                _ = model.resetNLETimelineToSingleClipForFreshVAD()
            },
            onStartSpeakerDiarization: {
                guard !batchCaptionQueue.isPanelPresentedInEditor && !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.startSpeakerDiarization()
            },
            onResetLearnedSpeakerProfiles: {
                model.resetLearnedSpeakerVoiceProfiles()
            },
            onSetSpeakerDiarizationEngine: { engine in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                _ = model.setSelectedSpeakerDiarizationEngine(engine)
            },
            onSelectSubtitle: { segmentID in
                model.selectSubtitle(segmentID)
            },
            onSelectSubtitleWithPlayhead: { segmentID, preferredFrame in
                let targetFrame = preferredFrame
                model.selectSubtitleAndSyncPlayback(segmentID, preferredFrame: targetFrame)
            },
            onEditSubtitleText: { segmentID, newText in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateSubtitleText(
                    for: segmentID,
                    to: newText,
                    isComposing: SubtitleTextCompositionState.isComposing(segmentID)
                )
            },
            onEditSubtitleTiming: { segmentID, startFrame, endFrame, movesPrevious, movesFollowing in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                guard let stored = model.storedTimingEditFrames(
                    for: segmentID,
                    drawnStartFrame: startFrame,
                    drawnEndFrame: endFrame
                ) else { return }
                model.updateSubtitleTimingFrames(
                    for: segmentID,
                    startFrame: stored.startFrame,
                    endFrame: stored.endFrame,
                    movesPreviousSubtitles: movesPrevious,
                    movesFollowingSubtitles: movesFollowing
                )
            },
            onPreviewSubtitleTiming: { segmentID, startFrame, endFrame, movesPrevious, movesFollowing in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                guard let stored = model.storedTimingEditFrames(
                    for: segmentID,
                    drawnStartFrame: startFrame,
                    drawnEndFrame: endFrame
                ) else { return }
                model.previewSubtitleTimingFrames(
                    for: segmentID,
                    startFrame: stored.startFrame,
                    endFrame: stored.endFrame,
                    movesPreviousSubtitles: movesPrevious,
                    movesFollowingSubtitles: movesFollowing
                )
            },
            onCancelSubtitleTimingPreview: {
                model.cancelSubtitleTimingPreview()
            },
            onDeleteSubtitleRow: { segmentID in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.deleteSubtitleRow(for: segmentID)
            },
            onSetSubtitleTypingEffect: { segmentID, enabled in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.setSubtitleTypingEffect(enabled, for: segmentID)
            },
            onSetSubtitleTypingEffectSpeed: { speed in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.setSubtitleTypingEffectSpeed(speed)
            },
            onDeleteSilenceSegment: { silence in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.deleteSilenceSegment(silence)
            },
            onSplitSilenceSegment: { silence in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.splitSilenceSegment(silence)
            },
            onSplitSilenceSegmentAtFrame: { silence, splitFrame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.splitSilenceSegment(silence, splitFrame: splitFrame)
            },
            onSplitSubtitleSegment: { segmentID, splitFrame, leftText, rightText in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.splitSubtitleSegment(
                    segmentID: segmentID,
                    splitFrame: splitFrame,
                    leftText: leftText,
                    rightText: rightText
                )
            },
            onAddSubtitleFromSilenceSegment: { silence in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.addSubtitleFromSilenceSegment(silence)
            },
            onAddSubtitleFromSilenceSegmentReturningID: { silence in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return nil }
                return model.addSubtitleFromSilenceSegment(silence)
            },
            onCloseSubtitlesForRegeneration: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.closeCurrentSubtitlesForRegeneration()
            },
            onEditingModeChanged: { isEditing in
                model.setSubtitleEditingSessionActive(isEditing)
            },
            editorCanvasActions: EditorCanvasActions.make(router: model, canEdit: { !batchCaptionQueue.isForegroundDocumentLocked }),
            canUndoSubtitleEdit: !batchCaptionQueue.isForegroundDocumentLocked && model.canUndoSubtitleEdit,
            subtitleUndoCount: model.subtitleUndoCount,
            onUndoSubtitleEdit: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.undoSubtitleEdit()
            },
            canRedoSubtitleEdit: !batchCaptionQueue.isForegroundDocumentLocked && model.canRedoSubtitleEdit,
            subtitleRedoCount: model.subtitleRedoCount,
            onRedoSubtitleEdit: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.redoSubtitleEdit()
            },
            player: model.player,
            subtitleTimingPreviewFillerState:
                subtitleTimingPreview?.fillerState ?? model.timelineFillerState,
            fullscreenOriginalPlaybackSource: model.burnedSubtitleVideoExportSource,
            onRestoreFullscreenPlayback: { frame, resumesPlayback in
                model.restorePlaybackAfterFullscreen(
                    frame: frame,
                    resumesPlayback: resumesPlayback
                )
            },
            videoState: presentedCanvasVideoState,
            videoCanvasDisplaySettings: model.videoCanvasDisplaySettings,
            waveformPresentationStore: model.waveformPresentationStore,
            nleClipTrimLivePreviewStore: model.nleClipTrimLivePreviewStore,
            speechCleanupCoordinator: model.speechCleanup,
            waveformSpeechRegionLoadState: model.waveformSpeechRegionLoadState,
            waveformSpeechRanges: presentedWaveformSpeechRanges,
            timelineCutBoundaryCandidates: presentedCutBoundaryCandidates,
            timelineMarkers: presentedTimelineMarkers,
            onJumpToAdjacentTimelineMarker: { forward in model.jumpToAdjacentMarker(forward: forward) },
            onAddMarkerAtFrame: { frame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.addMarker(atFrame: frame)
            },
            onCreateTimelineMarkerAtFrame: { frame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return nil }
                return model.createMarker(atFrame: frame, source: "timeline_ruler")
            },
            onRemoveTimelineMarker: { markerID in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.removeMarker(id: markerID)
            },
            onUpdateTimelineMarkerMemo: { markerID, memo, chapterTitle in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateMarkerMemo(id: markerID, memo: memo, chapterTitle: chapterTitle)
            },
            onMoveTimelineMarker: { markerID, destinationFrame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return .missing }
                return model.moveMarker(id: markerID, toFrame: destinationFrame)
            },
            cutBoundaryEditingEnabled: TimelineRulerCutBoundaryEditingPolicy.isEnabled,
            onCutBoundaryDragEnded: { fromFrame, toFrame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.adjustCutBoundary(fromFrame: fromFrame, toFrame: toFrame)
            },
            onCutBoundaryAdd: { frame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.addManualCutBoundary(atFrame: frame)
            },
            onCutBoundaryDelete: { frame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.deleteCutBoundary(atFrame: frame)
            },
            nleTimelineClips: presentedNLEClips,
            // Markers are drawn frames on the real timeline, so they cannot ride
            // along with a timing preview's temporary clip list — a preview shows a
            // different timeline and the markers would point at the wrong joins.
            nleHiddenClipMarkers: subtitleTimingPreview == nil
                ? model.nleTimelineHiddenMarkers
                : [],
            onRestoreHiddenNLEClip: { clipID in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.restoreHiddenNLEClip(id: clipID)
            },
            nleClipTransitions: activeClipTransitions,
            nleClipTransitionProjection: activeClipTransitionProjection.projection,
            nleClipTransitionProjectionKey: activeClipTransitionProjection.key,
            onWillPresentPopup: {
                model.cancelNLEClipTransitionEdit()
            },
            onEditNLEClipTransition: { pair in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.beginNLEClipTransitionEdit(pair: pair)
            },
            onDeleteNLEClipTransition: { pair in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.removeNLEClipTransition(pair: pair)
            },
            onResizeNLEClipTransition: { pair, durationFrames, finished in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.resizeNLEClipTransition(
                    pair: pair,
                    durationFrames: durationFrames,
                    finished: finished
                )
            },
            onBeginNLEClipInPlaceReorder: { beginNLEClipInPlaceReorder(clipID: $0) },
            onMoveNLEClipInPlaceReorder: { moveNLEClipInPlaceReorder(clipID: $0, to: $1) },
            onEndNLEClipInPlaceReorder: { endNLEClipInPlaceReorder(cancelled: $0) },
            resolveVideoInfoSourceReferences: { model.videoInfoSourceReferences },
            selectedNLEClipID: model.selectedNLEClipID,
            isPlayheadSnapped: model.isPlayheadSnapped,
            subtitleStyleSettings: model.subtitleStyleSettings,
            isPremiumActive: PaidPublicReleasePolicy.isPaidUpfrontApp,
            featureAccessSnapshot: model.featureAccessSnapshot,
            internalBuildConfiguration: model.internalBuildConfiguration,
            showsSTT2CandidateControls: model.showsWhisperSTT2CandidateControls,
            editorInterfaceSettings: model.editorInterfaceSettings,
            isVideoLoaded: model.isVideoLoaded,
            isSubtitleVideoExportInProgress: model.isSubtitleVideoExportInProgress,
            subtitleVideoExportOperation: model.subtitleVideoExportOperation,
            subtitleVideoExportProgress: model.subtitleVideoExportProgress,
            playbackClockIsPlaying: model.isPlaying,
            isPlaying: model.playbackVisualIsPlaying,
            isSelectedSubtitleLoopPlaybackActive: model.isSelectedSubtitleLoopPlaybackActive,
            activeSubtitleText: activeSubtitleText,
            activeSubtitleSegment: activeSubtitleSegment,
            onOpenFiles: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                batchCaptionQueue.isImportMenuPresented = true
            },
            onOpenVideo: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                Task { @MainActor in
                    guard await model.preparePhotoLibraryVideoImport() else { return }
                    isPhotoVideoPickerPresented = true
                }
            },
            onOpenProjectFile: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.presentProjectBrowser()
            },
            onImportProjectFile: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.presentProjectFilePicker()
            },
            onPresentProjectExport: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.presentProjectExportPopup()
            },
            onOpenRecentProject: { entry in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.openRecentProject(entry)
            },
            onRemoveRecentMediaSession: { entry in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.removeRecentMediaSessionFromHistory(entry)
            },
            onJumpBackward: { model.jumpToPreviousBoundary() },
            onStepBackwardFrame: { model.stepFrame(-1) },
            onTogglePlayback: { model.togglePlayback() },
            onTogglePlaybackPreservingEditing: {
                model.togglePlayback(preservingSelectionForEditing: true)
            },
            onToggleSelectedSubtitleLoopPlayback: { model.toggleSelectedSubtitleLoopPlayback() },
            onStepForwardFrame: { model.stepFrame(1) },
            onStepFrames: { steps in model.stepFrame(steps) },
            onJumpForward: { model.jumpToNextBoundary() },
            onSeekZero: { model.seekZero() },
            onPreviewFrameJump: { frame in model.previewFrameJump(to: frame) },
            onCancelPreviewedFrameJump: { frame in model.rollbackPreviewedFrameJump(to: frame) },
            onSeekToFrame: { frame in
                model.jumpToFrame(frame)
            },
            projectDisplayName: model.savedProjectDisplayName,
            onUpdateVideoCanvasDisplaySettings: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.updateVideoCanvasDisplaySettings(settings)
            },
            onPreviewVideoCanvasDisplaySettings: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.previewVideoCanvasDisplaySettings(settings)
            },
            onCommitCanvasAdjustment: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.commitVideoCanvasDisplaySettingsFromAdjustGesture(settings)
            },
            onApplyVideoCanvasDisplaySettingsToAllClips: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.applyVideoCanvasDisplaySettingsToAllClips(settings)
            },
            onSelectNLEClip: { clipID in
                _ = model.focusNLEClip(clipID)
            },
            onSelectNLEClipForScrub: { clipID in
                model.selectedNLEClipID = clipID
            },
            onClearNLEClipSelection: {
                model.clearSelectedNLEClip()
            },
            onSplitNLEClip: { clipID, splitFrame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                // The canvas resolves a drawn frame; the engine cuts stored clips.
                return model.splitNLEClip(
                    clipID,
                    atFrame: model.storedNLEClipFrame(
                        forDrawnFrame: splitFrame,
                        inClip: clipID
                    )
                )
            },
            onAdjustSelectedNLEClip: { edge, direction, frameDelta in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.adjustSelectedNLEClip(
                    edge: edge,
                    direction: direction,
                    frameDelta: frameDelta,
                    retainingTrimmedFootage: true
                )
            },
            onClipTrimLivePreviewEvent: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.handleNLEClipTrimLivePreviewEvent($0)
            },
            onResolveClipTrimSnapCandidates: {
                model.nleClipTrimSnapCandidates()
            },
            onCloseSelectedNLEClipPreviousGap: { source in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.closeSelectedNLEClipPreviousGap(source: source)
            },
            onMoveNLEClip: { clipID, targetIndex in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.moveNLEClip(clipID, toSameTrackIndex: targetIndex)
            },
            onSelectedNLEClipMergeProposal: { edge, requestedFrameDelta in
                model.selectedNLEClipMergeProposal(
                    edge: edge,
                    requestedFrameDelta: requestedFrameDelta
                )
            },
            onMergeNLEClipProposal: { proposal in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.mergeNLEClipProposal(proposal)
            },
            onDeleteNLEClipMergeProposal: { proposal in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.deleteNLEClipMergeProposal(proposal)
            },
            onJoinNLEClipBoundaryNearPlayhead: { frame, toleranceFrames, source in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.joinNLEClipBoundaryNearFrame(
                    frame,
                    toleranceFrames: toleranceFrames,
                    source: source
                )
            },
            onOpenVideoInfo: { model.openVideoInfo() },
            videoPlayerClipHideTarget: model.currentNLEClipHideTarget(),
            // Closing is offered whenever there is at most one clip left to draw.
            // The stored count would hide the button on a project of one visible
            // clip plus tombstones, which is exactly the state hiding produces.
            allowsVideoPlayerClose: model.nleTimelineDrawnClips.count <= 1,
            onCloseVideo: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                cancelNLEClipReorderModeIfNeeded()
                model.closeCurrentVideo()
            },
            onDeleteNLEClipFromVideoPlayer: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.hideFocusedNLEClipFromVideoPlayer()
            },
            onPausePlaybackForTimelineInteraction: { model.pausePlaybackForTimelineInteraction() },
            onEditSpeakerAvatar: { segmentID, lineIndex, choice, scope in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                _ = model.applySpeakerAvatarEdit(
                    segmentID: segmentID,
                    lineIndex: lineIndex,
                    choice: choice,
                    scope: scope
                )
            },
            decorCanvas: model.decorCanvasBinding,
            decorTab: model.decorTabBinding,
            onPrepareTimelineNavigationMemorySnapshot: {
                model.prepareTimelineNavigationMemorySnapshot()
            },
            onTimelineInteractionAnchorFrame: { model.timelineInteractionAnchorFrame() },
            onScrubTimelineNavigationToFrame: {
                frame,
                finished,
                timelineIsExpanded,
                avoidEdgeSubtitleSelection,
                bypassesVADSnapping,
                usesGlobalCanvasOverviewSeekThrottle in
                model.scrubTimelineNavigation(
                    toFrame: frame,
                    finished: finished,
                    timelineIsExpanded: timelineIsExpanded,
                    avoidEdgeSubtitleSelection: avoidEdgeSubtitleSelection,
                    bypassesVADSnapping: bypassesVADSnapping,
                    usesGlobalCanvasOverviewSeekThrottle: usesGlobalCanvasOverviewSeekThrottle
                )
            },
            onSaveSRT: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.requestProjectSave()
            },
            onExportFCPXML: { mode in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.requestFCPXMLExport(videoMode: mode)
            },
            onExportLuma: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                isLumaExportActionSheetPresented = true
            },
            isChapterNavigationListPresented: model.isChapterNavigationListPresented,
            onDismissChapterNavigationList: {
                model.isChapterNavigationListPresented = false
            },
            onShowYouTubeChapterList: { model.presentChapterNavigationList() },
            chapterNavigationEntries: {
                model.chapterNavigationEntries(
                    titlePrefix: appUILocalization.text(AppUIStrings.chapterDefaultTitlePrefix)
                )
            },
            chapterNavigationCurrentFrame: { model.videoState.currentFrame },
            onSelectChapterNavigationEntry: { entry in model.jumpToChapter(entry) },
            onEditChapterNavigationEntry: { entry in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                guard let marker = model.timelineMarkers.marker(withID: entry.id) else {
                    return
                }
                pendingChapterMarkerMemo = marker
            },
            onDeleteChapterNavigationEntry: { entry in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.removeMarker(id: entry.id)
            },
            onAddChapterAtPlayhead: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.createChapterMarkerAtPlayhead(
                    titlePrefix: appUILocalization.text(AppUIStrings.chapterDefaultTitlePrefix)
                )
            },
            onCopyChapterNavigationList: {
                model.copyChapterNavigationListToClipboard(
                    titlePrefix: appUILocalization.text(AppUIStrings.chapterDefaultTitlePrefix)
                )
            },
            onCancelSubtitleVideoExport: { model.cancelActiveSubtitleVideoExport() },
            onConfirmSpeakerTaggedSRTSave: { useSpeakerColors in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.confirmSpeakerTaggedSRTSave(useSpeakerColors: useSpeakerColors)
            },
            onCancelSpeakerTaggedSRTSave: {
                model.cancelSpeakerTaggedSRTSavePrompt()
            },
            onConfirmSubtitleImportRepair: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.confirmSubtitleImportRepairAndSave()
            },
            onCancelSubtitleImportRepair: {
                model.dismissSubtitleImportRepairInfo()
            },
            onApplySubtitleStyle: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.applySubtitleStyleSettings(settings)
                model.requestProjectSave()
            },
            onApplySubtitleStylePreset: { preset in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.applySubtitleStylePreset(preset)
                model.requestProjectSave()
            },
            onSaveAndExportSubtitleStyle: { destination, settings, saveFormat in
                guard !batchCaptionQueue.isForegroundDocumentLocked, !captionOutputChoice.isActive,
                      !model.isSubtitleVideoExportInProgress, !model.autoCaptionMenuRunState.isRunning,
                      !backgroundBurnedExportCoordinator.isProjectLocked(model.backgroundBurnedExportProjectIdentifier) else { return }
                let receipt = EditorExportReceipt.current
                if destination == .translatedSRT {
                    model.logAutomation(
                        "subtitle_style_footer_export_requested",
                        fields: [
                            "destination": .string(destination.rawValue),
                            "status": .string("direct_subtitle_export")
                        ]
                    )
                    presentSubtitleTranslationSRTExporter()
                    return
                }
                let export = {
                    if destination != .webVTT, !destination.isTextReportExport {
                        model.applyEditorInterfaceSettings(
                            model.editorInterfaceSettings.updatingSubtitleSaveFormat(saveFormat)
                        )
                    }
                    EditorExportReceipt.$current.withValue(receipt) {
                        model.requestSubtitleStyleFooterExport(destination: destination, styleSettings: settings)
                    }
                }
                guard destination == .transparentMOV || destination == .videoWithSubtitles else { export(); return }
                let project = model.loadedAISSProjectURL
                let video = model.selectedVideoURL
                let photo = model.selectedPhotoLibraryVideoIdentifier
                captionOutputChoice.request(
                    hasSubtitles: model.correctedSubtitlesForCurrentFPS().contains {
                        !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    },
                    isCurrent: {
                        !model.isHomeScreen && model.loadedAISSProjectURL == project
                            && model.selectedVideoURL == video && model.selectedPhotoLibraryVideoIdentifier == photo
                            && !batchCaptionQueue.isForegroundDocumentLocked
                    }, regenerate: {
                        try await model.regenerateCaptionsForVideoOutput(
                            translationRunner: { await subtitleTranslationCoordinator.run($0) },
                            translationProgress: { subtitleTranslationCoordinator.presentation.overallProgress },
                            translationCancellation: { subtitleTranslationCoordinator.cancel() })
                    }, export: export, failure: { model.statusMessage = $0.localizedDescription })
            },
            onLoadSubtitleStyleUserSettings: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return model.subtitleStyleSettings }
                return model.savedSubtitleStyleUserSettings()
            },
            onSaveSubtitleStyleUserSettings: { settings in
                model.saveSubtitleStyleUserSettings(settings)
            },
            onApplyEditorInterfaceSettings: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.applyEditorInterfaceSettings(settings)
            },
            onPreviewEditorInterfaceSettings: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.previewEditorInterfaceSettings(settings)
            },
            onCommitPreviewedEditorInterfaceSettings: { settings in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.commitPreviewedEditorInterfaceSettings(settings)
            },
            onFactoryResetEditorSettings: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.resetAllSettingsToFactoryDefaults()
            },
            latestEditorInterfaceSettings: { model.editorInterfaceSettings },
            onLoadEditorInterfaceUserSettings: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.loadEditorInterfaceUserSettingsFromSavedDefault()
            },
            onSaveEditorInterfaceUserSettings: { settings in
                model.saveEditorInterfaceUserSettings(settings)
            },
            onApplyWordCorrections: { language, note in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                Task { @MainActor in
                    _ = await model.applyWordCorrectionsAsync(
                        language: SubtitleLearningRuntime.languageKey(for: language),
                        note: note
                    )
                }
            },
            onApplySubtitleLearningProposalBatch: { batch in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.applySubtitleLearningProposalBatch(batch)
            },
            onPrepareEnglishTranslation: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.prepareBilingualSubtitleTrack(targetLanguage: "en", sourceLanguage: nil)
                guard let request = model.subtitleTranslationRunRequest() else {
                    return
                }
                Task { @MainActor in
                    let result = await subtitleTranslationCoordinator.run(request)
                    guard subtitleTranslationCoordinator.presentation.generationID
                        == result.generationID,
                        subtitleTranslationCoordinator.presentation.phase != .cancelled else {
                        return
                    }
                    _ = model.installSubtitleTranslationRunResult(result)
                }
            },
            onRefreshSubtitleLint: {
                model.refreshSubtitleLintForCurrentDocument()
            },
            temporaryWorkspaceUsage: model.temporaryWorkspaceUsage,
            whisperModelStorageSummary: model.whisperModelStorageSummary,
            onDeleteUnusedWhisperModels: {
                model.deleteUnusedWhisperRecognitionModels()
            },
            onRefreshTemporaryWorkspaceUsage: {
                model.refreshTemporaryWorkspaceUsage()
            },
            onClearTemporaryWorkspace: {
                Task { @MainActor in
                    await model.clearTemporaryWorkspace(additionalWorkActive: {
                        batchCaptionQueue.isRunning || batchCaptionQueue.isStopping
                    })
                }
            },
            onPrepareDiagnosticsLogPackage: {
                try await model.exportDiagnosticsLogPackageToICloud().destinationURL
            },
            onPrepareBugReportLogPackage: {
                try TaptionExternalBugReportPackageBuilder.makePackage(
                    supportSnapshot: model.bugReportSupportSnapshot
                )
            },
            onPrepareBugReportReviewText: {
                try TaptionExternalBugReportPackageBuilder.makeReportText(
                    supportSnapshot: model.bugReportSupportSnapshot
                )
            },
            onHelp: { presentHelp() },
            onExit: {
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return }
                model.handleExitRequest(source: "editor_bottom_menu_exit")
            },
            onAdjustSubtitleBoundary: { segmentID, edge, targetFrame in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return nil }
                let resolvedTargetFrame: Int
                if model.nleTimelineDisplay.isCompressed {
                    guard let storedFrame = model.storedStripBoundaryFrame(
                        segmentID: segmentID,
                        edge: edge,
                        drawnFrame: targetFrame
                    ) else { return nil }
                    resolvedTargetFrame = storedFrame
                } else {
                    resolvedTargetFrame = targetFrame
                }
                return model.adjustSubtitleBoundary(segmentID: segmentID, edge: edge, targetFrame: resolvedTargetFrame)
            },
            onTabPressed: { source in
                model.handleTabShortcutPressed(source: source)
            },
            onTrackpadNearestSubtitleBoundaryPressed: { source in
                model.handleTrackpadNearestSubtitleBoundaryPressed(source: source)
            },
            trackpadSegmentBoundaryIndex:
                model.resolvedTrackpadSegmentBoundaryIndex(),
            timelineZoomScale: model.timelineZoomScale,
            onTimelineZoomScaleChanged: { scale in
                model.timelineZoomScale = scale
            },
            timelineViewportContentOffsetX: model.timelineViewportContentOffsetX,
            onTimelineViewportContentOffsetXChanged: { offsetX in
                model.timelineViewportContentOffsetX = offsetX
            },
            restoredTimelineSliceEditTarget: model.persistedTimelineSliceEditTarget,
            onTimelineSliceEditTargetChanged: { target in
                model.persistedTimelineSliceEditTarget = target
            },
            onPlayheadSnapChanged: { snapped in
                model.isPlayheadSnapped = snapped
            },
            betaDeviceTestEditModeProbeRequestID: model.betaDeviceTestEditModeProbeRequestID,
            betaDeviceTestEditModeProbeSegmentID: model.betaDeviceTestEditModeProbeSegmentID,
            onBetaDeviceTestEditModeProbeResolved: { requestID, success, surface, evidence in
                model.resolveBetaDeviceTestEditModeProbe(
                    requestID: requestID,
                    success: success,
                    surface: surface,
                    evidence: evidence
                )
            },
            betaDeviceTestVideoInfoProbeRequestID: model.betaDeviceTestVideoInfoProbeRequestID,
            onBetaDeviceTestVideoInfoProbeResolved: { requestID, success, surface in
                model.resolveBetaDeviceTestVideoInfoProbe(
                    requestID: requestID,
                    success: success,
                    surface: surface
                )
            },
            timelineInteraction: model.timelineInteraction,
            isAppModalInputBlocked: EditorModalInputBlockPolicy.isBlocked(.init(
                isHelpPresented: isHelpPresented,
                hasSRTDocumentPreview: srtDocumentPreview.session != nil,
                isQueueImportMenuPresented: batchCaptionQueue.isImportMenuPresented,
                isQueueSourceMenuPresented: batchCaptionQueue.isSourceMenuPresented,
                isQueueOutputMenuPresented: batchCaptionQueue.isOutputMenuPresented,
                isPickingQueueOutputFolder: batchCaptionQueue.pickerPurpose == .queueOutputFolder,
                hasSubtitleDamageRepairPrompt: model.subtitleDamageRepairPrompt != nil,
                hasChapterMarkerMemoPopup: pendingChapterMarkerMemo != nil
            ))
        )
        // IPHNUX1107: box the editor before its ten modifiers. In Debug each
        // modifier copies the whole `EditorCanvasView` value onto the stack,
        // which overflowed the 1 MB device main stack on opening the editor.
        .stackErased()
        .environment(\.clipLinkModel, batchCaptionQueue.isForegroundDocumentLocked
            || model.isSubtitleVideoExportInProgress ? nil : model)
        .environment(\.nleTrimPeaks, { [weak model] id in model?.retainedTrimPeaks(id) ?? [] })
        .environment(\.nleTrimClock, subtitleTimingPreview == nil ? model.nleTrimClock : .identity)
        .environment(\.agentClipBridge, AgentClipBridge(
            manage: { tool in
                guard !batchCaptionQueue.isForegroundDocumentLocked, !model.isHomeScreen else { return false }
                switch tool {
                case .helpTour: beginCoreTour()
                case .avatarImport:
                    guard model.avatarPackManager.state == nil else { return false }
                    model.presentAvatarPackManager(importPack: true)
                case .mediaCopy:
                    guard model.loadedAISSProjectURL != nil, model.finalierMediaManager.state == nil,
                          !model.isHelpPracticeSession else { return false }
                    model.presentFinalierMediaManager(copyMedia: true)
                case .reviewImport, .reviewCaptions:
                    guard model.loadedAISSProjectURL != nil, model.reviewPackage.state == nil,
                          !model.isHelpPracticeSession else { return false }
                    model.presentReviewPackage()
                    guard model.reviewPackage.state?.hasProject == true else { return false }
                    if tool == .reviewImport { model.reviewPackage.requestImport() }
                    else {
                        model.reviewPackage.setIncludesMedia(false)
                        model.reviewPackage.setIncludesCaptions(true)
                    }
                default: return false
                }
                return true
            },
            preview: { model.agentClipPreview() },
            apply: { preview in
                guard !batchCaptionQueue.isForegroundDocumentLocked else { return false }
                return model.applyAgentClipPreview(preview)
            }
        ))
        .environmentObject(clipReorderModeCoordinator)
        .environment(\.batchCaptionQueueCoordinator, batchCaptionQueue)
        .environment(\.batchCaptionQueueCutExportPresentation, BatchCaptionQueueCutExportPresentation(
            isRunning: collectionCutExport.isRunning, progress: collectionCutExport.progress,
            cancel: { collectionCutExport.cancel() },
            outputIsRunning: collectionQueueOutput.isRunning, outputProgress: collectionQueueOutput.progress,
            outputCancel: { collectionQueueOutput.cancel() }))
        .environment(\.batchCaptionQueueMode, batchCaptionQueue.isPanelPresentedInEditor && UIDevice.current.userInterfaceIdiom != .phone)
        .environment(\.batchCaptionQueueDocumentLocked, batchCaptionQueue.isForegroundDocumentLocked)
        .environment(\.batchCaptionQueueRunning, batchCaptionQueue.isRunning)
        .environment(\.batchCaptionQueueCanStart, batchCaptionQueue.canStartWithOutput)
        .environment(\.clipEditPresentationCoordinator, model.committedSubtitlePresentationCoordinator)
        .disabled(
            backgroundBurnedExportCoordinator.isProjectLocked(
                model.backgroundBurnedExportProjectIdentifier
            )
        )
        // iPad Home intentionally retains the editor-shaped shell. Replace
        // the editor subtree at the Home boundary so retained GPU/UIKit
        // surfaces, selections and popup drafts cannot display the prior
        // session after the model has cleared its document.
        .id(model.isHomeScreen)
    }
}

private struct ContentViewProjectExportPopupHost: View {
    @ObservedObject var exportPresentationStore: EditorExportPresentationStore
    let previewMode: Bool
    let isForegroundDocumentLocked: Bool
    let editorInterfaceSettings: EditorInterfaceSettings
    let appUILocalization: AppUILocalization
    let onExportTaption: () -> Void
    let onExportLuma: () -> Void
    let onExportFinalCut: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        if !previewMode, exportPresentationStore.isProjectExportPopupPresented {
            ZStack {
                Color.black.opacity(0.62)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onDismiss)
                ProjectExportPopupView(
                    includeVideo: Binding(
                        get: { !exportPresentationStore.fcpExportExcludeVideo },
                        set: { exportPresentationStore.fcpExportExcludeVideo = !$0 }
                    ),
                    targetIsMacbook: $exportPresentationStore.fcpExportTargetIsMacbook,
                    onExportTaption: onExportTaption,
                    onExportLuma: {
                        guard !isForegroundDocumentLocked else { return }
                        onExportLuma()
                    },
                    onExportFinalCut: onExportFinalCut,
                    onDismiss: onDismiss
                )
                .environment(\.editorInterfaceSettings, editorInterfaceSettings)
                .environment(\.appUILocalization, appUILocalization)
                .shadow(color: Color.black.opacity(0.7), radius: 18, x: 0, y: 10)
            }
            .transition(.opacity)
            .zIndex(1_100)
        }
    }
}

private struct ContentViewExportPresentationHost<
    SubtitleVideoSheet: View,
    FCPXMLSheet: View,
    TaptionProjectSheet: View,
    LumaSheet: View
>: ViewModifier {
    @ObservedObject var exportPresentationStore: EditorExportPresentationStore
    let previewMode: Bool
    let srtExportDocumentProvider: () -> SRTExportDocument
    let srtExportFilename: String
    let onSRTExportCompletion: (Result<URL, Error>) -> Void
    let webVTTExportDocumentProvider: () -> WebVTTExportDocument
    let webVTTExportFilename: String
    let onWebVTTExportCompletion: (Result<URL, Error>) -> Void
    let textReportExportDocumentProvider: () -> TextReportExportDocument
    let textReportExportContentType: UTType
    let textReportExportFilename: String
    let onTextReportExportCompletion: (Result<URL, Error>) -> Void
    @ViewBuilder let subtitleVideoExportPickerSheet: () -> SubtitleVideoSheet
    @ViewBuilder let fcpxmlExportPickerSheet: () -> FCPXMLSheet
    @ViewBuilder let taptionProjectExportPickerSheet: () -> TaptionProjectSheet
    @ViewBuilder let lumaExportPickerSheet: () -> LumaSheet

    func body(content: Content) -> some View {
        content
            .fileExporter(
                isPresented: $exportPresentationStore.isSRTExportPresented,
                document: exportPresentationStore.isSRTExportPresented
                    ? srtExportDocumentProvider()
                    : SRTExportDocument(content: ""),
                contentType: UTType(filenameExtension: "srt") ?? .plainText,
                defaultFilename: srtExportFilename,
                onCompletion: onSRTExportCompletion
            )
            .fileExporter(
                isPresented: $exportPresentationStore.isWebVTTExportPresented,
                document: exportPresentationStore.isWebVTTExportPresented
                    ? webVTTExportDocumentProvider()
                    : WebVTTExportDocument(content: ""),
                contentType: WebVTTExportDocument.contentType,
                defaultFilename: webVTTExportFilename,
                onCompletion: onWebVTTExportCompletion
            )
            .fileExporter(
                isPresented: $exportPresentationStore.isTextReportExportPresented,
                document: exportPresentationStore.isTextReportExportPresented
                    ? textReportExportDocumentProvider()
                    : TextReportExportDocument(content: ""),
                contentType: textReportExportContentType,
                defaultFilename: textReportExportFilename,
                onCompletion: onTextReportExportCompletion
            )
            .background {
                Color.clear.sheet(
                    isPresented: previewMode
                        ? .constant(false)
                        : $exportPresentationStore.isSubtitleVideoExportPickerPresented,
                    content: subtitleVideoExportPickerSheet
                )
            }
            .background {
                Color.clear.sheet(
                    isPresented: previewMode
                        ? .constant(false)
                        : $exportPresentationStore.isFCPXMLExportPickerPresented,
                    content: fcpxmlExportPickerSheet
                )
            }
            .background {
                Color.clear.sheet(
                    isPresented: previewMode
                        ? .constant(false)
                        : $exportPresentationStore.isTaptionProjectExportPickerPresented,
                    content: taptionProjectExportPickerSheet
                )
            }
            .background {
                Color.clear.sheet(
                    isPresented: previewMode
                        ? .constant(false)
                        : $exportPresentationStore.isLumaExportPickerPresented,
                    content: lumaExportPickerSheet
                )
            }
    }
}

private extension View {
    /// Keeps each layer's huge concrete type off the 1 MB device main stack. Needed in
    /// every configuration: without it the Release editor overflows on opening media,
    /// which the simulator's 8 MB stack hides.
    func stackErased() -> AnyView {
        AnyView(self)
    }

    /// An overlay whose content is built when SwiftUI evaluates the wrapper's
    /// body, not in the caller's frame.
    func stackDeferredOverlay(_ content: @escaping () -> AnyView) -> some View {
        overlay { StackDeferredOverlay(content: content) }
    }
}

private struct StackDeferredOverlay: View {
    let content: () -> AnyView

    var body: some View {
        content()
    }
}

private extension ContentView {
    /// The per-send summary the user confirms: actual duration, actual upload
    /// size and the media the audio came from. No estimate, no other project.
    func sttEngineConsentMessage(_ request: STTEngineConsentRequest) -> String {
        let totalSeconds = max(0, Int(request.durationSeconds.rounded()))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        let duration: String
        if minutes > 0 {
            duration = appUILocalization.text(
                AppUIStrings.sttEngineDurationMinutesTemplate,
                replacements: [
                    "{minutes}": String(minutes),
                    "{seconds}": String(seconds)
                ]
            )
        } else {
            duration = appUILocalization.text(
                AppUIStrings.sttEngineDurationSecondsTemplate,
                replacements: ["{seconds}": String(seconds)]
            )
        }
        let megabytes = Double(request.byteCount) / 1_048_576
        let size = appUILocalization.text(
            AppUIStrings.sttEngineMegabyteTemplate,
            replacements: ["{size}": String(format: "%.1f", megabytes)]
        )
        return appUILocalization.text(
            AppUIStrings.sttEngineSendConsentMessage,
            replacements: [
                "{duration}": duration,
                "{size}": size
            ]
        )
    }
}

#Preview {
    ContentView(previewMode: true)
}
