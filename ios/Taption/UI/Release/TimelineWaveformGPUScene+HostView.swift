import Foundation
import Metal
import QuartzCore
import SwiftUI
import TaptionCoreEngine
import UIKit

@MainActor
struct TimelineWaveformGPUSceneHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let configuration: TimelineWaveformGPUSceneConfiguration
    let initialScene: TimelineSceneSnapshot
    let initialFrameInput: TimelineFrameInput
    let onReadinessChanged: (Bool) -> Void

    func makeUIView(context: Context) -> TimelineWaveformGPUSceneUIView {
        let view = TimelineWaveformGPUSceneUIView()
        view.isUserInteractionEnabled = false
        view.onReadinessChanged = onReadinessChanged
        view.configure(configuration)
        view.seed(
            scene: initialScene,
            frameInput: initialFrameInput
        )
        TimelinePinchSurfaceCoordinator.shared.registerGeometrySurface(view)
        renderClock.setSceneConsumer(owner: view) { [weak view] scene, packet in
            view?.apply(scene: scene, packet: packet)
        }
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            view.dismantle()
            TimelinePinchSurfaceCoordinator.shared
                .unregisterGeometrySurface(view)
            renderClock.removeSceneConsumer(owner: view)
        }
        renderClock.updateSceneSnapshot(initialScene)
        // A brand-new canvas clock has no time at all, so the first mounting
        // surface may install one. If an anchor already exists this degrades to
        // geometry only — see `updateUIView`.
        renderClock.seedViewport(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            fallbackTime: initialFrameInput.playheadTime,
            // The seed's time and frame are the same two-domain pair the live
            // bus carries, so the seed installs the exact frame as well.
            fallbackFrame: initialFrameInput.playheadFrame,
            isPlaying: initialFrameInput.isPlaying
        )
        renderClock.requestSettlingTick()
        TimelineWaveformGPUSceneUIView.noteHostMounted()
        return view
    }

    func updateUIView(
        _ view: TimelineWaveformGPUSceneUIView,
        context: Context
    ) {
        view.onReadinessChanged = onReadinessChanged
        view.configure(configuration)
        renderClock.updateSceneSnapshot(initialScene)
        // IMPORTANT!! `initialFrameInput.playheadTime` is the canvas's
        // *committed* model time (`videoState.currentTime`), which by design
        // does not advance during a preview-only drag. This representable is
        // mounted only on the waveform canvas, so writing that time back into
        // the shared canvas clock rewound `waveform_panel`,
        // `waveform_clip_overlay`, this Metal surface and the clip vector
        // surface to the pre-drag frame after every live publish — build 660
        // field records show both waveform lanes pinned to 47983 and then to 0
        // for two whole drags while `subtitle_frame_track` and `video_preview`
        // tracked the gesture, re-synchronizing only at release. Geometry is
        // the only thing this surface owns; the time anchor belongs to the live
        // position publisher. The geometry update ticks the clock once, so the
        // Metal surface repaints at the clock's current live frame instead of
        // being seeded with the stale committed one.
        let presentedFromClock = renderClock.updateViewportGeometry(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            isPlaying: initialFrameInput.isPlaying
        )
        // Fail closed: if this clock has no consumers attached (nothing can
        // repaint the surface from the live frame), fall back to the previous
        // exact behavior and seed the committed frame rather than leaving the
        // Metal layer on older contents.
        if !presentedFromClock {
            view.seed(
                scene: initialScene,
                frameInput: initialFrameInput
            )
        }
    }

    static func dismantleUIView(
        _ view: TimelineWaveformGPUSceneUIView,
        coordinator: ()
    ) {
        view.onDismantle?()
        // IMPORTANT!! Do not hand the lane back to "not ready" while a
        // SUCCESSOR host is already mounted. SwiftUI creates the replacement
        // before dismantling the outgoing representable, so publishing `false`
        // here demoted a host that was already presenting and re-armed the
        // legacy path for no reason. Only the last host leaving publishes the
        // loss.
        if TimelineWaveformGPUSceneUIView.noteHostDismantled() {
            view.notifyReadiness(false)
        }
    }
}

@MainActor
final class TimelineWaveformGPUSceneUIView: UIView,
    TimelinePinchGeometrySurfaceParticipant {
    private struct ResidentLevel {
        let decimation: Int
        let peakCount: Int
        let buffer: MTLBuffer
    }

    private struct WaveformUniforms {
        var viewportTransform: SIMD4<Float>
        var sourceGeometry: SIMD4<Float>
        var response: SIMD4<Float>
        var clipRange: SIMD4<Float>
        var inactiveColor: SIMD4<Float>
        var activeColor: SIMD4<Float>
        var alphaCurve: SIMD4<Float>
        var drawRange: SIMD4<UInt32>
    }

    private struct SpeechUniforms {
        var viewportTransform: SIMD4<Float>
        var verticalAndMode: SIMD4<Float>
        var color: SIMD4<Float>
    }

    override class var layerClass: AnyClass {
        CAMetalLayer.self
    }

    private var metalLayer: CAMetalLayer {
        layer as! CAMetalLayer
    }

    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private let waveformPipeline: MTLRenderPipelineState?
    private let speechPipeline: MTLRenderPipelineState?
    private lazy var drawableAcquirer =
        TimelineWaveformGPUSceneDrawableAcquirer(layer: metalLayer)
    private var isDrawableAcquisitionPending = false
    private var lastUnavailableDrawableRetryGeneration: UInt64?
    private let bufferQueue = DispatchQueue(
        label: "com.taption.timeline-waveform-gpu-buffer",
        qos: .userInitiated
    )
    private var configuration:
        TimelineWaveformGPUSceneConfiguration?
    private var residentLevels: [ResidentLevel] = []
    private var residentWaveformCache: WaveformLowResolutionCache?
    private var speechRangeBuffer: MTLBuffer?
    private var speechRangeCount = 0
    #if DEBUG
    var preparedSpeechRangeCountForTests: Int { speechRangeCount }
    var speechBufferPreparationGenerationForTests: UInt64 { pendingBufferGeneration }
    var isSpeechOverlayVisibleForTests: Bool {
        configuration?.showsSpeechRanges == true && speechRangeCount > 0
    }
    var canPrepareSpeechRangesForTests: Bool {
        speechPipeline != nil && commandQueue != nil && device != nil
    }
    #endif
    private var preparedWaveformRevision: UInt64?
    private var preparingWaveformRevision: UInt64?
    private var preparedMetalCacheByteLimit: Int?
    private var preparingMetalCacheByteLimit: Int?
    private var presentedWaveformRevision: UInt64?
    private var pendingPresentedWaveformRevision: UInt64?
    private var pendingBufferGeneration: UInt64 = 0
    private var lastScene: TimelineSceneSnapshot?
    private var lastPacket: TimelinePresentationPacket?
    /// The most recent geometry-only packet while two fingers remain down.
    ///
    /// `lastPacket` is deliberately the committed render-clock packet.  A
    /// drawable can become available asynchronously after one or more pinch
    /// callbacks, though, and replaying `lastPacket` there redraws the
    /// pre-pinch width until release commits `zoomState`.  Keep the newest
    /// transient packet separately so every deferred drawable submission uses
    /// the geometry that was visible when the input callback returned.
    private var latestPinchPresentation: (
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket
    )?
    private var isReady = false
    private var isReadinessSubmissionPending = false
    private var submittedFrameCount: UInt64 = 0
    private var lastSubmittedGeneration: UInt64 = 0
    private let presentMode = TimelineWaveformGPUScenePresentModePolicy.resolved
    private let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
    private let presentationOwnerID = UUID().uuidString
    private var configurationGeneration: UInt64 = 0
    private var lastSubmittedKey: TimelineWaveformGPUSceneSubmissionKey?
    private var lastThresholdLogTime: CFTimeInterval = 0
    private var suppressedThresholdSampleCount: UInt64 = 0
    private var metalLayerVisibleSince: CFTimeInterval = 0
    private var isPinchActive = false
    private var pinchBaseContentWidth: CGFloat?
    private var activeScaleX: CGFloat = 1
    private var activeProjectFrame = -1
    /// During a paused non-pinch interaction, the retained Canvas underneath
    /// this layer is the visible waveform. It shares the exact Core Animation
    /// transaction used by the ruler, clip and subtitle lanes, while this
    /// immediate-present Metal layer cannot.
    private var isInteractionFallbackActive = false
    /// One record per hand-off in the measurement arm, so the kill-switch lane
    /// cannot turn a gesture into per-frame logging.
    private var interactionFallbackReportedStaleRetainedPage = false
    private var interactionFallbackBeganAt: CFTimeInterval?
    private var pendingInteractionFallbackExitGeneration: UInt64?
    private var pendingInteractionFallbackExitProjectFrame: Int?
    private var interactionFallbackExitTask: Task<Void, Never>?
    private(set) var lastVisiblePeakCount = 0
    var onReadinessChanged: ((Bool) -> Void)?
    var onDismantle: (() -> Void)?

    override init(frame: CGRect) {
        let resolvedDevice = MTLCreateSystemDefaultDevice()
        device = resolvedDevice
        commandQueue = resolvedDevice?.makeCommandQueue()
        if let resolvedDevice,
           let library = resolvedDevice.makeDefaultLibrary(),
           let fragment = library.makeFunction(
                name: "timelineGPUColorFragment"
           ) {
            waveformPipeline = Self.makePipeline(
                device: resolvedDevice,
                vertex: library.makeFunction(
                    name: "timelineGPUWaveformVertex"
                ),
                fragment: fragment
            )
            speechPipeline = Self.makePipeline(
                device: resolvedDevice,
                vertex: library.makeFunction(
                    name: "timelineGPUSpeechRangeVertex"
                ),
                fragment: fragment
            )
        } else {
            waveformPipeline = nil
            speechPipeline = nil
        }
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = true
        layer.masksToBounds = true
        metalLayer.device = resolvedDevice
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.maximumDrawableCount =
            TimelineWaveformGPUSceneSubmissionPolicy.maximumDrawableCount
        // Fail-closed: a starved pool must return nil to an instrumented caller
        // instead of blocking the main actor forever.
        metalLayer.allowsNextDrawableTimeout = true
        // IMPORTANT!! The presentation contract and the present call site are
        // one decision. `presentsWithTransaction` is therefore driven by the
        // same mode that selects `drawable.present()` vs
        // `MTLCommandBuffer.present(_:)` in `render(scene:packet:)`; the two
        // must never be mixed (Apple: the command-buffer convenience method
        // bypasses the Core Animation transaction handshake).
        metalLayer.presentsWithTransaction = presentMode.presentsWithTransaction
        metalLayer.isOpaque = true
        metalLayer.isHidden = true
        metalLayer.actions = [
            "bounds": NSNull(),
            "contents": NSNull(),
            "contentsScale": NSNull(),
            "drawableSize": NSNull(),
            "position": NSNull(),
            "transform": NSNull()
        ]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = max(
            1,
            configuration?.displayScale ?? window?.screen.scale ?? 1
        )
        metalLayer.contentsScale = scale
        let size = CGSize(
            width: max(1, bounds.width * scale),
            height: max(1, bounds.height * scale)
        )
        if metalLayer.drawableSize != size {
            metalLayer.drawableSize = size
        }
        renderLastPresentation()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // A window/scene change can invalidate the presented drawable contents,
        // so the next render must redraw even when every packet value matches.
        lastSubmittedKey = nil
        renderLastPresentation()
    }

    func configure(
        _ configuration: TimelineWaveformGPUSceneConfiguration
    ) {
        let metalCacheByteLimit =
            AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .metalWaveform
            )
        let waveformChanged =
            preparedWaveformRevision != configuration.waveformRevision
        let cacheBudgetChanged =
            preparedMetalCacheByteLimit != metalCacheByteLimit
        let visualChanged = self.configuration != configuration
        let speechChanged = visualChanged
            && self.configuration?.speechRanges != configuration.speechRanges
        self.configuration = configuration
        if visualChanged || waveformChanged || cacheBudgetChanged {
            // Any accepted configuration change invalidates the duplicate
            // submission key, so dedup can never hold a stale surface.
            configurationGeneration &+= 1
        }
        guard waveformPipeline != nil,
              speechPipeline != nil,
              commandQueue != nil,
              device != nil else {
            notifyReadiness(false)
            return
        }
        if waveformChanged || cacheBudgetChanged || speechChanged {
            if speechChanged || preparingWaveformRevision
                != configuration.waveformRevision
                || preparingMetalCacheByteLimit != metalCacheByteLimit {
                // IMPORTANT!! Keep the previously presented Metal drawable on
                // screen while the replacement resident buffers are prepared.
                // Only the first-ever GPU frame uses the legacy Canvas. A
                // waveform/content revision must never blank or demote the
                // already-proven GPU surface before its successor completes.
                prepareResidentBuffers(
                    configuration,
                    byteLimit: metalCacheByteLimit
                )
            }
        } else if visualChanged {
            renderLastPresentation()
        }
    }

    func seed(
        scene: TimelineSceneSnapshot,
        frameInput: TimelineFrameInput
    ) {
        let packet = TimelinePresentationPacket(
            generation: lastSubmittedGeneration &+ 1,
            scene: scene,
            frameInput: frameInput
        )
        lastScene = scene
        lastPacket = packet
        guard !isPinchActive else { return }
        present(scene: scene, packet: packet)
    }

    func apply(
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket
    ) {
        lastScene = scene
        lastPacket = packet
        if isPinchActive {
            if packet.isPlaying {
                TimelinePinchSurfaceCoordinator.shared
                    .applyPlaybackProjectFrame(packet.projectFrame)
            }
            return
        }
        present(scene: scene, packet: packet)
    }

    func dismantle() {
        interactionFallbackExitTask?.cancel()
        interactionFallbackExitTask = nil
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
    }

    /// Live `TimelineWaveformGPUSceneHostView` count and the total number of
    /// hosts this process has mounted.
    ///
    /// Build-36 evidence made this the first thing to measure: every one of the
    /// 23 surface swaps in session `A028F4BB-…` was `legacy_to_gpu`, and that
    /// mode is reachable only from a host that had never presented — so the
    /// waveform lane was being REMOUNTED 23 times, each remount paying a full
    /// resident-buffer prepare before its first pixel. The counter is what turns
    /// "the waveform disappeared" into a countable event.
    private static var liveHostCount = 0
    private static var mountedHostCount: UInt64 = 0

    static func noteHostMounted() {
        liveHostCount += 1
        mountedHostCount &+= 1
        logHostLifecycle(phase: "mounted")
    }

    /// Returns `true` when the host that just left was the LAST one, i.e. when
    /// the lane genuinely lost its Metal surface.
    @discardableResult
    static func noteHostDismantled() -> Bool {
        liveHostCount = max(0, liveHostCount - 1)
        logHostLifecycle(phase: "dismantled")
        return liveHostCount == 0
    }

    private static func logHostLifecycle(phase: String) {
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_host_lifecycle",
            fields: [
                "phase": .string(phase),
                "live_host_count": .int(liveHostCount),
                "mounted_host_count": .int(Int(clamping: mountedHostCount))
            ]
        )
    }

    func notifyReadiness(_ ready: Bool) {
        guard ready != isReady else { return }
        isReady = ready
        // IMPORTANT!! Losing the Metal surface is a HAND-OFF, not a blank. The
        // retained Canvas page stays resident underneath for exactly this
        // window (`TimelineWaveformGPUScenePlan.shouldKeepLegacyWaveformResident`
        // is unconditional while peaks exist), so the presenting owner here is
        // the fallback Canvas — `.none` is reserved for the state where neither
        // owner can paint, which is what the owner sees as "웨이브폼 사라짐".
        //
        // Build-36 evidence: all 23 `timeline_gpu_waveform_surface_swap` rows in
        // session `A028F4BB-…` are `legacy_to_gpu`, i.e. 23 FRESH hosts, each
        // preceded by a `gpu_scene_not_ready` row that reported renderer=none
        // for 0.5-1.5 s even though the Canvas was resident the whole time.
        let canPresentRetainedCanvas =
            !(configuration?.cache.isEmpty ?? true)
        WaveformSurfaceStateLedger.shared.recordRenderer(
            ready
                ? .metal
                : (canPresentRetainedCanvas ? .fallbackCanvas : .none),
            reason: ready ? "gpu_scene_ready" : "gpu_scene_not_ready",
            projectFrame: lastPacket?.projectFrame
        )
        onReadinessChanged?(ready)
    }

    var timelinePinchGeometrySurfaceRole: String {
        "waveform_metal_geometry"
    }

    var timelinePinchVisibleNodeCount: Int {
        lastVisiblePeakCount
    }

    var timelinePinchFixedTextNodeCount: Int { 0 }
    var timelinePinchFixedArrowNodeCount: Int { 0 }
    var timelinePinchFixedDeleteNodeCount: Int { 0 }

    var timelinePinchGeometryProjectFrame: Int {
        activeProjectFrame
    }

    var timelinePinchGeometryScaleX: CGFloat {
        activeScaleX
    }

    func beginTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        if !isPinchActive {
            WaveformPresentedFrameTelemetryLedger.shared.recordGestureState(
                active: true,
                pinchActive: true
            )
            pinchBaseContentWidth = lastPacket?.contentWidth
            latestPinchPresentation = nil
            restoreMetalForPinchIfNeeded()
        }
        isPinchActive = true
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
    }

    func applyTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        activeScaleX =
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        activeProjectFrame = max(0, projectFrame)
        guard let scene = lastScene,
              let packet = lastPacket else {
            return
        }
        let contentWidth = max(
            packet.viewportWidth,
            (pinchBaseContentWidth ?? packet.contentWidth) * activeScaleX
        )
        // IMPORTANT!! The pinch owns this geometry: it just replaced
        // `contentWidth`, and no clock tick sampled an offset for that width.
        // It therefore projects the offset for the pinch's own project frame
        // instead of handing the previous width's offset to the packet and
        // relying on the initializer to re-derive one. The packet now adopts
        // the offset it is given (owner contract 8, one offset per tick), so
        // that reliance would have pinned the surface to the pre-zoom offset.
        // This is the same projection the initializer used to perform, so the
        // published pinch offset is unchanged pixel for pixel.
        let contentOffsetX =
            TimelinePresentationPacket.fixedCenterContentOffsetX(
                frame: activeProjectFrame,
                contentWidth: contentWidth,
                totalFrames: scene.totalFrames,
                viewportWidth: packet.viewportWidth
            )
        let frameInput = TimelineFrameInput(
            playheadTime: packet.playheadTime,
            playheadFrame: activeProjectFrame,
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: packet.viewportWidth,
            isPlaying: packet.isPlaying
        )
        let pinchPacket = TimelinePresentationPacket(
            generation: packet.generation,
            scene: scene,
            frameInput: frameInput
        )
        latestPinchPresentation = (scene: scene, packet: pinchPacket)
        render(scene: scene, packet: pinchPacket)
    }

    func finishTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
    }

    func resetTimelinePinchGeometry() {
        isPinchActive = false
        latestPinchPresentation = nil
        pinchBaseContentWidth = nil
        activeScaleX = 1
        activeProjectFrame = -1
        WaveformPresentedFrameTelemetryLedger.shared.recordGestureState(
            active: WaveformRetainedPageSettleHold
                .isRetainedPageHoldActive(),
            pinchActive: false
        )
        // IMPORTANT!! The resident waveform never disappears at release.
        // The latest settled packet replaces the pinch transform in place.
        renderLastPresentation()
    }

    private func prepareResidentBuffers(
        _ configuration: TimelineWaveformGPUSceneConfiguration,
        byteLimit: Int
    ) {
        guard let device else { return }
        pendingBufferGeneration &+= 1
        let generation = pendingBufferGeneration
        let levels = configuration.cache.levels
        let speechFractions = Self.normalizedSpeechFractions(
            configuration.speechRanges,
            duration: configuration.cache.descriptor.duration
        )
        let revision = configuration.waveformRevision
        preparingWaveformRevision = revision
        preparingMetalCacheByteLimit = byteLimit
        bufferQueue.async { [weak self] in
            var remainingBytes = max(0, byteLimit)
            let speechBuffer: MTLBuffer? = speechFractions.isEmpty
                ? nil
                : speechFractions.withUnsafeBytes { bytes in
                    guard bytes.count <= remainingBytes,
                          let baseAddress = bytes.baseAddress,
                          let buffer = device.makeBuffer(
                            bytes: baseAddress,
                            length: bytes.count,
                            options: .storageModeShared
                          ),
                          buffer.allocatedSize <= remainingBytes else {
                        return nil
                    }
                    remainingBytes -= buffer.allocatedSize
                    return buffer
                }
            let hasCompleteSpeechSurface =
                speechFractions.isEmpty || speechBuffer != nil
            let selectedIndices = hasCompleteSpeechSurface
                ? AdaptiveCacheByteAllocationPolicy.retainedLODIndices(
                    byteCounts: levels.map {
                        $0.peaks.count * MemoryLayout<Float>.stride
                    },
                    byteLimit: remainingBytes
                )
                : []
            var residentPairs: [(
                index: Int,
                level: WaveformCacheLevel,
                resident: ResidentLevel
            )] = []
            residentPairs.reserveCapacity(selectedIndices.count)
            // Allocate coarse levels first so alignment overhead can never
            // strand the cache without a drawable waveform LOD.
            for index in selectedIndices.reversed() {
                let level = levels[index]
                guard !level.peaks.isEmpty,
                      let buffer = device.makeBuffer(
                        bytes: level.peaks,
                        length:
                            level.peaks.count
                            * MemoryLayout<Float>.stride,
                        options: .storageModeShared
                      ),
                      buffer.allocatedSize <= remainingBytes else {
                    continue
                }
                remainingBytes -= buffer.allocatedSize
                buffer.label =
                    "Timeline waveform d\(max(1, level.decimation))"
                residentPairs.append((
                    index: index,
                    level: level,
                    resident: ResidentLevel(
                        decimation: max(1, level.decimation),
                        peakCount: level.peakCount,
                        buffer: buffer
                    )
                ))
            }
            residentPairs.sort { $0.index < $1.index }
            let residentLevels = residentPairs.map(\.resident)
            let residentCacheLevels = residentPairs.map(\.level)
            let residentWaveformCache = WaveformLowResolutionCache(
                descriptor: configuration.cache.descriptor,
                levels: residentCacheLevels
            )
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      self.pendingBufferGeneration == generation,
                      self.configuration?.waveformRevision == revision else {
                    return
                }
                let currentByteLimit = AdaptiveCacheByteAllocationPolicy
                    .currentByteLimit(for: .metalWaveform)
                guard currentByteLimit == byteLimit else {
                    // The adaptive budget moved while these buffers were being
                    // prepared. Dropping them silently would leave the surface
                    // unprepared until some unrelated `configure`, so prepare
                    // again at the limit that is current now.
                    if let configuration = self.configuration {
                        self.prepareResidentBuffers(
                            configuration,
                            byteLimit: currentByteLimit
                        )
                    }
                    return
                }
                self.residentLevels = residentLevels
                self.residentWaveformCache = residentWaveformCache
                self.speechRangeBuffer = speechBuffer
                self.speechRangeCount = hasCompleteSpeechSurface
                    ? speechFractions.count
                    : 0
                self.preparedWaveformRevision = revision
                self.preparingWaveformRevision = nil
                self.preparedMetalCacheByteLimit = byteLimit
                self.preparingMetalCacheByteLimit = nil
                // New resident buffers always redraw, even when every packet
                // value is unchanged.
                self.lastSubmittedKey = nil
                if residentLevels.isEmpty {
                    self.setMetalLayerHidden(true)
                    self.notifyReadiness(false)
                }
                self.renderLastPresentation()
            }
        }
    }

    @discardableResult
    private func renderLastPresentation()
        -> TimelineWaveformGPUSceneRenderExitReason? {
        guard let lastScene, let lastPacket else { return nil }
        if isPinchActive {
            if let latestPinchPresentation {
                return render(
                    scene: latestPinchPresentation.scene,
                    packet: latestPinchPresentation.packet
                )
            }
            applyTimelinePinchGeometry(
                scaleX: activeScaleX,
                projectFrame: activeProjectFrame >= 0
                    ? activeProjectFrame
                    : lastPacket.projectFrame
            )
            return nil
        }
        return present(scene: lastScene, packet: lastPacket)
    }

    /// A drawable acquisition completes off the input callback.  During a
    /// pinch its completion must render the most recent transient geometry,
    /// not the last committed zoom packet; otherwise every coalesced sample
    /// appears frozen until gesture release.
    private func latestPresentationForDrawableAcquisition()
        -> (scene: TimelineSceneSnapshot, packet: TimelinePresentationPacket)? {
        if isPinchActive, let latestPinchPresentation {
            return latestPinchPresentation
        }
        guard let lastScene, let lastPacket else { return nil }
        return (scene: lastScene, packet: lastPacket)
    }

    /// Chooses the visible presentation owner before entering the Metal draw.
    ///
    /// The interaction gate remains active through the terminal touch callback,
    /// so the final packet can arrive before `touchesEnded` clears the gate.
    /// `armInteractionFallbackExitCheck()` waits for that exact lifecycle edge
    /// and replays `lastPacket`; no release publish or guessed delay is needed.
    @discardableResult
    private func present(
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket
    ) -> TimelineWaveformGPUSceneRenderExitReason? {
        // Measured unconditionally so the kill-switch arm still records WHY a
        // hand-off was unsafe instead of only whether it happened.
        let retainedPageIsCurrent =
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    WaveformSurfaceStateLedger.shared.snapshot,
                    presentedContentWidth: packet.contentWidth
                )
        let presentsRetainedCanvas =
            TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive:
                        BackgroundAnalysisInteractionGate.shared
                            .isInteractionActive,
                    isPinchActive: isPinchActive,
                    isGPUSceneReady: isReady,
                    cacheIsEmpty: configuration?.cache.isEmpty ?? true,
                    retainedPagePresentsCurrentGeometry:
                        TimelineWaveformInteractionFallbackPolicy
                            .keepsProvenSurfaceUntilReplaced
                            ? retainedPageIsCurrent
                            : true,
                    allowsRendererChange:
                        TimelineWaveformInteractionFallbackPolicy
                            .resolvedAllowsRendererChange
                )
        if presentsRetainedCanvas {
            beginInteractionFallback(
                packet: packet,
                retainedPageIsCurrent: retainedPageIsCurrent
            )
            return nil
        }
        // IMPORTANT!! Present-until-replaced. A hand-off that is already in
        // flight keeps the Metal layer hidden until a drawable acknowledgement
        // arrives, and none is coming while the gesture continues. If the
        // retained page loses the pixels for this geometry inside that window
        // — a mid-gesture page replacement, a capacity change, or a zoom the
        // page has not been rebuilt for — the lane has NO owner at all. The
        // hidden layer still holds the last complete waveform frame, so it is
        // restored on that exact edge instead of at some later gesture.
        resolveInteractionFallbackForRetainedPage(
            retainedPageIsCurrent: retainedPageIsCurrent,
            packet: packet
        )
        if isInteractionFallbackActive {
            pendingInteractionFallbackExitGeneration = packet.generation
            pendingInteractionFallbackExitProjectFrame = packet.projectFrame
        }
        return render(scene: scene, packet: packet)
    }

    private func presentationContentOffsetX(
        for packet: TimelinePresentationPacket
    ) -> CGFloat {
        // Diagnostic Metal consumes the same canonical packet as every other
        // lane. Drawable latency may delay pixels, but it may never move them.
        packet.contentOffsetX.isFinite ? packet.contentOffsetX : 0
    }

    private func beginInteractionFallback(
        packet: TimelinePresentationPacket,
        retainedPageIsCurrent: Bool
    ) {
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        if !isInteractionFallbackActive {
            isInteractionFallbackActive = true
            interactionFallbackBeganAt = CACurrentMediaTime()
            interactionFallbackReportedStaleRetainedPage = false
            setMetalLayerHidden(true)
            WaveformSurfaceStateLedger.shared.recordRenderer(
                .fallbackCanvas,
                reason: "interaction_gate",
                projectFrame: packet.projectFrame
            )
            AutomationLogger.shared.log(
                "timeline_gpu_waveform_interaction_fallback",
                fields: [
                    "generation": .int(
                        Int(clamping: packet.generation)
                    ),
                    "project_frame": .int(packet.projectFrame),
                    "retained_page_current": .bool(retainedPageIsCurrent),
                    "status": .string("retained_canvas_presented")
                ]
            )
        }
        armInteractionFallbackExitCheck()
    }

    /// The present-until-replaced edge inside a live hand-off.
    ///
    /// With the gate enabled the proven Metal surface comes back the moment the
    /// retained page stops being able to present this geometry. With
    /// `AISS_WAVEFORM_PRESENT_UNTIL_REPLACED=0` the shipping behavior is kept
    /// and the same edge is recorded once per hand-off, which is the
    /// measurement arm for the owner's blank.
    private func resolveInteractionFallbackForRetainedPage(
        retainedPageIsCurrent: Bool,
        packet: TimelinePresentationPacket
    ) {
        guard isInteractionFallbackActive,
              !retainedPageIsCurrent,
              !isPinchActive else {
            return
        }
        let now = CACurrentMediaTime()
        let hiddenMilliseconds =
            interactionFallbackBeganAt.map { (now - $0) * 1_000 } ?? 0
        guard TimelineWaveformInteractionFallbackPolicy
            .keepsProvenSurfaceUntilReplaced else {
            guard !interactionFallbackReportedStaleRetainedPage else { return }
            interactionFallbackReportedStaleRetainedPage = true
            AutomationLogger.shared.log(
                "timeline_gpu_waveform_interaction_fallback",
                fields: [
                    "fallback_duration_ms": .double(hiddenMilliseconds),
                    "project_frame": .int(packet.projectFrame),
                    "retained_page_current": .bool(false),
                    "status": .string("retained_page_not_current_while_hidden")
                ]
            )
            return
        }
        interactionFallbackExitTask?.cancel()
        interactionFallbackExitTask = nil
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        interactionFallbackBeganAt = nil
        interactionFallbackReportedStaleRetainedPage = false
        setMetalLayerHidden(false)
        metalLayerVisibleSince = now
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "retained_page_not_current",
            projectFrame: packet.projectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "fallback_duration_ms": .double(hiddenMilliseconds),
                "project_frame": .int(packet.projectFrame),
                "retained_page_current": .bool(false),
                "status": .string("metal_restored_retained_page_not_current")
            ]
        )
    }

    private func armInteractionFallbackExitCheck() {
        guard interactionFallbackExitTask == nil else { return }
        interactionFallbackExitTask = Task { @MainActor [weak self] in
            await BackgroundAnalysisInteractionGate.shared
                .waitUntilInteractionEnds()
            guard !Task.isCancelled, let self else { return }
            self.interactionFallbackExitTask = nil
            let exitReason = self.renderLastPresentation()
            self.restoreMetalIfInteractionFallbackIsStranded(
                exitReason: exitReason
            )
        }
    }

    /// Fail-closed end of the hand-off.
    ///
    /// The gesture is over and this exit will not be replayed, so no drawable
    /// acknowledgement is coming and `finishInteractionFallbackIfPossible` can
    /// never run. The hidden `metalLayer` still holds the last complete
    /// waveform frame, so restoring it is strictly better than leaving the lane
    /// with no GPU pixels at all for an unbounded time. This is the exact
    /// gesture-end edge, not a timer or a later unrelated event.
    private func restoreMetalIfInteractionFallbackIsStranded(
        exitReason: TimelineWaveformGPUSceneRenderExitReason?
    ) {
        guard isInteractionFallbackActive,
              let exitReason,
              !exitReason.replaysLatestPresentation,
              !BackgroundAnalysisInteractionGate.shared.isInteractionActive,
              !isPinchActive else {
            return
        }
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        let now = CACurrentMediaTime()
        let fallbackDurationMilliseconds =
            interactionFallbackBeganAt.map { (now - $0) * 1_000 } ?? 0
        interactionFallbackBeganAt = nil
        setMetalLayerHidden(false)
        metalLayerVisibleSince = now
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "stranded_exit:\(exitReason.logName)",
            projectFrame: lastPacket?.projectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "exit_reason": .string(exitReason.logName),
                "fallback_duration_ms": .double(
                    fallbackDurationMilliseconds
                ),
                "project_frame": .int(lastPacket?.projectFrame ?? 0),
                "status": .string("metal_restored_after_stranded_exit")
            ]
        )
    }

    private func finishInteractionFallbackIfPossible(
        presentedGeneration: UInt64,
        presentedProjectFrame: Int
    ) {
        guard isInteractionFallbackActive,
              pendingInteractionFallbackExitGeneration
                == presentedGeneration,
              pendingInteractionFallbackExitProjectFrame
                == presentedProjectFrame,
              lastPacket?.generation == presentedGeneration,
              !BackgroundAnalysisInteractionGate.shared
                .isInteractionActive,
              !isPinchActive else {
            return
        }
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        let now = CACurrentMediaTime()
        let fallbackDurationMilliseconds =
            interactionFallbackBeganAt.map { (now - $0) * 1_000 } ?? 0
        interactionFallbackBeganAt = nil
        setMetalLayerHidden(false)
        metalLayerVisibleSince = now
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "latest_drawable_presented",
            projectFrame: presentedProjectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "fallback_duration_ms": .double(
                    fallbackDurationMilliseconds
                ),
                "generation": .int(
                    Int(clamping: presentedGeneration)
                ),
                "project_frame": .int(presentedProjectFrame),
                "status": .string("latest_metal_drawable_presented")
            ]
        )
    }

    /// A two-finger zoom must keep the vector Metal geometry path. If its first
    /// contact follows a non-pinch interaction before that interaction's final
    /// drawable acknowledgement, do not leave the raster Canvas exposed and
    /// scaled by the pinch coordinator.
    private func restoreMetalForPinchIfNeeded() {
        guard isInteractionFallbackActive else { return }
        interactionFallbackExitTask?.cancel()
        interactionFallbackExitTask = nil
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        interactionFallbackBeganAt = nil
        setMetalLayerHidden(false)
        metalLayerVisibleSince = CACurrentMediaTime()
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "pinch",
            projectFrame: lastPacket?.projectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "project_frame": .int(lastPacket?.projectFrame ?? 0),
                "status": .string("metal_restored_for_pinch")
            ]
        )
    }

    private func setMetalLayerHidden(_ hidden: Bool) {
        guard metalLayer.isHidden != hidden else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.isHidden = hidden
        CATransaction.commit()
    }

    @discardableResult
    private func render(
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket,
        acquiredDrawable initialAcquiredDrawable:
            TimelineWaveformGPUSceneDrawableAcquirer.Result? = nil
    ) -> TimelineWaveformGPUSceneRenderExitReason? {
        let renderBeganAt = CACurrentMediaTime()
        _ = telemetry.beginRender()
        var acquiredDrawable = initialAcquiredDrawable
        defer {
            if acquiredDrawable?.drawable != nil {
                // State can change while the display server is supplying the
                // drawable. Any newly-invalid or duplicate request returns its
                // slot explicitly instead of shrinking the pool.
                telemetry.recordDrawableDiscarded()
            }
        }
        guard let configuration else {
            telemetry.recordExit(.notConfigured)
            return .notConfigured
        }
        guard let commandQueue,
              let waveformPipeline,
              let speechPipeline else {
            telemetry.recordExit(.pipelineUnavailable)
            return .pipelineUnavailable
        }
        guard preparedWaveformRevision == configuration.waveformRevision else {
            telemetry.recordExit(.waveformNotResident)
            return .waveformNotResident
        }
        guard !residentLevels.isEmpty else {
            telemetry.recordExit(.residentLevelsEmpty)
            return .residentLevelsEmpty
        }
        guard bounds.width > 0, bounds.height > 0 else {
            telemetry.recordExit(.zeroBounds)
            return .zeroBounds
        }
        let presentationContentOffsetX = presentationContentOffsetX(
            for: packet
        )
        guard let residentWaveformCache,
              let drawPlan = TimelineWaveformGPUScenePlan.drawPlan(
            cache: residentWaveformCache,
            contentOffsetX: presentationContentOffsetX,
            contentWidth: packet.contentWidth,
            viewportWidth: packet.viewportWidth,
            displayScale: configuration.displayScale
        ) else {
            telemetry.recordExit(.drawPlanUnavailable)
            return .drawPlanUnavailable
        }
        guard residentLevels.indices.contains(drawPlan.levelIndex) else {
            telemetry.recordExit(.residentLevelOutOfRange)
            return .residentLevelOutOfRange
        }
        let drawableSize: CGSize
        if let texture = acquiredDrawable?.drawable?.texture {
            drawableSize = CGSize(width: texture.width, height: texture.height)
        } else {
            drawableSize = metalLayer.drawableSize
        }
        let submissionKey = TimelineWaveformGPUSceneSubmissionKey(
            configurationGeneration: configurationGeneration,
            waveformRevision: configuration.waveformRevision,
            documentVersion: packet.documentVersion,
            projectFrame: packet.projectFrame,
            totalFrames: packet.totalFrames,
            contentOffsetX: presentationContentOffsetX,
            contentWidth: packet.contentWidth,
            viewportWidth: packet.viewportWidth,
            drawableWidth: Self.pixelExtent(drawableSize.width),
            drawableHeight: Self.pixelExtent(drawableSize.height),
            drawPlan: drawPlan
        )
        guard submissionKey != lastSubmittedKey else {
            // Identical pixels: layout, configuration and resident-buffer
            // callbacks re-enter this path many times per input frame.
            telemetry.recordExit(.duplicateSubmission)
            // IMPORTANT!! `metalLayer` ALREADY holds exactly these pixels, so
            // an active interaction fallback has nothing left to wait for.
            // Without this, every gesture that ends on the packet it started
            // from (a tap, a micro-drag, a segment drag that lands back on the
            // same project frame) leaves the layer hidden with no drawable
            // acknowledgement ever coming, and the waveform lane stays blank
            // until some later input happens to differ.
            finishInteractionFallbackIfPossible(
                presentedGeneration: packet.generation,
                presentedProjectFrame: packet.projectFrame
            )
            return .duplicateSubmission
        }
        if acquiredDrawable == nil, isDrawableAcquisitionPending {
            // Exactly one render-thread acquisition is allowed at a time. Its
            // completion selects the newest retained presentation, so every
            // intervening input is coalesced without blocking or publishing a
            // stale packet.
            telemetry.recordExit(.drawableAcquisitionPending)
            return .drawableAcquisitionPending
        }
        if acquiredDrawable == nil,
           let denial = telemetry.submissionDenialReason() {
            // IMPORTANT!! Never wait on the drawable pool from a main-actor
            // input callback. The newest packet is replayed from the next
            // completion (GPU queue) or presentation acknowledgement (drawable
            // pool) instead, so the surface still converges without a
            // release-only update. Blocking here would not put the waveform on
            // screen any earlier — the pool is empty precisely because the
            // display has not retired a frame yet — it would only hold the main
            // actor, and with it every other lane of the same input frame.
            switch denial {
            case .inFlightBackpressure:
                telemetry.recordExit(.inFlightBackpressure)
                return .inFlightBackpressure
            default:
                telemetry.recordExit(.presentedDrawableBackpressure)
                return .presentedDrawableBackpressure
            }
        }
        guard acquiredDrawable != nil else {
            isDrawableAcquisitionPending = true
            drawableAcquirer.acquire { [weak self] result in
                guard let self else { return }
                self.isDrawableAcquisitionPending = false
                self.telemetry.recordDrawableWait(
                    milliseconds: result.waitMilliseconds,
                    acquired: result.drawable != nil
                )
                self.emitDrawableStallIfNeeded(
                    drawableWaitMilliseconds: result.waitMilliseconds,
                    didAcquireDrawable: result.drawable != nil,
                    packet: packet
                )
                guard result.drawable != nil else {
                    self.telemetry.recordExit(.drawableUnavailable)
                    // The pending acquisition promised a replay, and a nil
                    // result would otherwise deliver none: a paused waveform
                    // keeps its stale packet until the next input. Retry once
                    // per presentation generation so a persistently empty
                    // pool cannot spin.
                    if let latest = self.latestPresentationForDrawableAcquisition(),
                       self.lastUnavailableDrawableRetryGeneration
                        != latest.packet.generation {
                        self.lastUnavailableDrawableRetryGeneration =
                            latest.packet.generation
                        self.render(
                            scene: latest.scene,
                            packet: latest.packet
                        )
                    }
                    return
                }
                guard let latestPresentation = self
                    .latestPresentationForDrawableAcquisition() else {
                    self.telemetry.recordDrawableDiscarded()
                    return
                }
                self.render(
                    scene: latestPresentation.scene,
                    packet: latestPresentation.packet,
                    acquiredDrawable: result
                )
            }
            // A replay is owed from the acquisition completion above.
            return .drawableAcquisitionPending
        }
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            telemetry.recordExit(.commandBufferUnavailable)
            return .commandBufferUnavailable
        }
        let drawableWaitMilliseconds =
            acquiredDrawable?.waitMilliseconds ?? 0
        guard let drawable = acquiredDrawable?.drawable else {
            telemetry.recordExit(.drawableUnavailable)
            return .drawableUnavailable
        }
        let metalPresentationTrace = WaveformMetalPresentationTrace(
            ownerRole: "waveform_metal_scene",
            ownerID: presentationOwnerID,
            projectFrame: packet.projectFrame,
            presentationGeneration: packet.generation,
            totalFrames: packet.totalFrames,
            logicalContentOffsetX: packet.contentOffsetX,
            contentOffsetX: presentationContentOffsetX,
            contentWidth: packet.contentWidth,
            viewportWidth: packet.viewportWidth,
            anchorPointX: metalLayer.anchorPoint.x,
            anchorPointY: metalLayer.anchorPoint.y,
            drawPlanLevelIndex: drawPlan.levelIndex,
            drawPlanFirstPeakIndex: drawPlan.firstPeakIndex,
            drawPlanPeakCount: drawPlan.peakCount,
            drawPlanDecimation: drawPlan.decimation,
            drawableWidth: drawable.texture.width,
            drawableHeight: drawable.texture.height
        )
        let metalVisibleAtSubmission = !metalLayer.isHidden
        // Ownership moves into the command-buffer presentation path. The
        // deferred discard above now applies only to early exits.
        acquiredDrawable = nil
        let begin = CACurrentMediaTime()
        let residentLevel = residentLevels[drawPlan.levelIndex]
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = drawable.texture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor =
            configuration.backgroundColor.metalClearColor
        guard let encoder = commandBuffer.makeRenderCommandEncoder(
            descriptor: descriptor
        ) else {
            // Return the acquired drawable to the pool on this exit too: the
            // command buffer is committed empty and the last strong reference
            // is dropped as the frame unwinds.
            commandBuffer.commit()
            telemetry.recordDrawableDiscarded()
            telemetry.recordExit(.encoderUnavailable)
            return .encoderUnavailable
        }
        encoder.label = "Timeline waveform persistent scene"

        let viewportWidth = Float(max(1, bounds.width))
        let viewportHeight = Float(max(1, bounds.height))
        let displayScale = Float(max(1, configuration.displayScale))
        if configuration.showsSpeechRanges,
           let speechRangeBuffer, speechRangeCount > 0 {
            encoder.setRenderPipelineState(speechPipeline)
            encoder.setVertexBuffer(
                speechRangeBuffer,
                offset: 0,
                index: 0
            )
            for (mode, color) in [
                (Float(0), configuration.speechFillColor.metalRGBA),
                (Float(1), configuration.speechStrokeColor.metalRGBA),
                (Float(2), configuration.speechStrokeColor.metalRGBA),
                (Float(3), configuration.speechStrokeColor.metalRGBA),
                (Float(4), configuration.speechStrokeColor.metalRGBA)
            ] {
                var uniforms = SpeechUniforms(
                    viewportTransform: SIMD4<Float>(
                        viewportWidth,
                        viewportHeight,
                        Float(presentationContentOffsetX),
                        Float(packet.contentWidth)
                    ),
                    verticalAndMode: SIMD4<Float>(
                        Float(
                            DetailedWaveformLayout.verticalInsetRatio
                        ),
                        displayScale,
                        mode,
                        0
                    ),
                    color: color
                )
                encoder.setVertexBytes(
                    &uniforms,
                    length: MemoryLayout<SpeechUniforms>.stride,
                    index: 1
                )
                encoder.drawPrimitives(
                    type: .triangle,
                    vertexStart: 0,
                    vertexCount: 6,
                    instanceCount: speechRangeCount
                )
            }
        }

        let clipRange =
            configuration.followsPlayheadClipHighlightDuringPlayback
            ? TimelineWaveformGPUScenePlan.activeClipNormalizedRange(
                clips: scene.timeline.clips,
                projectFrame: packet.projectFrame,
                totalFrames: packet.totalFrames
            )
            : nil
        let clipLower = clipRange?.lowerBound ?? 0
        let clipUpper = clipRange?.upperBound ?? 0
        var waveformUniforms = WaveformUniforms(
            viewportTransform: SIMD4<Float>(
                viewportWidth,
                viewportHeight,
                Float(presentationContentOffsetX),
                Float(packet.contentWidth)
            ),
            sourceGeometry: SIMD4<Float>(
                Float(configuration.cache.descriptor.sourcePeakCount),
                Float(packet.totalFrames),
                displayScale,
                Float(configuration.waveformColumnWidthMultiplier)
            ),
            response: SIMD4<Float>(
                Float(configuration.waveformFloor),
                Float(configuration.waveformHeightScale),
                Float(DetailedWaveformLayout.verticalInsetRatio),
                configuration.whiteModeEnabled ? 1 : 0
            ),
            clipRange: SIMD4<Float>(
                clipLower,
                clipUpper,
                clipRange == nil ? 0 : 1,
                0
            ),
            inactiveColor:
                configuration.inactiveWaveformColor.metalRGBA,
            activeColor: configuration.activeWaveformColor.metalRGBA,
            alphaCurve: TimelineWaveformVisualStylePolicy.metalAlphaCurve(
                whiteModeEnabled: configuration.whiteModeEnabled
            ),
            drawRange: SIMD4<UInt32>(
                UInt32(clamping: drawPlan.firstPeakIndex),
                UInt32(clamping: drawPlan.decimation),
                UInt32(clamping: residentLevel.peakCount),
                0
            )
        )
        encoder.setRenderPipelineState(waveformPipeline)
        encoder.setVertexBuffer(
            residentLevel.buffer,
            offset: 0,
            index: 0
        )
        encoder.setVertexBytes(
            &waveformUniforms,
            length: MemoryLayout<WaveformUniforms>.stride,
            index: 1
        )
        encoder.drawPrimitives(
            type: .triangle,
            vertexStart: 0,
            vertexCount: 6,
            instanceCount: drawPlan.peakCount
        )
        encoder.endEncoding()
        let encodeEndedAt = CACurrentMediaTime()
        let readinessRevision = configuration.waveformRevision
        let needsPresentedRevisionCommit =
            presentedWaveformRevision != readinessRevision
            && pendingPresentedWaveformRevision != readinessRevision
        if needsPresentedRevisionCommit {
            pendingPresentedWaveformRevision = readinessRevision
            isReadinessSubmissionPending = true
        }
        let readinessCommitRevision: UInt64? =
            needsPresentedRevisionCommit ? readinessRevision : nil
        let interactionFallbackExitGeneration =
            pendingInteractionFallbackExitGeneration == packet.generation
                ? packet.generation
                : nil
        let interactionFallbackExitProjectFrame =
            interactionFallbackExitGeneration == nil
                ? nil
                : packet.projectFrame
        #if !targetEnvironment(simulator)
        // The iOS Simulator SDK does not declare this MTLDrawable member, so
        // presentation acknowledgement is a physical-device measurement.
        let presentedGeneration = packet.generation
        drawable.addPresentedHandler { [
            telemetry,
            weak self,
            metalPresentationTrace,
            metalVisibleAtSubmission
        ] presented in
            // The pool slot comes back here, not in the completed handler, so
            // this is where a frame denied by drawable backpressure is replayed.
            //
            // `presentedTime` is the display's own timestamp on the same base
            // as `CACurrentMediaTime()`; the callback wake-up is not, so the
            // grid must be read from the drawable rather than from `now`.
            let presentedTime = presented.presentedTime
            let callbackHostTime = CACurrentMediaTime()
            let presentedHostTime =
                TimelineWaveformGPUScenePresentedTimePolicy
                    .resolvedHostTime(
                        drawablePresentedTime: presentedTime,
                        callbackHostTime: callbackHostTime
                    )
            let needsCoalescedPresentation = telemetry.recordPresented(
                latencyMilliseconds:
                    max(0, presentedHostTime - encodeEndedAt) * 1_000,
                generation: presentedGeneration,
                presentedHostTime: presentedHostTime,
                encodeEndedHostTime: encodeEndedAt
            )
            WaveformPresentedFrameTelemetryLedger.shared
                .recordMetalPresented(
                    metalPresentationTrace,
                    presentationPhase: "drawable_presented_ack",
                    visibleAtSubmission: metalVisibleAtSubmission,
                    now: presentedHostTime
                )
            guard needsCoalescedPresentation
                    || interactionFallbackExitGeneration != nil else {
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let interactionFallbackExitGeneration,
                   let interactionFallbackExitProjectFrame {
                    self.finishInteractionFallbackIfPossible(
                        presentedGeneration:
                            interactionFallbackExitGeneration,
                        presentedProjectFrame:
                            interactionFallbackExitProjectFrame
                    )
                }
                if needsCoalescedPresentation {
                    self.renderLastPresentation()
                }
            }
        }
        #endif
        commandBuffer.addScheduledHandler { [telemetry] _ in
            telemetry.recordScheduled(
                latencyMilliseconds:
                    (CACurrentMediaTime() - encodeEndedAt) * 1_000
            )
        }
        commandBuffer.addCompletedHandler { [
            telemetry,
            weak self,
            metalPresentationTrace,
            metalVisibleAtSubmission
        ] completed in
            let didComplete = completed.status == .completed
            let needsCoalescedPresentation = telemetry.recordCompleted(
                latencyMilliseconds:
                    (CACurrentMediaTime() - encodeEndedAt) * 1_000,
                didComplete: didComplete
            )
            #if targetEnvironment(simulator)
            if didComplete {
                WaveformPresentedFrameTelemetryLedger.shared
                    .recordMetalPresented(
                        metalPresentationTrace,
                        presentationPhase: "simulator_command_completed",
                        visibleAtSubmission: metalVisibleAtSubmission
                    )
            }
            #endif
            guard needsCoalescedPresentation
                || readinessCommitRevision != nil else {
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let readinessCommitRevision {
                    self.finishReadinessCommit(
                        revision: readinessCommitRevision,
                        didComplete: didComplete,
                        packet: packet
                    )
                }
                #if targetEnvironment(simulator)
                if didComplete,
                   let interactionFallbackExitGeneration,
                   let interactionFallbackExitProjectFrame {
                    // The Simulator SDK exposes no drawable presented handler.
                    // Completion is sufficient for simulator-only visual
                    // continuity; physical devices always wait for the actual
                    // display acknowledgement above.
                    self.finishInteractionFallbackIfPossible(
                        presentedGeneration:
                            interactionFallbackExitGeneration,
                        presentedProjectFrame:
                            interactionFallbackExitProjectFrame
                    )
                }
                #endif
                if needsCoalescedPresentation {
                    self.renderLastPresentation()
                }
            }
        }
        let inFlightFrameCount = telemetry.recordSubmission(
            generation: packet.generation
        )
        var scheduleWaitMilliseconds = 0.0
        switch presentMode {
        case .transaction:
            // Apple-documented order for `presentsWithTransaction = true`:
            // commit, wait until the queue schedules the buffer, then present
            // the drawable inside the current Core Animation transaction so the
            // waveform lands in the same frame as every other timeline lane.
            commandBuffer.commit()
            let scheduleWaitBeganAt = CACurrentMediaTime()
            commandBuffer.waitUntilScheduled()
            scheduleWaitMilliseconds =
                (CACurrentMediaTime() - scheduleWaitBeganAt) * 1_000
            telemetry.recordScheduleWait(
                milliseconds: scheduleWaitMilliseconds
            )
            drawable.present()
            telemetry.recordPresentRequested()
        case .immediate:
            // A/B arm only. Presentation is asynchronous to the Core Animation
            // transaction, so `presented_latency_ms` must be compared against
            // the packet generation to prove same-frame delivery.
            commandBuffer.present(drawable)
            commandBuffer.commit()
            telemetry.recordPresentRequested()
        }

        lastSubmittedGeneration = packet.generation
        lastSubmittedKey = submissionKey
        lastVisiblePeakCount = drawPlan.peakCount
        submittedFrameCount &+= 1
        emitRenderSampleIfNeeded(
            packet: packet,
            drawPlan: drawPlan,
            waveformRevision: readinessRevision,
            drawableWaitMilliseconds: drawableWaitMilliseconds,
            scheduleWaitMilliseconds: scheduleWaitMilliseconds,
            encodeSubmitMilliseconds:
                (CACurrentMediaTime() - begin) * 1_000,
            renderTotalMilliseconds:
                (CACurrentMediaTime() - renderBeganAt) * 1_000,
            inFlightFrameCount: inFlightFrameCount,
            drawableSize: drawableSize,
            presentationContentOffsetX: presentationContentOffsetX
        )
        return nil
    }

    /// Main-actor tail of the atomic legacy -> GPU (and GPU -> GPU) swap.
    private func finishReadinessCommit(
        revision: UInt64,
        didComplete: Bool,
        packet: TimelinePresentationPacket
    ) {
        isReadinessSubmissionPending = false
        if pendingPresentedWaveformRevision == revision {
            pendingPresentedWaveformRevision = nil
        }
        guard didComplete,
              configuration?.waveformRevision == revision,
              preparedWaveformRevision == revision else {
            return
        }
        let replacedRevision = presentedWaveformRevision
        presentedWaveformRevision = revision
        let wasHidden = metalLayer.isHidden
        metalLayer.isHidden = false
        let now = CACurrentMediaTime()
        if wasHidden {
            metalLayerVisibleSince = now
        }
        notifyReadiness(true)
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_surface_swap",
            fields: [
                // `waveformRevision` is a 64-bit FNV-1a fingerprint, so the
                // previous `Int(clamping:)` saturated roughly half of all
                // revisions to Int64.max (9223372036854775807). That value was
                // never a sentinel; it was lost identity. Hex keeps all 64 bits.
                "previous_waveform_revision": .string(
                    Self.revisionToken(replacedRevision)
                ),
                "presented_waveform_revision": .string(
                    Self.revisionToken(revision)
                ),
                "project_frame": .int(packet.projectFrame),
                "total_frames": .int(packet.totalFrames),
                "content_width": .double(Double(packet.contentWidth)),
                "swap_mode": .string(
                    replacedRevision == nil
                        ? "legacy_to_gpu"
                        : "gpu_to_gpu_atomic"
                ),
                "metal_layer_was_hidden": .bool(wasHidden),
                "monotonic_time_s": .double(now),
                "present_mode": .string(presentMode.rawValue),
                "status": .string("presented")
            ]
        )
        guard wasHidden else { return }
        var fields = renderTelemetryFields()
        fields["metal_layer_hidden"] = .bool(false)
        fields["monotonic_time_s"] = .double(now)
        fields["presented_waveform_revision"] = .string(
            Self.revisionToken(revision)
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_layer_visibility",
            fields: fields
        )
    }

    /// Full 64-bit revision identity. `AutomationLogValue.int` is `Int`, which
    /// silently saturates UInt64 fingerprints, so revisions are logged as hex.
    private static func revisionToken(_ revision: UInt64?) -> String {
        TimelineWaveformGPUSceneRevisionToken.text(revision)
    }

    /// Non-trapping pixel extent for drawable sizes used in identity and logs.
    private static func pixelExtent(_ value: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int(max(0, min(value.rounded(), 1_000_000)))
    }

    /// Shared drawable-lifetime counters. Emitted only on sampled, threshold or
    /// one-shot events so the diagnostics never enter the per-frame budget.
    private func renderTelemetryFields()
        -> [String: AutomationLogValue] {
        let snapshot = telemetry.snapshot()
        var fields: [String: AutomationLogValue] = [
            "present_mode": .string(presentMode.rawValue),
            "presents_with_transaction": .bool(
                presentMode.presentsWithTransaction
            ),
            "render_entry_count": .int(
                Int(clamping: snapshot.renderEntryCount)
            ),
            "submitted_frame_count": .int(
                Int(clamping: snapshot.submittedFrameCount)
            ),
            "drawable_acquired_count": .int(
                Int(clamping: snapshot.drawableAcquiredCount)
            ),
            "drawable_nil_count": .int(
                Int(clamping: snapshot.drawableNilCount)
            ),
            "drawable_discarded_count": .int(
                Int(clamping: snapshot.drawableDiscardedCount)
            ),
            "drawable_present_requested_count": .int(
                Int(clamping: snapshot.drawablePresentRequestedCount)
            ),
            "drawable_present_acknowledged_count": .int(
                Int(clamping: snapshot.drawablePresentAcknowledgedCount)
            ),
            "unreturned_drawable_count": .int(
                snapshot.unreturnedDrawableCount
            ),
            // Drawables still checked out of the pool. This is the quantity
            // that decides whether `nextDrawable()` blocks; `in_flight_frames`
            // only reports the GPU queue and reads 0 while the pool is empty.
            "checked_out_drawable_count": .int(
                snapshot.checkedOutDrawableCount
            ),
            // The pool size and the bound the gate actually applies. They are
            // not the same number, and reporting only the pool size is what
            // made the 666 records read as "the pool had a free slot" when the
            // free slot was the one on screen.
            "checked_out_drawable_limit": .int(
                TimelineWaveformGPUSceneSubmissionPolicy
                    .maximumDrawableCount
            ),
            "checked_out_drawable_admit_limit": .int(
                TimelineWaveformGPUSceneSubmissionPolicy
                    .usableDrawableCount
            ),
            "present_acknowledgement_observed": .bool(
                snapshot.isPresentAcknowledgementObserved
            ),
            "scheduled_count": .int(Int(clamping: snapshot.scheduledCount)),
            "completed_count": .int(Int(clamping: snapshot.completedCount)),
            "failed_completion_count": .int(
                Int(clamping: snapshot.failedCompletionCount)
            ),
            "in_flight_frames": .int(snapshot.inFlightFrameCount),
            "in_flight_frames_max": .int(
                snapshot.maximumObservedInFlightFrameCount
            ),
            "in_flight_frames_limit": .int(
                TimelineWaveformGPUSceneSubmissionPolicy
                    .maximumInFlightFrameCount
            ),
            "coalesced_render_request_count": .int(
                Int(clamping: snapshot.coalescedRenderRequestCount)
            ),
            "drawable_wait_max_ms": .double(
                snapshot.drawableWaitMaximumMilliseconds
            ),
            "schedule_wait_max_ms": .double(
                snapshot.scheduleWaitMaximumMilliseconds
            ),
            "scheduled_latency_ms": .double(
                snapshot.lastScheduledLatencyMilliseconds
            ),
            "completed_latency_ms": .double(
                snapshot.lastCompletedLatencyMilliseconds
            ),
            "presented_latency_ms": .double(
                snapshot.lastPresentedLatencyMilliseconds
            ),
            // Display-grid readings. `presented_step_min_ms` is the observed
            // refresh period, `presented_step_ms` says whether this layer
            // reached consecutive refreshes, and `presented_submit_phase_ms`
            // says how deep into the period the encode finished. Device-only:
            // all three stay 0 without `addPresentedHandler`.
            "presented_step_ms": .double(
                snapshot.lastPresentedStepMilliseconds
            ),
            "presented_step_min_ms": .double(
                snapshot.minimumPresentedStepMilliseconds
            ),
            "presented_submit_phase_ms": .double(
                snapshot.lastPresentedSubmitPhaseMilliseconds
            ),
            // The visible-surface acknowledgement, packet-stamped. Device-only:
            // `presented_generation` stays 0 on the simulator. A lag above 1
            // means the screen is showing an older presentation packet than the
            // one the model just published.
            "submitted_generation": .int(
                Int(clamping: snapshot.lastSubmittedGeneration)
            ),
            "presented_generation": .int(
                Int(clamping: snapshot.lastPresentedGeneration)
            ),
            "presented_generation_lag": .int(
                Int(clamping: snapshot.presentedGenerationLag)
            ),
            "presented_generation_lag_max": .int(
                Int(clamping: snapshot.maximumPresentedGenerationLag)
            ),
            "suppressed_sample_count": .int(
                Int(clamping: suppressedThresholdSampleCount)
            ),
            "seconds_since_layer_visible": .double(
                metalLayerVisibleSince > 0
                    ? CACurrentMediaTime() - metalLayerVisibleSince
                    : -1
            )
        ]
        for reason in TimelineWaveformGPUSceneRenderExitReason.allCases {
            let count = snapshot.exitCount(reason)
            guard count > 0 else { continue }
            fields["exit_\(reason.logName)_count"] = .int(count)
        }
        return fields
    }

    private func emitDrawableStallIfNeeded(
        drawableWaitMilliseconds: Double,
        didAcquireDrawable: Bool,
        packet: TimelinePresentationPacket
    ) {
        let isStall = !didAcquireDrawable
            || drawableWaitMilliseconds
                > TimelineWaveformGPUSceneRenderSampling
                    .interactionBudgetMilliseconds
        guard isStall else { return }
        let now = CACurrentMediaTime()
        guard TimelineWaveformGPUSceneRenderSampling.allowsThresholdLog(
            now: now,
            lastThresholdLogTime: lastThresholdLogTime
        ) else {
            suppressedThresholdSampleCount &+= 1
            return
        }
        lastThresholdLogTime = now
        var fields = renderTelemetryFields()
        fields["drawable_wait_ms"] = .double(drawableWaitMilliseconds)
        fields["did_acquire_drawable"] = .bool(didAcquireDrawable)
        fields["project_frame"] = .int(packet.projectFrame)
        fields["generation"] = .int(Int(clamping: packet.generation))
        fields["frame_budget_ms"] = .double(
            TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds
        )
        fields["blocks_main_actor"] = .bool(false)
        fields["status"] = .string(
            didAcquireDrawable
                ? "slow_drawable_off_main"
                : "drawable_unavailable_off_main"
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_drawable_stall",
            fields: fields
        )
    }

    private func emitRenderSampleIfNeeded(
        packet: TimelinePresentationPacket,
        drawPlan: TimelineWaveformGPUSceneDrawPlan,
        waveformRevision: UInt64,
        drawableWaitMilliseconds: Double,
        scheduleWaitMilliseconds: Double,
        encodeSubmitMilliseconds: Double,
        renderTotalMilliseconds: Double,
        inFlightFrameCount: Int,
        drawableSize: CGSize,
        presentationContentOffsetX: CGFloat
    ) {
        let isPeriodicSample = TimelineWaveformGPUSceneRenderSampling
            .isPeriodicSample(submittedFrameCount: submittedFrameCount)
        let exceedsBudget = TimelineWaveformGPUSceneRenderSampling
            .exceedsBudget(
                drawableWaitMilliseconds: drawableWaitMilliseconds,
                scheduleWaitMilliseconds: scheduleWaitMilliseconds,
                renderTotalMilliseconds: renderTotalMilliseconds
            )
        let now = CACurrentMediaTime()
        var isThresholdSample = false
        if !isPeriodicSample, exceedsBudget {
            guard TimelineWaveformGPUSceneRenderSampling.allowsThresholdLog(
                now: now,
                lastThresholdLogTime: lastThresholdLogTime
            ) else {
                suppressedThresholdSampleCount &+= 1
                return
            }
            isThresholdSample = true
        }
        guard isPeriodicSample || isThresholdSample else { return }
        if isThresholdSample {
            lastThresholdLogTime = now
        }
        var fields = renderTelemetryFields()
        fields["generation"] = .int(Int(clamping: packet.generation))
        fields["project_frame"] = .int(packet.projectFrame)
        fields["visible_peak_count"] = .int(drawPlan.peakCount)
        fields["decimation"] = .int(drawPlan.decimation)
        fields["waveform_revision"] = .string(
            Self.revisionToken(waveformRevision)
        )
        fields["drawable_wait_ms"] = .double(drawableWaitMilliseconds)
        fields["schedule_wait_ms"] = .double(scheduleWaitMilliseconds)
        fields["encode_submit_ms"] = .double(encodeSubmitMilliseconds)
        fields["render_total_ms"] = .double(renderTotalMilliseconds)
        fields["in_flight_frames_at_submit"] = .int(inFlightFrameCount)
        fields["content_width"] = .double(Double(packet.contentWidth))
        fields["logical_content_offset_x"] = .double(
            Double(packet.contentOffsetX)
        )
        fields["presentation_content_offset_x"] = .double(
            Double(presentationContentOffsetX)
        )
        fields["presentation_offset_correction_x"] = .double(
            Double(presentationContentOffsetX - packet.contentOffsetX)
        )
        fields["drawable_width"] = .int(Self.pixelExtent(drawableSize.width))
        fields["drawable_height"] = .int(Self.pixelExtent(drawableSize.height))
        fields["frame_budget_ms"] = .double(
            TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds
        )
        fields["sample_reason"] = .string(
            isThresholdSample ? "over_budget" : "periodic"
        )
        fields["status"] = .string("submitted")
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_budget",
            fields: fields
        )
    }

    private static func makePipeline(
        device: MTLDevice,
        vertex: MTLFunction?,
        fragment: MTLFunction
    ) -> MTLRenderPipelineState? {
        guard let vertex else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor =
            .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[0].destinationRGBBlendFactor =
            .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor =
            .oneMinusSourceAlpha
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func normalizedSpeechFractions(
        _ ranges: [WaveformSpeechRange],
        duration: TimeInterval
    ) -> [SIMD2<Float>] {
        guard duration.isFinite, duration > 0 else { return [] }
        return ranges.compactMap { range in
            let start = min(1, max(0, range.start / duration))
            let end = min(1, max(start, range.end / duration))
            guard end > start else { return nil }
            return SIMD2<Float>(Float(start), Float(end))
        }
    }
}

private extension UIColor {
    var metalRGBA: SIMD4<Float> {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard getRed(
            &red,
            green: &green,
            blue: &blue,
            alpha: &alpha
        ) else {
            return SIMD4<Float>(0, 0, 0, 0)
        }
        return SIMD4<Float>(
            Float(red),
            Float(green),
            Float(blue),
            Float(alpha)
        )
    }

    var metalClearColor: MTLClearColor {
        let color = metalRGBA
        return MTLClearColor(
            red: Double(color.x),
            green: Double(color.y),
            blue: Double(color.z),
            alpha: Double(color.w)
        )
    }
}
