import SwiftUI
import TaptionBottomMenuKit
import TaptionCoreEngine
import TaptionSpeechPolicy
import UIKit

struct PlaybackTransportFramePreferenceKey: PreferenceKey {
    static var defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

private struct PlaybackTransportFramesEnvironmentKey: EnvironmentKey {
    static let defaultValue: [CGRect] = []
}

extension EnvironmentValues {
    var playbackTransportFrames: [CGRect] {
        get { self[PlaybackTransportFramesEnvironmentKey.self] }
        set { self[PlaybackTransportFramesEnvironmentKey.self] = newValue }
    }
}

struct BottomMenuStatusLogView: View {
    let statusMessage: String
    var statusMessageStore: EditorStatusMessageStore? = nil
    var statusMessageOverride: String? = nil
    var isPortraitMode = false
    var layout = BottomMenuStatusPresentation.standardLayout

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.batchCaptionQueueCoordinator) private var queueCoordinator
    @State private var logState = BottomMenuStatusLogState()
    @State private var removalTasks: [UInt64: (generation: UInt64, task: Task<Void, Never>)] = [:]
    @State private var removalGeneration: UInt64 = 0

    var body: some View {
        if let queueCoordinator {
            BatchCaptionQueueStatusLogView(queue: queueCoordinator, isPortraitMode: isPortraitMode,
                layout: layout, fallback: { ordinaryLog })
        } else { ordinaryLog }
    }

    private var ordinaryLog: some View {
        // Owner 668 screenshot fix: the whole visible group is
        // vertically centered between the boundary line above and the device
        // bottom line. Landscape keeps up to three single-line entries;
        // portrait keeps one entry and lets its message wrap. The previous
        // fixed-height bottom-anchored slots let the newest line hug the
        // screen's bottom edge with no margin at all.
        GeometryReader { proxy in
            VStack(
                alignment: .center,
                spacing: layout.lineSpacing
            ) {
                ForEach(logState.displayEntries(isPortraitMode: isPortraitMode)) { entry in
                    row(for: entry)
                }
            }
            .frame(maxWidth: 420)
            .position(
                x: proxy.size.width / 2,
                y: BottomMenuStatusPresentation.statusLogGroupCenterY(
                    inFooterBandHeight: proxy.size.height
                )
            )
        }
        .animation(.easeOut(duration: 0.16), value: logState.displayEntries)
        .allowsHitTesting(false)
        // `.contain`, not `.combine`: combining flattened the visible entries
        // into one opaque element, so neither a user nor a test could tell how
        // many messages were on screen or read them individually.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("label.status_log")
        .onAppear {
            enqueue(statusMessageOverride ?? statusMessageStore?.statusMessage ?? statusMessage)
        }
        .onChange(of: statusMessage) { _, message in
            guard statusMessageStore == nil, statusMessageOverride == nil else { return }
            enqueue(message)
        }
        .modifier(
            BottomMenuStatusStoreObserver(
                statusMessageStore: statusMessageStore,
                statusMessageOverride: statusMessageOverride,
                onMessageChanged: { enqueue($0) }
            )
        )
        .onReceive(
            NotificationCenter.default.publisher(for: .taptionEditorStatusEvent)
        ) { notification in
            guard let message = notification.userInfo?[EditorStatusEventCenter.messageKey] as? String else {
                return
            }
            let replacements = notification.userInfo?[
                EditorStatusEventCenter.replacementsKey
            ] as? [String: String] ?? [:]
            enqueue(message, replacements: replacements)
        }
    }

    /// Owner directive: each line carries more than the bare sentence now. The
    /// timestamp is the leading token so a run of messages reads as a log
    /// rather than a single blinking status, and it uses the muted palette
    /// token so it recedes behind the message in both themes.
    ///
    /// Types are spelled out and the styling is precomputed: as one inline
    /// expression this exceeded the type checker's budget.
    @ViewBuilder
    private func row(for entry: BottomMenuStatusLogState.Entry) -> some View {
        let isFailure: Bool = entry.severity == .failure
        let palette = editorInterfaceSettings.palette
        let messageColor: Color = isFailure ? palette.accentWarning : palette.secondaryText
        let messageWeight: Font.Weight = isFailure ? .semibold : .medium
        let timestampSize: CGFloat = max(1, layout.fontSize - 1)
        let text: String = displayText(for: entry)

        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(entry.timestampLabel)
                .font(.system(size: timestampSize, weight: .regular).monospacedDigit())
                .foregroundStyle(palette.mutedText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            // Minimal severity treatment, required for the failure detail to
            // read as a failure: without it a long "… failed: <reason>" line
            // looks identical to routine progress. Palette tokens only, so
            // both themes hold.
            Text(text)
                .font(.system(size: layout.fontSize, weight: messageWeight))
                .foregroundStyle(messageColor)
                .lineLimit(
                    BottomMenuStatusPresentation.messageLineLimit(
                        isPortraitMode: isPortraitMode
                    )
                )
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: isPortraitMode)
        }
        .frame(minHeight: layout.lineHeight)
        .frame(height: isPortraitMode ? nil : layout.lineHeight)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(entry.accessibilityIdentifier)
        .accessibilityValue("\(entry.timestampLabel) \(text)")
    }

    /// The template crosses the notification boundary intact, so it is
    /// localized here and only then filled — a pre-filled string would no
    /// longer match any catalog source.
    private func displayText(for entry: BottomMenuStatusLogState.Entry) -> String {
        appUILocalization.text(entry.message, replacements: entry.replacements)
    }

    private func enqueue(_ message: String, replacements: [String: String] = [:]) {
        let now = Date.timeIntervalSinceReferenceDate
        var updated = logState
        guard let entryID = updated.enqueue(
            message,
            now: now,
            replacements: replacements
        ) else {
            if updated != logState {
                logState = updated
            }
            return
        }
        withAnimation(.easeOut(duration: 0.16)) {
            logState = updated
        }
        // Review A10: keyed + cancellable so rapid status churn doesn't pile
        // up sleepers that outlive the view. Also means a coalesced progress
        // update (same id) restarts
        // its own timer instead of expiring on the first update's schedule.
        removalTasks[entryID]?.task.cancel()
        let dwell = BottomMenuStatusPresentation.visibleDuration(
            for: BottomMenuStatusPresentation.severity(for: message)
        )
        removalGeneration &+= 1
        let generation = removalGeneration
        let removal = Task { @MainActor in
            // A cancelled predecessor unwinds after its replacement is already
            // stored under the same id; it must only clear its own entry.
            defer {
                if removalTasks[entryID]?.generation == generation {
                    removalTasks[entryID] = nil
                }
            }
            try? await Task.sleep(for: .seconds(dwell))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.20)) {
                logState.remove(id: entryID)
            }
        }
        removalTasks[entryID] = (generation, removal)
    }
}

struct BottomMenuBarView: View {
    let statusMessage: String
    var statusMessageStore: EditorStatusMessageStore? = nil
    var statusMessageOverride: String? = nil
    var isPortraitMode = false
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    let onProjectMenuPopup: () -> Void
    var onImportProjectFile: () -> Void = {}
    var onPresentProjectExport: () -> Void = {}
    let whisperRecognitionMenuState: WhisperRecognitionMenuState
    let showsSTT2CandidateControls: Bool
    /// The single 자동 자막 entry point. The standalone 영상 분석 button is gone;
    /// its VAD, cut-analysis and speaker tabs live inside this menu now.
    let onSTTRecognitionMenu: () -> Void
    /// Video analysis (VAD or cut analysis) currently running — tints the
    /// merged menu button blue like Auto Caption does while recognizing
    /// (owner request).
    var isVideoAnalysisRunning = false
    var isClipAnalysisRunStageActive = false
    /// Determinate 0…1 progress for clip (video) analysis; `nil` = idle. Drives
    /// the thin bar under the merged Auto Caption menu button, mirroring the
    /// recognition bar (owner request).
    var clipAnalysisProgress: Double? = nil
    let onVoice: () -> Void
    let onSettings: () -> Void
    let isVoiceEnabled: Bool
    let showsVoiceMenu: Bool
    let showsFCPXMLMenu: Bool
    let showsLumaMenu: Bool
    let isVoiceScriptModeActive: Bool
    let isVoiceScriptRecordingActive: Bool
    let isVideoLoaded: Bool
    let isPlaying: Bool
    var isClipEditTargetActive = false
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onTabTiming: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    var onSlice: () -> Void = {}
    var isSliceEnabled: Bool = false
    var isSliceMergeAction = false
    var onToggleSliceTarget: (() -> Void)? = nil
    var isEditActionEnabled: Bool = false
    var isEditModeActive: Bool = false
    var onToggleEditMode: (() -> Void)? = nil
    var isEraseClipActionEnabled: Bool = false
    var isEraseSubtitleActionEnabled: Bool = false
    var onEraseClipSegment: (() -> Void)? = nil
    var onEraseSubtitleSegment: (() -> Void)? = nil
    var onEraserTargetChanged: ((TimelineSliceEditTarget) -> Void)? = nil
    let onSaveSRT: () -> Void
    let onSubtitleStyleExport: () -> Void
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let onExportLuma: () -> Void
    var onShowChapterList: () -> Void = {}
    let onStyle: () -> Void
    /// Phone Phase 1 (batch 2026-08-04 #10): opens the 더보기 popup that
    /// absorbed the retired video-overlay hamburger. Unused on iPad.
    var onPhoneMoreMenu: () -> Void = {}
    /// IPHN019A1 stage 2: undo for the collapsed iPhone transport pill while
    /// the keyboard covers the key column (`PHNCHR1105`).
    var onPhoneUndo: (() -> Void)? = nil
    /// IPHN019A1 stage 4: quick icons on the phone tab bar.
    var onPhoneRedo: (() -> Void)? = nil
    var onPhoneExport: (() -> Void)? = nil
    /// IPHNUX1107: non-nil on iPhone portrait; the dock replaces the tab row.
    var phoneToolDock: PhoneToolDockActions? = nil
    let isPremiumActive: Bool
    let transportLiftAdjustment: CGFloat
    /// Owner 07-29 reposition guide: the lift the TOP lane would use regardless
    /// of the current setting, so the dashed destination rule can be drawn while
    /// the transport still sits in the bottom lane.
    var prospectiveTopTransportLiftAdjustment: CGFloat = 0
    /// Phase 2 (batch 2026-08-04 #10): the phone portrait pill's anchored lift
    /// from `PhoneTransportPillPlacement`. iPad ignores it.
    var phoneAnchoredPillLift: CGFloat? = nil
    var isMainPlaybackWidgetVisible = true
    /// `nil` disables reposition mode entirely for this bar.
    var onCommitPlaybackWidgetPosition: ((EditorInterfaceSettings.PlaybackWidgetPosition) -> Void)? = nil
    let locksPlaybackTransportToKeyboardEdge: Bool
    var selectedMenuID: BottomMenuItemID?
    let onHelp: () -> Void
    let onExit: () -> Void

    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                PadBottomMenuBarView(
                    statusMessage: statusMessage,
                    statusMessageStore: statusMessageStore,
                    statusMessageOverride: statusMessageOverride,
                    isPortraitMode: isPortraitMode,
                    onOpenFiles: onOpenFiles,
                    onOpenVideo: onOpenVideo,
                    onOpenProjectFile: onOpenProjectFile,
                    onProjectMenuPopup: onProjectMenuPopup,
                    onImportProjectFile: onImportProjectFile,
                    onPresentProjectExport: onPresentProjectExport,
                    whisperRecognitionMenuState: whisperRecognitionMenuState,
                    showsSTT2CandidateControls: showsSTT2CandidateControls,
                    onSTTRecognitionMenu: onSTTRecognitionMenu,
                    isVideoAnalysisRunning: isVideoAnalysisRunning,
                    isClipAnalysisRunStageActive: isClipAnalysisRunStageActive,
                    clipAnalysisProgress: clipAnalysisProgress,
                    onVoice: onVoice,
                    onSettings: onSettings,
                    isVoiceEnabled: isVoiceEnabled,
                    showsVoiceMenu: showsVoiceMenu,
                    isVoiceScriptModeActive: isVoiceScriptModeActive,
                    isVoiceScriptRecordingActive: isVoiceScriptRecordingActive,
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    isClipEditTargetActive: isClipEditTargetActive,
                    onJumpBackward: onJumpBackward,
                    onStepBackwardFrame: onStepBackwardFrame,
                    onTogglePlayback: onTogglePlayback,
                    onTabTiming: onTabTiming,
                    onStepForwardFrame: onStepForwardFrame,
                    onJumpForward: onJumpForward,
                    onSlice: onSlice,
                    isSliceEnabled: isSliceEnabled,
                    isSliceMergeAction: isSliceMergeAction,
                    onToggleSliceTarget: onToggleSliceTarget,
                    isEditActionEnabled: isEditActionEnabled,
                    isEditModeActive: isEditModeActive,
                    onToggleEditMode: onToggleEditMode,
                    isEraseClipActionEnabled: isEraseClipActionEnabled,
                    isEraseSubtitleActionEnabled: isEraseSubtitleActionEnabled,
                    onEraseClipSegment: onEraseClipSegment,
                    onEraseSubtitleSegment: onEraseSubtitleSegment,
                    onEraserTargetChanged: onEraserTargetChanged,
                    onSaveSRT: onSaveSRT,
                    onSubtitleStyleExport: onSubtitleStyleExport,
                    onShowChapterList: onShowChapterList,
                    onStyle: onStyle,
                    isPremiumActive: isPremiumActive,
                    transportLiftAdjustment: transportLiftAdjustment,
                    prospectiveTopTransportLiftAdjustment: prospectiveTopTransportLiftAdjustment,
                    isMainPlaybackWidgetVisible: isMainPlaybackWidgetVisible,
                    onCommitPlaybackWidgetPosition: onCommitPlaybackWidgetPosition,
                    locksPlaybackTransportToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
                    selectedMenuID: selectedMenuID,
                    onHelp: onHelp,
                    onExit: onExit
                )
            } else {
                // Phone Phase 1: the tab bar owns only its five tab actions
                // plus 더보기 — everything else (project, exports, settings,
                // help, exit …) reaches the phone user through the canvas-level
                // PhoneMoreMenuPopupView, so it is not threaded through here.
                PhoneBottomMenuBarView(
                    onOpenFiles: onOpenFiles,
                    onVoice: onVoice,
                    onShowChapterList: onShowChapterList,
                    onStyle: onStyle,
                    onSTTRecognitionMenu: onSTTRecognitionMenu,
                    onMoreMenu: onPhoneMoreMenu,
                    onUndo: onPhoneUndo,
                    onSave: onSaveSRT,
                    onExport: onPhoneExport ?? onSubtitleStyleExport,
                    onRedo: onPhoneRedo,
                    isVideoAnalysisRunning: isVideoAnalysisRunning,
                    isVoiceEnabled: isVoiceEnabled,
                    showsVoiceMenu: showsVoiceMenu,
                    isVoiceScriptModeActive: isVoiceScriptModeActive,
                    isVoiceScriptRecordingActive: isVoiceScriptRecordingActive,
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    isClipEditTargetActive: isClipEditTargetActive,
                    onJumpBackward: onJumpBackward,
                    onStepBackwardFrame: onStepBackwardFrame,
                    onTogglePlayback: onTogglePlayback,
                    onTabTiming: onTabTiming,
                    onStepForwardFrame: onStepForwardFrame,
                    onJumpForward: onJumpForward,
                    onSlice: onSlice,
                    isSliceEnabled: isSliceEnabled,
                    isSliceMergeAction: isSliceMergeAction,
                    onToggleSliceTarget: onToggleSliceTarget,
                    isEditActionEnabled: isEditActionEnabled,
                    isEditModeActive: isEditModeActive,
                    onToggleEditMode: onToggleEditMode,
                    isEraseClipActionEnabled: isEraseClipActionEnabled,
                    isEraseSubtitleActionEnabled: isEraseSubtitleActionEnabled,
                    onEraseClipSegment: onEraseClipSegment,
                    onEraseSubtitleSegment: onEraseSubtitleSegment,
                    onEraserTargetChanged: onEraserTargetChanged,
                    transportLiftAdjustment: transportLiftAdjustment,
                    prospectiveTopTransportLiftAdjustment: prospectiveTopTransportLiftAdjustment,
                    phoneAnchoredPillLift: phoneAnchoredPillLift,
                    isMainPlaybackWidgetVisible: isMainPlaybackWidgetVisible,
                    onCommitPlaybackWidgetPosition: onCommitPlaybackWidgetPosition,
                    locksPlaybackTransportToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
                    selectedMenuID: selectedMenuID,
                    phoneToolDock: phoneToolDock
                )
            }
        }
    }
}

/// Canvas-owned project actions used by the iPad bottom menu.
///
/// `Menu` renders a system popover whose material, typography and safe-area
/// placement do not follow the editor palette. Keep the project actions in the
/// same full-surface owner as the other Canvas popups so its scrim, card chrome
/// and dismissal behavior remain theme-consistent without duplicating project
/// state or behavior.
struct ProjectMenuPopupView: View {
    let onPresentProjectExport: () -> Void
    let onImportProjectFile: () -> Void
    let onOpenProjectFile: () -> Void
    /// Media Manager (`MEDMGR1104`).
    let onOpenMediaManager: () -> Void
    /// Review Package (`REVPKG1104`).
    let onOpenReviewPackage: () -> Void
    let onOpenSpeechCleanup: () -> Void
    /// Avatar Packs (`AVTPCK1104`).
    let onOpenAvatarPacks: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        // Owner batch 2026-08-04 #4: this popup rises from the bottom menu
        // that opened it, matching the Canvas popup's anchored-near-its-button
        // placement, instead of floating centered.
        //
        // Owner 2026-08-05 ("하단 프로젝트를 누르면 팝업이 왼족 하단 정렬로
        // 열리게"): the card is anchored to the BOTTOM-LEFT corner of the
        // canvas. The bottom edge is unchanged — it still rises out of the menu
        // band — only the horizontal anchor moves from center to leading, with
        // `ProjectMenuPopupPlacement.leadingInset` of margin. The sibling
        // `PhoneMoreMenuPopupView` deliberately keeps its own placement.
        ZStack(alignment: .bottomLeading) {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
                    Image(systemName: "folder.fill")
                        .font(.system(
                            size: TaptionPopupMetrics.iconSlotWidth,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)

                    Text(appUILocalization.text(AppUIStrings.projectMenuTitle))
                        .taptionPopupTextStyle(
                            .title,
                            palette: editorInterfaceSettings.palette
                        )
                        .lineLimit(1)

                    Spacer(minLength: 4)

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
                    .accessibilityLabel(
                        appUILocalization.text(AppUIStrings.subtitleStyleCancelTitle)
                    )
                    .accessibilityIdentifier("button.project_menu.close")
                }

                Divider()
                    .overlay(editorInterfaceSettings.palette.decorativeDivider)

                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    TaptionPopupCommandRow(
                        title: appUILocalization.text(AppUIStrings.projectMenuExport),
                        systemImage: "square.and.arrow.up",
                        opensDestinationHint: BottomMenuNavigationHint.text(
                            title: appUILocalization.text(AppUIStrings.projectMenuExport),
                            localization: appUILocalization
                        ),
                        action: onPresentProjectExport
                    )
                    .accessibilityIdentifier("button.project_menu.export")

                    TaptionPopupCommandRow(
                        title: appUILocalization.text(AppUIStrings.projectMenuOpen),
                        systemImage: "folder",
                        action: onOpenProjectFile
                    )
                    .accessibilityIdentifier("button.project_menu.open")

                    TaptionPopupCommandRow(
                        title: appUILocalization.text(AppUIStrings.projectMenuMediaManager),
                        systemImage: "film.stack",
                        opensDestinationHint: BottomMenuNavigationHint.text(
                            title: appUILocalization.text(AppUIStrings.projectMenuMediaManager),
                            localization: appUILocalization
                        ),
                        action: onOpenMediaManager
                    )
                    .accessibilityIdentifier("button.project_menu.media_manager")

                    TaptionPopupCommandRow(
                        title: appUILocalization.text(AppUIStrings.projectMenuReviewPackage),
                        systemImage: "text.bubble",
                        opensDestinationHint: BottomMenuNavigationHint.text(
                            title: appUILocalization.text(AppUIStrings.projectMenuReviewPackage),
                            localization: appUILocalization
                        ),
                        action: onOpenReviewPackage
                    )
                    .accessibilityIdentifier("button.project_menu.review_package")

                    TaptionPopupCommandRow(
                        title: appUILocalization.text(AppUIStrings.projectMenuSpeechCleanup),
                        systemImage: "waveform.path.badge.minus",
                        opensDestinationHint: BottomMenuNavigationHint.text(
                            title: appUILocalization.text(AppUIStrings.projectMenuSpeechCleanup),
                            localization: appUILocalization
                        ),
                        action: onOpenSpeechCleanup
                    )
                    .accessibilityIdentifier("button.project_menu.speech_cleanup")

                    TaptionPopupCommandRow(
                        title: appUILocalization.text(AppUIStrings.projectMenuAvatarPacks),
                        systemImage: "person.crop.square.on.square.angled",
                        opensDestinationHint: BottomMenuNavigationHint.text(
                            title: appUILocalization.text(AppUIStrings.projectMenuAvatarPacks),
                            localization: appUILocalization
                        ),
                        action: onOpenAvatarPacks
                    )
                    .accessibilityIdentifier("button.project_menu.avatar_packs")
                }
            }
            .padding(TaptionPopupMetrics.contentPadding)
            .frame(width: ProjectMenuPopupPlacement.cardWidth, alignment: .topLeading)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.leading, ProjectMenuPopupPlacement.leadingInset)
            .padding(.bottom, ProjectMenuPopupPlacement.bottomInset)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.project_menu")
    }
}

/// Owner 2026-08-05: "하단 프로젝트를 누르면 팝업이 왼족 하단 정렬로 열리게."
///
/// The project popup's anchor, kept as one named policy so the alignment is a
/// pinnable value rather than a literal buried in a view body.
///
/// `leadingInset` is the app's standard padding, NOT the status log's 40pt
/// `stripLeadingInset`: that constant is a width-derivation inset for a
/// CENTERED strip, so reusing it as a left margin would push the card inward
/// rather than align it left. 16pt is the same margin the card already uses
/// inside itself, so the popup reads as flush with the menu band's left region.
nonisolated enum ProjectMenuPopupPlacement {
    static let cardWidth: CGFloat = TaptionPopupMetrics.menuWidth
    static let leadingInset: CGFloat = TaptionPopupMetrics.contentPadding
    static let bottomInset: CGFloat =
        TaptionControlMetrics.minimumTouchTargetHeight
            + TaptionPopupMetrics.contentPadding
    static let alignment: Alignment = .bottomLeading

    /// A portrait iPhone card spans the width between the insets (`PHNCHR1105`).
    static func cardWidth(containerWidth: CGFloat) -> CGFloat {
        containerWidth < 520 ? max(cardWidth, containerWidth - leadingInset * 2) : cardWidth
    }
}

/// Phone Phase 1 (batch 2026-08-04 #10): the 더보기 tab opens this in-canvas
/// popup. It absorbed 영상 분석·설정·도움말·저장 plus every action of the
/// retired video-overlay hamburger; the row set and order are declared by
/// `PhoneTabBarCatalog.moreMenuActionIDs` so this surface and the 1:1
/// reachability test (`PhoneTabBarCatalogTests`) cannot drift apart.
struct PhoneMoreMenuPopupView: View {
    let showsFCPXMLMenu: Bool
    let showsLumaMenu: Bool
    let onSave: () -> Void
    let onSubtitleStyleExport: () -> Void
    let onOpenVideo: () -> Void
    let onPresentProjectExport: () -> Void
    let onImportProjectFile: () -> Void
    let onOpenProjectFile: () -> Void
    /// Media Manager (`MEDMGR1104`).
    let onOpenMediaManager: () -> Void
    /// Review Package (`REVPKG1104`).
    let onOpenReviewPackage: () -> Void
    let onOpenSpeechCleanup: () -> Void
    /// Avatar Packs (`AVTPCK1104`).
    let onOpenAvatarPacks: () -> Void
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let onExportLuma: () -> Void
    let onExit: () -> Void
    let onSettings: () -> Void
    let onHelp: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        // IPHN019A1: a full-width sheet from the bottom edge instead of a
        // floating card; groups are separated by hairlines, not row borders.
        TaptionPhoneSheet(
            accessibilityID: "popup.phone_more_menu",
            onDismiss: onDismiss
        ) {
            header
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(
                    PhoneTabBarCatalog.moreMenuActionIDs.filter { $0 != .projectImport },
                    id: \.rawValue
                ) { actionID in
                    if startsGroup(actionID) {
                        Divider()
                            .overlay(editorInterfaceSettings.palette.decorativeDivider)
                            .padding(.vertical, TaptionPopupMetrics.rowSpacing)
                    }
                    row(for: actionID)
                }
            }
        }
    }

    /// Save/output, project, FCPXML/Luma and app actions read as four groups;
    /// the order stays `PhoneTabBarCatalog.moreMenuActionIDs`. A hidden
    /// FCPXML section hands its divider to Luma so no two lines stack.
    private func startsGroup(_ actionID: PhoneTabBarActionID) -> Bool {
        switch actionID {
        case .projectExport, .exit: return true
        case .fcpxmlIPad: return showsFCPXMLMenu
        case .luma: return !showsFCPXMLMenu && showsLumaMenu
        default: return false
        }
    }

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
            Image(systemName: "ellipsis.circle.fill")
                .font(.system(
                    size: TaptionPopupMetrics.iconSlotWidth,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)

            Text(appUILocalization.text(key: "menu.more", source: AppUIStrings.moreMenuTitle))
                .taptionPopupTextStyle(
                    .title,
                    palette: editorInterfaceSettings.palette
                )
                .lineLimit(1)

            Spacer(minLength: 4)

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
            .accessibilityLabel(appUILocalization.text("Close"))
            .accessibilityIdentifier("button.phone_more_menu.close")
        }
    }

    /// One row per catalog action, in catalog order. FCPXML/Luma keep exactly
    /// the visibility gates the hamburger applied.
    @ViewBuilder
    private func row(for actionID: PhoneTabBarActionID) -> some View {
        switch actionID {
        case .save:
            commandRow(
                actionID,
                title: AppUIStrings.saveMenuTitle,
                systemImage: "square.and.arrow.down",
                action: onSave
            )
        case .subtitleExport:
            commandRow(
                actionID,
                opensDestination: true,
                title: AppUIStrings.subtitleStyleFooterExportAccessibilityTitle,
                systemImage: "square.and.arrow.up",
                action: onSubtitleStyleExport
            )
        case .openVideo:
            commandRow(
                actionID,
                title: AppUIStrings.openVideoMenuTitle,
                systemImage: "film",
                action: onOpenVideo
            )
        case .projectExport:
            commandRow(
                actionID,
                opensDestination: true,
                title: AppUIStrings.projectMenuExport,
                systemImage: "arrow.up.doc",
                action: onPresentProjectExport
            )
        case .projectImport:
            commandRow(
                actionID,
                title: AppUIStrings.projectMenuImport,
                systemImage: "square.and.arrow.down",
                action: onImportProjectFile
            )
        case .projectOpen:
            commandRow(
                actionID,
                title: AppUIStrings.projectMenuOpen,
                systemImage: "folder",
                action: onOpenProjectFile
            )
            // Beside Open, not a catalog action: this row opens no tab destination.
            TaptionPopupCommandRow(
                title: appUILocalization.text(AppUIStrings.projectMenuMediaManager),
                systemImage: "rectangle.stack",
                opensDestinationHint: BottomMenuNavigationHint.text(
                    title: appUILocalization.text(AppUIStrings.projectMenuMediaManager),
                    localization: appUILocalization
                ),
                showsRowChrome: false,
                action: onOpenMediaManager
            )
            .accessibilityIdentifier("button.phone_more_menu.media_manager")
            TaptionPopupCommandRow(
                title: appUILocalization.text(AppUIStrings.projectMenuReviewPackage),
                systemImage: "text.bubble",
                opensDestinationHint: BottomMenuNavigationHint.text(
                    title: appUILocalization.text(AppUIStrings.projectMenuReviewPackage),
                    localization: appUILocalization
                ),
                showsRowChrome: false,
                action: onOpenReviewPackage
            )
            .accessibilityIdentifier("button.phone_more_menu.review_package")
            TaptionPopupCommandRow(
                title: appUILocalization.text(AppUIStrings.projectMenuSpeechCleanup),
                systemImage: "waveform.path.badge.minus",
                opensDestinationHint: BottomMenuNavigationHint.text(
                    title: appUILocalization.text(AppUIStrings.projectMenuSpeechCleanup),
                    localization: appUILocalization
                ),
                showsRowChrome: false,
                action: onOpenSpeechCleanup
            )
            .accessibilityIdentifier("button.phone_more_menu.speech_cleanup")
            TaptionPopupCommandRow(
                title: appUILocalization.text(AppUIStrings.projectMenuAvatarPacks),
                systemImage: "person.crop.square.on.square.angled",
                opensDestinationHint: BottomMenuNavigationHint.text(
                    title: appUILocalization.text(AppUIStrings.projectMenuAvatarPacks),
                    localization: appUILocalization
                ),
                showsRowChrome: false,
                action: onOpenAvatarPacks
            )
            .accessibilityIdentifier("button.phone_more_menu.avatar_packs")
        case .fcpxmlIPad:
            if showsFCPXMLMenu {
                sectionLabel(AppUIStrings.fcpxmlExportMenuTitle)
                commandRow(
                    actionID,
                    title: AppUIStrings.fcpxmlExportIPadMenuTitle,
                    systemImage: "ipad",
                    action: { onExportFCPXML(.ipad) }
                )
            }
        case .fcpxmlMacBook:
            if showsFCPXMLMenu {
                commandRow(
                    actionID,
                    title: AppUIStrings.fcpxmlExportMacBookMenuTitle,
                    systemImage: "laptopcomputer",
                    action: { onExportFCPXML(.macbook) }
                )
            }
        case .fcpxmlExcludeVideo:
            if showsFCPXMLMenu {
                commandRow(
                    actionID,
                    title: AppUIStrings.fcpxmlExportExcludeVideoMenuTitle,
                    systemImage: "video.slash",
                    action: { onExportFCPXML(.excludeVideo) }
                )
            }
        case .luma:
            if showsLumaMenu {
                commandRow(
                    actionID,
                    title: AppUIStrings.lumaMenuTitle,
                    systemImage: "sun.max",
                    action: onExportLuma
                )
            }
        case .exit:
            commandRow(
                actionID,
                opensDestination: true,
                title: AppUIStrings.editorHomeMenuTitle,
                systemImage: "house",
                action: onExit
            )
        case .settings:
            commandRow(
                actionID,
                opensDestination: true,
                title: AppUIStrings.settingsMenuTitle,
                systemImage: "gearshape",
                action: onSettings
            )
        case .help:
            commandRow(
                actionID,
                opensDestination: true,
                title: AppUIStrings.helpMenuTitle,
                systemImage: "questionmark.circle",
                action: onHelp
            )
        case .openFiles, .voice, .youTubeChapters, .style, .stt:
            // Tab-bar actions never render here; the catalog keeps the two
            // surfaces disjoint and the mapping test enforces it.
            EmptyView()
        }
    }

    private func commandRow(
        _ actionID: PhoneTabBarActionID,
        opensDestination: Bool = false,
        title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        let localizedTitle = appUILocalization.text(title)
        return TaptionPopupCommandRow(
            title: localizedTitle,
            systemImage: systemImage,
            opensDestinationHint: opensDestination
                ? BottomMenuNavigationHint.text(
                    title: localizedTitle,
                    localization: appUILocalization
                )
                : nil,
            showsRowChrome: false,
            action: action
        )
        .accessibilityIdentifier(PhoneTabBarCatalog.accessibilityID(for: actionID))
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(appUILocalization.text(title))
            .taptionPopupTextStyle(
                .metadata,
                palette: editorInterfaceSettings.palette
            )
            .textCase(.uppercase)
            .padding(.top, TaptionDesignMetrics.hairlineSpacing)
    }
}

struct STTRecognitionMenuButton: View {
    let state: WhisperRecognitionMenuState
    var showsSTT2CandidateControls = false
    let selectedMenuID: BottomMenuItemID?
    var compact = false
    var showsInlineProgress = true
    var isClipAnalysisRunning = false
    /// Determinate clip (cut) analysis progress. The merged menu starts cut
    /// analysis too, so this entry shows it exactly the way the retired
    /// 영상 분석 button did when recognition itself is not the active lane.
    var clipAnalysisProgress: Double? = nil
    let onPresentMenu: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var isRecognizing: Bool {
        state.phase == .recognizing
    }

    private var visibleProgressFraction: Double? {
        // Owner: model DOWNLOAD progress lives on the model row itself (the
        // whole box fills) — the main-menu bar shows a RUN. Recognition owns
        // the bar while it runs; otherwise a cut-analysis run started from the
        // same merged menu keeps the bar it had under 영상 분석.
        guard showsInlineProgress else { return nil }
        if isClipAnalysisRunning { return clipAnalysisProgress ?? 0 }
        if isRecognizing { return state.progressFraction }
        return clipAnalysisProgress
    }

    private var progressTint: Color { editorInterfaceSettings.palette.bottomMenuIconProgress }

    var body: some View {
        Button {
            BottomMenuTapDiagnostics.recordTap(
                menuID: .stt,
                isEnabled: true,
                isSelected: selectedMenuID == .stt,
                surface: compact ? "phone_bottom_menu" : "bottom_menu"
            )
            onPresentMenu()
        } label: {
            BottomMenuTextLabel(
                title: sttMenuTitle,
                iconDescriptor: BottomMenuIconCatalog.descriptor(
                    for: .stt,
                    isSelected: selectedMenuID == .stt
                ),
                fontSize: compact ? 13 : 16,
                iconSize: compact ? 20.7 : 22.5,
                minWidth: compact ? 44 : 56,
                minHeight: compact ? 30 : 34,
                progressFraction: visibleProgressFraction,
                progressAccessibilityID: "progress.stt_recognition",
                progressTint: progressTint,
                reservesProgressSlot: showsInlineProgress,
                showsActivityDot: isRecognizing && !showsInlineProgress,
                activityDotColor: editorInterfaceSettings.palette.bottomMenuIconProgress
            )
        }
        .buttonStyle(
            BottomMenuTextButtonStyle(
                isEnabled: true,
                isSelected: selectedMenuID == .stt,
                textOffsetY: BottomMenuItemPresentation.loweredTextOffsetY(
                    forControlHeight: compact ? 30 : 34
                )
            )
        )
        .helpCoreTutorialAnchor(.autoCaption)
        // On iPad the progressive blue label fill must remain visible while
        // recognition advances. A solid blue override is reserved for compact
        // layouts that intentionally hide inline progress.
        .environment(
            \.bottomMenuOverrideColor,
            BottomMenuProgressPresentation.usesSolidSTTActivityTint(
                isRecognizing: isRecognizing,
                showsInlineProgress: showsInlineProgress
            ) ? editorInterfaceSettings.palette.bottomMenuIconProgress : nil
        )
        .accessibilityLabel(sttMenuTitle)
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("button.stt_recognition")
        .bottomMenuItemAffordance(
            itemID: .stt,
            title: sttMenuTitle,
            localization: appUILocalization
        )
    }

    private var sttMenuTitle: String {
        appUILocalization.text(key: "menu.stt", source: AppUIStrings.sttMenuTitle)
    }

    private var accessibilityValue: String {
        var values = [
            selectedDescriptor?.displayName ?? state.selectedModelID.rawValue,
            state.phase.rawValue,
            state.detailText
        ]
        if showsSTT2CandidateControls {
            values.insert(state.compactEnsembleStatusText, at: 2)
        }
        return values.joined(separator: " | ")
    }
}

enum BottomMenuIconDescriptor: Equatable {
    case system(String)
    case templateAsset(String)
}

enum BottomMenuIconCatalog {
    static func descriptor(
        for itemID: BottomMenuItemID,
        isSelected: Bool
    ) -> BottomMenuIconDescriptor {
        switch itemID {
        case .exit:
            return .system("house")
        case .openFiles:
            return .system("doc")
        case .openVideo:
            return .system("photo")
        case .openProject:
            return .system("folder")
        case .save:
            return .system("externaldrive")
        case .subtitleExport:
            return .system("square.and.arrow.up")
        case .voice:
            return .system("person.wave.2")
        case .youTubeChapters:
            return .system("flag")
        case .style:
            return .system("textformat")
        case .stt:
            return .templateAsset("BottomMenuAutoCaption")
        case .settings:
            return .system("gearshape")
        case .help:
            return .system("questionmark.circle")
        case .fcpxml:
            return .system("doc.badge.gearshape")
        case .luma:
            return .system("circle.lefthalf.filled")
        }
    }
}

private struct BottomMenuIconGlyph: View {
    let descriptor: BottomMenuIconDescriptor
    let size: CGFloat

    var body: some View {
        Group {
            switch descriptor {
            case .system(let name):
                Image(systemName: name)
                    .font(.system(size: size, weight: .thin))
                    .symbolRenderingMode(.monochrome)
            case .templateAsset(let name):
                Image(name)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

struct BottomMenuTextLabel: View {
    let title: String
    var iconDescriptor: BottomMenuIconDescriptor? = nil
    var fontSize: CGFloat = 16
    var iconSize: CGFloat = 22.5
    var minWidth: CGFloat = 44
    var minHeight: CGFloat = 34
    var horizontalHitInset: CGFloat = 0
    var showsPremiumBadge = false
    var progressFraction: Double? = nil
    var progressAccessibilityID: String? = nil
    var progressTint: Color? = nil
    var reservesProgressSlot = false
    var showsActivityDot = false
    var activityDotColor: Color = EditorAccentThemeRuntime.currentTheme.darkAccent

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @ViewBuilder
    private func iconContent(includesTitle: Bool) -> some View {
        if let iconDescriptor {
            BottomMenuIconGlyph(
                descriptor: iconDescriptor,
                size: iconSize
            )
        } else {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
    }

    private var visibleContent: some View {
        iconContent(includesTitle: true)
    }

    var body: some View {
        // Progress is shown by filling the label TEXT itself left→right with the
        // progress tint (owner request), instead of a separate inline bar under
        // the label that was getting clipped by the menu row. The base text keeps
        // its inherited color; an identically-styled tinted copy is overlaid and
        // masked to the visible fill fraction, so the glyphs fill blue as the
        // work progresses.
        visibleContent
            .overlay(alignment: .leading) {
                if let progressFraction {
                    GeometryReader { proxy in
                        iconContent(includesTitle: false)
                            .foregroundStyle(
                                progressTint
                                    ?? editorInterfaceSettings.palette.bottomMenuIconProgress
                            )
                            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                            .mask(alignment: .leading) {
                                Rectangle()
                                    .frame(
                                        width: proxy.size.width
                                            * BottomMenuProgressPresentation.visibleFillFraction(progressFraction)
                                    )
                            }
                    }
                    .allowsHitTesting(false)
                    .accessibilityIdentifier(progressAccessibilityID ?? "progress.bottom_menu")
                    .accessibilityValue(
                        "\(Int((BottomMenuProgressPresentation.visibleFillFraction(progressFraction) * 100).rounded())) percent"
                    )
                    .animation(.easeInOut(duration: 0.25), value: progressFraction)
                }
            }
            .frame(minWidth: minWidth, minHeight: minHeight)
            // Owner (build 38) button audit: the iPad menu items presented a
            // 34pt finger target while the phone tab items presented 44pt. The
            // target is grown to the full 44pt band WITHOUT changing the
            // reported layout size, so the label, the band and the
            // BottomMenuTextLabel snapshot are pixel-identical.
            .taptionButtonFamilyLayoutNeutralHitTarget(
                .menuBarItem,
                visibleHeight: minHeight,
                horizontalInset: horizontalHitInset
            )
            .overlay(alignment: .topLeading) {
                if showsPremiumBadge {
                    PremiumCrownBadgeView(compact: true)
                        .offset(x: -3, y: -2)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsActivityDot {
                    Circle()
                        .fill(activityDotColor)
                        .frame(width: 6, height: 6)
                        .offset(x: 2, y: -1)
                }
            }
    }
}

struct BottomMenuTextButton: View {
    let itemID: BottomMenuItemID
    let title: String
    var isEnabled = true
    var overrideColor: Color? = nil
    var showsPremiumBadge = false
    var selectedMenuID: BottomMenuItemID?
    let accessibilityID: String
    var compactMenuFontSize: CGFloat = 16
    var minWidth: CGFloat = 44
    var minHeight: CGFloat = 34
    var horizontalHitInset: CGFloat = 0
    var backgroundColor: Color? = nil
    var borderColor: Color? = nil
    var progressFraction: Double? = nil
    var progressAccessibilityID: String? = nil
    var progressTint: Color? = nil
    var diagnosticSurface: String = "bottom_menu"
    let action: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization

    private var isSelected: Bool {
        isEnabled && selectedMenuID == itemID
    }

    var body: some View {
        Button {
            BottomMenuTapDiagnostics.recordTap(
                menuID: itemID,
                isEnabled: isEnabled,
                isSelected: isSelected,
                surface: diagnosticSurface
            )
            action()
        } label: {
            BottomMenuTextLabel(
                title: title,
                iconDescriptor: BottomMenuIconCatalog.descriptor(
                    for: itemID,
                    isSelected: isSelected
                ),
                fontSize: compactMenuFontSize,
                minWidth: minWidth,
                minHeight: minHeight,
                horizontalHitInset: horizontalHitInset,
                showsPremiumBadge: showsPremiumBadge,
                progressFraction: progressFraction,
                progressAccessibilityID: progressAccessibilityID,
                progressTint: progressTint
            )
            .background {
                if let backgroundColor {
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                        .fill(backgroundColor)
                }
            }
            .overlay {
                if let borderColor {
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                        .stroke(borderColor, lineWidth: 1)
                }
            }
        }
        .buttonStyle(
            BottomMenuTextButtonStyle(
                isEnabled: isEnabled,
                isSelected: isSelected,
                textOffsetY: BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: minHeight)
            )
        )
        .environment(\.bottomMenuOverrideColor, overrideColor)
        .disabled(!isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
        .accessibilityValue(isSelected ? "selected" : "normal")
        .bottomMenuItemAffordance(
            itemID: itemID,
            title: title,
            localization: appUILocalization
        )
    }
}

extension View {
    /// Screen-reader hint for items that open a popup, list or screen.
    @ViewBuilder
    func bottomMenuItemAffordance(
        itemID: BottomMenuItemID,
        title: String,
        localization: AppUILocalization
    ) -> some View {
        if BottomMenuNavigationHint.opensDestination(itemID) {
            self.accessibilityHint(
                BottomMenuNavigationHint.text(title: title, localization: localization)
            )
        } else {
            self
        }
    }
}

struct PremiumCrownBadgeView: View {
    var compact = false

    private var size: CGFloat {
        compact ? 14 : 17
    }

    private var iconSize: CGFloat {
        compact ? 7 : 9
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.93, blue: 0.46),
                            Color(red: 0.96, green: 0.74, blue: 0.14)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "crown.fill")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(Color(red: 0.42, green: 0.24, blue: 0.02))
                .offset(y: compact ? 0.2 : 0.4)
        }
        .frame(width: size, height: size)
        .overlay(
            Circle()
                .stroke(Color.white.opacity(0.5), lineWidth: 0.7)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 2, y: 1)
        .accessibilityHidden(true)
    }
}

private struct BottomMenuTextButtonStyle: ButtonStyle {
    let isEnabled: Bool
    let isSelected: Bool
    let textOffsetY: CGFloat
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.bottomMenuOverrideColor) private var overrideColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(
                overrideColor
                    ?? bottomMenuIconColor(
                        isPressed: configuration.isPressed
                    )
            )
            // Owner batch 2026-08-04 #9d: quiet text buttons — the filled
            // selection capsule is gone. The ACTIVE item is marked by primary
            // ink (foreground above) plus a 2pt theme-accent underline; the
            // overlay adds no geometry, so hit targets are untouched.
            .overlay(alignment: .bottom) {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(editorInterfaceSettings.palette.controlAccentA)
                        .frame(height: BottomMenuItemPresentation.activeUnderlineThickness)
                        .padding(.horizontal, BottomMenuItemPresentation.activeUnderlineHorizontalInset)
                }
            }
            .offset(y: textOffsetY)
    }

    private func bottomMenuIconColor(isPressed: Bool) -> Color {
        guard isEnabled else {
            return editorInterfaceSettings.palette.bottomMenuIconDisabled
        }
        if isSelected || isPressed {
            return editorInterfaceSettings.palette.bottomMenuIconSelected
        }
        return editorInterfaceSettings.palette.bottomMenuIconDefault
    }
}

private struct BottomMenuOverrideColorKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

private extension EnvironmentValues {
    var bottomMenuOverrideColor: Color? {
        get { self[BottomMenuOverrideColorKey.self] }
        set { self[BottomMenuOverrideColorKey.self] = newValue }
    }
}
