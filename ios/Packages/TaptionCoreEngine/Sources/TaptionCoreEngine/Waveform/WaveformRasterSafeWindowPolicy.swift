import CoreGraphics
import Foundation

/// A content-space page expressed in points: the origin and width of one
/// retained render window. Raw geometry only — the app's lane-specific window
/// types convert to and from this at the seam.
public struct WaveformRasterPixelWindow: Equatable, Sendable {
    public let startX: CGFloat
    public let width: CGFloat

    public init(startX: CGFloat, width: CGFloat) {
        self.startX = startX
        self.width = width
    }
}

/// Raster ceiling for a retained page.
///
/// An oversized raster surface does not degrade, it produces NOTHING: a page
/// can hold every tick a layout policy produced and still present zero pixels
/// because the surface itself was never allocated. This owner answers four
/// questions with no renderer, no display and no view:
///
/// 1. can a page of this width be rasterized at this display scale at all;
/// 2. how wide may a page be — in whole viewports, because the page origin is
///    quantized to the same viewport grid;
/// 3. how to tile a complete retained page without changing its geometry;
/// 4. which sub-window of an oversized page a single-surface consumer draws.
///
/// A page at or below the ceiling is returned unchanged, so every geometry that
/// already fits is byte-identical to the un-clamped window.
public enum WaveformRasterSafeWindowPolicy {
    /// Widest surface, in PIXELS, a rasterized page may occupy. Chosen to match
    /// the texture ceiling the timeline's other raster plans already name and to
    /// sit inside the measured interval where a page still draws.
    public static let defaultMaximumRasterPixelWidth: CGFloat = 8_192

    /// Whether a surface of `width` points can be rasterized at all.
    public static func isRasterSafe(
        width: CGFloat,
        displayScale: CGFloat,
        maximumRasterPixelWidth: CGFloat = defaultMaximumRasterPixelWidth
    ) -> Bool {
        guard width.isFinite, width > 0, displayScale.isFinite else {
            return false
        }
        return width * max(displayScale, 1) <= maximumRasterPixelWidth
    }

    /// Largest whole number of viewports whose page still rasterizes, in points.
    public static func rasterSafeWidth(
        viewportWidth: CGFloat,
        displayScale: CGFloat,
        maximumRasterPixelWidth: CGFloat = defaultMaximumRasterPixelWidth
    ) -> CGFloat {
        let safePoints = max(1, maximumRasterPixelWidth / max(displayScale, 1))
        guard viewportWidth.isFinite, viewportWidth > 0 else { return safePoints }
        // A page narrower than the visible strip could not cover it, so one
        // viewport is the floor even where it exceeds the ceiling.
        let viewportCount = max(1, (safePoints / viewportWidth).rounded(.down))
        return viewportCount * viewportWidth
    }

    /// Splits one complete retained page into contiguous raster-safe tiles.
    ///
    /// The retained page itself stays wide enough to preserve the interaction
    /// runway owned by `WaveformRetainedPagePlan`. Only the backing surfaces
    /// are partitioned, so every tile moves in the same parent CALayer
    /// transaction and no asynchronous renderer may introduce a position
    /// correction. This differs from `rasterSafeWindow`, which selects one
    /// viewport-containing sub-window for a single-surface consumer such as
    /// the ruler.
    public static func rasterSafeTiles(
        _ window: WaveformRasterPixelWindow,
        displayScale: CGFloat,
        maximumRasterPixelWidth: CGFloat = defaultMaximumRasterPixelWidth
    ) -> [WaveformRasterPixelWindow] {
        guard window.startX.isFinite,
              window.width.isFinite,
              window.width > 0,
              displayScale.isFinite,
              maximumRasterPixelWidth.isFinite,
              maximumRasterPixelWidth > 0 else {
            return []
        }
        let resolvedDisplayScale = max(displayScale, 1)
        let maximumTileWidth = maximumRasterPixelWidth / resolvedDisplayScale
        guard maximumTileWidth.isFinite, maximumTileWidth > 0 else {
            return []
        }
        let rawTileCount = (window.width / maximumTileWidth).rounded(.up)
        guard rawTileCount.isFinite,
              rawTileCount > 0,
              rawTileCount <= CGFloat(Int.max) else {
            return []
        }

        let tileCount = max(1, Int(rawTileCount))
        let endX = window.startX + window.width
        guard endX.isFinite else { return [] }
        return (0..<tileCount).compactMap { index in
            let startX = window.startX
                + maximumTileWidth * CGFloat(index)
            let remainingWidth = endX - startX
            guard remainingWidth > 0 else { return nil }
            return WaveformRasterPixelWindow(
                startX: startX,
                width: index == tileCount - 1
                    ? remainingWidth
                    : min(maximumTileWidth, remainingWidth)
            )
        }
    }

    /// The rasterizable sub-window of a resident page.
    ///
    /// Returns the page unchanged whenever it already fits. Above the ceiling
    /// the returned window is still page-aligned, still inside the supplied
    /// resident page, and still contains the whole visible viewport, so no
    /// navigation frame can expose an unrendered strip.
    public static func rasterSafeWindow(
        _ window: WaveformRasterPixelWindow,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        displayScale: CGFloat,
        maximumRasterPixelWidth: CGFloat = defaultMaximumRasterPixelWidth
    ) -> WaveformRasterPixelWindow {
        guard viewportWidth.isFinite, viewportWidth > 0,
              contentWidth.isFinite, contentWidth > 0,
              contentOffsetX.isFinite,
              window.startX.isFinite,
              window.width.isFinite,
              window.width > 0 else {
            return window
        }
        let safeWidth = rasterSafeWidth(
            viewportWidth: viewportWidth,
            displayScale: displayScale,
            maximumRasterPixelWidth: maximumRasterPixelWidth
        )
        guard window.width > safeWidth else { return window }

        let visibleLeft = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let visiblePageIndex = (visibleLeft / viewportWidth).rounded(.down)
        // Center the visible page inside the safe window, on the viewport grid.
        let leadingPageCount = (
            ((safeWidth / viewportWidth).rounded(.down) - 1) / 2
        ).rounded(.down)
        let rawStartX = (visiblePageIndex - leadingPageCount) * viewportWidth
        let lowerBound = max(0, window.startX)
        let upperBound = max(
            lowerBound,
            min(
                window.startX + window.width - safeWidth,
                contentWidth - safeWidth
            )
        )
        return WaveformRasterPixelWindow(
            startX: min(max(rawStartX, lowerBound), upperBound),
            width: safeWidth
        )
    }
}
