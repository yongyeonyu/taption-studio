import AVFoundation
import Combine
import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

extension ContentViewModelTests {
    @Test func oneFrameSilenceSplitPreservesPreviewCommitAndUndo() throws {
        for fps in [24.0, 30.0, 30_000.0 / 1001, 60_000.0 / 1001] {
            for leadingSilence in [true, false] {
                let startFrame = 100
                let endFrame = 190
                let requested = leadingSilence ? startFrame + 1 : endFrame - 1
                let segment = SubtitleSegment(index: 7, start: Double(startFrame) / fps,
                    end: Double(endFrame) / fps, text: "Original")
                let model = ContentViewModel(previewMode: false)
                model.videoState = VideoPresentationState(currentTime: 0, duration: 240 / fps,
                    currentFrame: 0, totalFrames: 240, fps: fps, resolution: .zero, sourceName: "one-frame.mov")
                model.subtitles = [segment]
                let left = leadingSilence ? "" : segment.text
                let right = leadingSilence ? segment.text : ""
                let preview = SubtitleSegmentSplitPreview.rows(from: [segment], preview: .init(
                    segmentID: segment.id, previewRightSegmentID: UUID(), splitFrame: requested,
                    leftText: left, rightText: right), fps: fps)
                model.splitSubtitleSegment(segmentID: segment.id, splitFrame: requested,
                    leftText: left, rightText: right)
                for rows in [preview, model.subtitles] {
                    try #require(rows.count == 2)
                    #expect(rows.map { Int(($0.start * fps).rounded()) } == [startFrame, requested])
                    #expect(rows.map { Int(($0.end * fps).rounded()) } == [requested, endFrame])
                    #expect(rows.map(\.isGap) == [leadingSilence, !leadingSilence])
                    #expect(rows.filter { !$0.isGap }.map(\.text) == [segment.text])
                }
                let records = ContentViewModel.timelineSubtitleFrameRecords(from: model.subtitles, fps: fps)
                let encoded = try JSONEncoder().encode(records)
                let decoded = try JSONDecoder().decode(type(of: records), from: encoded)
                #expect(TimelineFrameSidecarIndexBuilder.subtitleSegments(from: decoded, fps: fps) == model.subtitles)
                #expect(model.subtitleUndoCount == 1)
                #expect(model.undoSubtitleEdit())
                #expect(model.subtitles == [segment])
            }
        }
    }

    @Test func oneFrameSilenceSplitKeepsRealCaptionMinimumAndRejectsZeroRoom() throws {
        for leadingSilence in [true, false] {
            for totalFrames in [4, 3, 1] {
                let segment = SubtitleSegment(index: 1, start: 0,
                    end: Double(totalFrames) / 30, text: "Text")
                let model = ContentViewModel(previewMode: false)
                model.videoState = VideoPresentationState(currentTime: 0, duration: 1,
                    currentFrame: 0, totalFrames: 30, fps: 30, resolution: .zero, sourceName: "short.mov")
                model.subtitles = [segment]
                let requested = leadingSilence ? 1 : totalFrames - 1
                let left = leadingSilence ? "" : segment.text
                let right = leadingSilence ? segment.text : ""
                let preview = SubtitleSegmentSplitPreview.rows(from: [segment], preview: .init(
                    segmentID: segment.id, previewRightSegmentID: UUID(), splitFrame: requested,
                    leftText: left, rightText: right), fps: 30)
                model.splitSubtitleSegment(segmentID: segment.id, splitFrame: requested,
                    leftText: left, rightText: right)
                if totalFrames == 4 {
                    for rows in [preview, model.subtitles] {
                        try #require(rows.count == 2)
                        #expect(rows.filter(\.isGap).map { Int((($0.end - $0.start) * 30).rounded()) } == [1])
                        #expect(rows.filter { !$0.isGap }.map { Int((($0.end - $0.start) * 30).rounded()) } == [3])
                    }
                } else {
                    #expect(preview == [segment])
                    #expect(model.subtitles == [segment])
                    #expect(model.subtitleUndoCount == 0)
                }
            }
        }
    }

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

    @Test func splitSubtitlePublishesCommittedRowsBeforeCommandReturns() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 3.0,
            text: "Hello there world"
        )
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
        var synchronouslyPublishedCounts: [Int] = []
        let token = model.objectWillChange.sink { _ in
            synchronouslyPublishedCounts.append(model.subtitles.count)
        }

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 60,
            leftText: "Hello there",
            rightText: "world"
        )

        #expect(model.subtitles.count == 2)
        #expect(synchronouslyPublishedCounts.contains(2))
        withExtendedLifetime(token) {}
    }

    @Test func splitSubtitleUsesWarmPersistentIndexHighWaterMark() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 4, start: 0, end: 2, text: "First")
        let second = SubtitleSegment(index: 17, start: 2, end: 4, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second]
        _ = model.timelineDerivedState()

        model.splitSubtitleSegment(
            segmentID: first.id,
            splitFrame: 30,
            leftText: first.text,
            rightText: first.text
        )

        #expect(model.subtitles.map(\.index) == [4, 18, 17])
        #expect(model.timelineCache?.displayedSubtitleFrameIndex
            .nextPersistentSegmentIndex() == 19)
    }

    @Test func deleteSubtitlePublishesCommittedRowsBeforeCommandReturns() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.subtitles = [first, second]
        var synchronouslyPublishedCounts: [Int] = []
        let token = model.objectWillChange.sink { _ in
            synchronouslyPublishedCounts.append(model.subtitles.count)
        }

        model.deleteSubtitleRow(for: first.id)

        #expect(model.subtitles.count == 1)
        #expect(synchronouslyPublishedCounts.contains(1))
        withExtendedLifetime(token) {}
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

    @Test func splitSubtitleSegmentAtEndCreatesOnlyTrailingSilenceAtRequestedFrame() throws {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1, end: 4, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 2.5, duration: 5, currentFrame: 75, totalFrames: 150,
            fps: 30, resolution: .zero, sourceName: "split.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(segmentID: segment.id, splitFrame: 105,
                                   leftText: segment.text, rightText: "")

        try #require(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles[0].id == segment.id)
        #expect(model.subtitles[0].text == segment.text)
        #expect(model.subtitles.map(\.isGap) == [false, true])
        #expect(model.subtitles[1].text.isEmpty)
        #expect(model.subtitles.map { Int(($0.start * 30).rounded()) } == [30, 105])
        #expect(model.subtitles.map { Int(($0.end * 30).rounded()) } == [105, 120])
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.videoState.currentFrame == 75)
        #expect(model.subtitleUndoCount == 1)
        let committed = model.subtitles
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [segment])
        #expect(!model.canUndoSubtitleEdit)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles == committed)
    }

    @Test func subtitleSplitPopupCursorExtremesKeepTheRequestedNTSCFrame() throws {
        let fps = 60_000.0 / 1_001.0
        let text = "그래서 헤드램프 모양까지 좀 크게 바뀌었어요"
        // Recording: the text cursor moves to its end, independently of F26817.
        for cursor in [0, 10, text.count] {
            let segment = SubtitleSegment(index: 2, start: 26615 / fps,
                                          end: 26920 / fps, text: text, speaker: "00")
            let before = SubtitleSegment(index: 1, start: 26000 / fps,
                                         end: 26615 / fps, text: "Before")
            let after = SubtitleSegment(index: 3, start: 26920 / fps,
                                        end: 27300 / fps, text: "After")
            let model = ContentViewModel(previewMode: false)
            model.videoState = VideoPresentationState(
                currentTime: 26817 / fps, duration: 107669 / fps,
                currentFrame: 26817, totalFrames: 107669, fps: fps,
                resolution: .zero, sourceName: "recording-timing.mp4"
            )
            model.subtitles = [before, segment, after]
            let draft = SubtitleSplitDraftState(segment: segment, splitFrame: 26817, fps: fps)
                .updatingTextCursor(cursor)
            let preview = SubtitleSegmentSplitPreview.rows(from: [segment], preview: draft.preview, fps: fps)
            let parts = draft.textParts
            model.splitSubtitleSegment(segmentID: segment.id, splitFrame: draft.splitFrame,
                                       leftText: parts.left, rightText: parts.right)

            try #require(model.subtitles.count == 4)
            try #require(preview.count == 2)
            #expect(model.subtitles.first == before && model.subtitles.last == after)
            let committed = Array(model.subtitles[1...2])
            for rows in [preview, committed] {
                #expect(rows.map { Int(($0.start * fps).rounded()) } == [26615, 26817])
                #expect(rows.map { Int(($0.end * fps).rounded()) } == [26817, 26920])
                #expect(rows.map(\.text) == [parts.left, parts.right])
                #expect(rows.map(\.isGap) == [cursor == 0, cursor == text.count])
            }
            #expect(!committed.contains { $0.text == AppUIStrings.newSubtitleText })
            #expect(model.videoState.currentFrame == 26817)
            #expect(model.videoState.fps == fps)
            #expect(model.subtitleUndoCount == 1)
        }
    }

    @Test func subtitleSplitTimingLimitsMatchPreviewForEveryTextPartition() throws {
        // Text keeps its three-frame minimum; only an empty half admits one
        // frame. Interior requests preserve time for every text partition.
        let requests = [30, 31, 50, 105, 118, 120]
        let cases = [(0, [31, 31, 50, 105, 117, 117]),
                     (4, [33, 33, 50, 105, 117, 117]),
                     (9, [33, 33, 50, 105, 118, 119])]
        for (cursor, expectedFrames) in cases {
            for (requested, expected) in zip(requests, expectedFrames) {
                let segment = SubtitleSegment(index: 1, start: 1, end: 4, text: "LeftRight")
                let model = ContentViewModel(previewMode: false)
                model.videoState = VideoPresentationState(
                    currentTime: 0, duration: 4, currentFrame: 0, totalFrames: 120,
                    fps: 30, resolution: .zero, sourceName: "limits.mp4"
                )
                model.subtitles = [segment]
                let draft = SubtitleSplitDraftState(segment: segment, splitFrame: requested, fps: 30)
                    .updatingTextCursor(cursor)
                let preview = SubtitleSegmentSplitPreview.rows(from: [segment], preview: draft.preview, fps: 30)
                model.splitSubtitleSegment(segmentID: segment.id, splitFrame: draft.splitFrame,
                                           leftText: draft.textParts.left, rightText: draft.textParts.right)
                try #require(model.subtitles.count == 2)
                try #require(preview.count == 2)
                for rows in [preview, model.subtitles] {
                    #expect(rows.map { Int(($0.start * 30).rounded()) } == [30, expected])
                    #expect(rows.map { Int(($0.end * 30).rounded()) } == [expected, 120])
                    #expect(rows.map(\.isGap) == [cursor == 0, cursor == 9])
                }
            }
        }
    }

    @Test func minimumLengthTrailingSplitDoesNotInventSubtitleText() throws {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "원문")
        model.videoState = VideoPresentationState(
            currentTime: 0.1, duration: 1, currentFrame: 3, totalFrames: 30,
            fps: 30, resolution: .zero, sourceName: "short.mp4"
        )
        model.subtitles = [segment]
        model.splitSubtitleSegment(segmentID: segment.id, splitFrame: 3,
                                   leftText: segment.text, rightText: " ")
        try #require(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.text) == ["원문", ""])
        #expect(model.subtitles.map(\.isGap) == [false, true])
        #expect(model.subtitles[0].end == 0.1 && model.subtitles[1].start == 0.1)
        #expect(model.selectedSubtitleID == segment.id)
    }

    @Test func tooShortSubtitleSplitKeepsDocumentAndHistoryUnchanged() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 3.0 / 30, text: "Short")
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 1, currentFrame: 0, totalFrames: 30,
            fps: 30, resolution: .zero, sourceName: "short.mp4"
        )
        model.subtitles = [segment]
        model.splitSubtitleSegment(segmentID: segment.id, splitFrame: 3,
                                   leftText: segment.text, rightText: "")
        #expect(model.subtitles == [segment])
        #expect(!model.canUndoSubtitleEdit)
        #expect(model.statusMessage == AppUIStrings.subtitleSplitUnavailableMessage)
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

    @Test func boundaryAdjustmentToDetachedGapEdgeClosesGapInsteadOfIgnoringIt() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.adjustSubtitleBoundary(segmentID: current.id, edge: .end, targetFrame: 45)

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

        #expect(model.subtitles == [left, right])
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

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

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 61)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.first(where: { $0.id == current.id })?.end == 2.0)
        #expect(model.subtitles.first(where: { $0.id == next.id })?.start == 2.0)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles).isEmpty)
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

        #expect(model.subtitles == [previous, current, next])
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func liveSubtitleSelectionMoveKeepsDocumentStableUntilReleaseAndCommitsSingleUndoStep() {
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

        #expect(model.subtitles == [previous, current, next])
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSelectionMove(selection, targetStartFrame: 40)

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

        #expect(model.subtitles == [left, right])
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs((model.subtitles[0].start) - 0.0) < 0.0001)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 3.0) < 0.0001)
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

        #expect(model.subtitles == [left, right])
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 45)

        #expect(abs((model.subtitles[0].start) - 0.5) < 0.0001)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 3.0) < 0.0001)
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

        #expect(model.subtitles == [left, right])

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 15)

        #expect(abs((model.subtitles[0].end) - 0.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(model.timelineSubtitles.contains { segment in
            segment.isGap && abs(segment.start - 0.5) < 0.0001 && abs(segment.end - 1.0) < 0.0001
        })

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToPreviousByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        model.subtitles = [previous, current]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge)

        #expect(model.subtitles == [previous, current])

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge, targetFrame: 31)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToPreviousByMovingCurrentSegmentWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        model.subtitles = [previous, current]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove)

        #expect(model.subtitles == [previous, current])

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove, targetFrame: 31)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToNextByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)

        #expect(model.subtitles == [current, next])

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToNextByMovingCurrentSegmentWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove)

        #expect(model.subtitles == [current, next])

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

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

        #expect(model.subtitles.map(\.text) == ["Here 78", "Moving", "Okay", "78"])

        model.finishSubtitleBoundaryDrag(segmentID: moving.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 594)

        #expect(model.subtitles.map(\.text) == ["Here 78", "Okay", "Moving", "78"])
        #expect(abs(model.subtitles[2].start - 4.30) < 0.0001)
        #expect(abs(model.subtitles[2].end - 5.94) < 0.0001)
        #expect(abs(model.subtitles[3].start - 5.94) < 0.0001)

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

        #expect(model.subtitles == [current, next])

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove)

        #expect(model.subtitles == [current, next])

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragPushesAttachedNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)

        #expect(model.subtitles == [current, next])

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [current, next])
    }

    @Test func segmentArrowDragCannotDeleteDetachedNeighborWithoutOverwriteProposal() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)

        #expect(model.subtitles == [current, next])

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 75)

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)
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

    @Test func standardTimelineScrubSnapsToVADSpeechRanges() {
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
        model.scrubTimelineNavigation(
            toFrame: 58,
            finished: false,
            bypassesVADSnapping: false
        )
        #expect(model.silentVideoState.currentFrame == 60)

        // Scrub near the end of the VAD region (frame 90)
        // raw frame 92 should snap to 90.
        model.scrubTimelineNavigation(
            toFrame: 92,
            finished: false,
            bypassesVADSnapping: false
        )
        #expect(model.silentVideoState.currentFrame == 90)

        // Raw frame 93 (dist = 3 > threshold 2) should not snap.
        model.scrubTimelineNavigation(
            toFrame: 93,
            finished: false,
            bypassesVADSnapping: false
        )
        #expect(model.silentVideoState.currentFrame == 93)

        // Scrub far away (frame 100), should not snap
        model.scrubTimelineNavigation(
            toFrame: 100,
            finished: false,
            bypassesVADSnapping: false
        )
        #expect(model.silentVideoState.currentFrame == 100)

        // Test: Snapping disabled in editor interface settings
        model.editorInterfaceSettings.enableMagnetSnapping = false
        model.scrubTimelineNavigation(
            toFrame: 58,
            finished: false,
            bypassesVADSnapping: false
        )
        #expect(model.silentVideoState.currentFrame == 58)

        // Re-enable snapping
        model.editorInterfaceSettings.enableMagnetSnapping = true

        // Test: Snapping bypassed during trackpad playhead scrubbing
        model.scrubTimelineNavigation(toFrame: 58, finished: false, bypassesVADSnapping: true)
        #expect(model.silentVideoState.currentFrame == 58)

        // Standard timeline scrub (bypassesVADSnapping = false) should snap
        model.scrubTimelineNavigation(toFrame: 58, finished: false, bypassesVADSnapping: false)
        #expect(model.silentVideoState.currentFrame == 60)
        #expect(model.videoState.currentFrame == 0)
    }

    @Test func timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation() async {
        var events: [(event: String, fields: [String: AutomationLogValue])] = []
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Stable")
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append((event, fields))
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "drag-skimming-log.mp4"
        )
        model.subtitles = [segment]

        model.scrubTimelineNavigation(toFrame: 30, finished: false, bypassesVADSnapping: true)
        model.scrubTimelineNavigation(toFrame: 30, finished: false, bypassesVADSnapping: true)
        model.scrubTimelineNavigation(toFrame: 32, finished: true, bypassesVADSnapping: true)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }

        let previewEvents = events.filter { $0.event == "timeline_drag_preview_updated" }
        let seekEvents = events.filter { $0.event == "timeline_drag_seek_performed" }
        let batchEvents = events.filter { $0.event == "timeline_drag_preview_batch_flushed" }
        #expect(previewEvents.count == 1)
        #expect(seekEvents.count == 1)
        #expect(batchEvents.count == 1)
        #expect(previewEvents.allSatisfy { $0.fields["document_commit_count"] == .int(0) })
        #expect(previewEvents.allSatisfy { $0.fields["autosave_count"] == .int(0) })
        #expect(previewEvents.allSatisfy { $0.fields["undo_record_count"] == .int(0) })
        #expect(previewEvents.allSatisfy { $0.fields["index_rebuild_count"] == .int(0) })
        #expect(previewEvents.allSatisfy { $0.fields["video_decode_count"] == .int(0) })
        #expect(previewEvents.allSatisfy { $0.fields["cut_analysis_count"] == .int(0) })
        #expect(previewEvents[0].fields["bypasses_vad_snapping"] == .bool(true))
        #expect(previewEvents[0].fields["seek_coalesced"] == .bool(false))
        #expect(previewEvents[0].fields["coalesced_preview_count"] == .int(1))
        #expect(seekEvents[0].fields["finished"] == .bool(true))
        #expect(seekEvents[0].fields["exact_seek"] == .bool(true))
        #expect(seekEvents[0].fields["coalesced_preview_count"] == .int(1))
        #expect(batchEvents[0].fields["intermediate_tick_count"] == .int(2))
        #expect(batchEvents[0].fields["intermediate_seek_count"] == .int(1))
        #expect(batchEvents[0].fields["intermediate_coalesced_count"] == .int(1))
        #expect(batchEvents[0].fields["first_target_frame"] == .int(30))
        #expect(batchEvents[0].fields["last_target_frame"] == .int(30))
        #expect(batchEvents[0].fields["final_target_frame"] == .int(32))
        #expect(batchEvents[0].fields["replaced_diagnostic_record_count"] == .int(2))
        #expect(events.contains { $0.event == "timeline_navigation_scrubbed" })
        #expect(model.subtitles == [segment])
        #expect(model.canUndoSubtitleEdit == false)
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

    @Test func playheadSnapCandidateIndexIncludesNLEClipBoundaries() {
        let index = PlayheadSnapCandidateIndex.make(
            speechRanges: [],
            subtitles: [],
            nleClips: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: "/tmp/first.mov",
                    startFrame: 0,
                    endFrame: 60,
                    sourceStartFrame: 0,
                    sourceEndFrame: 60,
                    sourceMediaFrameCount: 60
                ),
                makeNLESaveClip(
                    id: "clip_1_second",
                    order: 1,
                    sourcePath: "/tmp/second.mov",
                    startFrame: 60,
                    endFrame: 120,
                    sourceStartFrame: 0,
                    sourceEndFrame: 60,
                    sourceMediaFrameCount: 60
                )
            ],
            fps: 30
        )

        #expect(index.nearestFrame(to: 58, threshold: 3) == 60)
        #expect(index.nearestFrame(to: 123, threshold: 3) == 120)
        #expect(index.nearestFrame(to: 54, threshold: 3) == nil)
    }

    @Test func playheadSnapCandidateIndexIncludesCutBoundaries() {
        let index = PlayheadSnapCandidateIndex.make(
            speechRanges: [],
            subtitles: [],
            cutCandidates: [
                TimelineCutBoundaryCandidate(frame: 200, kind: .exact),
                TimelineCutBoundaryCandidate(frame: 350, kind: .detected)
            ],
            fps: 30
        )

        // Scrubbing near a detected/exact cut snaps to it even with no clips split.
        #expect(index.nearestFrame(to: 202, threshold: 4) == 200)
        #expect(index.nearestFrame(to: 348, threshold: 4) == 350)
        #expect(index.nearestFrame(to: 300, threshold: 4) == nil)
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

        model.scrubTimelineNavigation(
            toFrame: 58,
            finished: false,
            bypassesVADSnapping: false
        )

        #expect(model.silentVideoState.currentFrame == 60)

        model.waveformSpeechRanges = [WaveformSpeechRange(start: 4.0, end: 5.0)]
        model.scrubTimelineNavigation(
            toFrame: 58,
            finished: false,
            bypassesVADSnapping: false
        )

        #expect(model.silentVideoState.currentFrame == 58)
    }

    @Test func playheadSnapCandidateCacheInvalidatesWhenNLEClipBoundariesChange() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "clip-boundary-cache-test.mp4"
        )
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/first.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            )
        ]
        #expect(model.nleTimelineTotalFrames == 60)

        model.scrubTimelineNavigation(
            toFrame: 58,
            finished: true,
            bypassesVADSnapping: false
        )

        #expect(model.videoState.currentFrame == 60)

        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/first.mov",
                startFrame: 0,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 120,
                sourceMediaFrameCount: 120
            )
        ]
        #expect(model.nleTimelineTotalFrames == 120)
        model.scrubTimelineNavigation(
            toFrame: 58,
            finished: true,
            bypassesVADSnapping: false
        )

        #expect(model.videoState.currentFrame == 58)
    }

    @Test func adjustSubtitleBoundaryAcrossGapAttachesAtGapEdgeWithoutOverwrite() {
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

        // 2. Reaching the exact far edge of the gap attaches at the gap edge
        // without an overwrite proposal.
        let proposal2 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 60)
        #expect(proposal2 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 2.0)

        // 3. End the gap-attach drag; a fresh drag from the now-attached
        // boundary is a paired move: both edges follow the target frame.
        // (Within the same drag session the detached-source contract would
        // keep clamping at the gap edge instead.)
        model.timelineDragSession = nil
        let proposal3 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 61)
        #expect(proposal3 == nil)
        let pairedBoundaryTime = FrameClockSync.time(for: 61, fps: 30.0)
        let firstEnd = model.subtitles.first(where: { $0.id == first.id })?.end ?? -1
        let secondStart = model.subtitles.first(where: { $0.id == second.id })?.start ?? -1
        #expect(abs(firstEnd - pairedBoundaryTime) < 0.0001)
        #expect(abs(secondStart - pairedBoundaryTime) < 0.0001)
    }

    @Test func adjustSubtitleBoundaryExactPreviousEndAttachesSilently() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]

        let proposal = model.adjustSubtitleBoundary(segmentID: second.id, edge: .start, targetFrame: 30)

        #expect(proposal == nil)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 1.0)
    }

    @Test func adjustSubtitleBoundaryNearPreviousEndSnapsAndAttachesSilently() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]

        let proposal = model.adjustSubtitleBoundary(segmentID: second.id, edge: .start, targetFrame: 31)

        #expect(proposal == nil)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 1.0)
    }

    @Test func tabTimingPrioritizesNearbyDiamondOverSelectedSegment() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Selected")
        model.subtitles = [first, second, third]
        model.selectedSubtitleID = third.id
        model.videoState = VideoPresentationState(
            currentTime: 32.0 / 30.0,
            duration: 6,
            currentFrame: 32,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-diamond.mp4"
        )

        let proposal = model.handleTabShortcutPressed(source: "unit_test")

        #expect(proposal == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 32.0 / 30.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 32.0 / 30.0)
        #expect(model.selectedSubtitleID == first.id || model.selectedSubtitleID == second.id)
    }

    @Test func trackpadTwoFingerDoubleTapDetachesDiamondTowardPlayhead() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 32.0 / 30.0,
            duration: 3,
            currentFrame: 32,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "trackpad-detach-diamond.mp4"
        )

        let didChange = model.handleTrackpadNearestSubtitleBoundaryPressed(
            source: "unit_test"
        )

        #expect(didChange)
        #expect(
            FrameClockSync.frame(
                for: model.subtitles.first { $0.id == first.id }?.end ?? -1,
                fps: 30
            ) == 30
        )
        #expect(
            FrameClockSync.frame(
                for: model.subtitles.first { $0.id == second.id }?.start ?? -1,
                fps: 30
            ) == 32
        )
        #expect(
            model.timelineSubtitles.contains { segment in
                guard segment.isGap else { return false }
                let range = FrameClockSync.segmentFrameRange(for: segment, fps: 30)
                return range.lowerBound == 30 && range.upperBound == 32
            }
        )
    }

    @Test func trackpadDiamondDetachIsOneUndoableSubtitleEdit() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 28.0 / 30.0,
            duration: 3,
            currentFrame: 28,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "trackpad-detach-undo.mp4"
        )

        #expect(model.handleTrackpadNearestSubtitleBoundaryPressed(source: "unit_test"))
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
    }

    @Test func trackpadBoundaryAlignmentNeverOverwritesAnOverlappingNeighbor() {
        let containing = SubtitleSegment(
            index: 1,
            start: 0,
            end: 3,
            text: "Containing"
        )
        let nested = SubtitleSegment(
            index: 2,
            start: 20.0 / 30.0,
            end: 1,
            text: "Nested"
        )
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [containing, nested]
        model.videoState = VideoPresentationState(
            currentTime: 0.5,
            duration: 4,
            currentFrame: 15,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "trackpad-overlap-safety.mp4"
        )

        #expect(!model.handleTrackpadNearestSubtitleBoundaryPressed(source: "unit_test"))
        #expect(model.subtitles == [containing, nested])
        #expect(!model.canUndoSubtitleEdit)
    }

    /// Owner (2026-07-29): "[자막][무음][자막] 인 경우 무음세그먼트에서 `I` 아이콘을
    /// 누르면 양쪽 자막이 현재 플레이해드에 맞춰지게". The silence here is SYNTHESIZED
    /// (nothing in `model.subtitles` carries `isGap`), which is the shape every
    /// imported document has — the pre-owner behaviour moved only the nearer
    /// edge because the alignment walked the raw document instead of the
    /// projected rows the editor highlights.
    @Test func tabTimingInsideSynthesizedSilenceAlignsBothNeighborsToPlayhead() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 5,
            currentFrame: 45,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-gap.mp4"
        )
        #expect(model.subtitles.contains(where: \.isGap) == false)

        let proposal = model.handleTabShortcutPressed(source: "unit_test")

        #expect(proposal == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 1.5)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 1.5)
        // 계약 8: both edges land exactly on the playhead frame, no residue.
        #expect(
            FrameClockSync.frame(
                for: model.subtitles.first(where: { $0.id == first.id })?.end ?? -1,
                fps: 30
            ) == 45
        )
        #expect(
            FrameClockSync.frame(
                for: model.subtitles.first(where: { $0.id == second.id })?.start ?? -1,
                fps: 30
            ) == 45
        )
        // Neither caption may collapse: inside a half-open silence both edges
        // only ever grow.
        #expect((model.subtitles.first(where: { $0.id == first.id })?.end ?? 0) > 0.0)
        #expect(
            (model.subtitles.first(where: { $0.id == second.id })?.end ?? 0)
                > (model.subtitles.first(where: { $0.id == second.id })?.start ?? 0)
        )
    }

    /// One undo press restores BOTH captions — the paired alignment is a single
    /// history entry, never two.
    @Test func tabTimingSilenceAlignmentUndoesBothNeighborsInOneStep() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 5,
            currentFrame: 45,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-gap-undo.mp4"
        )

        _ = model.handleTabShortcutPressed(source: "unit_test")
        #expect(model.canUndoSubtitleEdit == true)

        #expect(model.undoSubtitleEdit() == true)

        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 1.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 3.0)
    }

    /// A leading silence has one real neighbour, so `I` moves that complete
    /// suffix by the amount removed from the silence and keeps every cue's
    /// duration unchanged.
    @Test func tabTimingInsideLeadingSilenceRipplesFollowingSubtitles() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 5.0, end: 6.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 7.0, end: 8.0, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 3.0,
            duration: 10,
            currentFrame: 90,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-leading-gap-ripple.mp4"
        )

        let proposal = model.handleTabShortcutPressed(source: "unit_test")

        #expect(proposal == nil)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.start == 3.0)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 4.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 5.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.end == 6.0)
        #expect(
            model.timelineSubtitles.first {
                $0.isGap && $0.start == 0.0 && $0.end == 3.0
            } != nil
        )
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.canUndoSubtitleEdit)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
    }

    @Test func tabTimingInsideLeadingSilenceRipplesAdjacentPersistentSilence() throws {
        let model = ContentViewModel(previewMode: false)
        let leadingGap = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 150,
            fps: 30,
            index: 1
        )
        let adjacentGap = SubtitleTimelineRows.silenceSegment(
            startFrame: 150,
            endFrame: 210,
            fps: 30,
            index: 2
        )
        let first = SubtitleSegment(index: 3, start: 7.0, end: 8.0, text: "First")
        let middleGap = SubtitleTimelineRows.silenceSegment(
            startFrame: 240,
            endFrame: 270,
            fps: 30,
            index: 4
        )
        let second = SubtitleSegment(index: 5, start: 9.0, end: 10.0, text: "Second")
        model.subtitles = [leadingGap, adjacentGap, first, middleGap, second]
        model.videoState = VideoPresentationState(
            currentTime: 3.0,
            duration: 12,
            currentFrame: 90,
            totalFrames: 360,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-adjacent-leading-gap-ripple.mp4"
        )

        let before = model.subtitles
        #expect(model.handleTabShortcutPressed(source: "unit_test") == nil)
        #expect(model.subtitles.map(\.id) == before.map(\.id))
        #expect(FrameClockSync.segmentFrameRange(
            for: try #require(model.subtitles.first { $0.id == leadingGap.id }),
            fps: 30
        ) == 0...90)
        #expect(FrameClockSync.segmentFrameRange(
            for: try #require(model.subtitles.first { $0.id == adjacentGap.id }),
            fps: 30
        ) == 90...150)
        #expect(FrameClockSync.segmentFrameRange(
            for: try #require(model.subtitles.first { $0.id == first.id }),
            fps: 30
        ) == 150...180)
        #expect(FrameClockSync.segmentFrameRange(
            for: try #require(model.subtitles.first { $0.id == middleGap.id }),
            fps: 30
        ) == 180...210)
        #expect(FrameClockSync.segmentFrameRange(
            for: try #require(model.subtitles.first { $0.id == second.id }),
            fps: 30
        ) == 210...240)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
    }

    @Test func tabTimingInsidePersistedLeadingSilencePreservesGapIdentity() {
        let model = ContentViewModel(previewMode: false)
        let leadingGap = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 150,
            fps: 30,
            index: 1
        )
        let first = SubtitleSegment(index: 2, start: 5.0, end: 6.0, text: "First")
        let second = SubtitleSegment(index: 3, start: 7.0, end: 8.0, text: "Second")
        model.subtitles = [leadingGap, first, second]
        model.videoState = VideoPresentationState(
            currentTime: 3.0,
            duration: 10,
            currentFrame: 90,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-persisted-leading-gap-ripple.mp4"
        )

        #expect(model.handleTabShortcutPressed(source: "unit_test") == nil)
        let resolvedGap = model.subtitles.first(where: { $0.id == leadingGap.id })
        #expect(resolvedGap?.isGap == true)
        #expect(resolvedGap?.start == 0.0)
        #expect(resolvedGap?.end == 3.0)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.start == 3.0)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 4.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 5.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.end == 6.0)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [leadingGap, first, second])
    }

    @Test func ordinarySubtitleShrinkLeavesRemainingSilenceAndFollowingCueFixed() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 5.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 5.0, end: 6.0, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 0.0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "ordinary-silence-shrink.mp4"
        )

        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: 0,
            endFrame: 90
        )

        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 3.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 5.0)
        #expect(
            model.timelineSubtitles.first {
                $0.isGap && $0.start == 3.0 && $0.end == 5.0
            } != nil
        )
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
    }

    /// Regression guard: a playhead INSIDE a caption keeps the pre-owner
    /// single-caption behaviour — the paired alignment is silence-only.
    @Test func tabTimingInsideSubtitleStillMovesOnlyThatSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 6,
            currentFrame: 45,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-inside-subtitle.mp4"
        )

        let proposal = model.handleTabShortcutPressed(source: "unit_test")

        #expect(proposal == nil)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 4.0)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.end == 5.0)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.start == 0.0)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 1.5)
    }

    /// The silence the editor HIGHLIGHTS and the silence `I` acts on must be the
    /// same row — one resolution, not two.
    @Test func tabTimingSilenceAlignmentActsOnTheHighlightedSilenceRow() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 5,
            currentFrame: 45,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-gap-same-source.mp4"
        )

        let highlightedID = model.activeSubtitleID
        let resolution = model.silenceGapAtPlayhead(
            using: model.timelineDerivedState(),
            playheadFrame: 45
        )

        #expect(highlightedID != nil)
        #expect(resolution?.gapSegmentID == highlightedID)
        #expect(resolution?.precedingSubtitleID == first.id)
        #expect(resolution?.followingSubtitleID == second.id)
        #expect(resolution?.bridgesTwoSubtitles == true)
        #expect(
            model.timelineSubtitles.first { $0.id == highlightedID }?.isGap == true
        )
    }

    @Test func tabTimingDeletesSilenceSegmentAndAttachesNeighboringSubtitlesAtPlayhead() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let silence = SubtitleSegment(
            index: 2,
            start: 1.0,
            end: 3.0,
            text: "",
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )
        let second = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, silence, second]
        model.videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 5,
            currentFrame: 45,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-silence-bridge.mp4"
        )

        let proposal = model.handleTabShortcutPressed(source: "unit_test")

        #expect(proposal == nil)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.contains(where: \.isGap) == false)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 1.5)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.start == 1.5)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func tabTimingIgnoresFarAwayNearestSegmentEdge() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 8.0, end: 9.0, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 10.0,
            duration: 10,
            currentFrame: 300,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-far-gap.mp4"
        )

        let proposal = model.handleTabShortcutPressed(source: "unit_test")

        #expect(proposal == nil)
        #expect(model.subtitles == [first, second])
    }

    @Test func tabTimingLargeProjectLookupStaysInsideInteractionBudget() {
        var budgetFields: [String: AutomationLogValue] = [:]
        var adjustmentFields: [String: AutomationLogValue] = [:]
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                switch event {
                case "subtitle_tab_timing_budget":
                    budgetFields = fields
                case "subtitle_boundary_adjusted":
                    adjustmentFields = fields
                default:
                    break
                }
            }
        )
        model.subtitles = (0..<648).map { offset in
            let start = Double(offset * 2)
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 1,
                text: "Subtitle \(offset + 1)"
            )
        }
        let targetOffset = 324
        let playheadFrame = targetOffset * 60 + 15
        model.videoState = VideoPresentationState(
            currentTime: Double(playheadFrame) / 30,
            duration: 1_300,
            currentFrame: playheadFrame,
            totalFrames: 39_000,
            fps: 30,
            resolution: .zero,
            sourceName: "tab-large-project.mp4"
        )
        _ = model.prewarmLoadedProjectEditingRuntime(
            source: "unit_test_large_project"
        )
        let before = model.subtitles

        _ = model.handleTabShortcutPressed(source: "unit_test_large_project")

        #expect(budgetFields["subtitle_count"] == .int(648))
        #expect(budgetFields["outcome"] == .string("single_edge"))
        #expect(budgetFields["lookup_context_cache_hit"] == .bool(true))
        #expect(budgetFields["lookup_over_240hz_budget"] == .bool(false))
        #expect(
            budgetFields["action_over_240hz_budget"] == .bool(false),
            "budget fields: \(budgetFields)"
        )
        #expect(adjustmentFields["timeline_splice_installed"] == .bool(true))
        #expect(
            adjustmentFields["subtitle_did_set_ms"] != nil
                && adjustmentFields["timeline_splice_ms"] != nil
                && adjustmentFields["subtitle_publish_ms"] != nil
                && adjustmentFields["history_dirty_commit_ms"] != nil
        )
        let changedRange = FrameClockSync.segmentFrameRange(
            for: model.subtitles[targetOffset],
            fps: 30
        )
        #expect(changedRange.lowerBound == playheadFrame)
        #expect(changedRange.upperBound == targetOffset * 60 + 30)
        #expect(
            model.subtitles.indices
                .filter { $0 != targetOffset }
                .allSatisfy { model.subtitles[$0] == before[$0] }
        )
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
