@preconcurrency import AVFoundation
import CoreImage
import CoreVideo
import Foundation
import TaptionCoreEngine

nonisolated final class NLETransitionVideoCompositionInstruction: NSObject,
    AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    nonisolated enum Operation: @unchecked Sendable {
        case black
        case source(
            trackID: CMPersistentTrackID,
            transform: CGAffineTransform
        )
        case transition(
            leftTrackID: CMPersistentTrackID,
            leftTransform: CGAffineTransform,
            rightTrackID: CMPersistentTrackID,
            rightTransform: CGAffineTransform,
            effect: NLEMultisourceTransitionRenderPlan.EffectPlan?,
            framesBeforeEditPoint: Int,
            durationFrames: Int,
            timelineFPS: Double
        )
    }

    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening: Bool
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let operation: Operation
    let renderColorSpace: CGColorSpace?
    let inputColorSpaceByTrackID: [CMPersistentTrackID: CGColorSpace]

    init(
        timeRange: CMTimeRange,
        operation: Operation,
        renderColorSpace: CGColorSpace? = nil,
        inputColorSpaceByTrackID: [CMPersistentTrackID: CGColorSpace] = [:]
    ) {
        self.timeRange = timeRange
        self.operation = operation
        self.renderColorSpace = renderColorSpace
        self.inputColorSpaceByTrackID = inputColorSpaceByTrackID
        switch operation {
        case .black:
            containsTweening = false
            requiredSourceTrackIDs = []
        case .source(let trackID, _):
            containsTweening = false
            requiredSourceTrackIDs = [NSNumber(value: trackID)]
        case .transition(
            let leftTrackID,
            _,
            let rightTrackID,
            _,
            _,
            _,
            _,
            _
        ):
            containsTweening = true
            requiredSourceTrackIDs = [
                NSNumber(value: leftTrackID),
                NSNumber(value: rightTrackID)
            ]
        }
        super.init()
    }
}

nonisolated final class NLETransitionVideoCompositor: NSObject,
    AVVideoCompositing, @unchecked Sendable {
    let sourcePixelBufferAttributes: [String: any Sendable]? = [
        kCVPixelBufferPixelFormatTypeKey as String:
            [
                Int(kCVPixelFormatType_64RGBAHalf),
                Int(kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange),
                Int(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
                Int(kCVPixelFormatType_32BGRA)
            ],
        kCVPixelBufferMetalCompatibilityKey as String: true
    ]
    let requiredPixelBufferAttributesForRenderContext:
        [String: any Sendable] = [
            kCVPixelBufferPixelFormatTypeKey as String:
                Int(kCVPixelFormatType_64RGBAHalf),
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]
    let supportsWideColorSourceFrames = true
    let supportsHDRSourceFrames = true
    let canConformColorOfSourceFrames = true

    private let context = CIContext(options: [
        .cacheIntermediates: false
    ])
    private let fallbackColorSpace = CGColorSpace(
        name: CGColorSpace.extendedLinearITUR_2020
    ) ?? CGColorSpaceCreateDeviceRGB()

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(
        _ asyncVideoCompositionRequest: AVAsynchronousVideoCompositionRequest
    ) {
        guard let instruction = asyncVideoCompositionRequest.videoCompositionInstruction
            as? NLETransitionVideoCompositionInstruction,
              let destination = asyncVideoCompositionRequest.renderContext.newPixelBuffer() else {
            asyncVideoCompositionRequest.finish(
                with: NLETransitionVideoCompositorError.invalidRequest
            )
            return
        }
        do {
            let bounds = CGRect(
                origin: .zero,
                size: asyncVideoCompositionRequest.renderContext.size
            )
            let image = try composedImage(
                for: instruction,
                request: asyncVideoCompositionRequest,
                bounds: bounds
            ).cropped(to: bounds)
            context.render(
                image,
                to: destination,
                bounds: bounds,
                colorSpace: instruction.renderColorSpace
                    ?? CVImageBufferGetColorSpace(destination)?.takeUnretainedValue()
                    ?? fallbackColorSpace
            )
            asyncVideoCompositionRequest.finish(
                withComposedVideoFrame: destination
            )
        } catch {
            asyncVideoCompositionRequest.finish(with: error)
        }
    }

    func cancelAllPendingVideoCompositionRequests() {}

    private func composedImage(
        for instruction: NLETransitionVideoCompositionInstruction,
        request: AVAsynchronousVideoCompositionRequest,
        bounds: CGRect
    ) throws -> CIImage {
        let black = solidColor(.black, bounds: bounds)
        switch instruction.operation {
        case .black:
            return black
        case .source(let trackID, let transform):
            return try sourceImage(
                trackID: trackID,
                transform: transform,
                request: request,
                bounds: bounds,
                background: black,
                fallbackColorSpace: instruction.inputColorSpaceByTrackID[trackID]
                    ?? instruction.renderColorSpace
            )
        case .transition(
            let leftTrackID,
            let leftTransform,
            let rightTrackID,
            let rightTransform,
            let effect,
            let framesBeforeEditPoint,
            let durationFrames,
            let timelineFPS
        ):
            let left = try sourceImage(
                trackID: leftTrackID,
                transform: leftTransform,
                request: request,
                bounds: bounds,
                background: black,
                fallbackColorSpace: instruction.inputColorSpaceByTrackID[leftTrackID]
                    ?? instruction.renderColorSpace
            )
            let right = try sourceImage(
                trackID: rightTrackID,
                transform: rightTransform,
                request: request,
                bounds: bounds,
                background: black,
                fallbackColorSpace: instruction.inputColorSpaceByTrackID[rightTrackID]
                    ?? instruction.renderColorSpace
            )
            let elapsed = CMTimeGetSeconds(
                CMTimeSubtract(request.compositionTime, instruction.timeRange.start)
            )
            let frameOffset = Int(
                (elapsed * FrameClockSync.normalizeFPS(timelineFPS)).rounded()
            )
            let plan = Self.framePlan(
                effect: effect,
                frameOffset: frameOffset,
                durationFrames: durationFrames,
                framesBeforeEditPoint: framesBeforeEditPoint
            )
            return Self.composedTransitionImage(
                left: left,
                right: right,
                composite: plan.composite,
                bounds: bounds
            )
        }
    }

    private func sourceImage(
        trackID: CMPersistentTrackID,
        transform: CGAffineTransform,
        request: AVAsynchronousVideoCompositionRequest,
        bounds: CGRect,
        background: CIImage,
        fallbackColorSpace: CGColorSpace?
    ) throws -> CIImage {
        guard let buffer = request.sourceFrame(byTrackID: trackID) else {
            throw NLETransitionVideoCompositorError.missingSourceFrame(trackID)
        }
        let sourceColorSpace = CVImageBufferGetColorSpace(buffer)?
            .takeUnretainedValue() ?? fallbackColorSpace
        let image = if let sourceColorSpace {
            CIImage(
                cvPixelBuffer: buffer,
                options: [.colorSpace: sourceColorSpace]
            )
        } else {
            CIImage(cvPixelBuffer: buffer)
        }
        // AVFoundation track and render-context transforms use a top-left
        // origin; Core Image's image space uses a bottom-left origin. Applying
        // either matrix directly reverses rotation/mirroring for camera media.
        let orientedTransform = Self.coreImageTransform(
            fromTopLeft: transform,
            sourceHeight: image.extent.height,
            destinationHeight: bounds.height
        )
        let renderTransform = Self.coreImageTransform(
            fromTopLeft: request.renderContext.renderTransform,
            sourceHeight: bounds.height,
            destinationHeight: bounds.height
        )
        return image
            .transformed(by: orientedTransform)
            .transformed(by: renderTransform)
            .composited(over: background)
            .cropped(to: bounds)
    }

    private static func coreImageTransform(
        fromTopLeft transform: CGAffineTransform,
        sourceHeight: CGFloat,
        destinationHeight: CGFloat
    ) -> CGAffineTransform {
        CGAffineTransform(
            a: transform.a,
            b: -transform.b,
            c: -transform.c,
            d: transform.d,
            tx: transform.c * sourceHeight + transform.tx,
            ty: destinationHeight - transform.d * sourceHeight - transform.ty
        )
    }

    /// Resolves the package-owned frame plan for one overlap frame. An
    /// effect that cannot execute keeps the semantic edit point as a hard cut.
    nonisolated static func framePlan(
        effect: NLEMultisourceTransitionRenderPlan.EffectPlan?,
        frameOffset: Int,
        durationFrames: Int,
        framesBeforeEditPoint: Int
    ) -> NLETransitionVideoFramePlan {
        if let effect,
           let plan = NLETransitionEffectDispatch.videoFrame(
               kind: effect.descriptor.kind,
               parameters: effect.parameters,
               frameOffset: frameOffset,
               durationFrames: durationFrames
           ) {
            return plan
        }
        return NLETransitionEffectDispatch.hardCutFrame(
            frameOffset: frameOffset,
            durationFrames: durationFrames,
            framesBeforeEditPoint: framesBeforeEditPoint
        )
    }

    /// Materializes one package composite. `left` and `right` must already be
    /// oriented, opaque and cropped to `bounds`. All geometry is derived from
    /// the plan; this renderer adds no effect curve of its own.
    nonisolated static func composedTransitionImage(
        left: CIImage,
        right: CIImage,
        composite: NLETransitionFrameComposite,
        bounds: CGRect
    ) -> CIImage {
        let black = solidImage(red: 0, green: 0, blue: 0, bounds: bounds)
        switch composite {
        case .source(let showsRight):
            return showsRight ? right : left
        case .crossBlend(let weight):
            return blend(left: left, right: right, weight: weight, bounds: bounds)
        case .dip(let color, let leftWeight, let colorWeight, let rightWeight):
            let dip = solidImage(
                red: color.red,
                green: color.green,
                blue: color.blue,
                bounds: bounds
            )
            if leftWeight > 0 || rightWeight <= 0 {
                return blend(left: left, right: dip, weight: colorWeight, bounds: bounds)
            }
            return blend(left: dip, right: right, weight: rightWeight, bounds: bounds)
        case .mask(let plan):
            return blend(
                left: left,
                right: right,
                mask: maskImage(plan, bounds: bounds)
            )
        case .lumaKey(let plan):
            return blend(
                left: left,
                right: right,
                mask: lumaMask(from: left, plan: plan, bounds: bounds)
            )
        case .layers(let leftPlacement, let rightPlacement, let rightOnTop, let opacity):
            let placedLeft = placed(left, leftPlacement, bounds: bounds)
            let placedRight = placed(right, rightPlacement, bounds: bounds)
            let bottom = (rightOnTop ? placedLeft : placedRight)
                .composited(over: black)
                .cropped(to: bounds)
            let top = rightOnTop ? placedRight : placedLeft
            let value = min(1, max(0, opacity))
            // CIColorMatrix works on unpremultiplied color, so scaling alpha
            // alone yields `top * value + bottom * (1 - value)`.
            let fadedTop = value >= 1 ? top : top.applyingFilter(
                "CIColorMatrix",
                parameters: [
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: value)
                ]
            )
            return fadedTop.composited(over: bottom).cropped(to: bounds)
        case .blurredCrossBlend(let weight, let fraction):
            let radius = max(0, fraction) * min(bounds.width, bounds.height)
            return blend(
                left: blurred(left, radius: radius, bounds: bounds),
                right: blurred(right, radius: radius, bounds: bounds),
                weight: weight,
                bounds: bounds
            )
        }
    }

    private nonisolated static func blend(
        left: CIImage,
        right: CIImage,
        weight: Double,
        bounds: CGRect
    ) -> CIImage {
        return blend(
            left: left,
            right: right,
            mask: linearMaskValue(weight, bounds: bounds)
        )
    }

    private nonisolated static let linearWorkingColorSpace =
        CGColorSpace(name: CGColorSpace.extendedLinearSRGB)

    /// A constant mask whose value reaches the blend unchanged. A plain
    /// `CIColor(red:green:blue:)` is sRGB-encoded and would be linearized by
    /// color management, turning a 50% weight into about 21%.
    private nonisolated static func linearMaskValue(
        _ weight: Double,
        bounds: CGRect
    ) -> CIImage {
        let value = min(1, max(0, weight))
        guard let space = linearWorkingColorSpace,
              let color = CIColor(
                  red: value,
                  green: value,
                  blue: value,
                  alpha: 1,
                  colorSpace: space
              ) else {
            return solidImage(red: value, green: value, blue: value, bounds: bounds)
        }
        return CIImage(color: color).cropped(to: bounds)
    }

    private nonisolated static func blend(
        left: CIImage,
        right: CIImage,
        mask: CIImage
    ) -> CIImage {
        right.applyingFilter(
            "CIBlendWithMask",
            parameters: [
                kCIInputBackgroundImageKey: left,
                kCIInputMaskImageKey: mask
            ]
        )
    }

    /// Top-left normalized point to Core Image space.
    private nonisolated static func ciPoint(
        x: Double,
        y: Double,
        bounds: CGRect
    ) -> CGPoint {
        CGPoint(x: bounds.minX + x, y: bounds.maxY - y)
    }

    private nonisolated static func maskImage(
        _ plan: NLETransitionMaskPlan,
        bounds: CGRect
    ) -> CIImage {
        let width = Double(bounds.width)
        let height = Double(bounds.height)
        // B is shown where the field value is below the edge. An inverted field
        // shows B where the raw value is above `1 - edge`.
        let threshold = plan.invertsField ? 1 - plan.edge : plan.edge
        let lowColor = plan.invertsField ? CIColor.black : CIColor.white
        let highColor = plan.invertsField ? CIColor.white : CIColor.black
        switch plan.field {
        case .directional(let ux, let uy):
            let span = width * abs(ux) + height * abs(uy)
            guard span > 0 else { return solidImage(red: 0, green: 0, blue: 0, bounds: bounds) }
            let feather = max(plan.feather, 0.5 / span)
            let originX = ux >= 0 ? 0 : width
            let originY = uy >= 0 ? 0 : height
            func point(_ s: Double) -> CGPoint {
                ciPoint(
                    x: originX + ux * s * span,
                    y: originY + uy * s * span,
                    bounds: bounds
                )
            }
            return linearGradient(
                from: point(threshold - feather),
                lowColor,
                to: point(threshold + feather),
                highColor,
                bounds: bounds
            )
        case .centerSplit(let verticalSeam):
            let half = verticalSeam ? width / 2 : height / 2
            let feather = max(plan.feather, 0.5 / max(1, half))
            let center = ciPoint(x: width / 2, y: height / 2, bounds: bounds)
            func gradient(sign: Double) -> CIImage {
                func point(_ s: Double) -> CGPoint {
                    verticalSeam
                        ? CGPoint(x: center.x + sign * s * half, y: center.y)
                        : CGPoint(x: center.x, y: center.y + sign * s * half)
                }
                return linearGradient(
                    from: point(threshold - feather),
                    lowColor,
                    to: point(threshold + feather),
                    highColor,
                    bounds: bounds
                )
            }
            // The slice is the left (or bottom, in Core Image space) half.
            let halves = verticalSeam
                ? bounds.divided(atDistance: bounds.width / 2, from: .minXEdge)
                : bounds.divided(atDistance: bounds.height / 2, from: .minYEdge)
            return gradient(sign: 1).cropped(to: halves.remainder)
                .composited(over: gradient(sign: -1).cropped(to: halves.slice))
                .cropped(to: bounds)
        case .radial(let centerX, let centerY):
            let cx = width * centerX
            let cy = height * (1 - centerY)
            let farthest = [
                hypot(cx, cy),
                hypot(width - cx, cy),
                hypot(cx, height - cy),
                hypot(width - cx, height - cy)
            ].max() ?? 1
            let feather = max(plan.feather, 0.5 / max(1, farthest))
            return CIFilter(
                name: "CIRadialGradient",
                parameters: [
                    "inputCenter": CIVector(cgPoint: ciPoint(x: cx, y: cy, bounds: bounds)),
                    "inputRadius0": max(0, (threshold - feather) * farthest),
                    "inputRadius1": max(0, (threshold + feather) * farthest),
                    "inputColor0": lowColor,
                    "inputColor1": highColor
                ]
            )?.outputImage?.cropped(to: bounds)
                ?? solidImage(red: 0, green: 0, blue: 0, bounds: bounds)
        case .rectangular(let centerX, let centerY):
            let cx = width * centerX
            let cy = height * (1 - centerY)
            let extentX = max(0, threshold) * max(cx, width - cx)
            let extentY = max(0, threshold) * max(cy, height - cy)
            let origin = ciPoint(x: cx - extentX, y: cy + extentY, bounds: bounds)
            let rect = CGRect(
                x: origin.x,
                y: origin.y,
                width: 2 * extentX,
                height: 2 * extentY
            )
            let inside = CIImage(color: lowColor).cropped(to: rect)
            return inside
                .composited(over: CIImage(color: highColor))
                .cropped(to: bounds)
        }
    }

    private nonisolated static func linearGradient(
        from point0: CGPoint,
        _ color0: CIColor,
        to point1: CGPoint,
        _ color1: CIColor,
        bounds: CGRect
    ) -> CIImage {
        CIFilter(
            name: "CILinearGradient",
            parameters: [
                "inputPoint0": CIVector(cgPoint: point0),
                "inputPoint1": CIVector(cgPoint: point1),
                "inputColor0": color0,
                "inputColor1": color1
            ]
        )?.outputImage?.cropped(to: bounds)
            ?? solidImage(red: 0, green: 0, blue: 0, bounds: bounds)
    }

    private nonisolated static func lumaMask(
        from image: CIImage,
        plan: NLETransitionLumaKeyPlan,
        bounds: CGRect
    ) -> CIImage {
        let weights = NLETransitionLumaKeyPlan.lumaWeights
        let slope = plan.slope
        let row = CIVector(
            x: weights.red * slope,
            y: weights.green * slope,
            z: weights.blue * slope,
            w: 0
        )
        let bias = 0.5 - plan.threshold * slope
        return image.applyingFilter(
            "CIColorMatrix",
            parameters: [
                "inputRVector": row,
                "inputGVector": row,
                "inputBVector": row,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0)
            ]
        ).applyingFilter(
            "CIColorClamp",
            parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ]
        ).cropped(to: bounds)
    }

    /// Uniform scale about the frame center, then a fractional offset in
    /// top-left space (`+y` down).
    private nonisolated static func placed(
        _ image: CIImage,
        _ placement: NLETransitionLayerPlacement,
        bounds: CGRect
    ) -> CIImage {
        let scale = max(0.01, placement.scale)
        let transform = CGAffineTransform(
            translationX: bounds.midX + placement.offsetX * bounds.width,
            y: bounds.midY - placement.offsetY * bounds.height
        ).scaledBy(x: scale, y: scale)
            .translatedBy(x: -bounds.midX, y: -bounds.midY)
        return image.transformed(by: transform)
    }

    private nonisolated static func blurred(
        _ image: CIImage,
        radius: Double,
        bounds: CGRect
    ) -> CIImage {
        guard radius > 0.001 else { return image }
        return image.clampedToExtent().applyingFilter(
            "CIGaussianBlur",
            parameters: [kCIInputRadiusKey: radius]
        ).cropped(to: bounds)
    }

    private nonisolated static func solidImage(
        red: Double,
        green: Double,
        blue: Double,
        bounds: CGRect
    ) -> CIImage {
        CIImage(color: CIColor(red: red, green: green, blue: blue))
            .cropped(to: bounds)
    }

    private func solidColor(_ color: CIColor, bounds: CGRect) -> CIImage {
        CIImage(color: color).cropped(to: bounds)
    }
}

private nonisolated enum NLETransitionVideoCompositorError: LocalizedError {
    case invalidRequest
    case missingSourceFrame(CMPersistentTrackID)

    var errorDescription: String? {
        switch self {
        case .invalidRequest:
            return AppUIStrings.transitionCompositorInvalidRequestMessage
        case .missingSourceFrame:
            return AppUIStrings.transitionCompositorMissingSourceFrameMessage
        }
    }
}
