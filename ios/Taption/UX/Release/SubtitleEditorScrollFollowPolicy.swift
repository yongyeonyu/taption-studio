import Foundation
import CoreGraphics

nonisolated enum SubtitleEditorSelectionFollowBehavior: Equatable, Sendable {
    case center
    case top(padding: CGFloat)
    case keepVisible(padding: CGFloat)
}

nonisolated enum SubtitleEditorScrollFollowSource: Equatable, Sendable {
    case none
    case globalCanvas
    case timelineTrackpad
    case playback
    case historyEdit
    case editorSelection
    case editingEntry
    case keyboardNavigation
    case boundaryJump
}

nonisolated struct SubtitleEditorVisibleTargetRequest: Equatable, Sendable {
    nonisolated enum Reason: Equatable, Sendable {
        case editingTimeline
        case editingSubtitleEditor
        case playback
        case selected
    }

    let id: UUID
    let reason: Reason
}

/// Resolves editor-panel selection/scroll ownership after playback-boundary
/// updates move to the leaf visual bus. The root parameters intentionally stay
/// frozen between boundaries, so once a bus override exists they must not keep
/// an older row selected or win visible-target precedence.
nonisolated enum SubtitleEditorPlaybackBusFollowPolicy {
    static func renderedSelectedSubtitleID(
        parameterSelectedSubtitleID: UUID?,
        effectiveActiveSubtitleID: UUID?,
        hasBusOverride: Bool
    ) -> UUID? {
        hasBusOverride ? effectiveActiveSubtitleID : parameterSelectedSubtitleID
    }

    static func blocksActiveAutoScroll(
        parameterSelectedSubtitleID: UUID?,
        hasBusOverride: Bool
    ) -> Bool {
        !hasBusOverride && parameterSelectedSubtitleID != nil
    }

    static func visibleTargetID(
        requestedVisibleTargetID: UUID?,
        parameterSelectedSubtitleID: UUID?,
        effectiveActiveSubtitleID: UUID?,
        hasBusOverride: Bool
    ) -> UUID? {
        if hasBusOverride {
            return effectiveActiveSubtitleID
        }
        return requestedVisibleTargetID
            ?? parameterSelectedSubtitleID
            ?? effectiveActiveSubtitleID
    }
}

/// Selection-paint ownership for the subtitle editor during playback.
///
/// Ordinary playback keeps the editor free of selection chrome. A live
/// editing session is different: playback temporarily hides only the caret,
/// while the subtitle under the playhead remains the active editing context.
/// This applies equally to software-keyboard and hardware-keyboard (F2)
/// sessions, so the panel paints the playback row and the user can see which
/// subtitle will reacquire the caret on pause.
nonisolated enum SubtitleEditorPlaybackHighlightPolicy {
    static func showsSelectionChrome(
        isPlaying: Bool,
        hasActiveEditingSession: Bool
    ) -> Bool {
        true
    }
}

nonisolated enum SubtitleEditorScrollFollowPolicy {
    nonisolated static let trackpadKeepVisiblePadding: CGFloat = 18
    nonisolated static let editingTopPadding: CGFloat = 0

    nonisolated static func visibleTarget(
        editingTimelineSubtitleID: UUID?,
        editingSubtitleEditorID: UUID?,
        selectedSubtitleID: UUID?,
        playbackSubtitleID: UUID? = nil
    ) -> SubtitleEditorVisibleTargetRequest? {
        // Playback owns the editor viewport even while a text surface remains
        // active. This keeps the currently spoken row pinned at center instead
        // of letting stale edit selection pull the list away from the playhead.
        if let playbackSubtitleID {
            return SubtitleEditorVisibleTargetRequest(
                id: playbackSubtitleID,
                reason: .playback
            )
        }

        if let editingTimelineSubtitleID {
            return SubtitleEditorVisibleTargetRequest(
                id: editingTimelineSubtitleID,
                reason: .editingTimeline
            )
        }

        if let editingSubtitleEditorID {
            return SubtitleEditorVisibleTargetRequest(
                id: editingSubtitleEditorID,
                reason: .editingSubtitleEditor
            )
        }

        if let selectedSubtitleID {
            return SubtitleEditorVisibleTargetRequest(
                id: selectedSubtitleID,
                reason: .selected
            )
        }

        return nil
    }

    nonisolated static func shouldFollowNavigationFrame(
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        isManualScrollActive: Bool,
        source: SubtitleEditorScrollFollowSource,
        usesRetainedScrubTranscript: Bool = false
    ) -> Bool {
        guard selectedSubtitleID != nil || activeSubtitleID != nil else {
            return false
        }
        if usesRetainedScrubTranscript,
           source == .globalCanvas || source == .timelineTrackpad {
            // The normal-mode scrub surface is a retained transcript. Moving
            // the virtualized UIScrollView on every navigation frame would
            // both let the highlight escape the viewport between boundaries
            // and reintroduce the measured subtitle-editor hitch.
            return false
        }
        if source == .globalCanvas {
            return true
        }
        return !isManualScrollActive
    }

    nonisolated static func selectionFollowBehavior(
        source: SubtitleEditorScrollFollowSource,
        targetReason: SubtitleEditorVisibleTargetRequest.Reason? = nil
    ) -> SubtitleEditorSelectionFollowBehavior {
        // IMPORTANT!! Edit mode owns the same fixed editor-frame center as
        // normal navigation. Entry, direct selection, keyboard navigation,
        // playback and drag must never hand the active row to another Y anchor.
        if targetReason == .editingTimeline
            || targetReason == .editingSubtitleEditor {
            return .center
        }
        if source == .timelineTrackpad {
            return .center
        }
        return switch source {
        case .keyboardNavigation:
            .keepVisible(padding: trackpadKeepVisiblePadding)
        case .none, .globalCanvas, .timelineTrackpad, .playback,
                .historyEdit, .editorSelection,
                .editingEntry, .boundaryJump:
            .center
        }
    }

    nonisolated static func shouldAnimateSelectionFollow(
        source: SubtitleEditorScrollFollowSource
    ) -> Bool {
        switch source {
        case .globalCanvas, .timelineTrackpad, .playback, .editingEntry,
                .keyboardNavigation, .boundaryJump:
            false
        case .none, .historyEdit, .editorSelection:
            true
        }
    }

    nonisolated static func shouldSuppressTextTransferForTimelineSelection(
        source: SubtitleEditorScrollFollowSource,
        hasNavigationFocusFrame: Bool,
        isInlineFocusSuppressedDuringNavigation: Bool,
        isWithinNavigationSuppressionWindow: Bool
    ) -> Bool {
        guard isWithinNavigationSuppressionWindow else {
            return false
        }
        if hasNavigationFocusFrame && !isInlineFocusSuppressedDuringNavigation {
            return false
        }
        switch source {
        case .globalCanvas, .timelineTrackpad:
            return true
        case .none, .playback, .historyEdit, .editorSelection, .editingEntry,
                .keyboardNavigation, .boundaryJump:
            return false
        }
    }

    nonisolated static func topTargetOffset(
        rowMinY: CGFloat,
        padding: CGFloat
    ) -> CGFloat {
        max(0, rowMinY - max(0, padding))
    }

    nonisolated static func keepVisibleTargetOffset(
        rowMinY: CGFloat,
        rowMaxY: CGFloat,
        currentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        padding: CGFloat
    ) -> CGFloat? {
        guard viewportHeight > 0 else {
            return nil
        }

        let currentTop = max(0, currentOffsetY)
        let currentBottom = currentTop + viewportHeight
        let minVisibleY = currentTop + max(0, padding)
        let maxVisibleY = currentBottom - max(0, padding)

        if rowMinY < minVisibleY {
            return max(0, rowMinY - padding)
        }

        if rowMaxY > maxVisibleY {
            return max(0, rowMaxY + padding - viewportHeight)
        }

        return nil
    }
}

/// Every visual input consumed by the retained normal-mode scrub transcript.
///
/// IMPORTANT!! The retained UIKit transcript temporarily covers the shipping
/// SwiftUI rows during timeline drag. Its cached row presentations must be
/// rebuilt whenever warning, dirty-state, marker, speaker or palette truth
/// changes; otherwise drag can reveal an older UI that disappears on release.
struct SubtitleEditorScrubTranscriptVisualStateKey:
    Equatable,
    Sendable {
    let overlappingSubtitleIDs: Set<UUID>
    let subtitleLintFindings: [UUID: [SubtitleLintFinding]]
    let lowConfidenceSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let timelineMarkerFrames: [Int]
    let timelineMarkersFPS: Double
    let interfaceSettings: EditorInterfaceSettings
    let showsSpeakerIcon: Bool
}

/// Center-follow geometry for the retained normal-mode scrub transcript.
/// The collection owns every surrounding row, so changing the active subtitle
/// translates one continuous transcript instead of replacing a synthetic
/// center row. First/last-row section insets make the same calculation valid at
/// both document boundaries.
nonisolated enum SubtitleEditorScrubTranscriptFollowPolicy {
    /// Allows the root SwiftUI list one update turn to install its final
    /// centered offset before the retained scrub transcript stands down.
    static let finalHandoffDelay: TimeInterval = 0.05

    static func centeredContentOffset(
        rowCenterY: CGFloat,
        contentHeight: CGFloat,
        viewportHeight: CGFloat
    ) -> CGFloat {
        let resolvedViewportHeight = max(0, viewportHeight)
        let maximumOffset = max(0, contentHeight - resolvedViewportHeight)
        return min(
            max(0, rowCenterY - resolvedViewportHeight / 2),
            maximumOffset
        )
    }

    /// The final project frame can remain inside the already-selected subtitle,
    /// so selection identity alone cannot trigger the shipping list's
    /// `onChange` follow path. Return an explicit final center target in both
    /// normal and edit mode; normal mode hands off from the retained transcript,
    /// while edit mode settles its live list through the same center anchor.
    static func finalShippingListHandoffTargetID(
        isTimelineScrub: Bool,
        isFinal: Bool,
        activeSubtitleID: UUID?,
        activeSubtitleSegmentID: UUID?
    ) -> UUID? {
        guard isTimelineScrub,
              isFinal else {
            return nil
        }
        return activeSubtitleID ?? activeSubtitleSegmentID
    }

    static func drawsSelectionChrome(isGap: Bool) -> Bool {
        !isGap
    }

    @MainActor
    static func selectionChromeFrame(in rowBounds: CGRect) -> CGRect {
        let leftInset =
            SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset
        let rightInset =
            SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset
            + SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
        let verticalInset =
            SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset
        return CGRect(
            x: rowBounds.minX + leftInset,
            y: rowBounds.minY + verticalInset,
            width: max(0, rowBounds.width - leftInset - rightInset),
            height: max(0, rowBounds.height - verticalInset * 2)
        )
    }

}
