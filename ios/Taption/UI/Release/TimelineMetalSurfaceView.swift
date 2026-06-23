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
            guard isAppActive,
                  Self.isRenderable(view: view),
                  let device,
                  let commandQueue,
                  let drawable = view.currentDrawable,
                  let descriptor = view.currentRenderPassDescriptor,
                  let packet else {
                return
            }
            if pipelineState == nil {
                pipelineState = makePipelineState(device: device, pixelFormat: view.colorPixelFormat)
            }
            guard let pipelineState else { return }

            guard inflightSemaphore.wait(timeout: .now()) == .success else { return }
            var shouldSignalSemaphore = true
            defer {
                if shouldSignalSemaphore {
                    inflightSemaphore.signal()
                }
            }
            updateStaticVertexBufferIfNeeded(for: packet, size: view.bounds.size, device: device)
            Self.replacePlayheadVertices(for: packet, size: view.bounds.size, in: &reusablePlayheadVertices)
            guard let commandBuffer = commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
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
        }

        static func isRenderable(view: MTKView) -> Bool {
            view.window != nil
                && isRenderable(size: view.bounds.size)
                && isRenderable(size: view.drawableSize)
        }

        static func configureDrawableSize(for view: MTKView, device: MTLDevice? = nil) {
            let scale = max(1, view.window?.screen.scale ?? UIScreen.main.scale)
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
            device: MTLDevice
        ) {
            let signature = StaticGeometrySignature(packet: packet, size: size)
            guard signature != staticGeometrySignature else { return }
            staticGeometrySignature = signature
            Self.replaceStaticVertices(for: packet, size: size, in: &reusableStaticVertices)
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

        private static func replaceVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            in vertices: inout [TimelineMetalVertex]
        ) {
            replaceStaticVertices(for: packet, size: size, in: &vertices)
            appendPlayheadVertices(for: packet, size: size, to: &vertices)
        }

        private static func replaceStaticVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            in vertices: inout [TimelineMetalVertex]
        ) {
            let width = max(1, Float(size.width))
            let height = max(1, Float(size.height))
            vertices.removeAll(keepingCapacity: true)
            vertices.reserveCapacity(
                packet.rectPrimitives.count * 6
                    + packet.polygonPrimitives.reduce(0) { $0 + max(0, $1.points.count - 2) * 3 }
                    + packet.segments.count * 30
            )
            for primitive in packet.rectPrimitives where !primitive.role.drawsAboveSegments {
                appendRectVertices(
                    rect: primitive.rect,
                    color: primitive.fill.simd,
                    width: width,
                    height: height,
                    to: &vertices
                )
            }
            for segment in packet.segments {
                appendRectVertices(
                    rect: segment.rect,
                    color: segment.fill.simd,
                    width: width,
                    height: height,
                    to: &vertices
                )
                if Self.drawsBaseSegmentStroke(usesDashedStroke: segment.usesDashedStroke) {
                    appendStrokeVertices(
                        rect: segment.rect,
                        color: segment.stroke.simd,
                        lineWidth: segment.lineWidth,
                        width: width,
                        height: height,
                        to: &vertices
                    )
                }
            }
            for primitive in packet.polygonPrimitives {
                appendPolygonVertices(
                    points: primitive.points,
                    color: primitive.fill.simd,
                    width: width,
                    height: height,
                    to: &vertices
                )
            }
            for primitive in packet.rectPrimitives where primitive.role.drawsAboveSegments {
                appendRectVertices(
                    rect: primitive.rect,
                    color: primitive.fill.simd,
                    width: width,
                    height: height,
                    to: &vertices
                )
            }
        }

        private static func replacePlayheadVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            in vertices: inout [TimelineMetalVertex]
        ) {
            vertices.removeAll(keepingCapacity: true)
            appendPlayheadVertices(for: packet, size: size, to: &vertices)
        }

        private static func appendPlayheadVertices(
            for packet: TimelineRenderPacket,
            size: CGSize,
            to vertices: inout [TimelineMetalVertex]
        ) {
            if packet.playhead.isVisible {
                let width = max(1, Float(size.width))
                let height = max(1, Float(size.height))
                vertices.reserveCapacity(vertices.count + packet.playhead.rects.count * 6)
                for primitive in packet.playhead.rects {
                    appendRectVertices(
                        rect: primitive.rect,
                        color: primitive.fill.simd,
                        width: width,
                        height: height,
                        to: &vertices
                    )
                }
            }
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
            to vertices: inout [TimelineMetalVertex]
        ) {
            let minX = normalizedX(rect.minX, width: width)
            let maxX = normalizedX(rect.maxX, width: width)
            let minY = normalizedY(rect.minY, height: height)
            let maxY = normalizedY(rect.maxY, height: height)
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
            to vertices: inout [TimelineMetalVertex]
        ) {
            guard points.count >= 3 else { return }
            let first = normalizedPoint(points[0], width: width, height: height)
            for index in 1..<(points.count - 1) {
                vertices.append(TimelineMetalVertex(position: first, color: color))
                vertices.append(
                    TimelineMetalVertex(
                        position: normalizedPoint(points[index], width: width, height: height),
                        color: color
                    )
                )
                vertices.append(
                    TimelineMetalVertex(
                        position: normalizedPoint(points[index + 1], width: width, height: height),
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
            to vertices: inout [TimelineMetalVertex]
        ) {
            let resolvedLineWidth = max(1, lineWidth)
            appendRectVertices(
                rect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: resolvedLineWidth),
                color: color,
                width: width,
                height: height,
                to: &vertices
            )
            appendRectVertices(
                rect: CGRect(x: rect.minX, y: rect.maxY - resolvedLineWidth, width: rect.width, height: resolvedLineWidth),
                color: color,
                width: width,
                height: height,
                to: &vertices
            )
            appendRectVertices(
                rect: CGRect(x: rect.minX, y: rect.minY, width: resolvedLineWidth, height: rect.height),
                color: color,
                width: width,
                height: height,
                to: &vertices
            )
            appendRectVertices(
                rect: CGRect(x: rect.maxX - resolvedLineWidth, y: rect.minY, width: resolvedLineWidth, height: rect.height),
                color: color,
                width: width,
                height: height,
                to: &vertices
            )
        }

        static func drawsBaseSegmentStroke(usesDashedStroke: Bool) -> Bool {
            !usesDashedStroke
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
            let rectPrimitives: [TimelineRenderRectPrimitive]
            let polygonPrimitives: [TimelineRenderPolygonPrimitive]
            let segments: [TimelineRenderSegmentPrimitive]

            init(packet: TimelineRenderPacket, size: CGSize) {
                self.size = size
                rectPrimitives = packet.rectPrimitives
                polygonPrimitives = packet.polygonPrimitives
                segments = packet.segments
            }
        }
    }
}

private struct TimelineMetalVertex {
    let position: SIMD2<Float>
    let color: SIMD4<Float>
}
