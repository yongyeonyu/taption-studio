import Metal
import QuartzCore
import SwiftUI
import UIKit

/// Launch-frozen escape hatch for the persistent waveform scene.
///
/// The legacy SwiftUI Canvas remains mounted until the first Metal frame is
/// submitted successfully. A device without Metal therefore keeps the proven
/// presentation path instead of exposing an empty timeline.
nonisolated enum TimelineWaveformGPUScenePolicy {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_TIMELINE_GPU_SCENE") else {
            return defaultIsEnabled && MTLCreateSystemDefaultDevice() != nil
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return MTLCreateSystemDefaultDevice() != nil
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled && MTLCreateSystemDefaultDevice() != nil
        }
    }()
}

/// Content and style input prepared at model/UI cadence. Peak buffers are
/// rebuilt only when `waveformRevision` changes; zoom, drag and playback only
/// change the small presentation packet/uniform buffer.
struct TimelineWaveformGPUSceneConfiguration: Equatable {
    let waveformRevision: UInt64
    let styleRevision: UInt64
    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let topY: CGFloat
    let height: CGFloat
    let displayScale: CGFloat
    let waveformFloor: Double
    let waveformHeightScale: Double
    let waveformColumnWidthMultiplier: Double
    let backgroundColor: UIColor
    let inactiveWaveformColor: UIColor
    let activeWaveformColor: UIColor
    let baselineColor: UIColor
    let speechFillColor: UIColor
    let speechStrokeColor: UIColor
    let whiteModeEnabled: Bool
    let followsPlayheadClipHighlightDuringPlayback: Bool
}

nonisolated struct TimelineWaveformGPUSceneDrawPlan: Equatable, Sendable {
    let levelIndex: Int
    let firstPeakIndex: Int
    let peakCount: Int
    let decimation: Int
}

/// Pure, 64-bit CPU planning for the bounded GPU draw. The GPU receives only
/// viewport-relative values after exact frame-domain decisions are complete.
nonisolated enum TimelineWaveformGPUScenePlan {
    static func styleRevision(
        accentThemeRawValue: String,
        waveformFloor: Double,
        waveformHeightScale: Double,
        whiteModeEnabled: Bool
    ) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        func mix(_ value: UInt64) {
            hash ^= value
            hash &*= 0x100000001b3
        }
        for byte in accentThemeRawValue.utf8 {
            mix(UInt64(byte))
        }
        mix(waveformFloor.bitPattern)
        mix(waveformHeightScale.bitPattern)
        mix(whiteModeEnabled ? 1 : 0)
        return hash
    }

    static func drawPlan(
        cache: WaveformLowResolutionCache,
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        displayScale: CGFloat
    ) -> TimelineWaveformGPUSceneDrawPlan? {
        guard !cache.levels.isEmpty,
              cache.descriptor.sourcePeakCount > 0,
              contentOffsetX.isFinite,
              contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0 else {
            return nil
        }
        let resolvedScale =
            displayScale.isFinite && displayScale > 0 ? displayScale : 1
        let visibleRatio = min(
            1,
            max(0.000_001, viewportWidth / contentWidth)
        )
        let visibleDuration =
            max(0.001, cache.descriptor.duration * Double(visibleRatio))
        let pixelWidth = max(
            1,
            Int((viewportWidth * resolvedScale).rounded(.up))
        )
        let selectedLevel = cache.level(
            forVisibleDuration: visibleDuration,
            pixelWidth: pixelWidth
        ) ?? cache.levels[0]
        let levelIndex = cache.levels.firstIndex {
            $0.decimation == selectedLevel.decimation
                && $0.peakCount == selectedLevel.peakCount
        } ?? 0
        let level = cache.levels[levelIndex]
        guard !level.peaks.isEmpty else { return nil }

        let normalizedStart = min(
            1,
            max(0, -contentOffsetX / contentWidth)
        )
        let normalizedEnd = min(
            1,
            max(
                normalizedStart,
                (viewportWidth - contentOffsetX) / contentWidth
            )
        )
        let sourcePeakCount = cache.descriptor.sourcePeakCount
        let decimation = max(1, level.decimation)
        let first = max(
            0,
            Int(
                floor(
                    Double(normalizedStart)
                        * Double(sourcePeakCount)
                        / Double(decimation)
                )
            ) - 2
        )
        let lastExclusive = min(
            level.peakCount,
            Int(
                ceil(
                    Double(normalizedEnd)
                        * Double(sourcePeakCount)
                        / Double(decimation)
                )
            ) + 3
        )
        guard lastExclusive > first else { return nil }
        return TimelineWaveformGPUSceneDrawPlan(
            levelIndex: levelIndex,
            firstPeakIndex: first,
            peakCount: lastExclusive - first,
            decimation: decimation
        )
    }

    static func activeClipNormalizedRange(
        clips: [TimelineSnapshot.Clip],
        projectFrame: Int,
        totalFrames: Int
    ) -> ClosedRange<Float>? {
        guard !clips.isEmpty, totalFrames > 0 else { return nil }
        var lowerBound = 0
        var upperBound = clips.count
        while lowerBound < upperBound {
            let middle = lowerBound + (upperBound - lowerBound) / 2
            let clip = clips[middle]
            if projectFrame < clip.startFrame {
                upperBound = middle
            } else if projectFrame >= clip.endFrame {
                lowerBound = middle + 1
            } else {
                let denominator = Float(totalFrames)
                let normalizedStart =
                    Float(max(0, clip.startFrame)) / denominator
                let normalizedEnd =
                    Float(min(totalFrames, clip.endFrame)) / denominator
                return normalizedStart...normalizedEnd
            }
        }
        return nil
    }

    static func shouldUseLegacyWaveform(
        isGPUSceneEnabled: Bool,
        isGPUSceneReady: Bool,
        cacheIsEmpty: Bool
    ) -> Bool {
        cacheIsEmpty || !isGPUSceneEnabled || !isGPUSceneReady
    }
}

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
            TimelinePinchSurfaceCoordinator.shared
                .unregisterGeometrySurface(view)
            renderClock.removeSceneConsumer(owner: view)
        }
        renderClock.updateSceneSnapshot(initialScene)
        renderClock.updateViewport(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            fallbackTime: initialFrameInput.playheadTime,
            isPlaying: initialFrameInput.isPlaying
        )
        renderClock.requestSettlingTick()
        return view
    }

    func updateUIView(
        _ view: TimelineWaveformGPUSceneUIView,
        context: Context
    ) {
        view.onReadinessChanged = onReadinessChanged
        view.configure(configuration)
        view.seed(
            scene: initialScene,
            frameInput: initialFrameInput
        )
        renderClock.updateSceneSnapshot(initialScene)
        renderClock.updateViewport(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            fallbackTime: initialFrameInput.playheadTime,
            isPlaying: initialFrameInput.isPlaying
        )
        renderClock.requestSettlingTick()
    }

    static func dismantleUIView(
        _ view: TimelineWaveformGPUSceneUIView,
        coordinator: ()
    ) {
        view.onDismantle?()
        view.notifyReadiness(false)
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

    private struct SolidRectUniforms {
        var pixelRect: SIMD4<Float>
        var viewportAndScale: SIMD4<Float>
        var color: SIMD4<Float>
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
    private let solidPipeline: MTLRenderPipelineState?
    private let speechPipeline: MTLRenderPipelineState?
    private let bufferQueue = DispatchQueue(
        label: "com.taption.timeline-waveform-gpu-buffer",
        qos: .userInitiated
    )
    private var configuration:
        TimelineWaveformGPUSceneConfiguration?
    private var residentLevels: [ResidentLevel] = []
    private var speechRangeBuffer: MTLBuffer?
    private var speechRangeCount = 0
    private var preparedWaveformRevision: UInt64?
    private var preparingWaveformRevision: UInt64?
    private var presentedWaveformRevision: UInt64?
    private var pendingPresentedWaveformRevision: UInt64?
    private var pendingBufferGeneration: UInt64 = 0
    private var lastScene: TimelineSceneSnapshot?
    private var lastPacket: TimelinePresentationPacket?
    private var isReady = false
    private var isReadinessSubmissionPending = false
    private var submittedFrameCount: UInt64 = 0
    private var lastSubmittedGeneration: UInt64 = 0
    private var isPinchActive = false
    private var pinchBaseContentWidth: CGFloat?
    private var activeScaleX: CGFloat = 1
    private var activeProjectFrame = -1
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
            solidPipeline = Self.makePipeline(
                device: resolvedDevice,
                vertex: library.makeFunction(
                    name: "timelineGPUSolidRectVertex"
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
            solidPipeline = nil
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
        metalLayer.maximumDrawableCount = 3
        metalLayer.allowsNextDrawableTimeout = true
        metalLayer.presentsWithTransaction = true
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

    func configure(
        _ configuration: TimelineWaveformGPUSceneConfiguration
    ) {
        let waveformChanged =
            preparedWaveformRevision != configuration.waveformRevision
        let visualChanged = self.configuration != configuration
        self.configuration = configuration
        guard waveformPipeline != nil,
              solidPipeline != nil,
              speechPipeline != nil,
              commandQueue != nil,
              device != nil else {
            notifyReadiness(false)
            return
        }
        if waveformChanged {
            if preparingWaveformRevision
                != configuration.waveformRevision {
                // IMPORTANT!! Keep the previously presented Metal drawable on
                // screen while the replacement resident buffers are prepared.
                // Only the first-ever GPU frame uses the legacy Canvas. A
                // waveform/content revision must never blank or demote the
                // already-proven GPU surface before its successor completes.
                prepareResidentBuffers(configuration)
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
        render(scene: scene, packet: packet)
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
        render(scene: scene, packet: packet)
    }

    func notifyReadiness(_ ready: Bool) {
        guard ready != isReady else { return }
        isReady = ready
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
            pinchBaseContentWidth = lastPacket?.contentWidth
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
        let frameInput = TimelineFrameInput(
            playheadTime: packet.playheadTime,
            playheadFrame: activeProjectFrame,
            contentOffsetX: packet.contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: packet.viewportWidth,
            isPlaying: packet.isPlaying
        )
        render(
            scene: scene,
            packet: TimelinePresentationPacket(
                generation: packet.generation,
                scene: scene,
                frameInput: frameInput
            )
        )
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
        pinchBaseContentWidth = nil
        activeScaleX = 1
        activeProjectFrame = -1
        // IMPORTANT!! The resident waveform never disappears at release.
        // The latest settled packet replaces the pinch transform in place.
        renderLastPresentation()
    }

    private func prepareResidentBuffers(
        _ configuration: TimelineWaveformGPUSceneConfiguration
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
        bufferQueue.async { [weak self] in
            let residentLevels = levels.compactMap { level -> ResidentLevel? in
                guard !level.peaks.isEmpty,
                      let buffer = device.makeBuffer(
                        bytes: level.peaks,
                        length:
                            level.peaks.count
                            * MemoryLayout<Float>.stride,
                        options: .storageModeShared
                      ) else {
                    return nil
                }
                buffer.label =
                    "Timeline waveform d\(max(1, level.decimation))"
                return ResidentLevel(
                    decimation: max(1, level.decimation),
                    peakCount: level.peakCount,
                    buffer: buffer
                )
            }
            let speechBuffer: MTLBuffer? = speechFractions.isEmpty
                ? nil
                : speechFractions.withUnsafeBytes { bytes in
                    guard let baseAddress = bytes.baseAddress else {
                        return nil
                    }
                    return device.makeBuffer(
                        bytes: baseAddress,
                        length: bytes.count,
                        options: .storageModeShared
                    )
                }
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      self.pendingBufferGeneration == generation,
                      self.configuration?.waveformRevision == revision else {
                    return
                }
                self.residentLevels = residentLevels
                self.speechRangeBuffer = speechBuffer
                self.speechRangeCount = speechFractions.count
                self.preparedWaveformRevision = revision
                self.preparingWaveformRevision = nil
                self.renderLastPresentation()
            }
        }
    }

    private func renderLastPresentation() {
        guard let lastScene, let lastPacket else { return }
        if isPinchActive {
            applyTimelinePinchGeometry(
                scaleX: activeScaleX,
                projectFrame: activeProjectFrame >= 0
                    ? activeProjectFrame
                    : lastPacket.projectFrame
            )
        } else {
            render(scene: lastScene, packet: lastPacket)
        }
    }

    private func render(
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket
    ) {
        guard let configuration,
              let commandQueue,
              let waveformPipeline,
              let solidPipeline,
              let speechPipeline,
              preparedWaveformRevision
                == configuration.waveformRevision,
              !residentLevels.isEmpty,
              bounds.width > 0,
              bounds.height > 0,
              let drawPlan = TimelineWaveformGPUScenePlan.drawPlan(
                cache: configuration.cache,
                contentOffsetX: packet.contentOffsetX,
                contentWidth: packet.contentWidth,
                viewportWidth: packet.viewportWidth,
                displayScale: configuration.displayScale
              ),
              residentLevels.indices.contains(drawPlan.levelIndex),
              let drawable = metalLayer.nextDrawable(),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }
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
            return
        }
        encoder.label = "Timeline waveform persistent scene"

        let viewportWidth = Float(max(1, bounds.width))
        let viewportHeight = Float(max(1, bounds.height))
        let displayScale = Float(max(1, configuration.displayScale))
        let baselineColor = configuration.baselineColor.metalRGBA
        var baseline = SolidRectUniforms(
            pixelRect: SIMD4<Float>(
                0,
                viewportHeight / 2 - 0.5 / displayScale,
                viewportWidth,
                1 / displayScale
            ),
            viewportAndScale: SIMD4<Float>(
                viewportWidth,
                viewportHeight,
                displayScale,
                0
            ),
            color: baselineColor
        )
        encoder.setRenderPipelineState(solidPipeline)
        encoder.setVertexBytes(
            &baseline,
            length: MemoryLayout<SolidRectUniforms>.stride,
            index: 0
        )
        encoder.drawPrimitives(
            type: .triangle,
            vertexStart: 0,
            vertexCount: 6
        )

        if let speechRangeBuffer, speechRangeCount > 0 {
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
                        Float(packet.contentOffsetX),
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
                Float(packet.contentOffsetX),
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
            alphaCurve: configuration.whiteModeEnabled
                ? SIMD4<Float>(0.42, 0.26, 0.50, 0.24)
                : SIMD4<Float>(0.38, 0.48, 0.54, 0.32),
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
        let readinessRevision = configuration.waveformRevision
        let needsPresentedRevisionCommit =
            presentedWaveformRevision != readinessRevision
            && pendingPresentedWaveformRevision != readinessRevision
        if needsPresentedRevisionCommit {
            pendingPresentedWaveformRevision = readinessRevision
            isReadinessSubmissionPending = true
            commandBuffer.addCompletedHandler { [weak self] completed in
                let didComplete = completed.status == .completed
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.isReadinessSubmissionPending = false
                    if self.pendingPresentedWaveformRevision
                        == readinessRevision {
                        self.pendingPresentedWaveformRevision = nil
                    }
                    guard didComplete,
                          self.configuration?.waveformRevision
                            == readinessRevision,
                          self.preparedWaveformRevision
                            == readinessRevision else {
                        return
                    }
                    let replacedRevision =
                        self.presentedWaveformRevision
                    self.presentedWaveformRevision = readinessRevision
                    self.metalLayer.isHidden = false
                    self.notifyReadiness(true)
                    AutomationLogger.shared.log(
                        "timeline_gpu_waveform_surface_swap",
                        fields: [
                            "previous_waveform_revision": .int(
                                Int(clamping: replacedRevision ?? 0)
                            ),
                            "presented_waveform_revision": .int(
                                Int(clamping: readinessRevision)
                            ),
                            "project_frame":
                                .int(packet.projectFrame),
                            "total_frames":
                                .int(packet.totalFrames),
                            "content_width": .double(
                                Double(packet.contentWidth)
                            ),
                            "swap_mode": .string(
                                replacedRevision == nil
                                    ? "legacy_to_gpu"
                                    : "gpu_to_gpu_atomic"
                            ),
                            "status": .string("presented")
                        ]
                    )
                }
            }
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()

        lastSubmittedGeneration = packet.generation
        lastVisiblePeakCount = drawPlan.peakCount
        submittedFrameCount &+= 1
        if submittedFrameCount == 1
            || submittedFrameCount.isMultiple(of: 240) {
            AutomationLogger.shared.log(
                "timeline_gpu_waveform_budget",
                fields: [
                    "generation": .int(
                        Int(clamping: packet.generation)
                    ),
                    "project_frame": .int(packet.projectFrame),
                    "visible_peak_count": .int(drawPlan.peakCount),
                    "decimation": .int(drawPlan.decimation),
                    "encode_submit_ms": .double(
                        (CACurrentMediaTime() - begin) * 1_000
                    ),
                    "frame_budget_ms": .double(
                        TimelinePinchLayerTransformPolicy
                            .frameBudgetMilliseconds
                    ),
                    "status": .string("submitted")
                ]
            )
        }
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
