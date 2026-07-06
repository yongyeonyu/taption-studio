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

nonisolated enum WaveformRetainedRenderWindowPolicy {
    nonisolated static let defaultIsEnabled = true
    /// One page of margin on each side of the visible page.
    nonisolated static let pagesPerWindow: CGFloat = 3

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
