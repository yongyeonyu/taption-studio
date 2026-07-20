import Foundation
import CoreGraphics

nonisolated enum SubtitleEditorSelectionFollowBehavior: Equatable, Sendable {
    case center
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
        source: SubtitleEditorScrollFollowSource
    ) -> Bool {
        guard selectedSubtitleID != nil || activeSubtitleID != nil else {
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
        if source == .timelineTrackpad,
           targetReason == .editingTimeline || targetReason == .editingSubtitleEditor {
            return .center
        }
        return switch source {
        case .timelineTrackpad, .keyboardNavigation:
            .keepVisible(padding: trackpadKeepVisiblePadding)
        case .none, .globalCanvas, .playback, .historyEdit, .editorSelection,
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
