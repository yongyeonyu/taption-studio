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
        let popupSource = try sourceSlice(
            in: source,
            from: "struct NLEClipMergeProposalPopupView",
            to: "struct NLEClipMergeProposalActionMenuState"
        )
        let stateSource = try sourceSlice(
            in: source,
            from: "struct NLEClipMergeProposalActionMenuState",
            to: "struct SubtitleTimeEditDraftState"
        )

        #expect(popupSource.contains("button.nle_clip_merge.merge"))
        #expect(popupSource.contains("button.nle_clip_merge.delete"))
        #expect(!popupSource.contains("button.nle_clip_merge.overwrite"))
        #expect(!popupSource.contains("segmentSelectionActionOverwriteTitle"))
        #expect(stateSource.contains("let mergeEnabled: Bool"))
        #expect(stateSource.contains("let deleteEnabled: Bool"))
        #expect(!stateSource.contains("overwriteEnabled"))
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

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }
}
