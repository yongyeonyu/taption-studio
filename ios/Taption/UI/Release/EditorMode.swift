import Foundation

public enum EditorMode: Equatable {
    case normal(selectedID: UUID?)
    case editingTimeline(segmentID: UUID)

    public var isEditing: Bool {
        switch self {
        case .normal:
            return false
        case .editingTimeline:
            return true
        }
    }

    public var selectedSubtitleID: UUID? {
        switch self {
        case .normal(let id):
            return id
        case .editingTimeline(let id):
            return id
        }
    }

    public var editingSubtitleEditorID: UUID? {
        nil
    }

    public var editingTimelineSubtitleID: UUID? {
        if case .editingTimeline(let id) = self {
            return id
        }
        return nil
    }

    public var isSubtitleEditorTextFocused: Bool {
        false
    }

    public var isTimelineSubtitleTextFocused: Bool {
        if case .editingTimeline = self {
            return true
        }
        return false
    }
}
