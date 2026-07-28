import SwiftUI
import Combine
import QuartzCore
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

nonisolated enum SubtitleEditorRowDragPayload {
    private static let prefix = "taption-subtitle-row:"

    static func encode(_ segmentID: UUID) -> String {
        prefix + segmentID.uuidString
    }

    static func decode(_ value: String) -> UUID? {
        guard value.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(value.dropFirst(prefix.count)))
    }
}

private struct SubtitleEditorRowReorderModifier: ViewModifier {
    let enabled: Bool
    let segmentID: UUID
    let onReorder: (UUID, UUID) -> Bool
    @State private var isDropTargeted = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                // SwiftUI's system drag recognizer starts with a row-body long
                // press. A stationary hold still owns the existing context
                // menu; moving the finger transitions into reorder drag.
                .draggable(SubtitleEditorRowDragPayload.encode(segmentID))
                .dropDestination(for: String.self) { payloads, _ in
                    guard let movingID = payloads.lazy
                        .compactMap(SubtitleEditorRowDragPayload.decode)
                        .first,
                        movingID != segmentID
                    else {
                        return false
                    }
                    return onReorder(movingID, segmentID)
                } isTargeted: { targeted in
                    isDropTargeted = targeted
                }
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(
                                Color.accentColor,
                                style: StrokeStyle(lineWidth: 2, dash: [5, 3])
                            )
                            .allowsHitTesting(false)
                    }
                }
        } else {
            content
        }
    }
}

struct SubtitleEditorPanelView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    let subtitles: [SubtitleSegment]
    let subtitlesRevision: Int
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
    let onSelectSubtitle: (UUID) -> Void
    let onAssignNextSpeaker: (UUID, Int?, Int?) -> Void
    let onEditText: (UUID, String) -> Void
    let onEditTiming: (UUID, String, String) -> Void
    var onReorderRow: (UUID, UUID) -> Bool = { _, _ in false }
    let onRequestTimeTagEdit: (SubtitleSegment) -> Void
    let onAddRow: () -> Void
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
    let editorLayoutForScrollbarResize: EditorPadLandscapeLayout?
    let onEditorLayoutResizePreferenceChanged: (EditorWidgetLayoutPreference) -> Void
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
    var timelineMarkerPreview: TimelineMarker?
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
    @State private var scrollPosition = ScrollPosition(idType: UUID.self)
    @State private var scrollDriver = SubtitleEditorScrollDriver()
    @State private var isScrollMovementSettled = true
    /// Q1 subtitle search. The search UI floats above the virtualized list as an
    /// overlay so the 120Hz scroll/window machinery is untouched; matches are
    /// computed only while the overlay is open (see `searchOverlay`).
    @State private var searchQuery = ""
    @State private var isSearchPresented = false
    @FocusState private var isSearchFieldFocused: Bool
    @StateObject private var viewportWindowCache = SubtitleEditorViewportWindowCache()
    @StateObject private var rowTextLayoutCache = SubtitleEditorRowTextLayoutCache()
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        let rowTextLayoutWidth = scrollViewportWidth
            + (hidesTimeTags ? SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth : 0)
        let requiredEditingFocusRowID: UUID? = activeEditingSubtitleEditorID.flatMap { segmentID in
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
            subtitles: subtitles,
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
                            subtitles[index].id == requiredID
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
                    // rail. Edit mode hides the entire rail and reservation so
                    // the first subtitle row starts directly below the video.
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
                    if subtitles.isEmpty {
                        Text(appUILocalization.text(AppUIStrings.emptySubtitlesMessage))
                            .font(.system(size: 18, weight: .medium))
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
                                                    .accessibilityHidden(true)
                                                ForEach(subtitles[viewportResolution.range]) { segment in
                                                    rowView(for: segment)
                                                }
                                                Color.clear
                                                    .frame(height: viewportResolution.bottomSpacerHeight)
                                                    .accessibilityHidden(true)
                                            }
                                        }
                                        .padding(.trailing, SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows)
                                        .scrollTargetLayout()
                                        .accessibilityIdentifier("list.subtitle_segments")
                                        .coordinateSpace(name: SubtitleEditorScrollCoordinateSpace.name)
                                        .scrollIndicators(.hidden)
                                        .scrollPosition($scrollPosition)
                                        .scrollDismissesKeyboard(.never)
                                        .background(
                                            SubtitleEditorScrollViewResolver(
                                                scrollDriver: scrollDriver,
                                                onScrollOffsetChanged: { offsetY in
                                                    let resolvedOffsetY = max(0, offsetY)
                                                    guard abs(scrollOffsetY - resolvedOffsetY) > 0.5 else {
                                                        return
                                                    }
                                                    scrollOffsetY = resolvedOffsetY
                                                },
                                                onScrollMovementSettledChanged: { isSettled in
                                                    guard isScrollMovementSettled != isSettled else {
                                                        return
                                                    }
                                                    isScrollMovementSettled = isSettled
                                                }
                                            )
                                        )
                                        .onPreferenceChange(SubtitleEditorScrollOffsetPreferenceKey.self) { value in
                                            let resolvedOffsetY = max(0, -value)
                                            guard abs(scrollOffsetY - resolvedOffsetY) > 0.5 else {
                                                return
                                            }
                                            scrollOffsetY = resolvedOffsetY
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

                                        if !hidesTopActions {
                                            SubtitleEditorScrubTranscriptView(
                                                sourceName: sourceName,
                                                subtitlesRevision: subtitlesRevision,
                                                subtitles: subtitles,
                                                layoutKey: SubtitleEditorScrubTranscriptLayoutKey(
                                                    subtitlesRevision: subtitlesRevision,
                                                    panelWidthPixels: Int(
                                                        (
                                                            max(0, geometry.size.width)
                                                                * max(1, displayScale)
                                                        ).rounded()
                                                    ),
                                                    textSizeStep:
                                                        editorInterfaceSettings.textSizeStep,
                                                    hidesTimeTags: hidesTimeTags,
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
                                                                showsSpeakerIcon
                                                        )
                                                ),
                                                panelBackground: UIColor(
                                                    editorInterfaceSettings.palette.panelBackground
                                                ),
                                                rowPresentation: { segment in
                                                    scrubTranscriptRowPresentation(
                                                        for: segment,
                                                        layoutWidth:
                                                            geometry.size.width
                                                            + (
                                                                hidesTimeTags
                                                                    ? SubtitleEditorPanelLayoutMetrics
                                                                        .timeTagColumnWidth
                                                                    : 0
                                                            )
                                                    )
                                                }
                                            )
                                            .padding(
                                                .trailing,
                                                SubtitleEditorPanelLayoutMetrics
                                                    .scrollbarClearanceFromRows
                                            )
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .allowsHitTesting(false)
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
        .overlay(alignment: .topTrailing) {
            if !hidesTopActions,
               !isSearchPresented,
               let timelineMarkerPreview {
                TimelineMarkerEditorPreviewBubble(marker: timelineMarkerPreview)
                    .padding(.top, SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
                        topMenuRailLift: topMenuRailLift
                    ) + 6)
                    .padding(.trailing, 8)
                    .zIndex(55)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.subtitle_editor")
        .accessibilityValue(allowsEditing ? "Editing enabled" : "Read only. Zoom to the triangle scale to edit")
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
            playbackBusOverride = SubtitleEditorPlaybackBusOverride(
                activeSubtitleID: transaction.activeSubtitleID,
                followSource: followSource
            )
        }
        .onChange(of: activeSubtitleID) { _, _ in
            // A root re-evaluation refreshed the parameter (pause/stop/selection/
            // edit/media swap): re-anchor on it. Mid-playback the parameter only
            // ever changes to the same value the bus already delivered, so this
            // never fights a live transaction.
            playbackBusOverride = nil
        }
        .onChange(of: sourceName) { _, _ in
            playbackBusOverride = nil
        }
        .onChange(of: isPlaying) { _, isPlaying in
            if !isPlaying, playbackBusOverride?.followSource == .playback {
                playbackBusOverride = nil
            }
        }
        .onChange(of: hidesTopActions) { _, hidesActions in
            guard hidesActions else { return }
            searchQuery = ""
            isSearchPresented = false
            isSearchFieldFocused = false
        }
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
        SubtitleEditorPlaybackBusFollowPolicy.blocksActiveAutoScroll(
            parameterSelectedSubtitleID: selectedSubtitleID,
            hasBusOverride: playbackBusOverride != nil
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
        let timeDisplay = SubtitleRowTimeLabelPolicy.display(
            startSeconds: segment.start,
            endSeconds: segment.end,
            fps: timelineMarkersFPS,
            showsStart:
                !hidesTimeTags
                && editorInterfaceSettings.showsSubtitleStartTime,
            showsEnd:
                !hidesTimeTags
                && editorInterfaceSettings.showsSubtitleEndTime,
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
                            fontSize: fontSize,
                            hidesCentiseconds: hidesCentiseconds,
                            visibleCellCount: visibleTimeCellCount
                        ),
                    visibleCellCount: visibleTimeCellCount
                )
        } else {
            timeColumnWidth = 0
        }

        let warningMessages = warningMessages(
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
        let speakerBadges: [SubtitleEditorScrubTranscriptSpeakerBadge]
        if showsSpeakerIcon, !segment.isGap {
            speakerBadges = segment.resolvedSpeakerLineAssignments(
                lineCount: SubtitleMultilineTextPolicy.explicitLineCount(
                    for: segment.text
                )
            ).map { speakerID in
                let slot = SpeakerPresentation.slotIfKnown(for: speakerID)
                return SubtitleEditorScrubTranscriptSpeakerBadge(
                    label: slot?.shortLabel ?? "--",
                    color: slot.map {
                        UIColor(SpeakerPalette.color(hex: $0.colorHex))
                    } ?? UIColor.white.withAlphaComponent(0.46),
                    isAssigned: slot != nil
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
                    )
                )
        } else if segment.isGap {
            selectionAppearance =
                SubtitleEditorScrubTranscriptSelectionAppearance(
                    fillColor: UIColor(
                        editorInterfaceSettings.palette.selectedGapFill
                    ),
                    strokeColor: UIColor(
                        editorInterfaceSettings.palette.selectedGapStroke
                    )
                )
        } else {
            selectionAppearance =
                SubtitleEditorScrubTranscriptSelectionAppearance(
                    fillColor: UIColor(
                        editorInterfaceSettings.palette.rowSelectionFill
                    ),
                    strokeColor: UIColor(
                        editorInterfaceSettings.palette.accentPrimary
                            .opacity(0.95)
                    )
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
                VoiceInputPlaceholderPolicy.isRecognizedTranscript(segment)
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
        let editLogText: String? = {
            guard !segment.isGap,
                  let sourceText = SubtitleEditLogDisplayPolicy.displayText(
                    forSource: segment.detail,
                    hasUnsavedTimingChange: hasUnsavedTimingChange,
                    hasUnsavedTextChange: hasUnsavedTextChange
                  ) else {
                return nil
            }
            return appUILocalization.text(sourceText)
        }()

        return SubtitleEditorScrubTranscriptRowPresentation(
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
            timeTextColor: scrubTranscriptUIColor(
                for: timeRole,
                segment: segment
            ),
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
            editLogText: editLogText,
            editLogColor: UIColor(
                isOverlapping
                    ? editorInterfaceSettings.palette.destructiveAccent
                        .opacity(0.86)
                    : Color.white.opacity(0.62)
            ),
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
            warningColor: segment.isGap || warningMessages.isEmpty
                ? nil
                : UIColor(
                    isOverlapping
                        ? editorInterfaceSettings.palette.destructiveAccent
                        : editorInterfaceSettings.palette.clipEmphasisAccent
                ),
            markerColor: markerFrames.isEmpty
                ? nil
                : UIColor(
                    editorInterfaceSettings.palette.destructiveAccent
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
            gapPrimaryActionText: segment.isGap
                ? AppUIStrings.splitMenuTitle
                : nil,
            gapSecondaryActionText: segment.isGap
                ? AppUIStrings.addRowMenuTitle
                : nil,
            gapActionTextColor: UIColor(
                editorInterfaceSettings.palette.primaryText
            )
        )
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
            return editorInterfaceSettings.whiteModeEnabled
                ? UIColor(red: 0.300, green: 0.330, blue: 0.390, alpha: 1)
                : UIColor.white.withAlphaComponent(0.42)
        case .overlap:
            return UIColor(
                editorInterfaceSettings.palette.destructiveAccent
            ).withAlphaComponent(0.96)
        case .unsavedTiming:
            return UIColor(editorInterfaceSettings.palette.timingEditAccent)
        case .unsavedText:
            return UIColor(editorInterfaceSettings.palette.accentWarning)
        case .recognizedVoiceInputText:
            return UIColor(
                editorInterfaceSettings.palette
                    .recognizedVoiceInputTextAccent
            )
        }
    }

    @ViewBuilder
    private func rowView(
        for segment: SubtitleSegment,
        forcedSelection: Bool? = nil
    ) -> some View {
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
        ZStack {
            SubtitleEditorRowView(
                segment: segment,
                accentTheme: editorInterfaceSettings.accentTheme,
                displayIndex: displayIndex,
                textLayoutCache: rowTextLayoutCache,
                textLayoutWidth: scrollViewportWidth
                    + (hidesTimeTags ? SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth : 0),
                textLayoutDisplayScale: displayScale,
                isActive: isActive,
                isSelected: isSelected,
                isTimingOverlapping: isOverlapping,
                warningMessages: warningMessages(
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
                showsTimeTags: !hidesTimeTags,
                onSelectRow: onSelectSubtitle,
                onAssignNextSpeaker: onAssignNextSpeaker,
                onEditText: onEditText,
                onEditTiming: onEditTiming,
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
                onShowWarnings: onShowSubtitleWarnings,
                markerFramesInSegment: markerFramesInSegment,
                onMarkerFlagTap: onMarkerFlagTap,
                onMarkerFlagDelete: onDeleteMarkersInSegment,
                fps: timelineMarkersFPS
            )
            .equatable()
            .allowsHitTesting(allowsEditing)
            .accessibilityHidden(!allowsEditing)

            if !allowsEditing {
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onSelectSubtitle(segment.id)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)
                    .accessibilityValue(
                        SubtitleListAutoHighlight.rowAccessibilityValue(
                            isActive: isActive,
                            isOverlapping: isOverlapping
                        )
                    )
                    .accessibilityIdentifier("row.subtitle_segment.\(displayIndex)")
            }
        }
        .modifier(SubtitleEditorRowReorderModifier(
            enabled: allowsEditing && !segment.isGap,
            segmentID: segment.id,
            onReorder: onReorderRow
        ))
        .id(segment.id)
    }

    @ViewBuilder
    private var subtitleEditorTopActions: some View {
        HStack(spacing: 4) {
            Text(appUILocalization.text(AppUIStrings.subtitleEditorCount(subtitles.count)))
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .lineLimit(1)
                .accessibilityIdentifier("label.subtitle_editor.count")
            searchToggleButton
            closeSubtitlesButton
        }
        // Owner: the rail sits inside the slim top menu-bar band, bottom
        // aligned to the content line together with the video-side controls.
        .padding(.top, SubtitleEditorPanelLayoutMetrics.topActionRailTopPadding)
        // Match the Del column's physical trailing edge, leaving the same
        // clearance for the always-visible scrollbar instead of floating over
        // the split rail.
        .padding(
            .trailing,
            SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows
                + SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
                + 2
        )
        .offset(
            y: EditorTopChromePresentation.menuRailVerticalOffset(
                topReservedHeight: topMenuRailLift
            )
        )
        .zIndex(60)
    }

    private var subtitleEditorMetadata: some View {
        Text(appUILocalization.text(subtitleSourceFilename))
            .font(.system(size: 10, weight: .bold, design: .default))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.94))
            .lineLimit(1)
            .minimumScaleFactor(0.68)
            .accessibilityIdentifier("label.subtitle_editor.filename")
        .multilineTextAlignment(.leading)
        .frame(maxWidth: 220, alignment: .leading)
        .padding(.leading, 10)
        .padding(.top, SubtitleEditorPanelLayoutMetrics.topActionRailTopPadding)
        .offset(
            y: EditorTopChromePresentation.menuRailVerticalOffset(
                topReservedHeight: topMenuRailLift
            )
        )
        .allowsHitTesting(false)
        .zIndex(60)
    }

    @ViewBuilder
    private var closeSubtitlesButton: some View {
        if !subtitles.isEmpty {
            Button(action: onCloseSubtitles) {
                EditorCloseIndicatorView(palette: editorInterfaceSettings.palette)
            }
            .buttonStyle(.plain)
            .contentShape(Circle())
            .accessibilityLabel(appUILocalization.text(AppUIStrings.closeSubtitlesButtonTitle))
            .accessibilityIdentifier("button.subtitle_editor.close_subtitles")
        }
    }

    private func warningMessages(
        for segmentID: UUID,
        isOverlapping: Bool,
        isLowConfidence: Bool,
        hasUnsavedTimingChange: Bool,
        hasUnsavedTextChange: Bool
    ) -> [String] {
        var messages = subtitleLintFindings[segmentID]?.map(\.warningMessage) ?? []
        if isOverlapping {
            messages.insert(AppUIStrings.subtitleWarningTimingOverlap, at: 0)
        }
        if hasUnsavedTextChange && hasUnsavedTimingChange {
            messages.insert(AppUIStrings.subtitleWarningTextAndTimingChanged, at: 0)
        } else if hasUnsavedTextChange {
            messages.insert(AppUIStrings.subtitleWarningTextChanged, at: 0)
        } else if hasUnsavedTimingChange {
            messages.insert(AppUIStrings.subtitleWarningTimingChanged, at: 0)
        }
        if isLowConfidence,
           subtitleLintFindings[segmentID]?.contains(where: { $0.kind == .lowConfidence }) != true {
            messages.append("Speech recognition confidence is low.")
        }
        var seen: Set<String> = []
        return messages.filter { seen.insert($0).inserted }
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
                        width: EditorCloseIndicatorVisualContract.redDimDiameter,
                        height: EditorCloseIndicatorVisualContract.redDimDiameter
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
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleSearchTitle))
        .accessibilityIdentifier("button.subtitle_editor.search")
    }

    private var searchOverlay: some View {
        let _ = logKeyboardLifecycleFunction()
        let matches = SubtitleEditorSearchPolicy.matches(query: searchQuery, in: subtitles)
        let hasQuery = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
                .font(.system(size: 14, weight: .medium))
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
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleSearchClearTitle))
                    .accessibilityIdentifier("button.subtitle_editor.search.clear")
                }

                Button(appUILocalization.text(AppUIStrings.subtitleSearchDoneTitle)) {
                    dismissSearch()
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                .accessibilityIdentifier("button.subtitle_editor.search.done")
            }
            .padding(.horizontal, 12)
            .frame(height: 40)

            if hasQuery {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.border)
                    .frame(height: 1)
                searchResultsList(matches: matches)
            }
        }
        .background(editorInterfaceSettings.palette.popupBackground)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.4), radius: 12, x: 0, y: 6)
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .zIndex(70)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overlay.subtitle_editor.search")
    }

    @ViewBuilder
    private func searchResultsList(matches: [SubtitleEditorSearchMatch]) -> some View {
        if matches.isEmpty {
            Text(appUILocalization.text(AppUIStrings.subtitleSearchNoResults))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(matches) { match in
                        searchResultRow(match)
                        Rectangle()
                            .fill(editorInterfaceSettings.palette.border.opacity(0.5))
                            .frame(height: 1)
                    }
                }
            }
            .frame(maxHeight: 220)
        }
    }

    private func searchResultRow(_ match: SubtitleEditorSearchMatch) -> some View {
        Button {
            onSelectSubtitle(match.id)
            dismissSearch()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(match.displayNumber)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .frame(minWidth: 26, alignment: .trailing)
                Text(match.snippet)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(match.timeLabel)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.subtitle_editor.search.result")
    }

    private func dismissSearch() {
        let _ = logKeyboardLifecycleFunction()
        isSearchFieldFocused = false
        isSearchPresented = false
        searchQuery = ""
    }

    private func scrollToVisibleTarget(animated: Bool) {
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
            source: effectiveScrollFollowSource
        )
    }

    private func scrollTo(
        id: UUID,
        animated: Bool,
        source: SubtitleEditorScrollFollowSource,
        behaviorOverride: SubtitleEditorSelectionFollowBehavior? = nil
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
            scrollToContentOffset(
                centerY - scrollViewportHeight / 2,
                animated: animated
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

    private func scrollToContentOffset(_ targetOffsetY: CGFloat, animated: Bool) {
        let scaledMaximumOffsetY = max(
            0,
            viewportWindowCache.contentHeight - scrollViewportHeight
        )
        let clampedTarget = min(max(0, targetOffsetY), scaledMaximumOffsetY)
        scrollOffsetY = clampedTarget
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



}

private struct SubtitleEditorScrubTranscriptLayoutKey: Equatable {
    let subtitlesRevision: Int
    let panelWidthPixels: Int
    let textSizeStep: Int
    let hidesTimeTags: Bool
    let visualState: SubtitleEditorScrubTranscriptVisualStateKey
}

private typealias SubtitleEditorScrubTranscriptRowPresentationProvider =
    (SubtitleSegment) -> SubtitleEditorScrubTranscriptRowPresentation

private struct SubtitleEditorScrubTranscriptSelectionAppearance {
    let fillColor: UIColor?
    let strokeColor: UIColor
}

private struct SubtitleEditorScrubTranscriptSpeakerBadge {
    let label: String
    let color: UIColor
    let isAssigned: Bool
}

private struct SubtitleEditorScrubTranscriptRowPresentation {
    let id: UUID
    let rowHeight: CGFloat
    let drawsSelectionChrome: Bool
    let panelBackgroundColor: UIColor
    let rowOverlayColor: UIColor?
    let selectionAppearance: SubtitleEditorScrubTranscriptSelectionAppearance
    let unselectedOverlapStrokeColor: UIColor?
    let startTimeText: String?
    let endTimeText: String?
    let showsTimeDivider: Bool
    let timeColumnWidth: CGFloat
    let timeTextColor: UIColor
    let timeBorderColor: UIColor
    let timeDividerColor: UIColor
    let textLines: [String]
    let textColor: UIColor
    let editLogText: String?
    let editLogColor: UIColor
    let fontSize: CGFloat
    let lineHeight: CGFloat
    let showsLowConfidenceUnderline: Bool
    let speakerBadges: [SubtitleEditorScrubTranscriptSpeakerBadge]
    let speakerLaneWidth: CGFloat
    let warningColor: UIColor?
    let markerColor: UIColor?
    let markerBadgeText: String?
    let deleteFillColor: UIColor
    let deleteBorderColor: UIColor
    let deleteSymbolColor: UIColor
    let gapPrimaryActionText: String?
    let gapSecondaryActionText: String?
    let gapActionTextColor: UIColor
}

/// Normal-mode timeline navigation uses a retained UIKit transcript instead of
/// swapping one synthetic row over a frozen list. UICollectionView keeps only
/// the surrounding rows resident, reuses/prefetches cells, and moves the whole
/// transcript to the next centered row. Its lightweight cells consume
/// precomputed text/time/speaker presentations and the shipping row metrics;
/// no SwiftUI host is created or diffed on a boundary frame.
private struct SubtitleEditorScrubTranscriptView: UIViewRepresentable {
    let sourceName: String
    let subtitlesRevision: Int
    let subtitles: [SubtitleSegment]
    let layoutKey: SubtitleEditorScrubTranscriptLayoutKey
    let panelBackground: UIColor
    let rowPresentation:
        SubtitleEditorScrubTranscriptRowPresentationProvider

    func makeUIView(context: Context) -> SubtitleEditorScrubTranscriptHostView {
        let view = SubtitleEditorScrubTranscriptHostView()
        view.configure(
            sourceName: sourceName,
            subtitles: subtitles,
            layoutKey: layoutKey,
            panelBackground: panelBackground,
            rowPresentation: rowPresentation
        )
        return view
    }

    func updateUIView(
        _ view: SubtitleEditorScrubTranscriptHostView,
        context: Context
    ) {
        view.configure(
            sourceName: sourceName,
            subtitles: subtitles,
            layoutKey: layoutKey,
            panelBackground: panelBackground,
            rowPresentation: rowPresentation
        )
    }
}

@MainActor
private final class SubtitleEditorScrubTranscriptRowDrawingView: UIView {
    var presentation: SubtitleEditorScrubTranscriptRowPresentation? {
        didSet {
            isOpaque = presentation != nil
            setNeedsDisplay()
        }
    }
    var showsFocusChrome = false {
        didSet {
            guard oldValue != showsFocusChrome else { return }
            setNeedsDisplay()
        }
    }

    private static let warningImage = UIImage(
        systemName: "exclamationmark.triangle.fill",
        withConfiguration: UIImage.SymbolConfiguration(
            pointSize: SubtitleEditorRowWarningPresentation.iconPointSize,
            weight: .bold
        )
    )
    private static let markerImage = UIImage(
        systemName: TimelineMarker.iconSystemName,
        withConfiguration: UIImage.SymbolConfiguration(
            pointSize: 13,
            weight: .bold
        )
    )
    private static let deleteImage = UIImage(
        systemName: "xmark",
        withConfiguration: UIImage.SymbolConfiguration(
            pointSize: SubtitleEditorDeleteControlVisualContract.symbolSize,
            weight: .bold
        )
    )

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func draw(_ rect: CGRect) {
        guard let presentation,
              let context = UIGraphicsGetCurrentContext() else {
            return
        }
        context.saveGState()
        presentation.panelBackgroundColor.setFill()
        context.fill(rect)
        if let rowOverlayColor = presentation.rowOverlayColor {
            rowOverlayColor.setFill()
            context.fill(rect)
        }

        let chromeFrame = SubtitleEditorScrubTranscriptFollowPolicy
            .selectionChromeFrame(
                in: rect
            )
        if showsFocusChrome && presentation.drawsSelectionChrome {
            presentation.selectionAppearance.fillColor?.setFill()
            if presentation.selectionAppearance.fillColor != nil {
                context.fill(chromeFrame)
            }
            stroke(
                chromeFrame,
                color: presentation.selectionAppearance.strokeColor,
                lineWidth:
                    SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
            )
        } else if let overlapStroke =
                    presentation.unselectedOverlapStrokeColor {
            stroke(
                chromeFrame,
                color: overlapStroke,
                lineWidth:
                    SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
            )
        }

        let contentLeading =
            SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding
        var contentX = contentLeading
        if presentation.timeColumnWidth > 0 {
            drawTimePair(
                presentation,
                in: CGRect(
                    x: contentX,
                    y: 0,
                    width: presentation.timeColumnWidth,
                    height: rect.height
                )
            )
            contentX += presentation.timeColumnWidth + 16
        }

        let textStackHeight =
            presentation.lineHeight
                * CGFloat(max(1, presentation.textLines.count))
            + SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
                * CGFloat(max(0, presentation.textLines.count - 1))
        let textStackY = max(0, (rect.height - textStackHeight) / 2)

        if presentation.speakerLaneWidth > 0 {
            drawSpeakerBadges(
                presentation,
                x: contentX,
                stackY: textStackY
            )
            contentX += presentation.speakerLaneWidth + 12
        }

        let deleteSize = SubtitleEditorDeleteControlVisualContract.hitTargetSize
        let deleteFrame = CGRect(
            x: rect.maxX
                - SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
                - 4
                - deleteSize,
            y: (rect.height - deleteSize) / 2,
            width: deleteSize,
            height: deleteSize
        )
        drawDeleteControl(
            presentation,
            in: deleteFrame,
            enabled: showsFocusChrome && presentation.drawsSelectionChrome
        )

        var trailingX = deleteFrame.minX - 12
        if let warningColor = presentation.warningColor {
            trailingX -= SubtitleEditorRowWarningPresentation.reservedWidth
            drawSymbol(
                Self.warningImage,
                color: warningColor,
                in: CGRect(
                    x: trailingX,
                    y: (rect.height - 14) / 2,
                    width: 14,
                    height: 14
                )
            )
            trailingX -= 8
        }
        if let markerColor = presentation.markerColor {
            trailingX -= SubtitleEditorRowWarningPresentation.reservedWidth
            drawSymbol(
                Self.markerImage,
                color: markerColor,
                in: CGRect(
                    x: trailingX,
                    y: (rect.height - 14) / 2,
                    width: 14,
                    height: 14
                )
            )
            if let markerBadgeText = presentation.markerBadgeText {
                drawMarkerCount(
                    markerBadgeText,
                    color: markerColor,
                    origin: CGPoint(x: trailingX + 8, y: rect.midY - 11)
                )
            }
            trailingX -= 8
        }
        if let editLogText = presentation.editLogText {
            let editLogFont = UIFont.systemFont(
                ofSize: 13,
                weight: .regular
            )
            let measuredWidth = ceil(
                (editLogText as NSString).size(
                    withAttributes: [.font: editLogFont]
                ).width
            )
            let editLogWidth = min(
                120,
                max(0, min(measuredWidth, trailingX - contentX))
            )
            let editLogFrame = CGRect(
                x: trailingX - editLogWidth,
                y: 0,
                width: editLogWidth,
                height: rect.height
            )
            drawLeadingText(
                editLogText,
                color: presentation.editLogColor,
                font: editLogFont,
                in: editLogFrame
            )
            trailingX = editLogFrame.minX - 16
        }

        if let primary = presentation.gapPrimaryActionText,
           let secondary = presentation.gapSecondaryActionText {
            drawGapActions(
                primary: primary,
                secondary: secondary,
                color: presentation.gapActionTextColor,
                borderColor: presentation.timeBorderColor,
                availableFrame: CGRect(
                    x: contentX,
                    y: 0,
                    width: max(0, trailingX - contentX),
                    height: rect.height
                )
            )
        } else {
            drawSubtitleText(
                presentation,
                frame: CGRect(
                    x: contentX,
                    y: textStackY,
                    width: max(0, trailingX - contentX),
                    height: textStackHeight
                )
            )
        }
        context.restoreGState()
    }

    private func drawTimePair(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        in frame: CGRect
    ) {
        let pairHeight = min(
            max(22, presentation.fontSize * 1.82),
            max(0, frame.height - 4)
        )
        let pairFrame = CGRect(
            x: frame.minX,
            y: frame.midY - pairHeight / 2,
            width: frame.width,
            height: pairHeight
        )
        let pairPath = UIBezierPath(
            roundedRect: pairFrame,
            cornerRadius: 6
        )
        presentation.timeBorderColor.setStroke()
        pairPath.lineWidth = 0.8
        pairPath.stroke()

        let labels = [
            presentation.startTimeText,
            presentation.endTimeText
        ].compactMap { $0 }
        guard !labels.isEmpty else { return }
        let inset =
            SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset
        let dividerWidth: CGFloat = presentation.showsTimeDivider ? 0.8 : 0
        let spacing = SubtitleEditorPanelLayoutMetrics.timeTagCellSpacing
        let cellWidth = SubtitleEditorPanelLayoutMetrics.timeTagCellWidth(
            columnWidth: frame.width,
            visibleCellCount: labels.count,
            spacing: spacing,
            dividerWidth: dividerWidth
        )
        var x = pairFrame.minX + inset
        drawCenteredText(
            labels[0],
            color: presentation.timeTextColor,
            font: .monospacedSystemFont(
                ofSize: max(8, presentation.fontSize - 2),
                weight: .semibold
            ),
            in: CGRect(
                x: x,
                y: pairFrame.minY,
                width: cellWidth,
                height: pairFrame.height
            )
        )
        guard labels.count > 1 else { return }
        x += cellWidth + spacing / 2
        if presentation.showsTimeDivider {
            let dividerHeight = min(
                pairFrame.height - 2,
                max(22, presentation.fontSize * 1.82)
            )
            presentation.timeDividerColor.setFill()
            UIRectFill(
                CGRect(
                    x: x,
                    y: pairFrame.midY - dividerHeight / 2,
                    width: dividerWidth,
                    height: dividerHeight
                )
            )
            x += dividerWidth + spacing / 2
        } else {
            x += spacing
        }
        drawCenteredText(
            labels[1],
            color: presentation.timeTextColor,
            font: .monospacedSystemFont(
                ofSize: max(8, presentation.fontSize - 2),
                weight: .semibold
            ),
            in: CGRect(
                x: x,
                y: pairFrame.minY,
                width: cellWidth,
                height: pairFrame.height
            )
        )
    }

    private func drawSpeakerBadges(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        x: CGFloat,
        stackY: CGFloat
    ) {
        let iconWidth = SubtitleEditorSpeakerLaneLayout.speakerIconWidth(
            fontSize: presentation.fontSize
        )
        for (index, badge) in presentation.speakerBadges.enumerated() {
            let lineY = stackY
                + CGFloat(index)
                    * (
                        presentation.lineHeight
                        + SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
                    )
            let badgeFrame = CGRect(
                x: x + (presentation.speakerLaneWidth - iconWidth) / 2,
                y: lineY + 1.5,
                width: iconWidth,
                height: max(16, presentation.lineHeight - 3)
            )
            let path = UIBezierPath(
                roundedRect: badgeFrame,
                cornerRadius: 3
            )
            badge.color.withAlphaComponent(
                showsFocusChrome ? 0.18 : 0.10
            ).setFill()
            path.fill()
            badge.color.withAlphaComponent(
                showsFocusChrome ? 0.92 : 0.54
            ).setStroke()
            path.lineWidth = showsFocusChrome ? 1.25 : 1
            if badge.isAssigned {
                path.stroke()
            } else {
                let dash: [CGFloat] = [3, 2]
                path.setLineDash(dash, count: dash.count, phase: 0)
                path.stroke()
            }
            drawCenteredText(
                badge.label,
                color: badge.isAssigned
                    ? badge.color
                    : UIColor.white.withAlphaComponent(0.58),
                font: .monospacedSystemFont(
                    ofSize: max(8, min(11, iconWidth * 0.36)),
                    weight: .black
                ),
                in: badgeFrame
            )
        }
    }

    private func drawSubtitleText(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        frame: CGRect
    ) {
        let font = UIFont.systemFont(
            ofSize: presentation.fontSize,
            weight: .regular
        )
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineBreakMode = .byTruncatingTail
        for (index, line) in presentation.textLines.enumerated() {
            let lineFrame = CGRect(
                x: frame.minX,
                y: frame.minY
                    + CGFloat(index)
                        * (
                            presentation.lineHeight
                            + SubtitleEditorPanelLayoutMetrics
                                .subtitleLineSpacing
                        )
                    + max(0, (presentation.lineHeight - font.lineHeight) / 2),
                width: frame.width,
                height: font.lineHeight
            )
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: presentation.textColor,
                .paragraphStyle: paragraph
            ]
            if presentation.showsLowConfidenceUnderline {
                attributes[.underlineStyle] =
                    NSUnderlineStyle.single.rawValue
                    | NSUnderlineStyle.patternDot.rawValue
                attributes[.underlineColor] = presentation.textColor
            }
            ((line.isEmpty ? " " : line) as NSString).draw(
                in: lineFrame,
                withAttributes: attributes
            )
        }
    }

    private func drawDeleteControl(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        in frame: CGRect,
        enabled: Bool
    ) {
        let alpha: CGFloat = enabled ? 1 : 0.42
        let visualFrame =
            SubtitleEditorDeleteControlVisualContract.visualFrame(
                in: frame
            )
        let circle = UIBezierPath(ovalIn: visualFrame)
        presentation.deleteFillColor.withAlphaComponent(alpha).setFill()
        circle.fill()
        if SubtitleEditorDeleteControlVisualContract.drawsBorder(
            isSelected: enabled
        ) {
            presentation.deleteBorderColor.setStroke()
            circle.lineWidth = 1
            circle.stroke()
        }
        let symbolSize = SubtitleEditorDeleteControlVisualContract.symbolSize
        drawSymbol(
            Self.deleteImage,
            color: presentation.deleteSymbolColor.withAlphaComponent(alpha),
            in: CGRect(
                x: visualFrame.midX - symbolSize / 2,
                y: visualFrame.midY - symbolSize / 2,
                width: symbolSize,
                height: symbolSize
            )
        )
    }

    private func drawGapActions(
        primary: String,
        secondary: String,
        color: UIColor,
        borderColor: UIColor,
        availableFrame: CGRect
    ) {
        let spacing: CGFloat = 8
        let buttonWidth = max(
            52,
            min(88, (availableFrame.width - spacing) / 2)
        )
        let totalWidth = buttonWidth * 2 + spacing
        var x = max(
            availableFrame.minX,
            availableFrame.maxX - totalWidth
        )
        for title in [primary, secondary] {
            let frame = CGRect(
                x: x,
                y: availableFrame.midY - 12,
                width: buttonWidth,
                height: 24
            )
            let path = UIBezierPath(
                roundedRect: frame,
                cornerRadius: 5
            )
            borderColor.setStroke()
            path.lineWidth = 1
            path.stroke()
            drawCenteredText(
                title,
                color: color.withAlphaComponent(
                    showsFocusChrome ? 1 : 0.55
                ),
                font: .systemFont(ofSize: 10, weight: .semibold),
                in: frame.insetBy(dx: 3, dy: 0)
            )
            x += buttonWidth + spacing
        }
    }

    private func drawMarkerCount(
        _ text: String,
        color: UIColor,
        origin: CGPoint
    ) {
        let frame = CGRect(
            x: origin.x,
            y: origin.y,
            width: 18,
            height: 13
        )
        let path = UIBezierPath(
            roundedRect: frame,
            cornerRadius: frame.height / 2
        )
        color.setFill()
        path.fill()
        drawCenteredText(
            text,
            color: .white,
            font: .systemFont(ofSize: 9, weight: .bold),
            in: frame
        )
    }

    private func drawCenteredText(
        _ text: String,
        color: UIColor,
        font: UIFont,
        in frame: CGRect
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let drawFrame = CGRect(
            x: frame.minX,
            y: frame.midY - font.lineHeight / 2,
            width: frame.width,
            height: font.lineHeight
        )
        (text as NSString).draw(
            in: drawFrame,
            withAttributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
        )
    }

    private func drawLeadingText(
        _ text: String,
        color: UIColor,
        font: UIFont,
        in frame: CGRect
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineBreakMode = .byTruncatingTail
        let drawFrame = CGRect(
            x: frame.minX,
            y: frame.midY - font.lineHeight / 2,
            width: frame.width,
            height: font.lineHeight
        )
        (text as NSString).draw(
            in: drawFrame,
            withAttributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
        )
    }

    private func drawSymbol(
        _ image: UIImage?,
        color: UIColor,
        in frame: CGRect
    ) {
        image?.withTintColor(
            color,
            renderingMode: .alwaysOriginal
        ).draw(in: frame)
    }

    private func stroke(
        _ frame: CGRect,
        color: UIColor,
        lineWidth: CGFloat
    ) {
        color.setStroke()
        let path = UIBezierPath(
            rect: frame.insetBy(
                dx: lineWidth / 2,
                dy: lineWidth / 2
            )
        )
        path.lineWidth = lineWidth
        path.stroke()
    }
}

@MainActor
private final class SubtitleEditorScrubTranscriptCell: UICollectionViewCell {
    private let drawingView = SubtitleEditorScrubTranscriptRowDrawingView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        backgroundColor = .clear
        contentView.isOpaque = true
        contentView.addSubview(drawingView)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func configure(
        presentation: SubtitleEditorScrubTranscriptRowPresentation,
        selected: Bool
    ) {
        drawingView.presentation = presentation
        isSelected = selected
        drawingView.showsFocusChrome =
            selected && presentation.drawsSelectionChrome
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        isSelected = false
        drawingView.showsFocusChrome = false
        drawingView.presentation = nil
    }

    override var isSelected: Bool {
        didSet {
            drawingView.showsFocusChrome =
                isSelected
                && (drawingView.presentation?.drawsSelectionChrome ?? false)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        drawingView.frame = contentView.bounds
    }
}

@MainActor
private final class SubtitleEditorScrubTranscriptHostView:
    UIView,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout {
    private static let reuseIdentifier = "SubtitleEditorScrubTranscriptCell"

    private let flowLayout: UICollectionViewFlowLayout
    private let collectionView: UICollectionView
    private var transactionCancellable: AnyCancellable?
    private var sourceName = ""
    private var presentations:
        [SubtitleEditorScrubTranscriptRowPresentation] = []
    private var rowHeights: [CGFloat] = []
    private var rowMidpointOffsets: [CGFloat] = []
    private var rowHeightSum: CGFloat = 0
    private var indexByID: [UUID: Int] = [:]
    private var layoutKey: SubtitleEditorScrubTranscriptLayoutKey?
    private var activeSubtitleID: UUID?
    private var lastLaidOutSize: CGSize = .zero
    private var pendingHandoffHide: DispatchWorkItem?

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        flowLayout = layout
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: frame)

        clipsToBounds = true
        isOpaque = true
        isUserInteractionEnabled = false
        alpha = 0
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.showsVerticalScrollIndicator = false
        collectionView.alwaysBounceVertical = false
        collectionView.isPrefetchingEnabled = true
        collectionView.isUserInteractionEnabled = false
        collectionView.register(
            SubtitleEditorScrubTranscriptCell.self,
            forCellWithReuseIdentifier: Self.reuseIdentifier
        )
        addSubview(collectionView)

        transactionCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] transaction in
                self?.consume(transaction)
            }
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        pendingHandoffHide?.cancel()
        transactionCancellable?.cancel()
    }

    func configure(
        sourceName: String,
        subtitles: [SubtitleSegment],
        layoutKey: SubtitleEditorScrubTranscriptLayoutKey,
        panelBackground: UIColor,
        rowPresentation:
            SubtitleEditorScrubTranscriptRowPresentationProvider
    ) {
        let sourceChanged = self.sourceName != sourceName
        let layoutChanged = self.layoutKey != layoutKey
        self.sourceName = sourceName
        backgroundColor = panelBackground
        collectionView.backgroundColor = panelBackground

        if sourceChanged || layoutChanged {
            pendingHandoffHide?.cancel()
            pendingHandoffHide = nil
            self.layoutKey = layoutKey
            presentations = subtitles.map(rowPresentation)
            rowHeights = presentations.map { max(1, $0.rowHeight) }
            var accumulatedHeight: CGFloat = 0
            rowMidpointOffsets = rowHeights.map { rowHeight in
                let midpoint = accumulatedHeight + rowHeight / 2
                accumulatedHeight += rowHeight
                return midpoint
            }
            rowHeightSum = accumulatedHeight
            indexByID = Dictionary(
                uniqueKeysWithValues: presentations.enumerated().map {
                    ($0.element.id, $0.offset)
                }
            )
            activeSubtitleID = nil
            alpha = 0
            collectionView.reloadData()
            flowLayout.invalidateLayout()
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        collectionView.frame = bounds
        guard bounds.size != lastLaidOutSize else { return }
        lastLaidOutSize = bounds.size
        let firstHeight = rowHeights.first ?? 0
        let lastHeight = rowHeights.last ?? 0
        flowLayout.sectionInset = UIEdgeInsets(
            top: max(0, (bounds.height - firstHeight) / 2),
            left: 0,
            bottom: max(0, (bounds.height - lastHeight) / 2),
            right: 0
        )
        flowLayout.invalidateLayout()
        // Pay the complete collection-layout cost when the panel geometry
        // changes, before a timeline gesture begins. Focus changes below use
        // the O(1) precomputed row midpoint and never force layout in the
        // input-to-display path.
        collectionView.layoutIfNeeded()
        if let activeSubtitleID,
           let index = indexByID[activeSubtitleID] {
            centerRow(at: index)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        numberOfItemsInSection section: Int
    ) -> Int {
        _ = section
        return presentations.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: Self.reuseIdentifier,
            for: indexPath
        ) as? SubtitleEditorScrubTranscriptCell else {
            return UICollectionViewCell()
        }
        guard presentations.indices.contains(indexPath.item) else {
            return cell
        }
        let presentation = presentations[indexPath.item]
        cell.configure(
            presentation: presentation,
            selected: presentation.id == activeSubtitleID
        )
        return cell
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        _ = collectionViewLayout
        let height = rowHeights.indices.contains(indexPath.item)
            ? rowHeights[indexPath.item]
            : SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
        return CGSize(width: collectionView.bounds.width, height: max(1, height))
    }

    private func consume(_ transaction: PlaybackActiveSubtitleVisualTransaction) {
        guard transaction.sourceName == sourceName,
              transaction.presentationSource.isTimelineScrub else {
            return
        }
        #if DEBUG
        guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
            .subtitleEditor,
            transaction: transaction
        ) else { return }
        #endif
        if transaction.isFinal {
            collectionView.layer.removeAllAnimations()
            applyFocusedRow(from: transaction)
            // The final root selection is published immediately before this
            // leaf event, but SwiftUI positions the shipping list on the next
            // update turn. Retain the identical transcript briefly so the
            // handoff cannot flash the pre-scrub scroll position.
            scheduleHideAfterFinalSelectionHandoff()
            return
        }
        pendingHandoffHide?.cancel()
        pendingHandoffHide = nil
        applyFocusedRow(from: transaction)
    }

    /// Applies both intermediate and release-frame focus through one path.
    /// Release can land on a different subtitle from the last sampled move, so
    /// skipping the final transaction leaves the old row centered until the
    /// retained transcript disappears.
    private func applyFocusedRow(
        from transaction: PlaybackActiveSubtitleVisualTransaction
    ) {
        guard let nextID = transaction.activeSubtitleID
                ?? transaction.activeSubtitleSegment?.id else {
            let previousIndex = activeSubtitleID.flatMap { indexByID[$0] }
            activeSubtitleID = nil
            if let previousIndex,
               presentations.indices.contains(previousIndex) {
                collectionView.deselectItem(
                    at: IndexPath(item: previousIndex, section: 0),
                    animated: false
                )
            }
            if alpha == 0 {
                alpha = 1
            }
            accessibilityValue = ""
            return
        }
        guard let nextIndex = indexByID[nextID] else {
            return
        }

        if activeSubtitleID == nextID {
            let wasVisible = alpha > 0
            if !wasVisible {
                centerRow(at: nextIndex)
                alpha = 1
                logPresentationGeometry(focusedIndex: nextIndex)
            }
            accessibilityIdentifier =
                "overlay.subtitle_editor.timeline_scrub_transcript"
            accessibilityValue = transaction.activeSubtitleText
            return
        }

        let previousID = activeSubtitleID
        let previousIndex = previousID.flatMap { indexByID[$0] } ?? nextIndex
        activeSubtitleID = nextID
        if presentations.indices.contains(previousIndex),
           previousIndex != nextIndex {
            collectionView.deselectItem(
                at: IndexPath(item: previousIndex, section: 0),
                animated: false
            )
        }
        collectionView.selectItem(
            at: IndexPath(item: nextIndex, section: 0),
            animated: false,
            scrollPosition: []
        )
        let wasVisible = alpha > 0
        centerRow(at: nextIndex)
        if !wasVisible {
            alpha = 1
            logPresentationGeometry(focusedIndex: nextIndex)
        }
        accessibilityIdentifier = "overlay.subtitle_editor.timeline_scrub_transcript"
        accessibilityValue = transaction.activeSubtitleText
    }

    private func logPresentationGeometry(focusedIndex: Int) {
        guard rowHeights.indices.contains(focusedIndex),
              rowMidpointOffsets.indices.contains(focusedIndex) else {
            return
        }
        let rowHeight = rowHeights[focusedIndex]
        let rowCenterY = flowLayout.sectionInset.top
            + rowMidpointOffsets[focusedIndex]
        let presentedCenterY = rowCenterY
            - collectionView.contentOffset.y
        let viewportCenterY = collectionView.bounds.height / 2
        let selectionChromeFrame = SubtitleEditorScrubTranscriptFollowPolicy
            .selectionChromeFrame(
                in: CGRect(
                    origin: .zero,
                    size: CGSize(
                        width: collectionView.bounds.width,
                        height: rowHeight
                    )
                )
            )
        AutomationLogger.shared.log(
            "subtitle_editor_scrub_transcript_presented",
            fields: [
                "subtitle_count": .int(presentations.count),
                "visible_row_count": .int(
                    min(
                        presentations.count,
                        max(
                            1,
                            Int(
                                ceil(
                                    collectionView.bounds.height
                                        / max(1, rowHeight)
                                )
                            ) + 2
                        )
                    )
                ),
                "focused_row_index": .int(focusedIndex),
                "focused_row_height": .double(Double(rowHeight)),
                "viewport_width": .double(Double(collectionView.bounds.width)),
                "viewport_height": .double(Double(collectionView.bounds.height)),
                "focused_row_presented_center_y": .double(
                    Double(presentedCenterY)
                ),
                "viewport_center_y": .double(Double(viewportCenterY)),
                "center_delta_y": .double(
                    Double(abs(presentedCenterY - viewportCenterY))
                ),
                "selection_chrome_min_x": .double(
                    Double(selectionChromeFrame.minX)
                ),
                "selection_chrome_max_x": .double(
                    Double(selectionChromeFrame.maxX)
                ),
                "selection_chrome_min_y": .double(
                    Double(selectionChromeFrame.minY)
                ),
                "selection_chrome_max_y": .double(
                    Double(selectionChromeFrame.maxY)
                ),
                "row_geometry_authority": .string(
                    "shipping_metrics_lightweight_cell"
                )
            ]
        )
    }

    private func scheduleHideAfterFinalSelectionHandoff() {
        pendingHandoffHide?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            UIView.performWithoutAnimation {
                self.alpha = 0
            }
            let previousIndex = self.activeSubtitleID.flatMap {
                self.indexByID[$0]
            }
            self.activeSubtitleID = nil
            if let previousIndex,
               self.presentations.indices.contains(previousIndex) {
                self.collectionView.deselectItem(
                    at: IndexPath(item: previousIndex, section: 0),
                    animated: false
                )
            }
            self.pendingHandoffHide = nil
        }
        pendingHandoffHide = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now()
                + SubtitleEditorScrubTranscriptFollowPolicy.finalHandoffDelay,
            execute: workItem
        )
    }

    private func centerRow(at index: Int) {
        guard presentations.indices.contains(index),
              rowMidpointOffsets.indices.contains(index) else { return }
        let rowCenterY = flowLayout.sectionInset.top
            + rowMidpointOffsets[index]
        let contentHeight = flowLayout.sectionInset.top
            + rowHeightSum
            + flowLayout.sectionInset.bottom
        let targetY = SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
            rowCenterY: rowCenterY,
            contentHeight: contentHeight,
            viewportHeight: collectionView.bounds.height
        )
        let target = CGPoint(x: 0, y: targetY)
        // Timeline input is authoritative for the same display frame. A
        // cosmetic scroll animation leaves the focused row between positions
        // for several display frames and compounds when 240 Hz samples cross
        // consecutive subtitle boundaries. Translate the retained transcript
        // immediately; surrounding rows move as one continuous list.
        UIView.performWithoutAnimation {
            collectionView.setContentOffset(target, animated: false)
        }
    }
}

private struct TimelineMarkerEditorPreviewBubble: View {
    let marker: TimelineMarker

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            previewLine(
                systemImage: TimelineMarker.iconSystemName,
                text: normalizedPreviewText(marker.chapterTitle)
            )
            previewLine(
                systemImage: "note.text",
                text: normalizedPreviewText(marker.label)
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 220, alignment: .leading)
        .background(editorInterfaceSettings.palette.popupBackground.opacity(0.97))
        .overlay(
            Rectangle()
                .stroke(editorInterfaceSettings.palette.destructiveAccent.opacity(0.72), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.42), radius: 10, x: 0, y: 5)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("popup.subtitle_editor.marker_preview")
    }

    private func previewLine(systemImage: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                .frame(width: 13)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func normalizedPreviewText(_ text: String) -> String {
        let normalized = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? "—" : normalized
    }
}

private struct SubtitleEditorViewportWindowResolution {
    let range: Range<Int>
    let topSpacerHeight: CGFloat
    let bottomSpacerHeight: CGFloat
    let contentHeight: CGFloat
}

/// Keeps the O(n) prefix-offset/index build behind the document revision and
/// serves O(log n) viewport windows on scroll/playback ticks.
private final class SubtitleEditorViewportWindowCache: ObservableObject {
    private var lastSignature: SubtitleEditorViewportIndexInvalidationPolicy.Signature?
    private var index = SubtitleEditorViewportIndex(subtitles: [])
    private var retainedRange: Range<Int>?
    private var lastContentOffsetY: CGFloat?
    private var lastMovementDirection = SubtitleEditorViewportWindowPolicy.MovementDirection.stationary
    private var exactIndexBuildTask: Task<SubtitleEditorViewportIndexBuildResult, Never>?
    private var exactIndexBuildGeneration = 0

    var contentHeight: CGFloat {
        index.contentHeight
    }

    func resolve(
        subtitlesRevision: Int,
        subtitles: [SubtitleSegment],
        settings: EditorInterfaceSettings,
        maxLineCount: Int,
        layoutWidth: CGFloat,
        displayScale: CGFloat,
        textLayoutCache: SubtitleEditorRowTextLayoutCache,
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        isMovementSettled: Bool,
        requiredRowID: UUID?
    ) -> SubtitleEditorViewportWindowResolution {
        // The invalidation key is the resolved set of height inputs — never
        // whole `EditorInterfaceSettings` identity. Popup apply/cancel paths
        // (settings revert on outside-tap, VAD apply, defaults load) mutate
        // settings identity freely without moving a single row; keying on
        // identity made every such dismissal discard the exact index for the
        // approximate one, which snaps the scroll content height and blanked
        // the visible rows until the next drag (owner 538 report).
        let buildMetrics = SubtitleEditorViewportIndexBuildMetrics(
            wrappingWidth: SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
                forPanelWidth: layoutWidth
            ),
            fontSize: EditorTextScaleMetrics.editorFontSize(for: settings),
            maxLineCount: maxLineCount,
            singleLineRowHeight: EditorTextScaleMetrics.editorSingleLineRowHeight(
                for: settings
            ),
            multiLineRowHeight: EditorTextScaleMetrics.editorMultiLineRowHeight(
                for: settings
            ),
            subtitleLineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
        )
        let signature = SubtitleEditorViewportIndexInvalidationPolicy.Signature(
            subtitlesRevision: subtitlesRevision,
            subtitleCount: subtitles.count,
            displayScale: displayScale,
            metrics: buildMetrics
        )
        let action = SubtitleEditorViewportIndexInvalidationPolicy.action(
            previous: lastSignature,
            next: signature,
            installedRowCount: index.rowCount
        )
        if action != .keepInstalledIndex {
            let approximateBuildStarted = ProcessInfo.processInfo.systemUptime
            if action == .rebuildFromApproximate {
                // Keep the first editor render inside the interaction budget.
                // Exact width-aware wrapping for every subtitle is independent
                // of project truth and can be prepared on another core; the
                // lightweight index provides immediate rows, scrolling and hit
                // testing in the meantime.
                // Probe scope (measurement only): this O(n) rebuild runs inside
                // a SwiftUI body evaluation, so when it fires during an armed
                // gesture it must be named instead of folding into
                // `unattributed`.
                MainActorStallProbe.shared.beginScope("subtitle_editor_viewport_index_rebuild")
                index = SubtitleEditorViewportIndex(
                    subtitles: subtitles,
                    settings: settings,
                    maxLineCount: maxLineCount
                )
                MainActorStallProbe.shared.endScope("subtitle_editor_viewport_index_rebuild")
                retainedRange = nil
            }
            // `.preserveInstalledIndexAndRebuild` intentionally leaves `index`
            // and `retainedRange` untouched: the materialized rows keep their
            // current offsets (zero blank frames) while the background pass
            // rebuilds the exact index for the new inputs.
            lastSignature = signature
            scheduleExactIndexBuild(
                signature: signature,
                subtitles: subtitles,
                metrics: buildMetrics,
                rebuildAction: action,
                approximateBuildElapsedMS: max(
                    0,
                    ProcessInfo.processInfo.systemUptime - approximateBuildStarted
                ) * 1_000
            )
        }

        if let lastContentOffsetY {
            let delta = contentOffsetY - lastContentOffsetY
            if delta > 0.5 {
                lastMovementDirection = .towardLaterRows
            } else if delta < -0.5 {
                lastMovementDirection = .towardEarlierRows
            }
        }
        lastContentOffsetY = contentOffsetY

        let range = SubtitleEditorViewportWindowPolicy.resolve(
            index: index,
            contentOffsetY: contentOffsetY,
            viewportHeight: viewportHeight,
            previousRange: retainedRange,
            isMovementSettled: isMovementSettled,
            lastMovementDirection: lastMovementDirection,
            requiredRowID: requiredRowID
        )
        retainedRange = range
        return SubtitleEditorViewportWindowResolution(
            range: range,
            topSpacerHeight: index.topSpacerHeight(for: range),
            bottomSpacerHeight: index.bottomSpacerHeight(for: range),
            contentHeight: index.contentHeight
        )
    }

    private func scheduleExactIndexBuild(
        signature: SubtitleEditorViewportIndexInvalidationPolicy.Signature,
        subtitles: [SubtitleSegment],
        metrics: SubtitleEditorViewportIndexBuildMetrics,
        rebuildAction: SubtitleEditorViewportIndexInvalidationPolicy.Action,
        approximateBuildElapsedMS: Double
    ) {
        let subtitlesRevision = signature.subtitlesRevision
        exactIndexBuildTask?.cancel()
        exactIndexBuildGeneration = exactIndexBuildGeneration == Int.max
            ? 1
            : exactIndexBuildGeneration + 1
        let generation = exactIndexBuildGeneration
        let started = ProcessInfo.processInfo.systemUptime
        let task = Task.detached(priority: .userInitiated) {
            // Geometry commonly settles twice while the project shell replaces
            // the browser. Debounce the exact all-row pass so the obsolete
            // width is cancelled before it consumes a core. Do not map the
            // complete subtitle document on the main actor before this gate:
            // an ㄴ-handle drag produced 75 schedules for 648 rows while only
            // 16 survived the debounce in the attached iPad log.
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else {
                return SubtitleEditorViewportIndexBuildResult(
                    rowOffsets: [],
                    rowIndexByID: [:]
                )
            }
            let items = subtitles.map {
                SubtitleEditorViewportIndexBuildItem(
                    id: $0.id,
                    text: $0.text,
                    isGap: $0.isGap
                )
            }
            AutomationLogger.shared.log(
                "subtitle_editor_viewport_index_background_started",
                fields: [
                    "subtitle_count": .int(items.count),
                    "subtitles_revision": .int(subtitlesRevision),
                    "approximate_build_elapsed_ms": .double(approximateBuildElapsedMS),
                    "rebuild_action": .string(
                        rebuildAction == .preserveInstalledIndexAndRebuild
                            ? "preserve_installed_rows"
                            : "approximate_swap"
                    ),
                    "mapping_actor": .string("detached_after_debounce"),
                    "status": .string("started")
                ]
            )
            return SubtitleEditorViewportIndexBuilder.build(
                items: items,
                metrics: metrics
            )
        }
        exactIndexBuildTask = task
        Task { @MainActor [weak self] in
            let result = await task.value
            guard let self,
                  !task.isCancelled,
                  self.exactIndexBuildGeneration == generation,
                  self.lastSignature?.subtitlesRevision == subtitlesRevision,
                  result.rowOffsets.count == subtitles.count + 1,
                  result.rowIndexByID.count == subtitles.count else {
                return
            }
            // Probe scope (measurement only): the install itself is O(1) swaps,
            // but `objectWillChange` schedules a full editor re-render. Naming
            // the block ties a mid-gesture install to this suspect in the
            // stall row (130 installs were observed in one 538 session).
            MainActorStallProbe.shared.beginScope("subtitle_editor_viewport_index_install")
            self.index = SubtitleEditorViewportIndex(
                rowOffsets: result.rowOffsets,
                rowIndexByID: result.rowIndexByID
            )
            self.retainedRange = nil
            self.exactIndexBuildTask = nil
            AutomationLogger.shared.log(
                "subtitle_editor_viewport_index_background_completed",
                fields: [
                    "subtitle_count": .int(subtitles.count),
                    "subtitles_revision": .int(subtitlesRevision),
                    "background_build_elapsed_ms": .double(
                        max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
                    ),
                    "status": .string("installed")
                ]
            )
            self.objectWillChange.send()
            MainActorStallProbe.shared.endScope("subtitle_editor_viewport_index_install")
        }
    }

    func verticalRange(for id: UUID) -> (minY: CGFloat, maxY: CGFloat)? {
        index.verticalRange(for: id)
    }

    func displayIndex(for id: UUID) -> Int {
        (index.rowIndexByID[id] ?? 0) + 1
    }

    deinit {
        exactIndexBuildTask?.cancel()
    }
}

private enum SubtitleEditorScrollCoordinateSpace {
    static let name = "subtitle-editor-scroll"
}

private struct SubtitleEditorScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct SubtitleEditorScrollbarView: UIViewRepresentable {
    let contentHeight: CGFloat
    let viewportHeight: CGFloat
    let contentOffsetY: CGFloat
    let scrollDriver: SubtitleEditorScrollDriver
    let onScrollRequest: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    func makeUIView(context: Context) -> ScrollbarTouchView {
        let view = ScrollbarTouchView()
        view.onScrollRequest = onScrollRequest
        view.scrollDriver = scrollDriver
        return view
    }

    func updateUIView(_ uiView: ScrollbarTouchView, context: Context) {
        uiView.contentHeight = contentHeight
        uiView.viewportHeight = viewportHeight
        uiView.contentOffsetY = contentOffsetY
        uiView.onScrollRequest = onScrollRequest
        uiView.scrollDriver = scrollDriver
        // The thumb is UIKit, so the theme has to be pushed in on every update
        // or it would keep whatever hue it was born with across theme switches.
        uiView.thumbColor = UIColor(editorInterfaceSettings.palette.infoAccentColor)
            .withAlphaComponent(editorInterfaceSettings.whiteModeEnabled ? 1 : 0.98)
        uiView.updateScrollbarAppearance()
    }

    final class ScrollbarTouchView: UIView {
        var contentHeight: CGFloat = 0
        var viewportHeight: CGFloat = 0
        var contentOffsetY: CGFloat = 0
        // Seeded from the process-wide mirror because init runs with no SwiftUI
        // environment; updateUIView overwrites it with the live palette.
        var thumbColor: UIColor = UIColor(EditorAccentThemeRuntime.currentTheme.infoAccent).withAlphaComponent(0.98) {
            didSet {
                guard thumbColor != oldValue else { return }
                thumbView.backgroundColor = thumbColor
            }
        }
        var onScrollRequest: ((CGFloat) -> Void)?
        var scrollDriver: SubtitleEditorScrollDriver? {
            didSet {
                scrollDriver?.onScrollOffsetChangedForScrollbar = { [weak self] offsetY in
                    guard let self else { return }
                    self.contentOffsetY = offsetY
                    self.updateScrollbarAppearance()
                }
            }
        }

        private let trackView = UIView()
        private let thumbView = UIView()
        private var activeThumbGrabOffsetY: CGFloat?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = true
            accessibilityIdentifier = "scrollbar.subtitle_editor"
            accessibilityLabel = "Subtitle editor scrollbar"
            accessibilityTraits = .adjustable
            backgroundColor = .clear
            clipsToBounds = false
            isMultipleTouchEnabled = false

            trackView.isUserInteractionEnabled = false
            trackView.backgroundColor = UIColor(
                red: 17 / 255,
                green: 24 / 255,
                blue: 28 / 255,
                alpha: SubtitleEditorPanelLayoutMetrics.scrollbarTrackOpacity
            )
            trackView.layer.cornerRadius = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth / 2
            trackView.layer.cornerCurve = .continuous
            addSubview(trackView)

            thumbView.isUserInteractionEnabled = false
            thumbView.backgroundColor = thumbColor
            thumbView.layer.cornerRadius = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth / 2
            thumbView.layer.cornerCurve = .continuous
            addSubview(thumbView)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            let touchCaptureWidth: CGFloat = 16
            return point.x >= bounds.width - touchCaptureWidth && point.y >= 0 && point.y <= bounds.height
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            updateScrollbarAppearance()
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            scrollDriver?.isScrollbarDragging = true
            beginTrackingTouches(touches)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            handleTouches(touches)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            handleTouches(touches)
            activeThumbGrabOffsetY = nil
            scrollDriver?.isScrollbarDragging = false
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            activeThumbGrabOffsetY = nil
            scrollDriver?.isScrollbarDragging = false
        }

        override func accessibilityIncrement() {
            let step = max(1, effectiveMaximumContentOffset * 0.1)
            onScrollRequest?(min(effectiveMaximumContentOffset, contentOffsetY + step))
        }

        override func accessibilityDecrement() {
            let step = max(1, effectiveMaximumContentOffset * 0.1)
            onScrollRequest?(max(0, contentOffsetY - step))
        }

        func updateScrollbarAppearance() {
            let height = effectiveViewportHeight
            let metrics = SubtitleEditorScrollbarMetrics.resolve(
                contentHeight: contentHeight,
                viewportHeight: height,
                contentOffsetY: contentOffsetY
            )
            let trackWidth = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth
            let trackX = max(0, bounds.width - trackWidth)
            trackView.frame = CGRect(x: trackX, y: 0, width: trackWidth, height: bounds.height)
            thumbView.frame = CGRect(
                x: trackX,
                y: metrics.thumbOffsetY,
                width: trackWidth,
                height: metrics.thumbHeight
            )

            let progress = effectiveMaximumContentOffset > 0
                ? min(max(0, contentOffsetY / effectiveMaximumContentOffset), 1)
                : 0
            accessibilityValue = "\(Int(progress * 100)) percent"
        }

        private var effectiveViewportHeight: CGFloat {
            max(1, max(viewportHeight, bounds.height))
        }

        private var effectiveMaximumContentOffset: CGFloat {
            max(0, contentHeight - effectiveViewportHeight)
        }

        private func handleTouches(_ touches: Set<UITouch>) {
            guard let touch = touches.first else {
                return
            }
            let location = touch.location(in: self)
            let metrics = SubtitleEditorScrollbarMetrics.resolve(
                contentHeight: contentHeight,
                viewportHeight: effectiveViewportHeight,
                contentOffsetY: contentOffsetY
            )
            let locationY = location.y
            let thumbGrabOffsetY = activeThumbGrabOffsetY ?? (metrics.thumbHeight / 2)
            let targetOffsetY = SubtitleEditorScrollbarMetrics.contentOffset(
                forThumbOffsetY: locationY - thumbGrabOffsetY,
                contentHeight: contentHeight,
                viewportHeight: effectiveViewportHeight
            )
            onScrollRequest?(targetOffsetY)
        }

        private func beginTrackingTouches(_ touches: Set<UITouch>) {
            guard let touch = touches.first else {
                return
            }
            let location = touch.location(in: self)
            if thumbView.frame.contains(location) {
                activeThumbGrabOffsetY = location.y - thumbView.frame.minY
            } else {
                activeThumbGrabOffsetY = nil
            }
            handleTouches(touches)
        }
    }
}

private final class SubtitleEditorScrollDriver {
    private static let movementSettleInterval: TimeInterval = 0.12
    weak var scrollView: UIScrollView?
    private var contentOffsetObservation: NSKeyValueObservation?
    private var onScrollOffsetChanged: ((CGFloat) -> Void)?
    private var onScrollMovementSettledChanged: ((Bool) -> Void)?
    private var lastNotifiedOffsetY: CGFloat?
    private var movementSettleTimer: Timer?
    private var isMovementSettled = true
    var onScrollOffsetChangedForScrollbar: ((CGFloat) -> Void)?
    var isScrollbarDragging: Bool = false

    var isManualScrollActive: Bool {
        if isScrollbarDragging { return true }
        guard let scrollView else { return false }
        return scrollView.isDragging || scrollView.isTracking || scrollView.isDecelerating
    }

    deinit {
        BackgroundAnalysisInteractionGate.shared.setActive(
            false,
            for: .scrub,
            source: "subtitle_editor_scroll"
        )
        contentOffsetObservation?.invalidate()
        movementSettleTimer?.invalidate()
    }

    func attach(scrollView: UIScrollView) {
        guard self.scrollView !== scrollView else {
            notifyCurrentContentOffset()
            return
        }
        // Sticky attachment: once the subtitle list's scroll view is bound,
        // the driver must never migrate to a different live scroll view.
        // Popup presentation (settings/STT/VAD/video-info all host their own
        // ScrollViews) can transiently steer the resolver's tree walk onto a
        // popup's scroll view; attaching it published that popup's offset 0,
        // reset the materialized row window to the document top and blanked
        // the visible rows until the next drag (owner 538 report). A new
        // scroll view is accepted only after the bound one dies with the
        // panel it belonged to.
        if let currentScrollView = self.scrollView,
           currentScrollView.window != nil,
           currentScrollView.bounds.height >= 20 {
            AutomationLogger.shared.log(
                "subtitle_editor_scroll_driver_foreign_attach_rejected",
                fields: [
                    "current_offset_y": .double(Double(currentScrollView.contentOffset.y)),
                    "foreign_offset_y": .double(Double(scrollView.contentOffset.y)),
                    "status": .string("rejected")
                ]
            )
            return
        }
        contentOffsetObservation?.invalidate()
        self.scrollView = scrollView
        contentOffsetObservation = scrollView.observe(\.contentOffset, options: [.initial, .new]) { [weak self] scrollView, _ in
            self?.notifyScrollOffset(max(0, scrollView.contentOffset.y))
        }
    }

    @discardableResult
    func scrollTo(y: CGFloat, animated: Bool = false) -> Bool {
        guard let scrollView else {
            return false
        }
        let maximumOffsetY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        let clampedTargetY = min(max(0, y), maximumOffsetY)
        scrollView.setContentOffset(CGPoint(x: 0, y: clampedTargetY), animated: animated)
        return true
    }

    func setOnScrollOffsetChanged(_ handler: @escaping (CGFloat) -> Void) {
        onScrollOffsetChanged = handler
        notifyCurrentContentOffset()
    }

    func setOnScrollMovementSettledChanged(_ handler: @escaping (Bool) -> Void) {
        onScrollMovementSettledChanged = handler
        handler(isMovementSettled)
    }

    private func notifyCurrentContentOffset() {
        guard let scrollView else {
            return
        }
        notifyScrollOffset(max(0, scrollView.contentOffset.y))
    }

    private func notifyScrollOffset(_ offsetY: CGFloat) {
        let notify: () -> Void = { [weak self] in
            self?.handleScrollOffset(offsetY)
        }
        if Thread.isMainThread {
            notify()
        } else {
            DispatchQueue.main.async(execute: notify)
        }
    }

    private func handleScrollOffset(_ offsetY: CGFloat) {
        let didMove = lastNotifiedOffsetY.map { abs($0 - offsetY) > 0.5 } ?? false
        lastNotifiedOffsetY = offsetY
        if didMove {
            setMovementSettled(false)
            armMovementSettleTimer()
        }
        onScrollOffsetChanged?(offsetY)
        onScrollOffsetChangedForScrollbar?(offsetY)
    }

    private func setMovementSettled(_ settled: Bool) {
        guard isMovementSettled != settled else { return }
        isMovementSettled = settled
        BackgroundAnalysisInteractionGate.shared.setActive(
            !settled,
            for: .scrub,
            source: "subtitle_editor_scroll"
        )
        onScrollMovementSettledChanged?(settled)
    }

    private func armMovementSettleTimer() {
        if movementSettleTimer == nil {
            let timer = Timer(timeInterval: 3_600, repeats: true) { [weak self] timer in
                timer.fireDate = .distantFuture
                self?.setMovementSettled(true)
            }
            timer.fireDate = .distantFuture
            RunLoop.main.add(timer, forMode: .common)
            movementSettleTimer = timer
        }
        movementSettleTimer?.fireDate = Date(
            timeIntervalSinceNow: Self.movementSettleInterval
        )
    }
}

private struct SubtitleEditorScrollViewResolver: UIViewRepresentable {
    let scrollDriver: SubtitleEditorScrollDriver
    let onScrollOffsetChanged: (CGFloat) -> Void
    let onScrollMovementSettledChanged: (Bool) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = ResolverView(frame: .zero)
        scrollDriver.setOnScrollOffsetChanged(onScrollOffsetChanged)
        scrollDriver.setOnScrollMovementSettledChanged(onScrollMovementSettledChanged)
        view.isUserInteractionEnabled = false
        view.onResolveScrollView = { scrollView in
            scrollDriver.attach(scrollView: scrollView)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let resolverView = uiView as? ResolverView else {
            return
        }
        scrollDriver.setOnScrollOffsetChanged(onScrollOffsetChanged)
        scrollDriver.setOnScrollMovementSettledChanged(onScrollMovementSettledChanged)
        resolverView.onResolveScrollView = { scrollView in
            scrollDriver.attach(scrollView: scrollView)
        }
        resolverView.resolveIfNeeded()
    }

    private final class ResolverView: UIView {
        var onResolveScrollView: ((UIScrollView) -> Void)?

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            resolveIfNeeded()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            resolveIfNeeded()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            resolveIfNeeded()
        }

        func resolveIfNeeded() {
            var currentView: UIView? = self
            while let candidate = currentView {
                if let scrollView = candidate as? UIScrollView,
                   isUsableSubtitleListScrollView(scrollView) {
                    onResolveScrollView?(scrollView)
                    return
                }
                if let scrollView = nearestUsableScrollView(in: candidate) {
                    onResolveScrollView?(scrollView)
                    return
                }
                currentView = candidate.superview
            }
        }

        private func nearestUsableScrollView(in root: UIView) -> UIScrollView? {
            var best: (scrollView: UIScrollView, score: CGFloat)?

            func visit(_ view: UIView, depth: Int) {
                if let scrollView = view as? UIScrollView,
                   isUsableSubtitleListScrollView(scrollView) {
                    let area = max(0, scrollView.bounds.width) * max(0, scrollView.bounds.height)
                    let score = area - CGFloat(depth) * 1_000
                    if best == nil || score > best!.score {
                        best = (scrollView, score)
                    }
                }
                for subview in view.subviews {
                    visit(subview, depth: depth + 1)
                }
            }

            visit(root, depth: 0)
            return best?.scrollView
        }

        private func isUsableSubtitleListScrollView(_ scrollView: UIScrollView) -> Bool {
            guard !(scrollView is UITextView) else { return false }
            return scrollView.bounds.height >= 20
        }
    }
}
