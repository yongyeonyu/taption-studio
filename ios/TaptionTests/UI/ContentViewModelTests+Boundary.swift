import AVFoundation
import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

extension ContentViewModelTests {
    // MARK: - Edit Part 3 (originally lines 5326-5710)
    @Test func splitSubtitleSegmentCutsTimingAndTextAtFrame() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 3.0, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 60,
            leftText: "Hello there",
            rightText: "world"
        )

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles[0].id == segment.id)
        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)
        #expect(model.subtitles[0].text == "Hello there")
        #expect(model.subtitles[1].text == "world")
        #expect(model.selectedSubtitleID == model.subtitles[1].id)
        #expect(model.statusMessage == AppUIStrings.subtitleSplitMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func splitSubtitleSegmentClampsToMinimumFrameSpan() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "- Left\n- Right")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 1,
            leftText: "- Left",
            rightText: "- Right"
        )

        #expect(model.subtitles.count == 2)
        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(model.subtitles[0].text == "Left")
        #expect(model.subtitles[1].text == "Right")
    }

    @Test func splitSubtitleSegmentAtEndCreatesSilenceAndNewSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 4.0, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 120,
            leftText: "Hello there world",
            rightText: ""
        )

        #expect(model.subtitles.count == 3)
        #expect(model.subtitles.map(\.index) == [1, 2, 3])
        #expect(model.subtitles[0].text == "Hello there world")
        #expect(model.subtitles[0].isGap == false)
        #expect(model.subtitles[1].text == "")
        #expect(model.subtitles[1].isGap == true)
        #expect(model.subtitles[2].text == AppUIStrings.newSubtitleText)
        #expect(model.subtitles[2].isGap == false)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.8) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.8) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.4) < 0.0001)
        #expect(abs(model.subtitles[2].start - 3.4) < 0.0001)
        #expect(abs(model.subtitles[2].end - 4.0) < 0.0001)

        #expect(model.selectedSubtitleID == model.subtitles[2].id)
    }

    @Test func splitSubtitleSegmentAtStartCreatesSilenceAndOriginalText() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 4.0, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 60,
            leftText: "",
            rightText: "Hello there world"
        )

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles[0].text == "")
        #expect(model.subtitles[0].isGap == true)
        #expect(model.subtitles[1].text == "Hello there world")
        #expect(model.subtitles[1].isGap == false)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 4.0) < 0.0001)

        #expect(model.selectedSubtitleID == model.subtitles[1].id)
    }

    @Test func diamondBoundaryAdjustmentMovesAttachedNeighborEdges() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.adjustSubtitleBoundary(segmentID: right.id, edge: .start, targetFrame: 45)

        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.5) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.segmentBoundaryAdjustedMessage)
    }

    @Test func boundaryAdjustmentAcrossDetachedGapClosesGapInsteadOfIgnoringIt() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.adjustSubtitleBoundary(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.segmentBoundaryAdjustedMessage)
    }

    @Test func liveDiamondBoundaryDragCommitsSingleUndoStepOnRelease() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.5) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease() {
        let model = ContentViewModel(previewMode: false)
        model.subtitleDragRenderOnlyPreviewOverride = true
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.subtitles == [left, right])
        let previewLeft = model.timelineSubtitles.first { $0.id == left.id }
        let previewRight = model.timelineSubtitles.first { $0.id == right.id }
        #expect(abs((previewLeft?.end ?? -1) - 1.5) < 0.0001)
        #expect(abs((previewRight?.start ?? -1) - 1.5) < 0.0001)
        #expect(model.subtitleDragPreviewSubtitles != nil)
        #expect(model.selectedSubtitleID == left.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.subtitleDragPreviewSubtitles == nil)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.5) < 0.0001)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func liveDetachedDiamondBoundaryDragDoesNotCreateUndoOrMoveSubtitles() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)
    }

    @Test func liveSingleGapCloseOvershootSnapsWithoutOverwritingNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "single-gap-close.mp4"
        )
        model.editorInterfaceSettings.enableMagnetSnapping = true
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 61)

        #expect(model.subtitles.first(where: { $0.id == current.id })?.end == 2.0)
        #expect(model.subtitles.first(where: { $0.id == next.id })?.start == 2.0)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 61)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.first(where: { $0.id == current.id })?.end == 2.0)
        #expect(model.subtitles.first(where: { $0.id == next.id })?.start == 2.0)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles).isEmpty)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel() {
        let model = ContentViewModel(previewMode: false)
        model.subtitleDragRenderOnlyPreviewOverride = true
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "single-gap-close.mp4"
        )
        model.editorInterfaceSettings.enableMagnetSnapping = true
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 61)

        #expect(model.subtitles == [current, next])
        #expect(model.timelineSubtitles.first(where: { $0.id == current.id })?.end == 2.0)
        #expect(model.timelineSubtitles.first(where: { $0.id == next.id })?.start == 2.0)
        #expect(model.subtitleDragPreviewSubtitles != nil)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 61)

        #expect(model.subtitleDragPreviewSubtitles == nil)
        #expect(model.subtitles.first(where: { $0.id == current.id })?.end == 2.0)
        #expect(model.subtitles.first(where: { $0.id == next.id })?.start == 2.0)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func liveSubtitleSegmentMoveCommitsSingleUndoStepOnRelease() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]

        model.beginSubtitleSegmentMove(segmentID: current.id)
        model.updateSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(abs((model.subtitles[1].end) - 2.0) < 0.0001)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func renderOnlySubtitleSegmentMoveKeepsModelAndPreviewsTimelineUntilRelease() {
        let model = ContentViewModel(previewMode: false)
        model.subtitleDragRenderOnlyPreviewOverride = true
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]

        model.beginSubtitleSegmentMove(segmentID: current.id)
        model.updateSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(model.subtitles == [previous, current, next])
        let previewCurrent = model.timelineSubtitles.first { $0.id == current.id }
        #expect(abs((previewCurrent?.start ?? -1) - 1.0) < 0.0001)
        #expect(abs((previewCurrent?.end ?? -1) - 2.0) < 0.0001)
        #expect(model.subtitleDragPreviewSubtitles != nil)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(model.subtitleDragPreviewSubtitles == nil)
        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(abs((model.subtitles[1].end) - 2.0) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func renderOnlySubtitleSegmentMoveFeedsTimelineRenderPacketPreviewState() throws {
        let model = ContentViewModel(previewMode: false)
        model.subtitleDragRenderOnlyPreviewOverride = true
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]

        model.beginSubtitleSegmentMove(segmentID: current.id)
        model.updateSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        let previewCurrent = try #require(model.timelineSubtitles.first { $0.id == current.id })
        let layout = TimelineViewportLayout(
            viewportWidth: 240,
            contentWidth: 720,
            contentOffsetX: 0,
            playheadContentX: 120,
            playheadScreenX: 120,
            isPlayheadVisible: true
        )
        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            totalFrames: model.timelineTotalFrames,
            currentFrame: model.videoState.currentFrame,
            fps: model.videoState.normalizedFPS,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: previewCurrent.id,
                    segment: previewCurrent,
                    rect: CGRect(x: 20, y: 4, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: model.selectedSubtitleID,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: model.overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        let primitive = try #require(packet.segments.first { $0.segmentID == current.id })
        #expect(primitive.startFrame == 30)
        #expect(primitive.endFrame == 60)
        #expect(primitive.isSelected)
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func liveSubtitleSelectionMoveReflowsAndCommitsSingleUndoStep() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, next.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 180
        )

        model.beginSubtitleSelectionMove(selection)
        model.updateSubtitleSelectionMove(selection, targetStartFrame: 40)

        let previewCurrent = model.subtitles.first { $0.id == current.id }
        let previewNext = model.subtitles.first { $0.id == next.id }
        #expect(FrameClockSync.segmentFrameRange(for: previewCurrent!, fps: 30).lowerBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: previewNext!, fps: 30).lowerBound == 100)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSelectionMove(selection, targetStartFrame: 40)

        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func renderOnlySubtitleSelectionMoveKeepsModelAndPreviewsTimelineUntilRelease() {
        let model = ContentViewModel(previewMode: false)
        model.subtitleDragRenderOnlyPreviewOverride = true
        let previous = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, next.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 180
        )

        model.beginSubtitleSelectionMove(selection)
        model.updateSubtitleSelectionMove(selection, targetStartFrame: 40)

        #expect(model.subtitles == [previous, current, next])
        let previewCurrent = model.timelineSubtitles.first { $0.id == current.id }
        let previewNext = model.timelineSubtitles.first { $0.id == next.id }
        #expect(FrameClockSync.segmentFrameRange(for: previewCurrent!, fps: 30).lowerBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: previewNext!, fps: 30).lowerBound == 100)
        #expect(model.subtitleDragPreviewSubtitles != nil)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSelectionMove(selection, targetStartFrame: 40)

        #expect(model.subtitleDragPreviewSubtitles == nil)
        let committedCurrent = model.subtitles.first { $0.id == current.id }
        let committedNext = model.subtitles.first { $0.id == next.id }
        #expect(FrameClockSync.segmentFrameRange(for: committedCurrent!, fps: 30).lowerBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: committedNext!, fps: 30).lowerBound == 100)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func segmentArrowDragMovesBothBoundariesWhenDetached() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs((model.subtitles[0].start) - 0.0) < 0.0001)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 3.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func segmentArrowDragShiftsBothBoundariesWhenDetachedWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 45)

        #expect(abs((model.subtitles[0].start) - 0.5) < 0.0001)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 3.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func segmentArrowDragPullsAwayFromAttachedNeighborAndLeavesGap() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 15)

        #expect(abs((model.subtitles[0].end) - 0.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(model.timelineSubtitles.contains { segment in
            segment.isGap && abs(segment.start - 0.5) < 0.0001 && abs(segment.end - 1.0) < 0.0001
        })

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 15)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToPreviousByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        model.subtitles = [previous, current]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge, targetFrame: 31)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge, targetFrame: 31)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToPreviousByMovingCurrentSegmentWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        model.subtitles = [previous, current]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove, targetFrame: 31)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove, targetFrame: 31)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToNextByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 59)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToNextByMovingCurrentSegmentWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowMoveCommitsBeforeRightSubtitleAtExactGuideBoundary() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.43, end: 2.00, text: "Here 78")
        let moving = SubtitleSegment(index: 2, start: 2.00, end: 3.64, text: "Moving")
        let okay = SubtitleSegment(index: 3, start: 3.64, end: 4.30, text: "Okay")
        let trailing = SubtitleSegment(index: 4, start: 4.30, end: 5.91, text: "78")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 800,
            fps: 100,
            resolution: .zero,
            sourceName: "short.mp4"
        )
        model.subtitles = [previous, moving, okay, trailing]

        model.beginSubtitleBoundaryDrag(segmentID: moving.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: moving.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 594)

        #expect(model.subtitles.map(\.text) == ["Here 78", "Okay", "Moving", "78"])
        #expect(abs(model.subtitles[2].start - 4.30) < 0.0001)
        #expect(abs(model.subtitles[2].end - 5.94) < 0.0001)
        #expect(abs(model.subtitles[3].start - 5.94) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: moving.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 594)

        #expect(model.subtitles.map(\.text) == ["Here 78", "Okay", "Moving", "78"])
        #expect(abs(model.subtitles[2].start - 4.30) < 0.0001)
        #expect(abs(model.subtitles[2].end - 5.94) < 0.0001)
        #expect(abs(model.subtitles[3].start - 5.94) < 0.0001)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragModePromotionKeepsOriginalGapSourceWhenSwitchingToMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragPushesAttachedNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [current, next])
    }

    @Test func segmentArrowDragClosesSingleGapWithoutOverwritingDetachedNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 75)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 75)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [current, next])
    }

    @Test func diamondBoundaryDragKeepsDesktopMinimumSpan() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, targetFrame: 1)

        #expect(abs((model.subtitles[0].end) - 0.1) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 0.1) < 0.0001)
    }

    @Test func applySubtitleDurationWithRippleShiftsFollowingSegmentsForward() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.subtitles = [first, second, third]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.5)

        #expect(didApply)
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.5) < 0.0001)
        #expect(abs(model.subtitles[2].start - 2.5) < 0.0001)
        #expect(abs(model.subtitles[2].end - 3.5) < 0.0001)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func applySubtitleDurationWithRippleShiftsFollowingSegmentsEvenWhenTheyOverlapAnchorEnd() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 0.8, end: 1.6, text: "Second")
        let third = SubtitleSegment(index: 3, start: 1.6, end: 2.4, text: "Third")
        model.subtitles = [first, second, third]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.3)

        #expect(didApply)
        #expect(abs(model.subtitles[0].end - 1.3) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 1.9) < 0.0001)
        #expect(abs(model.subtitles[2].start - 1.9) < 0.0001)
        #expect(abs(model.subtitles[2].end - 2.7) < 0.0001)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func applySubtitleDurationWithRippleReturnsFalseWhenDurationUnchanged() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        model.subtitles = [first]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.0)

        #expect(didApply == false)
        #expect(model.subtitles == [first])
    }

    @Test func playheadScrubSnapsToVADSpeechRanges() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "vad-test.mp4"
        )
        // Add a speech range from frame 60 (2.0s) to 90 (3.0s)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 2.0, end: 3.0)
        ]

        // Scrub near the start of the VAD region (frame 60)
        // threshold is max(1, baseThreshold / 3) = max(1, 6 / 3) = 2 frames
        // So raw frame 58 should snap to 60.
        model.scrubWaveform(toFrame: 58, finished: false)
        #expect(model.videoState.currentFrame == 60)

        // Scrub near the end of the VAD region (frame 90)
        // raw frame 92 should snap to 90.
        model.scrubWaveform(toFrame: 92, finished: false)
        #expect(model.videoState.currentFrame == 90)

        // Raw frame 93 (dist = 3 > threshold 2) should not snap.
        model.scrubWaveform(toFrame: 93, finished: false)
        #expect(model.videoState.currentFrame == 93)

        // Scrub far away (frame 100), should not snap
        model.scrubWaveform(toFrame: 100, finished: false)
        #expect(model.videoState.currentFrame == 100)

        // Test: Snapping disabled in editor interface settings
        model.editorInterfaceSettings.enableMagnetSnapping = false
        model.scrubWaveform(toFrame: 58, finished: false)
        #expect(model.videoState.currentFrame == 58)

        // Re-enable snapping
        model.editorInterfaceSettings.enableMagnetSnapping = true

        // Test: Snapping bypassed during trackpad playhead scrubbing
        model.scrubTimelineNavigation(toFrame: 58, finished: false, isTrackpadPlayheadScrub: true)
        #expect(model.videoState.currentFrame == 58)

        // Standard timeline scrub (isTrackpadPlayheadScrub = false) should snap
        model.scrubTimelineNavigation(toFrame: 58, finished: false, isTrackpadPlayheadScrub: false)
        #expect(model.videoState.currentFrame == 60)
    }

    @Test func playheadSnapCandidateIndexPreservesOriginalTieOrder() {
        let tiedIndex = PlayheadSnapCandidateIndex.make(
            speechRanges: [WaveformSpeechRange(start: 110.0 / 30.0, end: 5.0)],
            subtitles: [SubtitleSegment(index: 1, start: 90.0 / 30.0, end: 4.0, text: "Subtitle")],
            fps: 30
        )

        #expect(tiedIndex.nearestFrame(to: 100, threshold: 10) == 110)
        #expect(tiedIndex.nearestFrame(to: 100, threshold: 9) == nil)
    }

    @Test func playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "vad-cache-test.mp4"
        )
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 2.0, end: 3.0)]

        model.scrubWaveform(toFrame: 58, finished: false)

        #expect(model.videoState.currentFrame == 60)

        model.waveformSpeechRanges = [WaveformSpeechRange(start: 4.0, end: 5.0)]
        model.scrubWaveform(toFrame: 58, finished: false)

        #expect(model.videoState.currentFrame == 58)
    }

    @Test func adjustSubtitleBoundaryAcrossGapCanMergeAndOverwrite() {
        let model = ContentViewModel(previewMode: false)
        // Subtitle A from 0.0s to 1.0s (frames 0 to 30)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        // Subtitle B from 2.0s to 3.0s (frames 60 to 90)
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]

        // 1. Adjusting boundary of 'first' within the gap (e.g. extending end to frame 45, which is 1.5s)
        // Since frame 45 is within the gap [30, 60] and does not overlap 'second''s start (60),
        // it should just extend 'first' and not return any merge proposal.
        let proposal1 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 45)
        #expect(proposal1 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 1.5)

        // 2. Reaching the exact far edge of the gap (frame 60) should just delete the silence gap and attach.
        // Only moving past that boundary should hand off to the merge / overwrite / delete popup contract.
        let proposal2 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 60)
        #expect(proposal2 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 2.0)

        let proposal3 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 61)
        #expect(proposal3 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 2.0)
    }

    @Test func adjustFirstSegmentStartAndLastSegmentEndBoundaryViaKeyboardShortcutSuccess() {
        let model = ContentViewModel(previewMode: false)
        // Subtitle A from 1.0s to 2.0s (frames 30 to 60)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        // Subtitle B from 3.0s to 4.0s (frames 90 to 120)
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]

        // 1. Adjust first segment's start boundary (which is index 0 in subtitles, not attached to anything on the left).
        // Calling adjustSubtitleBoundary(segmentID: edge: targetFrame:) (simulating keyboard shortcut)
        // should adjust it to frame 20 (0.666s) instead of returning nil or snapping back.
        let proposal1 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .start, targetFrame: 20)
        #expect(proposal1 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.start == FrameClockSync.time(for: 20, fps: 30.0))

        // 2. Adjust last segment's end boundary (which is index 1/last in subtitles, not attached to anything on the right).
        // Adjusting it to frame 140 (4.666s) should succeed.
        let proposal2 = model.adjustSubtitleBoundary(segmentID: second.id, edge: .end, targetFrame: 140)
        #expect(proposal2 == nil)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.end == FrameClockSync.time(for: 140, fps: 30.0))
    }
}
