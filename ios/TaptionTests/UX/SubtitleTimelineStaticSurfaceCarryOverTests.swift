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
}
