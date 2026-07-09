import Foundation
import Testing
@testable import Taption

struct NLESubtitleClipSyncTests {
    private typealias Clip = NLESubtitleClipSync.Clip
    private typealias Anchor = NLESubtitleClipSync.SubtitleAnchor

    @Test func owningClipIsTheOneContainingTheStartFrame() {
        let clips = [
            Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 0, sourceEndFrameExclusive: 100),
            Clip(id: "b", timelineStartFrame: 100, sourceStartFrame: 100, sourceEndFrameExclusive: 200)
        ]
        #expect(NLESubtitleClipSync.owningClip(
            for: Anchor(id: "s", sourceStartFrame: 120, sourceEndFrameExclusive: 130), clips: clips)?.id == "b")
        #expect(NLESubtitleClipSync.owningClip(
            for: Anchor(id: "s", sourceStartFrame: 300, sourceEndFrameExclusive: 310), clips: clips) == nil)
    }

    @Test func clipLocalOffsetAndTimelineFrameFormulas() {
        let clip = Clip(id: "a", timelineStartFrame: 500, sourceStartFrame: 100, sourceEndFrameExclusive: 300)
        #expect(NLESubtitleClipSync.clipLocalOffset(sourceFrame: 160, clip: clip) == 60)
        #expect(NLESubtitleClipSync.timelineFrame(sourceFrame: 160, clip: clip) == 560)
    }

    @Test func subtitleFullyInsideOneClipMapsClipLocal() {
        let clip = Clip(id: "a", timelineStartFrame: 500, sourceStartFrame: 100, sourceEndFrameExclusive: 300)
        let placements = NLESubtitleClipSync.placements(
            for: Anchor(id: "s", sourceStartFrame: 160, sourceEndFrameExclusive: 190), across: [clip])
        #expect(placements.count == 1)
        #expect(placements[0].clipID == "a")
        #expect(placements[0].clipLocalOffsetFrame == 60)   // 160 - 100
        #expect(placements[0].durationFrame == 30)
        #expect(placements[0].timelineStartFrame == 560)    // 500 + 60
    }

    @Test func subtitleSpanningACutSplitsIntoTwoPlacements() {
        // Two adjacent clips of the same source (a cut at source frame 100).
        let clips = [
            Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 0, sourceEndFrameExclusive: 100),
            Clip(id: "b", timelineStartFrame: 100, sourceStartFrame: 100, sourceEndFrameExclusive: 200)
        ]
        let placements = NLESubtitleClipSync.placements(
            for: Anchor(id: "s", sourceStartFrame: 90, sourceEndFrameExclusive: 110), across: clips)
        #expect(placements.count == 2)
        // Left side: clip a, local offset 90, duration 10.
        #expect(placements[0].clipID == "a")
        #expect(placements[0].clipLocalOffsetFrame == 90)
        #expect(placements[0].durationFrame == 10)
        // Right side: clip b, local offset 0, duration 10.
        #expect(placements[1].clipID == "b")
        #expect(placements[1].clipLocalOffsetFrame == 0)
        #expect(placements[1].durationFrame == 10)
    }

    @Test func straddlingSubtitleIsClippedToClipBoundary() {
        // Subtitle runs past the clip's out-point; it is shortened to the edge.
        let clip = Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 0, sourceEndFrameExclusive: 100)
        let placements = NLESubtitleClipSync.placements(
            for: Anchor(id: "s", sourceStartFrame: 50, sourceEndFrameExclusive: 150), across: [clip])
        #expect(placements.count == 1)
        #expect(placements[0].clipLocalOffsetFrame == 50)
        #expect(placements[0].durationFrame == 50)           // 100 - 50, clipped
    }

    @Test func subtitleFullyOutsideYieldsNoPlacement() {
        let clip = Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 0, sourceEndFrameExclusive: 100)
        let placements = NLESubtitleClipSync.placements(
            for: Anchor(id: "s", sourceStartFrame: 200, sourceEndFrameExclusive: 210), across: [clip])
        #expect(placements.isEmpty)
    }

    @Test func rippleTrimOfClipHeadRecomputesClipLocalOffset() {
        // Before trim: clip [0,200) at timeline 0; subtitle at source 60.
        let subtitle = Anchor(id: "s", sourceStartFrame: 60, sourceEndFrameExclusive: 90)
        let before = Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 0, sourceEndFrameExclusive: 200)
        #expect(NLESubtitleClipSync.placements(for: subtitle, across: [before])[0].clipLocalOffsetFrame == 60)

        // Ripple-trim the head: source in-point 0 -> 40 (clip now [40,200)).
        // The subtitle keeps its source frame; its clip-local offset shrinks by 40.
        let after = Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 40, sourceEndFrameExclusive: 200)
        let trimmed = NLESubtitleClipSync.placements(for: subtitle, across: [after])
        #expect(trimmed.count == 1)
        #expect(trimmed[0].clipLocalOffsetFrame == 20)       // 60 - 40
        #expect(trimmed[0].durationFrame == 30)
    }

    @Test func trimmingPastTheSubtitleDropsIt() {
        // Trim the head past the subtitle entirely (in-point 0 -> 100).
        let subtitle = Anchor(id: "s", sourceStartFrame: 60, sourceEndFrameExclusive: 90)
        let after = Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 100, sourceEndFrameExclusive: 200)
        #expect(NLESubtitleClipSync.placements(for: subtitle, across: [after]).isEmpty)
    }

    @Test func manySubtitlesAreReturnedTimelineOrdered() {
        let clips = [
            Clip(id: "a", timelineStartFrame: 0, sourceStartFrame: 0, sourceEndFrameExclusive: 100),
            Clip(id: "b", timelineStartFrame: 100, sourceStartFrame: 100, sourceEndFrameExclusive: 200)
        ]
        let subs = [
            Anchor(id: "late", sourceStartFrame: 150, sourceEndFrameExclusive: 160),
            Anchor(id: "early", sourceStartFrame: 10, sourceEndFrameExclusive: 20)
        ]
        let placements = NLESubtitleClipSync.placements(for: subs, across: clips)
        #expect(placements.map(\.subtitleID) == ["early", "late"])
    }
}
