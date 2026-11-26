enum SubtitleEditorRowTextRole: String, Equatable, Sendable {
    case base
    case silenceTimeTag
    case overlap
    case unsavedTiming
    case unsavedText
    case recognizedVoiceInputText
    /// JAM1125A01: a line with the jamo typing effect (green in the editor).
    case typingEffect
}

enum SubtitleEditorRowSelectionChromeRole: String, Equatable, Sendable {
    case none
    case selected
    case overlapDimmed
    case overlapSelected
}

enum SubtitleEditorRowColorPolicy {
    static func primaryContentRole(
        isTimingOverlapping: Bool
    ) -> SubtitleEditorRowTextRole {
        isTimingOverlapping ? .overlap : .base
    }

    static func timeTagRole(
        isTimingOverlapping: Bool,
        hasUnsavedTimingChange: Bool,
        isGap: Bool = false
    ) -> SubtitleEditorRowTextRole {
        if isTimingOverlapping {
            return .overlap
        }
        if hasUnsavedTimingChange {
            return .unsavedTiming
        }
        if isGap {
            return .silenceTimeTag
        }
        return .base
    }

    static func subtitleTextRole(
        isTimingOverlapping: Bool,
        hasUnsavedTextChange: Bool,
        hasRecognizedVoiceInputText: Bool = false,
        hasTypingEffect: Bool = false
    ) -> SubtitleEditorRowTextRole {
        if isTimingOverlapping {
            return .overlap
        }
        if hasUnsavedTextChange, hasRecognizedVoiceInputText {
            return .recognizedVoiceInputText
        }
        if hasUnsavedTextChange {
            return .unsavedText
        }
        // The overlap and unsaved colors carry more urgent meaning, so the
        // typing-effect green shows only on an otherwise plain line.
        if hasTypingEffect {
            return .typingEffect
        }
        return .base
    }

    static func selectionChromeRole(
        isActive: Bool,
        isSelected: Bool,
        isTimingOverlapping: Bool
    ) -> SubtitleEditorRowSelectionChromeRole {
        if isTimingOverlapping {
            return isSelected ? .overlapSelected : .overlapDimmed
        }
        return isActive ? .selected : .none
    }
}
