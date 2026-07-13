import CoreGraphics
import Foundation
import Testing
@testable import Taption

@Suite struct SubtitleFrameTrackPreparationCacheTests {
    @Test @MainActor func textPreparationSkipsRepeatedPerBlockBuildWork() {
        let cache = SubtitleFrameTrackTextLayoutPreparationCache()
        let key = textKey()
        var buildCount = 0

        _ = cache.resolve(key: key) {
            buildCount += 1
            return emptyTextResolution()
        }
        _ = cache.resolve(key: key) {
            buildCount += 1
            return emptyTextResolution()
        }

        #expect(buildCount == 1)
        #expect(cache.lookupCount == 2)
        #expect(cache.hitCount == 1)
        #expect(cache.rebuildCount == 1)
    }

    @Test @MainActor func textPreparationInvalidatesForEditingAndFocusInputs() {
        let cache = SubtitleFrameTrackTextLayoutPreparationCache()
        let firstID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let secondID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        var buildCount = 0

        for key in [
            textKey(),
            textKey(editingSubtitleID: firstID),
            textKey(editingSubtitleID: firstID, textFocusRenderingIDs: [secondID])
        ] {
            _ = cache.resolve(key: key) {
                buildCount += 1
                return emptyTextResolution()
            }
        }

        #expect(buildCount == 3)
        #expect(cache.rebuildCount == 3)
    }

    @Test @MainActor func staticPreparationRetainsArraysAcrossPlaybackOnlyReevaluation() {
        let cache = SubtitleFrameTrackStaticRenderPreparationCache()
        let key = staticKey()
        var buildCount = 0

        let first = cache.resolve(key: key) {
            buildCount += 1
            return emptyStaticPayload()
        }
        let second = cache.resolve(key: key) {
            buildCount += 1
            return emptyStaticPayload()
        }

        #expect(buildCount == 1)
        #expect(first.cacheHit == false)
        #expect(second.cacheHit == true)
        #expect(first.generation == second.generation)
        #expect(cache.hitCount == 1)
    }

    @Test @MainActor func staticPreparationInvalidatesEveryRenderAuthority() {
        let cache = SubtitleFrameTrackStaticRenderPreparationCache()
        let criticalID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let mergeID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        var buildCount = 0

        for key in [
            staticKey(),
            staticKey(interactionCriticalSegmentIDs: [criticalID]),
            staticKey(interactionCriticalSegmentIDs: [criticalID], mergePreviewCandidateSegmentIDs: [mergeID]),
            staticKey(
                interactionCriticalSegmentIDs: [criticalID],
                mergePreviewCandidateSegmentIDs: [mergeID],
                usesWhiteMode: true
            )
        ] {
            _ = cache.resolve(key: key) {
                buildCount += 1
                return emptyStaticPayload()
            }
        }

        #expect(buildCount == 4)
        #expect(cache.rebuildCount == 4)
    }

    private func textKey(
        editingSubtitleID: UUID? = nil,
        textFocusRenderingIDs: Set<UUID>? = nil
    ) -> SubtitleFrameTrackTextLayoutPreparationKey {
        SubtitleFrameTrackTextLayoutPreparationKey(
            visibleLayoutRevision: 1,
            sourceWindow: SegmentTimelineViewportStaticTextSourceWindow(minX: 0, maxX: 320),
            criticalSegmentIDs: [],
            editingSubtitleID: editingSubtitleID,
            timelineFontSize: 15,
            maxDisplayLineCount: 1,
            textFocusRenderingIDs: textFocusRenderingIDs,
            usesPhoneSimplificationPolicy: false
        )
    }

    private func staticKey(
        interactionCriticalSegmentIDs: Set<UUID> = [],
        mergePreviewCandidateSegmentIDs: Set<UUID> = [],
        usesWhiteMode: Bool = false
    ) -> SubtitleFrameTrackStaticRenderPreparationKey {
        SubtitleFrameTrackStaticRenderPreparationKey(
            visibleLayoutRevision: 1,
            segmentCenterY: 40,
            segmentBlockHeight: 32,
            allowsTimelineEditing: true,
            contentWidth: 1_024,
            duration: 120,
            displayScale: 2,
            lodCoalescingMultiplier: 1,
            interactionCriticalSegmentIDs: interactionCriticalSegmentIDs,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
        )
    }

    private func emptyTextResolution() -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        SubtitleFrameTrackTextLayoutPassCacheResolution(
            staticTextSourceResolution: SubtitleTimelineStaticTextSourceResolution(
                blockLayouts: [],
                diagnostics: .zero
            ),
            textLayoutPass: SubtitleTimelineTextLayoutPass(
                diagnostics: .zero,
                displayLinesBySegmentID: [:]
            ),
            cacheHit: false
        )
    }

    private func emptyStaticPayload() -> SubtitleFrameTrackStaticRenderPreparationPayload {
        SubtitleFrameTrackStaticRenderPreparationPayload(
            visibleRenderBlocks: [],
            staticRenderBlocks: [],
            staticRenderSignature: SegmentTimelineStaticRenderSignature.make(
                renderBlocks: [],
                activeSubtitleID: nil,
                selectedSubtitleID: nil,
                editingSubtitleID: nil,
                mergePreviewCandidateSegmentIDs: [],
                usesWhiteMode: false
            ),
            staticFillPrimitives: []
        )
    }
}
