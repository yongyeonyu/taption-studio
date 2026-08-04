import Foundation

/// Cross-host reuse rule for a timeline lane's static rasters.
///
/// Every editor mode transition swaps the host that owns the lane's raster
/// caches, so each swap otherwise starts from an empty cache and pays a full
/// first-render rasterisation pass even when the logical content width is
/// unchanged.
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
/// The bounded carry-over store, the raster images and the host lifecycle
/// remain in the app.
public enum SubtitleTimelineStaticSurfaceCarryOverPolicy {
    /// Whether the incoming host may adopt a carried raster.
    ///
    /// Identity of the cache key is the whole signature test: a changed content
    /// width, display scale, palette, render quality or primitive set produces a
    /// different key, so a stale image can never be adopted.
    ///
    /// `isFirstResolvePass` confines the reuse to the mount that follows a host
    /// swap; `byteBudget` keeps a cache that is not allowed to retain inactive
    /// bytes (the zero-slack measurement configuration) out entirely.
    public static func adopts(
        keysMatch: Bool,
        isFirstResolvePass: Bool,
        byteBudget: Int
    ) -> Bool {
        keysMatch && isFirstResolvePass && byteBudget > 0
    }

    /// Bytes a role may hold across a host swap.
    ///
    /// Half of the owning cache's own limit: enough to cross one transition,
    /// never a second full-size cache generation on top of the live one.
    public static func carryOverByteBudget(roleByteLimit: Int) -> Int {
        max(0, roleByteLimit) / 2
    }

    /// Whether a freshly rendered raster is worth carrying.
    ///
    /// An entry larger than the whole budget would evict everything else and
    /// then evict itself, so it is never stored.
    public static func stores(byteCount: Int, byteBudget: Int) -> Bool {
        byteCount > 0 && byteCount <= max(0, byteBudget)
    }
}
