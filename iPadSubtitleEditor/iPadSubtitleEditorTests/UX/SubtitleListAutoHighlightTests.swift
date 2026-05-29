import Testing
@testable import iPadSubtitleEditor

struct SubtitleListAutoHighlightTests {
    @Test func autoScrollOnlyWhenActiveSubtitleChangesAndFollowIsAllowed() {
        let previous = UUID()
        let next = UUID()

        #expect(
            SubtitleListAutoHighlight.shouldAutoScroll(
                previousActiveID: previous,
                nextActiveID: next,
                allowsFollow: true
            ) == true
        )
        #expect(
            SubtitleListAutoHighlight.shouldAutoScroll(
                previousActiveID: next,
                nextActiveID: next,
                allowsFollow: true
            ) == false
        )
        #expect(
            SubtitleListAutoHighlight.shouldAutoScroll(
                previousActiveID: previous,
                nextActiveID: nil,
                allowsFollow: true
            ) == false
        )
    }

    @Test func autoScrollPausesWhileTextEditingOrPopupOwnsFocus() {
        #expect(
            SubtitleListAutoHighlight.shouldAutoScroll(
                previousActiveID: UUID(),
                nextActiveID: UUID(),
                allowsFollow: false
            ) == false
        )
    }

    @Test func rowAccessibilityValueExposesActiveAndOverlapStates() {
        #expect(SubtitleListAutoHighlight.rowAccessibilityValue(isActive: true, isOverlapping: false) == "active")
        #expect(SubtitleListAutoHighlight.rowAccessibilityValue(isActive: false, isOverlapping: true) == "overlap")
        #expect(SubtitleListAutoHighlight.rowAccessibilityValue(isActive: true, isOverlapping: true) == "active overlap")
        #expect(SubtitleListAutoHighlight.rowAccessibilityValue(isActive: false, isOverlapping: false) == "ok")
    }
}
