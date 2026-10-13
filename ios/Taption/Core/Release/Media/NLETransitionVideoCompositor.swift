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
            editPointFrame: Int,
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
            let editPointFrame,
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
            let frameOffset = max(
                0,
                min(
                    max(0, durationFrames - 1),
                    Int((elapsed * FrameClockSync.normalizeFPS(timelineFPS)).rounded())
                )
            )
            let progress = durationFrames <= 1
                ? 0.5
                : Double(frameOffset) / Double(durationFrames - 1)
            return transitionImage(
                left: left,
                right: right,
                black: black,
                effect: effect,
                progress: progress,
                selectsRightForHardCut:
                    request.compositionTime >= FrameClockSync.cmTime(
                        for: editPointFrame,
                        fps: timelineFPS
                    ),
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

    private func transitionImage(
        left: CIImage,
        right: CIImage,
        black: CIImage,
        effect: NLEMultisourceTransitionRenderPlan.EffectPlan?,
        progress rawProgress: Double,
        selectsRightForHardCut: Bool,
        bounds: CGRect
    ) -> CIImage {
        guard let effect else {
            return selectsRightForHardCut ? right : left
        }
        let values = Dictionary(
            effect.parameters.map { ($0.key, $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        let progress = easedProgress(
            rawProgress,
            easing: values["easing"]
        )
        switch effect.descriptor.videoStrategy {
        case .linearCrossDissolve:
            return blend(left: left, right: right, progress: progress, bounds: bounds)
        case .dipToColor:
            let color = parsedColor(values["color"]) ?? .black
            let dip = solidColor(color, bounds: bounds)
            let midpoint = clampedDouble(values["midpoint"], fallback: 0.5)
            if progress <= midpoint {
                let local = midpoint > 0 ? progress / midpoint : 1
                return blend(left: left, right: dip, progress: local, bounds: bounds)
            }
            let local = midpoint < 1
                ? (progress - midpoint) / (1 - midpoint)
                : 1
            return blend(left: dip, right: right, progress: local, bounds: bounds)
        case .linearWipe:
            let mask = linearWipeMask(
                progress: values["reverse"] == "true" ? 1 - progress : progress,
                direction: values["direction"] ?? "leftToRight",
                softness: clampedDouble(values["softness"], fallback: 0),
                bounds: bounds
            )
            return blend(left: left, right: right, mask: mask)
        case .push:
            let offsets = directionalOffsets(
                values["direction"] ?? "left",
                progress: progress,
                bounds: bounds
            )
            return right.transformed(
                by: CGAffineTransform(
                    translationX: offsets.incoming.dx,
                    y: offsets.incoming.dy
                )
            ).composited(over: left.transformed(
                by: CGAffineTransform(
                    translationX: offsets.outgoing.dx,
                    y: offsets.outgoing.dy
                )
            ).composited(over: black)).cropped(to: bounds)
        case .slide:
            let offsets = directionalOffsets(
                values["direction"] ?? "left",
                progress: progress,
                bounds: bounds
            )
            return right.transformed(
                by: CGAffineTransform(
                    translationX: offsets.incoming.dx,
                    y: offsets.incoming.dy
                )
            ).composited(over: left).cropped(to: bounds)
        case .crossZoom:
            let amount = max(
                0,
                clampedDouble(values["zoomAmount"], fallback: 0.2)
            )
            let emphasis = values["emphasis"] ?? "both"
            let leftScale = emphasis == "in" ? 1 : 1 + amount * progress
            let rightScale = emphasis == "out"
                ? 1
                : 1 + amount * (1 - progress)
            return blend(
                left: scaled(left, scale: leftScale, bounds: bounds),
                right: scaled(right, scale: rightScale, bounds: bounds),
                progress: progress,
                bounds: bounds
            )
        case .blurDissolve:
            let strength = max(
                0,
                boundedDouble(
                    values["blurStrength"],
                    fallback: 20,
                    range: 0...40
                )
            )
            let radius = sin(.pi * progress) * strength
            return blend(
                left: blurred(left, radius: radius, bounds: bounds),
                right: blurred(right, radius: radius, bounds: bounds),
                progress: progress,
                bounds: bounds
            )
        case .lumaFade:
            let mask = lumaMask(
                from: left,
                progress: progress,
                order: values["order"] ?? "lightToDark",
                softness: clampedDouble(values["softness"], fallback: 0.1),
                bounds: bounds
            )
            return blend(left: left, right: right, mask: mask)
        case .circleIris:
            let mask = irisMask(
                progress: progress,
                centerX: clampedDouble(values["centerX"], fallback: 0.5),
                centerY: clampedDouble(values["centerY"], fallback: 0.5),
                reverse: values["reverse"] == "true",
                softness: clampedDouble(values["softness"], fallback: 0.02),
                bounds: bounds
            )
            return blend(left: left, right: right, mask: mask)
        default:
            return selectsRightForHardCut ? right : left
        }
    }

    private func blend(
        left: CIImage,
        right: CIImage,
        progress: Double,
        bounds: CGRect
    ) -> CIImage {
        let value = min(1, max(0, progress))
        return blend(
            left: left,
            right: right,
            mask: solidColor(
                CIColor(red: value, green: value, blue: value),
                bounds: bounds
            )
        )
    }

    private func blend(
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

    private func linearWipeMask(
        progress: Double,
        direction: String,
        softness: Double,
        bounds: CGRect
    ) -> CIImage {
        let progress = min(1, max(0, progress))
        if progress <= 0 {
            return solidColor(.black, bounds: bounds)
        }
        if progress >= 1 {
            return solidColor(.white, bounds: bounds)
        }
        let feather = max(0.5, max(bounds.width, bounds.height) * min(1, max(0, softness)))
        let point0: CGPoint
        let point1: CGPoint
        switch direction {
        case "rightToLeft":
            let x = bounds.maxX - bounds.width * progress
            point0 = CGPoint(x: x + feather, y: bounds.midY)
            point1 = CGPoint(x: x - feather, y: bounds.midY)
        case "topToBottom":
            let y = bounds.maxY - bounds.height * progress
            point0 = CGPoint(x: bounds.midX, y: y + feather)
            point1 = CGPoint(x: bounds.midX, y: y - feather)
        case "bottomToTop":
            let y = bounds.minY + bounds.height * progress
            point0 = CGPoint(x: bounds.midX, y: y - feather)
            point1 = CGPoint(x: bounds.midX, y: y + feather)
        default:
            let x = bounds.minX + bounds.width * progress
            point0 = CGPoint(x: x - feather, y: bounds.midY)
            point1 = CGPoint(x: x + feather, y: bounds.midY)
        }
        return CIFilter(
            name: "CILinearGradient",
            parameters: [
                "inputPoint0": CIVector(cgPoint: point0),
                "inputPoint1": CIVector(cgPoint: point1),
                "inputColor0": CIColor.white,
                "inputColor1": CIColor.black
            ]
        )?.outputImage?.cropped(to: bounds)
            ?? solidColor(.black, bounds: bounds)
    }

    private func lumaMask(
        from image: CIImage,
        progress: Double,
        order: String,
        softness: Double,
        bounds: CGRect
    ) -> CIImage {
        if progress <= 0 { return solidColor(.black, bounds: bounds) }
        if progress >= 1 { return solidColor(.white, bounds: bounds) }
        let width = max(0.001, min(1, softness))
        let threshold: Double
        let scale: Double
        if order == "darkToLight" {
            threshold = progress
            scale = -1 / width
        } else {
            threshold = 1 - progress
            scale = 1 / width
        }
        let bias = 0.5 - threshold * scale
        let gray = image.applyingFilter(
            "CIColorControls",
            parameters: [kCIInputSaturationKey: 0]
        )
        return gray.applyingFilter(
            "CIColorMatrix",
            parameters: [
                "inputRVector": CIVector(x: scale, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: scale, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: scale, w: 0),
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

    private func irisMask(
        progress: Double,
        centerX: Double,
        centerY: Double,
        reverse: Bool,
        softness: Double,
        bounds: CGRect
    ) -> CIImage {
        if progress <= 0 { return solidColor(.black, bounds: bounds) }
        if progress >= 1 { return solidColor(.white, bounds: bounds) }
        let center = CGPoint(
            x: bounds.minX + bounds.width * min(1, max(0, centerX)),
            y: bounds.minY + bounds.height * min(1, max(0, centerY))
        )
        let maximumRadius = hypot(bounds.width, bounds.height)
        let feather = max(0.5, maximumRadius * min(1, max(0, softness)))
        let radius = reverse
            ? maximumRadius * (1 - progress)
            : maximumRadius * progress
        return CIFilter(
            name: "CIRadialGradient",
            parameters: [
                "inputCenter": CIVector(cgPoint: center),
                "inputRadius0": max(0, radius - feather),
                "inputRadius1": radius + feather,
                "inputColor0": reverse ? CIColor.black : CIColor.white,
                "inputColor1": reverse ? CIColor.white : CIColor.black
            ]
        )?.outputImage?.cropped(to: bounds)
            ?? solidColor(.black, bounds: bounds)
    }

    private func directionalOffsets(
        _ direction: String,
        progress: Double,
        bounds: CGRect
    ) -> (outgoing: CGVector, incoming: CGVector) {
        let remaining = 1 - progress
        switch direction {
        case "right":
            return (
                CGVector(dx: bounds.width * progress, dy: 0),
                CGVector(dx: -bounds.width * remaining, dy: 0)
            )
        case "up":
            return (
                CGVector(dx: 0, dy: bounds.height * progress),
                CGVector(dx: 0, dy: -bounds.height * remaining)
            )
        case "down":
            return (
                CGVector(dx: 0, dy: -bounds.height * progress),
                CGVector(dx: 0, dy: bounds.height * remaining)
            )
        default:
            return (
                CGVector(dx: -bounds.width * progress, dy: 0),
                CGVector(dx: bounds.width * remaining, dy: 0)
            )
        }
    }

    private func scaled(
        _ image: CIImage,
        scale: Double,
        bounds: CGRect
    ) -> CIImage {
        let scale = max(0.01, scale)
        let transform = CGAffineTransform(
            translationX: bounds.midX,
            y: bounds.midY
        ).scaledBy(x: scale, y: scale)
            .translatedBy(x: -bounds.midX, y: -bounds.midY)
        return image.transformed(by: transform).cropped(to: bounds)
    }

    private func blurred(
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

    private func easedProgress(
        _ progress: Double,
        easing: String?
    ) -> Double {
        let value = min(1, max(0, progress))
        guard easing == "smooth" else { return value }
        return value * value * (3 - 2 * value)
    }

    private func clampedDouble(
        _ value: String?,
        fallback: Double
    ) -> Double {
        guard let value,
              let parsed = Double(value),
              parsed.isFinite else {
            return min(1, max(0, fallback))
        }
        return min(1, max(0, parsed))
    }

    private func boundedDouble(
        _ value: String?,
        fallback: Double,
        range: ClosedRange<Double>
    ) -> Double {
        guard let value,
              let parsed = Double(value),
              parsed.isFinite else {
            return min(range.upperBound, max(range.lowerBound, fallback))
        }
        return min(range.upperBound, max(range.lowerBound, parsed))
    }

    private func parsedColor(_ value: String?) -> CIColor? {
        guard let components = value?.split(separator: ",").compactMap({
            Double($0.trimmingCharacters(in: .whitespaces))
        }), components.count == 4 else {
            return nil
        }
        return CIColor(
            red: min(1, max(0, components[0])),
            green: min(1, max(0, components[1])),
            blue: min(1, max(0, components[2])),
            alpha: min(1, max(0, components[3]))
        )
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
