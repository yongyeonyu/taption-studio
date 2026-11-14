import AVFoundation
import BokkiEncoderCore
import CoreGraphics
import CoreVideo
import Darwin
import Foundation
import TaptionSubtitlePolicy
import VideoToolbox

public nonisolated enum ExportOverlayComponentKind: String, CaseIterable, Codable, Hashable, Sendable {
    case subtitleBackground = "subtitle_background"
    case subtitleText = "subtitle_text"
    case avatar
}

public nonisolated enum ExportOverlayPayloadKind: String, Codable, Sendable {
    case subtitle
    case sticker
    case freeText = "free_text"
    case video
}

public nonisolated struct ExportOverlayLayerDescriptor: Equatable, Sendable {
    public let stableID: String
    public let payloadKind: ExportOverlayPayloadKind
    public let components: [ExportOverlayComponentKind]
    public let startFrame: Int
    public let endFrameExclusive: Int
    public let canvasFrame: CGRect
    public let opacity: Double
    public let zIndex: Int
    public let contentSignature: String

    public init(
        stableID: String,
        payloadKind: ExportOverlayPayloadKind,
        components: [ExportOverlayComponentKind],
        startFrame: Int,
        endFrameExclusive: Int,
        canvasFrame: CGRect,
        opacity: Double = 1,
        zIndex: Int,
        contentSignature: String
    ) {
        self.stableID = stableID
        self.payloadKind = payloadKind
        self.components = Array(Set(components)).sorted { $0.rawValue < $1.rawValue }
        self.startFrame = max(0, startFrame)
        self.endFrameExclusive = max(max(0, startFrame), endFrameExclusive)
        self.canvasFrame = canvasFrame.standardized
        self.opacity = min(1, max(0, opacity.isFinite ? opacity : 1))
        self.zIndex = zIndex
        self.contentSignature = contentSignature
    }

    public func isActive(at frame: Int) -> Bool {
        frame >= startFrame && frame < endFrameExclusive && opacity > 0
    }
}

public nonisolated struct ExportOverlayCompositionPlan: Equatable, Sendable {
    public let canvasWidth: Int
    public let canvasHeight: Int
    public let fps: Double
    public let layers: [ExportOverlayLayerDescriptor]
    private let layersByStartFrame: [ExportOverlayLayerDescriptor]
    private let intervalTreeLeafCount: Int
    private let intervalMaxEndTree: [Int]

    public init(
        canvasWidth: Int,
        canvasHeight: Int,
        fps: Double,
        layers: [ExportOverlayLayerDescriptor]
    ) {
        self.canvasWidth = max(1, canvasWidth)
        self.canvasHeight = max(1, canvasHeight)
        self.fps = Self.normalizeFPS(fps)
        let orderedLayers = layers.sorted(by: Self.layerOrder)
        let startOrderedLayers = layers.sorted(by: Self.startFrameOrder)
        var leafCount = 1
        while leafCount < startOrderedLayers.count { leafCount *= 2 }
        var maxEndTree = Array(repeating: Int.min, count: leafCount * 2)
        for (index, layer) in startOrderedLayers.enumerated() {
            maxEndTree[leafCount + index] = layer.endFrameExclusive
        }
        if leafCount > 1 {
            for index in stride(from: leafCount - 1, through: 1, by: -1) {
                maxEndTree[index] = max(maxEndTree[index * 2], maxEndTree[index * 2 + 1])
            }
        }
        self.layers = orderedLayers
        self.layersByStartFrame = startOrderedLayers
        self.intervalTreeLeafCount = leafCount
        self.intervalMaxEndTree = maxEndTree
    }

    public var canvasRect: CGRect {
        CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
    }

    public func activeLayers(at frame: Int) -> [ExportOverlayLayerDescriptor] {
        guard frame >= 0, !layersByStartFrame.isEmpty else { return [] }
        var low = 0
        var high = layersByStartFrame.count
        while low < high {
            let midpoint = (low + high) / 2
            if layersByStartFrame[midpoint].startFrame <= frame {
                low = midpoint + 1
            } else {
                high = midpoint
            }
        }
        guard low > 0 else { return [] }
        var active: [ExportOverlayLayerDescriptor] = []
        collectActiveLayers(
            node: 1,
            lowerBound: 0,
            upperBound: intervalTreeLeafCount,
            startedLayerCount: low,
            frame: frame,
            into: &active
        )
        return active.sorted(by: Self.layerOrder)
    }

    private func collectActiveLayers(
        node: Int,
        lowerBound: Int,
        upperBound: Int,
        startedLayerCount: Int,
        frame: Int,
        into active: inout [ExportOverlayLayerDescriptor]
    ) {
        guard lowerBound < startedLayerCount, intervalMaxEndTree[node] > frame else { return }
        if upperBound - lowerBound == 1 {
            guard lowerBound < layersByStartFrame.count else { return }
            let layer = layersByStartFrame[lowerBound]
            if layer.isActive(at: frame) { active.append(layer) }
            return
        }
        let midpoint = (lowerBound + upperBound) / 2
        collectActiveLayers(
            node: node * 2,
            lowerBound: lowerBound,
            upperBound: midpoint,
            startedLayerCount: startedLayerCount,
            frame: frame,
            into: &active
        )
        collectActiveLayers(
            node: node * 2 + 1,
            lowerBound: midpoint,
            upperBound: upperBound,
            startedLayerCount: startedLayerCount,
            frame: frame,
            into: &active
        )
    }

    private static func normalizeFPS(_ fps: Double) -> Double {
        fps.isFinite && fps > 0 ? min(fps, 240) : 30
    }

    private static func layerOrder(
        _ lhs: ExportOverlayLayerDescriptor,
        _ rhs: ExportOverlayLayerDescriptor
    ) -> Bool {
        if lhs.zIndex != rhs.zIndex { return lhs.zIndex < rhs.zIndex }
        if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
        return lhs.stableID < rhs.stableID
    }

    private static func startFrameOrder(
        _ lhs: ExportOverlayLayerDescriptor,
        _ rhs: ExportOverlayLayerDescriptor
    ) -> Bool {
        if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
        if lhs.zIndex != rhs.zIndex { return lhs.zIndex < rhs.zIndex }
        return lhs.stableID < rhs.stableID
    }
}

public nonisolated enum SubtitleVideoExportFrameAppendPlan {
    public nonisolated struct CueSpan: Equatable, Sendable {
        public let startFrame: Int
        public let endFrameExclusive: Int
        public let renderSignature: String

        public init(startFrame: Int, endFrameExclusive: Int, renderSignature: String) {
            self.startFrame = startFrame
            self.endFrameExclusive = endFrameExclusive
            self.renderSignature = renderSignature
        }

        public func contains(frame: Int) -> Bool {
            frame >= startFrame && frame < endFrameExclusive
        }
    }

    public nonisolated struct AppendPoint: Equatable, Sendable {
        public let frame: Int
        public let signature: String

        public init(frame: Int, signature: String) {
            self.frame = frame
            self.signature = signature
        }
    }

    public nonisolated struct Plan: Equatable, Sendable {
        public let appendPoints: [AppendPoint]
        public let finalLockFrame: Int?

        public init(appendPoints: [AppendPoint], finalLockFrame: Int?) {
            self.appendPoints = appendPoints
            self.finalLockFrame = finalLockFrame
        }

        public var totalAppends: Int {
            appendPoints.count + (finalLockFrame == nil ? 0 : 1)
        }
    }

    public static func signature(atFrame frame: Int, cues: [CueSpan]) -> String {
        cues.first(where: { $0.contains(frame: frame) })?.renderSignature ?? ""
    }

    public static func plan(totalFrames: Int, cues: [CueSpan]) -> Plan {
        guard totalFrames > 0 else { return Plan(appendPoints: [], finalLockFrame: nil) }
        let sortedCues = cues.sorted { $0.startFrame < $1.startFrame }
        var appendPoints: [AppendPoint] = []
        var lastSignature: String?
        var lastAppendedFrame = -1
        for frame in 0..<totalFrames {
            let signature = signature(atFrame: frame, cues: sortedCues)
            if lastSignature == nil || lastSignature != signature {
                appendPoints.append(AppendPoint(frame: frame, signature: signature))
                lastSignature = signature
                lastAppendedFrame = frame
            }
        }
        return Plan(
            appendPoints: appendPoints,
            finalLockFrame: lastAppendedFrame == totalFrames - 1 ? nil : totalFrames - 1
        )
    }
}

public nonisolated enum ExportThermalThrottleDecision: Equatable, Sendable {
    case proceed
    case slow(interFrameDelaySec: Double)
    case pause
}

public nonisolated enum ExportThermalThrottlePolicy {
    /// Heat ladder for the export render loops (THM018). `.nominal`, `.fair`
    /// and `.serious` proceed at full speed; `.critical` paces the loop on its
    /// existing 50% duty cycle; a `.critical` stretch that outlasts
    /// `pauseAfterCriticalSeconds` pauses the loop (the last resort). Low Power
    /// Mode keeps its own small delay independent of heat. The app's
    /// `ThermalWorkloadPolicy` pins these constants to the same ladder.
    public nonisolated struct Tuning: Sendable {
        public var criticalDelaySec: Double = 0.05
        public var lowPowerDelaySec: Double = 0.02
        public var pauseAfterCriticalSeconds: Double = 90
        public init() {}
    }

    public static func decision(
        thermalState: ProcessInfo.ThermalState,
        lowPowerModeEnabled: Bool,
        criticalElapsedSeconds: Double = 0,
        tuning: Tuning = Tuning()
    ) -> ExportThermalThrottleDecision {
        switch thermalState {
        case .critical:
            if criticalElapsedSeconds.isFinite,
               criticalElapsedSeconds >= sanitized(tuning.pauseAfterCriticalSeconds, fallback: 90) {
                return .pause
            }
            return .slow(interFrameDelaySec: sanitized(tuning.criticalDelaySec, fallback: 0.05))
        case .serious, .fair, .nominal:
            return lowPowerModeEnabled
                ? .slow(interFrameDelaySec: sanitized(tuning.lowPowerDelaySec, fallback: 0.02))
                : .proceed
        @unknown default:
            return .slow(interFrameDelaySec: sanitized(tuning.criticalDelaySec, fallback: 0.05))
        }
    }

    public static func canResumeFromPause(thermalState: ProcessInfo.ThermalState) -> Bool {
        thermalState != .critical
    }

    public static func shouldEvaluate(frameIndex: Int, sampleEvery: Int) -> Bool {
        sampleEvery <= 1 || frameIndex % sampleEvery == 0
    }

    private static func sanitized(_ delay: Double, fallback: Double) -> Double {
        delay.isFinite && delay > 0 ? delay : fallback
    }
}

public nonisolated struct HEVCEncodeParameters: Equatable, Sendable {
    public nonisolated enum Profile: String, Sendable { case main, main10 }
    public nonisolated enum ColorSpace: String, Sendable { case bt709, bt2020PQ, bt2020HLG }

    public let averageBitRateBitsPerSecond: Int
    public let profile: Profile
    public let colorSpace: ColorSpace
    public let expectedFrameRate: Int
    public let allowFrameReordering: Bool
    public let usesHVC1: Bool

    public init(
        averageBitRateBitsPerSecond: Int,
        profile: Profile,
        colorSpace: ColorSpace,
        expectedFrameRate: Int,
        allowFrameReordering: Bool,
        usesHVC1: Bool
    ) {
        self.averageBitRateBitsPerSecond = averageBitRateBitsPerSecond
        self.profile = profile
        self.colorSpace = colorSpace
        self.expectedFrameRate = expectedFrameRate
        self.allowFrameReordering = allowFrameReordering
        self.usesHVC1 = usesHVC1
    }
}

public nonisolated enum HEVCExportBitratePolicy {
    public nonisolated enum QualityTier: String, Sendable, CaseIterable {
        case high, balanced, compact

        fileprivate var bitsPerPixel: Double {
            switch self {
            case .high: return 0.10
            case .balanced: return 0.07
            case .compact: return 0.045
            }
        }
    }

    public nonisolated struct Tuning: Sendable {
        public var minBitsPerSecond: Int = 2_000_000
        public var maxBitsPerSecond: Int = 120_000_000
        public var roundingStep: Int = 100_000
        public init() {}
    }

    public static func parameters(
        width: Int,
        height: Int,
        fps: Double,
        tier: QualityTier,
        isHDR: Bool,
        hdrIsHLG: Bool = false,
        tuning: Tuning = Tuning()
    ) -> HEVCEncodeParameters {
        let safeFPS = fps.isFinite && fps > 0 ? min(max(fps, 1), 240) : 30
        let effective = sanitized(tuning)
        let raw = Double(max(2, width)) * Double(max(2, height)) * safeFPS * tier.bitsPerPixel
        let bounded = min(max(raw, Double(effective.minBitsPerSecond)), Double(effective.maxBitsPerSecond))
        let rounded = roundToStep(Int(bounded.rounded()), step: effective.roundingStep)
        return HEVCEncodeParameters(
            averageBitRateBitsPerSecond: clamp(
                rounded,
                min: effective.minBitsPerSecond,
                max: effective.maxBitsPerSecond
            ),
            profile: isHDR ? .main10 : .main,
            colorSpace: isHDR ? (hdrIsHLG ? .bt2020HLG : .bt2020PQ) : .bt709,
            expectedFrameRate: Int(safeFPS.rounded()),
            allowFrameReordering: true,
            usesHVC1: true
        )
    }

    public static func clamp(_ value: Int, min lower: Int, max upper: Int) -> Int {
        Swift.min(Swift.max(value, lower), upper)
    }

    public static func roundToStep(_ value: Int, step: Int) -> Int {
        guard step > 1 else { return value }
        return ((value + step / 2) / step) * step
    }

    private static func sanitized(_ tuning: Tuning) -> Tuning {
        guard tuning.minBitsPerSecond > 0,
              tuning.maxBitsPerSecond >= tuning.minBitsPerSecond,
              tuning.roundingStep > 0 else { return Tuning() }
        var result = tuning
        result.maxBitsPerSecond = min(result.maxBitsPerSecond, Int.max / 4)
        result.minBitsPerSecond = min(result.minBitsPerSecond, result.maxBitsPerSecond)
        result.roundingStep = min(result.roundingStep, result.maxBitsPerSecond)
        return result
    }
}

public nonisolated enum HEVCExportSettingsBuilder {
    public static func videoOutputSettings(
        width: Int,
        height: Int,
        parameters: HEVCEncodeParameters
    ) -> [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: max(2, width),
            AVVideoHeightKey: max(2, height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: parameters.averageBitRateBitsPerSecond,
                AVVideoExpectedSourceFrameRateKey: parameters.expectedFrameRate,
                AVVideoAllowFrameReorderingKey: parameters.allowFrameReordering,
                AVVideoProfileLevelKey: profileLevel(parameters.profile)
            ],
            AVVideoColorPropertiesKey: colorProperties(parameters.colorSpace)
        ]
    }

    public static func profileLevel(_ profile: HEVCEncodeParameters.Profile) -> String {
        // One rule for FINALiER, BOKKI Encoder and BOKKI Editor (BokkiEncoderCore).
        EncoderProfile.profileLevel(codec: .hevc, tenBit: profile == .main10)
    }

    public static func colorProperties(_ colorSpace: HEVCEncodeParameters.ColorSpace) -> [String: Any] {
        switch colorSpace {
        case .bt709:
            return [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        case .bt2020PQ:
            return [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_SMPTE_ST_2084_PQ,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020
            ]
        case .bt2020HLG:
            return [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020
            ]
        }
    }
}

public nonisolated enum SubtitleVideoExportRenderBuffers {
    public static func pixelBufferAttributes(
        width: Int,
        height: Int,
        pixelFormat: OSType = kCVPixelFormatType_32BGRA
    ) -> [String: Any] {
        var attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(pixelFormat),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        if pixelFormat == kCVPixelFormatType_32BGRA {
            attributes[kCVPixelBufferCGImageCompatibilityKey as String] = true
            attributes[kCVPixelBufferCGBitmapContextCompatibilityKey as String] = true
        }
        return attributes
    }

    public static func makePixelBuffer(from pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }

    public static func clearPixelBuffer(_ pixelBuffer: CVPixelBuffer, image: CGImage?) -> Bool {
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return false }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        memset(baseAddress, 0, bytesPerRow * height)
        guard let image else { return true }
        guard let context = CGContext(
            data: baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
                | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
    }

    /// Draw directly into immutable-to-the-encoder BGRA storage. The closure
    /// receives the same unflipped Core Graphics coordinate system as a bitmap.
    public static func drawPixelBuffer(_ pixelBuffer: CVPixelBuffer,
                                       draw: (CGContext) throws -> Void) rethrows -> Bool {
        guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(pixelBuffer, []) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return false }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let stride = CVPixelBufferGetBytesPerRow(pixelBuffer)
        memset(base, 0, stride * height)
        guard let context = CGContext(data: base, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: stride, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)
        else { return false }
        try draw(context)
        return true
    }

    public static func bitmapContext(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }
}
