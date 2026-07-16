import SwiftUI

/// Owner A1: the FCP-style density strip drawn over the subtitle track when the
/// zoom drops below the block-materialization threshold. Each bar is a thin
/// shaded rect spanning a merged subtitle region (see `SubtitleDensityStripPolicy`),
/// giving a lightweight "where are the subtitles" cue when the individual boxes
/// are suppressed. Non-interactive; a single filled path keeps the draw cheap.
struct SubtitleFrameTrackDensityStripLayer: View {
    let bars: [CGRect]
    let fillColor: Color
    let layerWidth: CGFloat
    let layerHeight: CGFloat

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, _ in
            guard !bars.isEmpty else { return }
            var path = Path()
            for bar in bars {
                path.addRect(bar)
            }
            context.fill(path, with: .color(fillColor))
        }
        .frame(width: layerWidth, height: layerHeight)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
