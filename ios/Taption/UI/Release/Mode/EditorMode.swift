import Foundation

nonisolated public enum EditorEditingSurface: Equatable {
    case timeline
    case subtitleEditor
}

nonisolated public enum EditorEditingFocusState: Equatable {
    case pendingAcquisition
    case focused
    case transferring
    case keyboardRetained
}

nonisolated public struct EditorEditingSession: Equatable {
    // Keep the edit-session truth in one value so focus transfer and keyboard
    // retention do not drift into separate booleans again.
    public let selectedSegmentID: UUID
    public let targetSegmentID: UUID
    public let surface: EditorEditingSurface
    public let focusState: EditorEditingFocusState
    public let isKeyboardNavigationActive: Bool

    public init(
        selectedSegmentID: UUID,
        targetSegmentID: UUID,
        surface: EditorEditingSurface,
        focusState: EditorEditingFocusState,
        isKeyboardNavigationActive: Bool = false
    ) {
        self.selectedSegmentID = selectedSegmentID
        self.targetSegmentID = targetSegmentID
        self.surface = surface
        self.focusState = focusState
        self.isKeyboardNavigationActive = isKeyboardNavigationActive
    }

    public func updatingSelectedSegmentID(_ selectedSegmentID: UUID) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: isKeyboardNavigationActive
        )
    }

    public func updatingTargetSegmentID(_ targetSegmentID: UUID) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: isKeyboardNavigationActive
        )
    }

    public func updatingFocusState(_ focusState: EditorEditingFocusState) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: isKeyboardNavigationActive
        )
    }

    public func updatingKeyboardNavigation(active: Bool) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: active
        )
    }
}

nonisolated public enum EditorMode: Equatable {
    case normal(selectedID: UUID?)
    case editing(EditorEditingSession)

    public static func editingTimeline(
        segmentID: UUID,
        selectedID: UUID? = nil,
        focusState: EditorEditingFocusState = .pendingAcquisition,
        isKeyboardNavigationActive: Bool = false
    ) -> Self {
        .editing(
            EditorEditingSession(
                selectedSegmentID: selectedID ?? segmentID,
                targetSegmentID: segmentID,
                surface: .timeline,
                focusState: focusState,
                isKeyboardNavigationActive: isKeyboardNavigationActive
            )
        )
    }

    public static func editingSubtitleEditor(
        segmentID: UUID,
        selectedID: UUID? = nil,
        focusState: EditorEditingFocusState = .pendingAcquisition,
        isKeyboardNavigationActive: Bool = false
    ) -> Self {
        .editing(
            EditorEditingSession(
                selectedSegmentID: selectedID ?? segmentID,
                targetSegmentID: segmentID,
                surface: .subtitleEditor,
                focusState: focusState,
                isKeyboardNavigationActive: isKeyboardNavigationActive
            )
        )
    }

    public var isEditing: Bool {
        switch self {
        case .normal:
            return false
        case .editing:
            return true
        }
    }

    public var selectedSubtitleID: UUID? {
        switch self {
        case .normal(let id):
            return id
        case .editing(let session):
            return session.selectedSegmentID
        }
    }

    public var editingSubtitleEditorID: UUID? {
        guard case .editing(let session) = self,
              session.surface == .subtitleEditor else {
            return nil
        }
        return session.targetSegmentID
    }

    public var editingTimelineSubtitleID: UUID? {
        if case .editing(let session) = self,
           session.surface == .timeline {
            return session.targetSegmentID
        }
        return nil
    }

    public var isSubtitleEditorTextFocused: Bool {
        guard case .editing(let session) = self,
              session.surface == .subtitleEditor else {
            return false
        }
        return session.focusState == .focused
    }

    public var isTimelineSubtitleTextFocused: Bool {
        if case .editing(let session) = self,
           session.surface == .timeline {
            return session.focusState == .focused
        }
        return false
    }

    public var activeEditingSession: EditorEditingSession? {
        guard case .editing(let session) = self else {
            return nil
        }
        return session
    }

    public func updatingSelectedSubtitleID(_ selectedSubtitleID: UUID?) -> Self {
        guard let selectedSubtitleID else {
            return self
        }
        switch self {
        case .normal:
            return .normal(selectedID: selectedSubtitleID)
        case .editing(let session):
            return .editing(session.updatingSelectedSegmentID(selectedSubtitleID))
        }
    }

    public func updatingEditingTarget(
        _ segmentID: UUID,
        focusState: EditorEditingFocusState? = nil
    ) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        let updatedSession = session
            .updatingTargetSegmentID(segmentID)
            .updatingSelectedSegmentID(segmentID)
        if let focusState {
            return .editing(updatedSession.updatingFocusState(focusState))
        }
        return .editing(updatedSession)
    }

    public func updatingFocusState(_ focusState: EditorEditingFocusState) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        return .editing(session.updatingFocusState(focusState))
    }

    public func updatingKeyboardNavigation(active: Bool) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        return .editing(session.updatingKeyboardNavigation(active: active))
    }

    public func updatingPlaybackVisualSelection(
        _ selectedSubtitleID: UUID,
        isKeyboardNavigationActive: Bool
    ) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        return .editing(
            session
                .updatingSelectedSegmentID(selectedSubtitleID)
                .updatingFocusState(.keyboardRetained)
                .updatingKeyboardNavigation(active: isKeyboardNavigationActive)
        )
    }
}

extension EditorMode {
    var keyboardShortcutDiagnosticsDescription: String {
        switch self {
        case .normal:
            return "normal"
        case .editing(let session):
            let surface: String
            switch session.surface {
            case .timeline:
                surface = "editing_timeline"
            case .subtitleEditor:
                surface = "editing_subtitle_editor"
            }
            return [
                surface,
                "focus=\(session.focusState)",
                "keyboard_navigation=\(session.isKeyboardNavigationActive ? 1 : 0)"
            ].joined(separator: "|")
        }
    }
}
