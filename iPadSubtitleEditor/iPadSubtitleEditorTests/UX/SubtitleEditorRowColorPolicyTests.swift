import Testing

@testable import iPadSubtitleEditor

struct SubtitleEditorRowColorPolicyTests {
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
                hasUnsavedTimingChange: false
            ) == .base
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
                hasUnsavedTimingChange: true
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
