import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// FEAT-027 / DEX-177, the strip's half of the drawn timeline.
///
/// `NLETimelineDisplayTests` proves the mapping closes a hole and slides later
/// footage left. This file proves the *strip* inherits that: the blocks the strip
/// lays out are drawn-frame blocks, so a hide leaves no blank width on screen.
///
/// The two are separate claims because they are separate code. The display can be
/// perfectly right while the strip is handed the stored frames and a drawn total,
/// and then the timeline shows a hole where the deleted clip used to be — the
/// editor's oldest complaint about a delete, wearing a chip instead of an empty
/// lane. Nothing caught that: the display tests never build a block, and the block
/// tests never build a display.
struct NLEClipStripDrawnTimelineTests {
    /// The join case: three clips, the middle one hidden. The two survivors have
    /// to end up touching, because the chip is drawn on that join and its whole
    /// justification is "the two clips meeting there own that pixel".
    @Test func aMiddleHideLeavesNoBlankWidthBetweenTheSurvivingClips() {
        let stored = [
            mapped("a", 0, 59),
            mapped("b", 59, 118, deleted: true),
            mapped("c", 118, 236)
        ]
        let display = NLETimelineDisplay(clips: stored, fps: 30)
        #expect(display.displayFrameCount == 177)

        let drawn = display.projectedClips(stored)
        #expect(drawn.map(\.timelineStartFrame) == [0, 59])
        #expect(drawn.map(\.timelineEndFrame) == [59, 177])

        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: drawn,
            totalFrames: display.displayFrameCount,
            selectedClipID: nil
        )
        #expect(blocks.count == 2)

        // Contiguity is the claim, so it is checked as a claim and not as two
        // independent widths: the second block starts exactly where the first
        // ends, in drawn frames.
        #expect(blocks[0].timelineEndFrame == blocks[1].timelineStartFrame)
        #expect(blocks[1].timelineEndFrame == display.displayFrameCount)

        let firstEnd = blocks[0].leadingFraction + blocks[0].widthFraction
        #expect(abs(firstEnd - blocks[1].leadingFraction) < 0.000_001)
        #expect(
            abs(blocks[1].leadingFraction + blocks[1].widthFraction - 1) < 0.000_001
        )
    }

    /// The same claim in the units the user sees. A block's geometry is a linear
    /// map of its drawn frames over the drawn total, so if the frames are
    /// contiguous the pixels are too — and the chip's x is that shared edge.
    @Test func theChipLandsOnThePixelsTheTwoClipsShare() {
        let stored = [
            mapped("a", 0, 59),
            mapped("b", 59, 118, deleted: true),
            mapped("c", 118, 236)
        ]
        let display = NLETimelineDisplay(clips: stored, fps: 30)
        let drawn = display.projectedClips(stored)
        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: drawn,
            totalFrames: display.displayFrameCount,
            selectedClipID: nil
        )
        let layout = TimelineViewportLayout(
            viewportWidth: 1_366,
            contentWidth: 1_366,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: true
        )
        let geometries = blocks.map { block in
            NLEClipStripTimelineLayout.clipGeometry(
                startFrame: block.timelineStartFrame,
                endFrame: block.timelineEndFrame,
                totalFrames: display.displayFrameCount,
                layout: layout
            )
        }
        // The clips meet: no gap, no overlap, and the second one is twice as wide
        // as the first because it kept twice the footage.
        #expect(abs(geometries[0].endX - geometries[1].startX) < 0.5)
        #expect(abs(geometries[1].visualWidth - geometries[0].visualWidth * 2) < 1)

        // And the chip sits on that shared edge. `hiddenMarkers` is what the
        // strip draws, so this is the position the user is asked to tap.
        let markers = display.hiddenMarkers(in: stored)
        #expect(markers.map(\.displayFrame) == [59])
        let chipX = NLEClipStripTimelineLayout.contentX(
            forFrame: markers[0].displayFrame,
            totalFrames: display.displayFrameCount,
            contentWidth: 1_366,
            viewportWidth: 1_366
        )
        #expect(abs(chipX - geometries[0].endX) < 0.5)
        #expect(abs(chipX - geometries[1].startX) < 0.5)
    }

    /// A hide at the head collapses onto frame zero, so the marker is clamped to
    /// half a chip and the surviving footage starts where the clip did.
    @Test func aHeadHideCollapsesOntoTheLeadingEdge() {
        let stored = [
            mapped("a", 0, 59, deleted: true),
            mapped("b", 59, 118),
            mapped("c", 118, 236)
        ]
        let display = NLETimelineDisplay(clips: stored, fps: 30)
        #expect(display.displayFrameCount == 177)
        let drawn = display.projectedClips(stored)
        #expect(drawn.map(\.timelineStartFrame) == [0, 59])
        #expect(display.hiddenMarkers(in: stored).map(\.displayFrame) == [0])
    }

    /// A hide at the tail collapses onto the drawn end, which is the frame the
    /// strip clamps its trailing chip against.
    @Test func aTailHideCollapsesOntoTheDrawnEnd() {
        let stored = [
            mapped("a", 0, 59),
            mapped("b", 59, 118),
            mapped("c", 118, 236, deleted: true)
        ]
        let display = NLETimelineDisplay(clips: stored, fps: 30)
        #expect(display.displayFrameCount == 118)
        let drawn = display.projectedClips(stored)
        #expect(drawn.map(\.timelineEndFrame) == [59, 118])
        #expect(display.hiddenMarkers(in: stored).map(\.displayFrame) == [118])
    }

    /// The defect DEX-177 turned up on a device.
    ///
    /// Every step above was right and the strip still drew a hole, because
    /// `NLEClipTransitionStripProjection` does not use the block frames it is
    /// given — it rewrites them from `projection.clips`. So the projection the
    /// editor draws with has to describe the drawn timeline. A hard-cut project
    /// has no transitions, the model therefore caches no snapshot, and the
    /// fallback in `ContentView` used to resolve from the stored clips. That is
    /// a wiring mistake no unit test could see, so it is pinned where it lives.
    @Test func theDrawingProjectionIsResolvedFromTheDrawnClips() throws {
        let source = try EditorSourceContractReader.read("Taption/ContentView.swift")
        let start = try #require(
            source.range(of: "let activeClipTransitionProjection")
        )
        let end = try #require(
            source.range(
                of: "let activeClipTransitions",
                range: start.upperBound..<source.endIndex
            )
        )
        let region = source[start.lowerBound..<end.lowerBound]
        #expect(
            region.contains("clips: presentedNLEClips"),
            "The editor's drawing projection must be built from the drawn clips"
        )
        #expect(
            !region.contains("clips: model.nleTimelineClips"),
            """
            A projection built from the stored clips rewrites the strip's block \
            frames back to stored positions, which draws the hidden clip's width \
            as a hole and leaves the chip pointing at empty lane.
            """
        )
    }
}

private func mapped(
    _ id: String,
    _ start: Int,
    _ end: Int,
    order: Int = 0,
    deleted: Bool = false,
    fps: Double = 30
) -> AISSProjectMappedClip {
    let frameCount = max(1, end - start)
    return AISSProjectMappedClip(
        id: id,
        order: order,
        kind: .video,
        sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
        displayName: "\(id).mov",
        timelineStartFrame: start,
        timelineEndFrame: end,
        timelineStart: FrameClockSync.time(for: start, fps: fps),
        timelineEnd: FrameClockSync.time(for: end, fps: fps),
        sourceFrameCount: frameCount,
        sourceDuration: FrameClockSync.time(for: frameCount, fps: fps),
        sourceStartFrame: 0,
        sourceEndFrame: frameCount,
        sourceMediaFrameCount: frameCount,
        fps: fps,
        sourceSize: CGSize(width: 1_920, height: 1_080),
        sourceInstanceID: "instance_\(id)",
        isDeleted: deleted
    )
}
