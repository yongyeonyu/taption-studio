import CoreGraphics
import SwiftUI

/// Displays the exact Core Graphics raster used by subtitle-video export.
///
/// The image is generated at source-video pixel width and aspect-scaled into the
/// committed player content rect. Rendering runs only when cue/style/source
/// identity changes, not on every display frame.
struct RasterizedVideoSubtitleOverlayView: View {
    let videoContentRect: CGRect
    let sourceVideoSize: CGSize
    let text: String
    let segment: SubtitleSegment?
    let settings: SubtitleStyleSettings

    @State private var renderedImage: CGImage?
    @State private var renderedPlan: SubtitleOverlayLayoutPlan?

    private var requestIdentity: String {
        [
            text,
            String(reflecting: segment),
            String(reflecting: settings),
            "\(Int(sourceVideoSize.width.rounded()))x\(Int(sourceVideoSize.height.rounded()))"
        ].joined(separator: "|")
    }

    var body: some View {
        Group {
            if let renderedImage, let renderedPlan, videoContentRect.width > 0 {
                let displayedHeight =
                    videoContentRect.width
                    * CGFloat(renderedPlan.renderHeight)
                    / CGFloat(renderedPlan.renderWidth)
                Image(decorative: renderedImage, scale: 1, orientation: .up)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: videoContentRect.width, height: displayedHeight)
                    .position(
                        x: videoContentRect.midX,
                        y: videoContentRect.maxY - displayedHeight / 2
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .task(id: requestIdentity) {
            guard !text.isEmpty else {
                renderedImage = nil
                renderedPlan = nil
                return
            }

            let sourceWidth = sourceVideoSize.width.isFinite && sourceVideoSize.width > 0
                ? Int(sourceVideoSize.width.rounded())
                : 1280
            let sourceHeight = sourceVideoSize.height.isFinite && sourceVideoSize.height > 0
                ? Int(sourceVideoSize.height.rounded())
                : 720
            let plan = SubtitleOverlayLayoutPlan.make(
                settings: settings,
                renderWidth: sourceWidth,
                sourceVideoWidth: sourceWidth,
                sourceVideoHeight: sourceHeight
            )
            let cue: SubtitleVideoExportRenderedCue
            if let segment {
                cue = SubtitleVideoExportRenderer.renderedCue(
                    for: segment.updatingText(text),
                    settings: settings
                )
            } else {
                cue = SubtitleVideoExportRenderedCue(
                    text: text,
                    avatarToken: nil,
                    avatarCropMode: nil,
                    avatarShowsBorder: false,
                    speakerColorHex: nil
                )
            }
            let image = try? SubtitleVideoExportRenderer.makeOverlayImage(
                cue: cue,
                width: plan.renderWidth,
                height: plan.renderHeight,
                settings: settings,
                referenceHeight: CGFloat(plan.referenceVideoHeight)
            )
            guard !Task.isCancelled else {
                return
            }
            renderedPlan = plan
            renderedImage = image
        }
    }
}
