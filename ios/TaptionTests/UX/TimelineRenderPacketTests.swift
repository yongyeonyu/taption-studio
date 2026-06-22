import CoreGraphics
import Foundation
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
}

private func expectApproximately(_ value: Double, _ expected: Double, tolerance: Double = 0.0001) {
    #expect(abs(value - expected) < tolerance)
}
