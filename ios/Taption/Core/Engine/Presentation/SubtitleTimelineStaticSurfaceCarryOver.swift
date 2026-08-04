import Foundation
import TaptionCoreEngine

/// Cross-host reuse rule for the subtitle lane's static rasters.
///
/// Every editor mode transition swaps the SwiftUI subtitle lane for a fresh
/// instance. Because the raster caches are `@StateObject` members of that
/// instance, each swap started from an empty cache and paid a full
/// `subtitle_static_render_surface_rebuilt reason=first_render` rasterisation
/// pass — build 29 logged one per entry and one per exit at 03:49:54-57 while
/// the prepared lease kept the logical content width unchanged.
///
/// The rasters themselves are host-independent: their cache keys already encode
/// page geometry, display scale, palette/render-quality colours and every
/// source primitive. Carrying them in a small shared store therefore lets the
/// incoming host adopt the outgoing image without any chance of presenting a
/// raster that belongs to a different static signature.
///
/// This is deliberately *not* a general second-level cache. Adoption is limited
/// to a cache instance's first resolve pass, so steady-state pan, zoom and
/// eviction behaviour — and the byte budgets that drive them — are unchanged.
///
/// The decision arithmetic itself lives in `TaptionCoreEngine`; this enum is the
/// source-compatible app seam. The bounded store below stays in the app because
/// it is `@MainActor` and holds the raster images.
nonisolated enum SubtitleTimelineStaticSurfaceCarryOverPolicy {
    /// Whether the incoming host may adopt a carried raster.
    ///
    /// Identity of the cache key is the whole signature test: a changed content
    /// width, display scale, palette, render quality or primitive set produces a
    /// different key, so a stale image can never be adopted.
    ///
    /// `isFirstResolvePass` confines the reuse to the mount that follows a host
    /// swap; `byteBudget` keeps a cache that is not allowed to retain inactive
    /// bytes (the shipped zero-slack measurement configuration) out entirely.
    static func adopts(
        keysMatch: Bool,
        isFirstResolvePass: Bool,
        byteBudget: Int
    ) -> Bool {
        TaptionCoreEngine.SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
            keysMatch: keysMatch,
            isFirstResolvePass: isFirstResolvePass,
            byteBudget: byteBudget
        )
    }

    /// Bytes a role may hold across a host swap.
    ///
    /// Half of the owning cache's own limit: enough to cross one transition,
    /// never a second full-size cache generation on top of the live one.
    static func carryOverByteBudget(roleByteLimit: Int) -> Int {
        TaptionCoreEngine.SubtitleTimelineStaticSurfaceCarryOverPolicy
            .carryOverByteBudget(roleByteLimit: roleByteLimit)
    }

    /// Whether a freshly rendered raster is worth carrying.
    ///
    /// An entry larger than the whole budget would evict everything else and
    /// then evict itself, so it is never stored.
    static func stores(byteCount: Int, byteBudget: Int) -> Bool {
        TaptionCoreEngine.SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
            byteCount: byteCount,
            byteBudget: byteBudget
        )
    }
}

/// Bounded, insertion-ordered store shared by every subtitle lane instance.
///
/// The per-instance caches remain the hot path; this only answers the first
/// lookup a newly mounted host makes.
@MainActor
final class SubtitleTimelineStaticSurfaceCarryOverStore<Key: Hashable, Value> {
    private struct Entry {
        let value: Value
        let byteCount: Int
    }

    private var entries: [Key: Entry] = [:]
    private var insertionOrder: [Key] = []

    private(set) var residentByteCount = 0
    private(set) var adoptionCount = 0

    init() {}

    // swiftc 6-era Release-only workaround: the OPTIMIZER (EarlyPerfInliner)
    // segfaults specializing this generic class's implicit deinit during
    // archive builds (simulator/debug builds are unaffected). An explicit
    // deinit that first empties the dictionaries changes the SIL the inliner
    // sees and avoids the crash. Do not remove without re-running a Release
    // archive.
    deinit {
        entries.removeAll()
        insertionOrder.removeAll()
    }

    var entryCount: Int { entries.count }

    func value(
        for key: Key,
        isFirstResolvePass: Bool,
        byteBudget: Int
    ) -> Value? {
        guard let entry = entries[key],
              SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                  keysMatch: true,
                  isFirstResolvePass: isFirstResolvePass,
                  byteBudget: byteBudget
              ) else {
            return nil
        }
        adoptionCount += 1
        return entry.value
    }

    func store(
        _ value: Value,
        byteCount: Int,
        for key: Key,
        byteBudget: Int
    ) {
        let budget = max(0, byteBudget)
        guard SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
            byteCount: byteCount,
            byteBudget: budget
        ) else {
            return
        }
        if let existing = entries.removeValue(forKey: key) {
            residentByteCount -= existing.byteCount
            insertionOrder.removeAll { $0 == key }
        }
        entries[key] = Entry(value: value, byteCount: byteCount)
        insertionOrder.append(key)
        residentByteCount += byteCount
        while residentByteCount > budget, let oldest = insertionOrder.first {
            insertionOrder.removeFirst()
            if let removed = entries.removeValue(forKey: oldest) {
                residentByteCount -= removed.byteCount
            }
        }
    }

    func removeAll() {
        entries.removeAll(keepingCapacity: false)
        insertionOrder.removeAll(keepingCapacity: false)
        residentByteCount = 0
    }
}
