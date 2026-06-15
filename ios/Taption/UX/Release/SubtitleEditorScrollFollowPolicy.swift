import Foundation
import CoreGraphics

enum SubtitleEditorSelectionFollowBehavior: Equatable, Sendable {
    case center
    case keepVisible(padding: CGFloat)
}

enum SubtitleEditorScrollFollowSource: Equatable, Sendable {
    case none
    case globalCanvas
    case timelineTrackpad
    case historyEdit
    case editorSelection
    case keyboardNavigation
}

struct SubtitleEditorVisibleTargetRequest: Equatable, Sendable {
    enum Reason: Equatable, Sendable {
        case editingTimeline
        case editingSubtitleEditor
        case selected
    }

    let id: UUID
    let reason: Reason
}

enum SubtitleEditorScrollFollowPolicy {
    static let trackpadKeepVisiblePadding: CGFloat = 18

    static func visibleTarget(
        editingTimelineSubtitleID: UUID?,
        editingSubtitleEditorID: UUID?,
        selectedSubtitleID: UUID?
    ) -> SubtitleEditorVisibleTargetRequest? {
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

    static func shouldFollowNavigationFrame(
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

    static func selectionFollowBehavior(
        source: SubtitleEditorScrollFollowSource
    ) -> SubtitleEditorSelectionFollowBehavior {
        switch source {
        case .timelineTrackpad, .keyboardNavigation:
            .keepVisible(padding: trackpadKeepVisiblePadding)
        case .none, .globalCanvas, .historyEdit, .editorSelection:
            .center
        }
    }

    static func shouldAnimateSelectionFollow(
        source: SubtitleEditorScrollFollowSource
    ) -> Bool {
        switch source {
        case .globalCanvas, .timelineTrackpad, .keyboardNavigation:
            false
        case .none, .historyEdit, .editorSelection:
            true
        }
    }

    static func keepVisibleTargetOffset(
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
