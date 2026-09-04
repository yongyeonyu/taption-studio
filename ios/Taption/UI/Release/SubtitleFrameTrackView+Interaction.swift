import SwiftUI
import TaptionCoreEngine
import UIKit

extension SubtitleFrameTrackView {
    private static func sliceDeleteIsActive(
        selectedSubtitleID: UUID?,
        segmentID: UUID,
        playheadFrame: Int,
        segmentStart: TimeInterval,
        segmentEnd: TimeInterval,
        framesPerSecond: Double,
        visualOffsetY: CGFloat
    ) -> Bool {
        guard selectedSubtitleID == segmentID, visualOffsetY <= -6 else {
            return false
        }
        let startFrame = TaptionCoreEngine.FrameTimeQuantizer.frame(
            for: segmentStart,
            fps: framesPerSecond
        )
        let endFrame = TaptionCoreEngine.FrameTimeQuantizer.frame(
            for: segmentEnd,
            fps: framesPerSecond
        )
        return playheadFrame >= startFrame && playheadFrame <= endFrame
    }


    /// Interactive arrow availability for every visible real block.
    ///
    /// Build-500 parity: touching neighbours never remove either segment's
    /// boundary control. Each target already expands toward its own segment
    /// interior, so the two controls stay independently hittable without an
    /// overlapping touch rectangle. Only the segment's own width rule applies;
    /// the selected micro-segment retains the existing exterior placement.
    func boundaryArrowVisibilityByID(
        from layouts: [VisibleBlockLayout],
        arrowWidth: CGFloat,
        selectedSegmentID: UUID?
    ) -> [UUID: SubtitleSegmentArrowSideVisibility] {
        SubtitleSegmentArrowVisibilityPolicy.interactiveArrowVisibilityByID(
            orderedBlocks: layouts.map { layout in
                SubtitleSegmentArrowNeighborInput(
                    id: layout.block.segment.id,
                    startX: layout.startX,
                    endX: layout.endX,
                    width: layout.width,
                    isGap: layout.block.segment.isGap,
                    arrowInteriorInset: layout.arrowInset
                )
            },
            arrowWidth: arrowWidth,
            selectedSegmentID: selectedSegmentID
        )
    }

    /// Blocks appended to the boundary-handle list purely for arrow
    /// rendering (owner 2026-07-25: arrows at every zoom level, hidden only
    /// when the left/right pair would overlap). Gated by
    /// `SubtitleSegmentArrowVisibilityPolicy` (own width plus both neighbour
    /// gaps); diamond flags are stripped so diamonds keep their previous
    /// editing/reducer gates.
    func arrowOnlyHandleBlockLayouts(
        from layouts: [VisibleBlockLayout],
        arrowVisibility: [UUID: SubtitleSegmentArrowSideVisibility]
    ) -> [VisibleBlockLayout] {
        layouts.compactMap { layout in
            guard !layout.block.segment.isGap,
                  arrowVisibility[layout.block.segment.id]?.showsAnyArrow == true
            else { return nil }
            guard layout.showsStartDiamond || layout.showsEndDiamond else { return layout }
            return VisibleBlockLayout(
                id: layout.id,
                block: layout.block,
                startX: layout.startX,
                endX: layout.endX,
                width: layout.width,
                visualX: layout.visualX,
                visualWidth: layout.visualWidth,
                arrowInset: layout.arrowInset,
                arrowStackOffset: layout.arrowStackOffset,
                arrowStackShift: layout.arrowStackShift,
                showsStartDiamond: false,
                showsEndDiamond: false
            )
        }
    }

    var subtitleTrackInteractionState: TouchWidgetPopupInteractionState {
        let isTouchWidgetPopupPresented = context.subtitleSplitDraft != nil
            || context.silencePlayheadAddDraft != nil
            || context.subtitleMergeProposal != nil
            || context.subtitleSelectionActionState != nil
        return isTouchWidgetPopupPresented ? .popupPresented : .idle
    }

    func beginBodySubtitleDrag(
        segmentID: UUID,
        contentX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) {
        gestureManager.beginSegmentLongPressMerge(
            segmentID: segmentID,
            subtitles: context.subtitles,
            videoState: context.videoState,
            inputRoute: "body_drag",
            dragScreenX: contentX,
            contentWidth: layout.contentWidth,
            totalFrames: totalFrames,
            contentOffsetX: layout.contentOffsetX,
            pinsMidpointToPlayhead: false
        )
    }

    func updateBodySubtitleDrag(
        contentX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> Bool {
        guard let selection = gestureManager.activeSegmentLongPressSelectionAction,
              let segmentID = gestureManager.dragSegmentID(
                  from: gestureManager.activeSegmentMoveDragKey
              ),
              segmentID == selection.anchorSegmentID,
              let initialScreenX = gestureManager.segmentMoveInitialDragScreenX
        else {
            return false
        }
        let translationX = contentX + layout.contentOffsetX - initialScreenX
        let targetFrame = SubtitleSegmentDragPreviewPolicy
            .wholeSegmentMoveTargetStartFrame(
                originalStartFrame: selection.startFrame,
                translationX: translationX,
                totalFrames: totalFrames,
                contentWidth: layout.contentWidth
            )
        _ = gestureManager.updateSegmentLongPressMerge(
            segmentID: segmentID,
            translationX: translationX,
            targetFrame: targetFrame,
            subtitles: context.subtitles,
            videoState: context.videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
            contentWidth: layout.contentWidth,
            contentOffsetX: layout.contentOffsetX
        )
        return true
    }

    func finishBodySubtitleDrag(
        contentX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> Bool {
        guard let selection = gestureManager.activeSegmentLongPressSelectionAction,
              let segmentID = gestureManager.dragSegmentID(
                  from: gestureManager.activeSegmentMoveDragKey
              ),
              segmentID == selection.anchorSegmentID,
              let initialScreenX = gestureManager.segmentMoveInitialDragScreenX
        else {
            return false
        }
        let translationX = contentX + layout.contentOffsetX - initialScreenX
        let targetFrame = SubtitleSegmentDragPreviewPolicy
            .wholeSegmentMoveTargetStartFrame(
                originalStartFrame: selection.startFrame,
                translationX: translationX,
                totalFrames: totalFrames,
                contentWidth: layout.contentWidth
            )
        gestureManager.finishSegmentLongPressMerge(
            segmentID: segmentID,
            translationX: translationX,
            targetFrame: targetFrame,
            subtitles: context.subtitles,
            videoState: context.videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
            contentWidth: layout.contentWidth,
            contentOffsetX: layout.contentOffsetX
        )
        return true
    }

    func interactiveBlockView(
        blockLayout: VisibleBlockLayout,
        renderedActiveSubtitleID: UUID?,
        renderedSelectedSubtitleID: UUID?,
        renderedLongPressSelectionIDs: Set<UUID>,
        renderedOverlapSegmentIDs: Set<UUID>,
        renderedBoundaryDragAdjustedSegmentIDs: Set<UUID>,
        renderedMovePreviewSegmentIDs: Set<UUID>,
        staticDisplayLines: [String]?,
        usesRetainedStaticTextLayer: Bool,
        suppressesTextForFocusLOD: Bool,
        suppressesCanonicalPixels: Bool,
        suppressesGapTouchForLaneOverlay: Bool,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        arrowSize: CGSize,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        allowsSubtitleSegmentMovement: Bool
    ) -> some View {
        let block = blockLayout.block
        let segmentID = block.segment.id
        let isSelectionMoveParticipant = context.subtitleSelectionMoveState?
            .selectedSegmentIDs.contains(segmentID) == true
        let isLongPressSelectionMoveParticipant = gestureManager
            .activeSegmentLongPressSelectionAction?
            .selectedSegmentIDs.contains(segmentID) == true
        let displayWidth = block.segment.isGap
            ? blockLayout.width
            : blockLayout.visualWidth
        let textEdgeInset = SubtitleSegmentTextSafeAreaPolicy.edgeInset(
            segmentWidth: displayWidth,
            arrowInset: blockLayout.arrowInset,
            arrowWidth: arrowSize.width
        )
        let contentStartX = block.segment.isGap
            ? blockLayout.startX
            : blockLayout.visualX
        let isSliceDeleteActive = Self.sliceDeleteIsActive(
            selectedSubtitleID: renderedSelectedSubtitleID,
            segmentID: segmentID,
            playheadFrame: context.videoState.currentFrame,
            segmentStart: block.segment.start,
            segmentEnd: block.segment.end,
            framesPerSecond: context.videoState.normalizedFPS,
            visualOffsetY: context.trackpadSliceVisualOffsetY
        )
        let handleSelectSegment: (UUID, Int?) -> Void = {
            selectedSegmentID, preferredFrame in
            if !isSelectionMoveParticipant
                && !isLongPressSelectionMoveParticipant {
                callbacks.onCancelSubtitleSelectionMove()
            }
            callbacks.onSelectSubtitleSegment(selectedSegmentID, preferredFrame)
        }
        let isTextEditingBlock = KeyboardNavigationOverlayPolicy
            .shouldRenderTimelineTextInput(
                editingSubtitleID: context.editingSubtitleID,
                segmentID: segmentID,
                keyboardNavigationMode: context.keyboardNavigationMode,
                hostsEditModeSubtitleOverlayEditor:
                    context.hostsEditModeSubtitleOverlayEditor
            )
        let isMovePreviewBlock = renderedMovePreviewSegmentIDs.contains(segmentID)
            || gestureManager.isSegmentMovingAsWhole(segmentID)

        return SegmentTimelineBlockView(
            block: block,
            accentTheme: accentTheme,
            paletteIdentity: paletteIdentity,
            isActive: segmentID == renderedActiveSubtitleID
                || segmentID == renderedSelectedSubtitleID,
            isSelected: segmentID == renderedSelectedSubtitleID,
            isTextEditing: isTextEditingBlock,
            isSliceDeleteActive: isSliceDeleteActive,
            hasUnsavedTextChange: context.unsavedSubtitleChanges
                .hasTextChange(for: segmentID),
            isLongPressSelected: renderedLongPressSelectionIDs.contains(segmentID),
            isOverlappingSegment: renderedOverlapSegmentIDs.contains(segmentID),
            isBoundaryDragAdjustedSegment:
                renderedBoundaryDragAdjustedSegmentIDs.contains(segmentID),
            staticDisplayLines: staticDisplayLines,
            usesRetainedStaticTextLayer: usesRetainedStaticTextLayer,
            suppressesTextForFocusLOD: suppressesTextForFocusLOD,
            suppressesCanonicalPixels: suppressesCanonicalPixels,
            isSelectionMoveParticipant: isSelectionMoveParticipant,
            isLongPressSelectionMoveParticipant:
                isLongPressSelectionMoveParticipant,
            onTouchSelectSegment: callbacks.onTouchSelectSubtitleSegment,
            onSelectSegment: handleSelectSegment,
            onAddSubtitleFromSilenceSegment:
                callbacks.onAddSubtitleFromSilenceSegment,
            activeEditingSegmentID: context.editingSubtitleID,
            focusedEditingSegmentID: context.focusedEditingSubtitleID,
            keyboardNavigationController: context.keyboardNavigationController,
            suppressesTextFocusAcquisition:
                context.suppressesInlineTextFocusAcquisition,
            onDismissEditingTouch: callbacks.onDismissEditingTouch,
            onBeginTextEditing: callbacks.onBeginSubtitleTextEditing,
            onEditText: callbacks.onEditSubtitleText,
            onTextFocusChanged: callbacks.onTimelineTextFocusChanged,
            onKeyboardEscapePressed: callbacks.onKeyboardEscapePressed,
            onKeyboardReturnCommit: callbacks.onKeyboardReturnCommit,
            displayWidth: displayWidth,
            textEdgeInset: textEdgeInset,
            contentWidth: layout.contentWidth,
            contentStartX: contentStartX,
            contentTopY: segmentCenterY - segmentBlockHeight / 2,
            interactionViewportOffsetX: layout.contentOffsetX,
            totalFrames: totalFrames,
            drawsCanvasChrome: false,
            isInteractionLocked:
                !subtitleTrackInteractionState.allowsSubtitleTrackGestures,
            allowsBodyDrag: allowsSubtitleSegmentMovement && !block.segment.isGap,
            allowsSurfacePan: true,
            usesLiveMovePreview: true,
            allowsLongPressMerge:
                allowsSubtitleSegmentMovement && !block.segment.isGap,
            suppressesGapTouchForLaneOverlay: suppressesGapTouchForLaneOverlay,
            onBeginLongPressMerge: { dragScreenX in
                gestureManager.beginSegmentLongPressMerge(
                    segmentID: segmentID,
                    subtitles: context.subtitles,
                    videoState: context.videoState,
                    inputRoute: "per_block_overlay",
                    dragScreenX: dragScreenX,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    contentOffsetX: layout.contentOffsetX,
                    pinsMidpointToPlayhead: false
                )
            },
            onUpdateLongPressMerge: { translationX, targetFrame in
                gestureManager.updateSegmentLongPressMerge(
                    segmentID: segmentID,
                    translationX: translationX,
                    targetFrame: targetFrame,
                    subtitles: context.subtitles,
                    videoState: context.videoState,
                    totalFrames: totalFrames,
                    enableMagnetSnapping:
                        editorInterfaceSettings.enableMagnetSnapping,
                    magnetSnappingStrengthStep:
                        editorInterfaceSettings.magnetSnappingStrengthStep,
                    contentWidth: layout.contentWidth,
                    contentOffsetX: layout.contentOffsetX
                )
            },
            onFinishLongPressMerge: { translationX, targetFrame in
                gestureManager.finishSegmentLongPressMerge(
                    segmentID: segmentID,
                    translationX: translationX,
                    targetFrame: targetFrame,
                    subtitles: context.subtitles,
                    videoState: context.videoState,
                    totalFrames: totalFrames,
                    enableMagnetSnapping:
                        editorInterfaceSettings.enableMagnetSnapping,
                    magnetSnappingStrengthStep:
                        editorInterfaceSettings.magnetSnappingStrengthStep,
                    contentWidth: layout.contentWidth,
                    contentOffsetX: layout.contentOffsetX
                )
            },
            onCancelLongPressMerge: {
                gestureManager.cancelSegmentLongPressMerge(segmentID: segmentID)
            },
            onBeginSurfacePan: { location in
                beginSubtitleEditModeSegmentPan(
                    at: location,
                    totalFrames: totalFrames
                )
            },
            onUpdateSurfacePan: { location, finished in
                updateSubtitleEditModeSegmentPan(
                    at: location,
                    finished: finished,
                    layout: layout,
                    totalFrames: totalFrames
                )
            }
        )
        .equatable()
        .frame(width: displayWidth, height: segmentBlockHeight)
        .position(
            x: block.segment.isGap
                ? blockLayout.startX + blockLayout.width / 2
                : blockLayout.visualX + blockLayout.visualWidth / 2,
            y: segmentCenterY
        )
        .zIndex(
            isMovePreviewBlock
                ? Double(SubtitleSegmentVisualContract.movingSegmentZ)
                : Double(SubtitleSegmentVisualContract.normalSegmentZ)
        )
    }

}
