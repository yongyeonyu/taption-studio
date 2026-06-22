import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct TimelineRenderPacketTests {
    @Test func packetCarriesBackendLayoutAndSegmentState() {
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
        #expect(packet.playhead.viewportX == 200)
        #expect(packet.segments.first?.segmentID == segment.id)
        #expect(packet.segments.first?.startFrame == 0)
        #expect(packet.segments.first?.endFrame == 30)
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
