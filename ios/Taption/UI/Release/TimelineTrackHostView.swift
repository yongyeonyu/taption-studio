import Combine
import SwiftUI
import UIKit

/// Narrow observable scalar for the retained viewport translation path.
///
/// This object is owned and observed only by `TimelineContentTranslationView`;
/// a render-clock tick therefore updates one transform modifier instead of
/// invalidating `TimelineViewportCanvas` and rebuilding all segment views.
@MainActor
final class TimelineContentTranslationDriver: ObservableObject {
    @Published private(set) var contentOffsetX: CGFloat

    init(contentOffsetX: CGFloat) {
        self.contentOffsetX = contentOffsetX.isFinite ? contentOffsetX : 0
    }

    func apply(_ frameInput: TimelineFrameInput) {
        setContentOffsetX(frameInput.contentOffsetX)
    }

    func settle(at contentOffsetX: CGFloat) {
        setContentOffsetX(contentOffsetX)
    }

    private func setContentOffsetX(_ contentOffsetX: CGFloat) {
        guard contentOffsetX.isFinite,
              abs(contentOffsetX - self.contentOffsetX) > 0.000_1 else {
            return
        }
        self.contentOffsetX = contentOffsetX
    }
}

/// Bounds direct CALayer translation to a small, viewport-scale host. At fit
/// and low zoom the complete lane subtree is otherwise revisited for every
/// retained-spine offset publish. Hosting it once lets Core Animation move the
/// resident render tree directly. Enlarged timelines keep their existing
/// retained-window path so a many-thousand-point surface is never allocated.
nonisolated enum TimelineContentTranslationRenderPolicy {
    static let maximumViewportPages: CGFloat = 3
    static let maximumTextureWidth: CGFloat = 8_192

    static func usesBoundedGPUBacking(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        surfaceRole: String
    ) -> Bool {
        // These are the two detailed lanes mounted by TimelineViewportCanvas.
        // Their bounded low-zoom content can safely live in one translated
        // UIKit host; unknown/future surfaces remain on the SwiftUI fallback.
        guard surfaceRole == "waveform_panel"
                || surfaceRole == "subtitle_frame_track" else {
            return false
        }
        guard contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0 else {
            return false
        }
        return contentWidth <= maximumTextureWidth
            && contentWidth <= viewportWidth * maximumViewportPages
    }
}

/// Keeps the interactive SwiftUI timeline content intact while isolating the
/// per-vsync work to one horizontal transform. This is the content counterpart
/// of the retained playhead layer: the playhead stays centered and the ruler,
/// waveform, clip and subtitle content all consume the same sampled offset.
struct TimelineContentTranslationView<Content: View>: View {
    let renderClock: TimelineRenderClock
    let restingContentOffsetX: CGFloat
    let isLiveTranslationActive: Bool
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let surfaceRole: String
    let content: Content

    @StateObject private var driver: TimelineContentTranslationDriver

    init(
        renderClock: TimelineRenderClock,
        restingContentOffsetX: CGFloat,
        isLiveTranslationActive: Bool,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        surfaceRole: String,
        @ViewBuilder content: () -> Content
    ) {
        self.renderClock = renderClock
        self.restingContentOffsetX = restingContentOffsetX
        self.isLiveTranslationActive = isLiveTranslationActive
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.surfaceRole = surfaceRole
        self.content = content()
        _driver = StateObject(
            wrappedValue: TimelineContentTranslationDriver(
                contentOffsetX: restingContentOffsetX
            )
        )
    }

    var body: some View {
        if TimelineContentTranslationRenderPolicy.usesBoundedGPUBacking(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            surfaceRole: surfaceRole
        ) {
            TimelineRetainedContentTranslationHost(
                renderClock: renderClock,
                restingContentOffsetX: restingContentOffsetX,
                isLiveTranslationActive: isLiveTranslationActive,
                content: content
            )
        } else {
            content
                .offset(x: driver.contentOffsetX)
                .onAppear {
                    driver.settle(at: restingContentOffsetX)
                    renderClock.setContentTranslationConsumer { [weak driver] _, frameInput in
                        driver?.apply(frameInput)
                    }
                    renderClock.requestSettlingTick()
                }
                .onChange(of: restingContentOffsetX) { _, newOffsetX in
                    guard !isLiveTranslationActive else { return }
                    driver.settle(at: newOffsetX)
                }
                .onDisappear {
                    renderClock.setContentTranslationConsumer(nil)
                }
        }
    }
}

/// A bounded waveform subtree hosted in one UIKit view whose CALayer transform
/// is driven directly by `TimelineRenderClock`. Unlike an ObservableObject
/// offset, this does not publish into SwiftUI on each touch/display tick.
private struct TimelineRetainedContentTranslationHost<Content: View>: UIViewControllerRepresentable {
    let renderClock: TimelineRenderClock
    let restingContentOffsetX: CGFloat
    let isLiveTranslationActive: Bool
    let content: Content

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeUIViewController(context: Context) -> TimelineRetainedContentHostingController<Content> {
        let controller = TimelineRetainedContentHostingController(
            rootView: hostedRoot
        )
        controller.renderClock = renderClock
        controller.loadViewIfNeeded()
        controller.apply(contentOffsetX: restingContentOffsetX)
        renderClock.setContentTranslationConsumer { [weak controller] _, frameInput in
            controller?.apply(contentOffsetX: frameInput.contentOffsetX)
        }
        renderClock.requestSettlingTick()
        return controller
    }

    func updateUIViewController(
        _ controller: TimelineRetainedContentHostingController<Content>,
        context: Context
    ) {
        controller.rootView = hostedRoot
        if !isLiveTranslationActive {
            controller.apply(contentOffsetX: restingContentOffsetX)
        }
    }

    static func dismantleUIViewController(
        _ controller: TimelineRetainedContentHostingController<Content>,
        coordinator: ()
    ) {
        controller.renderClock?.setContentTranslationConsumer(nil)
        controller.renderClock = nil
    }

    private var hostedRoot: TimelineRetainedContentRoot<Content> {
        TimelineRetainedContentRoot(
            content: content,
            appUILocalization: appUILocalization,
            editorInterfaceSettings: editorInterfaceSettings,
            displayScale: displayScale,
            colorScheme: colorScheme,
            locale: locale,
            layoutDirection: layoutDirection,
            dynamicTypeSize: dynamicTypeSize
        )
    }
}

private struct TimelineRetainedContentRoot<Content: View>: View {
    let content: Content
    let appUILocalization: AppUILocalization
    let editorInterfaceSettings: EditorInterfaceSettings
    let displayScale: CGFloat
    let colorScheme: ColorScheme
    let locale: Locale
    let layoutDirection: LayoutDirection
    let dynamicTypeSize: DynamicTypeSize

    var body: some View {
        content
            .environment(\.appUILocalization, appUILocalization)
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
            .environment(\.displayScale, displayScale)
            .environment(\.colorScheme, colorScheme)
            .environment(\.locale, locale)
            .environment(\.layoutDirection, layoutDirection)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
    }
}

@MainActor
private final class TimelineRetainedContentHostingController<Content: View>:
    UIHostingController<TimelineRetainedContentRoot<Content>> {
    weak var renderClock: TimelineRenderClock?
    private var appliedContentOffsetX: CGFloat = .nan

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.clipsToBounds = false
        view.layer.actions = [
            "transform": NSNull(),
            "position": NSNull(),
            "bounds": NSNull()
        ]
    }

    func apply(contentOffsetX: CGFloat) {
        guard contentOffsetX.isFinite,
              !appliedContentOffsetX.isFinite
                || abs(contentOffsetX - appliedContentOffsetX) > 0.000_1 else {
            return
        }
        appliedContentOffsetX = contentOffsetX
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        view.layer.setAffineTransform(
            CGAffineTransform(translationX: contentOffsetX, y: 0)
        )
        CATransaction.commit()
    }
}

/// UIKit-hosted retained-layer surface for engine-backed timeline rendering.
/// It owns exactly one playhead-line node, moved from one render clock without
/// invalidating the SwiftUI overlay tree on every display refresh.
///
/// The per-vsync path is `CATransaction`-wrapped position mutation only:
/// no SwiftUI invalidation, no body re-evaluation, no heap allocation.
/// Slice-2 spine: configuration for the retained single-surface segment
/// track layer (dark-flagged; see `TimelineSegmentSurfaceLayerPolicy`).
struct TimelineSegmentSurfaceLayerConfig: Equatable {
    let topY: CGFloat
    let height: CGFloat
    let gapFillColor: UIColor
    let subtitleFillColor: UIColor
    let displayScale: CGFloat
}

/// Slice-2 spine: UIKit host for the retained single-surface segment
/// track. Mounted BELOW the SwiftUI content (fills must sit under text
/// and chrome) while `TimelineTrackHostView` keeps the playhead above;
/// both consume the same `TimelineRenderClock` via separate slots.
struct TimelineSegmentSurfaceHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let config: TimelineSegmentSurfaceLayerConfig

    func makeUIView(context: Context) -> TimelineSegmentSurfaceHostUIView {
        let view = TimelineSegmentSurfaceHostUIView()
        view.isUserInteractionEnabled = false
        view.configure(config)
        renderClock.setSegmentSurfaceConsumer { [weak view] snapshot, frameInput in
            view?.applyFrame(snapshot: snapshot, frameInput: frameInput)
        }
        view.onDismantle = { [renderClock] in
            renderClock.setSegmentSurfaceConsumer(nil)
        }
        // A freshly attached consumer has no retained frame yet; while
        // paused the clock is idle, so request one settling tick so the
        // surface rasters without waiting for playback or a model update.
        renderClock.requestSettlingTick()
        return view
    }

    func updateUIView(_ view: TimelineSegmentSurfaceHostUIView, context: Context) {
        view.configure(config)
        // Config changes while paused (e.g. white-mode palette toggle)
        // must not leave the surface cleared until the next model-driven
        // tick; one settling tick re-feeds the consumer immediately.
        renderClock.requestSettlingTick()
    }

    static func dismantleUIView(_ view: TimelineSegmentSurfaceHostUIView, coordinator: ()) {
        view.onDismantle?()
    }
}

final class TimelineSegmentSurfaceHostUIView: UIView {
    private let surfaceLayer = CALayer()
    private var config: TimelineSegmentSurfaceLayerConfig?
    private var rasterDocumentVersion: UInt64?
    private var rasterContentWidth: CGFloat = 0
    private var isRasterScheduled = false
    // Latest consumer inputs, retained so a config change while the render
    // clock is idle (paused) can re-raster immediately instead of leaving
    // the cleared surface black until the next tick.
    private var lastSnapshot: TimelineSnapshot?
    private var lastFrameInput: TimelineFrameInput?
    var onDismantle: (() -> Void)?

#if DEBUG
    private(set) var scheduledRasterCountForTesting = 0
#endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        surfaceLayer.anchorPoint = .zero
        surfaceLayer.isHidden = true
        surfaceLayer.actions = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "transform": NSNull(),
            "contents": NSNull()
        ]
        layer.addSublayer(surfaceLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func configure(_ config: TimelineSegmentSurfaceLayerConfig) {
        guard config != self.config else { return }
        self.config = config
        // Colors/metrics changed: the retained raster is stale.
        rasterDocumentVersion = nil
        rasterContentWidth = 0
        surfaceLayer.contents = nil
        surfaceLayer.isHidden = true
        // Re-raster from the retained inputs right away; while paused no
        // clock tick will arrive to do it, which previously left the track
        // black until the next scroll/zoom/play.
        if let lastSnapshot,
           let lastFrameInput,
           !lastSnapshot.segments.isEmpty,
           TimelineSegmentSurfaceRasterPlan.supportsSurface(
               currentContentWidth: lastFrameInput.contentWidth
           ) {
            scheduleRaster(snapshot: lastSnapshot, frameInput: lastFrameInput, config: config)
        }
    }

    /// Per-vsync consumer (#6 slice-2): transform-only scalar math on the
    /// hot path; the raster rebuilds asynchronously (one scheduled task)
    /// on document mutation or crispness-bound breach.
    func applyFrame(snapshot: TimelineSnapshot, frameInput: TimelineFrameInput) {
        lastSnapshot = snapshot
        lastFrameInput = frameInput
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let config,
              !snapshot.segments.isEmpty,
              TimelineSegmentSurfaceRasterPlan.supportsSurface(
                  currentContentWidth: frameInput.contentWidth
              ) else {
            surfaceLayer.isHidden = true
            return
        }
        switch TimelineSegmentSurfaceRasterPlan.rasterDecision(
            baseDocumentVersion: rasterDocumentVersion,
            currentDocumentVersion: snapshot.documentVersion,
            baseContentWidth: rasterContentWidth,
            currentContentWidth: frameInput.contentWidth,
            maxScaleDrift: SegmentTimelineStaticSurfaceTransformWiring.maxScaleDriftForCrispReuse
        ) {
        case .reuse(let scaleX):
            guard surfaceLayer.contents != nil else {
                surfaceLayer.isHidden = true
                return
            }
            surfaceLayer.isHidden = false
            surfaceLayer.position = CGPoint(x: frameInput.contentOffsetX, y: config.topY)
            surfaceLayer.transform = CATransform3DMakeScale(scaleX, 1, 1)
        case .reraster:
            // Keep showing the previous raster (if any) until the fresh
            // one lands so the track never flashes empty mid-gesture.
            surfaceLayer.isHidden = surfaceLayer.contents == nil
            scheduleRaster(snapshot: snapshot, frameInput: frameInput, config: config)
        }
    }

    private func scheduleRaster(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput,
        config: TimelineSegmentSurfaceLayerConfig
    ) {
        guard !isRasterScheduled else { return }
        isRasterScheduled = true
#if DEBUG
        scheduledRasterCountForTesting += 1
#endif
        let baseContentWidth = frameInput.contentWidth
        let contentOffsetX = frameInput.contentOffsetX
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isRasterScheduled = false
            guard self.config == config else {
                // The config changed while this raster was queued. Dropping
                // it silently left the cleared surface black; reschedule
                // with the current config and the freshest retained inputs.
                if let currentConfig = self.config {
                    self.scheduleRaster(
                        snapshot: self.lastSnapshot ?? snapshot,
                        frameInput: self.lastFrameInput ?? frameInput,
                        config: currentConfig
                    )
                }
                return
            }
            let fillRects = TimelineSegmentSurfaceRasterPlan.fillRects(
                segments: snapshot.segments,
                totalFrames: snapshot.totalFrames,
                contentWidth: baseContentWidth,
                height: config.height
            )
            guard !fillRects.isEmpty else { return }
            let format = UIGraphicsImageRendererFormat()
            format.scale = max(1, config.displayScale)
            format.opaque = false
            let renderer = UIGraphicsImageRenderer(
                size: CGSize(width: baseContentWidth, height: config.height),
                format: format
            )
            let image = renderer.image { rendererContext in
                let cgContext = rendererContext.cgContext
                for fill in fillRects {
                    let color = fill.isGap ? config.gapFillColor : config.subtitleFillColor
                    cgContext.setFillColor(color.cgColor)
                    cgContext.fill(fill.rect)
                }
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.surfaceLayer.contents = image.cgImage
            self.surfaceLayer.bounds = CGRect(
                x: 0,
                y: 0,
                width: baseContentWidth,
                height: config.height
            )
            self.surfaceLayer.position = CGPoint(x: contentOffsetX, y: config.topY)
            self.surfaceLayer.transform = CATransform3DIdentity
            self.surfaceLayer.isHidden = false
            CATransaction.commit()
            self.rasterDocumentVersion = snapshot.documentVersion
            self.rasterContentWidth = baseContentWidth
        }
    }
}

struct TimelineTrackHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let playheadColor: UIColor
    let playheadTopY: CGFloat
    let playheadHeight: CGFloat
    let playheadOpacity: CGFloat
    var playheadXOffset: CGFloat = 0

    func makeUIView(context: Context) -> TimelineTrackHostUIView {
        let view = TimelineTrackHostUIView()
        view.isUserInteractionEnabled = false
        view.configurePlayhead(
            color: playheadColor,
            topY: playheadTopY,
            height: playheadHeight,
            opacity: playheadOpacity,
            xOffset: playheadXOffset
        )
        renderClock.setConsumer { [weak view] snapshot, frameInput in
            view?.applyFrame(snapshot: snapshot, frameInput: frameInput)
        }
        renderClock.requestSettlingTick()
        view.onDismantle = { [renderClock] in
            renderClock.setConsumer(nil)
        }
        return view
    }

    func updateUIView(_ view: TimelineTrackHostUIView, context: Context) {
        view.configurePlayhead(
            color: playheadColor,
            topY: playheadTopY,
            height: playheadHeight,
            opacity: playheadOpacity,
            xOffset: playheadXOffset
        )
    }

    static func dismantleUIView(_ view: TimelineTrackHostUIView, coordinator: ()) {
        // The consumer holds the view weakly; clearing keeps the clock from
        // ticking into a dead surface.
        view.onDismantle?()
    }
}

final class TimelineTrackHostUIView: UIView {
    private let playheadLayer = CALayer()
    private var configuredTopY: CGFloat = 0
    private var configuredHeight: CGFloat = 0
    private var configuredXOffset: CGFloat = 0
    private var frameInputSampleCount: UInt64 = 0
    var onDismantle: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        playheadLayer.anchorPoint = CGPoint(x: 0.5, y: 0)
        playheadLayer.actions = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "opacity": NSNull()
        ]
        layer.addSublayer(playheadLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func configurePlayhead(
        color: UIColor,
        topY: CGFloat,
        height: CGFloat,
        opacity: CGFloat = CGFloat(PlayheadVisualState.playheadLineOpacity),
        xOffset: CGFloat = 0
    ) {
        playheadLayer.backgroundColor = color.cgColor
        playheadLayer.opacity = Float(max(0, min(1, opacity)))
        configuredTopY = topY
        configuredHeight = max(1, height)
        configuredXOffset = xOffset
        playheadLayer.bounds = CGRect(
            x: 0,
            y: 0,
            width: 1,
            height: configuredHeight
        )
    }

    /// Per-vsync consumer: pure layer mutation inside an uncommitted-action
    /// transaction. Must stay allocation-free.
    func applyFrame(snapshot: TimelineSnapshot, frameInput: TimelineFrameInput) {
        let x = configuredXOffset + frameInput.playheadScreenX(snapshot: snapshot)
        let visible = x.isFinite
            && x >= configuredXOffset
            && x <= configuredXOffset + frameInput.viewportWidth
            && snapshot.totalFrames > 0
        frameInputSampleCount &+= 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playheadLayer.isHidden = !visible
        if visible {
            playheadLayer.position = CGPoint(x: x, y: configuredTopY)
        }
        CATransaction.commit()
        logEngineProfileIfNeeded(visible: visible, snapshot: snapshot, frameInput: frameInput)
    }

    private func logEngineProfileIfNeeded(
        visible: Bool,
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        guard frameInputSampleCount == 1 || frameInputSampleCount.isMultiple(of: 60) else {
            return
        }
        let sampleCount = frameInputSampleCount > UInt64(Int.max)
            ? Int.max
            : Int(frameInputSampleCount)
        let documentVersion = snapshot.documentVersion > UInt64(Int.max)
            ? Int.max
            : Int(snapshot.documentVersion)
        AutomationLogger.shared.log(
            "timeline_engine_profile_sample",
            fields: [
                "timeline_render_backend": .string("calayer"),
                "surface_role": .string("playhead_layer"),
                "layer_node_count": .int(1),
                "layer_pool_reuse_count": .int(1),
                "tile_cache_hit_count": .int(0),
                "tile_cache_miss_count": .int(0),
                "frame_input_sample_count": .int(sampleCount),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "playhead_frame": .int(frameInput.playheadFrame),
                "document_version": .int(documentVersion),
                "snapshot_total_frames": .int(snapshot.totalFrames),
                "snapshot_fps": .double(snapshot.fps),
                "snapshot_segment_count": .int(snapshot.segments.count),
                "snapshot_clip_count": .int(snapshot.clips.count),
                "fixed_center_playhead_enabled": .bool(
                    FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                        contentWidth: frameInput.contentWidth,
                        viewportWidth: frameInput.viewportWidth
                    )
                ),
                "content_offset_x": .double(Double(frameInput.contentOffsetX)),
                "playhead_screen_x": .double(Double(frameInput.playheadScreenX(snapshot: snapshot))),
                "visible": .bool(visible),
                "status": .string("ok")
            ]
        )
    }
}
