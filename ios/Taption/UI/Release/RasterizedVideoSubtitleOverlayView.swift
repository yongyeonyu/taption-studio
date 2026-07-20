import CoreGraphics
import OSLog
import SwiftUI

struct VideoPlayerSubtitleRasterizedFrame {
    let image: CGImage
    let plan: SubtitleOverlayLayoutPlan
}

nonisolated enum VideoPlayerSubtitleOverlayRasterizer {
    /// The canonical export bitmap is produced through a top-left Core Graphics
    /// text transform and is consumed by the writer's bottom-left image path.
    /// SwiftUI displays that same raw `CGImage` with the opposite vertical
    /// storage interpretation, so the player needs one vertical-axis
    /// compensation while preserving left-to-right text order. Keep this at
    /// the display boundary; changing the shared raster would invert the
    /// exported subtitle video instead.
    static let swiftUIImageOrientation: Image.Orientation = .downMirrored

    nonisolated static func render(
        text: String,
        segment: SubtitleSegment?,
        settings: SubtitleStyleSettings,
        sourceVideoSize: CGSize
    ) throws -> VideoPlayerSubtitleRasterizedFrame {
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
        let image = try SubtitleVideoExportRenderer.makeOverlayImage(
            cue: cue,
            width: plan.renderWidth,
            height: plan.renderHeight,
            settings: settings,
            referenceHeight: CGFloat(plan.referenceVideoHeight)
        )
        return VideoPlayerSubtitleRasterizedFrame(image: image, plan: plan)
    }

    nonisolated static func displayedFrame(
        videoContentRect: CGRect,
        plan: SubtitleOverlayLayoutPlan
    ) -> CGRect {
        guard videoContentRect.width > 0, plan.renderWidth > 0 else {
            return .zero
        }
        let displayedHeight =
            videoContentRect.width
            * CGFloat(plan.renderHeight)
            / CGFloat(plan.renderWidth)
        return CGRect(
            x: videoContentRect.minX,
            y: videoContentRect.maxY - displayedHeight,
            width: videoContentRect.width,
            height: displayedHeight
        )
    }
}

struct VideoPlayerStyledSubtitleFallbackView: View {
    let videoContentRect: CGRect
    let text: String
    let segment: SubtitleSegment?
    let settings: SubtitleStyleSettings
    let compact: Bool
    let isPremiumActive: Bool

    var body: some View {
        let horizontalInset = SubtitleOverlayPresentationMetrics.outerHorizontalInset(
            containerWidth: videoContentRect.width,
            containerHeight: videoContentRect.height
        )
        let bottomInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: videoContentRect.width,
            containerHeight: videoContentRect.height
        )
        VStack {
            Spacer()
            StyledSubtitleTextView(
                text: text,
                settings: settings,
                compact: compact,
                speaker: segment?.speaker,
                speakerLineAssignments: segment?.speakerLineAssignments,
                isPremiumActive: isPremiumActive,
                backgroundFitReferenceWidth: max(
                    0,
                    videoContentRect.width - (horizontalInset * 2)
                ),
                presentationContainerWidth: videoContentRect.width,
                presentationContainerHeight: videoContentRect.height
            )
            .padding(.horizontal, horizontalInset)
            .padding(.bottom, bottomInset)
        }
        .frame(width: videoContentRect.width, height: videoContentRect.height)
        .position(x: videoContentRect.midX, y: videoContentRect.midY)
        .allowsHitTesting(false)
    }
}

/// Displays the exact Core Graphics raster used by subtitle-video export.
///
/// The image is generated at source-video pixel width and aspect-scaled into the
/// committed player content rect. Rendering runs only when cue/style/source
/// identity changes, not on every display frame.
struct RasterizedVideoSubtitleOverlayView: View {
    private static let logger = Logger(
        subsystem: "com.taption.app",
        category: "VideoPlayerSubtitleOverlay"
    )

    let videoContentRect: CGRect
    let sourceVideoSize: CGSize
    let text: String
    let segment: SubtitleSegment?
    let settings: SubtitleStyleSettings
    let compact: Bool
    let isPremiumActive: Bool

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
        ZStack(alignment: .topLeading) {
            if let renderedImage, let renderedPlan, videoContentRect.width > 0 {
                let displayedFrame = VideoPlayerSubtitleOverlayRasterizer.displayedFrame(
                    videoContentRect: videoContentRect,
                    plan: renderedPlan
                )
                Image(
                    decorative: renderedImage,
                    scale: 1,
                    orientation: VideoPlayerSubtitleOverlayRasterizer.swiftUIImageOrientation
                )
                    .resizable()
                    .interpolation(.high)
                    .frame(width: displayedFrame.width, height: displayedFrame.height)
                    .position(
                        x: displayedFrame.midX,
                        y: displayedFrame.midY
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else {
                VideoPlayerStyledSubtitleFallbackView(
                    videoContentRect: videoContentRect,
                    text: text,
                    segment: segment,
                    settings: settings,
                    compact: compact,
                    isPremiumActive: isPremiumActive
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .task(id: requestIdentity) {
            guard !text.isEmpty else {
                renderedImage = nil
                renderedPlan = nil
                return
            }

            renderedImage = nil
            renderedPlan = nil
            let result = Result {
                try VideoPlayerSubtitleOverlayRasterizer.render(
                    text: text,
                    segment: segment,
                    settings: settings,
                    sourceVideoSize: sourceVideoSize
                )
            }
            guard !Task.isCancelled else {
                return
            }
            switch result {
            case .success(let frame):
                renderedPlan = frame.plan
                renderedImage = frame.image
            case .failure(let error):
                Self.logger.error(
                    "Player subtitle raster failed; retaining styled fallback: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }
}
