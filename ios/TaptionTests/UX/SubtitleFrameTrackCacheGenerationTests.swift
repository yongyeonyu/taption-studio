import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct SubtitleFrameTrackCacheGenerationTests {
    @Test func visibleLayoutGenerationChangesForEveryMappedInput() {
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let handle = SubtitleBoundaryHandleKey(segmentID: id, edge: .start)
        let base = visibleGeneration()

        #expect(visibleGeneration(blockCollectionRevision: 2) != base)
        #expect(visibleGeneration(renderFrameRange: 1...120) != base)
        #expect(visibleGeneration(totalFrames: 121) != base)
        #expect(visibleGeneration(contentWidth: 241) != base)
        #expect(visibleGeneration(segmentBlockHeight: 33) != base)
        #expect(visibleGeneration(arrowWidth: 13) != base)
        #expect(visibleGeneration(diamondSize: 19) != base)
        #expect(visibleGeneration(pinnedIDs: [id]) != base)
        #expect(visibleGeneration(attachedDiamondHandleKeys: [handle]) != base)
    }

    @Test func frameRangeAndCriticalIDTokensAreOrderStable() {
        let first = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        let second = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let firstRanges: [UUID: SubtitleBoundaryFrameRange] = [
            first: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30),
            second: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
        ]
        let reorderedRanges: [UUID: SubtitleBoundaryFrameRange] = [
            second: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60),
            first: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30)
        ]

        #expect(
            SubtitleFrameTrackCacheGeneration.boundaryFrameRanges(firstRanges)
                == SubtitleFrameTrackCacheGeneration.boundaryFrameRanges(reorderedRanges)
        )
        #expect(
            SubtitleFrameTrackCacheGeneration.textLayoutPass(
                visibleLayoutRevision: 1,
                sourceWindow: SegmentTimelineViewportStaticTextSourceWindow(minX: 0, maxX: 120),
                criticalSegmentIDs: [first, second],
                editingSubtitleID: nil,
                timelineFontSize: 15,
                maxDisplayLineCount: SubtitleMultilineTextPolicy.maxExplicitLineCount,
                aggressiveSimplificationStates: [false, false]
            )
            == SubtitleFrameTrackCacheGeneration.textLayoutPass(
                visibleLayoutRevision: 1,
                sourceWindow: SegmentTimelineViewportStaticTextSourceWindow(minX: 0, maxX: 120),
                criticalSegmentIDs: [second, first],
                editingSubtitleID: nil,
                timelineFontSize: 15,
                maxDisplayLineCount: SubtitleMultilineTextPolicy.maxExplicitLineCount,
                aggressiveSimplificationStates: [false, false]
            )
        )
    }

    private func visibleGeneration(
        blockCollectionRevision: UInt64 = 1,
        renderFrameRange: ClosedRange<Int> = 0...120,
        totalFrames: Int = 120,
        contentWidth: CGFloat = 240,
        segmentBlockHeight: CGFloat = 32,
        arrowWidth: CGFloat = 12,
        diamondSize: CGFloat = 18,
        pinnedIDs: Set<UUID> = [],
        attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey> = []
    ) -> SubtitleFrameTrackCacheGeneration.VisibleLayout {
        SubtitleFrameTrackCacheGeneration.visibleLayout(
            blockCollectionRevision: blockCollectionRevision,
            renderFrameRange: renderFrameRange,
            totalFrames: totalFrames,
            frameGeometry: TimelineViewportFrameGeometry(
                contentWidth: contentWidth,
                contentOffsetX: 0,
                totalFrames: totalFrames
            ),
            segmentBlockHeight: segmentBlockHeight,
            arrowSize: CGSize(width: arrowWidth, height: 10),
            diamondSize: diamondSize,
            pinnedIDs: pinnedIDs,
            attachedDiamondHandleKeys: attachedDiamondHandleKeys
        )
    }
}
