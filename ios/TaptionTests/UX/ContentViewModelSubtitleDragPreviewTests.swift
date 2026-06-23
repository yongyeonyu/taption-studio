import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
struct ContentViewModelSubtitleDragPreviewTests {
    @Test func renderOnlyBoundaryPreviewLeavesModelUntilFinish() {
        let firstID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let secondID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let viewModel = makeViewModel(subtitles: [
            segment(id: firstID, index: 0, startFrame: 0, endFrame: 30),
            segment(id: secondID, index: 1, startFrame: 30, endFrame: 60)
        ])
        viewModel.subtitleDragRenderOnlyPreviewOverride = true

        viewModel.beginSubtitleBoundaryDrag(segmentID: firstID, edge: .end, behavior: .pairedBoundary)
        viewModel.updateSubtitleBoundaryDrag(segmentID: firstID, edge: .end, behavior: .pairedBoundary, targetFrame: 40)

        #expect(frameRange(for: firstID, in: viewModel.subtitles) == 0...30)
        #expect(frameRange(for: secondID, in: viewModel.subtitles) == 30...60)
        #expect(frameRange(for: firstID, in: viewModel.timelineSubtitles) == 0...40)
        #expect(frameRange(for: secondID, in: viewModel.timelineSubtitles) == 40...60)

        viewModel.finishSubtitleBoundaryDrag(segmentID: firstID, edge: .end, behavior: .pairedBoundary, targetFrame: 40)

        #expect(viewModel.subtitleDragPreviewSubtitles == nil)
        #expect(frameRange(for: firstID, in: viewModel.subtitles) == 0...40)
        #expect(frameRange(for: secondID, in: viewModel.subtitles) == 40...60)
    }

    @Test func renderOnlySegmentMovePreviewLeavesModelUntilFinish() {
        let firstID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let secondID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        let original = [
            segment(id: firstID, index: 0, startFrame: 0, endFrame: 30),
            segment(id: secondID, index: 1, startFrame: 30, endFrame: 60)
        ]
        let viewModel = makeViewModel(subtitles: original)
        viewModel.subtitleDragRenderOnlyPreviewOverride = true

        viewModel.beginSubtitleSegmentMove(segmentID: firstID)
        viewModel.updateSubtitleSegmentMove(segmentID: firstID, targetStartFrame: 35)

        let preview = try! #require(viewModel.subtitleDragPreviewSubtitles)
        #expect(viewModel.subtitles == original)
        #expect(preview != original)
        #expect(viewModel.displayedSubtitles == preview)

        viewModel.finishSubtitleSegmentMove(segmentID: firstID, targetStartFrame: 35)

        #expect(viewModel.subtitleDragPreviewSubtitles == nil)
        #expect(viewModel.subtitles != original)
    }

    @Test func renderOnlySelectionMovePreviewLeavesModelUntilFinish() {
        let firstID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
        let secondID = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        let original = [
            segment(id: firstID, index: 0, startFrame: 30, endFrame: 60),
            segment(id: secondID, index: 1, startFrame: 90, endFrame: 120)
        ]
        let viewModel = makeViewModel(subtitles: original)
        viewModel.subtitleDragRenderOnlyPreviewOverride = true

        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: secondID,
            selectedSegmentIDs: [secondID],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 120
        )

        viewModel.beginSubtitleSelectionMove(selection)
        viewModel.updateSubtitleSelectionMove(selection, targetStartFrame: 40)

        let preview = try! #require(viewModel.subtitleDragPreviewSubtitles)
        #expect(viewModel.subtitles == original)
        #expect(preview != original)
        #expect(viewModel.displayedSubtitles == preview)

        viewModel.finishSubtitleSelectionMove(selection, targetStartFrame: 40)

        #expect(viewModel.subtitleDragPreviewSubtitles == nil)
        #expect(viewModel.subtitles != original)
    }

    @Test func deleteSubtitleRowClearsRenderOnlyPreviewBeforeMutatingSource() {
        let firstID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        let secondID = UUID(uuidString: "88888888-8888-8888-8888-888888888888")!
        let viewModel = makeViewModel(
            subtitles: [
                segment(id: firstID, index: 0, startFrame: 0, endFrame: 30),
                segment(id: secondID, index: 1, startFrame: 30, endFrame: 60)
            ],
            previewMode: false
        )
        seedRenderOnlyPreview(on: viewModel, primaryID: firstID)

        viewModel.deleteSubtitleRow(for: secondID)

        #expect(viewModel.subtitleDragPreviewSubtitles == nil)
        #expect(!viewModel.timelineSubtitles.contains { $0.text == "Preview Only" })
        #expect(viewModel.subtitles.map(\.id) == [firstID])
    }

    @Test func deleteSubtitleSelectionClearsRenderOnlyPreviewBeforeMutatingSource() {
        let firstID = UUID(uuidString: "99999999-9999-9999-9999-999999999999")!
        let secondID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        let viewModel = makeViewModel(
            subtitles: [
                segment(id: firstID, index: 0, startFrame: 0, endFrame: 30),
                segment(id: secondID, index: 1, startFrame: 30, endFrame: 60)
            ],
            previewMode: false
        )
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: secondID,
            selectedSegmentIDs: [secondID],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 30,
            endFrame: 60
        )
        seedRenderOnlyPreview(on: viewModel, primaryID: firstID)

        viewModel.deleteSubtitleSelection(selection)

        #expect(viewModel.subtitleDragPreviewSubtitles == nil)
        #expect(!viewModel.timelineSubtitles.contains { $0.text == "Preview Only" })
        #expect(viewModel.subtitles.map(\.id) == [firstID])
    }

    @Test func undoRedoClearRenderOnlyPreviewBeforeRestoringSource() {
        let firstID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let secondID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
        let viewModel = makeViewModel(
            subtitles: [
                segment(id: firstID, index: 0, startFrame: 0, endFrame: 30),
                segment(id: secondID, index: 1, startFrame: 30, endFrame: 60)
            ],
            previewMode: false
        )
        viewModel.updateSubtitleText(for: firstID, to: "Edited source")
        seedRenderOnlyPreview(on: viewModel, primaryID: firstID)

        #expect(viewModel.undoSubtitleEdit())
        #expect(viewModel.subtitleDragPreviewSubtitles == nil)
        #expect(!viewModel.timelineSubtitles.contains { $0.text == "Preview Only" })
        #expect(viewModel.subtitles.first(where: { $0.id == firstID })?.text == "S0")

        seedRenderOnlyPreview(on: viewModel, primaryID: firstID)

        #expect(viewModel.redoSubtitleEdit())
        #expect(viewModel.subtitleDragPreviewSubtitles == nil)
        #expect(!viewModel.timelineSubtitles.contains { $0.text == "Preview Only" })
        #expect(viewModel.subtitles.first(where: { $0.id == firstID })?.text == "Edited source")
    }

    @Test func srtExportAndAutosaveDocumentIgnoreRenderOnlyPreviewRows() {
        let firstID = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
        let secondID = UUID(uuidString: "EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE")!
        let viewModel = makeViewModel(
            subtitles: [
                segment(id: firstID, index: 0, startFrame: 0, endFrame: 30),
                segment(id: secondID, index: 1, startFrame: 30, endFrame: 60)
            ],
            previewMode: false
        )
        seedRenderOnlyPreview(on: viewModel, primaryID: firstID)

        #expect(viewModel.timelineSubtitles.contains { $0.text == "Preview Only" })
        let content = viewModel.srtExportDocument.content

        #expect(content.contains("S0"))
        #expect(!content.contains("Preview Only"))
    }

    private func makeViewModel(subtitles: [SubtitleSegment], previewMode: Bool = true) -> ContentViewModel {
        let viewModel = ContentViewModel(previewMode: previewMode)
        viewModel.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "preview.mp4"
        )
        viewModel.subtitles = subtitles
        return viewModel
    }

    private func seedRenderOnlyPreview(on viewModel: ContentViewModel, primaryID: UUID) {
        let previewRows = viewModel.subtitles.map { segment in
            segment.id == primaryID
                ? segment.updatingText("Preview Only")
                : segment
        }
        viewModel.applySubtitleDragRenderOnlyPreview(
            previewRows,
            event: "test_render_only_preview_seeded",
            primaryID: primaryID,
            selectedIDs: [primaryID],
            edge: nil,
            behavior: nil,
            targetFrame: 0,
            sourceCount: viewModel.subtitles.count
        )
        #expect(viewModel.subtitleDragPreviewSubtitles != nil)
    }

    private func segment(
        id: UUID,
        index: Int,
        startFrame: Int,
        endFrame: Int
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: Double(startFrame) / 30.0,
            end: Double(endFrame) / 30.0,
            text: "S\(index)"
        )
    }

    private func frameRange(for id: UUID, in subtitles: [SubtitleSegment]) -> ClosedRange<Int>? {
        subtitles
            .first(where: { $0.id == id })
            .map { FrameClockSync.segmentFrameRange(for: $0, fps: 30) }
    }
}
