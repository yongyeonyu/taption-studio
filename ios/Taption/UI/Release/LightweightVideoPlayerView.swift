import AVFoundation
import SwiftUI
import UIKit

struct LightweightVideoPlayerView: UIViewRepresentable {
    let player: AVPlayer
    var displaySettings: VideoCanvasDisplaySettings = .default
    var renderTargetRect: CGRect? = nil

    func makeUIView(context: Context) -> LightweightPlayerLayerView {
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
        let view = LightweightPlayerLayerViewStore.shared.acquire(for: player)
        view.apply(displaySettings, renderTargetRect: renderTargetRect)
        return view
    }

    func updateUIView(_ uiView: LightweightPlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.apply(displaySettings, renderTargetRect: renderTargetRect)
    }

    static func dismantleUIView(_ uiView: LightweightPlayerLayerView, coordinator: ()) {
        LightweightPlayerLayerViewStore.shared.release(uiView)
    }
}

/// A second, short-lived player layer used only by the modal full-screen
/// surface. It deliberately bypasses `LightweightPlayerLayerViewStore`: the
/// store's single retained layer belongs to normal/edit layout transitions,
/// while full-screen presentation temporarily needs both hosts alive.
struct StandaloneLightweightVideoPlayerView: UIViewRepresentable {
    let player: AVPlayer
    var displaySettings: VideoCanvasDisplaySettings = .default

    func makeUIView(context: Context) -> LightweightPlayerLayerView {
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
        let view = LightweightPlayerLayerView()
        view.playerLayer.player = player
        view.apply(displaySettings)
        return view
    }

    func updateUIView(_ uiView: LightweightPlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.apply(displaySettings)
    }

    static func dismantleUIView(_ uiView: LightweightPlayerLayerView, coordinator: ()) {
        uiView.playerLayer.player = nil
    }
}

/// Owner build-36 defect ("편집 모드 진입 시 영상 플레이어가 한 번 깜빡임").
///
/// `EditorCanvasView` mounts the video player through two structurally
/// different hosts — `EditorWidgetHostView` in normal mode and
/// `EditorFrameHostView` inside `landscapeEditingFrameSurface` in edit mode —
/// so a normal↔editing crossing is a SwiftUI identity change for the whole
/// player subtree. The representable was therefore dismantled and remade, and
/// `dismantleUIView` detached the `AVPlayer` from the layer, so the replacement
/// `AVPlayerLayer` showed its black background until it produced its own first
/// frame: exactly one visible blink per entry.
///
/// The player surface is a *resource*, not a per-mode view. This store keeps one
/// `LightweightPlayerLayerView` per process and re-parents it across the swap,
/// so the same `AVPlayerLayer` (and its already-decoded frame) survives the
/// transition.
///
/// Release is deferred by one main-queue turn on purpose: SwiftUI creates the
/// replacement host BEFORE dismantling the outgoing one, so the swap never
/// reaches zero holders, while a genuine teardown (editor dismissed) still
/// detaches the player on the next turn instead of retaining media resources.
@MainActor
final class LightweightPlayerLayerViewStore {
    static let shared = LightweightPlayerLayerViewStore()

    private var retainedView: LightweightPlayerLayerView?
    private var liveHostCount = 0
    private var mountedHostCount = 0
    private var reuseCount = 0
    private var pendingDetach = false

    func acquire(for player: AVPlayer) -> LightweightPlayerLayerView {
        pendingDetach = false
        liveHostCount += 1
        mountedHostCount += 1
        let reused: Bool
        let view: LightweightPlayerLayerView
        if let retainedView {
            view = retainedView
            reused = true
            reuseCount += 1
        } else {
            view = LightweightPlayerLayerView()
            retainedView = view
            reused = false
        }
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
        log(phase: "acquired", reused: reused, view: view)
        return view
    }

    func release(_ view: LightweightPlayerLayerView) {
        liveHostCount = max(0, liveHostCount - 1)
        log(phase: "released", reused: view === retainedView, view: view)
        guard liveHostCount == 0, view === retainedView else { return }
        pendingDetach = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingDetach, self.liveHostCount == 0 else {
                return
            }
            self.pendingDetach = false
            self.retainedView?.playerLayer.player = nil
            self.retainedView = nil
            self.log(phase: "detached", reused: false, view: nil)
        }
    }

    /// Applies a gesture preview directly to the mounted retained player
    /// surface. SwiftUI reconciliation follows with the same value, but the
    /// visible AVPlayerLayer mutation is complete before the input callback
    /// returns.
    @discardableResult
    func applyRetainedCanvasPreview(
        displaySettings: VideoCanvasDisplaySettings,
        renderTargetRect: CGRect
    ) -> Bool {
        guard liveHostCount > 0, let retainedView else { return false }
        retainedView.apply(
            displaySettings,
            renderTargetRect: renderTargetRect
        )
        return true
    }

    /// Total hosts mounted, and how many of those reused the retained surface.
    /// A mode transition must raise both by the same amount.
    var diagnosticCounts: (mounted: Int, reused: Int, live: Int) {
        (mountedHostCount, reuseCount, liveHostCount)
    }

    private func log(
        phase: String,
        reused: Bool,
        view: LightweightPlayerLayerView?
    ) {
        AutomationLogger.shared.log(
            "video_player_surface_lifecycle",
            fields: [
                "phase": .string(phase),
                "reused": .bool(reused),
                "live_host_count": .int(liveHostCount),
                "mounted_host_count": .int(mountedHostCount),
                "reused_host_count": .int(reuseCount),
                "surface_instance": .string(
                    view.map { String(UInt(bitPattern: ObjectIdentifier($0).hashValue)) } ?? "none"
                )
            ]
        )
    }
}

final class LightweightPlayerLayerView: UIView {
    let playerLayer = AVPlayerLayer()
    private var renderTargetRect: CGRect?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        isOpaque = true
        isUserInteractionEnabled = false  // Let SwiftUI overlays (volume slider, play toggle) handle all touches
        backgroundColor = .black
        contentMode = .scaleAspectFit
        clipsToBounds = true
        layer.backgroundColor = UIColor.black.cgColor
        layer.masksToBounds = true
        playerLayer.backgroundColor = UIColor.black.cgColor
        playerLayer.videoGravity = .resizeAspect
        playerLayer.isOpaque = true
        playerLayer.needsDisplayOnBoundsChange = false
        playerLayer.drawsAsynchronously = true
        playerLayer.allowsEdgeAntialiasing = false
        playerLayer.shouldRasterize = false
        playerLayer.contentsScale = UIScreen.main.scale
        playerLayer.rasterizationScale = UIScreen.main.scale
        playerLayer.minificationFilter = .linear
        playerLayer.magnificationFilter = .linear
        playerLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.addSublayer(playerLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updatePlayerLayerGeometry()
    }

    private var lastAppliedDisplaySettings: VideoCanvasDisplaySettings?
    private var lastAppliedRenderTargetRect: CGRect?
    private var lastAppliedBounds: CGRect = .null

    func apply(_ displaySettings: VideoCanvasDisplaySettings, renderTargetRect: CGRect? = nil) {
        // updateUIView re-invokes this on every unrelated SwiftUI pass (playback
        // ticks included); skip the CATransaction when nothing it reads changed.
        let standardizedTarget = renderTargetRect?.standardized
        if displaySettings == lastAppliedDisplaySettings,
           standardizedTarget == lastAppliedRenderTargetRect,
           bounds == lastAppliedBounds {
            return
        }
        lastAppliedDisplaySettings = displaySettings
        lastAppliedRenderTargetRect = standardizedTarget
        lastAppliedBounds = bounds
        self.renderTargetRect = standardizedTarget
        transform = .identity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        updatePlayerLayerGeometry()
        playerLayer.videoGravity = Self.videoGravity(for: displaySettings.fitMethod)
        switch displaySettings.fitMethod {
        case .fit, .actual, .stretch:
            playerLayer.setAffineTransform(.identity)
        case .fill, .custom:
            let scaleX = displaySettings.effectiveScaleX
            let scaleY = displaySettings.effectiveScaleY
            let position = displaySettings.effectivePosition
            playerLayer.setAffineTransform(CGAffineTransform(
                translationX: position.x,
                y: position.y
            )
            .scaledBy(x: scaleX, y: scaleY))
        }
    }

    private func updatePlayerLayerGeometry() {
        let targetRect = resolvedRenderTargetRect
        playerLayer.bounds = CGRect(origin: .zero, size: targetRect.size)
        playerLayer.position = CGPoint(x: targetRect.midX, y: targetRect.midY)
    }

    private var resolvedRenderTargetRect: CGRect {
        guard let renderTargetRect,
              renderTargetRect.width.isFinite,
              renderTargetRect.height.isFinite,
              renderTargetRect.width > 0,
              renderTargetRect.height > 0 else {
            return bounds
        }
        return renderTargetRect
    }

    static func videoGravity(for fitMethod: VideoCanvasFitMethod) -> AVLayerVideoGravity {
        switch fitMethod {
        case .fit, .actual, .custom:
            return .resizeAspect
        case .fill:
            return .resizeAspectFill
        case .stretch:
            return .resize
        }
    }
}
