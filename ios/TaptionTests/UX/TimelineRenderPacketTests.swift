import CoreGraphics
import Foundation
import MetalKit
import QuartzCore
import Testing
@testable import Taption

struct TimelineRenderPacketTests {
    @Test func packetCarriesBackendLayoutAndSegmentState() throws {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -100,
            playheadContentX: 300,
            playheadScreenX: 200,
            isPlayheadVisible: true
        )
        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            rectPrimitives: [
                TimelineRenderRectPrimitive(
                    role: .waveformBaseline,
                    rect: CGRect(x: 0, y: 24, width: 200, height: 1),
                    fill: TimelineRenderColor(red: 1, green: 1, blue: 1, alpha: 0.25)
                )
            ],
            totalFrames: 300,
            currentFrame: 90,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: segment.id,
            selectedSubtitleID: segment.id,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        #expect(packet.backend == .metal)
        #expect(packet.interactionMode == .normal)
        #expect(packet.metrics.visibleSegmentCount == 1)
        #expect(packet.metrics.swiftUIOverlayNodeEstimate == 4)
        #expect(packet.metrics.displayHz == 120)
        #expect(packet.rectPrimitives.first?.role == .waveformBaseline)
        #expect(packet.rectPrimitives.first?.rect == CGRect(x: 0, y: 24, width: 200, height: 1))
        #expect(packet.playhead.frame == 90)
        #expect(packet.playhead.viewportX == 200)
        let playheadLine = try #require(packet.playhead.rects.first)
        #expect(playheadLine.role == .playheadLine)
        #expect(playheadLine.rect == CGRect(x: 299.5, y: 0, width: 1, height: 48))
        expectApproximately(playheadLine.fill.red, 68.0 / 255.0)
        expectApproximately(playheadLine.fill.green, 1)
        expectApproximately(playheadLine.fill.blue, 136.0 / 255.0)
        expectApproximately(playheadLine.fill.alpha, 0.72)
        #expect(packet.segments.first?.segmentID == segment.id)
        #expect(packet.segments.first?.startFrame == 0)
        #expect(packet.segments.first?.endFrame == 30)
        #expect(packet.segments.first?.isActive == true)
        #expect(packet.segments.first?.isSelected == true)
        #expect(packet.segments.first?.isEditing == false)
    }

    @Test func packetCarriesSegmentStateFlagsForMetalRenderer() throws {
        let restored = SubtitleSegment(index: 1, start: 0, end: 1, text: "Restored")
        let overlap = SubtitleSegment(index: 2, start: 1, end: 2, text: "Overlap")
        let adjusted = SubtitleSegment(index: 3, start: 2, end: 3, text: "Adjusted")
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )

        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .subtitleEditing,
            layout: layout,
            totalFrames: 300,
            currentFrame: 0,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: restored.id,
                    segment: restored,
                    rect: CGRect(x: 0, y: 0, width: 80, height: 24)
                ),
                SegmentTimelineRenderBlock(
                    id: overlap.id,
                    segment: overlap,
                    rect: CGRect(x: 90, y: 0, width: 80, height: 24)
                ),
                SegmentTimelineRenderBlock(
                    id: adjusted.id,
                    segment: adjusted,
                    rect: CGRect(x: 180, y: 0, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: restored.id,
            editingSubtitleID: restored.id,
            restoredLastEditedSubtitleID: restored.id,
            overlappingSubtitleIDs: [overlap.id],
            boundaryDragAdjustedSegmentIDs: [adjusted.id],
            longPressSelectedSegmentIDs: [overlap.id],
            mergePreviewCandidateSegmentIDs: [adjusted.id],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        let restoredPrimitive = try #require(packet.segments.first { $0.segmentID == restored.id })
        #expect(restoredPrimitive.isActive)
        #expect(restoredPrimitive.isSelected)
        #expect(restoredPrimitive.isEditing)
        #expect(restoredPrimitive.isRestoredLastEdited)
        #expect(!restoredPrimitive.isOverlapping)

        let overlapPrimitive = try #require(packet.segments.first { $0.segmentID == overlap.id })
        #expect(overlapPrimitive.isOverlapping)
        #expect(overlapPrimitive.isLongPressSelected)
        #expect(!overlapPrimitive.isSelected)

        let adjustedPrimitive = try #require(packet.segments.first { $0.segmentID == adjusted.id })
        #expect(adjustedPrimitive.isBoundaryDragAdjusted)
        #expect(adjustedPrimitive.isMergePreviewCandidate)
        #expect(adjustedPrimitive.usesDashedStroke)
    }

    @Test func normalSelectedSegmentRemainsSameEditingAndPacketTarget() throws {
        let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "Focused")
        let normalMode = EditorMode.normal(selectedID: segment.id)
        let editMode = EditorMode.editingTimeline(
            segmentID: try #require(normalMode.selectedSubtitleID),
            selectedID: normalMode.selectedSubtitleID,
            focusState: .pendingAcquisition
        )
        let layout = TimelineViewportLayout(
            viewportWidth: 240,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 120,
            playheadScreenX: 120,
            isPlayheadVisible: true
        )

        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .subtitleEditing,
            layout: layout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 30,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 40, y: 12, width: 90, height: 24)
                )
            ],
            activeSubtitleID: segment.id,
            selectedSubtitleID: editMode.selectedSubtitleID,
            editingSubtitleID: editMode.editingTimelineSubtitleID,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        #expect(editMode.selectedSubtitleID == segment.id)
        #expect(editMode.editingTimelineSubtitleID == segment.id)
        let primitive = try #require(packet.segments.first { $0.segmentID == segment.id })
        #expect(primitive.isActive)
        #expect(primitive.isSelected)
        #expect(primitive.isEditing)
        #expect(packet.playhead.frame == 30)
    }

    @Test func metalPacketAddsPreviewStrokePrimitivesAboveSegments() throws {
        let adjusted = SubtitleSegment(index: 1, start: 0, end: 1, text: "Adjusted")
        let merge = SubtitleSegment(index: 2, start: 1, end: 2, text: "Merge")
        let layout = TimelineViewportLayout(
            viewportWidth: 240,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )

        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .subtitleEditing,
            layout: layout,
            totalFrames: 300,
            currentFrame: 0,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: adjusted.id,
                    segment: adjusted,
                    rect: CGRect(x: 10, y: 4, width: 20, height: 10)
                ),
                SegmentTimelineRenderBlock(
                    id: merge.id,
                    segment: merge,
                    rect: CGRect(x: 40, y: 4, width: 20, height: 10)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [adjusted.id],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [merge.id],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        let boundaryPreviewRects = packet.rectPrimitives.filter { $0.role == .boundaryDragPreviewStroke }
        let mergePreviewRects = packet.rectPrimitives.filter { $0.role == .mergePreviewStroke }
        #expect(boundaryPreviewRects.count > 4)
        #expect(mergePreviewRects.count == 4)
        #expect(TimelineRenderPrimitiveRole.boundaryDragPreviewStroke.drawsAboveSegments)
        #expect(TimelineRenderPrimitiveRole.mergePreviewStroke.drawsAboveSegments)

        let firstBoundaryDash = try #require(boundaryPreviewRects.first)
        #expect(firstBoundaryDash.rect == CGRect(x: 10, y: 4, width: 4, height: 2.3))
        #expect(mergePreviewRects.first?.rect == CGRect(x: 40, y: 4, width: 20, height: 2))

        let topDashes = boundaryPreviewRects
            .filter { abs($0.rect.minY - 4) < 0.001 && abs($0.rect.height - 2.3) < 0.001 }
            .sorted { $0.rect.minX < $1.rect.minX }
        #expect(topDashes.map(\.rect.minX) == [10, 17, 24])
        #expect(topDashes.map(\.rect.width) == [4, 4, 4])
    }

    @Test func nonMetalPacketDoesNotDuplicatePreviewStrokePrimitives() {
        let adjusted = SubtitleSegment(index: 1, start: 0, end: 1, text: "Adjusted")
        let layout = TimelineViewportLayout(
            viewportWidth: 240,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )

        let packet = TimelineRenderPacket.make(
            backend: .layer,
            interactionMode: .subtitleEditing,
            layout: layout,
            totalFrames: 300,
            currentFrame: 0,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: adjusted.id,
                    segment: adjusted,
                    rect: CGRect(x: 10, y: 4, width: 20, height: 10)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [adjusted.id],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [adjusted.id],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        #expect(packet.rectPrimitives.allSatisfy {
            $0.role != .boundaryDragPreviewStroke && $0.role != .mergePreviewStroke
        })
    }

    @Test func packetCarriesSilentGapSegmentPrimitive() throws {
        let gap = SubtitleSegment(index: 1, start: 0, end: 1, text: "", isGap: true)
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )

        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            totalFrames: 300,
            currentFrame: 0,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: gap.id,
                    segment: gap,
                    rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        let gapPrimitive = try #require(packet.segments.first)
        #expect(gapPrimitive.isGap)
        #expect(gapPrimitive.rect == CGRect(x: 20, y: 10, width: 80, height: 24))
        #expect(gapPrimitive.startFrame == 0)
        #expect(gapPrimitive.endFrame == 30)
    }

    @Test func metalPacketKeepsVisibleSegmentAndGapBorderStrokes() throws {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let palette = EditorChromePalette(isWhiteModeEnabled: false)
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )

        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            totalFrames: 300,
            currentFrame: 0,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: subtitle.id,
                    segment: subtitle,
                    rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                ),
                SegmentTimelineRenderBlock(
                    id: gap.id,
                    segment: gap,
                    rect: CGRect(x: 110, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette,
            displayHz: 120
        )

        let subtitlePrimitive = try #require(packet.segments.first { $0.segmentID == subtitle.id })
        let gapPrimitive = try #require(packet.segments.first { $0.segmentID == gap.id })
        expectRenderColorApproximately(subtitlePrimitive.stroke, TimelineRenderColor(palette.inactiveSegmentStroke))
        #expect(subtitlePrimitive.lineWidth >= 1)
        #expect(gapPrimitive.stroke.alpha > 0)
        #expect(gapPrimitive.lineWidth >= 1)
    }

    @Test func packetCarriesPlayheadTailAndHandlePrimitives() throws {
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 150,
            playheadScreenX: 150,
            isPlayheadVisible: true
        )
        let handleRect = CGRect(x: 144, y: 6, width: 12, height: 18)

        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            playheadLineEndY: 12,
            playheadHandleRect: handleRect,
            playheadVisualState: .normal,
            isPlayheadSnapped: true,
            whiteModeEnabled: false,
            totalFrames: 300,
            currentFrame: 45,
            fps: 30,
            renderBlocks: [],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        let line = try #require(packet.playhead.rects.first { $0.role == .playheadLine })
        #expect(line.rect == CGRect(x: 149.5, y: 0, width: 1, height: 12))
        expectApproximately(line.fill.red, 1)
        expectApproximately(line.fill.green, 0.1)
        expectApproximately(line.fill.blue, 0.1)
        expectApproximately(line.fill.alpha, 0.72)

        let tail = try #require(packet.playhead.rects.first { $0.role == .playheadTail })
        #expect(tail.rect == CGRect(x: 149.5, y: 12, width: 1, height: 36))
        expectApproximately(tail.fill.red, 1)
        expectApproximately(tail.fill.green, 0.1)
        expectApproximately(tail.fill.blue, 0.1)
        expectApproximately(tail.fill.alpha, 0.36)

        let handle = try #require(packet.playhead.rects.first { $0.role == .playheadHandle })
        #expect(handle.rect == handleRect)
        expectApproximately(handle.fill.alpha, 0.3)
    }

    @Test func packetOmitsPlayheadPrimitivesWhenHidden() {
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 150,
            playheadScreenX: 150,
            isPlayheadVisible: false
        )

        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            playheadLineEndY: 12,
            playheadHandleRect: CGRect(x: 144, y: 6, width: 12, height: 18),
            totalFrames: 300,
            currentFrame: 45,
            fps: 30,
            renderBlocks: [],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        #expect(!packet.playhead.isVisible)
        #expect(packet.playhead.rects.isEmpty)
    }

    @Test func layoutRoundTripsFrameAndViewportXWithOffset() {
        let layout = TimelineViewportLayout(
            viewportWidth: 320,
            contentWidth: 1_200,
            contentOffsetX: -240,
            playheadContentX: 600,
            playheadScreenX: 360,
            isPlayheadVisible: false
        )

        #expect(layout.xPosition(frame: 300, totalFrames: 600) == 600)
        #expect(layout.viewportX(frame: 300, totalFrames: 600) == 360)
        #expect(layout.frame(atViewportX: 360, totalFrames: 600) == 300)
        #expect(layout.frame(atViewportX: -80, totalFrames: 600) == 80)
        #expect(layout.frame(atViewportX: 1_400, totalFrames: 600) == 600)
    }

    @Test func inputRouterUsesPacketLayoutOffsetForSegmentHitTesting() throws {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Offset")
        let layout = TimelineViewportLayout(
            viewportWidth: 320,
            contentWidth: 1_200,
            contentOffsetX: -240,
            playheadContentX: 600,
            playheadScreenX: 360,
            isPlayheadVisible: false
        )
        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            totalFrames: 600,
            currentFrame: 300,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 300, y: 10, width: 120, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        let router = TimelineInputRouter(packet: packet)
        #expect(router.hitTest(CGPoint(x: 62, y: 20), playheadTolerance: 0) == .boundaryHandle(segment.id, .start))
        #expect(router.hitTest(CGPoint(x: 120, y: 20), boundaryTolerance: 4, playheadTolerance: 0) == .segment(segment.id))
        #expect(router.hitTest(CGPoint(x: 178, y: 20), playheadTolerance: 0) == .boundaryHandle(segment.id, .end))
        #expect(
            router.hitTest(
                CGPoint(x: 360, y: 20),
                coordinateSpace: .content,
                boundaryTolerance: 4,
                playheadTolerance: 0
            ) == .segment(segment.id)
        )
        #expect(
            TimelineInputRouter.viewportPoint(
                from: CGPoint(x: 360, y: 20),
                coordinateSpace: .content,
                layout: layout
            ) == CGPoint(x: 120, y: 20)
        )
    }

    @Test func metalBackendFallsBackToSwiftUIWhenUnavailable() {
        #expect(
            TimelineRenderSurfaceView.resolveBackend(
                .metal,
                metalDeviceAvailable: false
            ) == .swiftui
        )
        #expect(
            TimelineRenderSurfaceView.resolveBackend(
                .metal,
                metalDeviceAvailable: true
            ) == .metal
        )
        #expect(
            TimelineRenderSurfaceView.resolveBackend(
                .layer,
                metalDeviceAvailable: false
            ) == .layer
        )
    }

    @Test func inputRouterPrioritizesPlayheadBoundaryAndSegmentTargets() throws {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 150,
            playheadScreenX: 150,
            isPlayheadVisible: true
        )
        let packet = TimelineRenderPacket.make(
            backend: .layer,
            interactionMode: .subtitleEditing,
            layout: layout,
            totalFrames: 300,
            currentFrame: 45,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: segment.id,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )
        let router = TimelineInputRouter(packet: packet)

        #expect(router.hitTest(CGPoint(x: 150, y: 20)) == .playhead)
        #expect(router.hitTest(CGPoint(x: 21, y: 20), playheadTolerance: 0) == .boundaryHandle(segment.id, .start))
        #expect(router.hitTest(CGPoint(x: 99, y: 20), playheadTolerance: 0) == .boundaryHandle(segment.id, .end))
        #expect(router.hitTest(CGPoint(x: 60, y: 20), boundaryTolerance: 4, playheadTolerance: 0) == .segment(segment.id))
    }

    @Test func boundaryInputTargetFactoryMatchesMountedHandleRects() throws {
        let segmentID = UUID()

        let diamond = TimelineBoundaryHandleInputTargetFactory.diamond(
            segmentID: segmentID,
            edge: .start,
            center: CGPoint(x: 120, y: 40)
        )
        #expect(diamond.kind == .diamond)
        #expect(diamond.initialBehavior == .pairedBoundary)
        #expect(!diamond.allowsMovingMode)
        #expect(diamond.rect == CGRect(
            x: 120 - BoundaryHandleInteractionTuning.touchTargetSize / 2,
            y: 40 - BoundaryHandleInteractionTuning.touchTargetSize / 2,
            width: BoundaryHandleInteractionTuning.touchTargetSize,
            height: BoundaryHandleInteractionTuning.touchTargetSize
        ))

        let expandedStartArrow = TimelineBoundaryHandleInputTargetFactory.arrow(
            segmentID: segmentID,
            edge: .start,
            originX: 100,
            centerX: 120,
            touchTargetCenterY: 40,
            touchTargetHeight: 30,
            preservesKeyboardOnTouch: false,
            allowsMovingMode: true
        )
        let expandedWidth = BoundaryHandleInteractionTuning.touchTargetSize + CGFloat(20)
        #expect(expandedStartArrow.kind == .arrow)
        #expect(expandedStartArrow.initialBehavior == .singleEdge)
        #expect(expandedStartArrow.allowsMovingMode)
        #expect(expandedStartArrow.originX == 100)
        #expect(expandedStartArrow.rect == CGRect(
            x: 120 + 10 - expandedWidth / 2,
            y: 25,
            width: expandedWidth,
            height: 30
        ))

        let compactEndArrow = TimelineBoundaryHandleInputTargetFactory.arrow(
            segmentID: segmentID,
            edge: .end,
            originX: 140,
            centerX: 120,
            touchTargetCenterY: 40,
            touchTargetHeight: 30,
            preservesKeyboardOnTouch: true,
            allowsMovingMode: false
        )
        let compactWidth = BoundaryHandleInteractionTuning.arrowVisibleWidth + CGFloat(4)
        #expect(compactEndArrow.originX == 140)
        #expect(compactEndArrow.rect == CGRect(
            x: 120 - compactWidth / 2,
            y: 25,
            width: compactWidth,
            height: 30
        ))
    }

    @Test func inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance() throws {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let arrowTarget = TimelineBoundaryHandleInputTarget(
            segmentID: segment.id,
            edge: .start,
            kind: .arrow,
            initialBehavior: .singleEdge,
            allowsMovingMode: true,
            rect: CGRect(x: 54, y: 0, width: 72, height: 40)
        )
        let diamondTarget = TimelineBoundaryHandleInputTarget(
            segmentID: segment.id,
            edge: .end,
            kind: .diamond,
            initialBehavior: .pairedBoundary,
            allowsMovingMode: false,
            rect: CGRect(x: 54, y: 0, width: 72, height: 40)
        )
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -40,
            playheadContentX: 150,
            playheadScreenX: 110,
            isPlayheadVisible: true
        )
        func makePacket(
            boundaryInputTargets: [TimelineBoundaryHandleInputTarget]
        ) -> TimelineRenderPacket {
            TimelineRenderPacket.make(
                backend: .metal,
                interactionMode: .subtitleEditing,
                layout: layout,
                boundaryInputTargets: boundaryInputTargets,
                totalFrames: 300,
                currentFrame: 45,
                fps: 30,
                renderBlocks: [
                    SegmentTimelineRenderBlock(
                        id: segment.id,
                        segment: segment,
                        rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                    )
                ],
                activeSubtitleID: nil,
                selectedSubtitleID: segment.id,
                editingSubtitleID: segment.id,
                restoredLastEditedSubtitleID: nil,
                overlappingSubtitleIDs: [],
                boundaryDragAdjustedSegmentIDs: [],
                longPressSelectedSegmentIDs: [],
                mergePreviewCandidateSegmentIDs: [],
                palette: EditorChromePalette(isWhiteModeEnabled: false),
                displayHz: 120
            )
        }
        let packet = makePacket(boundaryInputTargets: [arrowTarget, diamondTarget])
        let router = TimelineInputRouter(packet: packet)

        let target = try #require(router.boundaryHandleTarget(at: CGPoint(x: 40, y: 20)))
        #expect(target.kind == .diamond)
        #expect(target.edge == .end)
        #expect(target.initialBehavior == .pairedBoundary)
        #expect(router.hitTest(CGPoint(x: 40, y: 20), playheadTolerance: 0) == .boundaryHandle(segment.id, .end))
        #expect(router.hitTest(CGPoint(x: 10, y: 20), boundaryTolerance: 4, playheadTolerance: 0) == .segment(segment.id))

        let generatedOrderRouter = TimelineInputRouter(
            packet: makePacket(boundaryInputTargets: [diamondTarget, arrowTarget])
        )
        let generatedOrderTarget = try #require(
            generatedOrderRouter.boundaryHandleTarget(at: CGPoint(x: 40, y: 20))
        )
        #expect(generatedOrderTarget.kind == .diamond)
        #expect(generatedOrderTarget.initialBehavior == .pairedBoundary)
    }

    @Test func inputRouterUsesBoundaryInputTargetsBeforePlayheadTolerance() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let boundaryTarget = TimelineBoundaryHandleInputTarget(
            segmentID: segment.id,
            edge: .end,
            kind: .diamond,
            initialBehavior: .pairedBoundary,
            allowsMovingMode: false,
            rect: CGRect(x: 94, y: -88, width: 72, height: 40)
        )
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -40,
            playheadContentX: 150,
            playheadScreenX: 110,
            isPlayheadVisible: true
        )
        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .subtitleEditing,
            layout: layout,
            boundaryInputTargets: [boundaryTarget],
            totalFrames: 300,
            currentFrame: 45,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: segment.id,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )
        let router = TimelineInputRouter(packet: packet)

        #expect(router.hitTest(CGPoint(x: 90, y: -68)) == .boundaryHandle(segment.id, .end))
    }

    @Test @MainActor func inputOverlayPointInsideNormalizesBoundsOriginForBoundaryTargets() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let boundaryTarget = TimelineBoundaryHandleInputTarget(
            segmentID: segment.id,
            edge: .end,
            kind: .diamond,
            initialBehavior: .pairedBoundary,
            allowsMovingMode: false,
            rect: CGRect(x: 8, y: 0, width: 20, height: 12)
        )
        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .subtitleEditing,
            layout: TimelineViewportLayout(
                viewportWidth: 200,
                contentWidth: 200,
                contentOffsetX: 0,
                playheadContentX: 180,
                playheadScreenX: 180,
                isPlayheadVisible: true
            ),
            boundaryInputTargets: [boundaryTarget],
            totalFrames: 300,
            currentFrame: 45,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 8, y: 0, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: segment.id,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )
        let view = TimelineInputOverlayUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 73))
        view.bounds = CGRect(x: 0, y: -71, width: 200, height: 73)
        view.packet = packet
        view.inputCoordinateSpace = .viewport

        #expect(view.point(inside: CGPoint(x: 18, y: -68), with: nil))
        #expect(!view.point(inside: CGPoint(x: 120, y: -68), with: nil))
    }

    @Test func inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI() {
        let segmentID = UUID()

        #expect(
            TimelineInputRouter.overlayCaptureDecision(
                for: .segment(segmentID),
                interactionMode: .normal
            ) == .passThrough
        )
        #expect(
            TimelineInputRouter.overlayCaptureDecision(
                for: .segment(segmentID),
                interactionMode: .subtitleEditing
            ) == .passThrough
        )
        #expect(
            TimelineInputRouter.overlayCaptureDecision(
                for: .boundaryHandle(segmentID, .start),
                interactionMode: .subtitleEditing,
                hasBoundaryInputTarget: true
            ) == .capture
        )
        #expect(
            TimelineInputRouter.overlayCaptureDecision(
                for: .boundaryHandle(segmentID, .start),
                interactionMode: .subtitleEditing,
                hasBoundaryInputTarget: false
            ) == .passThrough
        )
        #expect(
            TimelineInputRouter.overlayCaptureDecision(
                for: .playhead,
                interactionMode: .normal
            ) == .capture
        )
        #expect(
            TimelineInputRouter.overlayCaptureDecision(
                for: .globalCanvas,
                interactionMode: .normal
            ) == .capture
        )
        #expect(
            TimelineInputRouter.overlayCaptureDecision(
                for: .none,
                interactionMode: .normal
            ) == .passThrough
        )
    }

    @Test func inputOverlayPlayheadRouteUsesViewportAnchorAndPhaseSemantics() throws {
        let layout = TimelineViewportLayout(
            viewportWidth: 320,
            contentWidth: 1_200,
            contentOffsetX: -240,
            playheadContentX: 400,
            playheadScreenX: 160,
            isPlayheadVisible: true
        )
        let began = TimelineInputOverlayPreview(
            phase: .began,
            actualLocation: CGPoint(x: 170, y: 20),
            coalescedPreviewLocation: CGPoint(x: 170, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .viewport,
            target: .playhead,
            previewTarget: .playhead,
            predictedTarget: nil,
            commitLocation: CGPoint(x: 170, y: 20),
            commitUsesActualLocation: false
        )
        let beganRoute = try #require(
            TimelineInputOverlayPlayheadRoutingPolicy.route(
                preview: began,
                layout: layout,
                totalFrames: 600
            )
        )
        #expect(beganRoute.frame == 200)
        #expect(beganRoute.touchOffsetX == 10)
        #expect(!beganRoute.finished)
        #expect(beganRoute.updatesScrubFrame)
        #expect(beganRoute.isMovementActive)
        #expect(beganRoute.startsNavigation)

        let ended = TimelineInputOverlayPreview(
            phase: .ended,
            actualLocation: CGPoint(x: 190, y: 20),
            coalescedPreviewLocation: CGPoint(x: 170, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .viewport,
            target: .playhead,
            previewTarget: .playhead,
            predictedTarget: nil,
            commitLocation: CGPoint(x: 190, y: 20),
            commitUsesActualLocation: true
        )
        let endedRoute = try #require(
            TimelineInputOverlayPlayheadRoutingPolicy.route(
                preview: ended,
                layout: layout,
                totalFrames: 600,
                activeTouchOffsetX: beganRoute.touchOffsetX
            )
        )
        #expect(endedRoute.frame == 210)
        #expect(endedRoute.finished)
        #expect(endedRoute.updatesScrubFrame)
        #expect(!endedRoute.isMovementActive)
        #expect(!endedRoute.startsNavigation)

        let cancelled = TimelineInputOverlayPreview(
            phase: .cancelled,
            actualLocation: CGPoint(x: 190, y: 20),
            coalescedPreviewLocation: CGPoint(x: 170, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .viewport,
            target: .playhead,
            previewTarget: .playhead,
            predictedTarget: nil,
            commitLocation: CGPoint(x: 190, y: 20),
            commitUsesActualLocation: true
        )
        let cancelledRoute = try #require(
            TimelineInputOverlayPlayheadRoutingPolicy.route(
                preview: cancelled,
                layout: layout,
                totalFrames: 600,
                activeTouchOffsetX: beganRoute.touchOffsetX
            )
        )
        #expect(cancelledRoute.finished)
        #expect(!cancelledRoute.updatesScrubFrame)
        #expect(!cancelledRoute.isMovementActive)

        let segmentPreview = TimelineInputOverlayPreview(
            phase: .moved,
            actualLocation: CGPoint(x: 190, y: 20),
            coalescedPreviewLocation: CGPoint(x: 190, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .viewport,
            target: .segment(UUID()),
            previewTarget: .segment(UUID()),
            predictedTarget: nil,
            commitLocation: CGPoint(x: 190, y: 20),
            commitUsesActualLocation: false
        )
        #expect(TimelineInputOverlayPlayheadRoutingPolicy.route(
            preview: segmentPreview,
            layout: layout,
            totalFrames: 600
        ) == nil)
    }

    @Test func inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior() throws {
        let segmentID = UUID()
        let layout = TimelineViewportLayout(
            viewportWidth: 300,
            contentWidth: 300,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )
        let arrowTarget = TimelineBoundaryHandleInputTarget(
            segmentID: segmentID,
            edge: .start,
            kind: .arrow,
            initialBehavior: .singleEdge,
            allowsMovingMode: true,
            originX: 100,
            rect: CGRect(x: 80, y: 0, width: 72, height: 40)
        )
        let began = TimelineInputOverlayPreview(
            phase: .began,
            actualLocation: CGPoint(x: 118, y: 20),
            coalescedPreviewLocation: CGPoint(x: 118, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .boundaryHandle(segmentID, .start),
            previewTarget: .boundaryHandle(segmentID, .start),
            predictedTarget: nil,
            boundaryInputTarget: arrowTarget,
            commitLocation: CGPoint(x: 118, y: 20),
            commitUsesActualLocation: false
        )
        let beganRoute = try #require(
            TimelineInputOverlayBoundaryRoutingPolicy.route(
                preview: began,
                layout: layout,
                totalFrames: 300
            )
        )
        #expect(beganRoute.touchOffsetX == 18)
        #expect(beganRoute.frame == 100)
        #expect(beganRoute.beginsTouchPreservation)
        #expect(!beganRoute.beginsDrag)
        #expect(!beganRoute.updatesDrag)
        #expect(beganRoute.behavior == .singleEdge)

        let moved = TimelineInputOverlayPreview(
            phase: .moved,
            actualLocation: CGPoint(x: 160, y: 20),
            coalescedPreviewLocation: CGPoint(x: 160, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .boundaryHandle(segmentID, .start),
            previewTarget: .boundaryHandle(segmentID, .start),
            predictedTarget: nil,
            boundaryInputTarget: arrowTarget,
            commitLocation: CGPoint(x: 160, y: 20),
            commitUsesActualLocation: false
        )
        let firstMoveRoute = try #require(
            TimelineInputOverlayBoundaryRoutingPolicy.route(
                preview: moved,
                layout: layout,
                totalFrames: 300,
                activeTouchOffsetX: beganRoute.touchOffsetX,
                hasActiveDragSession: false
            )
        )
        #expect(firstMoveRoute.frame == 142)
        #expect(firstMoveRoute.beginsDrag)
        #expect(firstMoveRoute.updatesDrag)
        #expect(!firstMoveRoute.finishesDrag)

        var movingModePreview = moved
        movingModePreview.boundaryBehaviorOverride = .singleEdgeMove
        let movingModeRoute = try #require(
            TimelineInputOverlayBoundaryRoutingPolicy.route(
                preview: movingModePreview,
                layout: layout,
                totalFrames: 300,
                activeTouchOffsetX: beganRoute.touchOffsetX,
                hasActiveDragSession: true,
                currentBehavior: .singleEdge
            )
        )
        #expect(movingModeRoute.beginsDrag)
        #expect(movingModeRoute.updatesDrag)
        #expect(movingModeRoute.behavior == .singleEdgeMove)

        let diamondTarget = TimelineBoundaryHandleInputTarget(
            segmentID: segmentID,
            edge: .end,
            kind: .diamond,
            initialBehavior: .pairedBoundary,
            allowsMovingMode: false,
            originX: 180,
            rect: CGRect(x: 154, y: 0, width: 52, height: 52)
        )
        let diamondMoved = TimelineInputOverlayPreview(
            phase: .moved,
            actualLocation: CGPoint(x: 200, y: 20),
            coalescedPreviewLocation: CGPoint(x: 200, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .boundaryHandle(segmentID, .end),
            previewTarget: .boundaryHandle(segmentID, .end),
            predictedTarget: nil,
            boundaryInputTarget: diamondTarget,
            commitLocation: CGPoint(x: 200, y: 20),
            commitUsesActualLocation: false
        )
        let diamondRoute = try #require(
            TimelineInputOverlayBoundaryRoutingPolicy.route(
                preview: diamondMoved,
                layout: layout,
                totalFrames: 300,
                activeTouchOffsetX: 20,
                hasActiveDragSession: true,
                activeBehavior: .singleEdgeMove
            )
        )
        #expect(diamondRoute.behavior == .pairedBoundary)

        let ended = TimelineInputOverlayPreview(
            phase: .ended,
            actualLocation: CGPoint(x: 170, y: 20),
            coalescedPreviewLocation: CGPoint(x: 160, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .boundaryHandle(segmentID, .start),
            previewTarget: .boundaryHandle(segmentID, .start),
            predictedTarget: nil,
            boundaryInputTarget: arrowTarget,
            commitLocation: CGPoint(x: 170, y: 20),
            commitUsesActualLocation: true
        )
        let endedRoute = try #require(
            TimelineInputOverlayBoundaryRoutingPolicy.route(
                preview: ended,
                layout: layout,
                totalFrames: 300,
                activeTouchOffsetX: beganRoute.touchOffsetX,
                hasActiveDragSession: true
            )
        )
        #expect(endedRoute.frame == 152)
        #expect(endedRoute.endsTouchPreservation)
        #expect(endedRoute.finishesDrag)
        #expect(!endedRoute.updatesDrag)

        let cancelled = TimelineInputOverlayPreview(
            phase: .cancelled,
            actualLocation: CGPoint(x: 170, y: 20),
            coalescedPreviewLocation: CGPoint(x: 160, y: 20),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .boundaryHandle(segmentID, .start),
            previewTarget: .boundaryHandle(segmentID, .start),
            predictedTarget: nil,
            boundaryInputTarget: arrowTarget,
            commitLocation: CGPoint(x: 170, y: 20),
            commitUsesActualLocation: true
        )
        let cancelledRoute = try #require(
            TimelineInputOverlayBoundaryRoutingPolicy.route(
                preview: cancelled,
                layout: layout,
                totalFrames: 300,
                activeTouchOffsetX: beganRoute.touchOffsetX,
                hasActiveDragSession: true
            )
        )
        #expect(cancelledRoute.endsTouchPreservation)
        #expect(cancelledRoute.cancelsDrag)
        #expect(!cancelledRoute.finishesDrag)
    }

    @Test func inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping() throws {
        let began = TimelineInputOverlayPreview(
            phase: .began,
            actualLocation: CGPoint(x: 75, y: 10),
            coalescedPreviewLocation: CGPoint(x: 75, y: 10),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .globalCanvas,
            previewTarget: .globalCanvas,
            predictedTarget: nil,
            commitLocation: CGPoint(x: 75, y: 10),
            commitUsesActualLocation: false
        )
        let beganRoute = try #require(
            TimelineInputOverlayGlobalCanvasRoutingPolicy.route(
                preview: began,
                totalFrames: 300,
                width: 300,
                hasActiveScrubSession: false
            )
        )
        #expect(beganRoute.frame == 75)
        #expect(!beganRoute.startsNavigation)
        #expect(!beganRoute.updatesScrubFrame)
        #expect(!beganRoute.finished)

        let moved = TimelineInputOverlayPreview(
            phase: .moved,
            actualLocation: CGPoint(x: 150, y: 10),
            coalescedPreviewLocation: CGPoint(x: 180, y: 10),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .globalCanvas,
            previewTarget: .globalCanvas,
            predictedTarget: nil,
            commitLocation: CGPoint(x: 150, y: 10),
            commitUsesActualLocation: false
        )
        let movedRoute = try #require(
            TimelineInputOverlayGlobalCanvasRoutingPolicy.route(
                preview: moved,
                totalFrames: 300,
                width: 300,
                hasActiveScrubSession: false
            )
        )
        #expect(movedRoute.frame == 180)
        #expect(movedRoute.startsNavigation)
        #expect(movedRoute.updatesScrubFrame)
        #expect(!movedRoute.finished)

        let ended = TimelineInputOverlayPreview(
            phase: .ended,
            actualLocation: CGPoint(x: 330, y: 10),
            coalescedPreviewLocation: CGPoint(x: 180, y: 10),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .globalCanvas,
            previewTarget: .globalCanvas,
            predictedTarget: nil,
            commitLocation: CGPoint(x: 330, y: 10),
            commitUsesActualLocation: true
        )
        let endedRoute = try #require(
            TimelineInputOverlayGlobalCanvasRoutingPolicy.route(
                preview: ended,
                totalFrames: 300,
                width: 300,
                hasActiveScrubSession: true
            )
        )
        #expect(endedRoute.frame == 300)
        #expect(!endedRoute.startsNavigation)
        #expect(endedRoute.updatesScrubFrame)
        #expect(endedRoute.finished)

        let cancelled = TimelineInputOverlayPreview(
            phase: .cancelled,
            actualLocation: CGPoint(x: 120, y: 10),
            coalescedPreviewLocation: CGPoint(x: 120, y: 10),
            predictedPreviewLocation: nil,
            coordinateSpace: .content,
            target: .globalCanvas,
            previewTarget: .globalCanvas,
            predictedTarget: nil,
            commitLocation: CGPoint(x: 120, y: 10),
            commitUsesActualLocation: true
        )
        let cancelledRoute = try #require(
            TimelineInputOverlayGlobalCanvasRoutingPolicy.route(
                preview: cancelled,
                totalFrames: 300,
                width: 300,
                hasActiveScrubSession: true
            )
        )
        #expect(cancelledRoute.finished)
        #expect(!cancelledRoute.updatesScrubFrame)
        #expect(cancelledRoute.cancelsScrub)
    }

    @Test func inputSampleKeepsPredictedTouchesOutOfCommitLocation() {
        let sample = TimelineInputSample(
            kind: .pencil,
            location: CGPoint(x: 20, y: 10),
            timestamp: 1,
            coalescedLocations: [
                CGPoint(x: 18, y: 10),
                CGPoint(x: 19, y: 10)
            ],
            predictedLocations: [
                CGPoint(x: 21, y: 10),
                CGPoint(x: 22, y: 10)
            ]
        )

        #expect(sample.previewLocations == [CGPoint(x: 18, y: 10), CGPoint(x: 19, y: 10)])
        #expect(sample.predictedPreviewLocations == [CGPoint(x: 21, y: 10), CGPoint(x: 22, y: 10)])
        #expect(sample.commitLocation == CGPoint(x: 20, y: 10))
    }

    @Test func inputPreviewPrimitiveFactoryUsesCoalescedAndPredictedLocations() throws {
        let preview = TimelineInputOverlayPreview(
            phase: .moved,
            actualLocation: CGPoint(x: 20, y: 10),
            coalescedPreviewLocation: CGPoint(x: 22, y: 10),
            predictedPreviewLocation: CGPoint(x: 26, y: 10),
            coordinateSpace: .content,
            target: .none,
            previewTarget: .playhead,
            predictedTarget: .playhead,
            commitLocation: CGPoint(x: 20, y: 10),
            commitUsesActualLocation: false
        )

        let primitives = TimelineInputPreviewPrimitiveFactory.guidePrimitives(
            preview: preview,
            topY: 4,
            bottomY: 24
        )

        #expect(primitives.count == 2)
        let coalesced = try #require(primitives.first { $0.role == .inputCoalescedPreviewGuide })
        let predicted = try #require(primitives.first { $0.role == .inputPredictedPreviewGuide })
        #expect(coalesced.rect == CGRect(x: 21, y: 4, width: 2, height: 20))
        #expect(predicted.rect == CGRect(x: 25, y: 4, width: 2, height: 20))
        #expect(TimelineRenderPrimitiveRole.inputCoalescedPreviewGuide.drawsAboveSegments)
        #expect(TimelineRenderPrimitiveRole.inputPredictedPreviewGuide.drawsAboveSegments)
        #expect(preview.commitLocation == CGPoint(x: 20, y: 10))
    }

    @Test func inputRouterDiagnosticFieldsDescribeTargets() throws {
        let id = UUID()
        let fields = TimelineInputRouter.diagnosticFields(
            target: .boundaryHandle(id, .end),
            prefix: "hit"
        )

        #expect(fields["hit_kind"] == .string("boundary_handle"))
        #expect(fields["hit_segment_id"] == .string(id.uuidString))
        #expect(fields["hit_edge"] == .string("end"))
    }

    @Test func inputRouterRoutesGlobalCanvasBackground() {
        let layout = TimelineViewportLayout(
            viewportWidth: 300,
            contentWidth: 300,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )
        let packet = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            rectPrimitives: [
                TimelineRenderRectPrimitive(
                    role: .globalCanvasBackground,
                    rect: CGRect(x: 0, y: 0, width: 300, height: 40),
                    fill: TimelineRenderColor(red: 0, green: 0, blue: 0, alpha: 1)
                )
            ],
            totalFrames: 600,
            currentFrame: 0,
            fps: 30,
            renderBlocks: [],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        let router = TimelineInputRouter(packet: packet)
        #expect(router.hitTest(CGPoint(x: 100, y: 20), playheadTolerance: 0) == .globalCanvas)
        #expect(router.hitTest(CGPoint(x: 100, y: 44), playheadTolerance: 0) == .none)
    }

    @Test func onDemandBoundaryControlsKeepPinnedSegmentsAndNeighbors() {
        let ids = (0..<5).map { _ in UUID() }
        let visible = TimelineInputRouter.onDemandBoundaryControlSegmentIDs(
            visibleSegmentIDs: ids,
            pinnedSegmentIDs: [ids[2]]
        )

        #expect(visible.contains(ids[1]))
        #expect(visible.contains(ids[2]))
        #expect(visible.contains(ids[3]))
        #expect(!visible.contains(ids[0]))
        #expect(!visible.contains(ids[4]))
    }

    @Test func pinnedGapExpandsBoundaryControlsToAdjacentRealSegments() throws {
        let leading = SubtitleSegment(index: 1, start: 0, end: 1, text: "Lead")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let trailing = SubtitleSegment(index: 3, start: 2, end: 3, text: "Trail")
        let unrelated = SubtitleSegment(index: 4, start: 3, end: 4, text: "Other")

        let adjacent = TimelineInputRouter.gapAdjacentBoundaryControlSegmentIDs(
            orderedSegments: [leading, gap, trailing, unrelated],
            pinnedSegmentIDs: [gap.id]
        )
        #expect(adjacent == [leading.id, trailing.id])

        let visibleControls = TimelineInputRouter.onDemandBoundaryControlSegmentIDs(
            visibleSegmentIDs: [leading.id, trailing.id, unrelated.id],
            pinnedSegmentIDs: adjacent.union([gap.id])
        )
        #expect(visibleControls.contains(leading.id))
        #expect(visibleControls.contains(trailing.id))
        #expect(visibleControls.contains(unrelated.id))
        #expect(!visibleControls.contains(gap.id))
    }

    @Test func pinnedRealSegmentDoesNotCreateGapAdjacentBoundaryControls() {
        let leading = SubtitleSegment(index: 1, start: 0, end: 1, text: "Lead")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let trailing = SubtitleSegment(index: 3, start: 2, end: 3, text: "Trail")

        let adjacent = TimelineInputRouter.gapAdjacentBoundaryControlSegmentIDs(
            orderedSegments: [leading, gap, trailing],
            pinnedSegmentIDs: [leading.id]
        )

        #expect(adjacent.isEmpty)
    }

    @Test func onDemandChromeOverlayKeepsPinnedOverlapAndRestoredMarkers() {
        let pinned = UUID()
        let overlap = UUID()
        let restored = UUID()
        let unrelated = UUID()

        let visibleChrome = TimelineInputRouter.onDemandChromeOverlaySegmentIDs(
            pinnedSegmentIDs: [pinned],
            overlappingSegmentIDs: [overlap],
            restoredLastEditedSubtitleID: restored
        )

        #expect(visibleChrome.contains(pinned))
        #expect(visibleChrome.contains(overlap))
        #expect(visibleChrome.contains(restored))
        #expect(!visibleChrome.contains(unrelated))
    }

    @Test func onDemandPrimitiveSegmentIDsUnifiesHandleAndChromeSources() {
        let leading = SubtitleSegment(index: 1, start: 0, end: 1, text: "Lead")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let trailing = SubtitleSegment(index: 3, start: 2, end: 3, text: "Trail")
        let overlap = SubtitleSegment(index: 4, start: 3, end: 4, text: "Overlap")
        let restored = SubtitleSegment(index: 5, start: 4, end: 5, text: "Restored")
        let unrelated = SubtitleSegment(index: 6, start: 5, end: 6, text: "Other")

        let ids = TimelineInputRouter.onDemandPrimitiveSegmentIDs(
            visibleSegmentIDs: [leading.id, trailing.id, overlap.id, restored.id, unrelated.id],
            orderedSegments: [leading, gap, trailing, overlap, restored, unrelated],
            pinnedSegmentIDs: [gap.id],
            overlappingSegmentIDs: [overlap.id],
            restoredLastEditedSubtitleID: restored.id
        )

        #expect(ids.boundaryControlSegmentIDs.contains(leading.id))
        #expect(ids.boundaryControlSegmentIDs.contains(trailing.id))
        #expect(ids.boundaryControlSegmentIDs.contains(overlap.id))
        #expect(!ids.boundaryControlSegmentIDs.contains(restored.id))
        #expect(!ids.boundaryControlSegmentIDs.contains(unrelated.id))
        #expect(ids.chromeOverlaySegmentIDs.contains(leading.id))
        #expect(ids.chromeOverlaySegmentIDs.contains(trailing.id))
        #expect(ids.chromeOverlaySegmentIDs.contains(overlap.id))
        #expect(ids.chromeOverlaySegmentIDs.contains(restored.id))
        #expect(!ids.chromeOverlaySegmentIDs.contains(unrelated.id))
    }

    @Test func renderSurfaceFallsBackToSwiftUIWhenMetalIsUnavailable() {
        #expect(
            TimelineRenderSurfaceView.resolveBackend(.metal, metalDeviceAvailable: false) == .swiftui
        )
        #expect(
            TimelineRenderSurfaceView.resolveBackend(.metal, metalDeviceAvailable: true) == .metal
        )
        #expect(
            TimelineRenderSurfaceView.resolveBackend(.layer, metalDeviceAvailable: false) == .layer
        )
    }

    @Test func metalSurfaceSkipsZeroSizedDrawableTicks() {
        #expect(!TimelineMetalSurfaceView.Coordinator.isRenderable(size: .zero))
        #expect(!TimelineMetalSurfaceView.Coordinator.isRenderable(size: CGSize(width: 200, height: 0)))
        #expect(!TimelineMetalSurfaceView.Coordinator.isRenderable(size: CGSize(width: CGFloat.nan, height: 40)))
        #expect(TimelineMetalSurfaceView.Coordinator.isRenderable(size: CGSize(width: 200, height: 40)))
    }

    @Test func metalSurfaceClampsOversizedDrawableTicks() {
        let size = TimelineMetalSurfaceView.Coordinator.clampedDrawableSize(
            for: CGSize(width: 40_000, height: 20_000),
            scale: 2
        )

        #expect(size.width == 8_192)
        #expect(size.height == 8_192)
    }

    @Test func metalSurfacePixelAlignsThinChromeRectsWithoutSubpixelBlur() {
        let verticalLine = TimelineMetalSurfaceView.Coordinator.pixelAlignedRect(
            CGRect(x: 10.2, y: 5.1, width: 1, height: 20.2),
            scale: 2
        )
        let horizontalStroke = TimelineMetalSurfaceView.Coordinator.pixelAlignedRect(
            CGRect(x: 10.2, y: 4.15, width: 80.4, height: 2.3),
            scale: 2
        )

        #expect(verticalLine == CGRect(x: 10, y: 5, width: 1, height: 20.5))
        #expect(horizontalStroke == CGRect(x: 10, y: 4.25, width: 81, height: 2.5))
    }

    @Test func metalSurfacePixelScaleUsesDrawableToBoundsRatio() {
        #expect(
            TimelineMetalSurfaceView.Coordinator.pixelScale(
                boundsSize: CGSize(width: 200, height: 48),
                drawableSize: CGSize(width: 400, height: 96)
            ) == 2
        )
        #expect(
            TimelineMetalSurfaceView.Coordinator.pixelScale(
                boundsSize: .zero,
                drawableSize: CGSize(width: 400, height: 96)
            ) == 1
        )
    }

    @Test func metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames() {
        #expect(TimelineMetalSurfaceView.Coordinator.drawScheduleDelay(isRenderable: true, retryCount: 0) == 0)
        #expect(TimelineMetalSurfaceView.Coordinator.drawScheduleDelay(isRenderable: true, retryCount: 2) == 0)
        #expect(TimelineMetalSurfaceView.Coordinator.drawScheduleDelay(isRenderable: false, retryCount: 0) == 0)

        let retryDelay = TimelineMetalSurfaceView.Coordinator.drawScheduleDelay(
            isRenderable: false,
            retryCount: 1
        )
        #expect(retryDelay > 0)
        #expect(retryDelay <= 1.0 / 60.0)
    }

    @Test func metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap() {
        #expect(
            TimelineMetalSurfaceView.Coordinator.preferredFramesPerSecond(displayHz: 120, cap: 120) == 120
        )
        #expect(
            TimelineMetalSurfaceView.Coordinator.preferredFramesPerSecond(displayHz: 60, cap: 120) == 60
        )
        #expect(
            TimelineMetalSurfaceView.Coordinator.preferredFramesPerSecond(displayHz: 144, cap: 120) == 120
        )
        #expect(
            TimelineMetalSurfaceView.Coordinator.preferredFramesPerSecond(displayHz: 120, cap: 90) == 90
        )
        #expect(
            TimelineMetalSurfaceView.Coordinator.preferredFramesPerSecond(displayHz: 0, cap: 120) == 60
        )
    }

    @MainActor
    @Test func metalSurfaceConfiguresScreenOnlyDrawableFastPath() {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let view = MTKView(frame: CGRect(x: 0, y: 0, width: 200, height: 48), device: device)
        let coordinator = TimelineMetalSurfaceView.Coordinator()

        coordinator.configurePerformanceHints(on: view)

        #expect(view.framebufferOnly)
        if let metalLayer = view.layer as? CAMetalLayer {
            #expect(!metalLayer.presentsWithTransaction)
        }
    }

    @MainActor
    @Test func metalSurfaceSynchronizesDrawableAndLayerScaleForSharpChrome() {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let view = MTKView(frame: CGRect(x: 0, y: 0, width: 200, height: 48), device: device)
        let scale = UIScreen.main.scale

        TimelineMetalSurfaceView.Coordinator.configureDrawableSize(for: view, device: device)

        #expect(view.contentScaleFactor == scale)
        if let metalLayer = view.layer as? CAMetalLayer {
            #expect(metalLayer.contentsScale == scale)
        }
        #expect(view.drawableSize == CGSize(width: floor(200 * scale), height: floor(48 * scale)))
    }

    @Test func metalSurfaceOmitsBaseStrokeForDashedSegmentChrome() {
        #expect(TimelineMetalSurfaceView.Coordinator.drawsBaseSegmentStroke(usesDashedStroke: false))
        #expect(!TimelineMetalSurfaceView.Coordinator.drawsBaseSegmentStroke(usesDashedStroke: true))
    }

    @Test func metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Static")
        let firstLayout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -100,
            playheadContentX: 120,
            playheadScreenX: 100,
            isPlayheadVisible: true
        )
        let secondLayout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -180,
            playheadContentX: 200,
            playheadScreenX: 100,
            isPlayheadVisible: true
        )
        let firstPacket = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: firstLayout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 30,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )
        let secondPacket = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: secondLayout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 60,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 20, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )
        let changedSegmentPacket = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: secondLayout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 60,
            fps: 30,
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 24, y: 10, width: 80, height: 24)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120
        )

        #expect(firstPacket.staticGeometryFingerprint == secondPacket.staticGeometryFingerprint)
        #expect(firstPacket.staticGeometryFingerprint != changedSegmentPacket.staticGeometryFingerprint)
        #expect(TimelineMetalSurfaceView.Coordinator.hasSameStaticGeometry(
            firstPacket,
            secondPacket,
            size: CGSize(width: 1_000, height: 48)
        ))
        #expect(!TimelineMetalSurfaceView.Coordinator.hasSameStaticGeometry(
            firstPacket,
            changedSegmentPacket,
            size: CGSize(width: 1_000, height: 48)
        ))
    }

    @Test func segmentPrimitiveCacheReusesPlayheadOnlyPlaybackTicks() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Static")
        let cache = TimelineRenderPacketSegmentPrimitiveCache()
        let firstLayout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -100,
            playheadContentX: 120,
            playheadScreenX: 100,
            isPlayheadVisible: true
        )
        let secondLayout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -180,
            playheadContentX: 200,
            playheadScreenX: 100,
            isPlayheadVisible: true
        )
        let renderBlocks = [
            SegmentTimelineRenderBlock(
                id: segment.id,
                segment: segment,
                rect: CGRect(x: 20, y: 10, width: 80, height: 24)
            )
        ]
        let firstPacket = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: firstLayout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 30,
            fps: 30,
            renderBlocks: renderBlocks,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 1)
        #expect(cache.blockArrayDeepCompareCount == 0)
        let secondPacket = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: secondLayout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 60,
            fps: 30,
            renderBlocks: renderBlocks,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 1)
        #expect(cache.blockArrayDeepCompareCount == 1)
        #expect(firstPacket.segments.first?.segmentID == secondPacket.segments.first?.segmentID)
        #expect(firstPacket.segments.first?.startFrame == secondPacket.segments.first?.startFrame)
        #expect(firstPacket.segments.first?.endFrame == secondPacket.segments.first?.endFrame)
        #expect(firstPacket.segments.first?.rect == secondPacket.segments.first?.rect)

        _ = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: secondLayout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 60,
            fps: 30,
            renderBlocks: renderBlocks,
            activeSubtitleID: segment.id,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 2)
        #expect(cache.blockArrayDeepCompareCount == 1)
    }

    @Test func segmentPrimitiveCacheSkipsDeepBlockCompareWhenGeometryFingerprintChanges() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Static")
        let cache = TimelineRenderPacketSegmentPrimitiveCache()
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: -100,
            playheadContentX: 120,
            playheadScreenX: 100,
            isPlayheadVisible: true
        )
        let firstBlocks = [
            SegmentTimelineRenderBlock(
                id: segment.id,
                segment: segment,
                rect: CGRect(x: 20, y: 10, width: 80, height: 24)
            )
        ]
        let shiftedBlocks = [
            SegmentTimelineRenderBlock(
                id: segment.id,
                segment: segment,
                rect: CGRect(x: 21, y: 10, width: 80, height: 24)
            )
        ]

        _ = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 30,
            fps: 30,
            renderBlocks: firstBlocks,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 1)
        #expect(cache.blockArrayDeepCompareCount == 0)

        _ = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 60,
            fps: 30,
            renderBlocks: shiftedBlocks,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 2)
        #expect(cache.blockArrayDeepCompareCount == 0)
    }

    @Test func segmentPrimitiveCacheReusesSortedUUIDSetSignatures() {
        let selected = SubtitleSegment(index: 1, start: 0, end: 1, text: "Selected")
        let adjusted = SubtitleSegment(index: 2, start: 1, end: 2, text: "Adjusted")
        let cache = TimelineRenderPacketSegmentPrimitiveCache()
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 1_000,
            contentOffsetX: 0,
            playheadContentX: 120,
            playheadScreenX: 120,
            isPlayheadVisible: false
        )
        let renderBlocks = [
            SegmentTimelineRenderBlock(
                id: selected.id,
                segment: selected,
                rect: CGRect(x: 20, y: 10, width: 80, height: 24)
            ),
            SegmentTimelineRenderBlock(
                id: adjusted.id,
                segment: adjusted,
                rect: CGRect(x: 110, y: 10, width: 80, height: 24)
            )
        ]

        _ = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 30,
            fps: 30,
            renderBlocks: renderBlocks,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [selected.id],
            boundaryDragAdjustedSegmentIDs: [adjusted.id],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 1)
        #expect(cache.uuidSetSortCount == 2)

        _ = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 60,
            fps: 30,
            renderBlocks: renderBlocks,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [selected.id],
            boundaryDragAdjustedSegmentIDs: [adjusted.id],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 1)
        #expect(cache.uuidSetSortCount == 2)

        _ = TimelineRenderPacket.make(
            backend: .metal,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: 48,
            totalFrames: 300,
            currentFrame: 90,
            fps: 30,
            renderBlocks: renderBlocks,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [selected.id],
            boundaryDragAdjustedSegmentIDs: [selected.id, adjusted.id],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: EditorChromePalette(isWhiteModeEnabled: false),
            displayHz: 120,
            segmentPrimitiveCache: cache
        )
        #expect(cache.cacheMissCount == 2)
        #expect(cache.uuidSetSortCount == 3)
    }
}

private func expectApproximately(_ value: Double, _ expected: Double, tolerance: Double = 0.0001) {
    #expect(abs(value - expected) < tolerance)
}

private func expectRenderColorApproximately(
    _ value: TimelineRenderColor,
    _ expected: TimelineRenderColor,
    tolerance: CGFloat = 0.0001
) {
    #expect(abs(value.red - expected.red) < tolerance)
    #expect(abs(value.green - expected.green) < tolerance)
    #expect(abs(value.blue - expected.blue) < tolerance)
    #expect(abs(value.alpha - expected.alpha) < tolerance)
}
