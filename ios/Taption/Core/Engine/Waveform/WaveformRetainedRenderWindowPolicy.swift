import CoreGraphics
import Foundation

/// Slice-2 retained waveform render window.
///
/// The detailed waveform used to render exactly the visible viewport range
/// and counter-offset itself against the scrolling content, so every scroll
/// tick changed its inputs and forced a full canvas redraw. Instead we render
/// a page-aligned window (one viewport page of margin on each side) placed in
/// content space: the parent's content offset carries it across the screen,
/// and the waveform re-renders only when the window slides to a new page or
/// zoom/content geometry changes.
///
/// `AISS_WAVEFORM_RETAINED_WINDOW=0` restores the legacy viewport-pinned
/// per-tick rendering without a rebuild.
nonisolated struct WaveformRetainedRenderWindow: Equatable, Sendable {
    /// Content-space x origin of the rendered window.
    let startX: CGFloat
    /// Rendered window width in content points.
    let width: CGFloat
    /// Time range covered by the rendered window.
    let timeRange: ClosedRange<TimeInterval>
}

/// Content-space geometry shared by the ruler, waveform and clip-border GPU
/// surfaces. Keeping one resolution for all three lanes prevents a navigation
/// frame from showing a new waveform page with a stale or missing clip border.
nonisolated struct WaveformRetainedPixelWindow: Equatable, Sendable {
    let startX: CGFloat
    let width: CGFloat
}

/// Holds a centered resident GPU page across ordinary playback and drag frames.
/// A full one-viewport navigation remains inside the resident page, so the
/// first traversal does not allocate a replacement Canvas surface midway
/// through the gesture.
///
/// The page is `AdaptiveRetainedPageCapacityPolicy`-sized. A capacity change is
/// part of the retained geometry, so a budget that contracts under memory or
/// thermal pressure replaces the oversized page on the very next resolve
/// instead of being kept alive by the reuse gate.
nonisolated final class WaveformRetainedRenderWindowCache {
    private var retainedWindow: WaveformRetainedPixelWindow?
    private var retainedViewportWidth: CGFloat = 0
    private var retainedContentWidth: CGFloat = 0
    private var retainedResidentViewportCount: CGFloat = 0

    func resolve(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        isEnabled: Bool,
        residentViewportCount: CGFloat =
            AdaptiveRetainedPageCapacityPolicy.currentResidentViewportCount(),
        direction: SubtitleSegmentMaterializationDirection? = nil,
        recentCenterFrameDelta: Int = 0
    ) -> WaveformRetainedPixelWindow? {
        let residentPageCount = AdaptiveRetainedPageCapacityPolicy.clamped(
            residentViewportCount
        )
        guard isEnabled,
              let candidate = WaveformRetainedRenderWindowPolicy.centeredResidentPixelWindow(
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                residentViewportCount: residentPageCount,
                direction: direction,
                recentCenterFrameDelta: recentCenterFrameDelta
              ) else {
            reset()
            return nil
        }

        let geometryMatches = retainedViewportWidth == viewportWidth
            && retainedContentWidth == contentWidth
            && retainedResidentViewportCount == residentPageCount
        if geometryMatches,
           let retainedWindow,
           WaveformRetainedRenderWindowPolicy.canReuseResidentPixelWindow(
               retainedWindow,
               contentOffsetX: contentOffsetX,
               viewportWidth: viewportWidth,
               contentWidth: contentWidth
           ) {
            return retainedWindow
        }

        retainedWindow = candidate
        retainedViewportWidth = viewportWidth
        retainedContentWidth = contentWidth
        retainedResidentViewportCount = residentPageCount
        return candidate
    }

    private func reset() {
        retainedWindow = nil
        retainedViewportWidth = 0
        retainedContentWidth = 0
        retainedResidentViewportCount = 0
    }
}

nonisolated enum WaveformRetainedRenderWindowPolicy {
    nonisolated static let defaultIsEnabled = true
    /// One page of margin on each side of the visible page.
    nonisolated static let pagesPerWindow: CGFloat = 3
    /// Resident page used by the live ruler/waveform/clip-border surfaces.
    /// The visible viewport plus 1.5 viewports on each side stays below the
    /// supported iPad static-surface ceiling while covering a full drag sweep.
    /// Capacity above this baseline is owned by
    /// `AdaptiveRetainedPageCapacityPolicy`; the pad then scales with it so the
    /// page stays centered instead of becoming forward-biased.
    nonisolated static let residentPaddingViewportCount: CGFloat = 1.5
    nonisolated static let residentPagesPerWindow: CGFloat =
        AdaptiveRetainedPageCapacityPolicy.minimumResidentViewportCount
    /// Rebuild only after the visible viewport consumes 1.25 of the initial
    /// 1.5-page pad, leaving a quarter-viewport safety strip.
    nonisolated static let refreshSafetyViewportCount: CGFloat = 0.25

    /// Widest surface, in PIXELS, that Core Animation will still rasterize for
    /// the one lane on this page it draws itself: the SwiftUI ruler
    /// (`Canvas` + `drawingGroup`). The waveform and clip lanes are Metal
    /// scenes that tile internally and are not bound by this.
    ///
    /// Owner P0 (build 36, "눈금자가 사라짐"): an oversized raster surface does
    /// not degrade, it produces NOTHING. Measured on the iPad Pro 13 (M4)
    /// simulator at `displayScale 2` with `ruler-fix-r2`: a 3 096 pt page
    /// (6 192 px) still draws every tick and label, while a 4 644 pt page
    /// (9 288 px) draws an empty strip — the ruler `Canvas` reported the full
    /// tick/label counts for both. `8 192` is the same ceiling the subtitle
    /// raster plan (`TimelineSegmentSurfaceRasterPlan.maxRasterWidth`) and
    /// `TimelineLiveSurfacePresentationPolicy.maximumTextureWidth` already
    /// name, and it sits inside the measured interval.
    nonisolated static let maximumRasterPixelWidth: CGFloat = 8_192

    /// Slice-0a launch-resolved freeze: consumed in render bodies / scroll
    /// paths, so parsed from the environment exactly once (static let
    /// once-init) instead of per evaluation.
    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_WAVEFORM_RETAINED_WINDOW") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "0", "false", "no", "off":
            return false
        case "1", "true", "yes", "on":
            return true
        default:
            return defaultIsEnabled
        }
    }()

    /// Computes the page-aligned retained window, or `nil` when the inputs
    /// are degenerate and the caller should fall back to legacy rendering.
    nonisolated static func window(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        duration: TimeInterval
    ) -> WaveformRetainedRenderWindow? {
        guard duration.isFinite, duration > 0,
              let pixels = pixelWindow(
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
              ) else {
            return nil
        }

        let startTime = duration * Double(pixels.startX / contentWidth)
        let endTime = duration * Double((pixels.startX + pixels.width) / contentWidth)
        guard startTime.isFinite, endTime.isFinite, endTime > startTime else {
            return nil
        }
        return WaveformRetainedRenderWindow(
            startX: pixels.startX,
            width: pixels.width,
            timeRange: startTime...endTime
        )
    }

    /// Converts a cache-owned pixel window into the waveform time domain.
    nonisolated static func window(
        pixelWindow: WaveformRetainedPixelWindow,
        contentWidth: CGFloat,
        duration: TimeInterval
    ) -> WaveformRetainedRenderWindow? {
        guard duration.isFinite, duration > 0,
              contentWidth.isFinite, contentWidth > 0,
              pixelWindow.startX.isFinite,
              pixelWindow.width.isFinite,
              pixelWindow.width > 0 else {
            return nil
        }
        let startTime = duration * Double(pixelWindow.startX / contentWidth)
        let endTime = duration * Double(
            (pixelWindow.startX + pixelWindow.width) / contentWidth
        )
        guard startTime.isFinite, endTime.isFinite, endTime > startTime else {
            return nil
        }
        return WaveformRetainedRenderWindow(
            startX: pixelWindow.startX,
            width: pixelWindow.width,
            timeRange: startTime...endTime
        )
    }

    /// Same page-aligned window in the frame domain, for consumers (e.g. the
    /// timeline ruler) whose render data is keyed by frame rather than time.
    nonisolated static func frameWindow(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> (startX: CGFloat, width: CGFloat, frameRange: ClosedRange<Int>)? {
        let resolvedTotalFrames = max(1, totalFrames)
        guard let pixels = pixelWindow(
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        ) else {
            return nil
        }

        let startFrame = Int((Double(resolvedTotalFrames) * Double(pixels.startX / contentWidth)).rounded(.down))
        let endFrame = Int((Double(resolvedTotalFrames) * Double((pixels.startX + pixels.width) / contentWidth)).rounded(.up))
        let clampedStart = min(max(0, startFrame), resolvedTotalFrames)
        let clampedEnd = max(clampedStart + 1, min(resolvedTotalFrames, endFrame))
        return (pixels.startX, pixels.width, clampedStart...clampedEnd)
    }

    /// Converts the same cache-owned pixel window into the ruler/clip frame
    /// domain so every retained lane swaps pages atomically.
    nonisolated static func frameWindow(
        pixelWindow: WaveformRetainedPixelWindow,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> (startX: CGFloat, width: CGFloat, frameRange: ClosedRange<Int>)? {
        guard contentWidth.isFinite, contentWidth > 0,
              pixelWindow.startX.isFinite,
              pixelWindow.width.isFinite,
              pixelWindow.width > 0 else {
            return nil
        }
        let resolvedTotalFrames = max(1, totalFrames)
        let startFrame = Int(
            (Double(resolvedTotalFrames) * Double(pixelWindow.startX / contentWidth))
                .rounded(.down)
        )
        let endFrame = Int(
            (
                Double(resolvedTotalFrames)
                    * Double((pixelWindow.startX + pixelWindow.width) / contentWidth)
            ).rounded(.up)
        )
        let clampedStart = min(max(0, startFrame), resolvedTotalFrames)
        let clampedEnd = max(clampedStart + 1, min(resolvedTotalFrames, endFrame))
        return (
            pixelWindow.startX,
            pixelWindow.width,
            clampedStart...clampedEnd
        )
    }

    /// Fresh live-page candidate centered on the exact visible viewport. The
    /// cache, not page quantization, is what keeps this stable during motion.
    ///
    /// `direction`/`recentCenterFrameDelta` bias the pad toward the movement
    /// direction while keeping at least one trailing viewport of safety. Both
    /// are optional: with neither supplied the pad stays symmetric, which at
    /// the four-viewport baseline is the exact shipping geometry.
    nonisolated static func centeredResidentPixelWindow(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        residentViewportCount: CGFloat =
            AdaptiveRetainedPageCapacityPolicy.currentResidentViewportCount(),
        direction: SubtitleSegmentMaterializationDirection? = nil,
        recentCenterFrameDelta: Int = 0
    ) -> WaveformRetainedPixelWindow? {
        guard viewportWidth.isFinite, viewportWidth > 0,
              contentWidth.isFinite, contentWidth > 0,
              contentOffsetX.isFinite else {
            return nil
        }
        let residentPageCount = AdaptiveRetainedPageCapacityPolicy.clamped(
            residentViewportCount
        )
        if contentWidth <= viewportWidth * residentPageCount {
            return WaveformRetainedPixelWindow(startX: 0, width: contentWidth)
        }

        let visibleLeft = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let residentWidth = min(
            contentWidth,
            viewportWidth * residentPageCount
        )
        let trailingPad = WaveformRetainedPageRefillDirectionPolicy
            .refillWindow(
                direction: direction,
                residentViewportCount: residentPageCount,
                recentCenterFrameDelta: recentCenterFrameDelta
            )
            .trailingViewportCount
        let maximumStartX = max(0, contentWidth - residentWidth)
        let startX = min(
            max(0, visibleLeft - viewportWidth * trailingPad),
            maximumStartX
        )
        return WaveformRetainedPixelWindow(
            startX: startX,
            width: residentWidth
        )
    }

    /// Whether a surface of `width` points can be rasterized at all.
    ///
    /// This is what `ui_surface_visibility_check(content_ready:)` was missing:
    /// a page can hold every tick the policy produced and still present zero
    /// pixels because the surface itself was never allocated.
    nonisolated static func isRasterSafe(
        width: CGFloat,
        displayScale: CGFloat,
        maximumRasterPixelWidth: CGFloat = maximumRasterPixelWidth
    ) -> Bool {
        guard width.isFinite, width > 0, displayScale.isFinite else {
            return false
        }
        return width * max(displayScale, 1) <= maximumRasterPixelWidth
    }

    /// Largest whole number of viewports whose page still rasterizes, in points.
    ///
    /// Whole viewports on purpose: the page start is quantized to the same
    /// viewport grid, which is what keeps a scroll inside one page from
    /// re-rasterizing the ruler on every tick.
    nonisolated static func rasterSafeWidth(
        viewportWidth: CGFloat,
        displayScale: CGFloat,
        maximumRasterPixelWidth: CGFloat = maximumRasterPixelWidth
    ) -> CGFloat {
        let safePoints = max(1, maximumRasterPixelWidth / max(displayScale, 1))
        guard viewportWidth.isFinite, viewportWidth > 0 else { return safePoints }
        // A page narrower than the visible strip could not cover it, so one
        // viewport is the floor even where it exceeds the ceiling.
        let viewportCount = max(1, (safePoints / viewportWidth).rounded(.down))
        return viewportCount * viewportWidth
    }

    /// The rasterizable sub-window of a resident page.
    ///
    /// Returns the page unchanged whenever it already fits, so every geometry
    /// at or below the raster ceiling — including the four-viewport baseline on
    /// a normal-width viewport — is byte-identical to the shipping window.
    /// Above it, the ruler keeps its own narrower page that is still
    /// page-aligned, still inside the shared resident page, and still contains
    /// the whole visible viewport, so no navigation frame can expose an
    /// unrendered strip.
    nonisolated static func rasterSafePixelWindow(
        _ window: WaveformRetainedPixelWindow,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        displayScale: CGFloat,
        maximumRasterPixelWidth: CGFloat = maximumRasterPixelWidth
    ) -> WaveformRetainedPixelWindow {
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
        return WaveformRetainedPixelWindow(
            startX: min(max(rawStartX, lowerBound), upperBound),
            width: safeWidth
        )
    }

    nonisolated static func canReuseResidentPixelWindow(
        _ retainedWindow: WaveformRetainedPixelWindow,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> Bool {
        guard retainedWindow.startX.isFinite,
              retainedWindow.width.isFinite,
              contentOffsetX.isFinite,
              viewportWidth.isFinite,
              contentWidth.isFinite,
              retainedWindow.width > 0,
              viewportWidth > 0,
              contentWidth > 0 else {
            return false
        }
        if retainedWindow.width >= contentWidth {
            return true
        }

        let maximumStartX = max(0, contentWidth - retainedWindow.width)
        let startX = min(max(0, retainedWindow.startX), maximumStartX)
        let endX = min(contentWidth, startX + retainedWindow.width)
        let visibleStartX = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let visibleEndX = min(contentWidth, visibleStartX + viewportWidth)
        let safetyWidth = viewportWidth * refreshSafetyViewportCount
        let leadingSafety = startX > 0 ? safetyWidth : 0
        let trailingSafety = endX < contentWidth ? safetyWidth : 0
        return visibleStartX >= startX + leadingSafety
            && visibleEndX <= endX - trailingSafety
    }

    /// Shared page-aligned pixel window in content space, or `nil` when the
    /// viewport/content geometry is degenerate.
    private nonisolated static func pixelWindow(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> (startX: CGFloat, width: CGFloat)? {
        guard viewportWidth.isFinite, viewportWidth > 0,
              contentWidth.isFinite, contentWidth > 0,
              contentOffsetX.isFinite else {
            return nil
        }

        // Low zoom: the whole strip fits inside one window; render it all
        // once and never re-render on scroll.
        if contentWidth <= viewportWidth * pagesPerWindow {
            return (0, contentWidth)
        }

        let visibleLeft = min(max(0, -contentOffsetX), contentWidth)
        let pageIndex = (visibleLeft / viewportWidth).rounded(.down)
        let rawStartX = (pageIndex - 1) * viewportWidth
        let startX = min(
            max(0, rawStartX),
            max(0, contentWidth - viewportWidth * pagesPerWindow)
        )
        let width = min(contentWidth - startX, viewportWidth * pagesPerWindow)
        guard width > 0 else { return nil }
        return (startX, width)
    }
}
