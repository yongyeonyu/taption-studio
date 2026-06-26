import Testing
@testable import Taption

struct TimelineRenderPerformanceTuningTests {
    @Test func subtitleSegmentDrawingGroupDefaultsToTwoDPath() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleSegmentDrawingGroup == false)
    }

    @Test func subtitleStaticRenderDiagnosticsDefaultsToEnabledLowFrequencyProof() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleStaticRenderDiagnosticsLogging)
    }
}
