import Foundation
import Testing
@testable import Taption

struct SubtitleFrameTrackTextLayoutPassCacheTests {
    @Test func cacheReusesPassForIdenticalSignature() {
        let segmentID = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        let layouts = [blockLayout(id: segmentID)]
        let cache = SubtitleFrameTrackTextLayoutPassCache()
        var rebuilds = 0

        let first = cache.resolve(
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            rebuilds += 1
            return payload(for: layouts, marker: "first")
        }
        let second = cache.resolve(
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            rebuilds += 1
            return payload(for: layouts, marker: "second")
        }

        #expect(!first.cacheHit)
        #expect(second.cacheHit)
        #expect(rebuilds == 1)
        #expect(cache.lookupCount == 2)
        #expect(cache.hitCount == 1)
        #expect(cache.rebuildCount == 1)
        #expect(second.textLayoutPass.displayLinesBySegmentID[segmentID] == ["first"])
    }

    @Test func criticalSegmentIDsAreOrderIndependent() {
        let firstID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        let secondID = UUID(uuidString: "88888888-8888-8888-8888-888888888888")!
        let layouts = [
            blockLayout(id: firstID, text: "First"),
            blockLayout(id: secondID, text: "Second", startX: 80)
        ]
        let cache = SubtitleFrameTrackTextLayoutPassCache()

        _ = cache.resolve(
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [firstID, secondID],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "first")
        }
        let second = cache.resolve(
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [secondID, firstID],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "second")
        }

        #expect(second.cacheHit)
        #expect(cache.rebuildCount == 1)
    }

    @Test func cacheRebuildsWhenTextWindowEditingFontOrSimplificationInputsChange() {
        let segmentID = UUID(uuidString: "99999999-9999-9999-9999-999999999999")!
        let layouts = [blockLayout(id: segmentID, text: "Original")]
        let cache = SubtitleFrameTrackTextLayoutPassCache()

        _ = cache.resolve(
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "baseline")
        }
        let textChanged = cache.resolve(
            visibleBlockLayouts: [blockLayout(id: segmentID, text: "Changed")],
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "text")
        }
        let windowChanged = cache.resolve(
            visibleBlockLayouts: [blockLayout(id: segmentID, text: "Changed")],
            sourceWindow: sourceWindow(minX: 10, maxX: 130),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "window")
        }
        let editingChanged = cache.resolve(
            visibleBlockLayouts: [blockLayout(id: segmentID, text: "Changed")],
            sourceWindow: sourceWindow(minX: 10, maxX: 130),
            criticalSegmentIDs: [],
            editingSubtitleID: segmentID,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "editing")
        }
        let fontChanged = cache.resolve(
            visibleBlockLayouts: [blockLayout(id: segmentID, text: "Changed")],
            sourceWindow: sourceWindow(minX: 10, maxX: 130),
            criticalSegmentIDs: [],
            editingSubtitleID: segmentID,
            timelineFontSize: 18,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "font")
        }
        let simplificationChanged = cache.resolve(
            visibleBlockLayouts: [blockLayout(id: segmentID, text: "Changed")],
            sourceWindow: sourceWindow(minX: 10, maxX: 130),
            criticalSegmentIDs: [],
            editingSubtitleID: segmentID,
            timelineFontSize: 18,
            usesAggressivePhoneSegmentSimplification: { _ in true }
        ) {
            payload(for: layouts, marker: "simplification")
        }

        #expect(!textChanged.cacheHit)
        #expect(!windowChanged.cacheHit)
        #expect(!editingChanged.cacheHit)
        #expect(!fontChanged.cacheHit)
        #expect(!simplificationChanged.cacheHit)
        #expect(cache.rebuildCount == 6)
        #expect(cache.hitCount == 0)
    }

    private func blockLayout(
        id: UUID,
        text: String = "Subtitle",
        startX: CGFloat = 0,
        visualWidth: CGFloat = 72,
        isGap: Bool = false
    ) -> SubtitleFrameTrackView.VisibleBlockLayout {
        let segment = SubtitleSegment(
            id: id,
            index: 1,
            start: 0,
            end: 1,
            text: text,
            isGap: isGap
        )
        let block = SegmentTimelineBlock(
            id: id,
            segment: segment,
            startFrame: 0,
            endFrame: 30
        )
        return SubtitleFrameTrackView.VisibleBlockLayout(
            id: id,
            block: block,
            startX: startX,
            endX: startX + visualWidth,
            width: visualWidth,
            visualX: startX,
            visualWidth: visualWidth,
            arrowInset: 0,
            arrowStackOffset: 0,
            arrowStackShift: 0,
            showsStartDiamond: false,
            showsEndDiamond: false
        )
    }

    private func sourceWindow(
        minX: CGFloat = 0,
        maxX: CGFloat = 120
    ) -> SegmentTimelineViewportStaticTextSourceWindow {
        SegmentTimelineViewportStaticTextSourceWindow(minX: minX, maxX: maxX)
    }

    private func payload(
        for layouts: [SubtitleFrameTrackView.VisibleBlockLayout],
        marker: String
    ) -> SubtitleFrameTrackTextLayoutPassCachePayload {
        let displayLinesBySegmentID = Dictionary(
            uniqueKeysWithValues: layouts.map { layout in
                (layout.id, [marker])
            }
        )
        return SubtitleFrameTrackTextLayoutPassCachePayload(
            staticTextSourceResolution: SubtitleTimelineStaticTextSourceResolution(
                blockLayouts: layouts,
                diagnostics: .zero
            ),
            textLayoutPass: SubtitleTimelineTextLayoutPass(
                diagnostics: SegmentTimelineTextLayoutDiagnostics(
                    staticTextBlockCount: layouts.count,
                    editingTextBlockCount: 0,
                    visibleTextLineCount: layouts.count,
                    visibleTextCharacterCount: marker.count,
                    usesEquatableStaticTextReuse: true,
                    usesRetainedDisplayLineCache: true,
                    displayLineCacheLookupCount: layouts.count,
                    displayLineCacheHitCount: max(0, layouts.count - 1),
                    displayLineCacheMissCount: min(1, layouts.count)
                ),
                displayLinesBySegmentID: displayLinesBySegmentID
            )
        )
    }
}
