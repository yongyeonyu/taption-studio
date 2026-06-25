import Darwin
import Dispatch
import Foundation
import Metal
import MetalKit
import QuartzCore
import SwiftUI
import UIKit

struct TimelineMetalSurfaceView: UIViewRepresentable, TimelineRenderableSurface {
    static let supportedBackend: TimelineRenderBackend = .metal
    static var isSupported: Bool {
        MTLCreateSystemDefaultDevice() != nil
    }

    let packet: TimelineRenderPacket

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.colorPixelFormat = .bgra8Unorm
        context.coordinator.configurePerformanceHints(on: view)
        view.autoResizeDrawable = false
        view.enableSetNeedsDisplay = true
        view.isPaused = true
        context.coordinator.configureFrameCadence(on: view, displayHz: packet.metrics.displayHz)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.packet = packet
        context.coordinator.configureFrameCadence(on: uiView, displayHz: packet.metrics.displayHz)
        TimelineMetalSurfaceView.Coordinator.configureDrawableSize(
            for: uiView,
            device: context.coordinator.device
        )
        context.coordinator.requestDraw(on: uiView)
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        fileprivate lazy var device = MTLCreateSystemDefaultDevice()
        private lazy var commandQueue = device?.makeCommandQueue()
        private var pipelineState: MTLRenderPipelineState?
        private let inflightSemaphore = DispatchSemaphore(value: 3)
        private var reusableStaticVertices: [TimelineMetalVertex] = []
        private var reusablePlayheadVertices: [TimelineMetalVertex] = []
        private var staticVertexBuffer: MTLBuffer?
        private var staticVertexBufferCapacity = 0
        private var staticVertexCount = 0
        private var playheadVertexBuffer: MTLBuffer?
        private var playheadVertexBufferCapacity = 0
        private var staticGeometrySignature: StaticGeometrySignature?
        private let appStateLock = NSLock()
        private var appActive = true
        private var appLifecycleObservers: [NSObjectProtocol] = []
        private var pendingDrawWorkItem: DispatchWorkItem?
        private var drawRequestCount = 0
        private var drawSkipCount = 0
        private var commandBufferCommitCount = 0
        private var pipelineRebuildCount = 0
        private var staticGeometryRebuildCount = 0
        private var bufferReallocCount = 0
        private var lastMetalFrameTraceUptime: TimeInterval = 0
        private var lastMetalFrameTraceSignature = ""
        var packet: TimelineRenderPacket?

        override init() {
            super.init()
            startObservingAppLifecycle()
        }

        deinit {
            pendingDrawWorkItem?.cancel()
            for observer in appLifecycleObservers {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func configureFrameCadence(
            on view: MTKView,
            displayHz: Int,
            cap: Int = TimelineRenderPerformanceTuning.playbackRenderFPSCap
        ) {
            let fps = Self.preferredFramesPerSecond(displayHz: displayHz, cap: cap)
            guard view.preferredFramesPerSecond != fps else { return }
            view.preferredFramesPerSecond = fps
        }

        func configurePerformanceHints(on view: MTKView) {
            view.framebufferOnly = true
            if let metalLayer = view.layer as? CAMetalLayer {
                metalLayer.presentsWithTransaction = false
            }
        }

        func requestDraw(on view: MTKView) {
            scheduleDraw(on: view, retryCount: 0)
        }

        private func scheduleDraw(on view: MTKView, retryCount: Int) {
            pendingDrawWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self, weak view] in
                guard let self,
                      let view else {
                    return
                }
                Self.configureDrawableSize(for: view, device: self.device)
                guard self.isAppActive else {
                    return
                }
                guard Self.isRenderable(view: view) else {
                    if retryCount < Self.maximumLayoutRetryCount {
                        self.scheduleDraw(on: view, retryCount: retryCount + 1)
                    }
                    return
                }
                if view.delegate == nil {
                    view.delegate = self
                }
                view.isPaused = false
                view.draw()
                view.isPaused = true
            }
            pendingDrawWorkItem = workItem
            let delay = Self.drawScheduleDelay(
                isRenderable: Self.isRenderable(view: view),
                retryCount: retryCount
            )
            if delay == 0 {
                DispatchQueue.main.async(execute: workItem)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
            }
        }

        func draw(in view: MTKView) {
            drawRequestCount += 1
            let drawStartUptime = CACurrentMediaTime()
            guard isAppActive else {
                logMetalFrameSkip(reason: "app_inactive", packet: packet, view: view)
                return
            }
            guard Self.isRenderable(view: view) else {
                logMetalFrameSkip(reason: "not_renderable", packet: packet, view: view)
                return
            }
            guard let device else {
                logMetalFrameSkip(reason: "missing_device", packet: packet, view: view)
                return
            }
            guard let commandQueue else {
                logMetalFrameSkip(reason: "missing_command_queue", packet: packet, view: view)
                return
            }
            guard let packet else {
                logMetalFrameSkip(reason: "missing_packet", packet: nil, view: view)
                return
            }
            guard let drawable = view.currentDrawable else {
                logMetalFrameSkip(reason: "missing_drawable", packet: packet, view: view)
                return
            }
            guard let descriptor = view.currentRenderPassDescriptor else {
                logMetalFrameSkip(reason: "missing_render_pass_descriptor", packet: packet, view: view)
                return
            }
            if pipelineState == nil {
                pipelineState = makePipelineState(device: device, pixelFormat: view.colorPixelFormat)
                pipelineRebuildCount += 1
                logMetalPipelineTrace(pixelFormat: view.colorPixelFormat, isAvailable: pipelineState != nil)
            }
            guard let pipelineState else {
                logMetalFrameSkip(reason: "pipeline_unavailable", packet: packet, view: view)
                return
            }

            guard inflightSemaphore.wait(timeout: .now()) == .success else {
                logMetalFrameSkip(reason: "inflight_limit", packet: packet, view: view)
                return
            }
            var shouldSignalSemaphore = true
            defer {
                if shouldSignalSemaphore {
                    inflightSemaphore.signal()
                }
            }
            let boundsSize = view.bounds.size
            let pixelScale = Self.pixelScale(boundsSize: boundsSize, drawableSize: view.drawableSize)
            let bufferReallocCountBeforeDraw = bufferReallocCount
            let staticGeometryRebuildCountBeforeDraw = staticGeometryRebuildCount
            updateStaticVertexBufferIfNeeded(
                for: packet,
                size: boundsSize,
                pixelScale: pixelScale,
                device: device
            )
            Self.replacePlayheadVertices(
                for: packet,
                size: boundsSize,
                pixelScale: pixelScale,
                in: &reusablePlayheadVertices
            )
            guard let commandBuffer = commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
                logMetalFrameSkip(reason: "command_encoder_unavailable", packet: packet, view: view)
                return
            }

            if staticVertexCount > 0, let staticVertexBuffer {
                encoder.setRenderPipelineState(pipelineState)
                encoder.setVertexBuffer(staticVertexBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticVertexCount)
            }
            if !reusablePlayheadVertices.isEmpty,
               let playheadVertexBuffer = makeVertexBuffer(
                for: reusablePlayheadVertices,
                device: device,
                buffer: &playheadVertexBuffer,
                capacity: &playheadVertexBufferCapacity
               ) {
                encoder.setRenderPipelineState(pipelineState)
                encoder.setVertexBuffer(playheadVertexBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: reusablePlayheadVertices.count)
            }
            encoder.endEncoding()
            commandBuffer.addCompletedHandler { [inflightSemaphore] _ in
                inflightSemaphore.signal()
            }
            shouldSignalSemaphore = false
            commandBuffer.present(drawable)
            commandBuffer.commit()
            commandBufferCommitCount += 1
            logMetalFrameTrace(
                packet: packet,
                view: view,
                cpuEncodeMilliseconds: (CACurrentMediaTime() - drawStartUptime) * 1000,
                staticGeometryRebuilt: staticGeometryRebuildCount != staticGeometryRebuildCountBeforeDraw,
                bufferReallocDelta: bufferReallocCount - bufferReallocCountBeforeDraw
            )
        }

        static func isRenderable(view: MTKView) -> Bool {
            view.window != nil
                && isRenderable(size: view.bounds.size)
                && isRenderable(size: view.drawableSize)
        }

        static func configureDrawableSize(for view: MTKView, device: MTLDevice? = nil) {
            let scale = max(1, view.window?.screen.scale ?? UIScreen.main.scale)
            if view.contentScaleFactor != scale {
                view.contentScaleFactor = scale
            }
            if let metalLayer = view.layer as? CAMetalLayer,
               metalLayer.contentsScale != scale {
                metalLayer.contentsScale = scale
            }
            let bounds = view.bounds.size
            guard isRenderable(size: bounds) else { return }
            let targetSize = clampedDrawableSize(for: bounds, scale: scale, device: device)
            guard targetSize != view.drawableSize else { return }
            view.drawableSize = targetSize
        }

        static func clampedDrawableSize(
            for bounds: CGSize,
            scale: CGFloat,
            device: MTLDevice? = nil
        ) -> CGSize {
            _ = device
            return CGSize(
                width: min(maximumDrawableDimension, max(2, floor(bounds.width * scale))),
                height: min(maximumDrawableDimension, max(2, floor(bounds.height * scale)))
            )
        }

        static func isRenderable(size: CGSize) -> Bool {
            size.width.isFinite
                && size.height.isFinite
                && size.width > 1
                && size.height > 1
        }

        static func drawScheduleDelay(isRenderable: Bool, retryCount: Int) -> TimeInterval {
            guard !isRenderable, retryCount > 0 else { return 0 }
            return layoutRetryDelay
        }

        static func preferredFramesPerSecond(
            displayHz: Int,
            cap: Int = TimelineRenderPerformanceTuning.defaultMetalPlaybackRenderFPSCap
        ) -> Int {
            min(
                PlaybackRefreshClock.normalizedDisplayFPS(displayHz),
                PlaybackRefreshClock.normalizedDisplayFPS(cap)
            )
        }

        private static let maximumDrawableDimension: CGFloat = 8_192
        private static let maximumLayoutRetryCount = 2
        private static let layoutRetryDelay: TimeInterval = 1.0 / 120.0

        private func updateStaticVertexBufferIfNeeded(
            for packet: TimelineRenderPacket,
            size: CGSize,
            pixelScale: CGFloat,
            device: MTLDevice
        ) {
            let signature = StaticGeometrySignature(packet: packet, size: size, pixelScale: pixelScale)
            guard signature != staticGeometrySignature else { return }
            staticGeometrySignature = signature
            staticGeometryRebuildCount += 1
            Self.replaceStaticVertices(
                for: packet,
                size: size,
                pixelScale: pixelScale,
                in: &reusableStaticVertices
            )
            staticVertexCount = reusableStaticVertices.count
            staticVertexBuffer = makeVertexBuffer(
                for: reusableStaticVertices,
                device: device,
                buffer: &staticVertexBuffer,
                capacity: &staticVertexBufferCapacity
            )
        }

        private func makeVertexBuffer(
            for vertices: [TimelineMetalVertex],
            device: MTLDevice,
            buffer: inout MTLBuffer?,
            capacity: inout Int
        ) -> MTLBuffer? {
            let byteLength = MemoryLayout<TimelineMetalVertex>.stride * vertices.count
            guard byteLength > 0 else { return nil }
            if buffer == nil || capacity < byteLength {
                capacity = Self.roundedBufferCapacity(for: byteLength)
                buffer = device.makeBuffer(length: capacity, options: .storageModeShared)
                bufferReallocCount += 1
            }
            guard let buffer else { return nil }
            vertices.withUnsafeBytes { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress else { return }
                memcpy(buffer.contents(), baseAddress, byteLength)
            }
            return buffer
        }

        private func makePipelineState(
            device: MTLDevice,
            pixelFormat: MTLPixelFormat
        ) -> MTLRenderPipelineState? {
            let source = """
            #include <metal_stdlib>
            using namespace metal;

            struct VertexIn {
                float2 position;
                float4 color;
            };

            struct VertexOut {
                float4 position [[position]];
                float4 color;
            };

            vertex VertexOut timeline_vertex_main(
                const device VertexIn *vertices [[buffer(0)]],
                uint vertexID [[vertex_id]]
            ) {
                VertexIn input = vertices[vertexID];
                VertexOut output;
                output.position = float4(input.position, 0.0, 1.0);
                output.color = input.color;
                return output;
            }

            fragment float4 timeline_fragment_main(VertexOut input [[stage_in]]) {
                return input.color;
            }
            """
            guard let library = try? device.makeLibrary(source: source, options: nil),
                  let vertexFunction = library.makeFunction(name: "timeline_vertex_main"),
                  let fragmentFunction = library.makeFunction(name: "timeline_fragment_main") else {
                return nil
            }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = pixelFormat
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
            descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }

        private func logMetalFrameSkip(reason: String, packet: TimelineRenderPacket?, view: MTKView?) {
            guard TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging else { return }
            drawSkipCount += 1
            guard shouldEmitMetalTrace(packet: packet, view: view, reason: reason, force: true) else { return }
            AutomationLogger.shared.log(
                "timeline_metal_frame_trace",
                fields: metalTraceFields(
                    packet: packet,
                    view: view,
                    status: "skipped",
                    reason: reason,
                    cpuEncodeMilliseconds: 0,
                    staticGeometryRebuilt: false,
                    bufferReallocDelta: 0
                )
            )
            AutomationLogger.shared.log(
                "timeline_metal_drawable_skip",
                fields: metalTraceFields(
                    packet: packet,
                    view: view,
                    status: "skipped",
                    reason: reason,
                    cpuEncodeMilliseconds: 0,
                    staticGeometryRebuilt: false,
                    bufferReallocDelta: 0
                )
            )
        }

        private func logMetalFrameTrace(
            packet: TimelineRenderPacket,
            view: MTKView,
            cpuEncodeMilliseconds: TimeInterval,
            staticGeometryRebuilt: Bool,
            bufferReallocDelta: Int
        ) {
            guard TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging else { return }
            guard shouldEmitMetalTrace(packet: packet, view: view, reason: "committed") else { return }
            AutomationLogger.shared.log(
                "timeline_metal_frame_trace",
                fields: metalTraceFields(
                    packet: packet,
                    view: view,
                    status: "committed",
                    reason: "committed",
                    cpuEncodeMilliseconds: cpuEncodeMilliseconds,
                    staticGeometryRebuilt: staticGeometryRebuilt,
                    bufferReallocDelta: bufferReallocDelta
                )
            )
        }

        private func logMetalPipelineTrace(pixelFormat: MTLPixelFormat, isAvailable: Bool) {
            guard TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging else { return }
            AutomationLogger.shared.log(
                "timeline_metal_pipeline_rebuilt",
                fields: [
                    "trace_schema_version": .int(1),
                    "screen": .string("editor"),
                    "render_backend": .string(TimelineRenderBackend.metal.rawValue),
                    "rebuild_reason": .string("pipeline_state_missing"),
                    "pixel_format": .int(Int(pixelFormat.rawValue)),
                    "pipeline_rebuild_count": .int(pipelineRebuildCount),
                    "pipeline_state_available": .bool(isAvailable),
                    "pipeline_state_reused": .bool(false),
                    "status": .string(isAvailable ? "rebuilt" : "failed")
                ]
            )
        }

        private func shouldEmitMetalTrace(
            packet: TimelineRenderPacket?,
            view: MTKView?,
            reason: String,
            force: Bool = false
        ) -> Bool {
            let now = CACurrentMediaTime()
            let signature = metalTraceSignature(packet: packet, view: view, reason: reason)
            if force || signature != lastMetalFrameTraceSignature || now - lastMetalFrameTraceUptime >= 1 {
                lastMetalFrameTraceSignature = signature
                lastMetalFrameTraceUptime = now
                return true
            }
            return false
        }

        private func metalTraceSignature(
            packet: TimelineRenderPacket?,
            view: MTKView?,
            reason: String
        ) -> String {
            let frameBucket = (packet?.currentFrame ?? 0) / 30
            let offsetBucket = Int((Double(packet?.layout.contentOffsetX ?? 0) * 10).rounded())
            let boundsWidth = Int((view?.bounds.width ?? 0).rounded())
            let boundsHeight = Int((view?.bounds.height ?? 0).rounded())
            return [
                reason,
                "\(frameBucket)",
                "\(offsetBucket)",
                "\(packet?.metrics.visibleSegmentCount ?? 0)",
                "\(boundsWidth)x\(boundsHeight)",
                "\(staticGeometryRebuildCount)",
                "\(bufferReallocCount)"
            ].joined(separator: "|")
        }

        private func metalTraceFields(
            packet: TimelineRenderPacket?,
            view: MTKView?,
            status: String,
            reason: String,
            cpuEncodeMilliseconds: TimeInterval,
            staticGeometryRebuilt: Bool,
            bufferReallocDelta: Int
        ) -> [String: AutomationLogValue] {
            let bounds = view?.bounds.size ?? .zero
            let drawable = view?.drawableSize ?? .zero
            let tailRect = packet?.playhead.rects.first { $0.role == .playheadTail }?.rect
            let dashedSegmentCount = packet?.segments.filter(\.usesDashedStroke).count ?? 0
            let selectedSegmentCount = packet?.segments.filter(\.isSelected).count ?? 0
            let editingSegmentCount = packet?.segments.filter(\.isEditing).count ?? 0
            let renderSignature = metalTraceSignature(packet: packet, view: view, reason: reason)
            return [
                "trace_schema_version": .int(1),
                "screen": .string("editor"),
                "screen_mode": .string("editor"),
                "render_backend": .string(TimelineRenderBackend.metal.rawValue),
                "render_signature": .string(renderSignature),
                "status": .string(status),
                "reason": .string(reason),
                "skip_reason": .string(status == "skipped" ? reason : ""),
                "drawable_skipped": .bool(status == "skipped"),
                "command_buffer_committed": .bool(status == "committed"),
                "draw_request_count": .int(drawRequestCount),
                "drawable_request_count": .int(drawRequestCount),
                "draw_skip_count": .int(drawSkipCount),
                "drawable_skip_count": .int(drawSkipCount),
                "command_buffer_commit_count": .int(commandBufferCommitCount),
                "pipeline_rebuild_count": .int(pipelineRebuildCount),
                "static_geometry_rebuild_count": .int(staticGeometryRebuildCount),
                "static_geometry_rebuilt": .bool(staticGeometryRebuilt),
                "buffer_realloc_count": .int(bufferReallocCount),
                "buffer_realloc_delta": .int(bufferReallocDelta),
                "static_vertex_count": .int(staticVertexCount),
                "playhead_vertex_count": .int(reusablePlayheadVertices.count),
                "dynamic_vertex_count": .int(reusablePlayheadVertices.count),
                "cpu_encode_ms": .double(cpuEncodeMilliseconds),
                "display_hz": .int(packet?.metrics.displayHz ?? view?.window?.screen.maximumFramesPerSecond ?? 0),
                "playback_render_fps_cap": .int(TimelineRenderPerformanceTuning.playbackRenderFPSCap),
                "fps_cap": .int(TimelineRenderPerformanceTuning.playbackRenderFPSCap),
                "bounds_width": .double(Double(bounds.width)),
                "bounds_height": .double(Double(bounds.height)),
                "drawable_width": .double(Double(drawable.width)),
                "drawable_height": .double(Double(drawable.height)),
                "visible_segment_count": .int(packet?.metrics.visibleSegmentCount ?? 0),
                "dashed_segment_count": .int(dashedSegmentCount),
                "selected_segment_count": .int(selectedSegmentCount),
                "editing_segment_count": .int(editingSegmentCount),
                "current_frame": .int(packet?.currentFrame ?? 0),
                "content_offset_x": .double(Double(packet?.layout.contentOffsetX ?? 0)),
                "playhead_viewport_x": .double(Double(packet?.playhead.viewportX ?? 0)),
                "playhead_visible": .bool(packet?.playhead.isVisible ?? false),
                "playhead_tail_height": .double(Double(tailRect?.height ?? 0)),
                "playhead_tail_min_y": .double(Double(tailRect?.minY ?? 0)),
                "playhead_tail_max_y": .double(Double(tailRect?.maxY ?? 0))
            ]
        }

        private static func replaceVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            pixelScale: CGFloat = 1,
            in vertices: inout [TimelineMetalVertex]
        ) {
            replaceStaticVertices(for: packet, size: size, pixelScale: pixelScale, in: &vertices)
            appendPlayheadVertices(for: packet, size: size, pixelScale: pixelScale, to: &vertices)
        }

        private static func replaceStaticVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            pixelScale: CGFloat,
            in vertices: inout [TimelineMetalVertex]
        ) {
            let width = max(1, Float(size.width))
            let height = max(1, Float(size.height))
            let drawsSubtitleSegments = TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(
                for: packet.backend
            )
            vertices.removeAll(keepingCapacity: true)
            vertices.reserveCapacity(
                packet.rectPrimitives.count * 6
                    + packet.polygonPrimitives.reduce(0) { $0 + max(0, $1.points.count - 2) * 3 }
                    + (drawsSubtitleSegments ? packet.segments.count * 30 : 0)
            )
            for primitive in packet.rectPrimitives where !primitive.role.drawsAboveSegments {
                appendRectVertices(
                    rect: primitive.rect,
                    color: primitive.fill.simd,
                    width: width,
                    height: height,
                    pixelScale: pixelScale,
                    to: &vertices
                )
            }
            if drawsSubtitleSegments {
                for segment in packet.segments {
                    appendRectVertices(
                        rect: segment.rect,
                        color: segment.fill.simd,
                        width: width,
                        height: height,
                        pixelScale: pixelScale,
                        to: &vertices
                    )
                    if Self.drawsBaseSegmentStroke(usesDashedStroke: segment.usesDashedStroke) {
                        appendStrokeVertices(
                            rect: segment.rect,
                            color: segment.stroke.simd,
                            lineWidth: segment.lineWidth,
                            width: width,
                            height: height,
                            pixelScale: pixelScale,
                            to: &vertices
                        )
                    }
                }
            }
            for primitive in packet.polygonPrimitives {
                appendPolygonVertices(
                    points: primitive.points,
                    color: primitive.fill.simd,
                    width: width,
                    height: height,
                    pixelScale: pixelScale,
                    to: &vertices
                )
            }
            for primitive in packet.rectPrimitives where primitive.role.drawsAboveSegments {
                appendRectVertices(
                    rect: primitive.rect,
                    color: primitive.fill.simd,
                    width: width,
                    height: height,
                    pixelScale: pixelScale,
                    to: &vertices
                )
            }
        }

        private static func replacePlayheadVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            pixelScale: CGFloat,
            in vertices: inout [TimelineMetalVertex]
        ) {
            vertices.removeAll(keepingCapacity: true)
            appendPlayheadVertices(for: packet, size: size, pixelScale: pixelScale, to: &vertices)
        }

        private static func appendPlayheadVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            pixelScale: CGFloat,
            to vertices: inout [TimelineMetalVertex]
        ) {
            if packet.playhead.isVisible {
                let width = max(1, Float(size.width))
                let height = max(1, Float(size.height))
                let rects = Self.playheadRectsRenderedInMetal(for: packet)
                vertices.reserveCapacity(vertices.count + rects.count * 6)
                for primitive in rects {
                    appendRectVertices(
                        rect: primitive.rect,
                        color: primitive.fill.simd,
                        width: width,
                        height: height,
                        pixelScale: pixelScale,
                        to: &vertices
                    )
                }
            }
        }

        private static func playheadRectsRenderedInMetal(
            for packet: TimelineRenderPacket
        ) -> [TimelineRenderRectPrimitive] {
            guard TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(
                for: packet.backend
            ) else {
                return packet.playhead.rects
            }
            return packet.playhead.rects.filter { $0.role != .playheadTail }
        }

        static func hasSameStaticGeometry(
            _ lhs: TimelineRenderPacket,
            _ rhs: TimelineRenderPacket,
            size: CGSize
        ) -> Bool {
            StaticGeometrySignature(packet: lhs, size: size) == StaticGeometrySignature(packet: rhs, size: size)
        }

        private static func appendRectVertices(
            rect: CGRect,
            color: SIMD4<Float>,
            width: Float,
            height: Float,
            pixelScale: CGFloat,
            to vertices: inout [TimelineMetalVertex]
        ) {
            let alignedRect = pixelAlignedRect(rect, scale: pixelScale)
            guard alignedRect.width > 0, alignedRect.height > 0 else { return }
            let minX = normalizedX(alignedRect.minX, width: width)
            let maxX = normalizedX(alignedRect.maxX, width: width)
            let minY = normalizedY(alignedRect.minY, height: height)
            let maxY = normalizedY(alignedRect.maxY, height: height)
            vertices.append(TimelineMetalVertex(position: SIMD2(minX, minY), color: color))
            vertices.append(TimelineMetalVertex(position: SIMD2(maxX, minY), color: color))
            vertices.append(TimelineMetalVertex(position: SIMD2(minX, maxY), color: color))
            vertices.append(TimelineMetalVertex(position: SIMD2(maxX, minY), color: color))
            vertices.append(TimelineMetalVertex(position: SIMD2(maxX, maxY), color: color))
            vertices.append(TimelineMetalVertex(position: SIMD2(minX, maxY), color: color))
        }

        private static func appendPolygonVertices(
            points: [CGPoint],
            color: SIMD4<Float>,
            width: Float,
            height: Float,
            pixelScale: CGFloat,
            to vertices: inout [TimelineMetalVertex]
        ) {
            guard points.count >= 3 else { return }
            let alignedPoints = points.map { pixelAlignedPoint($0, scale: pixelScale) }
            let first = normalizedPoint(alignedPoints[0], width: width, height: height)
            for index in 1..<(alignedPoints.count - 1) {
                vertices.append(TimelineMetalVertex(position: first, color: color))
                vertices.append(
                    TimelineMetalVertex(
                        position: normalizedPoint(alignedPoints[index], width: width, height: height),
                        color: color
                    )
                )
                vertices.append(
                    TimelineMetalVertex(
                        position: normalizedPoint(alignedPoints[index + 1], width: width, height: height),
                        color: color
                    )
                )
            }
        }

        private static func appendStrokeVertices(
            rect: CGRect,
            color: SIMD4<Float>,
            lineWidth: CGFloat,
            width: Float,
            height: Float,
            pixelScale: CGFloat,
            to vertices: inout [TimelineMetalVertex]
        ) {
            let resolvedLineWidth = max(1, lineWidth)
            appendRectVertices(
                rect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: resolvedLineWidth),
                color: color,
                width: width,
                height: height,
                pixelScale: pixelScale,
                to: &vertices
            )
            appendRectVertices(
                rect: CGRect(x: rect.minX, y: rect.maxY - resolvedLineWidth, width: rect.width, height: resolvedLineWidth),
                color: color,
                width: width,
                height: height,
                pixelScale: pixelScale,
                to: &vertices
            )
            appendRectVertices(
                rect: CGRect(x: rect.minX, y: rect.minY, width: resolvedLineWidth, height: rect.height),
                color: color,
                width: width,
                height: height,
                pixelScale: pixelScale,
                to: &vertices
            )
            appendRectVertices(
                rect: CGRect(x: rect.maxX - resolvedLineWidth, y: rect.minY, width: resolvedLineWidth, height: rect.height),
                color: color,
                width: width,
                height: height,
                pixelScale: pixelScale,
                to: &vertices
            )
        }

        static func drawsBaseSegmentStroke(usesDashedStroke: Bool) -> Bool {
            !usesDashedStroke
        }

        static func pixelScale(boundsSize: CGSize, drawableSize: CGSize) -> CGFloat {
            guard boundsSize.width > 0, boundsSize.height > 0 else { return 1 }
            let widthScale = drawableSize.width / boundsSize.width
            let heightScale = drawableSize.height / boundsSize.height
            let scale = max(widthScale, heightScale)
            return scale.isFinite && scale > 0 ? scale : 1
        }

        static func pixelAlignedPoint(_ point: CGPoint, scale: CGFloat) -> CGPoint {
            CGPoint(
                x: pixelAlignedValue(point.x, scale: scale),
                y: pixelAlignedValue(point.y, scale: scale)
            )
        }

        static func pixelAlignedRect(_ rect: CGRect, scale: CGFloat) -> CGRect {
            guard rect.width > 0, rect.height > 0 else { return .null }
            let safeScale = scale.isFinite && scale > 0 ? scale : 1
            let xRange = pixelAlignedRange(lower: rect.minX, upper: rect.maxX, scale: safeScale)
            let yRange = pixelAlignedRange(lower: rect.minY, upper: rect.maxY, scale: safeScale)
            return CGRect(
                x: xRange.min,
                y: yRange.min,
                width: max(0, xRange.max - xRange.min),
                height: max(0, yRange.max - yRange.min)
            )
        }

        private static func pixelAlignedRange(
            lower: CGFloat,
            upper: CGFloat,
            scale: CGFloat
        ) -> (min: CGFloat, max: CGFloat) {
            let length = upper - lower
            guard length > 0 else { return (lower, lower) }
            if length <= 3 {
                let pixelLength = max(1, (length * scale).rounded())
                let alignedLength = pixelLength / scale
                let alignedCenter = pixelAlignedValue((lower + upper) / 2, scale: scale)
                return (alignedCenter - alignedLength / 2, alignedCenter + alignedLength / 2)
            }
            return (
                floor(lower * scale) / scale,
                ceil(upper * scale) / scale
            )
        }

        private static func pixelAlignedValue(_ value: CGFloat, scale: CGFloat) -> CGFloat {
            (value * scale).rounded() / scale
        }

        private static func roundedBufferCapacity(for byteLength: Int) -> Int {
            var capacity = 256
            while capacity < byteLength {
                capacity *= 2
            }
            return capacity
        }

        private var isAppActive: Bool {
            appStateLock.lock()
            let active = appActive
            appStateLock.unlock()
            return active
        }

        private func setAppActive(_ active: Bool) {
            appStateLock.lock()
            appActive = active
            appStateLock.unlock()
        }

        private func startObservingAppLifecycle() {
            let center = NotificationCenter.default
            appLifecycleObservers = [
                center.addObserver(
                    forName: UIApplication.didBecomeActiveNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.setAppActive(true)
                },
                center.addObserver(
                    forName: UIApplication.willEnterForegroundNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.setAppActive(true)
                },
                center.addObserver(
                    forName: UIApplication.didEnterBackgroundNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.setAppActive(false)
                }
            ]
        }

        private static func normalizedX(_ x: CGFloat, width: Float) -> Float {
            Float(x) / width * 2 - 1
        }

        private static func normalizedY(_ y: CGFloat, height: Float) -> Float {
            1 - Float(y) / height * 2
        }

        private static func normalizedPoint(_ point: CGPoint, width: Float, height: Float) -> SIMD2<Float> {
            SIMD2(normalizedX(point.x, width: width), normalizedY(point.y, height: height))
        }

        private struct StaticGeometrySignature: Equatable {
            let size: CGSize
            let pixelScale: CGFloat
            let packetStaticGeometryFingerprint: Int

            init(packet: TimelineRenderPacket, size: CGSize, pixelScale: CGFloat = 1) {
                self.size = size
                self.pixelScale = pixelScale
                packetStaticGeometryFingerprint = packet.staticGeometryFingerprint
            }
        }
    }
}

private struct TimelineMetalVertex {
    let position: SIMD2<Float>
    let color: SIMD4<Float>
}
