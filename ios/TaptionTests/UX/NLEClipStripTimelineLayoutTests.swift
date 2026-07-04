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
        #expect(NLEClipStripVisualStyle.playheadFillHex == "#FFD84A")
    }

    @Test func clipStripSourceKeepsTrimHandlesOnlyAndLongPressProposalPath() throws {
        let source = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")

        #expect(source.contains(".highPriorityGesture(clipTrimMergeProposalGesture(edge: edge, totalFrames: totalFrames))"))
        #expect(source.contains(".gesture(clipTrimDragGesture(edge: edge, totalFrames: totalFrames))"))
        #expect(source.contains(".simultaneousGesture(clipMoveDragGesture(block: block, visualWidth: visualWidth))"))
        #expect(source.contains("NLEClipTrimArrowHandleView("))
        #expect(source.contains("SubtitleBoundaryArrowShape(edge: subtitleEdge)"))
        #expect(source.contains("LongPressGesture("))
        #expect(source.contains("guard lengthenFrameDelta > 0 else { return }"))
        #expect(source.contains("_ = onRequestClipMergeProposal(edge, lengthenFrameDelta)"))
        #expect(!source.contains("button.nle_clip.move.previous"))
        #expect(!source.contains("button.nle_clip.move.next"))
        #expect(!source.contains("button.nle_clip.leading.lengthen"))
        #expect(!source.contains("button.nle_clip.trailing.lengthen"))
        #expect(!source.contains("diamond.fill"))
    }

    @Test func waveformPanelHostsUnifiedClipStripOverlay() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let timelineSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")

        #expect(waveformSource.contains("private func nleClipOverlay("))
        #expect(waveformSource.contains("private func nleClipWidgetSegmentBoxes("))
        #expect(waveformSource.contains("NLEClipStripView("))
        #expect(waveformSource.contains("nleClipSegmentBoxes("))
        #expect(waveformSource.contains("selectedClipWaveformRange()"))
        #expect(waveformSource.contains("scrubGesturePriority: .highPriority"))
        #expect(waveformSource.contains("scrubTouchExclusionRects: { layout, size in"))
        #expect(waveformSource.contains("nleClipTrimHandleScrubExclusionRects("))
        #expect(waveformSource.contains("BoundaryHandleInteractionTuning.touchTargetSize"))
        #expect(waveformSource.contains("onMoveClip: { direction in"))
        #expect(waveformSource.contains("return onMoveSelectedNLEClip(direction)"))
        #expect(!timelineSource.contains("private func nleClipStrip(viewportWidth: CGFloat)"))
        #expect(!timelineSource.contains("nleClipStrip(viewportWidth: timelineContentWidth)"))
    }

    @Test func viewportScrubOverlayAllowsExclusionRectsForNLETrimHandles() throws {
        let source = try sourceText("Taption/UI/Release/TimelineViewportCanvas.swift")

        #expect(source.contains("scrubTouchExclusionRects: @escaping (TimelineViewportLayout, CGSize) -> [CGRect]"))
        #expect(source.contains("touchExclusionRects: scrubTouchExclusionRects(layout, proxy.size)"))
        #expect(source.contains("uiView.touchExclusionRects = touchExclusionRects"))
        #expect(source.contains("override func point(inside point: CGPoint, with event: UIEvent?) -> Bool"))
        #expect(source.contains("return !touchExclusionRects.contains { $0.contains(point) }"))
    }

    @Test func globalCanvasShowsNLEClipSelectionDimming() throws {
        let canvasSource = try sourceText("Taption/UI/Release/SubtitleGlobalCanvasView.swift")
        let panelSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")

        #expect(canvasSource.contains("drawClipOverlays("))
        #expect(canvasSource.contains("Color.blue.opacity(0.50)"))
        #expect(canvasSource.contains("Color.gray.opacity(0.50)"))
        #expect(panelSource.contains("nleTimelineClips: context.nleTimelineClips"))
        #expect(panelSource.contains("selectedNLEClipID: context.selectedNLEClipID"))
    }

    @Test func unifiedClipOverlayUsesDimLabelsGrayBoxesAndSelectedWaveformTint() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let waveformRenderSource = try sourceText("Taption/UI/Release/DetailedWaveformView.swift")
        let timelineSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        let stripSource = try sourceSlice(
            in: timelineSource,
            from: "struct NLEClipStripView",
            to: "private struct WhisperRecognitionMenuButton"
        )

        #expect(waveformSource.contains("Color.gray.opacity(block.isSelected ? 0.10 : 0.055)"))
        #expect(waveformSource.contains("widgetHeight: size.height"))
        #expect(waveformSource.contains("height: max(1, widgetHeight - 2)"))
        #expect(waveformRenderSource.contains("selectedClipRange?.contains(columnTime) == true"))
        #expect(waveformRenderSource.contains("playheadClipRange?.contains(columnTime) == true"))
        #expect(waveformSource.contains("playheadClipWaveformRange()"))
        #expect(waveformSource.contains("NLEMulticlipTimelinePlanner.syncedClipID("))
        #expect(waveformRenderSource.contains("NLEClipStripVisualStyle.selectedFill.opacity"))
        #expect(waveformRenderSource.contains("NLEClipStripVisualStyle.playheadFill.opacity"))
        let selectedPriority = try #require(waveformRenderSource.range(of: "if isSelectedClip"))
        let playheadPriority = try #require(waveformRenderSource.range(of: "if isPlayheadClip"))
        #expect(selectedPriority.lowerBound < playheadPriority.lowerBound)
        #expect(stripSource.contains("Text(block.displayName)"))
        #expect(stripSource.contains("editorInterfaceSettings.palette.mutedText.opacity"))
        #expect(!stripSource.contains("Image(systemName: \"film\")"))
        #expect(!stripSource.contains("NLEClipStripVisualStyle.selectedForeground"))
        #expect(!stripSource.contains("NLEClipStripVisualStyle.selectedFill.opacity(0.96)"))
    }

    @Test func twoFingerSliceKeepsSelectedNLEClipSplitBeforeSubtitleSplit() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")

        #expect(source.contains("switch timelineSliceEditTarget"))
        #expect(source.contains("case .clip:"))
        #expect(source.contains("case .subtitle:"))
        let nleSplit = try #require(source.range(of: "if requestSelectedNLEClipSplitIfAvailable(playheadFrame: playheadFrame)"))
        let subtitleSplit = try #require(source.range(of: "requestSubtitleSplit(segmentID: slice.segmentID"))
        #expect(nleSplit.lowerBound < subtitleSplit.lowerBound)
    }

    @Test func waveformAndSubtitleSurfacesSetSliceEditTarget() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let subtitleSource = try sourceText("Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift")

        #expect(waveformSource.contains("onClipSliceEditTargetFocusedAtFrame(frame)"))
        #expect(waveformSource.contains("onClipSliceEditTargetActivated()"))
        #expect(subtitleSource.contains("focusSubtitleSliceEditTarget(source: \"subtitle_segment_touch\")"))
        #expect(subtitleSource.contains("focusSubtitleSliceEditTarget(source: \"subtitle_segment_select\")"))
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
