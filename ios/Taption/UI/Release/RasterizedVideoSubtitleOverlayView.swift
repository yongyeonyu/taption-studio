import CoreGraphics
import OSLog
import SwiftUI

struct VideoPlayerSubtitleRasterizedFrame {
    let image: CGImage
    let plan: SubtitleOverlayLayoutPlan
}

nonisolated enum VideoPlayerSubtitleOverlayRasterizer {
    /// `makeOverlayImage` already returns an upright, non-mirrored bitmap.
    /// SwiftUI must display those pixels unchanged. Applying an EXIF mirror here
    /// flips only the player overlay while the source video remains upright.
    static let swiftUIImageOrientation: Image.Orientation = .up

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
        subsystem: "com.taption.studio",
        category: "VideoPlayerSubtitleOverlay"
    )

    let videoContentRect: CGRect
    let sourceVideoSize: CGSize
    let text: String
    let segment: SubtitleSegment?
    let settings: SubtitleStyleSettings
    let compact: Bool
    let isPremiumActive: Bool

    /// Owner C-2 (remaining): the video preview DOES own a static/dynamic
    /// split — this rasterized cue bitmap is its static surface. One process
    /// shows one player overlay, so the tracker is shared and costs no
    /// allocation per view init.
    private static let staticRebuildTracker =
        TimelineStaticSurfaceRebuildKeyTracker(role: "video_preview")

    /// 664 follow-up probe (instrumentation only, no render effect).
    ///
    /// The 155 rebuilds measured on device were attributed 1:1 to active-cue
    /// changes, so the identity is NOT over-invalidating in that lane. What is
    /// still unproven is the latent path: `String(reflecting: segment)` folds in
    /// members that cannot change a pixel (id, index, start/end, detail), so a
    /// boundary drag on the CURRENTLY ACTIVE subtitle would re-raster identical
    /// text once per input frame. This counter is exactly that case — a rebuild
    /// whose cue text did not move. A device session where it stays 0 proves the
    /// key needs no narrowing; a non-zero value is the evidence to narrow it.
    static let textUnchangedRerasterRole = "video_preview_text_unchanged"
    private static var lastRasterCueText: String?

    @State private var renderedImage: CGImage?
    @State private var renderedPlan: SubtitleOverlayLayoutPlan?

    /// Raster identity: cue text, segment, style and SOURCE pixel size.
    ///
    /// IMPORTANT!! `videoContentRect` is deliberately absent. Zoom, rotation,
    /// panel resize and every layout change only rescale the retained bitmap
    /// through `displayedFrame(videoContentRect:plan:)`, which is a placement
    /// update, never a rebuild.
    static func rasterRequestIdentity(
        text: String,
        segment: SubtitleSegment?,
        settings: SubtitleStyleSettings,
        sourceVideoSize: CGSize
    ) -> String {
        [
            text,
            String(reflecting: segment),
            String(reflecting: settings),
            "\(Int(sourceVideoSize.width.rounded()))x\(Int(sourceVideoSize.height.rounded()))"
        ].joined(separator: "|")
    }

    private var requestIdentity: String {
        Self.rasterRequestIdentity(
            text: text,
            segment: segment,
            settings: settings,
            sourceVideoSize: sourceVideoSize
        )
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
            // C-2 instrumentation only: this task IS the static rebuild.
            if Self.staticRebuildTracker.recordRebuildIfKeyChanged(requestIdentity) {
                let ledger = SegmentTimelineStaticSurfaceRebuildLedger.shared
                ledger.registerSurface(role: Self.textUnchangedRerasterRole)
                if Self.lastRasterCueText == text {
                    ledger.recordRebuild(role: Self.textUnchangedRerasterRole)
                }
                Self.lastRasterCueText = text
            }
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
