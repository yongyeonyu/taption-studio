import Testing
@testable import Taption

struct TaptionTimelineFillerTests {
    @Test func noOverflowKeepsTheEmptyState() {
        let plan = TaptionTimelineFillerPlanner.extensionPlan(
            existing: .empty,
            currentTimelineEndFrame: 300,
            requestedMinimumSubtitleStartFrame: 10,
            requestedMaximumSubtitleEndFrame: 290,
            fps: 30,
            canvasWidth: 1920,
            canvasHeight: 1080
        )

        #expect(plan.state == .empty)
        #expect(!plan.didChangeTimeline)
    }

    @Test func frontOverflowCreatesOneStableLeadingClip() throws {
        let plan = TaptionTimelineFillerPlanner.extensionPlan(
            existing: .empty,
            currentTimelineEndFrame: 300,
            requestedMinimumSubtitleStartFrame: -12,
            requestedMaximumSubtitleEndFrame: 250,
            fps: 29.97,
            canvasWidth: 1080,
            canvasHeight: 1920
        )
        let leading = try #require(plan.state.leading)

        #expect(plan.leadingTranslationFrames == 12)
        #expect(plan.trailingExtensionFrames == 0)
        #expect(leading.id == TaptionTimelineFillerClip.leadingID)
        #expect(leading.startFrame == 0)
        #expect(leading.endFrame == 12)
        #expect(leading.fpsMilliframe == 29_970)
        #expect(leading.canvasWidth == 1080)
        #expect(leading.canvasHeight == 1920)
    }

    @Test func tailOverflowCreatesOneStableTrailingClip() throws {
        let plan = TaptionTimelineFillerPlanner.extensionPlan(
            existing: .empty,
            currentTimelineEndFrame: 300,
            requestedMinimumSubtitleStartFrame: 10,
            requestedMaximumSubtitleEndFrame: 327,
            fps: 30,
            canvasWidth: 1920,
            canvasHeight: 1080
        )
        let trailing = try #require(plan.state.trailing)

        #expect(plan.leadingTranslationFrames == 0)
        #expect(plan.trailingExtensionFrames == 27)
        #expect(trailing.id == TaptionTimelineFillerClip.trailingID)
        #expect(trailing.startFrame == 300)
        #expect(trailing.endFrame == 327)
    }

    @Test func frontAndTailOverflowExtendExistingEdgesWithoutDuplicatingIDs() throws {
        let existing = TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .leading,
                startFrame: 0,
                endFrame: 8,
                fps: 30,
                canvasWidth: 1920,
                canvasHeight: 1080
            ),
            TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: 300,
                endFrame: 310,
                fps: 30,
                canvasWidth: 1920,
                canvasHeight: 1080
            )
        ])
        let plan = TaptionTimelineFillerPlanner.extensionPlan(
            existing: existing,
            currentTimelineEndFrame: 310,
            requestedMinimumSubtitleStartFrame: -5,
            requestedMaximumSubtitleEndFrame: 325,
            fps: 30,
            canvasWidth: 1920,
            canvasHeight: 1080
        )
        let leading = try #require(plan.state.leading)
        let trailing = try #require(plan.state.trailing)

        #expect(plan.state.clips.count == 2)
        #expect(Set(plan.state.clips.map(\.id)).count == 2)
        #expect(leading.startFrame == 0)
        #expect(leading.endFrame == 13)
        #expect(trailing.startFrame == 305)
        #expect(trailing.endFrame == 330)
        #expect(plan.leadingTranslationFrames == 5)
        #expect(plan.trailingExtensionFrames == 15)
    }

    @Test func stateRoundTripsExactlyAndDropsZeroLengthDuplicates() throws {
        let state = TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .leading,
                startFrame: 0,
                endFrame: 0,
                fps: 30,
                canvasWidth: 1920,
                canvasHeight: 1080
            ),
            TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: 90,
                endFrame: 120,
                fps: 30,
                canvasWidth: 1920,
                canvasHeight: 1080
            )
        ])
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(TaptionTimelineFillerState.self, from: data)

        #expect(decoded == state)
        #expect(decoded.clips.count == 1)
        #expect(decoded.trailing?.frameCount == 30)
    }
}
