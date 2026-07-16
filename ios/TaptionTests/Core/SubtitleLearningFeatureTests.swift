import Testing
@testable import Taption

struct SubtitleLearningFeatureTests {
    @Test func subtitleLearningSurfaceStaysDisabled() {
        #expect(SubtitleLearningFeature.isEnabled == false)
    }
}
