import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

public nonisolated enum HardwareVideoEncoderPerformanceMode: String, Equatable, Sendable {
    case qualityPreserving = "quality_preserving"
    case fastHardware = "fast_hardware"

    public var prioritizesEncodingSpeedOverQuality: Bool {
        self == .fastHardware
    }
}

public nonisolated enum HardwareVideoPipelinePolicy {
    public static let sourceRepository = "yongyeonyu/taption-encoder"
    public static let sourceRevision = "1fab2e446ce2d0f6a19774bc8c4568fe9226925a"
    public static let maximumQueuedFrameCount = 6
    public static let writerBackpressureNanoseconds: UInt64 = 100_000
    public static let maximumWriterStallNanoseconds: UInt64 = 60_000_000_000
    public static let finalOutputPerformanceMode: HardwareVideoEncoderPerformanceMode = .fastHardware
    public static let transparentAlphaPerformanceMode: HardwareVideoEncoderPerformanceMode = .qualityPreserving

    public static func maximumWriterIdleSpins(
        waitNanoseconds: UInt64 = writerBackpressureNanoseconds
    ) -> Int {
        guard waitNanoseconds > 0 else { return 1 }
        return max(1, Int(maximumWriterStallNanoseconds / waitNanoseconds))
    }
}

public nonisolated enum HardwareVideoEncoderError: LocalizedError, Equatable, Sendable {
    case cancelled
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .cancelled: return "Encoding was cancelled."
        case .failed(let detail): return detail
        }
    }
}

private nonisolated final class HardwareVideoEncoderCallbackBox: @unchecked Sendable {
    var receive: ((OSStatus, CMSampleBuffer?) -> Void)?
}

/// Required-hardware VideoToolbox encoder. The caller owns image composition,
/// writer muxing, audio and delivery; this type owns the compression session,
/// bounded callback queue and positive hardware readback.
public nonisolated final class HardwareVideoEncoder: @unchecked Sendable {
    private struct CallbackResult {
        let status: OSStatus
        let sampleBuffer: CMSampleBuffer?
    }

    private var session: VTCompressionSession!
    private let semaphore = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var callbackResults: [CallbackResult] = []
    private var queuedFrameCount = 0
    private let callbackBox: HardwareVideoEncoderCallbackBox
    private let codec: CMVideoCodecType
    private let width: Int
    private let height: Int
    private let averageBitRate: Int
    private let frameRate: Double
    private let profileLevel: String
    private let colorSpace: HEVCEncodeParameters.ColorSpace
    private let sourceImageBufferAttributes: CFDictionary
    private let performanceMode: HardwareVideoEncoderPerformanceMode
    private let pixelFormat: OSType
    private let preservesAlpha: Bool
    private let sourceFrameCount: Int?
    private let maximumQueuedFrameCount: Int

    public private(set) var encoderID: String?
    public private(set) var usingHardware = false
    public private(set) var prioritizeEncodingSpeedOverQualityApplied = false
    public private(set) var formatDescription: CMFormatDescription?

    public init(
        codec: CMVideoCodecType,
        width: Int,
        height: Int,
        averageBitRate: Int,
        frameRate: Double,
        profileLevel: String,
        colorSpace: HEVCEncodeParameters.ColorSpace,
        sourceImageBufferAttributes: CFDictionary,
        performanceMode: HardwareVideoEncoderPerformanceMode =
            HardwareVideoPipelinePolicy.transparentAlphaPerformanceMode,
        pixelFormat: OSType = kCVPixelFormatType_32BGRA,
        preservesAlpha: Bool = false,
        sourceFrameCount: Int? = nil,
        maximumQueuedFrameCount: Int = HardwareVideoPipelinePolicy.maximumQueuedFrameCount
    ) throws {
        self.codec = codec
        self.width = width
        self.height = height
        self.averageBitRate = averageBitRate
        self.frameRate = frameRate
        self.profileLevel = profileLevel
        self.colorSpace = colorSpace
        self.sourceImageBufferAttributes = sourceImageBufferAttributes
        self.performanceMode = performanceMode
        self.pixelFormat = pixelFormat
        self.preservesAlpha = preservesAlpha
        self.sourceFrameCount = sourceFrameCount.flatMap { $0 > 0 ? $0 : nil }
        self.maximumQueuedFrameCount = max(1, maximumQueuedFrameCount)
        callbackBox = HardwareVideoEncoderCallbackBox()
        var createdSession: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(max(16, width)),
            height: Int32(max(16, height)),
            codecType: codec,
            encoderSpecification: encoderSpecification,
            imageBufferAttributes: sourceImageBufferAttributes,
            compressedDataAllocator: nil,
            outputCallback: Self.outputCallback,
            refcon: Unmanaged.passUnretained(callbackBox).toOpaque(),
            compressionSessionOut: &createdSession
        )
        guard status == noErr, let createdSession else {
            throw HardwareVideoEncoderError.failed("required hardware encoder creation failed (\(status))")
        }
        session = createdSession
        callbackBox.receive = { [weak self] status, sampleBuffer in
            self?.receive(status: status, sampleBuffer: sampleBuffer)
        }
        try configureSession()
    }

    deinit {
        VTCompressionSessionInvalidate(session)
    }

    public func encode(
        pixelBuffer: CVPixelBuffer,
        presentationTime: CMTime,
        duration: CMTime
    ) throws -> CMSampleBuffer {
        try submit(
            pixelBuffer: pixelBuffer,
            presentationTime: presentationTime,
            duration: duration
        )
        return try waitForNextEncodedSample()
    }

    public func submit(
        pixelBuffer: CVPixelBuffer,
        presentationTime: CMTime,
        duration: CMTime
    ) throws {
        lock.lock()
        guard queuedFrameCount < maximumQueuedFrameCount else {
            lock.unlock()
            throw HardwareVideoEncoderError.failed("required hardware encoder pipeline is full")
        }
        queuedFrameCount += 1
        lock.unlock()
        let status = VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: pixelBuffer,
            presentationTimeStamp: presentationTime,
            duration: duration,
            frameProperties: nil,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )
        guard status == noErr else {
            lock.lock()
            queuedFrameCount = max(0, queuedFrameCount - 1)
            lock.unlock()
            throw HardwareVideoEncoderError.failed("required hardware encoder rejected frame (\(status))")
        }
    }

    public var canAcceptFrame: Bool {
        lock.lock()
        defer { lock.unlock() }
        return queuedFrameCount < maximumQueuedFrameCount
    }

    public var hasQueuedFrames: Bool {
        lock.lock()
        defer { lock.unlock() }
        return queuedFrameCount > 0
    }

    public var compressionPixelBufferPool: CVPixelBufferPool? {
        VTCompressionSessionGetPixelBufferPool(session)
    }

    public func takeNextEncodedSampleIfAvailable() throws -> CMSampleBuffer? {
        guard semaphore.wait(timeout: .now()) == .success else { return nil }
        return try consumeNextCallbackResult()
    }

    public func completeFrames() throws {
        let status = VTCompressionSessionCompleteFrames(
            session,
            untilPresentationTimeStamp: .invalid
        )
        guard status == noErr else {
            throw HardwareVideoEncoderError.failed("required hardware encoder completion failed (\(status))")
        }
    }

    public func prepareFormatHint(
        width: Int,
        height: Int,
        sourceImageBufferAttributes: CFDictionary
    ) throws {
        guard formatDescription == nil else { return }
        var pixelBuffer: CVPixelBuffer?
        let bufferStatus = CVPixelBufferCreate(
            kCFAllocatorDefault,
            max(16, width),
            max(16, height),
            pixelFormat,
            sourceImageBufferAttributes,
            &pixelBuffer
        )
        guard bufferStatus == kCVReturnSuccess, let pixelBuffer else {
            throw HardwareVideoEncoderError.failed(
                "required hardware encoder format hint buffer creation failed (\(bufferStatus))"
            )
        }
        _ = try encode(
            pixelBuffer: pixelBuffer,
            presentationTime: .zero,
            duration: CMTime(value: 1, timescale: 600)
        )

        VTCompressionSessionInvalidate(session)
        var freshSession: VTCompressionSession?
        let sessionStatus = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(max(16, self.width)),
            height: Int32(max(16, self.height)),
            codecType: codec,
            encoderSpecification: encoderSpecification,
            imageBufferAttributes: self.sourceImageBufferAttributes,
            compressedDataAllocator: nil,
            outputCallback: Self.outputCallback,
            refcon: Unmanaged.passUnretained(callbackBox).toOpaque(),
            compressionSessionOut: &freshSession
        )
        guard sessionStatus == noErr, let freshSession else {
            throw HardwareVideoEncoderError.failed("required hardware encoder recreation failed (\(sessionStatus))")
        }
        session = freshSession
        try configureSession()
    }

    private func waitForNextEncodedSample() throws -> CMSampleBuffer {
        let deadline = DispatchTime.now().uptimeNanoseconds + 10_000_000_000
        while semaphore.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            if Task.isCancelled { throw HardwareVideoEncoderError.cancelled }
            guard DispatchTime.now().uptimeNanoseconds < deadline else {
                throw HardwareVideoEncoderError.failed("required hardware encoder produced no compressed sample")
            }
        }
        guard let sample = try consumeNextCallbackResult() else {
            throw HardwareVideoEncoderError.failed("required hardware encoder produced an empty sample")
        }
        return sample
    }

    private func consumeNextCallbackResult() throws -> CMSampleBuffer? {
        lock.lock()
        guard !callbackResults.isEmpty else {
            lock.unlock()
            throw HardwareVideoEncoderError.failed("required hardware encoder callback queue was empty")
        }
        let result = callbackResults.removeFirst()
        queuedFrameCount = max(0, queuedFrameCount - 1)
        lock.unlock()
        guard result.status == noErr else {
            throw HardwareVideoEncoderError.failed("required hardware encoder callback failed (\(result.status))")
        }
        guard let sample = result.sampleBuffer else { return nil }
        if formatDescription == nil {
            formatDescription = CMSampleBufferGetFormatDescription(sample)
        }
        return sample
    }

    private func configureSession() throws {
        prioritizeEncodingSpeedOverQualityApplied = false
        try setRequiredProperty(kVTCompressionPropertyKey_RealTime, value: kCFBooleanFalse, name: "real-time")
        try setRequiredProperty(kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse, name: "frame-reordering")
        try setRequiredProperty(kVTCompressionPropertyKey_AverageBitRate, value: averageBitRate as CFNumber, name: "bit-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ExpectedFrameRate, value: frameRate as CFNumber, name: "frame-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ProfileLevel, value: profileLevel as CFString, name: "profile")
        #if !targetEnvironment(simulator)
            if performanceMode.prioritizesEncodingSpeedOverQuality {
                try setRequiredProperty(
                    kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality,
                    value: kCFBooleanTrue,
                    name: "prioritize-encoding-speed-over-quality"
                )
                prioritizeEncodingSpeedOverQualityApplied = true
            }
            if let sourceFrameCount {
                _ = setOptionalProperty(kVTCompressionPropertyKey_SourceFrameCount, value: sourceFrameCount as CFNumber)
            }
            _ = setOptionalProperty(kVTCompressionPropertyKey_MaximizePowerEfficiency, value: kCFBooleanFalse)
        #endif
        if preservesAlpha {
            _ = setOptionalProperty(kVTCompressionPropertyKey_PreserveAlphaChannel, value: kCFBooleanTrue)
            try setRequiredProperty(
                kVTCompressionPropertyKey_AlphaChannelMode,
                value: kVTAlphaChannelMode_PremultipliedAlpha,
                name: "alpha-mode"
            )
        }
        let colors = HEVCExportSettingsBuilder.colorProperties(colorSpace)
        if let primaries = colors[AVVideoColorPrimariesKey] as? String {
            try setRequiredProperty(kVTCompressionPropertyKey_ColorPrimaries, value: primaries as CFString, name: "color-primaries")
        }
        if let transfer = colors[AVVideoTransferFunctionKey] as? String {
            try setRequiredProperty(kVTCompressionPropertyKey_TransferFunction, value: transfer as CFString, name: "transfer-function")
        }
        if let matrix = colors[AVVideoYCbCrMatrixKey] as? String {
            try setRequiredProperty(kVTCompressionPropertyKey_YCbCrMatrix, value: matrix as CFString, name: "YCbCr-matrix")
        }
        let prepareStatus = VTCompressionSessionPrepareToEncodeFrames(session)
        guard prepareStatus == noErr else {
            throw HardwareVideoEncoderError.failed("required hardware encoder preparation failed (\(prepareStatus))")
        }

        var hardwareValue: CFTypeRef?
        _ = VTSessionCopyProperty(
            session,
            key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder,
            allocator: nil,
            valueOut: &hardwareValue
        )
        usingHardware = (hardwareValue as? NSNumber)?.boolValue == true
        guard usingHardware else {
            throw HardwareVideoEncoderError.failed("required hardware encoder property was not confirmed")
        }
        var encoderIDValue: CFTypeRef?
        _ = VTSessionCopyProperty(
            session,
            key: kVTCompressionPropertyKey_EncoderID,
            allocator: nil,
            valueOut: &encoderIDValue
        )
        encoderID = (encoderIDValue as? String) ?? (encoderIDValue as? NSString).map(String.init)
    }

    private func setRequiredProperty(_ key: CFString, value: CFTypeRef, name: String) throws {
        let status = VTSessionSetProperty(session, key: key, value: value)
        guard status == noErr else {
            throw HardwareVideoEncoderError.failed("required hardware encoder \(name) property failed (\(status))")
        }
    }

    private func setOptionalProperty(_ key: CFString, value: CFTypeRef) -> Bool {
        VTSessionSetProperty(session, key: key, value: value) == noErr
    }

    private var encoderSpecification: CFDictionary {
        [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: kCFBooleanTrue as Any]
            as CFDictionary
    }

    private func receive(status: OSStatus, sampleBuffer: CMSampleBuffer?) {
        lock.lock()
        callbackResults.append(CallbackResult(status: status, sampleBuffer: sampleBuffer))
        lock.unlock()
        semaphore.signal()
    }

    private static let outputCallback: VTCompressionOutputCallback = {
        outputCallbackRefCon,
        _,
        status,
        _,
        sampleBuffer in
        guard let outputCallbackRefCon else { return }
        let callbackBox = Unmanaged<HardwareVideoEncoderCallbackBox>
            .fromOpaque(outputCallbackRefCon)
            .takeUnretainedValue()
        callbackBox.receive?(status, sampleBuffer)
    }
}
