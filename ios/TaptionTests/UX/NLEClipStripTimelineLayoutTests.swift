import Foundation
import Testing
@testable import Taption

struct NLEClipStripTimelineLayoutTests {
    @Test func clipStripXCoordinatesUseTimelineContentWidthInsteadOfViewportWidth() {
        let contentX = NLEClipStripTimelineLayout.contentX(
            forFrame: 600,
            totalFrames: 1_200,
            contentWidth: 4_000,
            viewportWidth: 1_000
        )

        #expect(contentX == 2_000)
    }

    @Test func selectedClipStyleUsesFluorescentGreen() {
        #expect(NLEClipStripVisualStyle.selectedFillHex == "#44FF88")
    }

    @Test func clipStripSourceKeepsTrimHandlesOnlyAndLongPressProposalPath() throws {
        let source = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")

        #expect(source.contains(".highPriorityGesture(clipTrimMergeProposalGesture(edge: edge, totalFrames: totalFrames))"))
        #expect(source.contains(".gesture(clipTrimDragGesture(edge: edge, totalFrames: totalFrames))"))
        #expect(source.contains("LongPressGesture("))
        #expect(source.contains("guard lengthenFrameDelta > 0 else { return }"))
        #expect(source.contains("_ = onRequestClipMergeProposal(edge, lengthenFrameDelta)"))
        #expect(!source.contains("button.nle_clip.move.previous"))
        #expect(!source.contains("button.nle_clip.move.next"))
        #expect(!source.contains("button.nle_clip.leading.lengthen"))
        #expect(!source.contains("button.nle_clip.trailing.lengthen"))
        #expect(!source.contains("diamond.fill"))
    }

    @Test func twoFingerSliceKeepsSelectedNLEClipSplitBeforeSubtitleSplit() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")

        let nleSplit = try #require(source.range(of: "if requestSelectedNLEClipSplitIfAvailable(playheadFrame: playheadFrame)"))
        let subtitleSplit = try #require(source.range(of: "requestSubtitleSplit(segmentID: slice.segmentID"))
        #expect(nleSplit.lowerBound < subtitleSplit.lowerBound)
    }

    @Test func nleClipPopupSourceDoesNotExposeOverwriteAction() throws {
        let source = try sourceText("Taption/UI/Release/TouchWidgetPopupViews.swift")

        #expect(source.contains("struct NLEClipMergeProposalActionMenuState"))
        #expect(source.contains("let mergeEnabled: Bool"))
        #expect(source.contains("let deleteEnabled: Bool"))
        #expect(!source.contains("button.nle_clip_merge.overwrite"))
        #expect(!source.contains("let overwriteEnabled: Bool"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
