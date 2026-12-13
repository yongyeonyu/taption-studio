import CoreGraphics
import OSLog
import SwiftUI
import TaptionSubtitlePolicy

struct VideoPlayerSubtitleRasterizedFrame {
    let image: CGImage
    let plan: SubtitleOverlayLayoutPlan
    let avatarRegions: [SubtitleVideoExportAvatarRegion]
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
        sourceVideoSize: CGSize,
        minimumRasterSize: CGSize? = nil,
        displayedVideoWidth: CGFloat? = nil,
        fullscreenReferenceVideoWidth: CGFloat? = nil,
        projectFrame: Int = 0,
        fps: Double = 30,
        emphasis: [SubtitleEmphasisSpan] = []
    ) throws -> VideoPlayerSubtitleRasterizedFrame {
        let renderSize = resolvedRenderSize(
            sourceVideoSize: sourceVideoSize,
            minimumRasterSize: minimumRasterSize
        )
        let sourceWidth = renderSize.width.isFinite && renderSize.width > 0
            ? Int(renderSize.width.rounded())
            : 1280
        let sourceHeight = renderSize.height.isFinite && renderSize.height > 0
            ? Int(renderSize.height.rounded())
            : 720
        let presentationReferenceWidth = fullscreenReferenceVideoWidth.flatMap {
            $0.isFinite && $0 > 0 ? $0 : nil
        } ?? displayedVideoWidth.flatMap {
            $0.isFinite && $0 > 0 ? $0 : nil
        }
        let plan = SubtitleOverlayLayoutPlan.make(
            settings: settings,
            renderWidth: sourceWidth,
            sourceVideoWidth: sourceWidth,
            sourceVideoHeight: sourceHeight,
            presentationReferenceWidth: presentationReferenceWidth
        )
        let cue: SubtitleVideoExportRenderedCue
        if let segment {
            cue = SubtitleVideoExportRenderer.renderedCue(
                for: segment.updatingText(text),
                settings: settings,
                projectFrame: projectFrame,
                fps: fps,
                emphasis: emphasis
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
        let overlayFrame = try SubtitleVideoExportRenderer.makeOverlayFrame(
            cue: cue,
            width: plan.renderWidth,
            height: plan.renderHeight,
            settings: settings,
            referenceHeight: CGFloat(plan.referenceVideoHeight),
            presentationReferenceWidth: presentationReferenceWidth
        )
        return VideoPlayerSubtitleRasterizedFrame(
            image: overlayFrame.image,
            plan: plan,
            avatarRegions: overlayFrame.avatarRegions
        )
    }

    /// Keeps the authored source/project canvas as the only layout reference
    /// while allowing a uniformly scaled higher-resolution raster for Retina
    /// presentation. The aspect ratio never follows the preview viewport, so
    /// changing the project crop cannot rewrap or reposition subtitle content.
    nonisolated static func resolvedRenderSize(
        sourceVideoSize: CGSize,
        minimumRasterSize: CGSize?
    ) -> CGSize {
        let sourceWidth = sourceVideoSize.width.isFinite && sourceVideoSize.width > 0
            ? sourceVideoSize.width
            : 1280
        let sourceHeight = sourceVideoSize.height.isFinite && sourceVideoSize.height > 0
            ? sourceVideoSize.height
            : 720
        guard let minimumRasterSize,
              minimumRasterSize.width.isFinite,
              minimumRasterSize.height.isFinite,
              minimumRasterSize.width > 0,
              minimumRasterSize.height > 0 else {
            return CGSize(width: sourceWidth, height: sourceHeight)
        }
        let scale = max(
            1,
            max(
                minimumRasterSize.width / sourceWidth,
                minimumRasterSize.height / sourceHeight
            )
        )
        return CGSize(
            width: ceil(sourceWidth * scale),
            height: ceil(sourceHeight * scale)
        )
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
    var fullscreenReferenceVideoWidth: CGFloat? = nil

    var body: some View {
        let horizontalInset = SubtitleOverlayPresentationMetrics.outerHorizontalInset(
            containerWidth: videoContentRect.width,
            containerHeight: videoContentRect.height,
            referenceWidth: fullscreenReferenceVideoWidth ?? videoContentRect.width
        )
        let bottomInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: videoContentRect.width,
            containerHeight: videoContentRect.height,
            referenceWidth: fullscreenReferenceVideoWidth ?? videoContentRect.width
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
                presentationContainerHeight: videoContentRect.height,
                presentationReferenceWidth: fullscreenReferenceVideoWidth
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
    var fullscreenReferenceVideoWidth: CGFloat? = nil
    let text: String
    let segment: SubtitleSegment?
    let settings: SubtitleStyleSettings
    let compact: Bool
    let isPremiumActive: Bool
    let projectFrame: Int
    let fps: Double
    /// EMPHDS1213: the active caption's emphasis, drawn into the raster.
    var emphasis: [SubtitleEmphasisSpan] = []
    var allowsAvatarEditing = false
    var onAvatarInteractionBegan: () -> Void = {}
    var onAvatarEdit: (
        _ segmentID: UUID,
        _ choice: SpeakerAvatarEditChoice,
        _ scope: SpeakerAvatarEditScope,
        _ lineIndex: Int
    ) -> Void = { _, _, _, _ in }

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.displayScale) private var displayScale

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
    @State private var renderedAvatarRegions: [SubtitleVideoExportAvatarRegion] = []
    @State private var renderedContentIdentity: String?
    @State private var avatarPickerLineIndex: Int?

    /// Raster identity: cue text, segment, style, SOURCE pixel size and the
    /// displayed width used to resolve authored subtitle points to source
    /// pixels. A width change must rerasterize so the same authored size stays
    /// the same on-screen size; height-only placement changes still reuse it.
    static func rasterRequestIdentity(
        text: String,
        segment: SubtitleSegment?,
        settings: SubtitleStyleSettings,
        sourceVideoSize: CGSize,
        minimumRasterSize: CGSize? = nil,
        displayedVideoWidth: CGFloat? = nil,
        fullscreenReferenceVideoWidth: CGFloat? = nil,
        projectFrame: Int = 0,
        fps: Double = 30,
        emphasis: [SubtitleEmphasisSpan] = []
    ) -> String {
        let cueSignature = segment.map {
            SubtitleVideoExportRenderer.renderedCue(
                for: $0.updatingText(text),
                settings: settings,
                projectFrame: projectFrame,
                fps: fps,
                emphasis: emphasis
            ).renderSignature
        } ?? text
        let renderSize = VideoPlayerSubtitleOverlayRasterizer.resolvedRenderSize(
            sourceVideoSize: sourceVideoSize,
            minimumRasterSize: minimumRasterSize
        )
        return [
            text,
            cueSignature,
            reflectedIdentity(of: settings),
            "\(Int(renderSize.width.rounded()))x\(Int(renderSize.height.rounded()))",
            displayedVideoWidth.map { String(format: "%.3f", $0) } ?? "default",
            fullscreenReferenceVideoWidth.map { String(format: "%.3f", $0) } ?? "fullscreen-default"
        ].joined(separator: "|")
    }

    private var requestIdentity: String {
        Self.rasterRequestIdentity(
            text: text,
            segment: segment,
            settings: settings,
            sourceVideoSize: sourceVideoSize,
            minimumRasterSize: minimumRasterSize,
            displayedVideoWidth: videoContentRect.width,
            fullscreenReferenceVideoWidth: fullscreenReferenceVideoWidth,
            projectFrame: projectFrame,
            fps: fps,
            emphasis: emphasis
        )
    }

    /// PLB928R249: the overlay body re-evaluates on every playback frame (the
    /// project frame drives avatar motion), and reflecting the whole style and
    /// cue into a string each time cost milliseconds per frame. Both values
    /// change only on an edit or a cue change, so the last reflection is
    /// reused while the value is equal; the identity strings are unchanged.
    private static var reflectedSettingsCache: (value: SubtitleStyleSettings, text: String)?
    private static var reflectedSegmentCache: (value: SubtitleSegment?, text: String)?

    static func reflectedIdentity(of settings: SubtitleStyleSettings) -> String {
        if let cache = reflectedSettingsCache, cache.value == settings { return cache.text }
        let text = String(reflecting: settings)
        reflectedSettingsCache = (settings, text)
        return text
    }

    static func reflectedIdentity(of segment: SubtitleSegment?) -> String {
        if let cache = reflectedSegmentCache, cache.value == segment { return cache.text }
        let text = String(reflecting: segment)
        reflectedSegmentCache = (segment, text)
        return text
    }

    static func rasterContentIdentity(
        text: String,
        segment: SubtitleSegment?,
        settings: SubtitleStyleSettings,
        sourceVideoSize: CGSize,
        displayedVideoWidth: CGFloat,
        fullscreenReferenceVideoWidth: CGFloat?
    ) -> String {
        [
            text,
            reflectedIdentity(of: segment),
            reflectedIdentity(of: settings),
            "\(Int(sourceVideoSize.width.rounded()))x\(Int(sourceVideoSize.height.rounded()))",
            String(format: "%.3f", displayedVideoWidth),
            fullscreenReferenceVideoWidth.map {
                String(format: "%.3f", $0)
            } ?? "fullscreen-default"
        ].joined(separator: "|")
    }

    private var currentContentIdentity: String {
        Self.rasterContentIdentity(
            text: text,
            segment: segment,
            settings: settings,
            sourceVideoSize: sourceVideoSize,
            displayedVideoWidth: videoContentRect.width,
            fullscreenReferenceVideoWidth: fullscreenReferenceVideoWidth
        )
    }

    private var minimumRasterSize: CGSize {
        CGSize(
            width: max(0, videoContentRect.width * displayScale),
            height: max(0, videoContentRect.height * displayScale)
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let renderedImage,
               let renderedPlan,
               renderedContentIdentity == currentContentIdentity,
               videoContentRect.width > 0 {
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
                if allowsAvatarEditing, let segment {
                    ForEach(renderedAvatarRegions, id: \.lineIndex) { region in
                        let displayedRegion = Self.displayedAvatarRegion(
                            region.rect,
                            displayedFrame: displayedFrame,
                            plan: renderedPlan
                        )
                        Button {
                            onAvatarInteractionBegan()
                            avatarPickerLineIndex = region.lineIndex
                        } label: {
                            Color.clear
                                .frame(
                                    width: max(44, displayedRegion.width),
                                    height: max(44, displayedRegion.height)
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .position(x: displayedRegion.midX, y: displayedRegion.midY)
                        .accessibilityLabel(
                            appUILocalization.text(
                                AppUIStrings.speakerAvatarEditAccessibilityLabel
                            )
                        )
                        .taptionPopupMenu(
                            title: appUILocalization.text(AppUIStrings.speakerAvatarPerformanceTitle),
                            systemImage: "person.crop.circle",
                            isPresented: avatarPickerBinding(for: region.lineIndex),
                            identifier: "speaker_avatar.performance_menu",
                            cardWidth: 472
                        ) {
                            SpeakerAvatarQuickPickerView(
                                segment: segment,
                                lineIndex: region.lineIndex,
                                settings: settings
                            ) { choice, scope in
                                onAvatarEdit(
                                    segment.id,
                                    choice,
                                    scope,
                                    region.lineIndex
                                )
                                avatarPickerLineIndex = nil
                            }
                        }
                    }
                }
            } else {
                VideoPlayerStyledSubtitleFallbackView(
                    videoContentRect: videoContentRect,
                    text: text,
                    segment: segment,
                    settings: settings,
                    compact: compact,
                    isPremiumActive: isPremiumActive,
                    fullscreenReferenceVideoWidth: fullscreenReferenceVideoWidth
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .task(id: requestIdentity) {
            guard !text.isEmpty else {
                renderedImage = nil
                renderedPlan = nil
                renderedAvatarRegions = []
                renderedContentIdentity = nil
                return
            }

            // A 6 Hz avatar frame change retains the last fully rendered cue
            // until its replacement is ready. Only an actual cue/style/source
            // or reference-geometry change drops to the styled fallback.
            if renderedContentIdentity != currentContentIdentity {
                renderedImage = nil
                renderedPlan = nil
                renderedAvatarRegions = []
            }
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
                    sourceVideoSize: sourceVideoSize,
                    minimumRasterSize: minimumRasterSize,
                    displayedVideoWidth: videoContentRect.width,
                    fullscreenReferenceVideoWidth: fullscreenReferenceVideoWidth,
                    projectFrame: projectFrame,
                    fps: fps,
                    emphasis: emphasis
                )
            }
            guard !Task.isCancelled else {
                return
            }
            switch result {
            case .success(let frame):
                renderedPlan = frame.plan
                renderedImage = frame.image
                renderedAvatarRegions = frame.avatarRegions
                renderedContentIdentity = currentContentIdentity
            case .failure(let error):
                Self.logger.error(
                    "Player subtitle raster failed; retaining styled fallback: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    private func avatarPickerBinding(for lineIndex: Int) -> Binding<Bool> {
        Binding(
            get: { avatarPickerLineIndex == lineIndex },
            set: { isPresented in
                if !isPresented, avatarPickerLineIndex == lineIndex {
                    avatarPickerLineIndex = nil
                }
            }
        )
    }

    private static func displayedAvatarRegion(
        _ sourceRect: CGRect,
        displayedFrame: CGRect,
        plan: SubtitleOverlayLayoutPlan
    ) -> CGRect {
        guard plan.renderWidth > 0, plan.renderHeight > 0 else { return .zero }
        let scaleX = displayedFrame.width / CGFloat(plan.renderWidth)
        let scaleY = displayedFrame.height / CGFloat(plan.renderHeight)
        return CGRect(
            x: displayedFrame.minX + sourceRect.minX * scaleX,
            y: displayedFrame.minY + sourceRect.minY * scaleY,
            width: sourceRect.width * scaleX,
            height: sourceRect.height * scaleY
        )
    }
}
