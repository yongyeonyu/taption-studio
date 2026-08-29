import SwiftUI

/// Paint constants for the cut-boundary drag ghost and its origin marker.
enum PlayheadCutBoundaryArrowMetrics {
    /// Drag ghost ("그림자"): destination line/pin opacity and line width.
    /// Semi-transparent so it reads as a preview, wide enough to stay clearly
    /// visible over the waveform.
    static let ghostOpacity: CGFloat = 0.45
    /// The original boundary's from-marker while the ghost is showing.
    static let originMarkerOpacity: CGFloat = 0.2
    /// The original clip-boundary arrow below the waveform.
    static let originEchoOpacity: CGFloat = 0.4

}

/// Ghost echo of the ruler triangle pin (same 10×7 triangle + stem geometry
/// as `TimelineRulerCutBoundaryPin`), rendered in the ghost yellow at the
/// drag's frame-quantized destination while `editingPreview`. Paint-only —
/// the real pin at the original boundary stays rendered by the ruler layer.
struct PlayheadCutBoundaryGhostPin: View {
    var body: some View {
        VStack(spacing: 0) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: 10, y: 0))
                path.addLine(to: CGPoint(x: 5, y: 7))
                path.closeSubpath()
            }
            .fill(NLEClipStripVisualStyle.selectedClipBoxStroke)
            .frame(width: 10, height: 7)

            Rectangle()
                .fill(NLEClipStripVisualStyle.selectedClipBoxStroke)
                .frame(width: 2, height: 10)
        }
        .opacity(PlayheadCutBoundaryArrowMetrics.ghostOpacity)
    }
}
