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

    nonisolated static var isEnabled: Bool {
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
    }

    /// Computes the page-aligned retained window, or `nil` when the inputs
    /// are degenerate and the caller should fall back to legacy rendering.
    nonisolated static func window(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        duration: TimeInterval
    ) -> WaveformRetainedRenderWindow? {
        guard viewportWidth.isFinite, viewportWidth > 0,
              contentWidth.isFinite, contentWidth > 0,
              contentOffsetX.isFinite,
              duration.isFinite, duration > 0 else {
            return nil
        }

        // Low zoom: the whole strip fits inside one window; render it all
        // once and never re-render on scroll.
        if contentWidth <= viewportWidth * pagesPerWindow {
            return WaveformRetainedRenderWindow(
                startX: 0,
                width: contentWidth,
                timeRange: 0...duration
            )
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

        let startTime = duration * Double(startX / contentWidth)
        let endTime = duration * Double((startX + width) / contentWidth)
        guard startTime.isFinite, endTime.isFinite, endTime > startTime else {
            return nil
        }
        return WaveformRetainedRenderWindow(
            startX: startX,
            width: width,
            timeRange: startTime...endTime
        )
    }
}
