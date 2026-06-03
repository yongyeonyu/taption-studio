import Testing
@testable import Taption

struct TimelineRenderPerformanceTuningTests {
    @Test func subtitleSegmentDrawingGroupDefaultsToTwoDPath() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleSegmentDrawingGroup == false)
    }
}
