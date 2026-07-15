import Foundation
import Testing
@testable import Taption

struct SubtitleFrameTrackTextLayoutPassCacheTests {
    @Test func emptyTextPassFastPathRemainsDarkWithoutMeasuredCPUImprovement() {
        #expect(!SubtitleFrameTrackEmptyTextPassWiring.defaultIsEnabled)
    }

    @Test func cacheReusesPassForIdenticalSignature() {
        let segmentID = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        let layouts = [blockLayout(id: segmentID)]
        let cache = SubtitleFrameTrackTextLayoutPassCache()
        var rebuilds = 0

        let first = cache.resolve(
            generation: generation(),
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
            generation: generation(),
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
            generation: generation(criticalSegmentIDs: [firstID, secondID]),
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
            generation: generation(criticalSegmentIDs: [secondID, firstID]),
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
            generation: generation(),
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
            generation: generation(visibleLayoutRevision: 2),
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
            generation: generation(
                visibleLayoutRevision: 2,
                sourceWindow: sourceWindow(minX: 10, maxX: 130)
            ),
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
            generation: generation(
                visibleLayoutRevision: 2,
                sourceWindow: sourceWindow(minX: 10, maxX: 130),
                editingSubtitleID: segmentID
            ),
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
            generation: generation(
                visibleLayoutRevision: 2,
                sourceWindow: sourceWindow(minX: 10, maxX: 130),
                editingSubtitleID: segmentID,
                timelineFontSize: 18
            ),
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
            generation: generation(
                visibleLayoutRevision: 2,
                sourceWindow: sourceWindow(minX: 10, maxX: 130),
                editingSubtitleID: segmentID,
                timelineFontSize: 18,
                aggressiveSimplificationStates: [true]
            ),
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

    @Test func generationTokenChangesForEachTextLayoutSignatureInput() {
        let segmentID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        let base = generation()

        #expect(generation(visibleLayoutRevision: 2) != base)
        #expect(generation(sourceWindow: sourceWindow(minX: 10, maxX: 120)) != base)
        #expect(generation(criticalSegmentIDs: [segmentID]) != base)
        #expect(generation(editingSubtitleID: segmentID) != base)
        #expect(generation(timelineFontSize: 18) != base)
        #expect(generation(maxDisplayLineCount: 4) != base)
        #expect(generation(aggressiveSimplificationStates: [true]) != base)
        #expect(generation(textFocusRenderingIDs: [segmentID]) != base)
    }

    @Test func textFocusWindowMoveInvalidatesFallbackSignature() {
        let segmentID = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
        let firstFocusID = UUID(uuidString: "EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE")!
        let secondFocusID = UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")!
        let layouts = [blockLayout(id: segmentID)]
        let cache = SubtitleFrameTrackTextLayoutPassCache()

        _ = cache.resolve(
            generation: generation(textFocusRenderingIDs: [firstFocusID]),
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            textFocusRenderingIDs: [firstFocusID],
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "first")
        }
        // Identical layout with only the focus window moved: the fallback
        // signature must miss (rebuild) instead of re-keying the stale
        // payload to the new generation.
        let moved = cache.resolve(
            generation: generation(textFocusRenderingIDs: [secondFocusID]),
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            textFocusRenderingIDs: [secondFocusID],
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "moved")
        }

        #expect(!moved.cacheHit)
        #expect(cache.rebuildCount == 2)
        #expect(moved.textLayoutPass.displayLinesBySegmentID[segmentID] == ["moved"])
    }

    @Test func unchangedGenerationSkipsVisibleLayoutSignatureBuild() {
        let firstID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let secondID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
        let cache = SubtitleFrameTrackTextLayoutPassCache()
        let token = generation()
        var rebuilds = 0

        _ = cache.resolve(
            generation: token,
            visibleBlockLayouts: [blockLayout(id: firstID, text: "First")],
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            rebuilds += 1
            return payload(for: [blockLayout(id: firstID, text: "First")], marker: "first")
        }
        let skipped = cache.resolve(
            generation: token,
            visibleBlockLayouts: [blockLayout(id: secondID, text: "Changed")],
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            rebuilds += 1
            return payload(for: [blockLayout(id: secondID, text: "Changed")], marker: "second")
        }

        #expect(skipped.cacheHit)
        #expect(rebuilds == 1)
        #expect(skipped.textLayoutPass.displayLinesBySegmentID[firstID] == ["first"])
        #expect(skipped.textLayoutPass.displayLinesBySegmentID[secondID] == nil)
    }

    @Test func eligibilitySkipsNarrowOrOutOfFocusTextButKeepsWideAndEditingText() {
        let segmentID = UUID(uuidString: "12121212-1212-1212-1212-121212121212")!
        let narrow = [
            blockLayout(
                id: segmentID,
                visualWidth: CGFloat(
                    TimelineSubtitleSegmentContentVisibilityPolicy.minimumTextDisplayWidth - 0.1
                )
            )
        ]
        let wide = [blockLayout(id: segmentID, visualWidth: 160)]

        let narrowResult = SubtitleFrameTrackTextLayoutEligibility.resolve(
            visibleBlockLayouts: narrow,
            editingSubtitleID: nil,
            textFocusRenderingIDs: nil,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        )
        let wideResult = SubtitleFrameTrackTextLayoutEligibility.resolve(
            visibleBlockLayouts: wide,
            editingSubtitleID: nil,
            textFocusRenderingIDs: nil,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        )
        let outOfFocusResult = SubtitleFrameTrackTextLayoutEligibility.resolve(
            visibleBlockLayouts: wide,
            editingSubtitleID: nil,
            textFocusRenderingIDs: [],
            usesAggressivePhoneSegmentSimplification: { _ in false }
        )
        let editingResult = SubtitleFrameTrackTextLayoutEligibility.resolve(
            visibleBlockLayouts: narrow,
            editingSubtitleID: segmentID,
            textFocusRenderingIDs: [],
            usesAggressivePhoneSegmentSimplification: { _ in false }
        )

        #expect(!narrowResult.hasRenderableText)
        #expect(wideResult.hasRenderableText)
        #expect(!outOfFocusResult.hasRenderableText)
        #expect(editingResult.hasRenderableText)
        #expect(narrowResult.aggressiveSimplificationStates == [false])
    }

    @Test func emptyPassReusesAcrossGeometryGenerationsAndPopulatedPassDoesNotReuseIt() {
        let segmentID = UUID(uuidString: "34343434-3434-3434-3434-343434343434")!
        let layouts = [blockLayout(id: segmentID, visualWidth: 160)]
        let cache = SubtitleFrameTrackTextLayoutPassCache()

        let first = cache.resolveEmpty(generation: generation(visibleLayoutRevision: 1))
        let second = cache.resolveEmpty(generation: generation(visibleLayoutRevision: 2))
        let populated = cache.resolve(
            generation: generation(visibleLayoutRevision: 2),
            visibleBlockLayouts: layouts,
            sourceWindow: sourceWindow(),
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: 15,
            usesAggressivePhoneSegmentSimplification: { _ in false }
        ) {
            payload(for: layouts, marker: "populated")
        }

        #expect(!first.cacheHit)
        #expect(second.cacheHit)
        #expect(second.staticTextSourceResolution.blockLayouts.isEmpty)
        #expect(second.textLayoutPass.displayLinesBySegmentID.isEmpty)
        #expect(!populated.cacheHit)
        #expect(populated.textLayoutPass.displayLinesBySegmentID[segmentID] == ["populated"])
        #expect(cache.lookupCount == 3)
        #expect(cache.hitCount == 1)
        #expect(cache.rebuildCount == 2)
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

    private func generation(
        visibleLayoutRevision: UInt64 = 1,
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow = SegmentTimelineViewportStaticTextSourceWindow(minX: 0, maxX: 120),
        criticalSegmentIDs: Set<UUID> = [],
        editingSubtitleID: UUID? = nil,
        timelineFontSize: CGFloat = 15,
        maxDisplayLineCount: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount,
        aggressiveSimplificationStates: [Bool] = [false],
        textFocusRenderingIDs: Set<UUID>? = nil
    ) -> SubtitleFrameTrackCacheGeneration.TextLayoutPass {
        SubtitleFrameTrackCacheGeneration.textLayoutPass(
            visibleLayoutRevision: visibleLayoutRevision,
            sourceWindow: sourceWindow,
            criticalSegmentIDs: criticalSegmentIDs,
            editingSubtitleID: editingSubtitleID,
            timelineFontSize: timelineFontSize,
            maxDisplayLineCount: maxDisplayLineCount,
            aggressiveSimplificationStates: aggressiveSimplificationStates,
            textFocusRenderingIDs: textFocusRenderingIDs
        )
    }
}
