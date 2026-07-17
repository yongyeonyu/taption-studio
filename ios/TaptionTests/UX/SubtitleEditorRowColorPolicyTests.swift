import Testing

@testable import Taption

struct SubtitleEditorRowColorPolicyTests {
    @Test func rowWarningStaysCompactImmediatelyBeforeDeleteControl() {
        #expect(SubtitleEditorRowWarningPresentation.iconPointSize == 9)
        #expect(SubtitleEditorRowWarningPresentation.reservedWidth == 14)
    }

    @Test
    func selectedRowKeepsPrimaryContentInBaseColor() {
        #expect(
            SubtitleEditorRowColorPolicy.primaryContentRole(
                isTimingOverlapping: false
            ) == .base
        )
    }

    @Test
    func selectedRowTimeTagsStayBaseWithoutUnsavedTimingChange() {
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: false,
                hasUnsavedTimingChange: false,
                isGap: false
            ) == .base
        )
    }

    @Test
    func silenceRowTimeTagsUseDarkerSilenceRoleOnlyInNormalState() {
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: false,
                hasUnsavedTimingChange: false,
                isGap: true
            ) == .silenceTimeTag
        )
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: false,
                hasUnsavedTimingChange: true,
                isGap: true
            ) == .unsavedTiming
        )
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: true,
                hasUnsavedTimingChange: false,
                isGap: true
            ) == .overlap
        )
    }

    @Test
    func selectedRowSubtitleTextStaysBaseWithoutUnsavedTextChange() {
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: false,
                hasUnsavedTextChange: false
            ) == .base
        )
    }

    @Test
    func recognizedVoiceInputTextUsesRecognizedRoleInsteadOfUnsavedYellow() {
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: false,
                hasUnsavedTextChange: true,
                hasRecognizedVoiceInputText: true
            ) == .recognizedVoiceInputText
        )
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: false,
                hasUnsavedTextChange: true,
                hasRecognizedVoiceInputText: false
            ) == .unsavedText
        )
    }

    @Test
    func selectedRowKeepsSelectionChrome() {
        #expect(
            SubtitleEditorRowColorPolicy.selectionChromeRole(
                isActive: true,
                isSelected: true,
                isTimingOverlapping: false
            ) == .selected
        )
    }

    @Test
    func overlapStillOverridesSelectionTextAndChrome() {
        #expect(
            SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: true,
                hasUnsavedTimingChange: true,
                isGap: false
            ) == .overlap
        )
        #expect(
            SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: true,
                hasUnsavedTextChange: true
            ) == .overlap
        )
        #expect(
            SubtitleEditorRowColorPolicy.selectionChromeRole(
                isActive: true,
                isSelected: true,
                isTimingOverlapping: true
            ) == .overlapSelected
        )
        #expect(
            SubtitleEditorRowColorPolicy.selectionChromeRole(
                isActive: false,
                isSelected: false,
                isTimingOverlapping: true
            ) == .overlapDimmed
        )
    }
}
