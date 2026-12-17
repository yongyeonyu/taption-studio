import AVFoundation
import SwiftUI
import UIKit

struct LightweightVideoPlayerView: UIViewRepresentable {
    let player: AVPlayer
    var displaySettings: VideoCanvasDisplaySettings = .default
    var renderTargetRect: CGRect? = nil

    /// Identifies this host to the shared surface store (LAYJMP1127).
    final class HostToken {}

    func makeCoordinator() -> HostToken {
        HostToken()
    }

    func makeUIView(context: Context) -> LightweightPlayerLayerView {
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
        let store = LightweightPlayerLayerViewStore.shared
        let view = store.acquire(for: player, host: context.coordinator)
        store.update(
            view,
            from: context.coordinator,
            player: player,
            displaySettings: displaySettings,
            renderTargetRect: renderTargetRect
        )
        return view
    }

    func updateUIView(_ uiView: LightweightPlayerLayerView, context: Context) {
        LightweightPlayerLayerViewStore.shared.update(
            uiView,
            from: context.coordinator,
            player: player,
            displaySettings: displaySettings,
            renderTargetRect: renderTargetRect
        )
    }

    static func dismantleUIView(_ uiView: LightweightPlayerLayerView, coordinator: HostToken) {
        LightweightPlayerLayerViewStore.shared.release(uiView, host: coordinator)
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
nonisolated struct LightweightCanvasPreviewDiagnosticSample: Equatable {
    let sequence: Int
    let directApplySucceeded: Bool
    let surface: String
    let requestedPosition: CGPoint
    let requestedScaleX: Double
    let requestedScaleY: Double
    let requestedRenderTargetRect: CGRect
    let modelFrame: CGRect
    var presentationFrame: CGRect?
    let inputUptime: TimeInterval
    var firstVisiblePresentationUptime: TimeInterval?
    var wasSupersededBeforePresentation: Bool
}

private struct LightweightCanvasPreviewDiagnosticRing {
    private var entries: [LightweightCanvasPreviewDiagnosticSample?]
    private var writeIndex = 0
    private var count = 0

    init(capacity: Int = 2_048) {
        entries = Array(repeating: nil, count: max(1, capacity))
    }

    mutating func removeAll() {
        entries = Array(repeating: nil, count: entries.count)
        writeIndex = 0
        count = 0
    }

    mutating func append(_ sample: LightweightCanvasPreviewDiagnosticSample) {
        entries[writeIndex] = sample
        writeIndex = (writeIndex + 1) % entries.count
        count = min(entries.count, count + 1)
    }

    func sample(for sequence: Int) -> LightweightCanvasPreviewDiagnosticSample? {
        guard sequence > 0 else { return nil }
        let index = (sequence - 1) % entries.count
        guard let sample = entries[index], sample.sequence == sequence else {
            return nil
        }
        return sample
    }

    func latestPendingSequence() -> Int? {
        entries.compactMap { sample in
            guard let sample,
                  sample.directApplySucceeded,
                  sample.firstVisiblePresentationUptime == nil,
                  !sample.wasSupersededBeforePresentation else {
                return nil
            }
            return sample.sequence
        }.max()
    }

    mutating func markPendingSamplesSuperseded(before sequence: Int) {
        for index in entries.indices {
            guard var sample = entries[index],
                  sample.sequence < sequence,
                  sample.directApplySucceeded,
                  sample.firstVisiblePresentationUptime == nil else {
                continue
            }
            sample.wasSupersededBeforePresentation = true
            entries[index] = sample
        }
    }

    mutating func markPresented(
        sequence: Int,
        frame: CGRect,
        uptime: TimeInterval
    ) {
        let index = (sequence - 1) % entries.count
        guard var sample = entries[index], sample.sequence == sequence else {
            return
        }
        sample.presentationFrame = frame
        sample.firstVisiblePresentationUptime = uptime
        entries[index] = sample
    }

    var values: [LightweightCanvasPreviewDiagnosticSample] {
        guard count > 0 else { return [] }
        let start = count == entries.count ? writeIndex : 0
        return (0..<count).compactMap { offset in
            entries[(start + offset) % entries.count]
        }
    }
}

@MainActor
final class LightweightPlayerLayerViewStore: NSObject {
    static let shared = LightweightPlayerLayerViewStore()
    nonisolated static let canvasStillCaptureTimeout: Duration = .milliseconds(750)

    private var retainedView: LightweightPlayerLayerView?
    private var liveHostCount = 0
    private var mountedHostCount = 0
    private var reuseCount = 0
    private var pendingDetach = false
    private var canvasStillCaptureGeneration = 0
    private weak var cachedStillItem: AVPlayerItem?
    private var cachedStillSession = ""
    private let stillImages: NSCache<NSString, CGImage> = {
        let images = NSCache<NSString, CGImage>()
        images.countLimit = 4
        images.totalCostLimit = 16 * 1024 * 1024
        return images
    }()
    private var canvasStillImageGenerator: AVAssetImageGenerator?
    private var canvasStillFrameIdentity: String?
    private var canvasStillPresentationDisplayLink: CADisplayLink?
    private var canvasPreviewSequence = 0
    private var canvasPreviewDiagnostics = LightweightCanvasPreviewDiagnosticRing()

    /// Owner 2026-11-27 (LAYJMP1127, recording 08-20-19): after resizing the
    /// video in edit mode and returning to the main screen, the video kept the
    /// edit-mode size, pinned to the top-left of the main player with black
    /// margins, until the next layout change.
    ///
    /// The surface is shared, and SwiftUI builds the incoming host before it
    /// dismantles the outgoing one, so both hosts can update the same view. A
    /// late update from the outgoing host wrote its own render target rect
    /// over the incoming host's. The newest live host now owns the surface:
    /// updates from older hosts are recorded but not applied, and when the
    /// owner leaves first, the remaining host's last request is applied at
    /// once.
    private final class HostEntry {
        weak var host: AnyObject?
        var player: AVPlayer?
        var displaySettings: VideoCanvasDisplaySettings?
        var renderTargetRect: CGRect?

        init(host: AnyObject) {
            self.host = host
        }
    }

    private var hostEntries: [HostEntry] = []

    private var ownerEntry: HostEntry? {
        hostEntries.last
    }

    func acquire(for player: AVPlayer, host: AnyObject? = nil) -> LightweightPlayerLayerView {
        if let host {
            hostEntries.removeAll { $0.host == nil || $0.host === host }
            hostEntries.append(HostEntry(host: host))
        }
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

    /// Records a host's request and applies it only when that host owns the
    /// surface.
    func update(
        _ view: LightweightPlayerLayerView,
        from host: AnyObject,
        player: AVPlayer,
        displaySettings: VideoCanvasDisplaySettings,
        renderTargetRect: CGRect?
    ) {
        hostEntries.removeAll { $0.host == nil }
        guard let entry = hostEntries.first(where: { $0.host === host }) else {
            // Not tracked (never acquired through a host): keep the old
            // direct behavior.
            Self.apply(
                to: view,
                player: player,
                displaySettings: displaySettings,
                renderTargetRect: renderTargetRect
            )
            return
        }
        entry.player = player
        entry.displaySettings = displaySettings
        entry.renderTargetRect = renderTargetRect
        guard entry === ownerEntry else {
            log(phase: "stale_host_update_ignored", reused: view === retainedView, view: view)
            return
        }
        Self.apply(
            to: view,
            player: player,
            displaySettings: displaySettings,
            renderTargetRect: renderTargetRect
        )
    }

    private static func apply(
        to view: LightweightPlayerLayerView,
        player: AVPlayer,
        displaySettings: VideoCanvasDisplaySettings,
        renderTargetRect: CGRect?
    ) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
        view.apply(displaySettings, renderTargetRect: renderTargetRect)
    }

    func release(_ view: LightweightPlayerLayerView, host: AnyObject? = nil) {
        if let host {
            let wasOwner = ownerEntry?.host === host
            hostEntries.removeAll { $0.host == nil || $0.host === host }
            if wasOwner,
               view === retainedView,
               let owner = ownerEntry,
               let player = owner.player,
               let displaySettings = owner.displaySettings {
                Self.apply(
                    to: view,
                    player: player,
                    displaySettings: displaySettings,
                    renderTargetRect: owner.renderTargetRect
                )
                log(phase: "owner_released_remaining_host_applied", reused: true, view: view)
            }
        }
        liveHostCount = max(0, liveHostCount - 1)
        log(phase: "released", reused: view === retainedView, view: view)
        guard liveHostCount == 0, view === retainedView else { return }
        pendingDetach = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingDetach, self.liveHostCount == 0 else {
                return
            }
            self.pendingDetach = false
            self.discardRetainedCanvasStillFrame()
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
        let inputUptime = ProcessInfo.processInfo.systemUptime
        guard liveHostCount > 0, let retainedView else {
            recordCanvasPreview(
                applied: false,
                surface: "none",
                displaySettings: displaySettings,
                renderTargetRect: renderTargetRect,
                modelFrame: .null,
                presentationFrame: nil,
                inputUptime: inputUptime
            )
            return false
        }
        retainedView.apply(
            displaySettings,
            renderTargetRect: renderTargetRect
        )
        recordCanvasPreview(
            applied: true,
            surface: "player",
            displaySettings: displaySettings,
            renderTargetRect: renderTargetRect,
            modelFrame: retainedView.playerLayer.frame,
            presentationFrame: nil,
            inputUptime: inputUptime
        )
        return true
    }

    /// Captures the player's currently presented project time once when canvas
    /// adjustment begins. The generated image is limited to the mounted widget
    /// resolution; no decode or allocation occurs in the gesture hot path.
    func beginRetainedCanvasStillFrame(
        frameIndex: Int,
        fps: Double,
        sessionIdentity: String,
        onReady: @escaping (Bool) -> Void
    ) {
        cancelRetainedCanvasStillFrameCapture()
        canvasPreviewDiagnostics.removeAll()
        guard liveHostCount > 0,
              let retainedView,
              let player = retainedView.playerLayer.player,
              let item = player.currentItem,
              retainedView.bounds.width > 0,
              retainedView.bounds.height > 0 else {
            logCanvasStillCapture(
                status: "fallback",
                reason: "mounted_player_unavailable",
                frameIndex: frameIndex
            )
            onReady(false)
            return
        }

        let requestedTime = player.currentTime()
        guard requestedTime.isNumeric, fps.isFinite, fps > 0 else {
            logCanvasStillCapture(
                status: "fallback",
                reason: "player_time_unavailable",
                frameIndex: frameIndex
            )
            onReady(false)
            return
        }
        let playerFrame = FrameClockSync.frame(for: requestedTime, fps: fps)
        guard playerFrame == frameIndex else {
            AutomationLogger.shared.log(
                "video_canvas_still_frame_capture",
                fields: [
                    "frame": .int(frameIndex),
                    "player_frame": .int(playerFrame),
                    "reason": .string("player_frame_mismatch"),
                    "status": .string("fallback")
                ]
            )
            onReady(false)
            return
        }

        canvasStillCaptureGeneration &+= 1
        let generation = canvasStillCaptureGeneration
        let expectedVideoComposition = item.videoComposition
        let identity = [
            String(sessionIdentity.hashValue),
            String(ObjectIdentifier(player).hashValue),
            String(ObjectIdentifier(item).hashValue),
            expectedVideoComposition.map {
                String(ObjectIdentifier($0).hashValue)
            } ?? "no-video-composition",
            String(frameIndex)
        ].joined(separator: ":")
        canvasStillFrameIdentity = identity

        let generator = AVAssetImageGenerator(asset: item.asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        if let videoComposition = item.videoComposition {
            generator.videoComposition = videoComposition
        }
        let displayScale = max(1, retainedView.window?.screen.scale ?? UIScreen.main.scale)
        let previewPointSize = CGSize(
            width: max(retainedView.bounds.width, retainedView.playerLayer.bounds.width),
            height: max(retainedView.bounds.height, retainedView.playerLayer.bounds.height)
        )
        generator.maximumSize = CGSize(
            width: max(1, previewPointSize.width * displayScale),
            height: max(1, previewPointSize.height * displayScale)
        )
        if cachedStillItem !== item || cachedStillSession != sessionIdentity || expectedVideoComposition != nil {
            stillImages.removeAllObjects()
            cachedStillItem = item
            cachedStillSession = sessionIdentity
        }
        let cacheKey: NSString?
        if expectedVideoComposition == nil, let asset = item.asset as? AVURLAsset,
           asset.url.isFileURL, asset.url.pathExtension.lowercased() != "m3u8" {
            let size = generator.maximumSize
            cacheKey = "\(requestedTime.epoch):\(requestedTime.value):\(requestedTime.timescale):\(size.width):\(size.height)" as NSString
        } else {
            cacheKey = nil
        }
        startCanvasStillPresentationSampling()
        if let cacheKey, let image = stillImages.object(forKey: cacheKey) {
            retainedView.installCanvasStillFrame(image, identity: identity)
            onReady(true)
            return
        }
        canvasStillImageGenerator = generator
        let startedAt = ProcessInfo.processInfo.systemUptime
        generator.generateCGImagesAsynchronously(
            forTimes: [NSValue(time: requestedTime)]
        ) { [weak self, weak retainedView] _, image, _, result, error in
            Task { @MainActor in
                guard let self,
                      generation == self.canvasStillCaptureGeneration,
                      identity == self.canvasStillFrameIdentity,
                      let retainedView,
                      retainedView === self.retainedView,
                      retainedView.playerLayer.player === player,
                      player.currentItem === item,
                      item.videoComposition === expectedVideoComposition else {
                    return
                }
                self.canvasStillImageGenerator = nil
                guard result == .succeeded,
                      let image,
                      self.liveHostCount > 0 else {
                    self.canvasStillFrameIdentity = nil
                    self.stopCanvasStillPresentationSampling()
                    self.logCanvasStillCapture(
                        status: "fallback",
                        reason: error.map { String(describing: $0) }
                            ?? "image_generation_failed",
                        frameIndex: frameIndex
                    )
                    onReady(false)
                    return
                }

                if let cacheKey {
                    let cost = image.bytesPerRow * image.height
                    if cost <= self.stillImages.totalCostLimit {
                        self.stillImages.setObject(image, forKey: cacheKey, cost: cost)
                    }
                }
                retainedView.installCanvasStillFrame(image, identity: identity)
                AutomationLogger.shared.log(
                    "video_canvas_still_frame_capture",
                    fields: [
                        "capture_milliseconds": .double(
                            (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
                        ),
                        "frame": .int(frameIndex),
                        "pixel_height": .int(image.height),
                        "pixel_width": .int(image.width),
                        "status": .string("ready")
                    ]
                )
                onReady(true)
            }
        }
        Task { @MainActor [weak self, weak generator] in
            try? await Task.sleep(for: Self.canvasStillCaptureTimeout)
            guard let self,
                  let generator,
                  generation == self.canvasStillCaptureGeneration,
                  identity == self.canvasStillFrameIdentity,
                  let activeGenerator = self.canvasStillImageGenerator,
                  activeGenerator === generator else {
                return
            }
            self.canvasStillCaptureGeneration &+= 1
            activeGenerator.cancelAllCGImageGeneration()
            self.canvasStillImageGenerator = nil
            self.canvasStillFrameIdentity = nil
            self.stopCanvasStillPresentationSampling()
            self.logCanvasStillCapture(
                status: "fallback",
                reason: "capture_timeout",
                frameIndex: frameIndex
            )
            onReady(false)
        }
    }

    /// Applies only the retained still layer. The real AVPlayerLayer remains at
    /// its committed geometry behind it until release.
    @discardableResult
    func applyRetainedCanvasStillPreview(
        displaySettings: VideoCanvasDisplaySettings,
        renderTargetRect: CGRect
    ) -> Bool {
        guard liveHostCount > 0,
              let retainedView,
              retainedView.hasCanvasStillFrame else {
            return false
        }
        let inputUptime = ProcessInfo.processInfo.systemUptime
        retainedView.applyCanvasStillPreview(renderTargetRect: renderTargetRect)
        recordCanvasPreview(
            applied: true,
            surface: "still",
            displaySettings: displaySettings,
            renderTargetRect: renderTargetRect,
            modelFrame: retainedView.canvasStillModelFrame,
            presentationFrame: nil,
            inputUptime: inputUptime
        )
        return true
    }

    /// Moves the real player to the final geometry before removing the still,
    /// preventing a release flash or one-frame position jump.
    func finishRetainedCanvasStillFrame(
        displaySettings: VideoCanvasDisplaySettings,
        renderTargetRect: CGRect
    ) {
        cancelRetainedCanvasStillFrameCapture()
        guard let retainedView else { return }
        retainedView.apply(displaySettings, renderTargetRect: renderTargetRect)
        retainedView.removeCanvasStillFrame()
        stopCanvasStillPresentationSampling()
        canvasStillFrameIdentity = nil
    }

    func discardRetainedCanvasStillFrame() {
        cancelRetainedCanvasStillFrameCapture()
        retainedView?.removeCanvasStillFrame()
        stopCanvasStillPresentationSampling()
        canvasStillFrameIdentity = nil
    }

    var canvasPreviewDiagnosticSamples: [LightweightCanvasPreviewDiagnosticSample] {
        canvasPreviewDiagnostics.values
    }

    /// Total hosts mounted, and how many of those reused the retained surface.
    /// A mode transition must raise both by the same amount.
    var diagnosticCounts: (mounted: Int, reused: Int, live: Int) {
        (mountedHostCount, reuseCount, liveHostCount)
    }

    private func cancelRetainedCanvasStillFrameCapture() {
        canvasStillCaptureGeneration &+= 1
        canvasStillImageGenerator?.cancelAllCGImageGeneration()
        canvasStillImageGenerator = nil
    }

    private func startCanvasStillPresentationSampling() {
        stopCanvasStillPresentationSampling()
        let displayLink = CADisplayLink(
            target: self,
            selector: #selector(sampleCanvasStillPresentation(_:))
        )
        displayLink.add(to: .main, forMode: .common)
        canvasStillPresentationDisplayLink = displayLink
    }

    private func stopCanvasStillPresentationSampling() {
        canvasStillPresentationDisplayLink?.invalidate()
        canvasStillPresentationDisplayLink = nil
    }

    @objc private func sampleCanvasStillPresentation(_ displayLink: CADisplayLink) {
        guard let retainedView,
              let sequence = canvasPreviewDiagnostics.latestPendingSequence(),
              let sample = canvasPreviewDiagnostics.sample(for: sequence) else {
            return
        }
        canvasPreviewDiagnostics.markPendingSamplesSuperseded(before: sequence)
        let visibleFrame: CGRect
        if sample.surface == "still", retainedView.hasCanvasStillFrame {
            visibleFrame = retainedView.canvasStillPresentationFrame
                ?? retainedView.canvasStillModelFrame
        } else {
            visibleFrame = retainedView.playerLayer.presentation()?.frame
                ?? retainedView.playerLayer.frame
        }
        guard sample.requestedRenderTargetRect.approximatelyEquals(visibleFrame) else {
            return
        }
        canvasPreviewDiagnostics.markPresented(
            sequence: sequence,
            frame: visibleFrame,
            uptime: displayLink.timestamp
        )
    }

    private func recordCanvasPreview(
        applied: Bool,
        surface: String,
        displaySettings: VideoCanvasDisplaySettings,
        renderTargetRect: CGRect,
        modelFrame: CGRect,
        presentationFrame: CGRect?,
        inputUptime: TimeInterval
    ) {
        canvasPreviewSequence &+= 1
        canvasPreviewDiagnostics.append(LightweightCanvasPreviewDiagnosticSample(
            sequence: canvasPreviewSequence,
            directApplySucceeded: applied,
            surface: surface,
            requestedPosition: displaySettings.effectivePosition,
            requestedScaleX: displaySettings.effectiveScaleX,
            requestedScaleY: displaySettings.effectiveScaleY,
            requestedRenderTargetRect: renderTargetRect.standardized,
            modelFrame: modelFrame,
            presentationFrame: presentationFrame,
            inputUptime: inputUptime,
            firstVisiblePresentationUptime: nil,
            wasSupersededBeforePresentation: false
        ))
    }

    private func logCanvasStillCapture(
        status: String,
        reason: String,
        frameIndex: Int
    ) {
        AutomationLogger.shared.log(
            "video_canvas_still_frame_capture",
            fields: [
                "frame": .int(frameIndex),
                "reason": .string(reason),
                "status": .string(status)
            ]
        )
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
    let canvasStillLayer = CALayer()
    private var renderTargetRect: CGRect?
    private var canvasStillRenderTargetRect: CGRect?
    private(set) var canvasStillFrameIdentity: String?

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

        canvasStillLayer.backgroundColor = UIColor.black.cgColor
        canvasStillLayer.contentsGravity = .resize
        canvasStillLayer.contentsScale = UIScreen.main.scale
        canvasStillLayer.minificationFilter = .linear
        canvasStillLayer.magnificationFilter = .linear
        canvasStillLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        canvasStillLayer.isHidden = true
        layer.addSublayer(canvasStillLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updatePlayerLayerGeometry()
        updateCanvasStillLayerGeometry()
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
            // CANVENC1201: the stored canvas fraction, in this host's points
            // (the host is framed to the canvas guide).
            let position = VideoCanvasDisplayLayout.positionOffset(
                settings: displaySettings,
                frameSize: bounds.size
            )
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

    var hasCanvasStillFrame: Bool {
        canvasStillFrameIdentity != nil
            && canvasStillLayer.contents != nil
            && !canvasStillLayer.isHidden
    }

    var canvasStillModelFrame: CGRect {
        canvasStillLayer.frame
    }

    var canvasStillPresentationFrame: CGRect? {
        canvasStillLayer.presentation()?.frame
    }

    func installCanvasStillFrame(_ image: CGImage, identity: String) {
        canvasStillFrameIdentity = identity
        canvasStillRenderTargetRect = playerLayer.frame.standardized
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvasStillLayer.contents = image
        canvasStillLayer.isHidden = false
        updateCanvasStillLayerGeometry()
        CATransaction.commit()
    }

    func applyCanvasStillPreview(renderTargetRect: CGRect) {
        let standardizedTarget = renderTargetRect.standardized
        guard standardizedTarget.width.isFinite,
              standardizedTarget.height.isFinite,
              standardizedTarget.width > 0,
              standardizedTarget.height > 0,
              hasCanvasStillFrame else {
            return
        }
        canvasStillRenderTargetRect = standardizedTarget
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        updateCanvasStillLayerGeometry()
        CATransaction.commit()
    }

    func removeCanvasStillFrame() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvasStillLayer.isHidden = true
        canvasStillLayer.contents = nil
        canvasStillLayer.setAffineTransform(.identity)
        CATransaction.commit()
        canvasStillRenderTargetRect = nil
        canvasStillFrameIdentity = nil
    }

    private func updateCanvasStillLayerGeometry() {
        guard hasCanvasStillFrame,
              let targetRect = canvasStillRenderTargetRect else {
            return
        }
        canvasStillLayer.bounds = CGRect(origin: .zero, size: targetRect.size)
        canvasStillLayer.position = CGPoint(x: targetRect.midX, y: targetRect.midY)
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

private extension CGRect {
    func approximatelyEquals(_ other: CGRect, tolerance: CGFloat = 0.5) -> Bool {
        abs(minX - other.minX) <= tolerance
            && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance
            && abs(height - other.height) <= tolerance
    }
}
