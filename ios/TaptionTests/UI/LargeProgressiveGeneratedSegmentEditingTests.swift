import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
struct LargeProgressiveGeneratedSegmentEditingTests {
    @Test func generatedRowsSupportDurationSnapSplitDeleteAndOverwrite() {
        let model = ContentViewModel(previewMode: false)
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .largeMultilingual,
            installedModelIDs: [.largeMultilingual]
        )
        model.editorInterfaceSettings.enableMagnetSnapping = true
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "large-progressive-edit.mp4"
        )
        let firstID = UUID()
        let middleID = UUID()
        let trailingID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: firstID,
                start: 0,
                end: 1,
                text: "large first",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: middleID,
                start: 2,
                end: 3,
                text: "large middle",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: trailingID,
                start: 4,
                end: 5,
                text: "large trailing",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.whisperRecognitionMenuState.selectedModelID == .largeMultilingual)
        #expect(model.subtitles.allSatisfy { $0.source == ContentViewModel.whisperProgressiveRecognitionSourceLabel })

        #expect(model.applySubtitleDurationWithRipple(for: firstID, newDuration: 1.5))
        #expect(model.subtitles.first(where: { $0.id == firstID })?.end == 1.5)
        #expect(model.subtitles.first(where: { $0.id == middleID })?.start == 2.5)
        #expect(model.whisperProgressiveProtectedRanges[firstID] == RecognitionTimeRange(start: 0, end: 1.5))

        model.beginSubtitleBoundaryDrag(segmentID: middleID, edge: .end, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(segmentID: middleID, edge: .end, behavior: .singleEdge, targetFrame: 134)

        guard let snappedMiddle = model.subtitles.first(where: { $0.id == middleID }),
              let trailingBeforeSplit = model.subtitles.first(where: { $0.id == trailingID }) else {
            Issue.record("Expected middle and trailing Large progressive rows after snap.")
            return
        }
        #expect(abs(snappedMiddle.end - trailingBeforeSplit.start) < 0.0001)
        #expect(model.whisperProgressiveProtectedRanges[middleID] == RecognitionTimeRange(start: 2.5, end: 4.5))

        model.splitSubtitleSegment(
            segmentID: middleID,
            splitFrame: 105,
            leftText: "large middle",
            rightText: "large split"
        )

        guard let splitRight = model.subtitles.first(where: { $0.text == "large split" }) else {
            Issue.record("Expected a derived Large progressive split row.")
            return
        }
        #expect(model.subtitles.filter { !$0.isGap }.allSatisfy {
            $0.source == ContentViewModel.whisperProgressiveRecognitionSourceLabel
        })
        #expect(model.whisperProgressiveProtectedRanges[splitRight.id] == RecognitionTimeRange(start: 3.5, end: 4.5))

        model.deleteSubtitleRow(for: splitRight.id)

        #expect(!model.subtitles.contains { $0.id == splitRight.id })
        #expect(model.whisperProgressiveProtectedRanges[splitRight.id] == nil)

        guard let overwriteAnchor = model.subtitles.first(where: { $0.id == middleID }),
              let overwriteTarget = model.subtitles.first(where: { $0.id == trailingID }) else {
            Issue.record("Expected Large progressive rows before overwrite.")
            return
        }
        let overwriteSelection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: overwriteAnchor.id,
            selectedSegmentIDs: [overwriteAnchor.id, overwriteTarget.id],
            targetSegmentID: overwriteTarget.id,
            direction: .next,
            startFrame: FrameClockSync.frame(for: overwriteAnchor.start, fps: 30, mode: .nearest),
            endFrame: FrameClockSync.frame(for: overwriteTarget.end, fps: 30, mode: .nearest)
        )

        model.overwriteSubtitleSelection(overwriteSelection)

        guard let retained = model.subtitles.first(where: { $0.id == middleID }) else {
            Issue.record("Expected overwrite to retain the Large progressive anchor row.")
            return
        }
        #expect(!model.subtitles.contains { $0.id == trailingID })
        #expect(retained.text == "large middle")
        #expect(abs(retained.start - overwriteAnchor.start) < 0.0001)
        #expect(abs(retained.end - overwriteTarget.end) < 0.0001)
        #expect(retained.source == ContentViewModel.whisperProgressiveRecognitionSourceLabel)
        #expect(model.whisperProgressiveProtectedRanges[middleID] == RecognitionTimeRange(
            start: retained.start,
            end: retained.end
        ))
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
    }

    @Test func generatedRowsSupportMoveAndCapTrailingMoveWithoutFollowingSubtitle() {
        let model = ContentViewModel(previewMode: false)
        model.selectWhisperRecognitionModel(.largeMultilingual)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "large-progressive-move.mp4"
        )
        let firstID = UUID()
        let middleID = UUID()
        let trailingID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: firstID,
                start: 0,
                end: 1,
                text: "large first",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: middleID,
                start: 2,
                end: 3,
                text: "large middle",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: trailingID,
                start: 4,
                end: 5,
                text: "large trailing",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleSegmentMove(segmentID: middleID)
        model.finishSubtitleSegmentMove(segmentID: middleID, targetStartFrame: 0)

        #expect(model.subtitles.map(\.id) == [middleID, firstID, trailingID])
        #expect(model.subtitles[0].start == 0)
        #expect(model.subtitles[0].end == 1)
        #expect(model.subtitles[1].start == 1)
        #expect(model.subtitles[1].end == 2)
        #expect(model.whisperProgressiveProtectedRanges[middleID] == RecognitionTimeRange(start: 0, end: 1))

        let trailingModel = ContentViewModel(previewMode: false)
        trailingModel.selectWhisperRecognitionModel(.largeMultilingual)
        trailingModel.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 360,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "large-progressive-last-move.mp4"
        )
        let lastOnlyID = UUID()
        trailingModel.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: lastOnlyID,
                start: 4,
                end: 5,
                text: "large final",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        trailingModel.beginSubtitleSegmentMove(segmentID: lastOnlyID)
        trailingModel.finishSubtitleSegmentMove(segmentID: lastOnlyID, targetStartFrame: 300)

        #expect(trailingModel.subtitles.map(\.id) == [lastOnlyID])
        #expect(trailingModel.subtitles[0].start == 4)
        #expect(trailingModel.subtitles[0].end == 5)
        #expect(trailingModel.canUndoSubtitleEdit == false)
        #expect(trailingModel.whisperProgressiveProtectedRanges[lastOnlyID] == nil)
    }

    private func makeWhisperProgressiveSnapshotPacket(
        rows: [WhisperRecognitionDraftRow],
        sequence: Int = 1
    ) -> WhisperRecognitionProgressiveSnapshotPacket {
        let windowID = UUID()
        return WhisperRecognitionProgressiveSnapshotPacket(
            jobID: UUID(),
            windowID: windowID,
            windowRange: RecognitionTimeRange(start: 0, end: 30),
            snapshot: WhisperRecognitionDraftTimelineSnapshot(
                rows: rows,
                dirtyRanges: [WhisperRecognitionDirtyRange(start: 0, end: 30)],
                generatedThrough: 30
            ),
            progress: WhisperRecognitionProgressState(
                stage: .recognizing,
                fraction: 0.5,
                isComplete: false
            ),
            sequence: sequence,
            isFinal: false
        )
    }
}
