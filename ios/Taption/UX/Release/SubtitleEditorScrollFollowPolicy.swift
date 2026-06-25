import Foundation
import CoreGraphics

nonisolated enum SubtitleEditorSelectionFollowBehavior: Equatable, Sendable {
    case center
    case bottom
    case keepVisible(padding: CGFloat)
}

nonisolated enum SubtitleEditorScrollFollowSource: Equatable, Sendable {
    case none
    case globalCanvas
    case timelineTrackpad
    case historyEdit
    case editorSelection
    case keyboardNavigation
}

nonisolated struct SubtitleEditorVisibleTargetRequest: Equatable, Sendable {
    nonisolated enum Reason: Equatable, Sendable {
        case editingTimeline
        case editingSubtitleEditor
        case playbackTimelineSelection
        case selected
    }

    let id: UUID
    let reason: Reason
}

nonisolated enum SubtitleEditorScrollFollowPolicy {
    nonisolated static let trackpadKeepVisiblePadding: CGFloat = 18

    nonisolated static func visibleTarget(
        editingTimelineSubtitleID: UUID?,
        editingSubtitleEditorID: UUID?,
        selectedSubtitleID: UUID?,
        prefersPlaybackTimelineSelection: Bool = false
    ) -> SubtitleEditorVisibleTargetRequest? {
        if prefersPlaybackTimelineSelection,
           editingTimelineSubtitleID != nil,
           let selectedSubtitleID {
            return SubtitleEditorVisibleTargetRequest(
                id: selectedSubtitleID,
                reason: .playbackTimelineSelection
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

    nonisolated static func editingTargetToPreserveDuringPlaybackStart(
        editingTimelineSubtitleID: UUID?,
        editingSubtitleEditorID: UUID?
    ) -> UUID? {
        editingTimelineSubtitleID ?? editingSubtitleEditorID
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
        target: SubtitleEditorVisibleTargetRequest?,
        source: SubtitleEditorScrollFollowSource
    ) -> SubtitleEditorSelectionFollowBehavior {
        switch target?.reason {
        case .editingTimeline, .editingSubtitleEditor, .playbackTimelineSelection:
            return .bottom
        case .selected, .none:
            break
        }

        return selectionFollowBehavior(source: source)
    }

    nonisolated static func selectionFollowBehavior(
        source: SubtitleEditorScrollFollowSource
    ) -> SubtitleEditorSelectionFollowBehavior {
        switch source {
        case .timelineTrackpad, .keyboardNavigation:
            .keepVisible(padding: trackpadKeepVisiblePadding)
        case .none, .globalCanvas, .historyEdit, .editorSelection:
            .center
        }
    }

    nonisolated static func shouldAnimateSelectionFollow(
        source: SubtitleEditorScrollFollowSource,
        isPlaying: Bool = false
    ) -> Bool {
        guard !isPlaying else {
            return false
        }
        switch source {
        case .globalCanvas, .timelineTrackpad, .keyboardNavigation:
            return false
        case .none, .historyEdit, .editorSelection:
            return true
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
        case .none, .historyEdit, .editorSelection, .keyboardNavigation:
            return false
        }
    }

    nonisolated static func shouldPreserveEditingTargetDuringLiveTimelineNavigation(
        source: SubtitleEditorScrollFollowSource,
        isInlineFocusSuppressedDuringNavigation: Bool
    ) -> Bool {
        source == .globalCanvas && isInlineFocusSuppressedDuringNavigation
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
