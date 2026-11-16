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
            enqueue(statusMessage)
        }
        .onChange(of: statusMessage) { _, message in
            enqueue(message)
        }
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
        VStack(spacing: 6) {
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
        }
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
                        guidance = .missingSTT1(selectedModelName: selectedDescriptor?.displayName ?? "Whisper")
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
        }
        guard let installedSizeText = installInfo?.installedSizeText else { return subtitle }
        return subtitle.isEmpty ? installedSizeText : "\(subtitle) · \(installedSizeText)"
    }

    private func isDownloading(_ modelID: WhisperRecognitionModelID) -> Bool {
        state.phase == .downloading
            && (state.downloadingModelID ?? state.selectedModelID) == modelID
    }

    private func downloadModel(_ modelID: WhisperRecognitionModelID) {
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

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                HStack(spacing: 8) {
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

enum PlaybackShuttleGuidePlacement {
    case above
    case below

    var alignment: Alignment {
        self == .above ? .top : .bottom
    }

    var verticalOffset: CGFloat {
        PlaybackShuttleGuideLayoutPolicy.verticalOffset(
            isAbove: self == .above
        )
    }
}

/// Pure geometry shared by the transport chrome and its shuttle guide.
///
/// The guide is an overlay, so it does not participate in the transport's
/// intrinsic measurement. Deriving its width from the same button count,
/// button size, spacing and chrome padding keeps both edges exact at every
/// compact/full-size call site. Its offset clears the complete guide height
/// plus a visible margin, making overlap impossible above or below.
nonisolated enum PlaybackShuttleGuideLayoutPolicy {
    static let transportButtonCount = 9
    static let transportHorizontalPadding = TaptionDesignMetrics.compactSpacing
    static let guideHeight: CGFloat = 38
    static let guideHorizontalInset: CGFloat = 16
    static let nonOverlapMargin: CGFloat = 6

    static func transportIntrinsicWidth(
        buttonSize: CGFloat,
        buttonSpacing: CGFloat
    ) -> CGFloat {
        CGFloat(transportButtonCount) * buttonSize
            + CGFloat(transportButtonCount - 1) * buttonSpacing
            + transportHorizontalPadding * 2
    }

    static func verticalOffset(isAbove: Bool) -> CGFloat {
        let distance = guideHeight + nonOverlapMargin
        return isAbove ? -distance : distance
    }

    static func tickX(index: Int, tickCount: Int, guideWidth: CGFloat) -> CGFloat {
        guard tickCount > 1 else { return guideWidth / 2 }
        let usableWidth = max(0, guideWidth - guideHorizontalInset * 2)
        return guideHorizontalInset
            + CGFloat(index) * usableWidth / CGFloat(tickCount - 1)
    }
}

/// The main playback transport owns the double-tap fast-search guide. A plain
/// completed pair stays visually quiet for transport I; the guide appears only
/// after horizontal travel has claimed the shuttle.
private struct PlaybackShuttleSpeedGuideView: View {
    let width: CGFloat
    @ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        if knobModeStore.playbackSearchMode == .fast
            || knobModeStore.isFastSearchTailHeld
            || knobModeStore.isShuttling {
            let activeMagnitude = knobModeStore.isShuttling
                ? abs(knobModeStore.shuttleRate)
                : 1
            let rates = TrackpadShuttleGesturePolicy.speedSteps(
                maximumRate: Double(editorInterfaceSettings.fastSearchMaximumRate)
            )
            let axisY = PlaybackShuttleGuideLayoutPolicy.guideHeight / 2
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(editorInterfaceSettings.palette.controlIslandBackground)

                Path { path in
                    let startX = PlaybackShuttleGuideLayoutPolicy.tickX(
                        index: 0,
                        tickCount: rates.count,
                        guideWidth: width
                    )
                    let endX = PlaybackShuttleGuideLayoutPolicy.tickX(
                        index: rates.count - 1,
                        tickCount: rates.count,
                        guideWidth: width
                    )
                    path.move(to: CGPoint(x: startX, y: axisY))
                    path.addLine(
                        to: CGPoint(
                            x: endX,
                            y: axisY
                        )
                    )
                }
                .stroke(
                    editorInterfaceSettings.palette.controlIslandPrimaryText,
                    lineWidth: 1
                )

                ForEach(Array(rates.enumerated()), id: \.offset) { index, rate in
                    let isActive = abs(activeMagnitude - rate) < 0.001
                    let x = PlaybackShuttleGuideLayoutPolicy.tickX(
                        index: index,
                        tickCount: rates.count,
                        guideWidth: width
                    )
                    let labelY: CGFloat = index.isMultiple(of: 2) ? 6 : 32
                    let color = isActive
                        ? editorInterfaceSettings.palette.playbackSearchModeAccent(.fast)
                        : editorInterfaceSettings.palette.controlIslandPrimaryText

                    Rectangle()
                        .fill(color)
                        .frame(width: isActive ? 2 : 1, height: isActive ? 12 : 8)
                        .position(x: x, y: axisY)

                    Text(Self.label(for: rate))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(color)
                        .frame(width: 34, height: 11)
                        .position(x: x, y: labelY)
                }
            }
            .frame(
                width: width,
                height: PlaybackShuttleGuideLayoutPolicy.guideHeight
            )
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                appUILocalization.text(
                    "Double-tap, keep holding, then drag sideways for fast search"
                )
            )
            .accessibilityValue(Self.label(for: activeMagnitude))
            .accessibilityIdentifier("guide.video.shuttle_speed")
        }
    }

    private static func label(for rate: Double) -> String {
        String(format: "x%.1f", rate)
    }
}

/// Carries one pencil-button admission ID into the synchronously invoked edit
/// toggle. Hardware F2 does not pass through this view, so the edit owner
/// creates its own ID when there is no pending button admission.
///
/// This is diagnostic state only. Editing state and responder ownership remain
/// canonical in `EditorCanvasView` and `EditorTextInputNavigationController`.
@MainActor
enum PencilEditEntryDiagnostics {
    private struct PendingButtonAdmission {
        let correlationID: UUID
        let beganAtContact: Bool
    }

    private struct BoundEditingTarget {
        let correlationID: UUID
        let segmentID: UUID
        let surface: String
    }

    private static var pendingButtonAdmission: PendingButtonAdmission?
    private static var boundEditingTarget: BoundEditingTarget?

    @discardableResult
    static func beginButtonContact(
        controlID: String,
        isEnabled: Bool,
        hasCallback: Bool
    ) -> UUID {
        let correlationID = UUID()
        pendingButtonAdmission = PendingButtonAdmission(
            correlationID: correlationID,
            beganAtContact: true
        )
        log(
            phase: "button_contact_began",
            correlationID: correlationID,
            source: "transport_button",
            fields: [
                "control_id": .string(controlID),
                "control_enabled_at_contact": .bool(isEnabled),
                "callback_present_at_contact": .bool(hasCallback),
                "hit_test_owner": .string("video_transport_button")
            ]
        )
        return correlationID
    }

    @discardableResult
    static func beginButtonAction(
        controlID: String,
        isEnabled: Bool,
        hasCallback: Bool
    ) -> UUID {
        let admission = pendingButtonAdmission ?? PendingButtonAdmission(
            correlationID: UUID(),
            beganAtContact: false
        )
        let correlationID = admission.correlationID
        pendingButtonAdmission = admission
        log(
            phase: "button_action_admitted",
            correlationID: correlationID,
            source: "transport_button",
            fields: [
                "control_id": .string(controlID),
                "edit_action_enabled": .bool(isEnabled),
                "callback_present": .bool(hasCallback),
                "contact_preceded_action": .bool(admission.beganAtContact),
                "hit_test_owner": .string("video_transport_button")
            ]
        )
        return correlationID
    }

    static func consumeCorrelationID(source: String) -> UUID {
        let acceptsButtonAdmission = source.contains("transport_pencil")
        let admission = acceptsButtonAdmission ? pendingButtonAdmission : nil
        let correlationID = admission?.correlationID ?? UUID()
        let origin: String
        if let admission {
            origin = admission.beganAtContact ? "transport_contact" : "button_action_fallback"
        } else {
            origin = "direct_action"
        }
        pendingButtonAdmission = nil
        log(
            phase: "action_invoked",
            correlationID: correlationID,
            source: source,
            fields: ["correlation_origin": .string(origin)]
        )
        return correlationID
    }

    static func bindEditingTarget(
        correlationID: UUID,
        segmentID: UUID,
        surface: String
    ) {
        boundEditingTarget = BoundEditingTarget(
            correlationID: correlationID,
            segmentID: segmentID,
            surface: surface
        )
        log(
            phase: "editing_target_bound",
            correlationID: correlationID,
            source: "edit_entry",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "target_surface": .string(surface)
            ]
        )
    }

    static func correlationID(for segmentID: UUID) -> UUID? {
        guard boundEditingTarget?.segmentID == segmentID else { return nil }
        return boundEditingTarget?.correlationID
    }

    static func recordEditingRowMounted(
        segmentID: UUID,
        surface: String,
        accessibilityID: String
    ) {
        guard let target = boundEditingTarget,
              target.segmentID == segmentID else {
            return
        }
        log(
            phase: "editing_row_mounted",
            correlationID: target.correlationID,
            source: "text_input",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "target_surface": .string(surface),
                "bound_target_surface": .string(target.surface),
                "accessibility_id": .string(accessibilityID),
                "surface_matches_bound_target": .bool(target.surface == surface)
            ]
        )
    }

    static func clearBoundEditingTarget(correlationID: UUID? = nil) {
        if let correlationID,
           boundEditingTarget?.correlationID != correlationID {
            return
        }
        boundEditingTarget = nil
    }

    static func finishButtonDispatch(
        correlationID: UUID,
        controlID: String,
        callbackWasInvoked: Bool
    ) {
        if pendingButtonAdmission?.correlationID == correlationID {
            pendingButtonAdmission = nil
        }
        log(
            phase: callbackWasInvoked ? "button_callback_returned" : "button_callback_missing",
            correlationID: correlationID,
            source: "transport_button",
            fields: [
                "control_id": .string(controlID),
                "callback_invoked": .bool(callbackWasInvoked)
            ]
        )
    }

    static func log(
        phase: String,
        correlationID: UUID,
        source: String,
        fields additionalFields: [String: AutomationLogValue] = [:]
    ) {
        var fields: [String: AutomationLogValue] = [
            "trace_schema_version": .int(1),
            "input_kind": .string("editor_trace"),
            "screen": .string("editor"),
            "action": .string("edit_mode_toggle"),
            "phase": .string(phase),
            "source": .string(source),
            "edit_entry_correlation_id": .string(correlationID.uuidString)
        ]
        fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
        InteractionDiagnosticsLogger.shared.log(
            "input_editor_trace",
            fields: fields,
            flush: true
        )
    }
}

struct FooterVideoTransportControlsView: View {
    let isVideoLoaded: Bool
    let isPlaying: Bool
    /// Retained for call-site compatibility. Boundary jumps are now always
    /// selection-independent and permanently use the clip-boundary yellow.
    var isClipEditTargetActive = false
    var compact = false
    var size: CGFloat? = nil
    let iconFontSize: CGFloat
    let buttonSpacing: CGFloat
    var maximumWidth: CGFloat? = nil
    var horizontalPadding: CGFloat? = nil
    var outerPadding: CGFloat? = nil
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
    /// Owner (08-02, KEYBOARD_INPUT_SCENES.md): the pencil is the only
    /// bidirectional edit control — tap to edit the playhead segment, tap again
    /// to commit and exit. Hardware F2 is entry-only.
    /// Owner 2026-07-25: the pencil sat immediately right of the play button in
    /// every mode. Owner 2026-09-18: the owner swapped the pencil and the
    /// tab-timing ("I") control, so the order is now play → "I" → pencil in
    /// every mode. Both still sit right of the play button.
    var isEditActionEnabled: Bool = false
    var isEditModeActive: Bool = false
    var onToggleEditMode: (() -> Void)? = nil
    /// Owner 2026-07-31: eraser button right of the scissors — tap deletes the
    /// visible clip/subtitle target and a deliberate hold switches that target.
    /// Both routes only wire existing playhead-target delete commands.
    var isEraseClipActionEnabled: Bool = false
    var isEraseSubtitleActionEnabled: Bool = false
    var onEraseClipSegment: (() -> Void)? = nil
    var onEraseSubtitleSegment: (() -> Void)? = nil
    var onEraserTargetChanged: ((TimelineSliceEditTarget) -> Void)? = nil
    /// Main footer only. Top placement puts the guide below the transport;
    /// bottom/keyboard placement puts it above. Edit-mode transports omit it.
    var shuttleGuidePlacement: PlaybackShuttleGuidePlacement? = nil
    /// Owner 07-29 reposition mode. `nil` disables the whole feature for this
    /// instance — the landscape edit-mode transport passes nothing, so edit mode
    /// keeps its keyboard-edge placement untouched.
    var repositionPlan: WidgetRepositionDragPlan? = nil
    /// IPHN019A1 stage 2: the iPhone portrait pill. Collapsed it keeps
    /// previous frame, split, play, pencil, next frame and undo plus the
    /// expand toggle; expanded it shows every transport button again. iPad
    /// and landscape callers leave this off and see the full transport.
    var phoneCompactActions = false
    var onUndo: (() -> Void)? = nil
    @ObservedObject private var phoneToolsStore = PhoneEditorToolsExpansionStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var repositionController = EditorWidgetRepositionController.shared
    @ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared
    @State private var repositionTranslation: CGFloat = 0
    /// The eraser target is persisted in `EditorInterfaceSettings`; the local
    /// override only bridges the frame between a long-press toggle and the
    /// settings round trip.
    @State private var eraseTargetOverride: TimelineSliceEditTarget?

    private var eraseTarget: TimelineSliceEditTarget {
        get { eraseTargetOverride ?? editorInterfaceSettings.playheadEraserTarget }
        nonmutating set { eraseTargetOverride = newValue }
    }

    private var showsFullTransport: Bool {
        !phoneCompactActions || phoneToolsStore.isExpanded
    }

    private var isRepositionActive: Bool {
        repositionPlan != nil && repositionController.isActive(.playbackWidget)
    }

    private var repositionPreviewOffset: CGFloat {
        guard isRepositionActive, let repositionPlan else { return 0 }
        return repositionPlan.previewOffset(translation: repositionTranslation)
    }

    @ViewBuilder
    private func repositionGuides(_ plan: WidgetRepositionDragPlan) -> some View {
        ForEach(plan.destinations.indices, id: \.self) { index in
            let destination = plan.destinations[index]
            WidgetRepositionDestinationGuide(
                axis: .vertical,
                offset: destination.offset - repositionPreviewOffset,
                isSnapped: repositionController.snapState == .snapped
                    && repositionController.candidateIndex == index,
                displayScale: displayScale
            )
        }
    }

    private var resolvedButtonSize: CGFloat {
        size ?? (compact ? 30 : 32)
    }

    private var transportIntrinsicWidth: CGFloat {
        let width = PlaybackShuttleGuideLayoutPolicy.transportIntrinsicWidth(
            buttonSize: resolvedButtonSize,
            buttonSpacing: buttonSpacing
        ) - PlaybackShuttleGuideLayoutPolicy.transportHorizontalPadding * 2 + resolvedHorizontalPadding * 2
        return maximumWidth.map {
            min(width, $0 - resolvedOuterPadding * 2)
        } ?? width
    }

    private var resolvedHorizontalPadding: CGFloat {
        horizontalPadding ?? PlaybackShuttleGuideLayoutPolicy.transportHorizontalPadding
    }

    private var resolvedOuterPadding: CGFloat {
        outerPadding ?? WidgetRepositionGesturePolicy.transportOuterPadding
    }

    private var buttonLayout: AnyLayout {
        guard let maximumWidth else { return AnyLayout(HStackLayout(spacing: buttonSpacing)) }
        return AnyLayout(PhoneTransportButtonFlowLayout(
            width: maximumWidth - (resolvedHorizontalPadding + resolvedOuterPadding) * 2,
            spacing: buttonSpacing
        ))
    }

    /// The transport presents the engaged fast-search guide on its existing
    /// collision-safe side. Pending double taps and precise search do not use
    /// this guide.
    private var activeSpeedGuidePlacement: PlaybackShuttleGuidePlacement? {
        guard knobModeStore.playbackSearchMode == .fast
                || knobModeStore.isFastSearchTailHeld
                || knobModeStore.isShuttling else {
            return nil
        }
        return shuttleGuidePlacement
    }

    private var playbackSearchModeAccent: Color {
        editorInterfaceSettings.palette.playbackSearchModeAccent(
            knobModeStore.playbackSearchMode
        )
    }

    var body: some View {
        buttonLayout {
            if showsFullTransport {
                VideoTransportButton(
                    title: "<<",
                    symbolName: "backward.fill",
                    accessibilityID: "button.video.prevCut",
                    isEnabled: isVideoLoaded,
                    accentColor: editorInterfaceSettings.palette.playbackJumpInk,
                    showsAccent: true,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.62,
                    action: onJumpBackward
                )
            }
            VideoTransportButton(
                title: "<",
                symbolName: "chevron.left",
                accessibilityID: "button.video.prevFrame",
                isEnabled: isVideoLoaded,
                playbackState: isPlaying,
                inactiveIconColor: editorInterfaceSettings.palette.playbackStepInk,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                longPressAction: onStepBackwardFrame,
                action: onStepBackwardFrame
            )
            VideoTransportButton(
                title: isSliceMergeAction
                    ? appUILocalization.text(AppUIStrings.mergeClipsAtPlayheadTitle)
                    : "✂",
                symbolName: "scissors",
                accessibilityID: "button.video.slice",
                isEnabled: isSliceEnabled,
                // A5: subtitle=blue / clip=yellow. The button resolves the
                // tint from its OWN environment (flag below) instead of a
                // parent-computed color: a device run showed the passed color
                // not tracking a settings change, and a leaf environment read
                // re-renders regardless of which ancestor re-evaluated.
                showsAccent: true,
                tintFollowsPlayheadSliceAction: true,
                showsClipMergeIcon: isSliceMergeAction,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.64,
                longPressToggle: onToggleSliceTarget,
                action: onSlice
            )
            if showsFullTransport {
                VideoTransportButton(
                    title: appUILocalization.text(AppUIStrings.videoTransportEraserMenuTitle),
                    symbolName: nil,
                    accessibilityID: "button.video.erase",
                    isEnabled: eraseTarget == .clip
                        ? isEraseClipActionEnabled
                        : isEraseSubtitleActionEnabled,
                    showsAccent: true,
                    eraserTarget: eraseTarget,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.64,
                    longPressToggle: {
                        let nextTarget = eraseTarget.toggled
                        eraseTarget = nextTarget
                        onEraserTargetChanged?(nextTarget)
                    },
                    action: {
                        switch eraseTarget {
                        case .clip:
                            onEraseClipSegment?()
                        case .subtitle:
                            onEraseSubtitleSegment?()
                        }
                    }
                )
            }
            VideoTransportButton(
                title: isPlaying ? "||" : "▶",
                symbolName: isPlaying ? "pause.fill" : "play.fill",
                accessibilityID: "button.video.playPause",
                isEnabled: isVideoLoaded,
                playbackState: isPlaying,
                accentColor: playbackSearchModeAccent,
                filledAccentInkColor: isPlaying
                    ? editorInterfaceSettings.palette.playbackStopInk
                    : editorInterfaceSettings.palette.playbackPlayInk,
                showsAccent: true,
                // Owner batch 2026-08-04 #9d: play/pause is the one
                // accent-filled control inside the transport pill.
                fillsAccentBackground: true,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.70,
                iconScaleX: knobModeStore.playbackSearchMode.playIconScale.width,
                iconScaleY: knobModeStore.playbackSearchMode.playIconScale.height,
                longPressToggle: knobModeStore.cyclePlaybackSearchMode,
                action: onTogglePlayback
            )
            if showsFullTransport {
                VideoTransportButton(
                    title: "I",
                    symbolName: nil,
                    accessibilityID: "button.video.tabTiming",
                    isEnabled: isVideoLoaded,
                    firesActionOnTouchDown: true,
                    showsTabTimingIcon: true,
                    showsAccent: false,
                    inactiveIconColor: editorInterfaceSettings.palette.playbackAlignHereInk,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.72,
                    action: onTabTiming
                )
            }
            VideoTransportButton(
                title: "✎",
                // WCAG 1.4.1: the mode is not colour-only; edit mode swaps the
                // glyph to the filled circle variant.
                symbolName: isEditModeActive ? "pencil.circle.fill" : "pencil",
                accessibilityID: "button.video.editSubtitle",
                isEnabled: isEditActionEnabled,
                // Normal and edit mode use the theme's authored contrasting
                // pair so the same button communicates its two actions.
                accentColor: editorInterfaceSettings.palette.pencilEditInk,
                showsAccent: isEditModeActive,
                inactiveIconColor: editorInterfaceSettings.palette.pencilNormalInk,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                onContactBegan: {
                    PencilEditEntryDiagnostics.beginButtonContact(
                        controlID: "button.video.editSubtitle",
                        isEnabled: isEditActionEnabled,
                        hasCallback: onToggleEditMode != nil
                    )
                },
                action: {
                    let correlationID = PencilEditEntryDiagnostics.beginButtonAction(
                        controlID: "button.video.editSubtitle",
                        isEnabled: isEditActionEnabled,
                        hasCallback: onToggleEditMode != nil
                    )
                    let callbackWasInvoked = onToggleEditMode != nil
                    onToggleEditMode?()
                    PencilEditEntryDiagnostics.finishButtonDispatch(
                        correlationID: correlationID,
                        controlID: "button.video.editSubtitle",
                        callbackWasInvoked: callbackWasInvoked
                    )
                }
            )
            .accessibilityAddTraits(isEditModeActive ? .isSelected : [])
            VideoTransportButton(
                title: ">",
                symbolName: "chevron.right",
                accessibilityID: "button.video.nextFrame",
                isEnabled: isVideoLoaded,
                playbackState: isPlaying,
                inactiveIconColor: editorInterfaceSettings.palette.playbackStepInk,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                longPressAction: onStepForwardFrame,
                action: onStepForwardFrame
            )
            if showsFullTransport {
                VideoTransportButton(
                    title: ">>",
                    symbolName: "forward.fill",
                    accessibilityID: "button.video.nextCut",
                    isEnabled: isVideoLoaded,
                    accentColor: editorInterfaceSettings.palette.playbackJumpInk,
                    showsAccent: true,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.62,
                    action: onJumpForward
                )
            }
            if phoneCompactActions, !phoneToolsStore.isExpanded, let onUndo {
                VideoTransportButton(
                    title: appUILocalization.text("Undo"),
                    symbolName: "arrow.uturn.backward",
                    accessibilityID: "button.video.undo",
                    isEnabled: isVideoLoaded,
                    inactiveIconColor: editorInterfaceSettings.palette.playbackStepInk,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.62,
                    action: onUndo
                )
                .accessibilityLabel(appUILocalization.text("Undo"))
            }
        }
        .gesture(
            VideoTransportTouchLifecycleGesture { phase, _, _ in
                guard phase == .multitouch || phase == .cancelled else { return }
                NotificationCenter.default.post(
                    name: .taptionVideoTransportMultitouchCancelled,
                    object: nil
                )
            }
        )
        .padding(
            .horizontal,
            resolvedHorizontalPadding
        )
        .padding(
            .vertical,
            WidgetRepositionGesturePolicy.transportInnerVerticalPadding
        )
        .onChange(of: editorInterfaceSettings.playheadEraserTarget) { _, _ in
            eraseTargetOverride = nil
        }
        // Owner batch 2026-08-04 #9d: one floating transport pill — the shared
        // card corner radius and a neutral hairline replace the resting accent
        // outline, so the theme accent stays reserved for the play control
        // (and the reposition mode indicator below). Padding, sizes and hit
        // targets are untouched.
        .background(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
                .fill(editorInterfaceSettings.palette.controlIslandBackground)
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                        style: .continuous
                    )
                        .stroke(
                            isRepositionActive
                                // The activated border is the mode indicator, so
                                // it uses the full-strength theme accent rather
                                // than the resting neutral hairline.
                                ? editorInterfaceSettings.palette.controlAccentA
                                : editorInterfaceSettings.palette.cardBorder,
                            lineWidth: isRepositionActive ? 2 : 1
                        )
                )
        )
        .shadow(
            color: editorInterfaceSettings.palette.floatingCardShadow,
            radius: TaptionDesignMetrics.cardShadowRadius,
            y: TaptionDesignMetrics.cardShadowOffsetY
        )
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: PlaybackTransportFramePreferenceKey.self,
                    value: [proxy.frame(in: .global)]
                )
            }
        }
        .overlay(
            alignment: activeSpeedGuidePlacement?.alignment ?? .center
        ) {
            if let activeSpeedGuidePlacement {
                PlaybackShuttleSpeedGuideView(width: transportIntrinsicWidth)
                    .offset(y: activeSpeedGuidePlacement.verticalOffset)
            }
        }
        .overlay {
            if isRepositionActive, let plan = repositionPlan {
                repositionGuides(plan)
            }
        }
        .modifier(
            WidgetRepositionDragModifier(
                isActive: isRepositionActive,
                translation: { $0.height },
                plan: repositionPlan,
                controller: repositionController,
                onTranslationChanged: { repositionTranslation = $0 }
            )
        )
        .offset(y: repositionPreviewOffset)
        .padding(resolvedOuterPadding)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.video.transport")
    }
}

private struct PhoneTransportButtonFlowLayout: Layout {
    let width: CGFloat
    let spacing: CGFloat

    private func arrangement(_ subviews: Subviews) -> PhoneTransportButtonFlowLayoutPolicy.Arrangement {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return PhoneTransportButtonFlowLayoutPolicy.arrange(
            buttonCount: sizes.count,
            buttonSize: CGSize(width: sizes.map(\.width).max() ?? 0,
                               height: sizes.map(\.height).max() ?? 0),
            spacing: spacing, availableWidth: width
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrangement(subviews).frames
        for (index, subview) in subviews.enumerated() {
            let frame = frames[index]
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

/// The cut target is part of the scissors glyph itself, not only its tint:
/// clip mode shows scissors entering a perforated film strip halfway, while
/// subtitle mode shows the same blades entering an `A`. This remains a light
/// vector-only leaf so normal and software-keyboard transports share one crisp
/// icon at every display scale.
private struct TransportScissorsModeIcon: View {
    let target: TimelineSliceEditTarget
    let size: CGFloat

    var body: some View {
        ZStack {
            switch target {
            case .clip:
                TransportFilmCutTargetGlyph()
                    .frame(width: size * 0.96, height: size * 0.48)
                    .offset(x: size * 0.08, y: -size * 0.18)
            case .subtitle:
                Text(verbatim: "A")
                    .font(.system(size: size * 0.80, weight: .black, design: .rounded))
                    .offset(x: size * 0.12, y: -size * 0.13)
            }

            Image(systemName: "scissors")
                .font(.system(size: size * 0.56, weight: .bold))
                .rotationEffect(.degrees(-32))
                .offset(x: -size * 0.18, y: size * 0.24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Timing alignment glyph drawn as inward arrows around a central `I`.
/// It is a vector instead of text so every theme and device uses one stroke
/// weight and the requested `-> I <-` direction remains unambiguous.
private struct TransportTabTimingIcon: View {
    let size: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let centerY = height / 2
            let lineWidth = max(1.3, size * 0.09)
            Path { path in
                let leftTip = width * 0.36
                path.move(to: CGPoint(x: width * 0.04, y: centerY))
                path.addLine(to: CGPoint(x: leftTip, y: centerY))
                path.move(to: CGPoint(x: leftTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.25, y: height * 0.34))
                path.move(to: CGPoint(x: leftTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.25, y: height * 0.66))

                let rightTip = width * 0.64
                path.move(to: CGPoint(x: width * 0.96, y: centerY))
                path.addLine(to: CGPoint(x: rightTip, y: centerY))
                path.move(to: CGPoint(x: rightTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.75, y: height * 0.34))
                path.move(to: CGPoint(x: rightTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.75, y: height * 0.66))

                // Original center stroke was 0.50h. A centered 30% increase is
                // 0.65h, so each end moves outward by 0.075h. Arrow geometry,
                // gaps, stroke width, icon bounds, and hit target stay fixed.
                let centerStrokeHalfHeight = height * 0.325
                let centerStrokeTop = centerY - centerStrokeHalfHeight
                let centerStrokeBottom = centerY + centerStrokeHalfHeight
                path.move(to: CGPoint(x: width * 0.50, y: centerStrokeTop))
                path.addLine(to: CGPoint(x: width * 0.50, y: centerStrokeBottom))
                path.move(to: CGPoint(x: width * 0.44, y: centerStrokeTop))
                path.addLine(to: CGPoint(x: width * 0.56, y: centerStrokeTop))
                path.move(to: CGPoint(x: width * 0.44, y: centerStrokeBottom))
                path.addLine(to: CGPoint(x: width * 0.56, y: centerStrokeBottom))
            }
            .stroke(style: StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                lineJoin: .round
            ))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct TransportFilmCutTargetGlyph: View {
    var body: some View {
        GeometryReader { proxy in
            let holeSize = max(1.2, proxy.size.height * 0.13)
            ZStack {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .stroke(lineWidth: max(1, proxy.size.height * 0.09))

                filmPerforations(holeSize: holeSize)
                    .offset(y: -proxy.size.height * 0.29)
                filmPerforations(holeSize: holeSize)
                    .offset(y: proxy.size.height * 0.29)

                // The slit stops at the film's midpoint: the blades below have
                // entered the film, but the upper half is visibly still joined.
                Path { path in
                    path.move(
                        to: CGPoint(
                            x: proxy.size.width / 2,
                            y: proxy.size.height
                        )
                    )
                    path.addLine(
                        to: CGPoint(
                            x: proxy.size.width / 2,
                            y: proxy.size.height / 2
                        )
                    )
                }
                .stroke(style: StrokeStyle(
                    lineWidth: max(1, proxy.size.height * 0.10),
                    lineCap: .round
                ))
            }
        }
    }

    private func filmPerforations(holeSize: CGFloat) -> some View {
        HStack(spacing: holeSize * 1.08) {
            ForEach(0..<5, id: \.self) { _ in
                Circle()
                    .fill()
                    .frame(width: holeSize, height: holeSize)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

nonisolated enum VideoTransportHoldAccelerationPolicy {
    static func repeatIntervalNanoseconds(repeatTick: Int) -> UInt64 {
        switch max(0, repeatTick) {
        case 0..<8:
            return 70_000_000
        case 8..<24:
            return 42_000_000
        case 24..<48:
            return 25_000_000
        default:
            return 14_000_000
        }
    }
}

private extension Notification.Name {
    static let taptionVideoTransportMultitouchCancelled = Notification.Name(
        "taption.videoTransport.multitouchCancelled"
    )
}

/// Fast scan is valid only while the press that qualified the hold is still
/// active. Keep the admission rule UI-free so late recognizer callbacks and
/// competing touches have a deterministic regression boundary.
nonisolated enum VideoTransportHoldLifecyclePolicy {
    static func acceptsContact(isPressActive: Bool) -> Bool {
        !isPressActive
    }

    static func ownsPress(
        activePressToken: String?,
        candidatePressToken: String?,
        isPressActive: Bool
    ) -> Bool {
        isPressActive
            && activePressToken != nil
            && activePressToken == candidatePressToken
    }

    static func canStartFastScan(
        isEnabled: Bool,
        hasLongPressAction: Bool,
        isPressActive: Bool,
        hasActivePressToken: Bool,
        hasRepeatTask: Bool,
        hasSingleNativeTouch: Bool = true
    ) -> Bool {
        isEnabled
            && hasLongPressAction
            && isPressActive
            && hasActivePressToken
            && hasSingleNativeTouch
            && !hasRepeatTask
    }

    static func canStartModeToggle(
        isPressActive: Bool,
        hasActivePressToken: Bool,
        hasSingleNativeTouch: Bool
    ) -> Bool {
        isPressActive && hasActivePressToken && hasSingleNativeTouch
    }
}

nonisolated enum VideoTransportNativeTouchPhase {
    case began
    case ended
    case cancelled
    case multitouch
}

nonisolated enum VideoTransportNativeTouchLifecyclePolicy {
    static func activeTouchIDs(
        phase: VideoTransportNativeTouchPhase,
        currentTouchIDs: Set<ObjectIdentifier>,
        eventTouchIDs: Set<ObjectIdentifier>
    ) -> Set<ObjectIdentifier> {
        switch phase {
        case .began:
            return currentTouchIDs.union(eventTouchIDs)
        case .ended:
            return currentTouchIDs.subtracting(eventTouchIDs)
        case .cancelled, .multitouch:
            return []
        }
    }

    static func cancelsRepeat(
        phase: VideoTransportNativeTouchPhase,
        currentTouchIDs: Set<ObjectIdentifier>,
        eventTouchIDs: Set<ObjectIdentifier>,
        activeTouchCount: Int
    ) -> Bool {
        switch phase {
        case .began:
            return activeTouchCount != 1
                || !currentTouchIDs.isEmpty
                || eventTouchIDs.count != 1
        case .ended, .cancelled:
            return true
        case .multitouch:
            return activeTouchCount > 1
                || currentTouchIDs.count > 1
                || eventTouchIDs.count > 1
        }
    }
}

private struct VideoTransportTouchLifecycleGesture: UIGestureRecognizerRepresentable {
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    let onPhase: (
        VideoTransportNativeTouchPhase,
        Set<ObjectIdentifier>,
        Int
    ) -> Void

    func makeCoordinator(
        converter: CoordinateSpaceConverter
    ) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(
        context: Context
    ) -> VideoTransportTouchLifecycleRecognizer {
        let recognizer = VideoTransportTouchLifecycleRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.onPhase = onPhase
        return recognizer
    }

    func updateUIGestureRecognizer(
        _ recognizer: VideoTransportTouchLifecycleRecognizer,
        context: Context
    ) {
        recognizer.onPhase = onPhase
    }
}

private final class VideoTransportTouchLifecycleRecognizer: UIGestureRecognizer {
    var onPhase: (
        VideoTransportNativeTouchPhase,
        Set<ObjectIdentifier>,
        Int
    ) -> Void = { _, _, _ in }
    private var activeTouches: Set<UITouch> = []

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let previousTouchCount = activeTouches.count
        activeTouches.formUnion(touches)
        let phase: VideoTransportNativeTouchPhase
        if previousTouchCount > 0 || activeTouches.count > 1 {
            phase = .multitouch
            let touchIDs = Set(activeTouches.map { ObjectIdentifier($0) })
            onPhase(phase, touchIDs, activeTouches.count)
            activeTouches.removeAll()
            state = .cancelled
            return
        }
        phase = .began
        onPhase(
            phase,
            Set(activeTouches.map { ObjectIdentifier($0) }),
            activeTouches.count
        )
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeTouches.formUnion(touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let endingTouches = activeTouches.intersection(touches)
        activeTouches.subtract(endingTouches)
        let endingTouchIDs = Set(endingTouches.map { ObjectIdentifier($0) })
        onPhase(.ended, endingTouchIDs, activeTouches.count)
        if activeTouches.isEmpty {
            state = .ended
        } else {
            // A partial end is not a valid single-press lifecycle for repeat.
            onPhase(
                .cancelled,
                Set(activeTouches.map { ObjectIdentifier($0) }),
                activeTouches.count
            )
            activeTouches.removeAll()
            state = .cancelled
        }
    }

    override func touchesCancelled(
        _ touches: Set<UITouch>,
        with event: UIEvent?
    ) {
        let cancelledTouchIDs = Set(activeTouches.map { ObjectIdentifier($0) })
        activeTouches.removeAll()
        onPhase(.cancelled, cancelledTouchIDs, 0)
        state = .cancelled
    }

    override func reset() {
        if !activeTouches.isEmpty {
            let activeTouchIDs = Set(activeTouches.map { ObjectIdentifier($0) })
            onPhase(.cancelled, activeTouchIDs, 0)
        }
        activeTouches.removeAll()
        super.reset()
    }
}

/// Attaches the 1s reposition hold ONLY when there is an action to run.
///
/// This is deliberately a conditional modifier rather than a
/// `.simultaneousGesture(..., including:)` mask: a button with no reposition
/// action must end up with exactly the view tree it had before this feature, so
/// the existing holds cannot regress. `including: .none` would still insert a
/// gesture node into the hierarchy.
struct WidgetRepositionHoldModifier: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.simultaneousGesture(
                LongPressGesture(
                    minimumDuration: WidgetRepositionGesturePolicy.activationHoldSeconds,
                    maximumDistance: 24
                )
                .onEnded { _ in action() },
                including: .all
            )
        } else {
            content
        }
    }
}

struct VideoTransportButton: View {
    let title: String
    let symbolName: String?
    let accessibilityID: String
    let isEnabled: Bool
    /// A repeatable transport action must stop when playback changes, even if
    /// the state change came from another input route (for example Space).
    var playbackState: Bool? = nil
    var firesActionOnTouchDown = false
    var showsTabTimingIcon = false
    var accentColor: Color? = nil
    var filledAccentInkColor: Color? = nil
    var showsAccent = false
    /// Owner batch 2026-08-04 #9d: the play/pause control is the transport's
    /// single accent-FILLED button — a full `accentPrimary` background with the
    /// palette's high-contrast on-accent glyph. Every other button keeps the
    /// quiet island fill. Visual only: size, hit target and gestures are
    /// byte-identical, and the disabled state falls back to the standard path.
    var fillsAccentBackground = false
    /// Optional mode-off tint authored by the current theme.
    var inactiveIconColor: Color? = nil
    /// Resolve the accent from this button's own environment settings so a
    /// two-action control follows its theme-authored contrasting pair even
    /// when an ancestor's body did not re-evaluate.
    var tintFollowsPlayheadSliceAction = false
    var showsClipMergeIcon = false
    var eraserTarget: TimelineSliceEditTarget? = nil
    let size: CGFloat
    let iconFontSize: CGFloat
    var iconScale: CGFloat = 1
    var iconScaleX: CGFloat = 1
    var iconScaleY: CGFloat = 1
    /// Optional diagnostic-only contact hook. It shares the established
    /// touch-lifecycle recognizer below; adding a second zero-distance drag to
    /// the pencil made physical Button release arbitration unreliable.
    var onContactBegan: (() -> Void)? = nil
    var longPressAction: (() -> Void)? = nil
    var longPressToggle: (() -> Void)? = nil
    /// Owner 08-15: a 1s hold is attached only to the `<<` / `>>` boundary-jump
    /// buttons. Play is reserved for search-mode selection; frame-step,
    /// scissors, eraser and I never receive this recognizer.
    var repositionLongPressAction: (() -> Void)? = nil
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var repeatTask: Task<Void, Never>?
    @State private var suppressReleaseTap = false
    @State private var pressLifecycleIsActive = false
    @State private var activeTouchSequenceID: String?
    @State private var nativeTouchIDs: Set<ObjectIdentifier> = []
    @GestureState private var isTouchGestureActive = false

    var body: some View {
        Button {
            if suppressReleaseTap {
                suppressReleaseTap = false
            } else if isEnabled {
                if accessibilityID == "button.video.playPause"
                    || accessibilityID == "button.video_panel.fullscreen_play_pause" {
                    NotificationCenter.default.post(
                        name: .taptionPlaybackInteractionRequested,
                        object: nil
                    )
                }
                // Mode-toggle buttons stay interactive while the tap action
                // is unavailable (see .disabled below), so the tap itself is
                // gated here instead.
                action()
            }
        } label: {
            Group {
                if showsClipMergeIcon {
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.system(size: iconFontSize * iconScale, weight: .semibold))
                } else if tintFollowsPlayheadSliceAction {
                    TransportScissorsModeIcon(
                        target: editorInterfaceSettings.playheadSliceAction,
                        size: iconFontSize * iconScale
                    )
                } else if let eraserTarget {
                    TransportEraserModeIcon(
                        target: eraserTarget,
                        size: iconFontSize * iconScale
                    )
                } else if showsTabTimingIcon {
                    TransportTabTimingIcon(size: iconFontSize * iconScale)
                } else if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: iconFontSize * iconScale, weight: .semibold))
                } else {
                    Text(title)
                        .font(.system(
                            size: iconFontSize * iconScale,
                            weight: .semibold
                        ))
                }
            }
            .foregroundStyle(iconColor)
            .scaleEffect(x: iconScaleX, y: iconScaleY)
            .frame(width: size, height: size)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(
                    cornerRadius: min(
                        TaptionDesignMetrics.controlCornerRadius,
                        size * 0.28
                    ),
                    style: .continuous
                )
                .fill(
                    fillsAccentBackground && isEnabled
                        ? (resolvedAccentColor
                            ?? editorInterfaceSettings.palette.playbackPlayAccent)
                        : showsAccent
                            ? editorInterfaceSettings.palette.controlIslandSelectedFill
                            : editorInterfaceSettings.palette.controlIslandSubtleFill
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: min(
                        TaptionDesignMetrics.controlCornerRadius,
                        size * 0.28
                    ),
                    style: .continuous
                )
                    .stroke(strokeColor, lineWidth: 1)
            )
            .accessibilityIdentifier(accessibilityID)
        }
        .buttonStyle(.plain)
        .gesture(
            VideoTransportTouchLifecycleGesture { phase, touchIDs, activeTouchCount in
                handleNativeTouchPhase(
                    phase: phase,
                    touchIDs: touchIDs,
                    activeTouchCount: activeTouchCount
                )
            }
        )
        .modifier(
            WidgetRepositionHoldModifier(
                action: repositionLongPressAction.map { activate in
                    {
                        // Invariant: the release that ends this hold must NOT
                        // toggle playback. The existing latch is the same one
                        // the scissors mode toggle uses, and the Button action
                        // clears it, so the very next tap works normally.
                        suppressReleaseTap = true
                        activate()
                    }
                }
            )
        )
        // A Button's internal tap recognizer can win over
        // `.onLongPressGesture` on a physical device. Keep Button semantics,
        // but recognize the hold alongside it so the scissors mode toggle
        // and frame-step fast scan both fire reliably.
        .simultaneousGesture(
            // Owner spec: the scissors MODE TOGGLE is a deliberate 0.5s hold;
            // only the frame-step fast scan uses the quicker 0.32s (review A4
            // caught ui17 flattening both to 0.32 — a hesitant 0.35s press
            // toggled the cut target instead of cutting).
            LongPressGesture(
                minimumDuration:
                    longPressToggle != nil ? 0.5 : 0.32,
                maximumDistance: 24
            )
                .onEnded { _ in
                    handleLongPress()
                },
            including: .all
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isTouchGestureActive) { _, state, _ in
                    state = true
                }
                .onChanged { _ in
                    guard VideoTransportHoldLifecyclePolicy.acceptsContact(
                        isPressActive: pressLifecycleIsActive
                    ) else { return }
                    pressLifecycleIsActive = true
                    onContactBegan?()
                    // A cancelled hold can leave a latch with no Button
                    // release action to consume it. A new contact always
                    // starts a clean interaction.
                    suppressReleaseTap = false
                    let sequenceID = UUID().uuidString
                    activeTouchSequenceID = sequenceID
                    guard firesActionOnTouchDown, isEnabled else { return }

                    // IMPORTANT!! Timing alignment changes visible timeline
                    // truth. Dispatch it on the first touch sample so the
                    // subtitle surface can update while the finger is still
                    // down; touch-up must only finish the gesture.
                    suppressReleaseTap = true
                    let actionStartedAt = ProcessInfo.processInfo.systemUptime
                    action()
                    let actionElapsedMS = max(
                        0,
                        ProcessInfo.processInfo.systemUptime - actionStartedAt
                    ) * 1_000
                    AutomationLogger.shared.log(
                        "video_transport_touch_down_action",
                        fields: [
                            "touch_sequence_id": .string(sequenceID),
                            "control_id": .string(accessibilityID),
                            "phase": .string("action_completed"),
                            "activation_policy": .string("touch_down"),
                            "fires_on_touch_down": .bool(true),
                            "action_invoked_before_touch_up": .bool(true),
                            "dispatch_count": .int(1),
                            "action_elapsed_ms": .double(actionElapsedMS),
                            "frame_budget_ms": .double(
                                InteractionFrameBudgetPolicy.budgetMilliseconds()
                            ),
                            "status": .string("ok")
                        ]
                    )
                }
                .onEnded { _ in
                    if firesActionOnTouchDown,
                       let sequenceID = activeTouchSequenceID {
                        AutomationLogger.shared.log(
                            "video_transport_touch_down_action",
                            fields: [
                                "touch_sequence_id": .string(sequenceID),
                                "control_id": .string(accessibilityID),
                                "phase": .string("ended"),
                                "activation_policy": .string("touch_down"),
                                "dispatch_count": .int(1),
                                "status": .string("ok")
                            ]
                        )
                    }
                    activeTouchSequenceID = nil
                    pressLifecycleIsActive = false
                    repeatTask?.cancel()
                    repeatTask = nil
                },
            including: .all
        )
        .onChange(of: isTouchGestureActive) { _, isActive in
            guard !isActive else { return }
            // SwiftUI resets GestureState for both a normal end and a
            // cancellation, while DragGesture.onEnded is skipped on cancel.
            // The repeat task must therefore be stopped from this reset path.
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onDisappear {
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onChange(of: isEnabled) { _, _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onChange(of: playbackState) { _, _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        // Review A3: SwiftUI drops DragGesture.onEnded on touch CANCELLATION
        // (control center, incoming call) — the fast scan kept stepping and
        // the stale latch swallowed the next tap. App resign is the reliable
        // cancel signal available to a plain view.
        .onReceive(
            NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
        ) { _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            suppressReleaseTap = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionPlaybackInteractionRequested
            )
        ) { _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionVideoTransportMultitouchCancelled
            )
        ) { _ in
            nativeTouchIDs.removeAll()
            cancelRepeatForNativeTouch()
        }
        // A button with a mode toggle must never disable itself: the owner
        // hit a deadlock where switching the scissors to a mode with no
        // target at the playhead turned isEnabled false, which killed the
        // very long-press needed to switch back. Toggle-capable buttons keep
        // their gestures alive and gate only the tap action (above).
        .disabled(!isEnabled && longPressToggle == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
    }

    private func handleLongPress() {
        if let longPressToggle {
            guard VideoTransportHoldLifecyclePolicy.canStartModeToggle(
                isPressActive: pressLifecycleIsActive,
                hasActivePressToken: activeTouchSequenceID != nil,
                hasSingleNativeTouch: nativeTouchIDs.count == 1
            ) else { return }
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            repeatTask?.cancel()
            repeatTask = nil
            // Mode switching is always allowed — it is how the user escapes
            // a mode whose tap action currently has no target. The release
            // tap after this hold must not fire a cut; the latch is armed
            // here and cleared either by the swallowed release (Button
            // action) or on the next long-press cycle.
            suppressReleaseTap = true
            longPressToggle()
            return
        }
        guard isEnabled else { return }
        startFastScan()
    }


    private func startFastScan() {
        guard VideoTransportHoldLifecyclePolicy.canStartFastScan(
            isEnabled: isEnabled,
            hasLongPressAction: longPressAction != nil,
            isPressActive: pressLifecycleIsActive,
            hasActivePressToken: activeTouchSequenceID != nil,
            hasRepeatTask: repeatTask != nil,
            hasSingleNativeTouch: nativeTouchIDs.count == 1
        ), let longPressAction,
           let sequenceID = activeTouchSequenceID else { return }
        suppressReleaseTap = true
        repeatTask = Task { @MainActor in
            var repeatTick = 0
            while !Task.isCancelled,
                  VideoTransportHoldLifecyclePolicy.ownsPress(
                      activePressToken: activeTouchSequenceID,
                      candidatePressToken: sequenceID,
                      isPressActive: pressLifecycleIsActive
                  ) {
                longPressAction()
                let interval = VideoTransportHoldAccelerationPolicy
                    .repeatIntervalNanoseconds(repeatTick: repeatTick)
                repeatTick += 1
                do {
                    try await Task.sleep(nanoseconds: interval)
                } catch {
                    break
                }
            }
        }
    }

    private func handleNativeTouchPhase(
        phase: VideoTransportNativeTouchPhase,
        touchIDs: Set<ObjectIdentifier>,
        activeTouchCount: Int
    ) {
        switch phase {
        case .began:
            let currentTouchIDs = nativeTouchIDs
            nativeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
                phase: phase,
                currentTouchIDs: currentTouchIDs,
                eventTouchIDs: touchIDs
            )
            if VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: phase,
                currentTouchIDs: currentTouchIDs,
                eventTouchIDs: touchIDs,
                activeTouchCount: activeTouchCount
            ) {
                cancelRepeatForNativeTouch()
            }
        case .ended:
            let currentTouchIDs = nativeTouchIDs
            nativeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
                phase: phase,
                currentTouchIDs: currentTouchIDs,
                eventTouchIDs: touchIDs
            )
            cancelRepeatForNativeTouch()
        case .cancelled, .multitouch:
            nativeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
                phase: phase,
                currentTouchIDs: nativeTouchIDs,
                eventTouchIDs: touchIDs
            )
            if VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: phase,
                currentTouchIDs: nativeTouchIDs,
                eventTouchIDs: touchIDs,
                activeTouchCount: activeTouchCount
            ) {
                cancelRepeatForNativeTouch()
            }
        }
    }

    private func cancelRepeatForNativeTouch() {
        activeTouchSequenceID = nil
        pressLifecycleIsActive = false
        repeatTask?.cancel()
        repeatTask = nil
    }

    private var resolvedAccentColor: Color? {
        if tintFollowsPlayheadSliceAction {
            return editorInterfaceSettings.palette.playbackSliceInk(
                for: editorInterfaceSettings.playheadSliceAction
            )
        }
        if let eraserTarget {
            return editorInterfaceSettings.palette.playbackEraseInk(for: eraserTarget)
        }
        return accentColor
    }

    private var iconColor: Color {
        // The filled accent play control needs the palette's on-accent ink for
        // a high-contrast glyph; disabled falls through to the standard path.
        if fillsAccentBackground, isEnabled {
            return filledAccentInkColor
                ?? editorInterfaceSettings.palette.playbackPlayInk
        }
        if showsAccent, let accentColor = resolvedAccentColor {
            if isEnabled {
                return accentColor
            }
            // The accent IS the mode indicator on toggle-capable buttons
            // (clip/subtitle use the theme's contrasting pair) and must survive
            // the disabled state — the long-press mode switch stays available
            // there. Plain accented buttons (clip skip) fall through to the
            // standard disabled color instead of a misleading dimmed accent.
            if longPressToggle != nil {
                return accentColor.opacity(0.45)
            }
        }
        if !showsAccent, let inactiveIconColor {
            return isEnabled
                ? inactiveIconColor
                : inactiveIconColor.opacity(0.38)
        }
        if editorInterfaceSettings.palette.usesLightControlAppearance {
            return isEnabled
                ? editorInterfaceSettings.palette.primaryText
                : editorInterfaceSettings.palette.mutedText.opacity(0.55)
        }
        return isEnabled ? Color.white : Color.white.opacity(0.38)
    }

    private var strokeColor: Color {
        if editorInterfaceSettings.palette.usesLightControlAppearance {
            return editorInterfaceSettings.palette.border.opacity(isEnabled ? 0.82 : 0.48)
        }
        return Color.white.opacity(isEnabled ? 0.16 : 0.08)
    }
}

private struct TransportEraserModeIcon: View {
    let target: TimelineSliceEditTarget
    let size: CGFloat

    var body: some View {
        ZStack {
            switch target {
            case .clip:
                TransportFilmCutTargetGlyph()
                    .frame(width: size * 0.96, height: size * 0.48)
                    .offset(x: size * 0.08, y: -size * 0.18)
            case .subtitle:
                Text(verbatim: "A")
                    .font(.system(size: size * 0.80, weight: .black, design: .rounded))
                    .offset(x: size * 0.12, y: -size * 0.13)
            }

            Image(systemName: "eraser")
                .font(.system(size: size * 0.54, weight: .bold))
                .rotationEffect(.degrees(-28))
                .offset(x: -size * 0.18, y: size * 0.24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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
