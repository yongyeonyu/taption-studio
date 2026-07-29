import Testing
@testable import Taption

struct SubtitleLearningFeatureTests {
    /// 2026-07-29 owner release decision: the translation / subtitle-learning
    /// surface ships enabled. `SubtitleLearningFeature.isEnabled` is the single
    /// owner-controlled release switch for every entry point (Settings row,
    /// sheet binding, popup route, translate/spell special buttons); this test
    /// pins the shipped state so an accidental re-disable fails loudly.
    @Test func subtitleLearningSurfaceShipsEnabled() {
        #expect(SubtitleLearningFeature.isEnabled == true)
    }

    /// With the feature enabled the presentation gate is a pure passthrough:
    /// a user request opens the surface, no request keeps it closed.
    @Test func presentationGatePassesThroughWhenEnabled() {
        #expect(SubtitleLearningFeature.allowsPresentation(false) == false)
        #expect(SubtitleLearningFeature.allowsPresentation(true) == true)
    }
}
