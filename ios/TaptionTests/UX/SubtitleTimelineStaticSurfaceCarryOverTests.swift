import Foundation
import Testing

@testable import Taption

/// Owner P0: the editor mode transition missed its presentation budget because
/// every host swap mounted a fresh subtitle lane whose `@StateObject` raster
/// caches were empty, forcing a full
/// `subtitle_static_render_surface_rebuilt reason=first_render` pass per entry
/// and per exit (build 29, 03:49:54-57) even though the logical content width
/// was preserved by the prepared lease.
///
/// The carry-over store lets the incoming host adopt the outgoing raster, and
/// these tests pin the two properties that make that safe: only an identical
/// key is adopted, and the store never grows past its adaptive byte budget.
@MainActor
struct SubtitleTimelineStaticSurfaceCarryOverTests {

    // MARK: - 1. Reuse decision

    @Test func adoptsOnlyWhenTheIncomingKeyIsIdentical() {
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: true,
                byteBudget: 1_000
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: false,
                isFirstResolvePass: true,
                byteBudget: 1_000
            )
        )
    }

    /// Steady-state pan, zoom and eviction must stay byte-identical to before:
    /// only the mount that follows a host swap may adopt.
    @Test func adoptionIsConfinedToTheFirstResolvePassAndAFundedCache() {
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: false,
                byteBudget: 1_000
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: true,
                byteBudget: 0
            )
        )
    }

    @Test func carriedRasterIsAdoptedByTheIncomingHost() {
        let store = SubtitleTimelineStaticSurfaceCarryOverStore<String, Int>()
        store.store(7, byteCount: 100, for: "page-0", byteBudget: 1_000)

        #expect(store.value(for: "page-0", isFirstResolvePass: true, byteBudget: 1_000) == 7)
        #expect(store.adoptionCount == 1)
    }

    /// A different static signature produces a different key, so a stale raster
    /// can never survive a palette, render-quality, scale or content change.
    @Test func mismatchedKeyNeverAdoptsAStaleRaster() {
        let store = SubtitleTimelineStaticSurfaceCarryOverStore<String, Int>()
        store.store(7, byteCount: 100, for: "page-0:white_mode", byteBudget: 1_000)

        #expect(store.value(for: "page-0:dark_mode", isFirstResolvePass: true, byteBudget: 1_000) == nil)
        #expect(store.adoptionCount == 0)
    }

    // MARK: - 2. Memory budget

    /// The carry-over is half of the role's own adaptive limit: enough to cross
    /// one host swap, never a second full cache generation.
    @Test func carryOverBudgetStaysUnderTheRoleLimit() {
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: 8_000_000
            ) == 4_000_000
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: 0
            ) == 0
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: -1
            ) == 0
        )
    }

    @Test func oversizedRasterIsNeverStored() {
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 1_001,
                byteBudget: 1_000
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 0,
                byteBudget: 1_000
            )
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 1_000,
                byteBudget: 1_000
            )
        )

        let store = SubtitleTimelineStaticSurfaceCarryOverStore<String, Int>()
        store.store(1, byteCount: 4_000, for: "huge", byteBudget: 1_000)
        #expect(store.entryCount == 0)
        #expect(store.residentByteCount == 0)
    }

    @Test func oldestEntriesAreEvictedBeforeTheBudgetIsExceeded() {
        let store = SubtitleTimelineStaticSurfaceCarryOverStore<String, Int>()
        store.store(1, byteCount: 600, for: "page-0", byteBudget: 1_000)
        store.store(2, byteCount: 300, for: "page-1", byteBudget: 1_000)
        #expect(store.entryCount == 2)
        #expect(store.residentByteCount == 900)

        store.store(3, byteCount: 400, for: "page-2", byteBudget: 1_000)
        #expect(store.residentByteCount <= 1_000)
        #expect(store.value(for: "page-0", isFirstResolvePass: true, byteBudget: 1_000) == nil)
        #expect(store.value(for: "page-2", isFirstResolvePass: true, byteBudget: 1_000) == 3)
    }

    @Test func rewritingAKeyDoesNotDoubleCountItsBytes() {
        let store = SubtitleTimelineStaticSurfaceCarryOverStore<String, Int>()
        store.store(1, byteCount: 400, for: "page-0", byteBudget: 1_000)
        store.store(2, byteCount: 500, for: "page-0", byteBudget: 1_000)

        #expect(store.entryCount == 1)
        #expect(store.residentByteCount == 500)
        #expect(store.value(for: "page-0", isFirstResolvePass: true, byteBudget: 1_000) == 2)
    }

    // MARK: - 3. Wiring

    /// Every raster cache the mode transition rebuilds must consult the shared
    /// store, or the transition keeps paying its own `first_render` pass.
    @Test func everyStaticRasterCacheConsultsTheCarryOverStore() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleTimelineStaticSurfaceCache.swift"
            ),
            encoding: .utf8
        )
        let storeDeclarations = source.components(
            separatedBy: "SubtitleTimelineStaticSurfaceCarryOverStore<"
        ).count - 1
        let adoptions = source.components(
            separatedBy: "Self.carryOver.value("
        ).count - 1
        let stores = source.components(
            separatedBy: "Self.carryOver.store("
        ).count - 1

        #expect(storeDeclarations == 3)
        #expect(adoptions == 3)
        #expect(stores == 3)
    }

    /// Owner 00.00.34 (35) "편집모드 진입 딜레이 있음": the rasters were carried
    /// but the per-block CoreText wrap was not, so every mode entry still
    /// re-typeset every visible subtitle inside the transition's own
    /// synchronous body evaluation. The wrap cache lives on the swapped lane,
    /// so it must consult the same shared store.
    @Test func theDisplayLineWrapCacheAlsoConsultsTheCarryOverStore() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleFrameTrackSupport.swift"
            ),
            encoding: .utf8
        )
        #expect(
            source.contains(
                "SubtitleTimelineStaticSurfaceCarryOverStore<\n"
                    + "        SubtitleTimelineDisplayLineCacheKey, [String]\n"
                    + "    >()"
            )
        )
        #expect(source.contains("Self.carryOver.value("))
        #expect(source.contains("Self.carryOver.store("))
        // The wrap batch makes one lookup per visible block, so the resolve
        // pass has to close on the batch, never on the lookup.
        #expect(
            source.contains(
                "func retainOnly(_ keys: Set<SubtitleTimelineDisplayLineCacheKey>) {"
            )
        )
        #expect(source.contains("hasCompletedFirstResolvePass = true"))
    }

    /// Wrapped display lines cross a host swap under the same two rules the
    /// rasters use: identical key only, and only on the first resolve pass.
    @Test func carriedDisplayLinesAreAdoptedOnceByTheIncomingLane() {
        let store = SubtitleTimelineStaticSurfaceCarryOverStore<String, [String]>()
        let lines = ["첫 번째 줄", "두 번째 줄"]
        store.store(lines, byteCount: 240, for: "seg-0:220pt:15pt", byteBudget: 4_000)

        #expect(
            store.value(
                for: "seg-0:220pt:15pt",
                isFirstResolvePass: true,
                byteBudget: 4_000
            ) == lines
        )
        // A later width (a real zoom change) is a different key: the incoming
        // lane re-typesets instead of showing lines wrapped for another width.
        #expect(
            store.value(
                for: "seg-0:180pt:15pt",
                isFirstResolvePass: true,
                byteBudget: 4_000
            ) == nil
        )
        // Steady state after the swap never adopts.
        #expect(
            store.value(
                for: "seg-0:220pt:15pt",
                isFirstResolvePass: false,
                byteBudget: 4_000
            ) == nil
        )
    }

    @Test func blockCollectionCacheIncrementallyPatchesTextOnlyEditWithoutFullRebuild() {
        let fps: Double = 30
        let count = 1_000
        let totalFrames = count * 60
        let baseSubtitles: [SubtitleSegment] = (0..<count).map { idx in
            let startFrame = idx * 60
            return SubtitleSegment(
                index: idx + 1,
                start: FrameClockSync.time(for: startFrame, fps: fps),
                end: FrameClockSync.time(for: startFrame + 50, fps: fps),
                text: "Row \(idx)"
            )
        }
        let cache = SubtitleFrameTrackBlockCollectionCache()
        func makePayload(_ rows: [SubtitleSegment]) -> SubtitleFrameTrackBlockCollectionCachePayload {
            var blocks: [SegmentTimelineBlock] = []
            var blocksByID: [UUID: SegmentTimelineBlock] = [:]
            var blockIndexByID: [UUID: Int] = [:]
            blocks.reserveCapacity(rows.count)
            blocksByID.reserveCapacity(rows.count)
            blockIndexByID.reserveCapacity(rows.count)
            for (idx, seg) in rows.enumerated() {
                let r = FrameClockSync.segmentFrameRange(for: seg, fps: fps)
                let startFrame = FrameClockSync.clampedFrame(r.lowerBound, totalFrames: totalFrames)
                let endFrame = max(startFrame + 1, FrameClockSync.clampedFrame(r.upperBound, totalFrames: totalFrames))
                let block = SegmentTimelineBlock(
                    id: seg.id,
                    segment: seg,
                    startFrame: startFrame,
                    endFrame: endFrame
                )
                blocks.append(block)
                blocksByID[seg.id] = block
                blockIndexByID[seg.id] = idx
            }
            return SubtitleFrameTrackBlockCollectionCachePayload(
                blockCollection: SegmentTimelineBlockCollection(
                    blocks: blocks,
                    blocksByID: blocksByID,
                    blockIndexByID: blockIndexByID
                ),
                attachedDiamondHandleKeys: SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
                    from: rows,
                    fps: fps,
                    frameRanges: nil
                )
            )
        }

        let gen1 = SubtitleFrameTrackCacheGeneration.blockCollection(
            subtitlesRevision: 1,
            totalFrames: totalFrames,
            fps: fps,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        )
        let first = cache.resolve(
            generation: gen1,
            displaySubtitles: baseSubtitles,
            totalFrames: totalFrames,
            fps: fps,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            makePayload(baseSubtitles)
        }
        #expect(cache.rebuildCount == 1)
        #expect(first.blockCollection.blocks.count == count)

        var updatedSubtitles = baseSubtitles
        let editedID = updatedSubtitles[500].id
        updatedSubtitles[500] = updatedSubtitles[500].updatingText("Updated row 500")
        let gen2 = SubtitleFrameTrackCacheGeneration.blockCollection(
            subtitlesRevision: 2,
            totalFrames: totalFrames,
            fps: fps,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        )
        let second = cache.resolve(
            generation: gen2,
            displaySubtitles: updatedSubtitles,
            totalFrames: totalFrames,
            fps: fps,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            makePayload(updatedSubtitles)
        }

        #expect(cache.rebuildCount == 1)
        #expect(second.blockCollection.blocks.count == count)
        #expect(second.blockCollection.blocks[500].segment.text == "Updated row 500")
        #expect(second.blockCollection.blocksByID[editedID]?.segment.text == "Updated row 500")
        #expect(second.blockCollection.blockIndexByID[editedID] == 500)
        #expect(second.attachedDiamondHandleKeys == first.attachedDiamondHandleKeys)
    }
}
