import AVFoundation
import BokkiEncoderCore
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
    /// The encoder core shared with BOKKI Encoder and BOKKI Editor that this build was made with.
    public static let encoderCoreVersion = EncoderCoreVersion.current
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

public nonisolated struct HardwareVideoEncoderDiagnostics: Equatable, Sendable {
    public let codec: UInt32
    public let width: Int
    public let height: Int
    public let frameRate: Double
    public let sessionCreateStatus: Int32?
    public let supportedPropertyQueryStatus: Int32?
    public let preserveAlphaPropertySupported: Bool?
    public let preserveAlphaPropertyStatus: Int32?
    public let alphaModePropertySupported: Bool?
    public let alphaModePropertyStatus: Int32?
    public let prepareStatus: Int32?
    public let hardwareReadbackStatus: Int32?
    public let usingHardware: Bool?
    public let encoderIDReadbackStatus: Int32?
    public let encoderID: String?

    public init(
        codec: UInt32,
        width: Int,
        height: Int,
        frameRate: Double,
        sessionCreateStatus: Int32? = nil,
        supportedPropertyQueryStatus: Int32? = nil,
        preserveAlphaPropertySupported: Bool? = nil,
        preserveAlphaPropertyStatus: Int32? = nil,
        alphaModePropertySupported: Bool? = nil,
        alphaModePropertyStatus: Int32? = nil,
        prepareStatus: Int32? = nil,
        hardwareReadbackStatus: Int32? = nil,
        usingHardware: Bool? = nil,
        encoderIDReadbackStatus: Int32? = nil,
        encoderID: String? = nil
    ) {
        self.codec = codec
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.sessionCreateStatus = sessionCreateStatus
        self.supportedPropertyQueryStatus = supportedPropertyQueryStatus
        self.preserveAlphaPropertySupported = preserveAlphaPropertySupported
        self.preserveAlphaPropertyStatus = preserveAlphaPropertyStatus
        self.alphaModePropertySupported = alphaModePropertySupported
        self.alphaModePropertyStatus = alphaModePropertyStatus
        self.prepareStatus = prepareStatus
        self.hardwareReadbackStatus = hardwareReadbackStatus
        self.usingHardware = usingHardware
        self.encoderIDReadbackStatus = encoderIDReadbackStatus
        self.encoderID = encoderID
    }

    public var codecFourCC: String {
        let bytes: [UInt8] = [
            UInt8((codec >> 24) & 0xff),
            UInt8((codec >> 16) & 0xff),
            UInt8((codec >> 8) & 0xff),
            UInt8(codec & 0xff)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? String(codec)
    }
}

internal nonisolated enum HardwareVideoEncoderPropertyValue: Equatable, Sendable {
    case boolean(Bool)
    case string(String)
    case other
    case missing
}

internal nonisolated struct HardwareVideoEncoderSessionProbeInput: Equatable, Sendable {
    let supportedPropertyQueryStatus: Int32
    let supportedPropertyDictionaryPresent: Bool
    let preserveAlphaPropertySupported: Bool?
    let alphaModePropertySupported: Bool?
    let preserveAlphaPropertyStatus: Int32?
    let alphaModePropertyStatus: Int32?
}

internal nonisolated enum HardwareVideoEncoderSessionProbe {
    static func supportedProperties(
        queryStatus: Int32,
        preserveAlphaPresent: Bool,
        alphaModePresent: Bool
    ) -> (preserveAlpha: Bool?, alphaMode: Bool?) {
        guard queryStatus == noErr else { return (nil, nil) }
        return (preserveAlphaPresent, alphaModePresent)
    }

    static func alphaModeFailureReason(
        preservesAlpha: Bool,
        input: HardwareVideoEncoderSessionProbeInput
    ) -> String? {
        guard preservesAlpha else { return nil }
        guard input.supportedPropertyQueryStatus == noErr else {
            return "required hardware encoder supported-property query failed ("
                + "\(input.supportedPropertyQueryStatus))"
        }
        guard input.supportedPropertyDictionaryPresent else {
            return "required hardware encoder supported-property dictionary was unavailable"
        }
        guard input.alphaModePropertySupported == true else {
            return "required hardware encoder alpha-mode property is unsupported"
        }
        guard let alphaModePropertyStatus = input.alphaModePropertyStatus else {
            return "required hardware encoder alpha-mode property status unavailable"
        }
        guard alphaModePropertyStatus == noErr else {
            return "required hardware encoder alpha-mode property failed (\(alphaModePropertyStatus))"
        }
        return nil
    }

    static func configureAlphaProperties(
        preservesAlpha: Bool,
        querySupportedProperties: () -> (
            status: Int32,
            dictionaryPresent: Bool,
            preserveAlphaPresent: Bool,
            alphaModePresent: Bool
        ),
        setPreserveAlpha: () -> Int32,
        setAlphaMode: () -> Int32
    ) -> (input: HardwareVideoEncoderSessionProbeInput, failureReason: String?) {
        let query = querySupportedProperties()
        let supported = supportedProperties(
            queryStatus: query.status,
            preserveAlphaPresent: query.preserveAlphaPresent,
            alphaModePresent: query.alphaModePresent
        )
        var input = HardwareVideoEncoderSessionProbeInput(
            supportedPropertyQueryStatus: query.status,
            supportedPropertyDictionaryPresent: query.dictionaryPresent,
            preserveAlphaPropertySupported: supported.preserveAlpha,
            alphaModePropertySupported: supported.alphaMode,
            preserveAlphaPropertyStatus: nil,
            alphaModePropertyStatus: nil
        )
        guard preservesAlpha else { return (input, nil) }

        if query.status != noErr || !query.dictionaryPresent || supported.alphaMode != true {
            return (input, alphaModeFailureReason(preservesAlpha: true, input: input))
        }

        input = HardwareVideoEncoderSessionProbeInput(
            supportedPropertyQueryStatus: query.status,
            supportedPropertyDictionaryPresent: query.dictionaryPresent,
            preserveAlphaPropertySupported: supported.preserveAlpha,
            alphaModePropertySupported: supported.alphaMode,
            preserveAlphaPropertyStatus: supported.preserveAlpha == true ? setPreserveAlpha() : nil,
            alphaModePropertyStatus: setAlphaMode()
        )
        return (input, alphaModeFailureReason(preservesAlpha: true, input: input))
    }

    static func usingHardware(
        readbackStatus: Int32,
        value: HardwareVideoEncoderPropertyValue
    ) -> Bool {
        readbackStatus == noErr && value == .boolean(true)
    }

    static func encoderID(
        readbackStatus: Int32,
        value: HardwareVideoEncoderPropertyValue
    ) -> String? {
        guard readbackStatus == noErr else { return nil }
        guard case .string(let value) = value else { return nil }
        return value.isEmpty ? nil : value
    }
}

public nonisolated enum HardwareVideoEncoderError: LocalizedError, Equatable, Sendable {
    case cancelled
    case failed(String, diagnostics: HardwareVideoEncoderDiagnostics? = nil)

    public var diagnostics: HardwareVideoEncoderDiagnostics? {
        guard case .failed(_, let diagnostics) = self else { return nil }
        return diagnostics
    }

    public var errorDescription: String? {
        switch self {
        case .cancelled: return "Encoding was cancelled."
        case .failed(let detail, _): return detail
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
    private var sessionCreateStatus: OSStatus?
    private var supportedPropertyQueryStatus: OSStatus?
    private var preserveAlphaPropertySupported: Bool?
    private var preserveAlphaPropertyStatus: OSStatus?
    private var alphaModePropertySupported: Bool?
    private var alphaModePropertyStatus: OSStatus?
    private var prepareStatus: OSStatus?
    private var hardwareReadbackStatus: OSStatus?
    private var encoderIDReadbackStatus: OSStatus?

    public private(set) var encoderID: String?
    public private(set) var usingHardware = false
    public private(set) var prioritizeEncodingSpeedOverQualityApplied = false
    /// CANVENC1201: the keyframe interval the session reported back after
    /// `maxKeyFrameInterval` was set; `nil` when none was requested.
    public private(set) var maxKeyFrameIntervalReadback: Int?
    private let maxKeyFrameInterval: Int?
    public private(set) var formatDescription: CMFormatDescription?

    public var diagnosticsSnapshot: HardwareVideoEncoderDiagnostics {
        HardwareVideoEncoderDiagnostics(
            codec: codec,
            width: width,
            height: height,
            frameRate: frameRate,
            sessionCreateStatus: sessionCreateStatus,
            supportedPropertyQueryStatus: supportedPropertyQueryStatus,
            preserveAlphaPropertySupported: preserveAlphaPropertySupported,
            preserveAlphaPropertyStatus: preserveAlphaPropertyStatus,
            alphaModePropertySupported: alphaModePropertySupported,
            alphaModePropertyStatus: alphaModePropertyStatus,
            prepareStatus: prepareStatus,
            hardwareReadbackStatus: hardwareReadbackStatus,
            usingHardware: hardwareReadbackStatus == nil ? nil : usingHardware,
            encoderIDReadbackStatus: encoderIDReadbackStatus,
            encoderID: encoderID
        )
    }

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
        maximumQueuedFrameCount: Int = HardwareVideoPipelinePolicy.maximumQueuedFrameCount,
        maxKeyFrameInterval: Int? = nil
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
        self.maxKeyFrameInterval = maxKeyFrameInterval.flatMap { $0 > 0 ? $0 : nil }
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
        sessionCreateStatus = status
        guard status == noErr, let createdSession else {
            throw failure("required hardware encoder creation failed (\(status))")
        }
        session = createdSession
        callbackBox.receive = { [weak self] status, sampleBuffer in
            self?.receive(status: status, sampleBuffer: sampleBuffer)
        }
        try configureSession()
    }

    deinit {
        // A failed `VTCompressionSessionCreate` throws from `init` after every
        // stored property is set, so `deinit` still runs with no session.
        if let session {
            VTCompressionSessionInvalidate(session)
        }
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
            throw failure("required hardware encoder pipeline is full")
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
            throw failure("required hardware encoder rejected frame (\(status))")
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
            throw failure("required hardware encoder completion failed (\(status))")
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
            throw failure(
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
        sessionCreateStatus = sessionStatus
        guard sessionStatus == noErr, let freshSession else {
            throw failure("required hardware encoder recreation failed (\(sessionStatus))")
        }
        session = freshSession
        try configureSession()
    }

    private func waitForNextEncodedSample() throws -> CMSampleBuffer {
        let deadline = DispatchTime.now().uptimeNanoseconds + 10_000_000_000
        while semaphore.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            if Task.isCancelled { throw HardwareVideoEncoderError.cancelled }
            guard DispatchTime.now().uptimeNanoseconds < deadline else {
                throw failure("required hardware encoder produced no compressed sample")
            }
        }
        guard let sample = try consumeNextCallbackResult() else {
            throw failure("required hardware encoder produced an empty sample")
        }
        return sample
    }

    private func consumeNextCallbackResult() throws -> CMSampleBuffer? {
        lock.lock()
        guard !callbackResults.isEmpty else {
            lock.unlock()
            throw failure("required hardware encoder callback queue was empty")
        }
        let result = callbackResults.removeFirst()
        queuedFrameCount = max(0, queuedFrameCount - 1)
        lock.unlock()
        guard result.status == noErr else {
            throw failure("required hardware encoder callback failed (\(result.status))")
        }
        guard let sample = result.sampleBuffer else { return nil }
        if formatDescription == nil {
            formatDescription = CMSampleBufferGetFormatDescription(sample)
        }
        return sample
    }

    private func configureSession() throws {
        prioritizeEncodingSpeedOverQualityApplied = false
        supportedPropertyQueryStatus = nil
        preserveAlphaPropertySupported = nil
        preserveAlphaPropertyStatus = nil
        alphaModePropertySupported = nil
        alphaModePropertyStatus = nil
        prepareStatus = nil
        hardwareReadbackStatus = nil
        encoderIDReadbackStatus = nil
        usingHardware = false
        encoderID = nil

        let alphaConfiguration = HardwareVideoEncoderSessionProbe.configureAlphaProperties(
            preservesAlpha: preservesAlpha,
            querySupportedProperties: {
                var supportedProperties: CFDictionary?
                let status = VTSessionCopySupportedPropertyDictionary(
                    session,
                    supportedPropertyDictionaryOut: &supportedProperties
                )
                let dictionary = supportedProperties as NSDictionary?
                return (
                    status,
                    supportedProperties != nil,
                    dictionary?.object(forKey: kVTCompressionPropertyKey_PreserveAlphaChannel) != nil,
                    dictionary?.object(forKey: kVTCompressionPropertyKey_AlphaChannelMode) != nil
                )
            },
            setPreserveAlpha: {
                VTSessionSetProperty(
                    session,
                    key: kVTCompressionPropertyKey_PreserveAlphaChannel,
                    value: kCFBooleanTrue
                )
            },
            setAlphaMode: {
                VTSessionSetProperty(
                    session,
                    key: kVTCompressionPropertyKey_AlphaChannelMode,
                    value: kVTAlphaChannelMode_PremultipliedAlpha
                )
            }
        )
        supportedPropertyQueryStatus = alphaConfiguration.input.supportedPropertyQueryStatus
        preserveAlphaPropertySupported = alphaConfiguration.input.preserveAlphaPropertySupported
        preserveAlphaPropertyStatus = alphaConfiguration.input.preserveAlphaPropertyStatus
        alphaModePropertySupported = alphaConfiguration.input.alphaModePropertySupported
        alphaModePropertyStatus = alphaConfiguration.input.alphaModePropertyStatus
        if let reason = alphaConfiguration.failureReason { throw failure(reason) }

        try setRequiredProperty(kVTCompressionPropertyKey_RealTime, value: kCFBooleanFalse, name: "real-time")
        try setRequiredProperty(kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse, name: "frame-reordering")
        try setRequiredProperty(kVTCompressionPropertyKey_AverageBitRate, value: averageBitRate as CFNumber, name: "bit-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ExpectedFrameRate, value: frameRate as CFNumber, name: "frame-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ProfileLevel, value: profileLevel as CFString, name: "profile")
        if let maxKeyFrameInterval {
            // BOKKI Encoder writer rule (BokkiHEVCWriterEngine): one keyframe
            // per second of source.
            try setRequiredProperty(
                kVTCompressionPropertyKey_MaxKeyFrameInterval,
                value: maxKeyFrameInterval as CFNumber,
                name: "max-keyframe-interval"
            )
            maxKeyFrameIntervalReadback = (copySessionProperty(
                kVTCompressionPropertyKey_MaxKeyFrameInterval
            ).value as? NSNumber)?.intValue
        }
        // Whether these may be asked for is the shared encoder core's call (never on the simulator).
        if EncoderPerformanceHints.canPrioritizeSpeed {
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
        let formatPrepareStatus = VTCompressionSessionPrepareToEncodeFrames(session)
        prepareStatus = formatPrepareStatus
        guard formatPrepareStatus == noErr else {
            throw failure(
                "required hardware encoder preparation failed (\(formatPrepareStatus))"
            )
        }

        let hardwareReadback = copySessionProperty(
            kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder
        )
        hardwareReadbackStatus = hardwareReadback.status
        let hardwareValue: HardwareVideoEncoderPropertyValue
        if let number = hardwareReadback.value as? NSNumber {
            hardwareValue = .boolean(number.boolValue)
        } else if hardwareReadback.value == nil {
            hardwareValue = .missing
        } else {
            hardwareValue = .other
        }
        usingHardware = HardwareVideoEncoderSessionProbe.usingHardware(
            readbackStatus: hardwareReadback.status,
            value: hardwareValue
        )
        guard usingHardware else {
            throw failure("required hardware encoder property was not confirmed")
        }
        let encoderIDReadback = copySessionProperty(
            kVTCompressionPropertyKey_EncoderID
        )
        encoderIDReadbackStatus = encoderIDReadback.status
        let encoderIDValue: HardwareVideoEncoderPropertyValue
        if let value = encoderIDReadback.value as? String {
            encoderIDValue = .string(value)
        } else if let value = encoderIDReadback.value as? NSString {
            encoderIDValue = .string(String(value))
        } else if encoderIDReadback.value == nil {
            encoderIDValue = .missing
        } else {
            encoderIDValue = .other
        }
        encoderID = HardwareVideoEncoderSessionProbe.encoderID(
            readbackStatus: encoderIDReadback.status,
            value: encoderIDValue
        )
    }

    private func setRequiredProperty(_ key: CFString, value: CFTypeRef, name: String) throws {
        let status = VTSessionSetProperty(session, key: key, value: value)
        guard status == noErr else {
            throw failure("required hardware encoder \(name) property failed (\(status))")
        }
    }

    private func failure(_ message: String) -> HardwareVideoEncoderError {
        .failed(message, diagnostics: diagnosticsSnapshot)
    }

    private func copySessionProperty(
        _ key: CFString
    ) -> (status: OSStatus, value: CFTypeRef?) {
        var copiedValue: Unmanaged<CFTypeRef>?
        let status = VTSessionCopyProperty(
            session,
            key: key,
            allocator: nil,
            valueOut: &copiedValue
        )
        return (status, copiedValue?.takeRetainedValue())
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
