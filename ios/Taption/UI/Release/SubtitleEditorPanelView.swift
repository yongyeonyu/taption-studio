import Combine
import SwiftUI
import UIKit

/// Editing owns the same fixed-center focus as normal subtitle navigation. A
/// row tap, timeline edit transfer or transport editing entry materializes and
/// centers that row before focus so edit mode never changes its visual anchor.
nonisolated enum SubtitleEditorFocusCenteringPolicy {
    static func preservesCurrentScrollPosition(
        reason: SubtitleEditorVisibleTargetRequest.Reason,
        source: SubtitleEditorScrollFollowSource = .none
    ) -> Bool {
        // IMPORTANT!! Edit-mode targets are centered by
        // SubtitleEditorScrollFollowPolicy. Do not preserve a stale offset for
        // direct row selection or any navigation source.
        _ = reason
        _ = source
        return false
    }

    static func requiresTargetMaterialization(
        reason: SubtitleEditorVisibleTargetRequest.Reason,
        source: SubtitleEditorScrollFollowSource,
        hasActiveRegistration: Bool
    ) -> Bool {
        guard !hasActiveRegistration,
              reason == .editingSubtitleEditor || reason == .editingTimeline else {
            return false
        }
        return source == .globalCanvas
            || source == .timelineTrackpad
            || source == .editingEntry
    }
}

private struct SubtitleEditorPlaybackBusOverride: Equatable {
    let activeSubtitleID: UUID?
    let followSource: SubtitleEditorScrollFollowSource
}

private enum SubtitleEditorPanelCoordinateSpace {
    static let name = "subtitle_editor_panel"
}

private struct SubtitleSpeakerFilterMenuButtonFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(
        value: inout CGRect?,
        nextValue: () -> CGRect?
    ) {
        value = nextValue() ?? value
    }
}

private struct SubtitleSpeakerFilterMenuPopoverFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(
        value: inout CGRect?,
        nextValue: () -> CGRect?
    ) {
        value = nextValue() ?? value
    }
}

struct SubtitleEditorPanelView: View, Equatable {
    static func == (lhs: SubtitleEditorPanelView, rhs: SubtitleEditorPanelView) -> Bool {
        lhs.subtitlesRevision == rhs.subtitlesRevision
            && lhs.subtitles.count == rhs.subtitles.count
            && (lhs.subtitlesRevision != 0 || lhs.subtitles == rhs.subtitles)
            && lhs.committedPresentationCoordinator === rhs.committedPresentationCoordinator
            && lhs.keyboardNavigationController === rhs.keyboardNavigationController
            && lhs.sourceName == rhs.sourceName
            && lhs.subtitleSourceFilename == rhs.subtitleSourceFilename
            && lhs.isPlaying == rhs.isPlaying
            && lhs.showsPlaybackSelectionChrome == rhs.showsPlaybackSelectionChrome
            && lhs.activeSubtitleID == rhs.activeSubtitleID
            && lhs.selectedSubtitleID == rhs.selectedSubtitleID
            && lhs.visibleTarget == rhs.visibleTarget
            && lhs.navigationFocusFrame == rhs.navigationFocusFrame
            && lhs.overlappingSubtitleIDs == rhs.overlappingSubtitleIDs
            && lhs.subtitleLintFindings == rhs.subtitleLintFindings
            && lhs.lowConfidenceSubtitleIDs == rhs.lowConfidenceSubtitleIDs
            && lhs.unsavedSubtitleChanges == rhs.unsavedSubtitleChanges
            && lhs.subtitleStyleSettings == rhs.subtitleStyleSettings
            && lhs.isPremiumActive == rhs.isPremiumActive
            && lhs.showsSpeakerIcon == rhs.showsSpeakerIcon
            && lhs.allowsEditing == rhs.allowsEditing
            && lhs.hidesTopActions == rhs.hidesTopActions
            && lhs.hidesTimeTags == rhs.hidesTimeTags
            && lhs.usesEditModeRowPresentation == rhs.usesEditModeRowPresentation
            && lhs.timelineMarkers == rhs.timelineMarkers
            && lhs.activeEditingSubtitleEditorID == rhs.activeEditingSubtitleEditorID
            && lhs.focusedSubtitleEditorID == rhs.focusedSubtitleEditorID
            && lhs.suppressRowTextFocus == rhs.suppressRowTextFocus
            && lhs.allowsActiveAutoScroll == rhs.allowsActiveAutoScroll
            && lhs.scrollFollowSource == rhs.scrollFollowSource
            && lhs.timelineMarkerFrames == rhs.timelineMarkerFrames
            && lhs.timelineMarkersFPS == rhs.timelineMarkersFPS
            && lhs.topMenuRailLift == rhs.topMenuRailLift
    }

    @Environment(\.appUILocalization) private var appUILocalization
    let subtitles: [SubtitleSegment]
    let subtitlesRevision: Int
    let committedPresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator
    let sourceName: String
    let subtitleSourceFilename: String
    let isPlaying: Bool
    let showsPlaybackSelectionChrome: Bool
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let visibleTarget: SubtitleEditorVisibleTargetRequest?
    let navigationFocusFrame: Int?
    let overlappingSubtitleIDs: Set<UUID>
    let subtitleLintFindings: [UUID: [SubtitleLintFinding]]
    var lowConfidenceSubtitleIDs: Set<UUID> = []
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let showsSpeakerIcon: Bool
    let allowsEditing: Bool
    var hidesTopActions = false
    var hidesTimeTags = false
    /// Owner (07-29) 1-A/1-B/1-E: edit mode pins the row time tag to the start
    /// time, arms the in-place full-text overlay on the playhead row, and
    /// suppresses the normal-mode marker preview popup.
    var usesEditModeRowPresentation = false
    /// Owner (07-29) 1-E: full marker list, used to build the normal-mode
    /// preview popup for the highlighted subtitle.
    var timelineMarkers: [TimelineMarker] = []
    let onSelectSubtitle: (UUID) -> Void
    let onEditText: (UUID, String) -> Void
    let onRequestTimeTagEdit: (SubtitleSegment) -> Void
    let onDeleteRow: (UUID) -> Void
    let onDeleteSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSilenceSegment: (SubtitleSegment) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onCloseSubtitles: () -> Void
    let activeEditingSubtitleEditorID: UUID?
    let focusedSubtitleEditorID: UUID?
    let suppressRowTextFocus: Bool
    let allowsActiveAutoScroll: Bool
    let scrollFollowSource: SubtitleEditorScrollFollowSource
    let keyboardNavigationController: EditorTextInputNavigationController
    let onDismissEditingTouch: () -> Void
    let onBeginTextEditing: (UUID) -> Void
    let onTextFocusChanged: (UUID, Bool) -> Void
    let onKeyboardEscapePressed: () -> Void
    var onKeyboardReturnCommit: () -> Void = {}
    // Owner (07-18, v353 device log): fired on each manual subtitle-list scroll
    // movement so the keyboard-retention owner can keep edit mode alive when the
    // focused row is virtualized out of the materialized window.
    var onSubtitleListScrollActivity: () -> Void = {}
    // Owner-approved commercial-NLE UX candidate: segment context menu.
    var onSegmentContextAction: (SubtitleSegment, SubtitleEditorRowContextAction) -> Void = { _, _ in }
    var onShowSubtitleWarnings: (UUID, Int, [String]) -> Void = { _, _, _ in }
    // Owner P2/P3/P4: user marker frames + the fps to map them onto segment
    // frame ranges, plus the flag tap (jump) and long-press (delete) actions.
    var timelineMarkerFrames: [Int] = []
    var timelineMarkersFPS: Double = FrameClockSync.defaultFPS
    var onMarkerFlagTap: (Int) -> Void = { _ in }
    var onDeleteMarkersInSegment: (SubtitleSegment) -> Void = { _ in }
    var topMenuRailLift: CGFloat = 0
    @State private var scrollOffsetY: CGFloat = 0
    @State private var scrollViewportHeight: CGFloat = 0
    @State private var scrollViewportWidth: CGFloat = 0
    /// Playback-boundary active subtitle delivered by the visual transaction
    /// bus. During playback the model no longer fires a root invalidation at
    /// subtitle boundaries (the boundary hitch), so the panel — like the frame
    /// track / video overlay / viewport canvas — tracks the active row through
    /// the bus. The `activeSubtitleID` parameter stays the anchor: whenever a
    /// root re-evaluation refreshes it (pause, stop, selection, edit, media
    /// swap), the bus value is cleared and the parameter wins again.
    @State private var playbackBusOverride: SubtitleEditorPlaybackBusOverride?
    /// Last non-gap row centered by the retained playback transcript. It also
    /// keeps that surface in bus-drive mode through the pause reconciliation;
    /// the following `onChange` writes the shipping list's final center first,
    /// then clears this handoff token so mirroring can resume without a frame at
    /// the old offset.
    @State private var retainedPlaybackHandoffTargetID: UUID?
    /// PLB928R249: live playback row while the retained transcript follows.
    /// Held in `@State` as a reference the panel does not observe, so a
    /// subtitle boundary re-renders only the marker/warning preview reader,
    /// not the whole panel (whose shipping list stays frozen anyway).
    @State private var playbackFollowLeaf = SubtitleEditorPlaybackFollowLeaf()
    /// Owner (07-29) 1: the subtitle the 1-E marker preview was pinned to when
    /// a timeline drag scrubbed the playhead out of it.
    ///
    /// A normal-mode drag deliberately does NOT refresh `playbackBusOverride`
    /// (intermediate scrubs are leaf-only, so the shipping SwiftUI list stays
    /// frozen while the retained transcript moves). That froze the marker
    /// preview too: it kept pointing at a subtitle the playhead had already
    /// left. Recording just the dismissed anchor here re-hides the popup
    /// without unfreezing the list, and it is written at most twice per drag —
    /// once when the playhead leaves, once when a release lands back inside —
    /// so the per-input-frame cost stays four `O(1)` comparisons.
    @State private var markerPreviewScrubDismissedAnchorID: UUID?
    @State private var scrollPosition = ScrollPosition(idType: UUID.self)
    @State private var scrollDriver = SubtitleEditorScrollDriver()
    @State private var isScrollMovementSettled = true
    /// Q1 subtitle search. The search UI floats above the virtualized list as an
    /// overlay so the 120Hz scroll/window machinery is untouched; matches are
    /// computed only while the overlay is open (see `searchOverlay`).
    @State private var searchQuery = ""
    @State private var isSearchPresented = false
    /// CMP-001/CMP-002: search options, replacement text, the active tool row
    /// and the last bulk-edit status line. Presentation state only; the
    /// document is changed solely through `subtitleBulkTextEdit`.
    @State private var searchOptions = SubtitleEditorSearchOptions.standard
    @State private var replacementText = ""
    @State private var searchToolsMode = SubtitleEditorSearchToolsMode.find
    @State private var bulkEditStatusMessage: String?
    /// Local presentation only.  The source subtitle array is intentionally
    /// never filtered or re-indexed, which keeps edit/selection/playhead truth
    /// stable when a row is temporarily hidden and restored.
    @State private var selectedSpeakerFilterID: String?
    @State private var isSpeakerFilterMenuPresented = false
    @State private var speakerFilterButtonFrame: CGRect?
    @State private var speakerFilterPopoverFrame: CGRect?
    @FocusState private var isSearchFieldFocused: Bool
    @StateObject private var viewportWindowCache = SubtitleEditorViewportWindowCache()
    @StateObject private var rowTextLayoutCache = SubtitleEditorRowTextLayoutCache()
    @StateObject private var proofreadingCoordinator = SubtitleProofreadingCoordinator()
    @StateObject private var scribbleChipsCoordinator = ScribbleCandidateChipsCoordinator()
    @StateObject private var proofreadingScanCoordinator =
        SubtitleProofreadingScanCoordinator.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.subtitleBulkTextEdit) private var subtitleBulkTextEdit
    @Environment(\.subtitleTypingEffect) private var subtitleTypingEffect
    @Environment(\.displayScale) private var displayScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        let speakerFilterProjectionKey = SubtitleEditorSpeakerFilterPolicy.projectionKey(
            speakerID: selectedSpeakerFilterID,
            query: searchQuery
        )
        let displayedSubtitles = SubtitleEditorSpeakerFilterPolicy.filtered(
            subtitles: subtitles,
            speakerID: selectedSpeakerFilterID,
            query: searchQuery
        )
        let rowTextLayoutWidth = SubtitleEditorPanelLayoutMetrics.rowTextLayoutWidth(
            scrollViewportWidth: scrollViewportWidth,
            renderedTimeTagColumnWidth: renderedTimeTagColumnWidth
        )
        let requiredEditingFocusRowID: UUID? = activeEditingSubtitleEditorID.flatMap { segmentID in
            guard displayedSubtitles.contains(where: { $0.id == segmentID }) else {
                // Keep the real edit session alive while the local filter hides
                // its row.  Do not manufacture a replacement focus target.
                return nil
            }
            guard visibleTarget?.id == segmentID,
                  let reason = visibleTarget?.reason,
                  SubtitleEditorFocusCenteringPolicy.requiresTargetMaterialization(
                    reason: reason,
                    source: scrollFollowSource,
                    hasActiveRegistration: keyboardNavigationController.hasActiveTextInputRegistration(
                      mode: .subtitleEditor,
                      segmentID: segmentID
                    )
                  ) else {
                return nil
            }
            return segmentID
        }
        let viewportResolution = viewportWindowCache.resolve(
            subtitlesRevision: subtitlesRevision,
            subtitles: displayedSubtitles,
            projectionKey: speakerFilterProjectionKey,
            settings: editorInterfaceSettings,
            maxLineCount: subtitleEditorDisplayMaxLineCount,
            layoutWidth: rowTextLayoutWidth,
            displayScale: displayScale,
            textLayoutCache: rowTextLayoutCache,
            contentOffsetY: scrollOffsetY,
            viewportHeight: max(1, scrollViewportHeight),
            isMovementSettled: isScrollMovementSettled,
            requiredRowID: requiredEditingFocusRowID
        )
        let _ = logKeyboardLifecycleFunction(
            "subtitle_editor_viewport_resolved_for_keyboard",
            fields: [
                "required_row_id": .string(requiredEditingFocusRowID?.uuidString ?? ""),
                "required_row_materialized": .bool(
                    requiredEditingFocusRowID.map { requiredID in
                        viewportResolution.range.contains { index in
                            displayedSubtitles[index].id == requiredID
                        }
                    } ?? false
                ),
                "materialized_range_lower_bound": .int(viewportResolution.range.lowerBound),
                "materialized_range_upper_bound": .int(viewportResolution.range.upperBound),
                "materialized_row_count": .int(viewportResolution.range.count),
                "scroll_follow_source": .string(String(describing: scrollFollowSource))
            ],
            flush: requiredEditingFocusRowID != nil,
            minimumInterval: requiredEditingFocusRowID == nil ? 0.50 : 0
        )
        BorderPanel(title: AppUIStrings.subtitleEditorPanelTitle, showsTitle: false, drawsBorder: false) {
            VStack(spacing: 0) {
                if !hidesTopActions {
                    // Non-scrolling reservation for the floating search/close
                    // rail. Landscape keyboard editing hides the entire rail
                    // and reservation; portrait keeps this canonical top
                    // boundary so opening the keyboard cannot shift the list
                    // under the system status area.
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.topMenuBarBackground)
                        .frame(
                            height: SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
                                topMenuRailLift: topMenuRailLift
                            )
                        )
                        .accessibilityHidden(true)
                }
                Group {
                    if displayedSubtitles.isEmpty {
                        Text(appUILocalization.text(AppUIStrings.emptySubtitlesMessage))
                            .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        VStack(spacing: 0) {
                            ScrollViewReader { _ in
                                GeometryReader { geometry in
                                    ZStack(alignment: .trailing) {
                                        ScrollView(.vertical, showsIndicators: false) {
                                            GeometryReader { offsetProxy in
                                                Color.clear.preference(
                                                    key: SubtitleEditorScrollOffsetPreferenceKey.self,
                                                    value: offsetProxy.frame(
                                                        in: .named(SubtitleEditorScrollCoordinateSpace.name)
                                                    ).minY
                                                )
                                            }
                                            .frame(height: 0)

                                            VStack(alignment: .leading, spacing: 0) {
                                                Color.clear
                                                    .frame(height: viewportResolution.topSpacerHeight)
                                                    .contentShape(Rectangle())
                                                    .accessibilityHidden(true)
                                                ForEach(displayedSubtitles[viewportResolution.range]) { segment in
                                                    rowView(for: segment)
                                                }
                                                Color.clear
                                                    .frame(height: viewportResolution.bottomSpacerHeight)
                                                    .contentShape(Rectangle())
                                                    .accessibilityHidden(true)
                                            }
                                            .background(
                                                SubtitleEditorScrollViewResolver(
                                                    scrollDriver: scrollDriver,
                                                    onScrollOffsetChanged: { offsetY in
                                                        let resolvedOffsetY = max(0, offsetY)
                                                        guard abs(scrollOffsetY - resolvedOffsetY) > 0.5 else {
                                                            return
                                                        }
                                                        scrollOffsetY = resolvedOffsetY
                                                        SubtitleEditorScrollNotificationPhaseProbe
                                                            .noteEditorStateWrite(
                                                                writer: "scroll_driver_notification",
                                                                value: Double(resolvedOffsetY)
                                                            )
                                                    },
                                                    onScrollMovementSettledChanged: { isSettled in
                                                        guard isScrollMovementSettled != isSettled else {
                                                            return
                                                        }
                                                        isScrollMovementSettled = isSettled
                                                        SubtitleEditorScrollNotificationPhaseProbe
                                                            .noteEditorStateWrite(
                                                                writer: "scroll_movement_settled",
                                                                value: isSettled ? 1 : 0
                                                            )
                                                    }
                                                )
                                            )
                                        }
                                        .padding(.trailing, SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows)
                                        .scrollTargetLayout()
                                        .accessibilityIdentifier("list.subtitle_segments")
                                        .coordinateSpace(name: SubtitleEditorScrollCoordinateSpace.name)
                                        .scrollIndicators(.hidden)
                                        .scrollPosition($scrollPosition)
                                        .scrollDismissesKeyboard(.never)
                                        // Owner 667: scroll surfaces share the
                                        // trackpad's material. The resolver is
                                        // scoped inside this list's content.
                                        .background(
                                            editorInterfaceSettings.palette.scrollSurface(
                                                replacingDark: Color.clear
                                            )
                                        )
                                        .onPreferenceChange(SubtitleEditorScrollOffsetPreferenceKey.self) { value in
                                            let resolvedOffsetY = max(0, -value)
                                            guard abs(scrollOffsetY - resolvedOffsetY) > 0.5 else {
                                                return
                                            }
                                            scrollOffsetY = resolvedOffsetY
                                            SubtitleEditorScrollNotificationPhaseProbe
                                                .noteEditorStateWrite(
                                                    writer: "scroll_offset_preference",
                                                    value: Double(resolvedOffsetY)
                                                )
                                            // Only a manual finger scroll can virtualize the
                                            // focused row out from under an active edit; note it
                                            // so retention keeps the keyboard through the dismantle.
                                            if scrollDriver.isManualScrollActive {
                                                onSubtitleListScrollActivity()
                                            }
                                        }
                                        .onAppear {
                                            scrollViewportHeight = geometry.size.height
                                            scrollViewportWidth = geometry.size.width
                                            scrollToVisibleTarget(animated: false)
                                        }
                                        .onChange(of: geometry.size.height) { _, height in
                                            scrollViewportHeight = height
                                            guard !scrollDriver.isManualScrollActive else {
                                                return
                                            }
                                            if let requiredEditingFocusRowID {
                                                scrollTo(
                                                    id: requiredEditingFocusRowID,
                                                    animated: false,
                                                    source: effectiveScrollFollowSource,
                                                    behaviorOverride: .center,
                                                    viewportHeightOverride: height
                                                )
                                            } else {
                                                scrollToVisibleTarget(
                                                    animated: false,
                                                    viewportHeightOverride: height
                                                )
                                            }
                                        }
                                        .onChange(of: geometry.size.width) { _, width in
                                            scrollViewportWidth = width
                                        }
                                        .onChange(of: visibleTarget) { _, newValue in
                                            guard let newValue else { return }
                                            guard !SubtitleEditorFocusCenteringPolicy
                                                .preservesCurrentScrollPosition(
                                                    reason: newValue.reason,
                                                    source: scrollFollowSource
                                                )
                                            else {
                                                return
                                            }
                                            scrollTo(
                                                id: newValue.id,
                                                animated: SubtitleEditorScrollFollowPolicy
                                                    .shouldAnimateSelectionFollow(
                                                        source: scrollFollowSource
                                                    ),
                                                source: scrollFollowSource
                                            )
                                        }
                                        .onChange(of: navigationFocusFrame) { _, _ in
                                            guard SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                                                selectedSubtitleID: selectedSubtitleID,
                                                activeSubtitleID: effectiveActiveSubtitleID,
                                                isManualScrollActive: scrollDriver.isManualScrollActive,
                                                source: scrollFollowSource,
                                                usesRetainedScrubTranscript: !hidesTopActions
                                            ) else {
                                                return
                                            }
                                            scrollToVisibleTarget(animated: false)
                                        }
                                        .onChange(of: effectiveActiveSubtitleID) { previousValue, newValue in
                                            // Normal-mode playback is drawn by
                                            // the retained transcript above
                                            // this list. Keep the virtualized
                                            // SwiftUI list frozen at each
                                            // boundary; pause/stop performs one
                                            // explicit centered handoff below.
                                            guard !usesRetainedPlaybackFollow
                                                    || playbackBusOverride?.followSource
                                                        != .playback else {
                                                return
                                            }
                                            guard !blocksActiveAutoScroll else {
                                                return
                                            }
                                            guard playbackBusOverride != nil
                                                    || !scrollDriver.isManualScrollActive else {
                                                return
                                            }
                                            guard SubtitleListAutoHighlight.shouldAutoScroll(
                                                previousActiveID: previousValue,
                                                nextActiveID: newValue,
                                                allowsFollow: playbackBusOverride != nil
                                                    || allowsActiveAutoScroll
                                            ), let newValue else {
                                                return
                                            }
                                            scrollTo(
                                                id: newValue,
                                                animated: SubtitleEditorScrollFollowPolicy
                                                    .shouldAnimateSelectionFollow(
                                                        source: effectiveScrollFollowSource
                                                    ),
                                                source: effectiveScrollFollowSource
                                            )
                                        }
                                        .onChange(of: allowsActiveAutoScroll) { _, allowsFollow in
                                            guard !blocksActiveAutoScroll else {
                                                return
                                            }
                                            guard !scrollDriver.isManualScrollActive else {
                                                return
                                            }
                                            guard SubtitleListAutoHighlight.shouldAutoScroll(
                                                previousActiveID: nil,
                                                nextActiveID: effectiveActiveSubtitleID,
                                                allowsFollow: allowsFollow
                                            ), let effectiveActiveSubtitleID else {
                                                return
                                            }
                                            scrollTo(
                                                id: effectiveActiveSubtitleID,
                                                animated: SubtitleEditorScrollFollowPolicy
                                                    .shouldAnimateSelectionFollow(
                                                        source: scrollFollowSource
                                                    ),
                                                source: scrollFollowSource
                                            )
                                        }
                                        .onChange(of: subtitlesRevision) { _, _ in
                                            guard !scrollDriver.isManualScrollActive else {
                                                return
                                            }
                                            scrollToVisibleTarget(animated: false)
                                        }

                                        if SubtitleEditorScrubSurfacePromotionPolicy
                                            .mountsRetainedTranscript(
                                                isPromoted: Self.usesPromotedScrubSurface,
                                                usesEditModeRowPresentation:
                                                    usesEditModeRowPresentation
                                            ) {
                                            SubtitleEditorScrubTranscriptView(
                                                sourceName: sourceName,
                                                // This retained UIKit surface
                                                // sits above the shipping list.
                                                // Feed it the same projection,
                                                // never the unfiltered document.
                                                subtitles: displayedSubtitles,
                                                layoutKey: SubtitleEditorScrubTranscriptLayoutKey(
                                                    subtitlesRevision: subtitlesRevision,
                                                    projectionKey: speakerFilterProjectionKey,
                                                    panelWidthPixels: Int(
                                                        (
                                                            max(0, geometry.size.width)
                                                                * max(1, displayScale)
                                                        ).rounded()
                                                    ),
                                                    textSizeStep:
                                                        editorInterfaceSettings.textSizeStep,
                                                    hidesTimeTags: hidesTimeTags,
                                                    usesEditModeRowPresentation:
                                                        usesEditModeRowPresentation,
                                                    viewportIndexGeneration:
                                                        viewportWindowCache.installedIndexGeneration,
                                                    visualState:
                                                        SubtitleEditorScrubTranscriptVisualStateKey(
                                                            overlappingSubtitleIDs:
                                                                overlappingSubtitleIDs,
                                                            subtitleLintFindings:
                                                                subtitleLintFindings,
                                                            lowConfidenceSubtitleIDs:
                                                                lowConfidenceSubtitleIDs,
                                                            unsavedSubtitleChanges:
                                                                unsavedSubtitleChanges,
                                                            timelineMarkerFrames:
                                                                timelineMarkerFrames,
                                                            timelineMarkersFPS:
                                                                timelineMarkersFPS,
                                                            interfaceSettings:
                                                                editorInterfaceSettings,
                                                            showsSpeakerIcon:
                                                                showsSpeakerIcon,
                                                            subtitleStyleSettings:
                                                                subtitleStyleSettings,
                                                            isPremiumActive:
                                                                isPremiumActive,
                                                            allowsContentEditing:
                                                                allowsEditing,
                                                            typingEffectLineIDs:
                                                                subtitleTypingEffect.lineIDs,
                                                            timelineMarkerContentKinds:
                                                                timelineMarkers.map(\.contentKind)
                                                        )
                                                ),
                                                // The scrub transcript is a
                                                // pixel mirror of the subtitle
                                                // scroll list, so it takes the
                                                // same owner-667 surface.
                                                panelBackground: UIColor(
                                                    editorInterfaceSettings.palette.scrollSurface(
                                                        replacingDark: editorInterfaceSettings
                                                            .palette.panelBackground
                                                    )
                                                ),
                                                moveModePanelBackground: UIColor(
                                                    editorInterfaceSettings.palette
                                                        .subtitleMoveModeEditorBackground
                                                ),
                                                moveModeRowFill: UIColor(
                                                    editorInterfaceSettings.palette
                                                        .subtitleMoveModeEditorRowFill
                                                ),
                                                committedPresentationCoordinator:
                                                    committedPresentationCoordinator,
                                                promotionState:
                                                    scrubTranscriptPromotionState,
                                                scrollDriver: scrollDriver,
                                                // Owner 2026-08-05 defect #5:
                                                // the surface that paints the
                                                // silence "+" answers for it,
                                                // through the same canonical
                                                // document path the shipping
                                                // row's button uses.
                                                onGapAddTapped: { segmentID in
                                                    guard let segment = displayedSubtitles
                                                        .first(where: { $0.id == segmentID }),
                                                          segment.isGap else {
                                                        return
                                                    }
                                                    onAddSubtitleFromSilenceSegment(segment)
                                                },
                                                rowPresentation: { segment in
                                                    scrubTranscriptRowPresentation(
                                                        for: segment,
                                                        layoutWidth:
                                                            SubtitleEditorPanelLayoutMetrics
                                                                .rowTextLayoutWidth(
                                                                    scrollViewportWidth:
                                                                        geometry.size.width,
                                                                    renderedTimeTagColumnWidth:
                                                                        renderedTimeTagColumnWidth
                                                                )
                                                    )
                                                },
                                                rowReuseToken: { segment in
                                                    scrubTranscriptRowReuseToken(
                                                        for: segment
                                                    )
                                                },
                                                rowHeightProvider: { segment in
                                                    viewportWindowCache.rowHeight(for: segment.id)
                                                        ?? SubtitleEditorPanelLayoutMetrics.rowHeight(
                                                            for: segment,
                                                            settings: editorInterfaceSettings,
                                                            maxLineCount: subtitleEditorDisplayMaxLineCount
                                                        )
                                                },
                                                textSynchronizationStore:
                                                    keyboardNavigationController.textSynchronizationStore
                                            )
                                            .padding(
                                                .trailing,
                                                SubtitleEditorPanelLayoutMetrics
                                                    .scrollbarClearanceFromRows
                                            )
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                            // Owner 2026-08-05 defect #5: the
                                            // host's own `hitTest` returns nil
                                            // for every point except the
                                            // silence "+" it painted, so the
                                            // shipping list keeps every other
                                            // touch. A blanket hit-testing
                                            // opt-out here would take the
                                            // glyph's touch away again and
                                            // leave the visible control dead
                                            // whenever the row underneath is
                                            // not editable.
                                            // 661: the promoted surface is
                                            // visual-only. Hiding the SwiftUI
                                            // hosting wrapper keeps the whole
                                            // retained transcript out of the
                                            // accessibility tree so the list
                                            // rows and text inputs underneath
                                            // stay queryable by XCUI (the
                                            // UIKit host also hides its own
                                            // descendants — this covers the
                                            // representable wrapper node).
                                            .accessibilityHidden(true)
                                            .zIndex(40)
                                        }

                                        SubtitleEditorScrollbarView(
                                            contentHeight: viewportResolution.contentHeight,
                                            viewportHeight: geometry.size.height,
                                            contentOffsetY: scrollOffsetY,
                                            scrollDriver: scrollDriver,
                                            onScrollRequest: { targetOffsetY in
                                                scrollToContentOffset(targetOffsetY, animated: false)
                                            }
                                        )
                                        .frame(
                                            width: SubtitleEditorPanelLayoutMetrics.scrollbarHitWidth,
                                            height: geometry.size.height
                                        )
                                        .padding(.trailing, SubtitleEditorPanelLayoutMetrics.scrollbarTrailingInset)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if isSpeakerFilterMenuPresented,
               let excludedFrame = speakerFilterMenuInteractionFrame {
                speakerFilterOutsideDismissOverlay(excludedRect: excludedFrame) {
                    isSpeakerFilterMenuPresented = false
                }
                .zIndex(59)
            }
        }
        .overlay(alignment: .topTrailing) {
            if !hidesTopActions && !subtitles.isEmpty && !isSearchPresented {
                subtitleEditorTopActions
            }
        }
        .overlay(alignment: .topLeading) {
            if !hidesTopActions && !isSearchPresented {
                subtitleEditorMetadata
            }
        }
        .overlay(alignment: .top) {
            if !hidesTopActions && isSearchPresented {
                searchOverlay
            }
        }
        // Owner (07-29) 1-E: normal-mode marker preview, pinned one point
        // OUTSIDE the panel's trailing edge (the side that faces the video
        // player / timeline in the pad landscape layout) and vertically
        // aligned with the highlighted row.
        .overlay(alignment: .topLeading) {
            GeometryReader { panelProxy in
                SubtitleEditorPlaybackFollowLeafReader(leaf: playbackFollowLeaf) { leafActiveID in
                    markerPreviewPopupStack(
                        panelWidth: panelProxy.size.width,
                        activeID: usesLeafPlaybackFollow ? leafActiveID : effectiveActiveSubtitleID
                    )
                }
            }
        }
        .overlay(alignment: .topLeading) {
            GeometryReader { panelProxy in
                ZStack(alignment: .topLeading) {
                    proofreadingOverlay(panelProxy: panelProxy)
                    scribbleChipsOverlay(panelProxy: panelProxy)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.subtitle_editor")
        // CMP015C-D A11Y-06: localized. The English text is unchanged because
        // the UI lanes read this value as their editing gate.
        .accessibilityValue(
            SubtitleEditorRowAccessibility.panelStatus(
                appUILocalization,
                allowsEditing: allowsEditing
            )
        )
        // `usesEditModeRowPresentation` flips exactly at the normal↔editing
        // boundary, so it is this list's own mode-transition edge.
        .uiSurfaceVisibilityCheck(
            surface: UISurfaceVisibilityCheckSurface.subtitleEditorList,
            contentReady: subtitles.isEmpty || !displayedSubtitles.isEmpty,
            modeTransitionKey: usesEditModeRowPresentation
        )
        .onReceive(PlaybackActiveSubtitleVisualTransactionBus.publisher) { transaction in
            guard transaction.sourceName == sourceName else { return }
            #if DEBUG
            guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
                .subtitleEditor,
                transaction: transaction
            ) else { return }
            #endif
            if transaction.presentationSource == .playback {
                guard isPlaying else { return }
            }
            // Normal-mode intermediate timeline scrubs stay leaf-only: the
            // retained transcript moves its surrounding row context while the
            // shipping SwiftUI list remains frozen. On the final input frame,
            // however, the shipping list must be centered explicitly even when
            // the final subtitle ID equals its previous selection.
            //
            // IMPORTANT!! The retained transcript and shipping list are two
            // visual surfaces for one subtitle-editor frame. Never let release
            // hand back to the shipping list at a different Y anchor; repeated
            // drags would make the center focus visibly jump.
            if transaction.presentationSource.isTimelineScrub,
               !hidesTopActions {
                updateMarkerPreviewScrubDismissal(for: transaction)
                if let targetID =
                    SubtitleEditorScrubTranscriptFollowPolicy
                        .finalShippingListHandoffTargetID(
                            isTimelineScrub: true,
                            isFinal: transaction.isFinal,
                            activeSubtitleID: transaction.activeSubtitleID,
                            activeSubtitleSegmentID:
                                transaction.activeSubtitleSegment?.id
                        ) {
                    let followSource: SubtitleEditorScrollFollowSource =
                        transaction.presentationSource == .globalCanvas
                            ? .globalCanvas
                            : .timelineTrackpad
                    // Attribution window for the SwiftUI update this handoff
                    // schedules (one row per writer, release frame only).
                    SubtitleEditorScrollNotificationPhaseProbe
                        .armHandoffAttributionWindow(
                            targetSubtitleID: targetID,
                            projectFrame: transaction.currentFrame
                        )
                    scrollTo(
                        id: targetID,
                        animated: false,
                        source: followSource,
                        behaviorOverride: .center
                    )
                    AutomationLogger.shared.log(
                        "subtitle_editor_scrub_center_handoff_requested",
                        fields: [
                            "target_subtitle_id": .string(
                                targetID.uuidString
                            ),
                            "project_frame": .int(transaction.currentFrame),
                            "viewport_center_y": .double(
                                Double(scrollViewportHeight / 2)
                            ),
                            "follow_source": .string(
                                String(describing: followSource)
                            ),
                            "center_contract": .string(
                                "fixed_editor_frame_center"
                            ),
                            "editor_mode": .string("normal")
                        ]
                    )
                }
                return
            }
            if transaction.presentationSource.isTimelineScrub, transaction.isFinal {
                if let targetID =
                    SubtitleEditorScrubTranscriptFollowPolicy
                        .finalShippingListHandoffTargetID(
                            isTimelineScrub: true,
                            isFinal: true,
                            activeSubtitleID: transaction.activeSubtitleID,
                            activeSubtitleSegmentID:
                                transaction.activeSubtitleSegment?.id
                        ) {
                    let followSource: SubtitleEditorScrollFollowSource =
                        transaction.presentationSource == .globalCanvas
                            ? .globalCanvas
                            : .timelineTrackpad
                    // IMPORTANT!! Edit mode has no retained transcript to mask a
                    // release correction. Commit the final row through the exact
                    // same center anchor used by every intermediate drag frame.
                    SubtitleEditorScrollNotificationPhaseProbe
                        .armHandoffAttributionWindow(
                            targetSubtitleID: targetID,
                            projectFrame: transaction.currentFrame
                        )
                    scrollTo(
                        id: targetID,
                        animated: false,
                        source: followSource,
                        behaviorOverride: .center
                    )
                    AutomationLogger.shared.log(
                        "subtitle_editor_scrub_center_handoff_requested",
                        fields: [
                            "target_subtitle_id": .string(
                                targetID.uuidString
                            ),
                            "project_frame": .int(transaction.currentFrame),
                            "viewport_center_y": .double(
                                Double(scrollViewportHeight / 2)
                            ),
                            "follow_source": .string(
                                String(describing: followSource)
                            ),
                            "center_contract": .string(
                                "fixed_editor_frame_center"
                            ),
                            "editor_mode": .string("edit")
                        ]
                    )
                }
                playbackBusOverride = nil
                return
            }
            let followSource: SubtitleEditorScrollFollowSource = switch transaction.presentationSource {
            case .playback:
                .playback
            case .timelineTrackpad:
                .timelineTrackpad
            case .globalCanvas:
                .globalCanvas
            }
            if playbackFollowLeaf.activeSubtitleID != transaction.activeSubtitleID {
                playbackFollowLeaf.activeSubtitleID = transaction.activeSubtitleID
            }
            if transaction.presentationSource == .playback,
               supportsRetainedPlaybackFollow {
                if let activeSubtitleID = transaction.activeSubtitleID {
                    playbackFollowLeaf.handoffTargetID = activeSubtitleID
                }
                // Already in retained playback follow: the transcript draws
                // this boundary itself and the shipping list is frozen, so
                // only the leaf reader updates (no panel re-evaluation).
                if usesLeafPlaybackFollow { return }
                if let activeSubtitleID = transaction.activeSubtitleID {
                    retainedPlaybackHandoffTargetID = activeSubtitleID
                }
            }
            playbackBusOverride = SubtitleEditorPlaybackBusOverride(
                activeSubtitleID: transaction.activeSubtitleID,
                followSource: followSource
            )
        }
        .onChange(of: activeSubtitleID) { _, newValue in
            // A root re-evaluation refreshed the parameter (pause/stop/selection/
            // edit/media swap): re-anchor on it. Mid-playback the parameter only
            // ever changes to the same value the bus already delivered, so this
            // never fights a live transaction.
            if SubtitleEditorPlaybackBusFollowPolicy.shouldClearOverrideForRootChange(
                isPlaying: isPlaying,
                rootActiveSubtitleID: newValue,
                busActiveSubtitleID: playbackBusOverride?.activeSubtitleID
            ) && !settleRetainedPlaybackFollowIfNeeded(
                    fallbackID: newValue
                ) {
                playbackBusOverride = nil
            }
            // The anchor moved, so a stale scrub dismissal cannot apply to it.
            if markerPreviewScrubDismissedAnchorID != nil {
                markerPreviewScrubDismissedAnchorID = nil
            }
        }
        .onChange(of: sourceName) { _, sourceName in
            proofreadingCoordinator.dismiss()
            scribbleChipsCoordinator.dismiss()
            proofreadingScanCoordinator.invalidate(sourceName: sourceName)
            playbackBusOverride = nil
            retainedPlaybackHandoffTargetID = nil
            playbackFollowLeaf.reset()
            markerPreviewScrubDismissedAnchorID = nil
        }
        .onChange(of: selectedSubtitleID) { _, targetID in
            proofreadingCoordinator.invalidate(targetSegmentID: targetID)
            scribbleChipsCoordinator.invalidate(targetSegmentID: targetID)
        }
        .onChange(of: activeEditingSubtitleEditorID) { _, targetID in
            proofreadingCoordinator.invalidate(targetSegmentID: targetID)
            scribbleChipsCoordinator.invalidate(targetSegmentID: targetID)
        }
        .onChange(of: isPlaying) { _, isPlaying in
            if !isPlaying,
               playbackBusOverride?.followSource == .playback
                    || retainedPlaybackHandoffTargetID != nil {
                if !settleRetainedPlaybackFollowIfNeeded(
                    fallbackID: activeSubtitleID
                ) {
                    playbackBusOverride = nil
                }
            }
        }
        .onChange(of: hidesTopActions) { _, hidesActions in
            guard hidesActions else { return }
            searchQuery = ""
            isSearchPresented = false
            isSearchFieldFocused = false
            isSpeakerFilterMenuPresented = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionPresentSubtitleSearch)) { _ in
            // IPHNUX1107: the iPhone dock's Search tool.
            guard !subtitles.isEmpty else { return }
            isSearchPresented = true
        }
        .onChange(of: isSearchPresented) { _, isPresented in
            if isPresented {
                isSpeakerFilterMenuPresented = false
            }
        }
        .onChange(of: speakerFilterProjectionKey) { _, _ in
            // The old document offset can be far beyond a one-row projection.
            // Publish the new projection at its first result immediately and
            // mirror that offset to the retained transcript in the same turn.
            scrollToContentOffset(0, animated: false)
        }
        .onChange(of: subtitlesRevision) { _, revision in
            proofreadingCoordinator.invalidate(sourceRevision: revision)
            scribbleChipsCoordinator.invalidate(sourceRevision: revision)
            // QWNOPN1208: marks of untouched cues survive an edit.
            proofreadingScanCoordinator.rebase(
                sourceRevision: revision,
                cues: subtitles.compactMap {
                    $0.isGap ? nil : SubtitleProofreadingScanCue(segmentID: $0.id, text: $0.text)
                }
            )
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.didReceiveMemoryWarningNotification
            )
        ) { _ in
            proofreadingScanCoordinator.cancelAndClear()
        }
        .coordinateSpace(name: SubtitleEditorPanelCoordinateSpace.name)
        .onPreferenceChange(
            SubtitleSpeakerFilterMenuButtonFramePreferenceKey.self
        ) { speakerFilterButtonFrame = $0 }
        .onPreferenceChange(
            SubtitleSpeakerFilterMenuPopoverFramePreferenceKey.self
        ) { speakerFilterPopoverFrame = $0 }
    }

    /// The active row the panel renders and follows: the bus-delivered playback
    /// value while a localized playback transaction is live, else the
    /// root-evaluated parameter.
    private var effectiveActiveSubtitleID: UUID? {
        if let playbackBusOverride {
            return playbackBusOverride.activeSubtitleID
        }
        return activeSubtitleID
    }

    /// The parent routes the play-transition row through its selected parameter.
    /// After the first leaf transaction that parameter is stale until the next
    /// legitimate root evaluation, so the bus row owns selection chrome too.
    private var effectiveSelectedSubtitleID: UUID? {
        SubtitleEditorPlaybackBusFollowPolicy.renderedSelectedSubtitleID(
            parameterSelectedSubtitleID: selectedSubtitleID,
            effectiveActiveSubtitleID: effectiveActiveSubtitleID,
            hasBusOverride: playbackBusOverride != nil
        )
    }

    /// Playback selection chrome is mode-independent. Software keyboard,
    /// hardware keyboard and ordinary playback all render the spoken row.
    private var renderedActiveSubtitleID: UUID? {
        SubtitleEditorPlaybackHighlightPolicy.showsSelectionChrome(
            isPlaying: isPlaying,
            hasActiveEditingSession: showsPlaybackSelectionChrome
        ) ? effectiveActiveSubtitleID : nil
    }

    private var renderedSelectedSubtitleID: UUID? {
        SubtitleEditorPlaybackHighlightPolicy.showsSelectionChrome(
            isPlaying: isPlaying,
            hasActiveEditingSession: showsPlaybackSelectionChrome
        ) ? effectiveSelectedSubtitleID : nil
    }

    private var effectiveScrollFollowSource: SubtitleEditorScrollFollowSource {
        playbackBusOverride?.followSource ?? scrollFollowSource
    }

    private var blocksActiveAutoScroll: Bool {
        return SubtitleEditorPlaybackBusFollowPolicy.blocksActiveAutoScroll(
            parameterSelectedSubtitleID: selectedSubtitleID,
            hasBusOverride: playbackBusOverride != nil
        )
    }

    /// Per-row inputs `scrubTranscriptRowPresentation` reads beyond the segment
    /// and the layout key's shared scope. Keep the two in sync: any new
    /// per-row read there must be added here, or the retained host would
    /// reuse a stale row packet.
    private func scrubTranscriptRowReuseToken(
        for segment: SubtitleSegment
    ) -> SubtitleEditorScrubTranscriptRowReuseToken {
        let rowHeight = viewportWindowCache.verticalRange(for: segment.id)
            .map { max(1, $0.maxY - $0.minY) } ?? -1
        return SubtitleEditorScrubTranscriptRowReuseToken(
            rowHeight: rowHeight,
            displayIndexIsOdd: !viewportWindowCache
                .displayIndex(for: segment.id).isMultiple(of: 2),
            isOverlapping: overlappingSubtitleIDs.contains(segment.id),
            isLowConfidence: lowConfidenceSubtitleIDs.contains(segment.id),
            hasUnsavedTimingChange:
                unsavedSubtitleChanges.hasTimingHighlight(for: segment.id),
            hasUnsavedTextChange:
                unsavedSubtitleChanges.hasTextChange(for: segment.id),
            hasLintFindings: subtitleLintFindings[segment.id]?.isEmpty == false,
            hasAdjacentDuplicate: subtitleLintFindings[segment.id]?.contains { $0.kind == .adjacentDuplicate } == true,
            hasTypingEffect: subtitleTypingEffect.contains(segment.id)
        )
    }

    private func scrubTranscriptRowPresentation(
        for segment: SubtitleSegment,
        layoutWidth: CGFloat
    ) -> SubtitleEditorScrubTranscriptRowPresentation {
        let displayIndex = viewportWindowCache.displayIndex(for: segment.id)
        let isOverlapping = overlappingSubtitleIDs.contains(segment.id)
        let hasUnsavedTimingChange =
            unsavedSubtitleChanges.hasTimingHighlight(for: segment.id)
        let hasUnsavedTextChange =
            unsavedSubtitleChanges.hasTextChange(for: segment.id)
        let fontSize = EditorTextScaleMetrics.editorFontSize(
            for: editorInterfaceSettings
        )
        let textLayout = rowTextLayoutCache.resolve(
            text: segment.text,
            width: layoutWidth,
            fontSize: fontSize,
            displayScale: displayScale,
            maxLines: subtitleEditorDisplayMaxLineCount,
            isGap: segment.isGap,
            settings: editorInterfaceSettings
        )
        let rowHeight: CGFloat
        if let range = viewportWindowCache.verticalRange(for: segment.id) {
            rowHeight = max(1, range.maxY - range.minY)
        } else {
            rowHeight = max(1, textLayout.rowHeight)
        }

        let hidesCentiseconds = editorInterfaceSettings.textSizeStep >= 3
        // B-3 parity: the scrub surface and the shipping row resolve their
        // time cells through the same policy call, so the edit-mode start-only
        // rule (owner 07-29 1-A) cannot apply to one surface only. Promotion
        // mounts this surface in edit mode too, so it forwards the panel's own
        // mode flag — the two surfaces always agree on the rendered cells.
        let timeDisplay = SubtitleRowTimeLabelPolicy.display(
            startSeconds: segment.start,
            endSeconds: segment.end,
            fps: timelineMarkersFPS,
            rendersTimeTags: !hidesTimeTags,
            usesEditModeRowPresentation: usesEditModeRowPresentation,
            settingsShowsStart: editorInterfaceSettings.showsSubtitleStartTime,
            settingsShowsEnd: editorInterfaceSettings.showsSubtitleEndTime,
            format: editorInterfaceSettings.subtitleTimeDisplayFormat,
            includesCentiseconds: !hidesCentiseconds
        )
        let visibleTimeCellCount = [
            timeDisplay.startText,
            timeDisplay.endText
        ].compactMap { $0 }.count
        let timeColumnWidth: CGFloat
        if visibleTimeCellCount > 0 {
            timeColumnWidth = SubtitleEditorPanelLayoutMetrics
                .tightenedTimeTagColumnWidth(
                    baseWidth: SubtitleEditorSpeakerLaneLayout
                        .timeTagColumnWidth(
                            fontSize: SubtitleEditorPanelLayoutMetrics.timeTagFontSize(
                                fontSize,
                                isPhone: UIDevice.current.userInterfaceIdiom == .phone
                            ),
                            hidesCentiseconds: hidesCentiseconds,
                            visibleCellCount: visibleTimeCellCount
                        ),
                    visibleCellCount: visibleTimeCellCount
                )
        } else {
            timeColumnWidth = 0
        }

        let warningDetails = warningDetails(
            for: segment.id,
            isOverlapping: isOverlapping,
            isLowConfidence: lowConfidenceSubtitleIDs.contains(segment.id),
            hasUnsavedTimingChange: hasUnsavedTimingChange,
            hasUnsavedTextChange: hasUnsavedTextChange
        )
        let markerFrames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: segment,
            allMarkerFrames: timelineMarkerFrames,
            fps: timelineMarkersFPS
        )
        let primaryMarker = timelineMarkers.first { markerFrames.contains($0.frame) }
        let speakerBadges: [SubtitleEditorScrubTranscriptSpeakerBadge]
        if showsSpeakerIcon, !segment.isGap {
            let assignments = segment.resolvedSpeakerLineAssignments(
                lineCount: SubtitleMultilineTextPolicy.explicitLineCount(
                    for: segment.text
                )
            )
            let visibleIndexes = SubtitleEditorSpeakerLaneLayout.visibleAssignmentIndexes(
                for: segment.text,
                assignmentCount: assignments.count
            )
            speakerBadges = assignments[visibleIndexes].map { speakerID in
                let slot = SpeakerPresentation.slotIfKnown(for: speakerID)
                // Resolve the avatar once while the retained row packet is
                // rebuilt. The draw path then consumes the cached UIImage and
                // performs no file decode during drag/playback frames.
                let avatarToken = isPremiumActive
                    ? subtitleStyleSettings.speakerAvatarToken(forSpeakerID: speakerID)
                    : nil
                let emojiToken = avatarToken.flatMap {
                    SpeakerAvatarCatalog.isEmojiToken($0) ? $0 : nil
                }
                let catalogImage = avatarToken.flatMap {
                    SpeakerAvatarCatalog.resolvedImage(for: $0)
                }
                let symbolImage = avatarToken.flatMap {
                    catalogImage == nil ? UIImage(systemName: $0) : nil
                }
                let slotIndex = SubtitleStyleSettings.slotIndex(
                    forSpeakerID: speakerID
                )
                let avatarBorderStyle = slotIndex.map {
                    subtitleStyleSettings.speakerAvatarBorderStyle(for: $0)
                } ?? .none
                return SubtitleEditorScrubTranscriptSpeakerBadge(
                    label: emojiToken ?? slot?.shortLabel ?? "--",
                    color: slot.map {
                        UIColor(
                            SpeakerPalette.color(
                                hex: editorInterfaceSettings.palette.speakerSlotChromeHex(for: $0.colorHex)
                            )
                        )
                    } ?? UIColor(editorInterfaceSettings.palette.speakerSlotUnassignedChrome),
                    isAssigned: slot != nil,
                    avatarImage: catalogImage ?? symbolImage,
                    avatarCropMode: slotIndex.map {
                        subtitleStyleSettings.speakerAvatarCropMode(for: $0)
                    } ?? .circle,
                    avatarBackgroundColor: slotIndex.flatMap {
                        let hex = subtitleStyleSettings.speakerAvatarBackgroundColorHex(for: $0)
                        return hex.isEmpty ? nil : UIColor(SpeakerPalette.color(hex: hex))
                    },
                    avatarBorderStyle: avatarBorderStyle,
                    avatarBorderColor: slotIndex.map {
                        UIColor(
                            SpeakerPalette.color(
                                hex: subtitleStyleSettings.speakerAvatarBorderColorHex(for: $0)
                            )
                        )
                    },
                    avatarSquareCornerRadius: CGFloat(
                        subtitleStyleSettings.backgroundCornerRadius
                    ),
                    avatarUsesTemplateTint: symbolImage != nil
                )
            }
        } else {
            speakerBadges = []
        }

        let selectionAppearance:
            SubtitleEditorScrubTranscriptSelectionAppearance
        if isOverlapping {
            selectionAppearance =
                SubtitleEditorScrubTranscriptSelectionAppearance(
                    fillColor: nil,
                    strokeColor: UIColor(
                        editorInterfaceSettings.palette.destructiveAccent
                    ),
                    usesLeadingAccent: false
                )
        } else if segment.isGap {
            selectionAppearance =
                SubtitleEditorScrubTranscriptSelectionAppearance(
                    fillColor: UIColor(
                        editorInterfaceSettings.palette.subtitleEditorSelectionFill
                    ),
                    strokeColor: UIColor(
                        editorInterfaceSettings.palette.subtitleEditorSelectionStroke
                    ),
                    usesLeadingAccent: false
                )
        } else {
            selectionAppearance =
                SubtitleEditorScrubTranscriptSelectionAppearance(
                    fillColor: UIColor(
                        editorInterfaceSettings.palette.subtitleEditorSelectionFill
                    ),
                    strokeColor: UIColor(
                        editorInterfaceSettings.palette.subtitleEditorSelectionStroke
                    ),
                    usesLeadingAccent: true
                )
        }

        let rowOverlayColor: UIColor? = {
            if segment.isGap {
                return UIColor(
                    editorInterfaceSettings.palette.panelBackgroundAlt
                        .opacity(0.72)
                )
            }
            if isOverlapping {
                return UIColor(
                    editorInterfaceSettings.palette.destructiveAccent
                        .opacity(0.10)
                )
            }
            guard !displayIndex.isMultiple(of: 2) else { return nil }
            return UIColor(editorInterfaceSettings.palette.rowAlternateFill)
        }()

        let textRole = SubtitleEditorRowColorPolicy.subtitleTextRole(
            isTimingOverlapping: isOverlapping,
            hasUnsavedTextChange: hasUnsavedTextChange,
            hasRecognizedVoiceInputText:
                VoiceInputPlaceholderPolicy.isRecognizedTranscript(segment),
            hasTypingEffect: subtitleTypingEffect.contains(segment.id)
        )
        let timeRole = SubtitleEditorRowColorPolicy.timeTagRole(
            isTimingOverlapping: isOverlapping,
            hasUnsavedTimingChange: hasUnsavedTimingChange,
            isGap: segment.isGap
        )
        let showsLowConfidence =
            lowConfidenceSubtitleIDs.contains(segment.id)
            && !segment.isGap
            && !isOverlapping
            && !hasUnsavedTextChange
        var presentation = SubtitleEditorScrubTranscriptRowPresentation(
            id: segment.id,
            rowHeight: rowHeight,
            drawsSelectionChrome: SubtitleEditorScrubTranscriptFollowPolicy
                .drawsSelectionChrome(isGap: segment.isGap),
            panelBackgroundColor: UIColor(
                editorInterfaceSettings.palette.panelBackground
            ),
            rowOverlayColor: rowOverlayColor,
            selectionAppearance: selectionAppearance,
            unselectedOverlapStrokeColor: isOverlapping
                ? UIColor(
                    editorInterfaceSettings.palette.destructiveAccent
                ).withAlphaComponent(0.5)
                : nil,
            startTimeText: timeDisplay.startText,
            endTimeText: timeDisplay.endText,
            showsTimeDivider: timeDisplay.showsDivider,
            timeColumnWidth: timeColumnWidth,
            timeTextColor: timeRole == .base
                ? UIColor(editorInterfaceSettings.palette.secondaryText)
                : scrubTranscriptUIColor(for: timeRole, segment: segment),
            timeBorderColor: UIColor(
                editorInterfaceSettings.palette.border.opacity(0.5)
            ),
            timeDividerColor: UIColor(
                editorInterfaceSettings.palette.mutedText.opacity(0.5)
            ),
            textLines: textLayout.displayLines,
            textColor: showsLowConfidence
                ? (
                    editorInterfaceSettings.whiteModeEnabled
                        ? UIColor(red: 0.42, green: 0.45, blue: 0.50, alpha: 1)
                        : UIColor.white.withAlphaComponent(0.45)
                )
                : scrubTranscriptUIColor(for: textRole, segment: segment),
            fontSize: fontSize,
            lineHeight: SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(
                fontSize: fontSize
            ),
            showsLowConfidenceUnderline: showsLowConfidence,
            speakerBadges: speakerBadges,
            speakerLaneWidth: showsSpeakerIcon
                ? SubtitleEditorSpeakerLaneLayout.speakerIconLaneWidth(
                    fontSize: fontSize
                )
                : 0,
            warningColor: segment.isGap || warningDetails.isEmpty
                ? nil
                : UIColor(
                    SubtitleEditorRowWarningPresentation.severity(
                        isTimingOverlapping: isOverlapping,
                        details: warningDetails
                    ) == .critical
                        ? editorInterfaceSettings.palette.destructiveAccent
                        : editorInterfaceSettings.palette.clipEmphasisAccent
                ),
            markerColor: markerFrames.isEmpty
                ? nil
                : UIColor(
                    editorInterfaceSettings.palette.markerFlagAccent(
                        for: primaryMarker?.contentKind ?? .unannotated
                    )
                ),
            markerBadgeText: SubtitleRowMarkerPresentationPolicy.badgeCount(
                forMarkerFrames: markerFrames
            ).map(String.init),
            deleteFillColor: UIColor(
                editorInterfaceSettings.palette.popupBackground.opacity(0.92)
            ),
            deleteBorderColor: UIColor(
                editorInterfaceSettings.palette.border
            ),
            deleteSymbolColor: UIColor(
                editorInterfaceSettings.palette.secondaryText
            ),
            gapPrimaryActionText: segment.isGap ? "+" : nil,
            gapSecondaryActionText: nil,
            gapActionTextColor: UIColor(
                editorInterfaceSettings.palette.subtitleEditorSilenceAddActive
            ),
            // Owner 2026-08-05: one enablement truth for both editor surfaces.
            gapActionIsEnabled: SubtitleEditorSilenceAddEnablementPolicy.state(
                isGap: segment.isGap,
                allowsContentEditing: allowsEditing,
                paintedGlyphIsOwnedByRetainedSurface: Self.usesPromotedScrubSurface
            ).isEnabled,
            gapActionDisabledColor: UIColor(
                editorInterfaceSettings.palette.subtitleEditorSilenceAddInactive
            )
        )
        let palette = editorInterfaceSettings.palette
        if timeRole == .base {
            presentation.selectedTimeTextColor = UIColor(palette.selectedTimeText)
        }
        presentation.unassignedSpeakerInk = UIColor(palette.secondaryText)
        presentation.isGap = segment.isGap
        presentation.isSoleSilenceRow = SoleSilenceRowAddPolicy.isSoleSilenceRow(
            isGap: segment.isGap,
            rowCount: subtitles.count
        )
        presentation.allowsDeleteControl = allowsEditing
        if segment.isGap || isOverlapping {
            // Parity-independent fill: both parities keep the same color.
            presentation.parityRowOverlayColors = (even: rowOverlayColor, odd: rowOverlayColor)
        } else {
            // Same rule as `rowOverlayColor` above, for both parities.
            presentation.parityRowOverlayColors = (
                even: nil,
                odd: rowOverlayColor
                    ?? UIColor(editorInterfaceSettings.palette.rowAlternateFill)
            )
        }
        return presentation
    }

    private func scrubTranscriptUIColor(
        for role: SubtitleEditorRowTextRole,
        segment: SubtitleSegment
    ) -> UIColor {
        switch role {
        case .base:
            return UIColor(
                segment.isGap
                    ? editorInterfaceSettings.palette.mutedText
                    : editorInterfaceSettings.palette.rowBaseText
            )
        case .silenceTimeTag:
            return UIColor(editorInterfaceSettings.palette.secondaryText)
        case .overlap:
            return UIColor(
                editorInterfaceSettings.palette.destructiveAccent
            ).withAlphaComponent(0.96)
        case .unsavedTiming:
            return UIColor(editorInterfaceSettings.palette.accentWarning)
        case .unsavedText:
            return UIColor(editorInterfaceSettings.palette.accentWarning)
        case .recognizedVoiceInputText:
            return UIColor(
                editorInterfaceSettings.palette
                    .recognizedVoiceInputTextAccent
            )
        case .typingEffect:
            return UIColor(editorInterfaceSettings.palette.typingEffectTextAccent)
        }
    }

    @ViewBuilder
    private func rowView(
        for segment: SubtitleSegment,
        forcedSelection: Bool? = nil
    ) -> some View {
        let allowsSpeakerBadgeInteraction =
            SubtitleEditorSpeakerBadgeInteractionPolicy.isAvailable(
                showsSpeakerIcon: showsSpeakerIcon,
                isGap: segment.isGap
            )
        // Owner (build 38): the time tag opens a numeric popup, so a read-only
        // overview zoom must keep the row hit-testable and visible to
        // accessibility for it — otherwise the panel's own read-only lid
        // covers the button the row just re-enabled.
        let allowsTimeTagInteraction =
            SubtitleEditorTimeTagInteractionPolicy.isAvailable(
                showsTimeTags: !hidesTimeTags,
                isGap: segment.isGap
            )
        let exposesPromotedSilenceAddAction =
            segment.isGap && Self.usesPromotedScrubSurface
        let isActive = forcedSelection
            ?? (
                segment.id == renderedActiveSubtitleID
                    || segment.id == renderedSelectedSubtitleID
            )
        let isSelected = forcedSelection ?? (segment.id == renderedSelectedSubtitleID)
        let isOverlapping = overlappingSubtitleIDs.contains(segment.id)
        let displayIndex = viewportWindowCache.displayIndex(for: segment.id)
        let markerFramesInSegment = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: segment,
            allMarkerFrames: timelineMarkerFrames,
            fps: timelineMarkersFPS
        )
        let markerForSegment = timelineMarkers.first {
            markerFramesInSegment.contains($0.frame)
        }
        ZStack {
            SubtitleEditorRowView(
                segment: segment,
                subtitlesRevision: subtitlesRevision,
                accentTheme: editorInterfaceSettings.accentTheme,
                paletteIdentity: editorInterfaceSettings.paletteIdentity,
                displayIndex: displayIndex,
                textLayoutCache: rowTextLayoutCache,
                textLayoutWidth: SubtitleEditorPanelLayoutMetrics.rowTextLayoutWidth(
                    scrollViewportWidth: scrollViewportWidth,
                    renderedTimeTagColumnWidth: renderedTimeTagColumnWidth
                ),
                textLayoutDisplayScale: displayScale,
                isActive: isActive,
                isSelected: isSelected,
                isTimingOverlapping: isOverlapping,
                warningDetails: warningDetails(
                    for: segment.id,
                    isOverlapping: isOverlapping,
                    isLowConfidence: lowConfidenceSubtitleIDs.contains(segment.id),
                    hasUnsavedTimingChange:
                        unsavedSubtitleChanges.hasTimingHighlight(for: segment.id),
                    hasUnsavedTextChange:
                        unsavedSubtitleChanges.hasTextChange(for: segment.id)
                ),
                isLowConfidence: lowConfidenceSubtitleIDs.contains(segment.id),
                hasUnsavedTimingChange: unsavedSubtitleChanges.hasTimingHighlight(for: segment.id),
                hasUnsavedTextChange: unsavedSubtitleChanges.hasTextChange(for: segment.id),
                subtitleStyleSettings: subtitleStyleSettings,
                isPremiumActive: isPremiumActive,
                showsSpeakerIcon: showsSpeakerIcon,
                allowsContentEditing: allowsEditing,
                showsTimeTags: !hidesTimeTags,
                usesEditModeRowPresentation: usesEditModeRowPresentation,
                isSoleSilenceRow: SoleSilenceRowAddPolicy.isSoleSilenceRow(
                    isGap: segment.isGap,
                    rowCount: subtitles.count
                ),
                showsHighlightFullTextOverlay:
                    segment.id == highlightFullTextOverlaySubtitleID,
                onSelectRow: onSelectSubtitle,
                onEditText: onEditText,
                onRequestTimeTagEdit: onRequestTimeTagEdit,
                onDeleteRow: onDeleteRow,
                onDeleteSilenceSegment: onDeleteSilenceSegment,
                onSplitSilenceSegment: onSplitSilenceSegment,
                onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                activeEditingSubtitleEditorID: activeEditingSubtitleEditorID,
                forceTextFocus: segment.id == focusedSubtitleEditorID,
                suppressTextFocus: suppressRowTextFocus,
                keyboardNavigationController: keyboardNavigationController,
                onDismissEditingTouch: onDismissEditingTouch,
                onBeginTextEditing: onBeginTextEditing,
                onTextFocusChanged: onTextFocusChanged,
                onKeyboardEscapePressed: onKeyboardEscapePressed,
                onKeyboardReturnCommit: onKeyboardReturnCommit,
                onContextAction: onSegmentContextAction,
                proofreadingFindings: proofreadingScanCoordinator.findings(
                    for: segment.id,
                    sourceRevision: subtitlesRevision,
                    sourceText: segment.text
                ),
                onRequestProofreading: { request in
                    scribbleChipsCoordinator.dismiss()
                    proofreadingCoordinator.begin(request)
                },
                onRequestScribbleCandidateChips: { request in
                    proofreadingCoordinator.dismiss()
                    scribbleChipsCoordinator.schedule(request)
                },
                onProofreadingSourceTextChanged: { segmentID, sourceText in
                    proofreadingCoordinator.invalidate(
                        segmentID: segmentID,
                        sourceText: sourceText
                    )
                    scribbleChipsCoordinator.invalidate(
                        segmentID: segmentID,
                        sourceText: sourceText
                    )
                    proofreadingScanCoordinator.invalidate(
                        segmentID: segmentID,
                        sourceText: sourceText
                    )
                },
                onShowWarnings: onShowSubtitleWarnings,
                markerFramesInSegment: markerFramesInSegment,
                markerForSegment: markerForSegment,
                onMarkerFlagTap: onMarkerFlagTap,
                onMarkerFlagDelete: onDeleteMarkersInSegment,
                fps: timelineMarkersFPS
            )
            .equatable()
            .allowsHitTesting(allowsEditing || allowsSpeakerBadgeInteraction || allowsTimeTagInteraction)
            .accessibilityHidden(
                !allowsEditing
                    && !allowsSpeakerBadgeInteraction
                    && !allowsTimeTagInteraction
                    && !exposesPromotedSilenceAddAction
            )

            if !allowsEditing && !allowsSpeakerBadgeInteraction && !allowsTimeTagInteraction {
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onSelectSubtitle(segment.id)
                    }
                    // CMP015C-D A11Y-03: the read-only overview keeps one
                    // readable, selectable element per row (number, time,
                    // text, state) instead of an anonymous "Select subtitle
                    // row" rectangle.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        readOnlyRowAccessibilityLabel(
                            for: segment,
                            displayIndex: displayIndex
                        )
                    )
                    .accessibilityValue(
                        SubtitleEditorRowAccessibility.rowValue(
                            appUILocalization,
                            state: SubtitleEditorRowAccessibility.RowState(
                                isActive: isActive,
                                isOverlapping: isOverlapping,
                                isLowConfidence: lowConfidenceSubtitleIDs.contains(segment.id),
                                hasUnsavedChange:
                                    unsavedSubtitleChanges.hasTimingHighlight(for: segment.id)
                                    || unsavedSubtitleChanges.hasTextChange(for: segment.id)
                            )
                        ) ?? ""
                    )
                    .accessibilityHint(
                        appUILocalization.subtitleEditorA11yText(.rowHint)
                    )
                    .accessibilityAddTraits(
                        isSelected ? [.isButton, .isSelected] : [.isButton]
                    )
                    .accessibilityAction {
                        onSelectSubtitle(segment.id)
                    }
                    .accessibilityIdentifier("row.subtitle_segment.\(displayIndex)")
            }
        }
        // Owner (07-29) 1-B: rows are siblings in a VStack, so a later row
        // would paint over an overlay that grew downward. Lift only the row
        // that currently owns the overlay.
        .zIndex(segment.id == highlightFullTextOverlaySubtitleID ? 1 : 0)
        .id(segment.id)
    }

    private func readOnlyRowAccessibilityLabel(
        for segment: SubtitleSegment,
        displayIndex: Int
    ) -> String {
        let format = editorInterfaceSettings.subtitleTimeDisplayFormat
        return SubtitleEditorRowAccessibility.rowLabel(
            appUILocalization,
            displayIndex: displayIndex,
            startText: SubtitleEditorRowAccessibility.timeText(
                seconds: segment.start,
                fps: timelineMarkersFPS,
                format: format
            ),
            endText: SubtitleEditorRowAccessibility.timeText(
                seconds: segment.end,
                fps: timelineMarkersFPS,
                format: format
            ),
            text: segment.text,
            isGap: segment.isGap
        )
    }

    /// Owner (07-29) 1-E: the highlighted subtitle's markers, capped by
    /// `SubtitleEditorMarkerPreviewPopupPolicy`. Recomputed only when the
    /// highlighted subtitle or the marker list changes.
    private func markerPreviewPopupMarkers(for activeID: UUID?) -> [TimelineMarker] {
        guard !usesEditModeRowPresentation,
              !timelineMarkers.isEmpty,
              let activeID,
              let segment = subtitles.first(where: { $0.id == activeID }) else {
            return []
        }
        let framesInSegment = Set(
            SubtitleRowMarkerPresentationPolicy.markerFrames(
                inSegment: segment,
                allMarkerFrames: timelineMarkers.map(\.frame),
                fps: timelineMarkersFPS
            )
        )
        guard !framesInSegment.isEmpty else { return [] }
        let matching = timelineMarkers.filter { framesInSegment.contains($0.frame) }
        return Array(
            matching.prefix(
                SubtitleEditorMarkerPreviewPopupPolicy.stackedMarkerCount(matching.count)
            )
        )
    }

    private func markerPreviewPopupWarningDetails(for activeID: UUID?) -> [SubtitleWarningDetail] {
        guard let activeID,
              let segment = subtitles.first(where: { $0.id == activeID }) else {
            return []
        }
        return warningDetails(
            for: segment.id,
            isOverlapping: overlappingSubtitleIDs.contains(segment.id),
            isLowConfidence: lowConfidenceSubtitleIDs.contains(segment.id),
            hasUnsavedTimingChange:
                unsavedSubtitleChanges.hasTimingHighlight(for: segment.id),
            hasUnsavedTextChange:
                unsavedSubtitleChanges.hasTextChange(for: segment.id)
        )
    }

    /// Vertical anchor for the 1-E popup.
    ///
    /// Playback centers the highlighted row on the retained transcript while
    /// the shipping list stays frozen. Other states continue to use the
    /// shipping list geometry so pause, manual scroll and edit mode preserve
    /// their existing anchor.
    private func markerPreviewPopupTopOffset(for activeID: UUID?) -> CGFloat? {
        guard let activeID,
              let range = viewportWindowCache.verticalRange(for: activeID) else {
            return nil
        }
        let railHeight = hidesTopActions
            ? 0
            : SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
                topMenuRailLift: topMenuRailLift
            )
        let rowHeight = max(0, range.maxY - range.minY)
        let projectedTopOffset = SubtitleEditorMarkerPreviewPopupPolicy.topOffset(
            rowMinY: range.minY,
            rowHeight: rowHeight,
            shippingScrollOffsetY: scrollOffsetY,
            viewportHeight: scrollViewportHeight,
            railHeight: railHeight,
            usesRetainedPlaybackAnchor: usesRetainedPlaybackFollow
                && playbackBusOverride?.followSource == .playback
        )
        return SubtitleEditorMarkerPreviewPopupPolicy.visibleTopOffset(
            projectedTopOffset: projectedTopOffset,
            rowHeight: rowHeight,
            viewportHeight: scrollViewportHeight,
            railHeight: railHeight
        )
    }

    /// Owner (07-29) 1: `true` once a timeline drag scrubbed the playhead out
    /// of the subtitle the popup is pinned to, until the anchor changes or a
    /// release lands back inside it.
    private func markerPreviewIsDismissedByScrub(for activeID: UUID?) -> Bool {
        guard let dismissedID = markerPreviewScrubDismissedAnchorID else { return false }
        return dismissedID == activeID
    }

    /// Records the dismissal for the live drag. Written at most twice per drag:
    /// the first frame that leaves the anchored subtitle, and the release frame
    /// that lands back inside it. Every other input frame exits on an `O(1)`
    /// guard, so the 240Hz drag path keeps its budget.
    private func updateMarkerPreviewScrubDismissal(
        for transaction: PlaybackActiveSubtitleVisualTransaction
    ) {
        guard !usesEditModeRowPresentation else { return }
        let anchorID = effectiveActiveSubtitleID
        if transaction.isFinal {
            if markerPreviewScrubDismissedAnchorID != nil,
               SubtitleEditorMarkerPreviewPopupPolicy.rearmsOnScrubEnd(
                   anchoredSubtitleID: anchorID,
                   finalScrubSubtitleID: transaction.activeSubtitleID
               ) {
                markerPreviewScrubDismissedAnchorID = nil
            }
            return
        }
        guard markerPreviewScrubDismissedAnchorID == nil,
              SubtitleEditorMarkerPreviewPopupPolicy.dismissesDuringScrub(
                  anchoredSubtitleID: anchorID,
                  scrubActiveSubtitleID: transaction.activeSubtitleID
              ) else {
            return
        }
        markerPreviewScrubDismissedAnchorID = anchorID
    }

    @ViewBuilder
    private func proofreadingOverlay(panelProxy: GeometryProxy) -> some View {
        if let session = proofreadingCoordinator.session {
            let panelFrame = panelProxy.frame(in: .global)
            let anchor = session.anchorScreenRect.offsetBy(
                dx: -panelFrame.minX,
                dy: -panelFrame.minY
            )
            let placement = SubtitleProofreadingPopupPlacement.resolve(
                panelFrame: panelFrame,
                anchorScreenRect: session.anchorScreenRect,
                protectedTextScreenRect: session.protectedTextScreenRect,
                placesAboveOnCompactWidth: horizontalSizeClass == .compact
            )
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { proofreadingCoordinator.dismiss() }
                    // CMP015C-D A11Y-13: a decorative scrim, not a control.
                    // The popup's own close button and escape action dismiss.
                    .accessibilityHidden(true)

                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
                .fill(editorInterfaceSettings.palette.accentPrimary.opacity(0.28))
                .frame(width: max(1, anchor.width), height: max(1, anchor.height))
                .offset(x: anchor.minX, y: anchor.minY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                SubtitleProofreadingPopupView(
                    session: session,
                    width: placement.width,
                    maximumHeight: placement.maximumHeight,
                    fillsMaximumHeight: horizontalSizeClass == .compact,
                    onSelectWord: applyProofreadingWord,
                    onSelectSentence: applyProofreadingSentence,
                    onIgnoreLineProposal: {
                        proofreadingScanCoordinator.ignoreLineProposal(
                            segmentID: session.segmentID
                        )
                        proofreadingCoordinator.dismiss()
                    },
                    onDismiss: { proofreadingCoordinator.dismiss() }
                )
                .offset(x: placement.x, y: placement.y)
            }
        }
    }

    private func applyProofreadingWord(_ candidate: String) {
        guard let session = proofreadingCoordinator.session,
              session.sourceRevision == subtitlesRevision,
              subtitles.contains(where: {
                $0.id == session.segmentID
                    && ($0.text == session.sourceText
                        || activeEditingSubtitleEditorID == session.segmentID)
              }),
              let replacement = proofreadingCoordinator.wordReplacement(candidate) else {
            proofreadingCoordinator.dismiss()
            return
        }
        SubtitleProofreadingPendingCommitCancellation.post(segmentID: replacement.0)
        onEditText(replacement.0, replacement.1)
        proofreadingCoordinator.dismiss()
    }

    private func applyProofreadingSentence(_ candidate: String) {
        guard let session = proofreadingCoordinator.session,
              session.sourceRevision == subtitlesRevision,
              subtitles.contains(where: {
                $0.id == session.segmentID
                    && ($0.text == session.sourceText
                        || activeEditingSubtitleEditorID == session.segmentID)
              }),
              let replacement = proofreadingCoordinator.sentenceReplacement(candidate) else {
            proofreadingCoordinator.dismiss()
            return
        }
        SubtitleProofreadingPendingCommitCancellation.post(segmentID: replacement.0)
        onEditText(replacement.0, replacement.1)
        proofreadingCoordinator.dismiss()
    }

    @ViewBuilder
    private func scribbleChipsOverlay(panelProxy: GeometryProxy) -> some View {
        if let session = scribbleChipsCoordinator.session {
            let panelFrame = panelProxy.frame(in: .global)
            let placement = ScribbleCandidateChipsPlacement.resolve(
                panelFrame: panelFrame,
                anchorScreenRect: session.anchorScreenRect,
                protectedTextScreenRect: session.protectedTextScreenRect
            )
            ScribbleCandidateChipsBarView(
                session: session,
                maxWidth: placement.maxWidth,
                onSelectChip: applyScribbleCandidateChip,
                onDismiss: { scribbleChipsCoordinator.dismiss() }
            )
            .offset(x: placement.x, y: placement.y)
        }
    }

    private func applyScribbleCandidateChip(_ chip: String) {
        guard let session = scribbleChipsCoordinator.session,
              let segment = subtitles.first(where: { $0.id == session.segmentID }) else {
            scribbleChipsCoordinator.dismiss()
            return
        }
        let liveText = activeEditingSubtitleEditorID == session.segmentID
            ? session.sourceText
            : segment.text
        guard let replacement = scribbleChipsCoordinator.wordReplacement(
            chip,
            currentRevision: subtitlesRevision,
            currentText: liveText
        ) else {
            scribbleChipsCoordinator.dismiss()
            return
        }
        SubtitleProofreadingPendingCommitCancellation.post(segmentID: replacement.segmentID)
        onEditText(replacement.segmentID, replacement.replacedText)
        scribbleChipsCoordinator.dismiss()
    }

    @ViewBuilder
    private func markerPreviewPopupStack(panelWidth: CGFloat, activeID: UUID?) -> some View {
        let markers = markerPreviewPopupMarkers(for: activeID)
        let warningDetails = markerPreviewPopupWarningDetails(for: activeID)
        let staysInsidePanel = horizontalSizeClass == .compact
        if SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
            usesEditModeRowPresentation: usesEditModeRowPresentation,
            hasHighlightedSubtitle: activeID != nil,
            markerCount: markers.count,
            warningCount: warningDetails.count,
            isDismissedByScrub: markerPreviewIsDismissedByScrub(for: activeID)
        ), let topOffset = markerPreviewPopupTopOffset(for: activeID) {
            let marker = markers.first
            let railHeight = hidesTopActions
                ? 0
                : SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
                    topMenuRailLift: topMenuRailLift
                )
            SubtitleEditorMarkerPreviewPopupView(
                marker: marker,
                warningDetails: warningDetails,
                isCriticalWarning: SubtitleEditorRowWarningPresentation.severity(
                    isTimingOverlapping: activeID.map { overlappingSubtitleIDs.contains($0) } ?? false,
                    details: warningDetails
                ) == .critical,
                maximumContentHeight: max(
                    0,
                    scrollViewportHeight
                        + max(0, railHeight)
                        - topOffset
                        - SubtitleEditorMarkerPreviewPopupPolicy.outerMargin
                ),
                onTap: {
                    if let marker {
                        onMarkerFlagTap(marker.frame)
                    }
                }
            )
            .frame(
                width: SubtitleEditorMarkerPreviewPopupPolicy.horizontalContainerWidth(
                    panelWidth: panelWidth,
                    staysInsidePanel: staysInsidePanel
                ),
                alignment: .trailing
            )
            // The leading edge stays one point outside the measured panel
            // trailing edge. Wrapped text can grow toward the free side
            // without covering the source subtitle row.
            .offset(
                x: SubtitleEditorMarkerPreviewPopupPolicy.horizontalOffset(
                    panelWidth: panelWidth,
                    staysInsidePanel: staysInsidePanel
                ),
                y: max(0, topOffset)
            )
            .allowsHitTesting(true)
            .zIndex(58)
        }
    }

    /// Owner (07-29) 1-B: the playhead subtitle in edit mode, excluding the
    /// row that currently owns the caret. Derived from the playhead-tracking
    /// `effectiveActiveSubtitleID` (not the chrome-gated rendered id) so the
    /// overlay follows the highlight during playback and drag as the owner
    /// specified, and it changes only when the highlight changes — no
    /// per-frame rebuild.
    private var highlightFullTextOverlaySubtitleID: UUID? {
        guard usesEditModeRowPresentation else { return nil }
        guard let activeID = effectiveActiveSubtitleID else { return nil }
        guard activeID != activeEditingSubtitleEditorID else { return nil }
        return activeID
    }

    /// Owner (07-29): the retained scrub transcript is the always-on surface.
    /// Resolved once per process; `AISS_EDITOR_SCRUB_SURFACE_ALWAYS=0`
    /// restores the legacy transient (normal-mode-only) surface.
    static let usesPromotedScrubSurface =
        SubtitleEditorScrubSurfacePromotionPolicy.isPromotedInProcess

    private var supportsRetainedPlaybackFollow: Bool {
        SubtitleEditorScrubSurfacePromotionPolicy
            .consumesPlaybackTransactions(
                isPromoted: Self.usesPromotedScrubSurface,
                usesEditModeRowPresentation: usesEditModeRowPresentation
            )
    }

    private var usesRetainedPlaybackFollow: Bool {
        supportsRetainedPlaybackFollow
            && (isPlaying || retainedPlaybackHandoffTargetID != nil)
    }

    /// Retained playback follow is live: later boundaries go to the leaf only.
    private var usesLeafPlaybackFollow: Bool {
        usesRetainedPlaybackFollow && playbackBusOverride?.followSource == .playback
    }

    /// Edit mode exposes the live shipping row through the promoted surface:
    /// the caret, the 1-B in-place overlay and keyboard text editing all
    /// render there. The editing row wins over the playhead highlight.
    private var scrubSurfaceExposedRowID: UUID? {
        guard SubtitleEditorScrubSurfacePromotionPolicy.exposesLiveFocusRow(
            isPromoted: Self.usesPromotedScrubSurface,
            usesEditModeRowPresentation: usesEditModeRowPresentation
        ) else { return nil }
        return activeEditingSubtitleEditorID ?? effectiveActiveSubtitleID
    }

    private var scrubTranscriptPromotionState:
        SubtitleEditorScrubTranscriptPromotionState {
        let exposedRowID = scrubSurfaceExposedRowID
        return SubtitleEditorScrubTranscriptPromotionState(
            isPromoted: Self.usesPromotedScrubSurface,
            usesEditModeRowPresentation: usesEditModeRowPresentation,
            isPlaybackFollowActive: usesRetainedPlaybackFollow,
            mirroredActiveSubtitleID: renderedActiveSubtitleID
                ?? renderedSelectedSubtitleID,
            exposedRowID: exposedRowID,
            exposedRowExtensionHeight: exposedRowID.map(
                scrubSurfaceExposedRowExtensionHeight(for:)
            ) ?? 0
        )
    }

    /// Normal playback keeps the shipping SwiftUI list inert at every subtitle
    /// boundary. When playback ends, commit exactly one center position before
    /// clearing the bus override; the retained host then mirrors this offset
    /// and returns scroll authority without a visible anchor change.
    @discardableResult
    private func settleRetainedPlaybackFollowIfNeeded(
        fallbackID: UUID?
    ) -> Bool {
        guard supportsRetainedPlaybackFollow,
              retainedPlaybackHandoffTargetID != nil
                || playbackBusOverride?.followSource == .playback else {
            return false
        }
        if let targetID = playbackFollowLeaf.handoffTargetID
            ?? retainedPlaybackHandoffTargetID
            ?? playbackBusOverride?.activeSubtitleID
            ?? fallbackID {
            scrollTo(
                id: targetID,
                animated: false,
                source: .playback,
                behaviorOverride: .center
            )
        }
        retainedPlaybackHandoffTargetID = nil
        playbackFollowLeaf.reset()
        self.playbackBusOverride = nil
        return true
    }

    /// 1-B: the exposed window must include the in-place overlay's downward
    /// growth past the windowed row band, or the promoted surface would clip
    /// the overlay's tail on long subtitles.
    private func scrubSurfaceExposedRowExtensionHeight(
        for exposedRowID: UUID
    ) -> CGFloat {
        guard exposedRowID == highlightFullTextOverlaySubtitleID,
              let segment = subtitles.first(where: { $0.id == exposedRowID }),
              !segment.isGap else {
            return 0
        }
        let fontSize = EditorTextScaleMetrics.editorFontSize(
            for: editorInterfaceSettings
        )
        let windowedRowHeight: CGFloat
        if let range = viewportWindowCache.verticalRange(for: exposedRowID) {
            windowedRowHeight = max(1, range.maxY - range.minY)
        } else {
            windowedRowHeight =
                SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
        }
        return SubtitleEditorScrubSurfacePromotionPolicy.exposedRowExtensionHeight(
            fullTextLineCount: SubtitleLineDisplayPolicy.displayLines(
                for: segment.text,
                maxLines: Int.max
            ).count,
            windowedRowHeight: windowedRowHeight,
            lineHeight: SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(
                fontSize: fontSize
            ),
            lineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing,
            overlayVerticalPadding: 2
        )
    }

    @ViewBuilder
    private var subtitleEditorTopActions: some View {
        HStack(spacing: EditorTopChromePresentation.roundControlFrameSpacing) {
            speakerFilterMenu
            searchToggleButton
                .padding(
                    .leading,
                    EditorTopChromePresentation.roundControlVisualInset
                )
            closeSubtitlesButton
        }
        // Every control shares the exact center line of the unified black rail.
        // Visible chrome uses the speaker-filter pill as its height reference;
        // larger invisible hit targets remain centered around the same line.
        .padding(
            .trailing,
            EditorTopChromePresentation.roundControlTrailingInset
        )
        .frame(
            height: EditorTopChromePresentation.topMenuBarHeight,
            alignment: .center
        )
        .offset(
            y: EditorTopChromePresentation.menuRailVerticalOffset(
                topReservedHeight: topMenuRailLift
            )
        )
        .zIndex(60)
    }

    private var displayedSubtitleCount: Int {
        SubtitleEditorSpeakerFilterPolicy.filtered(
            subtitles: subtitles,
            speakerID: selectedSpeakerFilterID,
            query: searchQuery
        ).count
    }

    /// A11YT019: finger regions of the three rail controls, computed once per
    /// body from the shared rail metrics so the two round controls and the
    /// pill never claim the same point.
    private var railHitRegions:
        [SubtitleEditorTouchTargetPolicy.RailControl: SubtitleEditorTouchTargetPolicy.HitRegion] {
        SubtitleEditorTouchTargetPolicy.railHitRegions()
    }

    private var speakerFilterMenuInteractionFrame: CGRect? {
        guard let buttonFrame = speakerFilterButtonFrame else { return nil }
        guard let popoverFrame = speakerFilterPopoverFrame else {
            return buttonFrame
        }
        return buttonFrame.union(popoverFrame)
    }

    private var speakerFilterMenu: some View {
        Button(action: {
            isSpeakerFilterMenuPresented.toggle()
        }) {
            HStack(spacing: 2) {
                Text(speakerFilterMenuLabelText)
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .frame(
                height: EditorTopChromePresentation.controlVisualHeight,
                alignment: .center
            )
            .fixedSize(horizontal: true, vertical: false)
            .contentShape(Rectangle())
            // A11YT019: the 22pt pill keeps its chrome; the finger region
            // grows vertically to the rail band only (never into the list).
            .subtitleEditorExpandedHitTarget(railHitRegions[.speakerFilter] ?? .unexpanded)
            .background(
                editorInterfaceSettings.palette.chromeChipSurface(darkBlackWash: 0.50),
                in: RoundedRectangle(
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
                        editorInterfaceSettings.palette.chromeControlBorder(darkBorderWash: 1),
                        lineWidth: 1
                    )
            )
            .background {
                speakerFilterButtonFrameReporter
            }
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topLeading) {
            if isSpeakerFilterMenuPresented {
                speakerFilterPopover
                    .offset(y: 23)
                    .padding(.top, TaptionDesignMetrics.hairlineSpacing)
                    .zIndex(100_000)
            }
        }
        .animation(.easeOut(duration: 0.12), value: isSpeakerFilterMenuPresented)
        .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleSpeakerFilterTitle))
        .accessibilityValue(speakerFilterMenuLabelText)
        .accessibilityHint(appUILocalization.subtitleEditorA11yText(.filterHint))
        .accessibilityIdentifier("menu.subtitle_editor.speaker_filter")
    }

    private var speakerFilterMenuLabelText: String {
        let selection = selectedSpeakerFilterID.flatMap { selectedID in
            SpeakerPresentation.slots.first(where: { $0.id == selectedID })?.shortLabel
        } ?? appUILocalization.text(AppUIStrings.subtitleSpeakerFilterAllTitle)
        return appUILocalization.text(
            AppUIStrings.subtitleSpeakerFilterSelectionCount,
            replacements: [
                "{selection}": selection,
                "{count}": displayedSubtitleCount.formatted()
            ]
        )
    }

    private var speakerFilterPopover: some View {
        VStack(spacing: 0) {
            speakerFilterOptionButton(
                title: appUILocalization.text(AppUIStrings.subtitleSpeakerFilterAllTitle),
                count: SubtitleEditorSpeakerFilterPolicy.count(
                    subtitles: subtitles,
                    speakerID: nil
                ),
                isSelected: selectedSpeakerFilterID == nil
            ) {
                selectedSpeakerFilterID = nil
                isSpeakerFilterMenuPresented = false
            }
            ForEach(SpeakerPresentation.slots) { slot in
                speakerFilterOptionButton(
                    title: slot.shortLabel,
                    count: SubtitleEditorSpeakerFilterPolicy.count(
                        subtitles: subtitles,
                        speakerID: slot.id
                    ),
                    isSelected: selectedSpeakerFilterID == slot.id
                ) {
                    selectedSpeakerFilterID = slot.id
                    isSpeakerFilterMenuPresented = false
                }
            }
        }
        .frame(width: 156)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        // CMP015C-D A11Y-11: the open filter is a modal group that the
        // VoiceOver escape gesture (and a Switch Control dismiss) can close.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            isSpeakerFilterMenuPresented = false
        }
        .background {
            speakerFilterPopoverFrameReporter
        }
        .padding(.horizontal, TaptionDesignMetrics.microSpacing)
        .padding(.top, TaptionDesignMetrics.hairlineSpacing)
        .zIndex(100_001)
    }

    private func speakerFilterOptionButton(
        title: String,
        count: Int,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Group {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                            .foregroundStyle(.yellow)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 12)
                Text(title)
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .minimumScaleFactor(0.85)
                    .lineLimit(1)
                Text(count.formatted())
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
            .frame(maxWidth: .infinity)
            .padding(.horizontal, TaptionDesignMetrics.snugSpacing)
            .padding(.vertical, TaptionDesignMetrics.compactSpacing)
        }
        .buttonStyle(.plain)
        // The visible row holds the title and the count as two texts, so the
        // default label spoke the count and the value repeated it. Name the
        // option once, give the count as the value, and mark the current one
        // by trait instead of by the checkmark glyph alone.
        .accessibilityLabel(title)
        .accessibilityValue(
            appUILocalization.subtitleEditorA11yText(
                .filterOptionValue,
                ["count": count.formatted()]
            )
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(
            isSelected
                ? "button.subtitle_editor.speaker_filter.current"
                : "button.subtitle_editor.speaker_filter.option"
        )
    }

    private var speakerFilterButtonFrameReporter: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: SubtitleSpeakerFilterMenuButtonFramePreferenceKey.self,
                value: proxy.frame(in: .named(SubtitleEditorPanelCoordinateSpace.name))
            )
        }
    }

    private var speakerFilterPopoverFrameReporter: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: SubtitleSpeakerFilterMenuPopoverFramePreferenceKey.self,
                value: proxy.frame(in: .named(SubtitleEditorPanelCoordinateSpace.name))
            )
        }
    }

    private func speakerFilterOutsideDismissOverlay(
        excludedRect: CGRect,
        action: @escaping () -> Void
    ) -> some View {
        GeometryReader { proxy in
            let regions = EditorOutsideRectDismissLayoutPolicy.dismissRegions(
                canvasSize: proxy.size,
                excludedRect: excludedRect
            )
            ZStack(alignment: .topLeading) {
                ForEach(Array(regions.enumerated()), id: \.offset) { _, region in
                    Color.black.opacity(0.001)
                        .frame(width: region.width, height: region.height)
                        .position(x: region.midX, y: region.midY)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: action)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// Owner (07-29, build 667): "자막 파일 이름이 잘리지 않고 전체가 나오게 해주고
    /// 글자 세로 가운데, 포인트 2포인트 키워줘".
    /// Owner (07-30): the single-line + shrink-to-fit approach is replaced by
    /// a two-line wrap while the rail keeps the same top content line as the
    /// video player.
    ///
    /// - Whole name: the label spans the panel width minus the trailing
    ///   action rail; two lines at 12pt hold roughly twice the characters the
    ///   old single line did before the minimum scale factor has to kick in.
    /// - Vertically centered inside the shared rail band — the band IS
    ///   `topActionRailReservation`, so the editor and video content keep the
    ///   same top line.
    /// - Only a name that still does not fit on two lines at the 0.35 floor
    ///   tail-truncates — everything shorter renders whole across both lines.
    /// - Two points larger, derived from the shared `EditorSourceTitleTypography`
    ///   source-title size so the video-side label cannot silently drift.
    private var subtitleEditorMetadata: some View {
        let bandHeight = SubtitleEditorPanelLayoutMetrics.subtitleFilenameBandHeight(
            topMenuRailLift: topMenuRailLift
        )
        // The reader spans only the 32pt rail band, so it never re-evaluates
        // with the scrolling row list. It exists to learn the panel width, which
        // decides how much the trailing action rail may take before the name
        // would be squeezed out of existence on the narrowest split.
        return GeometryReader { proxy in
            Text(appUILocalization.text(subtitleSourceFilename))
                .font(.system(
                    size: EditorSourceTitleTypography.subtitleEditorFilenameFontSize,
                    weight: .semibold,
                    design: .default
                ))
                .foregroundStyle(
                    editorInterfaceSettings.palette.primaryText
                        .opacity(EditorSourceTitleTypography.filenamePrimaryTextOpacity)
                )
                .lineLimit(2)
                .minimumScaleFactor(
                    EditorSourceTitleTypography.subtitleEditorFilenameMinimumScaleFactor
                )
                .truncationMode(.tail)
                .accessibilityIdentifier("label.subtitle_editor.filename")
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, SubtitleEditorPanelLayoutMetrics.subtitleFilenameLeadingInset)
                .padding(
                    .trailing,
                    SubtitleEditorPanelLayoutMetrics.subtitleFilenameTrailingReservation(
                        panelWidth: proxy.size.width
                    )
                )
                .frame(
                    width: proxy.size.width,
                    height: proxy.size.height,
                    alignment: .center
                )
        }
        .frame(height: bandHeight)
        .allowsHitTesting(false)
        .zIndex(60)
    }

    @ViewBuilder
    private var closeSubtitlesButton: some View {
        if !subtitles.isEmpty {
            Button(action: onCloseSubtitles) {
                EditorCloseIndicatorView(
                    palette: editorInterfaceSettings.palette,
                    colorRole: .subtitleEditor
                )
                // A11YT019: 28pt layout and 22pt circle unchanged; the finger
                // region stops at the midpoint to the search button. The
                // circular shape moved from the Button onto its label so it no
                // longer clips the expanded overlay to the 28pt circle.
                .contentShape(Circle())
                .subtitleEditorExpandedHitTarget(railHitRegions[.close] ?? .unexpanded)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.closeSubtitlesButtonTitle))
            .accessibilityHint(appUILocalization.subtitleEditorA11yText(.closeHint))
            .accessibilityIdentifier("button.subtitle_editor.close_subtitles")
        }
    }

    /// Owner (07-29) 2: every reason the row's warning triangle is lit, as a
    /// localizable template + its measured values. The short one-liners the
    /// popup used to show ("Timing changed.") are replaced by the detail
    /// templates; the short forms stay in the catalog because other surfaces
    /// still use them.
    private func warningDetails(
        for segmentID: UUID,
        isOverlapping: Bool,
        isLowConfidence: Bool,
        hasUnsavedTimingChange: Bool,
        hasUnsavedTextChange: Bool
    ) -> [SubtitleWarningDetail] {
        var messages = subtitleLintFindings[segmentID]?.map(\.warningDetail) ?? []
        if isOverlapping {
            messages.insert(
                SubtitleWarningDetail(
                    titleSource: AppUIStrings.subtitleWarningTimingOverlapTitle,
                    detailSource: AppUIStrings.subtitleWarningDetailTimingOverlapTemplate
                ),
                at: 0
            )
        }
        if hasUnsavedTextChange && hasUnsavedTimingChange {
            messages.insert(
                SubtitleWarningDetail(
                    titleSource: AppUIStrings.subtitleWarningTextAndTimingChangedTitle,
                    detailSource: AppUIStrings.subtitleWarningDetailTextAndTimingChangedTemplate
                ),
                at: 0
            )
        } else if hasUnsavedTextChange {
            messages.insert(
                SubtitleWarningDetail(
                    titleSource: AppUIStrings.subtitleWarningTextChangedTitle,
                    detailSource: AppUIStrings.subtitleWarningDetailTextChangedTemplate
                ),
                at: 0
            )
        } else if hasUnsavedTimingChange {
            messages.insert(
                SubtitleWarningDetail(
                    titleSource: AppUIStrings.subtitleWarningTimingChangedTitle,
                    detailSource: AppUIStrings.subtitleWarningDetailTimingChangedTemplate
                ),
                at: 0
            )
        }
        if isLowConfidence,
           subtitleLintFindings[segmentID]?.contains(where: { $0.kind == .lowConfidence }) != true {
            messages.append(
                SubtitleWarningDetail(
                    titleSource: AppUIStrings.subtitleWarningLowConfidenceTitle,
                    detailSource: AppUIStrings.subtitleWarningDetailLowConfidenceTemplate,
                    detailReplacements: [
                        "{limit}": SubtitleWarningDetailFactory.decimal(
                            SubtitleConfidenceHighlightPolicy.lowConfidenceThreshold
                        )
                    ]
                )
            )
        }
        var seen: Set<String> = []
        return messages.filter { seen.insert($0.englishText).inserted }
    }

    // MARK: - Q1 subtitle search

    private var searchToggleButton: some View {
        let _ = logKeyboardLifecycleFunction()
        return Button {
            searchQuery = ""
            isSearchPresented = true
            isSearchFieldFocused = true
        } label: {
            ZStack {
                Circle()
                    .fill(editorInterfaceSettings.palette.popupBackground.opacity(0.85))
                    .overlay(
                        Circle().stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                    )
                    .frame(
                        width: EditorTopChromePresentation.controlVisualHeight,
                        height: EditorTopChromePresentation.controlVisualHeight
                    )
                Image(systemName: "magnifyingglass")
                    .font(.system(
                        size: EditorCloseIndicatorVisualContract.symbolSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
                .frame(
                    width: EditorCloseIndicatorVisualContract.hitTargetSize,
                    height: EditorCloseIndicatorVisualContract.hitTargetSize
                )
                .contentShape(Circle())
                // A11YT019: finger region bounded by the filter pill and the
                // close button; layout square unchanged.
                .subtitleEditorExpandedHitTarget(railHitRegions[.search] ?? .unexpanded)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleSearchTitle))
        .accessibilityHint(appUILocalization.subtitleEditorA11yText(.searchHint))
        .accessibilityIdentifier("button.subtitle_editor.search")
    }

    private var searchOverlay: some View {
        let _ = logKeyboardLifecycleFunction()
        let matches = SubtitleEditorSearchPolicy.matches(
            query: searchQuery,
            options: searchOptions,
            in: subtitles
        )
            .filter { match in
                guard let segment = subtitles.first(where: { $0.id == match.id }) else {
                    return false
                }
                return SubtitleEditorSpeakerFilterPolicy.includes(
                    segment,
                    speakerID: selectedSpeakerFilterID
                )
            }
        let hasQuery = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let offersBulkEditing = allowsEditing && subtitleBulkTextEdit.isAvailable
        let activeToolsMode: SubtitleEditorSearchToolsMode = offersBulkEditing ? searchToolsMode : .find
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)

                TextField(
                    appUILocalization.text(AppUIStrings.subtitleSearchPlaceholder),
                    text: $searchQuery
                )
                .textFieldStyle(.plain)
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .focused($isSearchFieldFocused)
                .submitLabel(.search)
                .autocorrectionDisabled(true)
                .accessibilityIdentifier("field.subtitle_editor.search")

                if hasQuery {
                    Button {
                        searchQuery = ""
                        isSearchFieldFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .contentShape(Circle())
                            // A11YT019: the 14pt glyph keeps its place; the
                            // finger region takes half of each 8pt gap and the
                            // full 40pt row height.
                            .subtitleEditorExpandedHitTarget(
                                SubtitleEditorTouchTargetPolicy.searchClearHitRegion()
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleSearchClearTitle))
                    .accessibilityIdentifier("button.subtitle_editor.search.clear")
                }

                Button(appUILocalization.text(AppUIStrings.subtitleSearchDoneTitle)) {
                    dismissSearch()
                }
                .buttonStyle(.plain)
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                .accessibilityIdentifier("button.subtitle_editor.search.done")
            }
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .frame(height: 40)

            SubtitleEditorSearchToolsBar(
                options: $searchOptions,
                mode: $searchToolsMode,
                offersEditing: offersBulkEditing
            )

            if activeToolsMode == .replace {
                SubtitleEditorReplaceBar(
                    replacement: $replacementText,
                    matchedCueCount: matches.count,
                    onReplaceAll: { replaceInSearchResults(onlyCueIDs: Set(matches.map(\.id))) }
                )
            }

            if let bulkEditStatusMessage {
                SubtitleEditorBulkEditStatusLine(message: bulkEditStatusMessage)
            }

            if activeToolsMode == .cleanup {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.border)
                    .frame(height: 1)
                SubtitleEditorCleanupPanel(
                    subtitles: subtitles,
                    subtitlesRevision: subtitlesRevision,
                    onApply: applyTextCleanup
                )
            } else if hasQuery {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.border)
                    .frame(height: 1)
                searchResultsList(
                    matches: matches,
                    offersReplace: activeToolsMode == .replace
                )
            }
        }
        .onChange(of: searchQuery) { _, _ in bulkEditStatusMessage = nil }
        .onChange(of: searchToolsMode) { _, _ in bulkEditStatusMessage = nil }
        // CMP015C-D A11Y-12: say how many subtitles match once typing pauses,
        // so a screen-reader user hears the result without reading the list.
        .task(id: searchQuery) {
            guard hasQuery, activeToolsMode != .cleanup else { return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            AccessibilityNotification.Announcement(
                matches.isEmpty
                    ? appUILocalization.text(AppUIStrings.subtitleSearchNoResults)
                    : appUILocalization.bulkEditCopy(
                        .searchFoundSummary,
                        ["count": "\(matches.count)"]
                    )
            ).post()
        }
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
        .padding(.top, TaptionDesignMetrics.tightSpacing)
        .zIndex(70)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            dismissSearch()
        }
        .accessibilityIdentifier("overlay.subtitle_editor.search")
    }

    @ViewBuilder
    private func searchResultsList(
        matches: [SubtitleEditorSearchMatch],
        offersReplace: Bool
    ) -> some View {
        if matches.isEmpty {
            Text(appUILocalization.text(AppUIStrings.subtitleSearchNoResults))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .padding(.vertical, TaptionDesignMetrics.relaxedSpacing)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(matches) { match in
                        searchResultRow(match, offersReplace: offersReplace)
                        Rectangle()
                            .fill(editorInterfaceSettings.palette.border.opacity(0.5))
                            .frame(height: 1)
                    }
                }
            }
            .frame(maxHeight: 220)
            .background(
                editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
            )
        }
    }

    @ViewBuilder
    private func searchResultRow(
        _ match: SubtitleEditorSearchMatch,
        offersReplace: Bool
    ) -> some View {
        if offersReplace {
            HStack(spacing: 0) {
                searchResultSelectionRow(match)
                SubtitleEditorReplaceRowButton(displayNumber: match.displayNumber) {
                    replaceInSearchResults(onlyCueIDs: [match.id])
                }
            }
        } else {
            searchResultSelectionRow(match)
        }
    }

    private func searchResultSelectionRow(_ match: SubtitleEditorSearchMatch) -> some View {
        Button {
            onSelectSubtitle(match.id)
            dismissSearch()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(match.displayNumber)")
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .frame(minWidth: 26, alignment: .trailing)
                Text(match.snippet)
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(match.timeLabel)
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
            }
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.subtitleEditorA11yText(
                .searchResultLabel,
                [
                    "number": "\(match.displayNumber)",
                    "time": match.timeLabel,
                    "snippet": match.snippet
                ]
            )
        )
        .accessibilityHint(
            appUILocalization.subtitleEditorA11yText(.searchResultHint)
        )
        .accessibilityIdentifier("button.subtitle_editor.search.result")
    }

    private func dismissSearch() {
        let _ = logKeyboardLifecycleFunction()
        isSearchFieldFocused = false
        isSearchPresented = false
        searchQuery = ""
        replacementText = ""
        searchToolsMode = .find
        bulkEditStatusMessage = nil
    }

    /// CMP-001: plans from the result rows on screen (`onlyCueIDs`, so a hidden
    /// speaker-filtered row is never rewritten), then applies the immutable plan
    /// as one text transaction. A cue edited after the plan is skipped.
    private func replaceInSearchResults(onlyCueIDs: Set<UUID>?) {
        let result = SubtitleEditorSearchPolicy.replacementPlan(
            query: searchQuery,
            replacement: replacementText,
            options: searchOptions,
            in: subtitles,
            onlyCueIDs: onlyCueIDs
        )
        switch result {
        case .failure(let rejection):
            if rejection == .noChange {
                publishBulkEditStatus(appUILocalization.bulkEditCopy(.replaceNoChange))
            }
        case .success(let plan):
            publishBulkEditOutcome(subtitleBulkTextEdit.apply(plan.edits, kind: .findReplace))
        }
    }

    /// CMP-002: applies only the rows the user left checked.
    private func applyTextCleanup(_ edits: [SubtitleBulkTextEdit]) {
        guard !edits.isEmpty else { return }
        publishBulkEditOutcome(subtitleBulkTextEdit.apply(edits, kind: .textCleanup))
    }

    private func publishBulkEditOutcome(_ outcome: SubtitleBulkTextEditOutcome) {
        let message: String
        if outcome.appliedCount == 0 {
            message = appUILocalization.bulkEditCopy(.bulkResultNone)
        } else if outcome.skippedCount > 0 {
            message = appUILocalization.bulkEditCopy(
                .bulkResultSkipped,
                ["count": "\(outcome.appliedCount)", "skipped": "\(outcome.skippedCount)"]
            )
        } else {
            message = appUILocalization.bulkEditCopy(
                .bulkResultDone,
                ["count": "\(outcome.appliedCount)"]
            )
        }
        publishBulkEditStatus(message)
    }

    private func publishBulkEditStatus(_ message: String) {
        bulkEditStatusMessage = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func scrollToVisibleTarget(
        animated: Bool,
        viewportHeightOverride: CGFloat? = nil
    ) {
        if let reason = visibleTarget?.reason,
           SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(
               reason: reason,
               source: scrollFollowSource
           ) {
            return
        }
        guard let targetID = SubtitleEditorPlaybackBusFollowPolicy.visibleTargetID(
            requestedVisibleTargetID: visibleTarget?.id,
            parameterSelectedSubtitleID: selectedSubtitleID,
            effectiveActiveSubtitleID: effectiveActiveSubtitleID,
            hasBusOverride: playbackBusOverride != nil
        ) else {
            return
        }
        scrollTo(
            id: targetID,
            animated: animated,
            source: effectiveScrollFollowSource,
            viewportHeightOverride: viewportHeightOverride
        )
    }

    private func scrollTo(
        id: UUID,
        animated: Bool,
        source: SubtitleEditorScrollFollowSource,
        behaviorOverride: SubtitleEditorSelectionFollowBehavior? = nil,
        viewportHeightOverride: CGFloat? = nil
    ) {
        let targetReason = visibleTarget?.id == id ? visibleTarget?.reason : nil
        let followBehavior = behaviorOverride
            ?? SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: source,
                targetReason: targetReason
            )
        switch followBehavior {
        case .center:
            guard let rowRange = rowVerticalRange(for: id) else { return }
            let centerY = (rowRange.minY + rowRange.maxY) / 2
            let viewportHeight = max(
                0,
                viewportHeightOverride ?? scrollViewportHeight
            )
            scrollToContentOffset(
                SubtitleEditorBoundaryFocusPolicy.contentOffset(
                    rowCenterY: centerY,
                    contentHeight: viewportWindowCache.contentHeight,
                    viewportHeight: viewportHeight,
                    displayScale: displayScale
                ),
                animated: animated,
                viewportHeightOverride: viewportHeight
            )
        case let .top(padding):
            guard let rowRange = rowVerticalRange(for: id) else { return }
            scrollToContentOffset(
                SubtitleEditorScrollFollowPolicy.topTargetOffset(
                    rowMinY: rowRange.minY,
                    padding: padding
                ),
                animated: animated
            )
        case let .keepVisible(padding):
            guard let targetOffsetY = keepVisibleTargetOffset(for: id, padding: padding) else {
                return
            }
            scrollToContentOffset(targetOffsetY, animated: animated)
        }
    }

    private func keepVisibleTargetOffset(
        for id: UUID,
        padding: CGFloat
    ) -> CGFloat? {
        guard let rowRange = rowVerticalRange(for: id) else {
            return nil
        }
        return SubtitleEditorScrollFollowPolicy.keepVisibleTargetOffset(
            rowMinY: rowRange.minY,
            rowMaxY: rowRange.maxY,
            currentOffsetY: scrollOffsetY,
            viewportHeight: scrollViewportHeight,
            padding: padding
        )
    }

    private func rowVerticalRange(for id: UUID) -> (minY: CGFloat, maxY: CGFloat)? {
        viewportWindowCache.verticalRange(for: id)
    }

    private func scrollToContentOffset(
        _ targetOffsetY: CGFloat,
        animated: Bool,
        viewportHeightOverride: CGFloat? = nil
    ) {
        let viewportHeight = max(
            0,
            viewportHeightOverride ?? scrollViewportHeight
        )
        let scaledMaximumOffsetY = max(
            0,
            viewportWindowCache.contentHeight - viewportHeight
        )
        let clampedTarget = min(max(0, targetOffsetY), scaledMaximumOffsetY)
        scrollOffsetY = clampedTarget
        SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
            writer: "center_follow_command",
            value: Double(clampedTarget)
        )
        if animated {
            withAnimation(.easeOut(duration: 0.14)) {
                scrollPosition = ScrollPosition(idType: UUID.self, y: clampedTarget)
            }
        } else {
            var transaction = Transaction()
            transaction.animation = nil
            withTransaction(transaction) {
                scrollPosition = ScrollPosition(idType: UUID.self, y: clampedTarget)
            }
        }
        _ = scrollDriver.scrollTo(y: clampedTarget, animated: animated)
    }

    private var subtitleEditorDisplayMaxLineCount: Int {
        SubtitleEditorSpeakerLaneLayout.displayMaxLineCount(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone
        )
    }

    /// Owner (07-29) 3: the width the rows' time column actually renders at.
    ///
    /// Cell count is settings/mode driven, never segment driven, so one value
    /// serves every row and the viewport height index. Feeding it into
    /// `SubtitleEditorPanelLayoutMetrics.rowTextLayoutWidth` replaces the old
    /// flat-110 assumption that made every full caption line tail-truncate.
    private var renderedTimeTagColumnWidth: CGFloat {
        SubtitleEditorPanelLayoutMetrics.renderedTimeTagColumnWidth(
            fontSize: EditorTextScaleMetrics.editorFontSize(
                for: editorInterfaceSettings
            ),
            hidesCentiseconds: editorInterfaceSettings.textSizeStep >= 3,
            visibleCellCount: SubtitleRowTimeLabelPolicy.visibleCellCount(
                rendersTimeTags: !hidesTimeTags,
                usesEditModeRowPresentation: usesEditModeRowPresentation,
                settingsShowsStart: editorInterfaceSettings.showsSubtitleStartTime,
                settingsShowsEnd: editorInterfaceSettings.showsSubtitleEndTime
            ),
            isPhone: UIDevice.current.userInterfaceIdiom == .phone
        )
    }



}

/// PLB928R249: the retained-playback row, observed only by
/// `SubtitleEditorPlaybackFollowLeafReader`.
@MainActor
final class SubtitleEditorPlaybackFollowLeaf: ObservableObject {
    @Published var activeSubtitleID: UUID?
    /// Last non-gap row, for the pause-time centered handoff.
    var handoffTargetID: UUID?

    func reset() {
        if activeSubtitleID != nil { activeSubtitleID = nil }
        handoffTargetID = nil
    }
}

/// Re-renders only its content when the playback leaf changes.
struct SubtitleEditorPlaybackFollowLeafReader<Content: View>: View {
    @ObservedObject var leaf: SubtitleEditorPlaybackFollowLeaf
    @ViewBuilder let content: (UUID?) -> Content

    var body: some View {
        content(leaf.activeSubtitleID)
    }
}

extension SubtitleEditorPlaybackFollowLeaf {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleEditorPlaybackFollowLeaf.activeSubtitleID,
            \SubtitleEditorPlaybackFollowLeaf._activeSubtitleID
        ]
    }
}
