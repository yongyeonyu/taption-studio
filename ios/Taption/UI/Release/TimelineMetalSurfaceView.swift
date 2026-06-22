import Darwin
import Dispatch
import Metal
import MetalKit
import SwiftUI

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
        view.framebufferOnly = true
        view.enableSetNeedsDisplay = true
        view.isPaused = true
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.packet = packet
        uiView.isPaused = false
        uiView.setNeedsDisplay()
        uiView.isPaused = true
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        fileprivate let device = MTLCreateSystemDefaultDevice()
        private lazy var commandQueue = device?.makeCommandQueue()
        private var pipelineState: MTLRenderPipelineState?
        private let inflightSemaphore = DispatchSemaphore(value: 3)
        private var reusableVertices: [TimelineMetalVertex] = []
        private var vertexBuffer: MTLBuffer?
        private var vertexBufferCapacity = 0
        var packet: TimelineRenderPacket?

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let device,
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

            Self.replaceVertices(for: packet, size: view.bounds.size, in: &reusableVertices)
            guard inflightSemaphore.wait(timeout: .now()) == .success else { return }
            var shouldSignalSemaphore = true
            defer {
                if shouldSignalSemaphore {
                    inflightSemaphore.signal()
                }
            }
            guard let commandBuffer = commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
                return
            }

            if !reusableVertices.isEmpty,
               let vertexBuffer = makeVertexBuffer(for: reusableVertices, device: device) {
                encoder.setRenderPipelineState(pipelineState)
                encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: reusableVertices.count)
            }
            encoder.endEncoding()
            commandBuffer.addCompletedHandler { [inflightSemaphore] _ in
                inflightSemaphore.signal()
            }
            shouldSignalSemaphore = false
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }

        private func makeVertexBuffer(
            for vertices: [TimelineMetalVertex],
            device: MTLDevice
        ) -> MTLBuffer? {
            let byteLength = MemoryLayout<TimelineMetalVertex>.stride * vertices.count
            guard byteLength > 0 else { return nil }
            if vertexBuffer == nil || vertexBufferCapacity < byteLength {
                vertexBufferCapacity = Self.roundedBufferCapacity(for: byteLength)
                vertexBuffer = device.makeBuffer(length: vertexBufferCapacity, options: .storageModeShared)
            }
            guard let vertexBuffer else { return nil }
            vertices.withUnsafeBytes { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress else { return }
                memcpy(vertexBuffer.contents(), baseAddress, byteLength)
            }
            return vertexBuffer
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
            let width = max(1, Float(size.width))
            let height = max(1, Float(size.height))
            vertices.removeAll(keepingCapacity: true)
            vertices.reserveCapacity(packet.segments.count * 30 + 6)
            for segment in packet.segments {
                appendRectVertices(
                    rect: segment.rect,
                    color: segment.fill.simd,
                    width: width,
                    height: height,
                    to: &vertices
                )
                appendStrokeVertices(
                    rect: segment.rect,
                    color: segment.stroke.simd,
                    lineWidth: segment.lineWidth,
                    width: width,
                    height: height,
                    to: &vertices
                )
            }
            if packet.playhead.isVisible {
                appendRectVertices(
                    rect: CGRect(
                        x: packet.playhead.contentX - 1,
                        y: 0,
                        width: 2,
                        height: CGFloat(height)
                    ),
                    color: SIMD4(1, 0.18, 0.18, 1),
                    width: width,
                    height: height,
                    to: &vertices
                )
            }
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
            vertices.append(contentsOf: [
                TimelineMetalVertex(position: SIMD2(minX, minY), color: color),
                TimelineMetalVertex(position: SIMD2(maxX, minY), color: color),
                TimelineMetalVertex(position: SIMD2(minX, maxY), color: color),
                TimelineMetalVertex(position: SIMD2(maxX, minY), color: color),
                TimelineMetalVertex(position: SIMD2(maxX, maxY), color: color),
                TimelineMetalVertex(position: SIMD2(minX, maxY), color: color)
            ])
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

        private static func roundedBufferCapacity(for byteLength: Int) -> Int {
            var capacity = 256
            while capacity < byteLength {
                capacity *= 2
            }
            return capacity
        }

        private static func normalizedX(_ x: CGFloat, width: Float) -> Float {
            Float(x) / width * 2 - 1
        }

        private static func normalizedY(_ y: CGFloat, height: Float) -> Float {
            1 - Float(y) / height * 2
        }
    }
}

private struct TimelineMetalVertex {
    let position: SIMD2<Float>
    let color: SIMD4<Float>
}
