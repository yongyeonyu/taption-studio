import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import Metal
import os

/// Core Image compositor backed by Metal when available, with an automatic
/// software `CIContext` fallback when background GPU access is unavailable
/// (`BGRESM1224`, `A4`). VideoToolbox encoding still runs on the Media Engine.
public nonisolated final class HardwareVideoCompositor: @unchecked Sendable {
    private static let space709 = CGColorSpace(name: CGColorSpace.itur_709)
    private static let space2020 = CGColorSpace(name: CGColorSpace.itur_2020)
    private let gpuContext: CIContext?
    private let softwareContextLock = OSAllocatedUnfairLock<CIContext?>(initialState: nil)
    private let prefersSoftwareRenderer: (@Sendable () -> Bool)?
    public let backend: String

    public convenience init() {
        self.init(prefersSoftwareRenderer: nil)
    }

    public init(prefersSoftwareRenderer: (@Sendable () -> Bool)?) {
        self.prefersSoftwareRenderer = prefersSoftwareRenderer
        if let device = MTLCreateSystemDefaultDevice() {
            gpuContext = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
            backend = "CoreImage/Metal"
        } else {
            gpuContext = nil
            backend = "CoreImage/CPU"
        }
    }

    /// Exposed for diagnostics/tests so callers can verify which renderer path
    /// handles the next frame without allocating a GPU command buffer.
    public var usesSoftwareRendererForNextFrame: Bool {
        gpuContext == nil || prefersSoftwareRenderer?() == true
    }

    private func softwareContext() -> CIContext {
        softwareContextLock.withLock { cached in
            if let cached { return cached }
            let created = CIContext(options: [
                .useSoftwareRenderer: true,
                .cacheIntermediates: false
            ])
            cached = created
            return created
        }
    }

    public func render(
        _ image: CIImage,
        to pixelBuffer: CVPixelBuffer,
        bounds: CGRect,
        colorSpace: HEVCEncodeParameters.ColorSpace
    ) {
        Self.applyColorAttachments(to: pixelBuffer, colorSpace: colorSpace)
        let activeContext = usesSoftwareRendererForNextFrame
            ? softwareContext()
            : (gpuContext ?? softwareContext())
        activeContext.render(
            image,
            to: pixelBuffer,
            bounds: bounds,
            colorSpace: Self.outputCGColorSpace(for: colorSpace)
        )
    }

    public static func outputCGColorSpace(
        for colorSpace: HEVCEncodeParameters.ColorSpace
    ) -> CGColorSpace? {
        switch colorSpace {
        case .bt709:
            return space709
        case .bt2020PQ, .bt2020HLG:
            return space2020
        }
    }

    public static func applyColorAttachments(
        to pixelBuffer: CVPixelBuffer,
        colorSpace: HEVCEncodeParameters.ColorSpace
    ) {
        let values: (CFString, CFString, CFString)
        switch colorSpace {
        case .bt709:
            values = (
                kCVImageBufferColorPrimaries_ITU_R_709_2,
                kCVImageBufferTransferFunction_ITU_R_709_2,
                kCVImageBufferYCbCrMatrix_ITU_R_709_2
            )
        case .bt2020PQ:
            values = (
                kCVImageBufferColorPrimaries_ITU_R_2020,
                kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ,
                kCVImageBufferYCbCrMatrix_ITU_R_2020
            )
        case .bt2020HLG:
            values = (
                kCVImageBufferColorPrimaries_ITU_R_2020,
                kCVImageBufferTransferFunction_ITU_R_2100_HLG,
                kCVImageBufferYCbCrMatrix_ITU_R_2020
            )
        }
        CVBufferSetAttachment(pixelBuffer, kCVImageBufferColorPrimariesKey, values.0, .shouldPropagate)
        CVBufferSetAttachment(pixelBuffer, kCVImageBufferTransferFunctionKey, values.1, .shouldPropagate)
        CVBufferSetAttachment(pixelBuffer, kCVImageBufferYCbCrMatrixKey, values.2, .shouldPropagate)
    }
}
