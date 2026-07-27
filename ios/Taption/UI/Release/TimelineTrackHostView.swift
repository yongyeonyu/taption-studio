import Combine
import SwiftUI
import UIKit

#if DEBUG
struct TimelineRetainedContentPresentationSnapshot: Equatable {
    static let zero = TimelineRetainedContentPresentationSnapshot(
        sampleCount: 0,
        appliedOffsetX: 0,
        layerOffsetX: 0,
        reverseDirectionCount: 0,
        layerMismatchCount: 0
    )

    let sampleCount: UInt64
    let appliedOffsetX: CGFloat
    let layerOffsetX: CGFloat
    let reverseDirectionCount: UInt64
    let layerMismatchCount: UInt64
}

@MainActor
protocol TimelineRetainedContentPresentationSource: AnyObject {
    var retainedContentPresentationSnapshot: TimelineRetainedContentPresentationSnapshot { get }
}

/// Physical-debug proof seam for the active retained-content presentation
/// driver. The hot path keeps counters on the driver itself; the registry only
/// resolves a weak snapshot before/after a benchmark lane. Pixel movement is
/// proved separately by the paired physical-device snapshots.
@MainActor
final class TimelineRetainedContentPresentationProbe {
    static let shared = TimelineRetainedContentPresentationProbe()

    private struct Entry {
        let ownerID: ObjectIdentifier
        let snapshot: () -> TimelineRetainedContentPresentationSnapshot?
    }

    private var entriesBySurfaceRole: [String: Entry] = [:]

    func register(
        surfaceRole: String,
        source: any TimelineRetainedContentPresentationSource
    ) {
        entriesBySurfaceRole[surfaceRole] = Entry(
            ownerID: ObjectIdentifier(source),
            snapshot: { [weak source] in
                source?.retainedContentPresentationSnapshot
            }
        )
    }

    func unregister(
        surfaceRole: String,
        source: any TimelineRetainedContentPresentationSource
    ) {
        guard entriesBySurfaceRole[surfaceRole]?.ownerID == ObjectIdentifier(source) else {
            return
        }
        entriesBySurfaceRole[surfaceRole] = nil
    }

    func snapshot(surfaceRole: String) -> TimelineRetainedContentPresentationSnapshot {
        entriesBySurfaceRole[surfaceRole]?.snapshot() ?? .zero
    }
}
#endif

nonisolated enum TimelineEngineProfileLogPolicy {
    static func shouldLog(
        sampleCount: UInt64,
        isInteractionActive: Bool
    ) -> Bool {
        guard !isInteractionActive else { return false }
        return sampleCount == 1 || sampleCount.isMultiple(of: 60)
    }
}

/// Narrow observable scalar for the retained viewport translation path.
///
/// This object is owned and observed only by `TimelineContentTranslationView`;
/// a render-clock tick therefore updates one transform modifier instead of
/// invalidating `TimelineViewportCanvas` and rebuilding all segment views.
@MainActor
final class TimelineContentTranslationDriver: ObservableObject {
    @Published private(set) var contentOffsetX: CGFloat
    #if DEBUG
    private var diagnosticSampleCount: UInt64 = 0
    private var diagnosticReverseDirectionCount: UInt64 = 0
    #endif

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
        #if DEBUG
        if contentOffsetX > self.contentOffsetX + 0.5 {
            diagnosticReverseDirectionCount &+= 1
        }
        diagnosticSampleCount &+= 1
        #endif
        self.contentOffsetX = contentOffsetX
    }
}

#if DEBUG
extension TimelineContentTranslationDriver: TimelineRetainedContentPresentationSource {
    var retainedContentPresentationSnapshot: TimelineRetainedContentPresentationSnapshot {
        TimelineRetainedContentPresentationSnapshot(
            sampleCount: diagnosticSampleCount,
            appliedOffsetX: contentOffsetX,
            layerOffsetX: contentOffsetX,
            reverseDirectionCount: diagnosticReverseDirectionCount,
            layerMismatchCount: 0
        )
    }
}
#endif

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
        // The retained host is a viewport-sized clipped UIView. Its SwiftUI
        // document view keeps exact full-timeline coordinates, while the
        // already-bounded resident pages are moved by one direct CALayer-backed
        // UIView transform. Do not route this through UIScrollView: its first
        // contentOffset change after a zoom transition materializes document
        // tiles for the 94k–960k point timeline and produces a visible hitch.
        //
        // `maximum*` remain the historical backing limits for callers and
        // diagnostics; the transparent document host contains only bounded
        // resident child surfaces, never one full-width raster texture.
        _ = maximumTextureWidth
        _ = maximumViewportPages
        return true
    }
}

nonisolated struct TimelineRetainedContentLayerWindow: Equatable {
    static let unit = TimelineRetainedContentLayerWindow(originX: 0, width: 1)

    let originX: CGFloat
    let width: CGFloat
}

nonisolated enum TimelineRetainedContentLayerGeometry {
    static let residentPaddingViewportCount: CGFloat = 1.5
    static let residentViewportCount: CGFloat = 4

    static func visualOffsetX(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard contentOffsetX.isFinite,
              contentWidth.isFinite,
              viewportWidth.isFinite else {
            return 0
        }
        let centerInset = max(0, viewportWidth) / 2
        let minimum = min(
            centerInset,
            centerInset - max(0, contentWidth)
        )
        return min(centerInset, max(minimum, contentOffsetX))
    }

    static func residentWindow(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> TimelineRetainedContentLayerWindow {
        guard contentOffsetX.isFinite,
              contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0 else {
            return .unit
        }
        let residentWidth = min(
            contentWidth,
            viewportWidth * residentViewportCount
        )
        let maximumOriginX = max(0, contentWidth - residentWidth)
        let visibleOriginX = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let originX = min(
            max(
                0,
                visibleOriginX - viewportWidth * residentPaddingViewportCount
            ),
            maximumOriginX
        )
        return TimelineRetainedContentLayerWindow(
            originX: originX,
            width: max(1, residentWidth)
        )
    }

    static func hostTranslationX(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        residentWindow: TimelineRetainedContentLayerWindow
    ) -> CGFloat {
        visualOffsetX(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ) + residentWindow.originX
    }

    static func logicalContentOffsetX(
        hostTranslationX: CGFloat,
        residentWindow: TimelineRetainedContentLayerWindow
    ) -> CGFloat {
        guard hostTranslationX.isFinite,
              residentWindow.originX.isFinite else {
            return 0
        }
        return hostTranslationX - residentWindow.originX
    }
}

/// The UIKit/CALayer translation host may replace the executable SwiftUI
/// offset only after complete-content physical presentation is proven. Keeping
/// the render spine enabled for the fixed playhead alone must not route ruler,
/// waveform, clip, or subtitle content through an unproven host.
nonisolated enum TimelineContentTranslationHostPolicy {
    static func usesRetainedHost(
        renderSpineEnabled: Bool,
        retainedContentPresentationProven: Bool
    ) -> Bool {
        renderSpineEnabled && retainedContentPresentationProven
    }
}

/// The settled editor owns a normal UIView transform so UIKit hit testing and
/// coordinate conversion keep matching the visible timeline. Once a gesture
/// has already begun, the retained render clock can move the same backing
/// layer directly. Avoiding 120 UIKit property writes per second keeps the
/// live route out of SwiftUI/UIView geometry propagation without changing the
/// gesture's semantic coordinate space.
nonisolated enum TimelineRetainedContentTransformPolicy {
    enum Route: Equatable {
        case settledUIView
        case liveCALayer
    }

    static func route(isLiveTranslationActive: Bool) -> Route {
        isLiveTranslationActive ? .liveCALayer : .settledUIView
    }
}

/// Stable identity for the SwiftUI content materialized inside the retained
/// translation host. The CALayer transform owns ordinary per-input movement;
/// a changed identity means the resident content itself must refresh now
/// (initial anchor, subtitle/clip boundary, edit selection, or release).
nonisolated struct TimelineRetainedContentMaterializationIdentity: Hashable {
    let materializationFrame: Int
    let committedFrame: Int
    let ownerIdentity: AnyHashable?
    let contentInvalidationID: AnyHashable?
    let activeSubtitleText: String
    let documentVersion: UInt64
}

nonisolated enum TimelineRetainedContentHostUpdatePolicy {
    static func shouldRefreshMaterializedContent(
        isLiveTranslationActive: Bool,
        currentIdentity: TimelineRetainedContentMaterializationIdentity,
        materializedIdentity: TimelineRetainedContentMaterializationIdentity?
    ) -> Bool {
        !isLiveTranslationActive || currentIdentity != materializedIdentity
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
    let materializationIdentity: TimelineRetainedContentMaterializationIdentity
    let content: Content

    @StateObject private var driver: TimelineContentTranslationDriver

    init(
        renderClock: TimelineRenderClock,
        restingContentOffsetX: CGFloat,
        isLiveTranslationActive: Bool,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        surfaceRole: String,
        materializationIdentity: TimelineRetainedContentMaterializationIdentity,
        @ViewBuilder content: () -> Content
    ) {
        self.renderClock = renderClock
        self.restingContentOffsetX = restingContentOffsetX
        self.isLiveTranslationActive = isLiveTranslationActive
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.surfaceRole = surfaceRole
        self.materializationIdentity = materializationIdentity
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
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                surfaceRole: surfaceRole,
                materializationIdentity: materializationIdentity,
                content: content
            )
            .frame(width: viewportWidth)
            .frame(maxHeight: .infinity, alignment: .topLeading)
        } else {
            content
                .offset(x: driver.contentOffsetX)
                .onAppear {
                    driver.settle(at: restingContentOffsetX)
                    #if DEBUG
                    TimelineRetainedContentPresentationProbe.shared.register(
                        surfaceRole: surfaceRole,
                        source: driver
                    )
                    #endif
                    renderClock.setContentTranslationConsumer(owner: driver) { [weak driver] _, frameInput in
                        driver?.apply(frameInput)
                    }
                    renderClock.requestSettlingTick()
                }
                .onChange(of: restingContentOffsetX) { _, newOffsetX in
                    guard !isLiveTranslationActive else { return }
                    driver.settle(at: newOffsetX)
                }
                .onDisappear {
                    #if DEBUG
                    TimelineRetainedContentPresentationProbe.shared.unregister(
                        surfaceRole: surfaceRole,
                        source: driver
                    )
                    #endif
                    renderClock.removeContentTranslationConsumer(owner: driver)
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
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let surfaceRole: String
    let materializationIdentity: TimelineRetainedContentMaterializationIdentity
    let content: Content

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeUIViewController(context: Context) -> TimelineRetainedContentHostingController<Content> {
        let residentWindow = retainedLayerWindow
        let controller = TimelineRetainedContentHostingController(
            rootView: hostedRoot(residentWindow: residentWindow)
        )
        controller.renderClock = renderClock
        #if DEBUG
        controller.diagnosticSurfaceRole = surfaceRole
        TimelineRetainedContentPresentationProbe.shared.register(
            surfaceRole: surfaceRole,
            source: controller
        )
        #endif
        controller.loadViewIfNeeded()
        controller.configure(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            residentWindow: residentWindow
        )
        controller.settle(contentOffsetX: restingContentOffsetX)
        controller.didMaterialize(identity: materializationIdentity)
        renderClock.setContentTranslationConsumer(owner: controller) { [weak controller] _, frameInput in
            controller?.applyLive(contentOffsetX: frameInput.contentOffsetX)
        }
        renderClock.requestSettlingTick()
        return controller
    }

    func updateUIViewController(
        _ controller: TimelineRetainedContentHostingController<Content>,
        context: Context
    ) {
        // IMPORTANT!! Ordinary input movement stays a direct CALayer
        // translation. A changed materialization identity is not ordinary
        // movement: it is an initial anchor, subtitle/clip/selection boundary,
        // edit-content change, or committed release. Refreshing that identity
        // immediately is required so the fast retained path never leaves text,
        // highlight, ruler, waveform, or segments on an older project frame.
        guard TimelineRetainedContentHostUpdatePolicy
            .shouldRefreshMaterializedContent(
                isLiveTranslationActive: isLiveTranslationActive,
                currentIdentity: materializationIdentity,
                materializedIdentity: controller.materializedIdentity
            ) else {
            return
        }
        let residentWindow = retainedLayerWindow
        controller.updateRootView(
            hostedRoot(residentWindow: residentWindow)
        )
        controller.configure(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            residentWindow: residentWindow
        )
        controller.settle(contentOffsetX: restingContentOffsetX)
        controller.didMaterialize(identity: materializationIdentity)
    }

    static func dismantleUIViewController(
        _ controller: TimelineRetainedContentHostingController<Content>,
        coordinator: ()
    ) {
        #if DEBUG
        TimelineRetainedContentPresentationProbe.shared.unregister(
            surfaceRole: controller.diagnosticSurfaceRole,
            source: controller
        )
        #endif
        controller.renderClock?.removeContentTranslationConsumer(owner: controller)
        controller.renderClock = nil
    }

    private var retainedLayerWindow: TimelineRetainedContentLayerWindow {
        TimelineRetainedContentLayerGeometry.residentWindow(
            contentOffsetX: restingContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
    }

    private func hostedRoot(
        residentWindow: TimelineRetainedContentLayerWindow
    ) -> TimelineRetainedContentRoot<Content> {
        TimelineRetainedContentRoot(
            content: content,
            residentWindow: residentWindow,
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
    let residentWindow: TimelineRetainedContentLayerWindow
    let appUILocalization: AppUILocalization
    let editorInterfaceSettings: EditorInterfaceSettings
    let displayScale: CGFloat
    let colorScheme: ColorScheme
    let locale: Locale
    let layoutDirection: LayoutDirection
    let dynamicTypeSize: DynamicTypeSize

    var body: some View {
        content
            .offset(x: -residentWindow.originX)
            .frame(
                width: residentWindow.width,
                alignment: .topLeading
            )
            .clipped()
            .environment(\.appUILocalization, appUILocalization)
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
            .environment(\.displayScale, displayScale)
            .environment(\.colorScheme, colorScheme)
            .environment(\.locale, locale)
            .environment(\.layoutDirection, layoutDirection)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
    }
}

extension View {
    /// Converts only bounded, non-interactive timeline artwork into a retained
    /// Metal surface. Callers must keep selection, trim and gesture overlays
    /// outside this modifier so the absolute live-synchronization contract
    /// remains functional during drag and playback.
    @ViewBuilder
    func timelineResidentStaticDrawingGroupIfNeeded(_ isEnabled: Bool) -> some View {
        if isEnabled {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}

@MainActor
private final class TimelineRetainedContentHostingController<Content: View>:
    UIViewController {
    private let contentController: UIHostingController<TimelineRetainedContentRoot<Content>>
    private let viewportView = UIView()
    weak var renderClock: TimelineRenderClock?
    private var contentWidth: CGFloat = 1
    private var viewportWidth: CGFloat = 1
    private var residentWindow: TimelineRetainedContentLayerWindow = .unit
    private var appliedContentOffsetX: CGFloat = .nan
    private var transformRoute: TimelineRetainedContentTransformPolicy.Route = .settledUIView
    private(set) var materializedIdentity: TimelineRetainedContentMaterializationIdentity?
    #if DEBUG
    var diagnosticSurfaceRole = ""
    private var diagnosticSampleCount: UInt64 = 0
    private var diagnosticReverseDirectionCount: UInt64 = 0
    private var diagnosticLayerMismatchCount: UInt64 = 0
    private var diagnosticLayerOffsetX: CGFloat = 0
    #endif

    init(rootView: TimelineRetainedContentRoot<Content>) {
        contentController = UIHostingController(rootView: rootView)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.clipsToBounds = true
        view.layer.masksToBounds = true

        viewportView.backgroundColor = .clear
        viewportView.isOpaque = false
        viewportView.clipsToBounds = true
        viewportView.layer.masksToBounds = true
        viewportView.layer.actions = [
            "transform": NSNull(),
            "position": NSNull(),
            "bounds": NSNull()
        ]
        // Product pan/pinch/trim recognizers remain owned by the hosted
        // timeline content. This view is only a clipped presentation viewport
        // and must not arbitrate those gestures.
        view.addSubview(viewportView)

        addChild(contentController)
        let contentView = contentController.view!
        contentView.translatesAutoresizingMaskIntoConstraints = true
        contentView.backgroundColor = .clear
        contentView.isOpaque = false
        contentView.clipsToBounds = false
        contentView.layer.masksToBounds = false
        contentView.layer.actions = [
            "transform": NSNull(),
            "position": NSNull(),
            "bounds": NSNull()
        ]
        viewportView.addSubview(contentView)
        contentController.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let resolvedViewportWidth = max(1, view.bounds.width)
        viewportWidth = resolvedViewportWidth
        let resolvedHeight = max(1, view.bounds.height)
        let resolvedContentWidth = max(1, residentWindow.width)
        viewportView.frame = view.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentController.view.bounds = CGRect(
            x: 0,
            y: 0,
            width: resolvedContentWidth,
            height: resolvedHeight
        )
        contentController.view.center = CGPoint(
            x: resolvedContentWidth / 2,
            y: resolvedHeight / 2
        )
        CATransaction.commit()
        applyLayerTranslation(route: transformRoute)
    }

    func updateRootView(_ rootView: TimelineRetainedContentRoot<Content>) {
        contentController.rootView = rootView
    }

    func configure(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        residentWindow: TimelineRetainedContentLayerWindow
    ) {
        guard contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0,
              residentWindow.originX.isFinite,
              residentWindow.width.isFinite,
              residentWindow.width > 0 else {
            return
        }
        let geometryChanged =
            abs(self.contentWidth - contentWidth) > 0.000_1
            || abs(self.viewportWidth - viewportWidth) > 0.000_1
            || self.residentWindow != residentWindow
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.residentWindow = residentWindow
        if geometryChanged {
            view.setNeedsLayout()
        }
    }

    func settle(contentOffsetX: CGFloat) {
        apply(
            contentOffsetX: contentOffsetX,
            route: .settledUIView
        )
    }

    func applyLive(contentOffsetX: CGFloat) {
        apply(
            contentOffsetX: contentOffsetX,
            route: .liveCALayer
        )
    }

    func didMaterialize(
        identity: TimelineRetainedContentMaterializationIdentity
    ) {
        materializedIdentity = identity
    }

    private func apply(
        contentOffsetX: CGFloat,
        route: TimelineRetainedContentTransformPolicy.Route
    ) {
        guard contentOffsetX.isFinite,
              !appliedContentOffsetX.isFinite
                || abs(contentOffsetX - appliedContentOffsetX) > 0.000_1
                || route != transformRoute else {
            return
        }
        #if DEBUG
        if appliedContentOffsetX.isFinite,
           contentOffsetX > appliedContentOffsetX + 0.5 {
            diagnosticReverseDirectionCount &+= 1
        }
        #endif
        appliedContentOffsetX = contentOffsetX
        transformRoute = route
        applyLayerTranslation(route: route)
    }

    private func applyLayerTranslation(
        route: TimelineRetainedContentTransformPolicy.Route
    ) {
        guard isViewLoaded,
              appliedContentOffsetX.isFinite,
              viewportView.bounds.width > 0 else {
            return
        }
        let resolvedViewportWidth = max(1, viewportView.bounds.width)
        let targetX = TimelineRetainedContentLayerGeometry.hostTranslationX(
            contentOffsetX: appliedContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: resolvedViewportWidth,
            residentWindow: residentWindow
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let transform = CGAffineTransform(
            translationX: targetX,
            y: 0
        )
        switch route {
        case .settledUIView:
            // Return transform ownership to UIView while idle so future hit
            // testing starts from the same geometry the user sees.
            contentController.view.transform = transform
        case .liveCALayer:
            // The gesture is already captured by the outer timeline canvas.
            // Mutating only the backing layer avoids UIView geometry
            // propagation on each 120 Hz presentation tick.
            contentController.view.layer.setAffineTransform(transform)
        }
        CATransaction.commit()
        #if DEBUG
        diagnosticSampleCount &+= 1
        diagnosticLayerOffsetX =
            TimelineRetainedContentLayerGeometry.logicalContentOffsetX(
                hostTranslationX: contentController.view.layer.affineTransform().tx,
                residentWindow: residentWindow
            )
        // Treat a sub-pixel round-off as the same presentation; the physical
        // snapshot pair separately proves actual pixel movement.
        let layerTolerance = 1 / max(
            1,
            viewportView.window?.screen.scale ?? UIScreen.main.scale
        )
        let expectedLogicalOffsetX =
            TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: appliedContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: resolvedViewportWidth
            )
        if abs(diagnosticLayerOffsetX - expectedLogicalOffsetX) > layerTolerance {
            diagnosticLayerMismatchCount &+= 1
        }
        #endif
    }
}

#if DEBUG
extension TimelineRetainedContentHostingController: TimelineRetainedContentPresentationSource {
    var retainedContentPresentationSnapshot: TimelineRetainedContentPresentationSnapshot {
        TimelineRetainedContentPresentationSnapshot(
            sampleCount: diagnosticSampleCount,
            appliedOffsetX: appliedContentOffsetX.isFinite ? appliedContentOffsetX : 0,
            layerOffsetX: diagnosticLayerOffsetX,
            reverseDirectionCount: diagnosticReverseDirectionCount,
            layerMismatchCount: diagnosticLayerMismatchCount
        )
    }
}
#endif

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
        renderClock.setSegmentSurfaceConsumer(owner: view) { [weak view] snapshot, frameInput in
            view?.applyFrame(snapshot: snapshot, frameInput: frameInput)
        }
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            renderClock.removeSegmentSurfaceConsumer(owner: view)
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
        renderClock.setConsumer(owner: view) { [weak view] snapshot, frameInput in
            view?.applyFrame(snapshot: snapshot, frameInput: frameInput)
        }
        renderClock.requestSettlingTick()
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            renderClock.removeConsumer(owner: view)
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
        configuredTopY = topY
        configuredHeight = max(1, height)
        configuredXOffset = xOffset
        // The ㄴ layout handle can move the waveform/subtitle bridge without
        // advancing the media frame. Geometry therefore commits here, not on
        // the next render-clock tick: otherwise the retained GPU tail keeps
        // its previous Y origin after the panels are resized or restored.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playheadLayer.backgroundColor = color.cgColor
        playheadLayer.opacity = Float(max(0, min(1, opacity)))
        playheadLayer.bounds = CGRect(
            x: 0,
            y: 0,
            width: 1,
            height: configuredHeight
        )
        playheadLayer.position = CGPoint(
            x: playheadLayer.position.x,
            y: configuredTopY
        )
        CATransaction.commit()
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
        guard TimelineEngineProfileLogPolicy.shouldLog(
            sampleCount: frameInputSampleCount,
            isInteractionActive: BackgroundAnalysisInteractionGate.shared.isInteractionActive
        ) else {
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
