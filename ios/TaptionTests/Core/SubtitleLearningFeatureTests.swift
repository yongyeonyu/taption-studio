import Testing
@testable import Taption

struct SubtitleLearningFeatureTests {
    @Test func subtitleLearningSurfaceStaysDisabled() {
        #expect(SubtitleLearningFeature.isEnabled == false)
        #expect(SubtitleLearningFeature.allowsPresentation(false) == false)
        #expect(SubtitleLearningFeature.allowsPresentation(true) == false)
    }
}
