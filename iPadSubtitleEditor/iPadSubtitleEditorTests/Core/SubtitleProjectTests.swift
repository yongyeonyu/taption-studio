import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct SubtitleProjectTests {
    @Test func createsEmptyProjectState() {
        let project = SubtitleProject(title: "Draft")

        #expect(project.title == "Draft")
        #expect(project.mediaAsset == nil)
        #expect(project.subtitles.isEmpty)
        #expect(project.timelineState == .empty)
        #expect(project.isEmpty)
    }

    @Test func buildsMediaAssetAndTimelineState() {
        let asset = MediaAsset.video(
            url: URL(fileURLWithPath: "/tmp/sample.mp4"),
            displayName: "sample.mp4",
            duration: 123.4,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
        let timeline = TimelineState(
            playheadTime: 12.5,
            visibleStartTime: 10,
            visibleDuration: 60,
            zoomScale: 1.5,
            selectedSegmentIDs: [UUID(uuidString: "11111111-2222-3333-4444-555555555555") ?? UUID()]
        )
        let project = SubtitleProject(
            title: "Sample",
            mediaAsset: asset,
            subtitles: SubtitleSegment.examples,
            timelineState: timeline
        )

        #expect(asset.kind == .video)
        #expect(asset.displayName == "sample.mp4")
        #expect(asset.duration == 123.4)
        #expect(asset.sourceSize == CGSize(width: 1920, height: 1080))
        #expect(timeline.hasSelection)
        #expect(project.isEmpty == false)
        #expect(project.subtitles.count == SubtitleSegment.examples.count)
    }
}
