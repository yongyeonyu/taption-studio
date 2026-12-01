import SwiftUI
import TaptionSpeechPolicy

/// Red diagonal stripes over the waveform band for the cut candidates kept
/// after the cleanup popup closes (`FEAT-031`, PENCIL1128 3.3 notation).
/// Mounted in the waveform panel's foreground slot like the trim live
/// preview: it redraws against the current layout on every frame, never hit
/// tests, and shows nothing once the timeline changed.
struct SpeechCleanupTimelineStripesView: View {
    @ObservedObject var coordinator: SpeechCleanupCoordinator
    @Environment(\.editorInterfaceSettings) private var settings
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let timelineRevision: Int
    let waveformTopY: CGFloat
    let waveformHeight: CGFloat

    private static let stripeSpacing: CGFloat = 8
    private static let stripeWidth: CGFloat = 2.5

    var body: some View {
        let ranges = coordinator.timelineMarks?.visibleRanges(
            timelineRevision: timelineRevision,
            totalFrames: totalFrames
        ) ?? []
        if !ranges.isEmpty {
            let rects = Self.viewportRects(
                ranges: ranges,
                layout: layout,
                totalFrames: totalFrames,
                height: max(1, waveformHeight)
            )
            let tint = settings.palette.destructiveAccent
            Canvas { context, _ in
                for rect in rects {
                    let clip = Path(rect)
                    context.fill(clip, with: .color(tint.opacity(0.16)))
                    var stripes = Path()
                    var x = rect.minX - rect.height
                    while x < rect.maxX {
                        stripes.move(to: CGPoint(x: x, y: rect.maxY))
                        stripes.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                        x += Self.stripeSpacing
                    }
                    context.drawLayer { layer in
                        layer.clip(to: clip)
                        layer.stroke(stripes, with: .color(tint.opacity(0.55)), lineWidth: Self.stripeWidth)
                    }
                    context.stroke(clip, with: .color(tint.opacity(0.8)), lineWidth: 1)
                }
            }
            .frame(width: max(1, layout.viewportWidth), height: max(1, waveformHeight))
            .offset(y: waveformTopY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Viewport-space rectangles for the visible part of each range.
    static func viewportRects(
        ranges: [SpeechCleanupFrameRange],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        height: CGFloat
    ) -> [CGRect] {
        let transform = TimelineFrameXTransform(
            contentWidth: max(layout.contentWidth, layout.viewportWidth),
            totalFrames: max(1, totalFrames)
        )
        return ranges.compactMap { range in
            let rawStart = transform.contentX(forFrame: range.start) + layout.contentOffsetX
            let rawEnd = transform.contentX(forFrame: range.end) + layout.contentOffsetX
            let start = max(0, min(layout.viewportWidth, rawStart))
            let end = max(0, min(layout.viewportWidth, rawEnd))
            guard end > start else { return nil }
            return CGRect(x: start, y: 0, width: end - start, height: height)
        }
    }
}
