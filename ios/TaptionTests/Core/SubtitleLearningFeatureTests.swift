import Testing
@testable import Taption

/// Owner-directed disable (2026-07-16): the Subtitle Learning surface is hidden
/// pending a menu-window UI unification pass. This tripwire keeps the kill-switch
/// off and documents the intentional product state — whoever re-enables the
/// feature updates this alongside flipping the flag.
struct SubtitleLearningFeatureTests {
    @Test func subtitleLearningSurfaceStaysDisabled() {
        #expect(SubtitleLearningFeature.isEnabled == false)
    }
}
