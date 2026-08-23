import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import Metal
import QuartzCore
import VideoToolbox

nonisolated struct BurnedSubtitleVideoExportRuntimeAsset: Equatable, @unchecked Sendable {
    let sourceID: String
    let displayName: String
    let asset: AVAsset
    let videoComposition: AVVideoComposition?
    let audioMix: AVAudioMix?
    /// Original clip assets that contribute pixels to `asset`. A composed asset
    /// no longer exposes the codecs/bit depths of those sources, so quality
    /// derivation must inspect this retained list instead of the composition.
    let qualitySourceAssets: [AVAsset]

    init(
        sourceID: String,
        displayName: String,
        asset: AVAsset,
        videoComposition: AVVideoComposition? = nil,
        audioMix: AVAudioMix? = nil,
        qualitySourceAssets: [AVAsset] = []
    ) {
        self.sourceID = sourceID
        self.displayName = displayName
        self.asset = asset
        self.videoComposition = videoComposition
        self.audioMix = audioMix
        self.qualitySourceAssets = qualitySourceAssets
    }

    static func == (
        lhs: BurnedSubtitleVideoExportRuntimeAsset,
        rhs: BurnedSubtitleVideoExportRuntimeAsset
    ) -> Bool {
        lhs.sourceID == rhs.sourceID && lhs.displayName == rhs.displayName
    }
}

enum BurnedSubtitleVideoExportSource: Equatable, Sendable {
    case fileURL(URL)
    case photoLibrary(localIdentifier: String, displayName: String)
    case runtimeAsset(BurnedSubtitleVideoExportRuntimeAsset)

    nonisolated var displayName: String {
        switch self {
        case .fileURL(let url):
            return url.lastPathComponent
        case .photoLibrary(_, let displayName):
            return displayName
        case .runtimeAsset(let runtimeAsset):
            return runtimeAsset.displayName
        }
    }

    func loadAsset() async throws -> AVAsset {
        switch self {
        case .fileURL(let url):
            return AVURLAsset(url: url)
        case .photoLibrary(let localIdentifier, _):
            let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
            return video.asset
        case .runtimeAsset(let runtimeAsset):
            return runtimeAsset.asset
        }
    }

    nonisolated var runtimeVideoComposition: AVVideoComposition? {
        guard case .runtimeAsset(let runtimeAsset) = self else { return nil }
        return runtimeAsset.videoComposition
    }

    nonisolated var runtimeAudioMix: AVAudioMix? {
        guard case .runtimeAsset(let runtimeAsset) = self else { return nil }
        return runtimeAsset.audioMix
    }

    nonisolated func qualitySourceAssets(fallback: AVAsset) -> [AVAsset] {
        guard case .runtimeAsset(let runtimeAsset) = self,
              !runtimeAsset.qualitySourceAssets.isEmpty else {
            return [fallback]
        }
        return runtimeAsset.qualitySourceAssets
    }
}

nonisolated enum BurnedSubtitleVideoEncoderPerformanceMode: String, Equatable, Sendable {
    case qualityPreserving = "quality_preserving"
    case fastHardware = "fast_hardware"

    var prioritizesEncodingSpeedOverQuality: Bool {
        self == .fastHardware
    }
}

struct BurnedSubtitleVideoExportPlan: Equatable, Sendable {
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let renderWidth: Int
    let renderHeight: Int
    let canvasSettings: VideoCanvasDisplaySettings
    let presentationReferenceWidth: CGFloat?
    let fps: Double
    let duration: TimeInterval
    let outputFilename: String
    let sourceCodec: String?
    let sourceBitrate: Int?
    let sourceColorPrimaries: String?
    let sourceTransferFunction: String?
    let outputCodec: BurnedSubtitleVideoOutputCodec
    let outputProfileLevel: String
    let outputBitDepth: Int
    let outputColorSpace: HEVCEncodeParameters.ColorSpace
    let outputAverageBitRate: Int
    let highestFidelitySourceIndex: Int
    let inspectedSourceCount: Int
    let sourceAudioTrackCount: Int
    let sourceAudioPreservationPolicy: String
    let deviceTier: String
    let encoderPerformanceMode: BurnedSubtitleVideoEncoderPerformanceMode
    let presetCandidates: [String]
    let allowsMultiPass: Bool
    let progressPollNanoseconds: UInt64
    /// Runtime evidence from the writer path. These fields are deliberately
    /// plain values so the export result can be logged by the UI actor without
    /// reaching back into VideoToolbox objects.
    var encodingBackend: String = "unknown"
    var hardwareEncoderUsed: Bool = false
    var effectiveEncoderID: String? = nil
    var prioritizeEncodingSpeedOverQualityApplied = false
    var compositorBackend: String = "unknown"
    var stageTimingsMilliseconds: [String: Double] = [:]
}

struct BurnedSubtitleVideoExportRuntimeOptions: Equatable, Sendable {
    var outputCodec: BurnedSubtitleVideoOutputCodec?
    var reencodesAudioAsAAC: Bool
    var simulatesHardwareEncoderUnavailable: Bool

    static let standard = BurnedSubtitleVideoExportRuntimeOptions(
        outputCodec: nil,
        reencodesAudioAsAAC: false,
        simulatesHardwareEncoderUnavailable: false
    )
}

/// Runtime evidence for one burned-video export. Capability catalogs are not
/// enough here: the encoder is marked hardware-backed only after a required
/// VideoToolbox session is created and its read-only hardware property is
/// queried.
struct BurnedSubtitleVideoExportDiagnostics: Equatable, Sendable {
    let encodingBackend: String
    let hardwareEncoderUsed: Bool
    let effectiveEncoderID: String?
    let prioritizeEncodingSpeedOverQualityApplied: Bool
    let compositorBackend: String
    let stageTimingsMilliseconds: [String: Double]
}

private nonisolated final class BurnedSubtitleVideoStageAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Double] = [:]

    func add(_ stage: String, startedAt: TimeInterval) {
        let elapsed = max(0, (ProcessInfo.processInfo.systemUptime - startedAt) * 1000)
        lock.lock()
        values[stage, default: 0] += elapsed
        lock.unlock()
    }

    func snapshot() -> [String: Double] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

private nonisolated final class BurnedSubtitleAudioPumpCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var pendingResult: Result<Void, Error>?
    private var completed = false

    var isCompleted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return completed
    }

    func install(_ continuation: CheckedContinuation<Void, Error>) {
        lock.lock()
        if let pendingResult {
            completed = true
            self.pendingResult = nil
            lock.unlock()
            continuation.resume(with: pendingResult)
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    func succeed() {
        complete(.success(()))
    }

    func fail(_ error: Error) {
        complete(.failure(error))
    }

    private func complete(_ result: Result<Void, Error>) {
        lock.lock()
        guard !completed, pendingResult == nil else {
            lock.unlock()
            return
        }
        if let continuation {
            completed = true
            self.continuation = nil
            lock.unlock()
            continuation.resume(with: result)
        } else {
            pendingResult = result
            lock.unlock()
        }
    }
}

/// First-party scheduling values adopted from Taption Encoder
/// `main@1fab2e446ce2d0f6a19774bc8c4568fe9226925a`. The imported boundary is
/// intentionally limited to pipeline depth, source-count signalling, the
/// cooperative writer wait and the owner's selected final-output speed mode.
/// Studio remains the owner of codec/profile, HDR, alpha, audio, layered
/// composition and hardware confirmation.
nonisolated enum TaptionEncoderHardwarePipelinePolicy {
    static let sourceRepository = "yongyeonyu/taption-encoder"
    static let sourceRevision = "1fab2e446ce2d0f6a19774bc8c4568fe9226925a"
    static let maximumQueuedFrameCount = 6
    static let writerBackpressureNanoseconds: UInt64 = 100_000
    static let maximumWriterStallNanoseconds: UInt64 = 60_000_000_000
    static let finalOutputPerformanceMode: BurnedSubtitleVideoEncoderPerformanceMode = .fastHardware
    static let transparentAlphaPerformanceMode: BurnedSubtitleVideoEncoderPerformanceMode = .qualityPreserving

    static func maximumWriterIdleSpins(
        waitNanoseconds: UInt64 = writerBackpressureNanoseconds
    ) -> Int {
        guard waitNanoseconds > 0 else { return 1 }
        return max(1, Int(maximumWriterStallNanoseconds / waitNanoseconds))
    }
}

/// Owns the callback bridge for one required-hardware VideoToolbox session.
/// AVAssetWriter receives compressed samples in passthrough mode and owns only
/// container muxing and audio.
nonisolated final class BurnedSubtitleVideoEncoderCallbackBox: @unchecked Sendable {
    var receive: ((OSStatus, CMSampleBuffer?) -> Void)?
}

/// Shared final-output encoder. Session creation always requires a hardware
/// encoder and `configureSession` positively reads the effective hardware flag;
/// callers never receive an encoder that could silently route to software.
nonisolated final class BurnedSubtitleVideoDirectEncoder: @unchecked Sendable {
    private struct CallbackResult {
        let status: OSStatus
        let sampleBuffer: CMSampleBuffer?
    }

    private var session: VTCompressionSession!
    private let semaphore = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var callbackResults: [CallbackResult] = []
    private var queuedFrameCount = 0
    private let callbackBox: BurnedSubtitleVideoEncoderCallbackBox
    private let codec: CMVideoCodecType
    private let width: Int
    private let height: Int
    private let averageBitRate: Int
    private let frameRate: Double
    private let profileLevel: String
    private let colorSpace: HEVCEncodeParameters.ColorSpace
    private let sourceImageBufferAttributes: CFDictionary
    private let performanceMode: BurnedSubtitleVideoEncoderPerformanceMode
    private let pixelFormat: OSType
    private let preservesAlpha: Bool
    private let sourceFrameCount: Int?
    private let maximumQueuedFrameCount: Int

    private(set) var encoderID: String?
    private(set) var usingHardware = false
    private(set) var prioritizeEncodingSpeedOverQualityApplied = false
    private(set) var formatDescription: CMFormatDescription?

    init(
        codec: CMVideoCodecType,
        width: Int,
        height: Int,
        averageBitRate: Int,
        frameRate: Double,
        profileLevel: String,
        colorSpace: HEVCEncodeParameters.ColorSpace,
        sourceImageBufferAttributes: CFDictionary,
        performanceMode: BurnedSubtitleVideoEncoderPerformanceMode =
            TaptionEncoderHardwarePipelinePolicy.transparentAlphaPerformanceMode,
        pixelFormat: OSType = kCVPixelFormatType_32BGRA,
        preservesAlpha: Bool = false,
        sourceFrameCount: Int? = nil,
        maximumQueuedFrameCount: Int = TaptionEncoderHardwarePipelinePolicy.maximumQueuedFrameCount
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
        self.callbackBox = BurnedSubtitleVideoEncoderCallbackBox()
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
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) creation failed (\(status))"
            )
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

    func encode(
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

    /// Queues a frame without waiting for the compression callback. The burned
    /// renderer uses this to overlap Core Image work with VideoToolbox while the
    /// bounded queue prevents unbounded 4K pixel-buffer retention.
    func submit(
        pixelBuffer: CVPixelBuffer,
        presentationTime: CMTime,
        duration: CMTime
    ) throws {
        lock.lock()
        guard queuedFrameCount < maximumQueuedFrameCount else {
            lock.unlock()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) pipeline is full"
            )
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
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) rejected frame (\(status))"
            )
        }
    }

    var canAcceptFrame: Bool {
        lock.lock()
        defer { lock.unlock() }
        return queuedFrameCount < maximumQueuedFrameCount
    }

    var hasQueuedFrames: Bool {
        lock.lock()
        defer { lock.unlock() }
        return queuedFrameCount > 0
    }

    var compressionPixelBufferPool: CVPixelBufferPool? {
        VTCompressionSessionGetPixelBufferPool(session)
    }

    func takeNextEncodedSampleIfAvailable() throws -> CMSampleBuffer? {
        guard semaphore.wait(timeout: .now()) == .success else { return nil }
        return try consumeNextCallbackResult()
    }

    private func waitForNextEncodedSample() throws -> CMSampleBuffer {
        // VideoToolbox delivers callbacks asynchronously. Do not flush the whole
        // session here: the shared session is completed once at end-of-stream.
        let callbackDeadline = DispatchTime.now().uptimeNanoseconds + 10_000_000_000
        while semaphore.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            if Task.isCancelled {
                throw BurnedSubtitleVideoExportRenderError.cancelled
            }
            guard DispatchTime.now().uptimeNanoseconds < callbackDeadline else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "\(encoderModeLabel) produced no compressed sample"
                )
            }
        }
        guard let sample = try consumeNextCallbackResult() else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) produced an empty sample"
            )
        }
        return sample
    }

    private func consumeNextCallbackResult() throws -> CMSampleBuffer? {
        lock.lock()
        guard !callbackResults.isEmpty else {
            lock.unlock()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) callback queue was empty"
            )
        }
        let result = callbackResults.removeFirst()
        queuedFrameCount = max(0, queuedFrameCount - 1)
        lock.unlock()

        guard result.status == noErr else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) callback failed (\(result.status))"
            )
        }
        guard let sample = result.sampleBuffer else { return nil }
        if formatDescription == nil {
            formatDescription = CMSampleBufferGetFormatDescription(sample)
        }
        return sample
    }

    func completeFrames() throws {
        let status = VTCompressionSessionCompleteFrames(
            session,
            untilPresentationTimeStamp: CMTime.invalid
        )
        guard status == noErr else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) completion failed (\(status))"
            )
        }
    }

    func prepareFormatHint(width: Int, height: Int, sourceImageBufferAttributes: CFDictionary) throws {
        guard formatDescription == nil else { return }
        var pixelBuffer: CVPixelBuffer?
        let pixelBufferStatus = CVPixelBufferCreate(
            kCFAllocatorDefault,
            max(16, width),
            max(16, height),
            pixelFormat,
            sourceImageBufferAttributes,
            &pixelBuffer
        )
        guard pixelBufferStatus == kCVReturnSuccess, let pixelBuffer else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) format hint buffer creation failed (\(pixelBufferStatus))"
            )
        }
        _ = try encode(
            pixelBuffer: pixelBuffer,
            presentationTime: .zero,
            duration: CMTime(value: 1, timescale: 600)
        )

        // The priming sample exists only to obtain the compressed format
        // description. Recreate the same encoder mode so the first
        // output sample starts a fresh GOP and cannot reference the discarded
        // priming frame.
        VTCompressionSessionInvalidate(session)
        var freshSession: VTCompressionSession?
        let sessionStatus = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(max(16, self.width)),
            height: Int32(max(16, self.height)),
            codecType: self.codec,
            encoderSpecification: encoderSpecification,
            imageBufferAttributes: self.sourceImageBufferAttributes,
            compressedDataAllocator: nil,
            outputCallback: Self.outputCallback,
            refcon: Unmanaged.passUnretained(callbackBox).toOpaque(),
            compressionSessionOut: &freshSession
        )
        guard sessionStatus == noErr, let freshSession else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) recreation failed (\(sessionStatus))"
            )
        }
        session = freshSession
        try configureSession()
    }

    private func configureSession() throws {
        prioritizeEncodingSpeedOverQualityApplied = false
        try setRequiredProperty(kVTCompressionPropertyKey_RealTime, value: kCFBooleanFalse, name: "real-time")
        try setRequiredProperty(kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse, name: "frame-reordering")
        try setRequiredProperty(kVTCompressionPropertyKey_AverageBitRate, value: averageBitRate as CFNumber, name: "bit-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ExpectedFrameRate, value: frameRate as CFNumber, name: "frame-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ProfileLevel, value: profileLevel as CFString, name: "profile")
        // Taption Encoder's performance engine supplies the total frame count and
        // disables the power-efficiency preference so VideoToolbox can schedule
        // its fastest hardware path. Neither property changes Studio's quality,
        // codec, profile or bitrate request; unsupported optional hints are
        // ignored while the required-hardware confirmation below stays strict.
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
                _ = setOptionalProperty(
                    kVTCompressionPropertyKey_SourceFrameCount,
                    value: sourceFrameCount as CFNumber
                )
            }
            _ = setOptionalProperty(
                kVTCompressionPropertyKey_MaximizePowerEfficiency,
                value: kCFBooleanFalse
            )
        #endif
        if preservesAlpha {
            _ = setOptionalProperty(
                kVTCompressionPropertyKey_PreserveAlphaChannel,
                value: kCFBooleanTrue
            )
            try setRequiredProperty(
                kVTCompressionPropertyKey_AlphaChannelMode,
                value: kVTAlphaChannelMode_PremultipliedAlpha,
                name: "alpha-mode"
            )
        }
        let colorProperties = HEVCExportSettingsBuilder.colorProperties(colorSpace)
        if let primaries = colorProperties[AVVideoColorPrimariesKey] as? String {
            try setRequiredProperty(kVTCompressionPropertyKey_ColorPrimaries, value: primaries as CFString, name: "color-primaries")
        }
        if let transfer = colorProperties[AVVideoTransferFunctionKey] as? String {
            try setRequiredProperty(kVTCompressionPropertyKey_TransferFunction, value: transfer as CFString, name: "transfer-function")
        }
        if let matrix = colorProperties[AVVideoYCbCrMatrixKey] as? String {
            try setRequiredProperty(kVTCompressionPropertyKey_YCbCrMatrix, value: matrix as CFString, name: "YCbCr-matrix")
        }

        let prepareStatus = VTCompressionSessionPrepareToEncodeFrames(session)
        guard prepareStatus == noErr else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) preparation failed (\(prepareStatus))"
            )
        }

        var hardwareValue: CFTypeRef?
        _ = VTSessionCopyProperty(
            session,
            key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder,
            allocator: nil,
            valueOut: &hardwareValue
        )
        usingHardware = (hardwareValue as? NSNumber)?.boolValue == true
        if !usingHardware {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "required hardware encoder property was not confirmed"
            )
        }
        var encoderIDValue: CFTypeRef?
        _ = VTSessionCopyProperty(
            session,
            key: kVTCompressionPropertyKey_EncoderID,
            allocator: nil,
            valueOut: &encoderIDValue
        )
        encoderID = (encoderIDValue as? String)
            ?? (encoderIDValue as? NSString).map(String.init)
    }

    private func setRequiredProperty(_ key: CFString, value: CFTypeRef, name: String) throws {
        let status = VTSessionSetProperty(session, key: key, value: value)
        guard status == noErr else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) \(name) property failed (\(status))"
            )
        }
    }

    private func setOptionalProperty(_ key: CFString, value: CFTypeRef) -> Bool {
        VTSessionSetProperty(session, key: key, value: value) == noErr
    }

    private var encoderSpecification: CFDictionary? {
        return [
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: kCFBooleanTrue as Any
        ] as CFDictionary
    }

    private var encoderModeLabel: String {
        "required hardware encoder"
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
        let callbackBox = Unmanaged<BurnedSubtitleVideoEncoderCallbackBox>
            .fromOpaque(outputCallbackRefCon)
            .takeUnretainedValue()
        callbackBox.receive?(status, sampleBuffer)
    }
}

struct BurnedSubtitleVideoCueTiming: Equatable, Sendable {
    let startFrame: Int
    let endFrameExclusive: Int
    let startTime: TimeInterval
    let endTime: TimeInterval

    func contains(frame: Int) -> Bool {
        frame >= startFrame && frame < endFrameExclusive
    }
}

enum BurnedSubtitleVideoExportValidationError: LocalizedError, Equatable, Sendable {
    case noSubtitles
    case missingVideoSource
    case missingVideoTrack

    var errorDescription: String? {
        switch self {
        case .noSubtitles:
            return AppUIStrings.subtitleVideoExportNoSubtitleMessage
        case .missingVideoSource:
            return AppUIStrings.videoWithSubtitlesExportNoVideoMessage
        case .missingVideoTrack:
            return AppUIStrings.videoWithSubtitlesExportUnavailableMessage
        }
    }
}

enum BurnedSubtitleVideoExportRenderError: LocalizedError, Equatable, Sendable {
    case missingVideoTrack
    case hardwareEncoderUnavailable(String)
    case exportFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingVideoTrack:
            return AppUIStrings.videoWithSubtitlesExportUnavailableMessage
        case .hardwareEncoderUnavailable:
            return AppUIStrings.videoHardwareEncoderUnavailableMessage
        case .exportFailed(let reason):
            return reason
        case .cancelled:
            return AppUIStrings.subtitleVideoExportCancelledMessage
        }
    }
}

enum BurnedSubtitleVideoExportRenderer {
    nonisolated private static let unavailableReason = "Video with subtitles export unavailable."

    nonisolated static func prepareAndRender(
        source: BurnedSubtitleVideoExportSource?,
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fallbackBaseName: String,
        fps: Double,
        canvasSettings: VideoCanvasDisplaySettings = .default,
        presentationReferenceWidth: CGFloat? = nil,
        runtimeOptions: BurnedSubtitleVideoExportRuntimeOptions = .standard,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in },
        reportEncodingNotice: @escaping @Sendable (String) async -> Void = { _ in }
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan) {
        guard let source else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoSource
        }

        guard containsRenderableSubtitle(in: subtitles) else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }

        let asset = try await source.loadAsset()
        let sourceProfiles = await loadSourceProfiles(
            from: source.qualitySourceAssets(fallback: asset)
        )
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile()
        let plan = try await makePlan(
            asset: asset,
            sourceDisplayName: source.displayName,
            fallbackBaseName: fallbackBaseName,
            outputFormat: outputFormat,
            fps: fps,
            sourceProfiles: sourceProfiles,
            deviceProfile: deviceProfile,
            canvasSettings: canvasSettings,
            requiresAudioMix: source.runtimeAudioMix != nil || runtimeOptions.reencodesAudioAsAAC,
            outputCodecOverride: runtimeOptions.outputCodec,
            presentationReferenceWidth: presentationReferenceWidth
        )
        let cues = makeCues(from: subtitles, settings: settings, fps: plan.fps, duration: plan.duration)
        guard !cues.isEmpty else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }
        let (outputURL, diagnostics) = try await render(
            asset: asset,
            sourceVideoComposition: source.runtimeVideoComposition,
            sourceAudioMix: source.runtimeAudioMix,
            plan: plan,
            cues: cues,
            settings: settings.normalized,
            runtimeOptions: runtimeOptions,
            reportProgress: reportProgress,
            reportEncodingNotice: reportEncodingNotice
        )
        var renderedPlan = plan
        renderedPlan.encodingBackend = diagnostics.encodingBackend
        renderedPlan.hardwareEncoderUsed = diagnostics.hardwareEncoderUsed
        renderedPlan.effectiveEncoderID = diagnostics.effectiveEncoderID
        renderedPlan.prioritizeEncodingSpeedOverQualityApplied = diagnostics.prioritizeEncodingSpeedOverQualityApplied
        renderedPlan.compositorBackend = diagnostics.compositorBackend
        renderedPlan.stageTimingsMilliseconds = diagnostics.stageTimingsMilliseconds
        return (outputURL, renderedPlan)
    }

    /// Renders the shared runtime composition without burning subtitle cues.
    /// External project formats that cannot preserve Taption's native A/B
    /// transition model use this media while keeping subtitles as a separate,
    /// editable track in their own package.
    nonisolated static func prepareAndRenderFlattenedVideo(
        source: BurnedSubtitleVideoExportSource?,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fallbackBaseName: String,
        fps: Double,
        canvasSettings: VideoCanvasDisplaySettings = .default,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan) {
        guard let source else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoSource
        }

        let asset = try await source.loadAsset()
        let sourceProfiles = await loadSourceProfiles(
            from: source.qualitySourceAssets(fallback: asset)
        )
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile()
        let plan = try await makePlan(
            asset: asset,
            sourceDisplayName: source.displayName,
            fallbackBaseName: fallbackBaseName,
            outputFormat: outputFormat,
            fps: fps,
            sourceProfiles: sourceProfiles,
            deviceProfile: deviceProfile,
            canvasSettings: canvasSettings,
            requiresAudioMix: source.runtimeAudioMix != nil,
            outputFilenameSuffix: "flattened"
        )
        let (outputURL, diagnostics) = try await render(
            asset: asset,
            sourceVideoComposition: source.runtimeVideoComposition,
            sourceAudioMix: source.runtimeAudioMix,
            plan: plan,
            cues: [],
            settings: .desktopDefault,
            reportProgress: reportProgress
        )
        var renderedPlan = plan
        renderedPlan.encodingBackend = diagnostics.encodingBackend
        renderedPlan.hardwareEncoderUsed = diagnostics.hardwareEncoderUsed
        renderedPlan.effectiveEncoderID = diagnostics.effectiveEncoderID
        renderedPlan.prioritizeEncodingSpeedOverQualityApplied = diagnostics.prioritizeEncodingSpeedOverQualityApplied
        renderedPlan.compositorBackend = diagnostics.compositorBackend
        renderedPlan.stageTimingsMilliseconds = diagnostics.stageTimingsMilliseconds
        return (outputURL, renderedPlan)
    }

    private struct Cue: Sendable {
        let timing: BurnedSubtitleVideoCueTiming
        let segment: SubtitleSegment
        let renderedCue: SubtitleVideoExportRenderedCue
    }

    private struct CueTimingSource: Equatable, Sendable {
        let ordinal: Int
        let startTime: TimeInterval
        let endTime: TimeInterval
    }

    private nonisolated static func containsRenderableSubtitle(in subtitles: [SubtitleSegment]) -> Bool {
        subtitles.contains { segment in
            !segment.isGap
                && segment.end.isFinite
                && segment.end >= 0
                && !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    nonisolated static func audioPreservationPolicy(
        sourceAudioTrackCount: Int,
        requiresAudioMix: Bool
    ) -> String {
        guard sourceAudioTrackCount > 0 else { return "no_audio_fallback" }
        return requiresAudioMix
            ? "reencode_edited_audio_aac"
            : "copy_source_audio_tracks"
    }

    private nonisolated static func makePlan(
        asset: AVAsset,
        sourceDisplayName: String,
        fallbackBaseName: String,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fps: Double,
        sourceProfiles: [BurnedSubtitleVideoSourceProfile],
        deviceProfile: BurnedSubtitleVideoDeviceProfile,
        canvasSettings: VideoCanvasDisplaySettings,
        requiresAudioMix: Bool,
        outputCodecOverride: BurnedSubtitleVideoOutputCodec? = nil,
        presentationReferenceWidth: CGFloat? = nil,
        outputFilenameSuffix: String = "자막입힘"
    ) async throws -> BurnedSubtitleVideoExportPlan {
        let tracks = try? await asset.load(.tracks)
        guard let videoTrack = tracks?.first(where: { $0.mediaType == .video }) else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoTrack
        }
        let sourceAudioTrackCount = tracks?.filter { $0.mediaType == .audio }.count ?? 0

        let sourceSize = await normalizedRenderSize(for: videoTrack)
        let renderSize = canvasSettings.canvasSize(sourceSize: sourceSize)
        guard renderSize.width > 0, renderSize.height > 0 else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoTrack
        }

        let trackFrameRate = (try? await videoTrack.load(.nominalFrameRate)) ?? 0
        let normalizedFPS = FrameClockSync.normalizeFPS(
            fps > 0 ? fps : Double(trackFrameRate)
        )
        let durationValue = (try? await asset.load(.duration)) ?? .zero
        let duration = FrameTimeQuantizer.seconds(from: validDuration(durationValue))
        let baseName = sanitizedStem(
            URL(fileURLWithPath: sourceDisplayName).deletingPathExtension().lastPathComponent.isEmpty
                ? fallbackBaseName
                : URL(fileURLWithPath: sourceDisplayName).deletingPathExtension().lastPathComponent
        )
        let outputQuality = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: sourceProfiles,
            outputFormat: outputFormat,
            renderWidth: even(Int(renderSize.width.rounded())),
            renderHeight: even(Int(renderSize.height.rounded())),
            fps: normalizedFPS,
            outputCodecOverride: outputCodecOverride
        )
        let sourceProfile = sourceProfiles.indices.contains(outputQuality.highestFidelitySourceIndex)
            ? sourceProfiles[outputQuality.highestFidelitySourceIndex]
            : BurnedSubtitleVideoEncodingPolicy.sourceProfile(from: .empty)
        let sessionPolicy = BurnedSubtitleVideoEncodingPolicy.sessionPolicy(
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            outputFormat: outputFormat,
            renderWidth: even(Int(renderSize.width.rounded())),
            renderHeight: even(Int(renderSize.height.rounded())),
            requireHEVCOutput: outputQuality.codec == .hevc
        )

        return BurnedSubtitleVideoExportPlan(
            outputFormat: outputFormat,
            renderWidth: even(Int(renderSize.width.rounded())),
            renderHeight: even(Int(renderSize.height.rounded())),
            canvasSettings: canvasSettings,
            presentationReferenceWidth: presentationReferenceWidth,
            fps: normalizedFPS,
            duration: duration,
            outputFilename: "\(baseName)_\(outputFilenameSuffix).\(outputFormat.rawValue)",
            sourceCodec: sourceProfile.codec,
            sourceBitrate: sourceProfile.bitrate,
            sourceColorPrimaries: sourceProfile.colorPrimaries,
            sourceTransferFunction: sourceProfile.transferFunction,
            outputCodec: outputQuality.codec,
            outputProfileLevel: outputQuality.profileLevel,
            outputBitDepth: outputQuality.bitDepth,
            outputColorSpace: outputQuality.colorSpace,
            outputAverageBitRate: outputQuality.averageBitRate,
            highestFidelitySourceIndex: outputQuality.highestFidelitySourceIndex,
            inspectedSourceCount: outputQuality.inspectedSourceCount,
            sourceAudioTrackCount: sourceAudioTrackCount,
            sourceAudioPreservationPolicy: audioPreservationPolicy(
                sourceAudioTrackCount: sourceAudioTrackCount,
                requiresAudioMix: requiresAudioMix
            ),
            deviceTier: deviceProfile.tierLabel,
            encoderPerformanceMode: TaptionEncoderHardwarePipelinePolicy.finalOutputPerformanceMode,
            presetCandidates: sessionPolicy.presetCandidates,
            allowsMultiPass: sessionPolicy.allowsMultiPass,
            progressPollNanoseconds: sessionPolicy.progressPollNanoseconds
        )
    }

    private nonisolated static func loadSourceProfiles(
        from assets: [AVAsset]
    ) async -> [BurnedSubtitleVideoSourceProfile] {
        var profiles: [BurnedSubtitleVideoSourceProfile] = []
        profiles.reserveCapacity(max(assets.count, 1))
        for asset in assets {
            let metadata = await VideoFileMetadata.load(from: asset)
            profiles.append(BurnedSubtitleVideoEncodingPolicy.sourceProfile(from: metadata))
        }
        return profiles
    }

    /// Final output has one route: reader → Metal/CoreImage compositor → a
    /// positively confirmed required-hardware VideoToolbox encoder → writer mux.
    /// A failure is surfaced before a second encoder can silently lower quality.
    private nonisolated static func render(
        asset: AVAsset,
        sourceVideoComposition: AVVideoComposition?,
        sourceAudioMix: AVAudioMix?,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        runtimeOptions: BurnedSubtitleVideoExportRuntimeOptions = .standard,
        reportProgress: @escaping @Sendable (Double) async -> Void,
        reportEncodingNotice: @escaping @Sendable (String) async -> Void = { _ in }
    ) async throws -> (URL, BurnedSubtitleVideoExportDiagnostics) {
        do {
            return try await renderViaAVAssetWriter(
                asset: asset,
                sourceVideoComposition: sourceVideoComposition,
                sourceAudioMix: sourceAudioMix,
                plan: plan,
                cues: cues,
                settings: settings,
                runtimeOptions: runtimeOptions,
                reportProgress: reportProgress,
                reportEncodingNotice: reportEncodingNotice
            )
        } catch BurnedSubtitleVideoExportRenderError.cancelled {
            throw BurnedSubtitleVideoExportRenderError.cancelled
        } catch is CancellationError {
            throw BurnedSubtitleVideoExportRenderError.cancelled
        } catch {
            throw error
        }
    }

    /// Hardware-only encode: `AVAssetReader` (source video + audio passthrough) →
    /// per-frame CIFilter subtitle burn-in (shared `compositeSourceFrame`) →
    /// a required-hardware VideoToolbox encoder → `AVAssetWriter` mux. CFR:
    /// every decoded source frame keeps its own PTS, so video stays frame-locked
    /// to audio. The simulator must reject this route before creating an output.
    private nonisolated static func renderViaAVAssetWriter(
        asset: AVAsset,
        sourceVideoComposition: AVVideoComposition?,
        sourceAudioMix: AVAudioMix?,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        runtimeOptions: BurnedSubtitleVideoExportRuntimeOptions,
        reportProgress: @escaping @Sendable (Double) async -> Void,
        reportEncodingNotice: @escaping @Sendable (String) async -> Void
    ) async throws -> (URL, BurnedSubtitleVideoExportDiagnostics) {
        let tracks = try? await asset.load(.tracks)
        let videoTracks = tracks?.filter { $0.mediaType == .video } ?? []
        guard let videoTrack = videoTracks.first else {
            throw BurnedSubtitleVideoExportRenderError.missingVideoTrack
        }
        let audioTracks = tracks?.filter { $0.mediaType == .audio } ?? []
        let audioTrack = audioTracks.first

        let width = plan.renderWidth
        let height = plan.renderHeight

        let codec = plan.outputCodec.codecType
        var sourcePixelBufferAttributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(
            width: width,
            height: height,
            pixelFormat: plan.outputBitDepth > 8
                ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
                : kCVPixelFormatType_32BGRA
        )
        sourcePixelBufferAttributes[kCVPixelBufferMetalCompatibilityKey as String] = true

        let directEncoder: BurnedSubtitleVideoDirectEncoder
        do {
            if runtimeOptions.simulatesHardwareEncoderUnavailable {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "beta_device_test_forced_hardware_encoder_unavailable"
                )
            }
            let candidate = try BurnedSubtitleVideoDirectEncoder(
                codec: codec,
                width: width,
                height: height,
                averageBitRate: plan.outputAverageBitRate,
                frameRate: plan.fps,
                profileLevel: plan.outputProfileLevel,
                colorSpace: plan.outputColorSpace,
                sourceImageBufferAttributes: sourcePixelBufferAttributes as CFDictionary,
                performanceMode: plan.encoderPerformanceMode,
                pixelFormat: plan.outputBitDepth > 8
                    ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
                    : kCVPixelFormatType_32BGRA,
                sourceFrameCount: max(
                    1,
                    Int((plan.duration * max(plan.fps, 1)).rounded(.up))
                )
            )
            try candidate.prepareFormatHint(
                width: width,
                height: height,
                sourceImageBufferAttributes: sourcePixelBufferAttributes as CFDictionary
            )
            guard candidate.usingHardware else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "hardware_encoder_property_not_confirmed"
                )
            }
            directEncoder = candidate
        } catch {
            await reportEncodingNotice(AppUIStrings.videoHardwareEncoderUnavailableMessage)
            let reason: String
            if let renderError = error as? BurnedSubtitleVideoExportRenderError,
               case .exportFailed(let detail) = renderError {
                reason = detail
            } else {
                reason = error.localizedDescription
            }
            throw BurnedSubtitleVideoExportRenderError.hardwareEncoderUnavailable(reason)
        }

        let outputFileType = fileType(for: plan.outputFormat)
        let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "burned-subtitle-video-writer-export"
        )
        let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
        try? FileManager.default.removeItem(at: outputURL)

        let metalDevice = MTLCreateSystemDefaultDevice()
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: outputFileType)
        guard let formatDescription = directEncoder.formatDescription else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: nil,
            sourceFormatHint: formatDescription
        )
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = .identity
        guard writer.canAdd(videoInput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        writer.add(videoInput)
        var audioInput: AVAssetWriterInput?
        var audioOutput: AVAssetReaderOutput?
        if (sourceAudioMix != nil || runtimeOptions.reencodesAudioAsAAC), !audioTracks.isEmpty {
            let candidateAudioInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 192_000
                ]
            )
            candidateAudioInput.expectsMediaDataInRealTime = false
            guard writer.canAdd(candidateAudioInput) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "edited_audio_fallback_unavailable"
                )
            }
            writer.add(candidateAudioInput)
            audioInput = candidateAudioInput
            let candidateAudioOutput = AVAssetReaderAudioMixOutput(
                audioTracks: audioTracks,
                audioSettings: nil
            )
            if let sourceAudioMix {
                candidateAudioOutput.audioMix = sourceAudioMix
            } else {
                let audioMix = AVMutableAudioMix()
                audioMix.inputParameters = audioTracks.map { track in
                    let parameters = AVMutableAudioMixInputParameters(track: track)
                    parameters.setVolume(1, at: .zero)
                    return parameters
                }
                candidateAudioOutput.audioMix = audioMix
            }
            candidateAudioOutput.alwaysCopiesSampleData = false
            audioOutput = candidateAudioOutput
        } else if let audioTrack {
            let formatHint = (try? await audioTrack.load(.formatDescriptions))?.first
            let candidateAudioInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: nil,
                sourceFormatHint: formatHint
            )
            candidateAudioInput.expectsMediaDataInRealTime = false
            guard writer.canAdd(candidateAudioInput) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "source_audio_passthrough_unavailable"
                )
            }
            writer.add(candidateAudioInput)
            audioInput = candidateAudioInput
            let candidateAudioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
            candidateAudioOutput.alwaysCopiesSampleData = false
            audioOutput = candidateAudioOutput
        }

        let reader = try AVAssetReader(asset: asset)
        let videoSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: plan.outputBitDepth > 8
                ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
                : kCVPixelFormatType_32BGRA
        ]
        let videoOutput: AVAssetReaderOutput
        if let sourceVideoComposition {
            let compositedOutput = AVAssetReaderVideoCompositionOutput(
                videoTracks: videoTracks,
                videoSettings: videoSettings
            )
            compositedOutput.videoComposition = sourceVideoComposition
            compositedOutput.alwaysCopiesSampleData = false
            videoOutput = compositedOutput
        } else {
            var exceptionMessage: NSString?
            guard let trackOutput = AISSAssetReaderOutputFactory.trackOutput(
                for: videoTrack,
                outputSettings: videoSettings,
                exceptionMessage: &exceptionMessage
            ) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    exceptionMessage as String? ?? unavailableReason
                )
            }
            trackOutput.alwaysCopiesSampleData = false
            videoOutput = trackOutput
        }
        guard reader.canAdd(videoOutput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        reader.add(videoOutput)
        if let audioOutput {
            guard reader.canAdd(audioOutput) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
            }
            reader.add(audioOutput)
        }

        guard writer.startWriting() else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                writer.error?.localizedDescription ?? unavailableReason
            )
        }
        guard reader.startReading() else {
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                reader.error?.localizedDescription ?? unavailableReason
            )
        }
        writer.startSession(atSourceTime: .zero)

        let timeline = makeOverlayTimeline(plan: plan, cues: cues, settings: settings)
        let ciContext: CIContext
        let compositorBackend: String
        if let metalDevice {
            ciContext = CIContext(mtlDevice: metalDevice, options: [.cacheIntermediates: false])
            compositorBackend = "CoreImage/Metal"
        } else {
            ciContext = CIContext(options: [.cacheIntermediates: false])
            compositorBackend = "CoreImage/CPU"
        }
        let stageAccumulator = BurnedSubtitleVideoStageAccumulator()
        guard let pool = directEncoder.compressionPixelBufferPool else {
            reader.cancelReading()
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        let durationSeconds = max(plan.duration, 0.001)

        await reportProgress(0)

        func cancelAndThrowCancelled() throws -> Never {
            reader.cancelReading()
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.cancelled
        }

        // Hard ceilings so a stalled/failed writer can never hang the export (or a
        // test run) indefinitely. A healthy CFR pass drains ~duration*fps frames.
        let maxVideoFrames = Int((durationSeconds * Double(max(plan.fps, 1))).rounded(.up)) * 4 + 240
        var processedVideoFrames = 0
        do {
            // Feed audio on its own writer-ready queue. The writer still bounds
            // both inputs, while audio copy/encoding can now overlap the serial
            // decode/composite/video submission path instead of consuming one
            // sample per video-loop turn.
            async let audioPump: Void = pumpAudio(
                input: audioInput,
                output: audioOutput,
                reader: reader,
                writer: writer,
                stageAccumulator: stageAccumulator
            )
            var videoSourceFinished = false
            var videoFinished = false
            var idleSpins = 0
            let maximumIdleSpins = TaptionEncoderHardwarePipelinePolicy.maximumWriterIdleSpins()

            while !videoFinished {
                if Task.isCancelled { try cancelAndThrowCancelled() }
                // Once the writer fails, its inputs never become ready again — detect
                // it rather than spinning forever.
                if writer.status == .failed || writer.status == .cancelled {
                    throw BurnedSubtitleVideoExportRenderError.exportFailed(
                        writer.error?.localizedDescription ?? unavailableReason
                    )
                }

                var didWork = false

                // Drain any completed hardware output before submitting more
                // source frames. VideoToolbox keeps up to six frames in flight,
                // so Core Image and hardware compression overlap without letting
                // 4K pixel buffers accumulate without a bound.
                if !videoFinished, videoInput.isReadyForMoreMediaData,
                   let compressedSample = try directEncoder.takeNextEncodedSampleIfAvailable() {
                    let muxStartedAt = ProcessInfo.processInfo.systemUptime
                    guard videoInput.append(compressedSample) else {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
                    }
                    stageAccumulator.add("encode_mux", startedAt: muxStartedAt)
                    didWork = true
                }

                if !videoSourceFinished, directEncoder.canAcceptFrame {
                    let decodeStartedAt = ProcessInfo.processInfo.systemUptime
                    if let sampleBuffer = videoOutput.copyNextSampleBuffer() {
                        stageAccumulator.add("decode", startedAt: decodeStartedAt)
                        processedVideoFrames += 1
                        if processedVideoFrames > maxVideoFrames {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                                "writer produced more frames than expected (\(processedVideoFrames) > \(maxVideoFrames))"
                            )
                        }
                        guard let sourcePixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
                        }
                        let pixelBufferAllocationStartedAt = ProcessInfo.processInfo.systemUptime
                        guard let destinationPixelBuffer = SubtitleVideoExportRenderBuffers.makePixelBuffer(from: pool) else {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
                        }
                        stageAccumulator.add("pixel_buffer_allocation", startedAt: pixelBufferAllocationStartedAt)
                        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                        let subtitleRasterStartedAt = ProcessInfo.processInfo.systemUptime
                        let overlay = autoreleasepool {
                            timeline.overlay(at: presentationTime)
                        }
                        stageAccumulator.add("subtitle_raster", startedAt: subtitleRasterStartedAt)
                        let compositingStartedAt = ProcessInfo.processInfo.systemUptime
                        let source = transformedSourceFrame(
                            CIImage(cvPixelBuffer: sourcePixelBuffer),
                            renderSize: timeline.renderSize,
                            settings: timeline.canvasSettings
                        )
                        let composited = (overlay?.composited(over: source) ?? source)
                            .cropped(to: timeline.renderRect)
                        stageAccumulator.add("compositing", startedAt: compositingStartedAt)
                        let pixelBufferConversionStartedAt = ProcessInfo.processInfo.systemUptime
                        applyColorAttachments(
                            to: destinationPixelBuffer,
                            colorSpace: plan.outputColorSpace
                        )
                        ciContext.render(
                            composited,
                            to: destinationPixelBuffer,
                            bounds: timeline.renderRect,
                            colorSpace: outputCGColorSpace(for: plan.outputColorSpace)
                        )
                        stageAccumulator.add("pixel_buffer_conversion", startedAt: pixelBufferConversionStartedAt)
                        let encodeSubmitStartedAt = ProcessInfo.processInfo.systemUptime
                        let sourceDuration = CMSampleBufferGetDuration(sampleBuffer)
                        let frameDuration = sourceDuration.isValid && sourceDuration.value > 0
                            ? sourceDuration
                            : CMTime(
                                seconds: 1.0 / max(plan.fps, 1),
                                preferredTimescale: 60_000
                            )
                        try directEncoder.submit(
                            pixelBuffer: destinationPixelBuffer,
                            presentationTime: presentationTime,
                            duration: frameDuration
                        )
                        stageAccumulator.add("encode_submit", startedAt: encodeSubmitStartedAt)
                        didWork = true

                        // Per-frame thermal throttle (the hook this rewrite unlocks for
                        // the burned path). Same policy the overlay path uses.
                        switch ExportThermalThrottlePolicy.decision(
                            thermalState: AdaptiveResourceGovernor.shared.currentThermalState,
                            lowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled
                        ) {
                        case .proceed:
                            break
                        case .slow(let interFrameDelaySec):
                            try await Task.sleep(nanoseconds: UInt64(interFrameDelaySec * 1_000_000_000))
                        case .pause:
                            while !ExportThermalThrottlePolicy.canResumeFromPause(
                                thermalState: AdaptiveResourceGovernor.shared.currentThermalState
                            ) {
                                if Task.isCancelled { try cancelAndThrowCancelled() }
                                try await Task.sleep(nanoseconds: 200_000_000)
                            }
                        }

                        let progress = min(
                            max(FrameTimeQuantizer.seconds(from: presentationTime) / durationSeconds, 0.02),
                            0.98
                        )
                        await reportProgress(progress)
                    } else {
                        try directEncoder.completeFrames()
                        videoSourceFinished = true
                        didWork = true
                    }
                }

                if videoSourceFinished, !directEncoder.hasQueuedFrames, !videoFinished {
                    videoInput.markAsFinished()
                    videoFinished = true
                    didWork = true
                }

                if didWork {
                    idleSpins = 0
                } else {
                    // Taption Encoder's cooperative 0.1ms wait replaces the old
                    // 2ms polling gap. Keep the same sixty-second hard ceiling so
                    // a failed writer/encoder still cannot hang indefinitely.
                    idleSpins += 1
                    if idleSpins > maximumIdleSpins {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed(
                            "writer stalled: no input drained ["
                                + "writerStatus=\(writer.status.rawValue) "
                                + "readerStatus=\(reader.status.rawValue) "
                                + "videoDone=\(videoFinished) "
                                + "framesDrained=\(processedVideoFrames)]"
                        )
                    }
                    let backpressureStartedAt =
                        ProcessInfo.processInfo.systemUptime
                    try await Task.sleep(
                        nanoseconds: TaptionEncoderHardwarePipelinePolicy.writerBackpressureNanoseconds
                    )
                    stageAccumulator.add(
                        videoInput.isReadyForMoreMediaData
                            ? "encoder_backpressure"
                            : "writer_backpressure",
                        startedAt: backpressureStartedAt
                    )
                }
            }
            try await audioPump
        } catch let error as BurnedSubtitleVideoExportRenderError {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        } catch is CancellationError {
            // A cooperative cancel raised by any `Task.sleep` in the thermal/idle
            // paths surfaces here as CancellationError. It MUST map to `.cancelled`,
            // not `.exportFailed`: otherwise `render` treats it as a writer failure
            // instead of reporting a generic writer failure.
            reader.cancelReading()
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.cancelled
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(error.localizedDescription)
        }

        if reader.status == .failed {
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                reader.error?.localizedDescription ?? unavailableReason
            )
        }

        writer.endSession(atSourceTime: CMTime(seconds: durationSeconds, preferredTimescale: 600))
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }

        guard writer.status == .completed, outputFileIsUsable(outputURL) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                writer.error?.localizedDescription ?? unavailableReason
            )
        }
        await reportProgress(1)
        var stageTimings = stageAccumulator.snapshot()
        // The writer append is the encode/mux handoff. Keep the key present even
        // when a tiny fixture is encoded synchronously and measures as 0 ms.
        stageTimings["encode_mux", default: 0] += 0
        stageTimings["encode_submit", default: 0] += 0
        stageTimings["encoder_backpressure", default: 0] += 0
        stageTimings["writer_backpressure", default: 0] += 0
        return (
            outputURL,
            BurnedSubtitleVideoExportDiagnostics(
                encodingBackend: "VideoToolbox.hardware",
                hardwareEncoderUsed: true,
                effectiveEncoderID: directEncoder.encoderID,
                prioritizeEncodingSpeedOverQualityApplied: directEncoder.prioritizeEncodingSpeedOverQualityApplied,
                compositorBackend: compositorBackend,
                stageTimingsMilliseconds: stageTimings
            )
        )
    }

    private nonisolated static func pumpAudio(
        input: AVAssetWriterInput?,
        output: AVAssetReaderOutput?,
        reader: AVAssetReader,
        writer: AVAssetWriter,
        stageAccumulator: BurnedSubtitleVideoStageAccumulator
    ) async throws {
        guard let input, let output else { return }
        let completion = BurnedSubtitleAudioPumpCompletion()
        let queue = DispatchQueue(
            label: "com.taption.studio.burned-subtitle-audio",
            qos: .userInitiated
        )
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                completion.install(continuation)
                input.requestMediaDataWhenReady(on: queue) {
                    guard !completion.isCompleted else { return }
                    while input.isReadyForMoreMediaData {
                        if writer.status == .failed || writer.status == .cancelled {
                            completion.fail(
                                BurnedSubtitleVideoExportRenderError.exportFailed(
                                    writer.error?.localizedDescription ?? unavailableReason
                                )
                            )
                            return
                        }
                        if reader.status == .failed || reader.status == .cancelled {
                            completion.fail(
                                BurnedSubtitleVideoExportRenderError.exportFailed(
                                    reader.error?.localizedDescription ?? unavailableReason
                                )
                            )
                            return
                        }
                        guard let sample = output.copyNextSampleBuffer() else {
                            input.markAsFinished()
                            completion.succeed()
                            return
                        }
                        let audioCopyStartedAt = ProcessInfo.processInfo.systemUptime
                        guard input.append(sample) else {
                            reader.cancelReading()
                            writer.cancelWriting()
                            completion.fail(
                                BurnedSubtitleVideoExportRenderError.exportFailed(
                                    writer.error?.localizedDescription ?? unavailableReason
                                )
                            )
                            return
                        }
                        stageAccumulator.add("audio_copy", startedAt: audioCopyStartedAt)
                    }
                }
            }
        } onCancel: {
            reader.cancelReading()
            writer.cancelWriting()
            completion.fail(BurnedSubtitleVideoExportRenderError.cancelled)
        }
    }

    private nonisolated static func outputCGColorSpace(
        for colorSpace: HEVCEncodeParameters.ColorSpace
    ) -> CGColorSpace? {
        switch colorSpace {
        case .bt709:
            return CGColorSpace(name: CGColorSpace.itur_709)
        case .bt2020PQ, .bt2020HLG:
            return CGColorSpace(name: CGColorSpace.itur_2020)
        }
    }

    private nonisolated static func applyColorAttachments(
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
        CVBufferSetAttachment(
            pixelBuffer,
            kCVImageBufferColorPrimariesKey,
            values.0,
            .shouldPropagate
        )
        CVBufferSetAttachment(
            pixelBuffer,
            kCVImageBufferTransferFunctionKey,
            values.1,
            .shouldPropagate
        )
        CVBufferSetAttachment(
            pixelBuffer,
            kCVImageBufferYCbCrMatrixKey,
            values.2,
            .shouldPropagate
        )
    }

    private nonisolated static func makeCues(
        from subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        fps: Double,
        duration: TimeInterval
    ) -> [Cue] {
        let rawCues = subtitles
            .enumerated()
            .filter { !$0.element.isGap }
            .compactMap { ordinal, segment -> (ordinal: Int, renderedCue: SubtitleVideoExportRenderedCue)? in
                let renderedCue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)
                guard !renderedCue.text.isEmpty else { return nil }
                return (ordinal, renderedCue)
            }
        let timingsByOrdinal = Dictionary(
            uniqueKeysWithValues: quantizedCueTimingsByOrdinal(
                for: rawCues.map { rawCue in
                    let segment = subtitles[rawCue.ordinal]
                    return CueTimingSource(
                        ordinal: rawCue.ordinal,
                        startTime: segment.start,
                        endTime: segment.end
                    )
                },
                fps: fps,
                duration: duration
            )
            .map { ($0.ordinal, $0.timing) }
        )

        return rawCues
            .compactMap { rawCue -> Cue? in
                guard let timing = timingsByOrdinal[rawCue.ordinal] else { return nil }
                return Cue(
                    timing: timing,
                    segment: subtitles[rawCue.ordinal],
                    renderedCue: rawCue.renderedCue
                )
            }
            .sorted {
                if $0.timing.startFrame == $1.timing.startFrame {
                    return $0.timing.endFrameExclusive < $1.timing.endFrameExclusive
                }
                return $0.timing.startFrame < $1.timing.startFrame
            }
    }

    nonisolated static func quantizedCueTimings(
        for subtitles: [SubtitleSegment],
        fps: Double,
        duration: TimeInterval
    ) -> [BurnedSubtitleVideoCueTiming] {
        let sources = subtitles
            .enumerated()
            .compactMap { ordinal, segment -> CueTimingSource? in
                guard !segment.isGap,
                      segment.end.isFinite,
                      segment.end >= 0,
                      !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                return CueTimingSource(ordinal: ordinal, startTime: segment.start, endTime: segment.end)
            }
        return quantizedCueTimingsByOrdinal(for: sources, fps: fps, duration: duration)
            .map(\.timing)
    }

    private nonisolated static func quantizedCueTimingsByOrdinal(
        for sources: [CueTimingSource],
        fps: Double,
        duration: TimeInterval
    ) -> [(ordinal: Int, timing: BurnedSubtitleVideoCueTiming)] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let durationFrame = max(1, FrameClockSync.frame(for: duration, fps: normalizedFPS, mode: .ceil))
        var rawIntervals = sources.compactMap { source -> (ordinal: Int, startFrame: Int, endFrameExclusive: Int)? in
            guard source.endTime.isFinite, source.endTime >= 0 else { return nil }
            let startFrame = min(
                durationFrame,
                FrameClockSync.frame(for: source.startTime, fps: normalizedFPS, mode: .floor)
            )
            guard startFrame < durationFrame else { return nil }
            let safeEndTime = max(
                source.endTime,
                source.startTime + FrameTimeQuantizer.frameDurationSeconds(fps: normalizedFPS)
            )
            let endFrameExclusive = min(
                durationFrame,
                max(startFrame + 1, FrameClockSync.frame(for: safeEndTime, fps: normalizedFPS, mode: .ceil))
            )
            guard startFrame < endFrameExclusive else { return nil }
            return (source.ordinal, startFrame, endFrameExclusive)
        }
        rawIntervals.sort {
            if $0.startFrame == $1.startFrame {
                if $0.endFrameExclusive == $1.endFrameExclusive {
                    return $0.ordinal < $1.ordinal
                }
                return $0.endFrameExclusive < $1.endFrameExclusive
            }
            return $0.startFrame < $1.startFrame
        }

        var resolved: [(ordinal: Int, startFrame: Int, endFrameExclusive: Int)] = []
        resolved.reserveCapacity(rawIntervals.count)
        for interval in rawIntervals {
            var startFrame = interval.startFrame
            var endFrameExclusive = interval.endFrameExclusive
            if var previous = resolved.popLast() {
                if previous.endFrameExclusive > startFrame {
                    if previous.startFrame < startFrame {
                        previous.endFrameExclusive = max(previous.startFrame + 1, startFrame)
                    }
                    if previous.endFrameExclusive > startFrame {
                        startFrame = previous.endFrameExclusive
                    }
                }
                resolved.append(previous)
            }
            guard startFrame < durationFrame else { continue }
            endFrameExclusive = min(durationFrame, max(startFrame + 1, endFrameExclusive))
            guard startFrame < endFrameExclusive else { continue }
            resolved.append((interval.ordinal, startFrame, endFrameExclusive))
        }

        return resolved.map { interval in
            (
                interval.ordinal,
                BurnedSubtitleVideoCueTiming(
                    startFrame: interval.startFrame,
                    endFrameExclusive: interval.endFrameExclusive,
                    startTime: FrameClockSync.time(for: interval.startFrame, fps: normalizedFPS),
                    endTime: FrameClockSync.time(for: interval.endFrameExclusive, fps: normalizedFPS)
                )
            )
        }
    }

    /// Per-frame lookup for the CoreImage compositor. Holds each cue's render
    /// signature + rendered content and the cue time ranges for an O(log n)
    /// active-cue search. Overlay bitmaps are rasterized ON DEMAND the first time a
    /// cue becomes active (via `renderer`, scaled/positioned by the constant
    /// `placement` transform) and kept behind a small signature-keyed LRU, so at
    /// most `capacity` overlay bitmaps are ever resident — instead of one
    /// full-width bitmap per distinct cue, which grew to hundreds of MB / GB on
    /// long, mostly-unique subtitle tracks.
    ///
    /// Marked `@unchecked Sendable` because the filtering handler may invoke it
    /// concurrently: the time arrays and rendered cues are read-only after init,
    /// and the mutable LRU is guarded by `lock`.
    nonisolated final class OverlayTimeline: @unchecked Sendable {
        let startTimes: [TimeInterval]
        let endTimes: [TimeInterval]
        /// Same cue order as `startTimes`/`endTimes`, in the export frame grid.
        /// Empty (or a non-positive `fps`) means the frame domain is unknown and
        /// the seconds comparison stays authoritative — see `overlay(at:)`.
        let startFrames: [Int]
        let endFramesExclusive: [Int]
        let fps: Double
        let renderSize: CGSize
        let renderRect: CGRect
        let canvasSettings: VideoCanvasDisplaySettings
        let compositionPlan: ExportOverlayCompositionPlan

        private let signatures: [String]
        private let renderedCues: [SubtitleVideoExportRenderedCue]
        private let segments: [SubtitleSegment]?
        private let settings: SubtitleStyleSettings?
        private let renderer: SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer
        private let cueIndexByLayerID: [String: Int]
        private let legacyPlacement: CGAffineTransform?

        // Signature-keyed LRU of positioned overlays. A cached value may be `nil`
        // (a cue that failed to rasterize) so the failure is not retried every
        // frame. `recency` keeps most-recently-used signatures at the front and the
        // least-recently-used at the back for eviction. Both are guarded by `lock`
        // because the filter handler can run on several frames at once.
        private let lock = NSLock()
        private var cache: [String: CIImage?] = [:]
        private var recency: [String] = []
        private let capacity: Int

        nonisolated init(
            startTimes: [TimeInterval],
            endTimes: [TimeInterval],
            startFrames: [Int] = [],
            endFramesExclusive: [Int] = [],
            fps: Double = 0,
            signatures: [String],
            renderedCues: [SubtitleVideoExportRenderedCue],
            segments: [SubtitleSegment]? = nil,
            settings: SubtitleStyleSettings? = nil,
            renderer: SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer,
            placement: CGAffineTransform? = nil,
            renderSize: CGSize,
            canvasSettings: VideoCanvasDisplaySettings = .default,
            compositionPlan: ExportOverlayCompositionPlan? = nil,
            capacity: Int
        ) {
            self.startTimes = startTimes
            self.endTimes = endTimes
            self.startFrames = startFrames
            self.endFramesExclusive = endFramesExclusive
            self.fps = fps
            self.signatures = signatures
            self.renderedCues = renderedCues
            self.segments = segments
            self.settings = settings
            self.renderer = renderer
            self.legacyPlacement = placement
            self.renderSize = renderSize
            self.renderRect = CGRect(origin: .zero, size: renderSize)
            self.canvasSettings = canvasSettings
            self.compositionPlan = compositionPlan ?? ExportOverlayCompositionPlan(
                canvasWidth: Int(renderSize.width.rounded()),
                canvasHeight: Int(renderSize.height.rounded()),
                fps: fps,
                layers: []
            )
            self.cueIndexByLayerID = Dictionary(
                uniqueKeysWithValues: renderedCues.indices.map { ("subtitle-\($0)", $0) }
            )
            self.capacity = max(1, capacity)
        }

        /// Frame-domain lookup for a decoder/compositor presentation timestamp.
        ///
        /// A-1: cue boundaries are already integer frames
        /// (`quantizedCueTimingsByOrdinal`), so the timestamp that decides which
        /// cue is burned enters that same grid through the quantizer instead of
        /// being compared as a raw `CMTimeGetSeconds` double — that call is a
        /// validated seconds extraction, not a quantizer, and a frame-boundary
        /// decision does not belong in the seconds domain. The rational path also
        /// keeps the PTS out of `Double` entirely, so the comparison cannot
        /// depend on how two different rational spellings of the same instant
        /// round.
        ///
        /// Output identity with the previous seconds comparison is pinned by
        /// `BurnedSubtitleVideoExportCueFrameLookupTests` over both the source
        /// frame grid and the coarser composition grid; the one input where
        /// naive quantization would genuinely diverge (a negative PTS, which the
        /// quantizer clamps to frame 0) is fail-closed in `cueFrame`.
        ///
        /// Fail-closed: with no usable export rate there is no frame grid, so the
        /// seconds comparison stays authoritative rather than assuming a rate.
        func overlay(at time: CMTime) -> CIImage? {
            guard let frame = BurnedSubtitleVideoExportRenderer.cueFrame(
                forPresentationTime: time,
                fps: fps
            ), startFrames.count == startTimes.count,
                  endFramesExclusive.count == endTimes.count else {
                return overlay(at: FrameTimeQuantizer.seconds(from: time))
            }
            return compositedOverlay(atFrame: frame)
        }

        /// Cues are sorted by start time and resolved to be non-overlapping, so the
        /// active cue at `time` is the last one whose start is `<= time` — found by
        /// binary search and then validated against its exclusive end.
        func overlay(at time: TimeInterval) -> CIImage? {
            if fps > 0 {
                let frame = max(0, FrameClockSync.frame(for: time, fps: fps, mode: .floor))
                return compositedOverlay(atFrame: frame)
            }
            guard !startTimes.isEmpty else { return nil }
            var low = 0
            var high = startTimes.count - 1
            var candidate = -1
            while low <= high {
                let mid = (low + high) / 2
                if startTimes[mid] <= time {
                    candidate = mid
                    low = mid + 1
                } else {
                    high = mid - 1
                }
            }
            guard candidate >= 0, time < endTimes[candidate] else { return nil }
            return positionedOverlay(forCueAt: candidate, frame: nil, layer: nil)
        }

        /// Orders and composites every layer active on this frame. The current
        /// adapter contributes one subtitle visual, but the coordinator already
        /// supports overlapping future payloads without changing frame lookup or
        /// source-over ordering.
        private func compositedOverlay(atFrame frame: Int) -> CIImage? {
            var result: CIImage?
            for layer in compositionPlan.activeLayers(at: frame) {
                guard let cueIndex = cueIndexByLayerID[layer.stableID],
                      let image = positionedOverlay(
                        forCueAt: cueIndex,
                        frame: frame,
                        layer: layer
                      ) else {
                    continue
                }
                result = result.map { image.composited(over: $0) } ?? image
            }
            return result
        }

        #if DEBUG
        var cachedOverlayCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return cache.count
        }
        #endif

        /// Returns the positioned overlay for the cue at `index`, rasterizing it on
        /// first use. A cache hit returns immediately; a miss rasterizes OUTSIDE
        /// `lock` (so different cues can render in parallel) and then inserts under
        /// the lock, reusing whatever a racing frame may have inserted first.
        private func positionedOverlay(
            forCueAt index: Int,
            frame: Int?,
            layer: ExportOverlayLayerDescriptor?
        ) -> CIImage? {
            let renderedCue: SubtitleVideoExportRenderedCue
            if let frame,
               let segments,
               segments.indices.contains(index),
               let settings,
               fps > 0 {
                renderedCue = SubtitleVideoExportRenderer.renderedCue(
                    for: segments[index],
                    settings: settings,
                    projectFrame: frame,
                    fps: fps
                )
            } else {
                renderedCue = renderedCues[index]
            }
            let layerFrame = layer?.canvasFrame ?? renderRect
            let opacity = layer?.opacity ?? 1
            let signature = [
                renderedCue.renderSignature,
                String(format: "%.3f,%.3f,%.3f,%.3f", layerFrame.minX, layerFrame.minY, layerFrame.width, layerFrame.height),
                String(format: "%.4f", opacity)
            ].joined(separator: "|")
            lock.lock()
            if let cached = cache[signature] {
                touch(signature)
                lock.unlock()
                return cached
            }
            lock.unlock()

            let positioned: CIImage? = renderer.image(for: renderedCue).map { image in
                let source = CIImage(cgImage: image)
                if layer == nil, let legacyPlacement {
                    return source.transformed(by: legacyPlacement)
                }
                var output = BurnedSubtitleVideoExportRenderer
                    .positionedOverlayImage(
                        source,
                        layerFrame: layerFrame,
                        renderSize: renderSize
                    )
                if opacity < 1 {
                    let scalar = CGFloat(opacity)
                    output = output.applyingFilter(
                        "CIColorMatrix",
                        parameters: [
                            "inputRVector": CIVector(x: scalar, y: 0, z: 0, w: 0),
                            "inputGVector": CIVector(x: 0, y: scalar, z: 0, w: 0),
                            "inputBVector": CIVector(x: 0, y: 0, z: scalar, w: 0),
                            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: scalar)
                        ]
                    )
                }
                return output
            }

            lock.lock()
            defer { lock.unlock() }
            // A concurrent frame with the same signature may have won the race; if
            // so keep its entry so identical cues stay pointer-stable.
            if let existing = cache[signature] {
                touch(signature)
                return existing
            }
            cache[signature] = positioned
            recency.insert(signature, at: 0)
            evictIfNeeded()
            return positioned
        }

        /// Promotes `signature` to most-recently-used. Caller holds `lock`.
        private func touch(_ signature: String) {
            guard let position = recency.firstIndex(of: signature), position != 0 else { return }
            recency.remove(at: position)
            recency.insert(signature, at: 0)
        }

        /// Drops least-recently-used entries until `cache` fits `capacity`.
        /// Caller holds `lock`.
        private func evictIfNeeded() {
            while cache.count > capacity, let evicted = recency.popLast() {
                cache.removeValue(forKey: evicted)
            }
        }
    }

    /// Maps a decoder/compositor presentation timestamp onto the cue frame grid.
    ///
    /// A-1 fail-closed: `nil` when the export rate is unknown or the timestamp is
    /// not numeric. A missing rate must never fall back to 30 fps — the caller
    /// keeps the (unquantized but rate-free) seconds comparison instead.
    /// `.floor` is the frame *containing* the timestamp, which is exactly what
    /// the half-open seconds comparison expressed, so the selected cue does not
    /// move for any reachable timestamp.
    /// A negative timestamp is also fail-closed, and deliberately so: the
    /// quantizer clamps every non-positive time to frame 0, which would make a
    /// pre-roll/edit-list PTS activate the first cue even though the seconds
    /// comparison correctly reported "before every cue". Returning `nil` keeps
    /// the proven behavior for that case instead of inventing frame 0.
    nonisolated static func cueFrame(
        forPresentationTime time: CMTime,
        fps: Double
    ) -> Int? {
        guard fps.isFinite,
              fps > 0,
              time.isValid,
              time.isNumeric,
              CMTimeCompare(time, .zero) >= 0 else {
            return nil
        }
        return FrameClockSync.frame(for: time, fps: fps, mode: .floor)
    }

    /// Last cue whose start frame is `<= frame`, validated against its exclusive
    /// end frame. Cues arrive sorted and non-overlapping from
    /// `quantizedCueTimingsByOrdinal`, so this is the frame-domain twin of the
    /// seconds binary search in `OverlayTimeline.overlay(at:)`.
    nonisolated static func activeCueIndex(
        frame: Int,
        startFrames: [Int],
        endFramesExclusive: [Int]
    ) -> Int? {
        guard !startFrames.isEmpty,
              startFrames.count == endFramesExclusive.count else {
            return nil
        }
        var low = 0
        var high = startFrames.count - 1
        var candidate = -1
        while low <= high {
            let mid = (low + high) / 2
            if startFrames[mid] <= frame {
                candidate = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        guard candidate >= 0, frame < endFramesExclusive[candidate] else { return nil }
        return candidate
    }

    /// Builds the on-demand subtitle adapter and generic ordered/timed overlay
    /// composition consumed by every export surface.
    private nonisolated static func makeOverlayTimeline(
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings
    ) -> OverlayTimeline {
        let renderSize = CGSize(width: plan.renderWidth, height: plan.renderHeight)
        let overlayFrame = subtitleOverlayFrame(
            renderWidth: plan.renderWidth,
            renderHeight: plan.renderHeight,
            settings: settings,
            presentationReferenceWidth: plan.presentationReferenceWidth
        )
        let overlayImageHeight = Int(overlayFrame.height.rounded())
        let overlayRenderer = SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer(
            width: plan.renderWidth,
            height: overlayImageHeight,
            settings: settings,
            referenceHeight: CGFloat(plan.renderHeight),
            presentationReferenceWidth: plan.presentationReferenceWidth
        )
        let compositionPlan = ExportOverlayCompositionPlan(
            canvasWidth: plan.renderWidth,
            canvasHeight: plan.renderHeight,
            fps: plan.fps,
            layers: cues.enumerated().map { index, cue in
                SubtitleExportOverlayAdapter.layer(
                    stableID: "subtitle-\(index)",
                    startFrame: cue.timing.startFrame,
                    endFrameExclusive: cue.timing.endFrameExclusive,
                    canvasFrame: overlayFrame,
                    renderedCue: cue.renderedCue,
                    includesBackground: settings.isBackgroundEnabled
                )
            }
        )
        return OverlayTimeline(
            startTimes: cues.map(\.timing.startTime),
            endTimes: cues.map(\.timing.endTime),
            // Same grid the cue timings were quantized on (`makeCues` uses
            // `plan.fps`), so the per-frame lookup never re-derives a rate.
            startFrames: cues.map(\.timing.startFrame),
            endFramesExclusive: cues.map(\.timing.endFrameExclusive),
            fps: plan.fps,
            signatures: cues.map(\.renderedCue.renderSignature),
            renderedCues: cues.map(\.renderedCue),
            segments: cues.map(\.segment),
            settings: settings,
            renderer: overlayRenderer,
            renderSize: renderSize,
            canvasSettings: plan.canvasSettings,
            compositionPlan: compositionPlan,
            capacity: 24
        )
    }

    /// Composites the active subtitle overlay (if any) onto a display-oriented
    /// source `CIImage` at `timeSeconds`, normalized into the timeline's render
    /// size and cropped to it. Shared by the composition handler and the writer
    /// loop so both paths burn identical pixels.
    private nonisolated static func compositeSourceFrame(
        _ source: CIImage,
        overlayTimeline timeline: OverlayTimeline,
        presentationTime: CMTime
    ) -> CIImage {
        let renderSize = timeline.renderSize
        let renderRect = timeline.renderRect
        let scaledSource = transformedSourceFrame(
            source,
            renderSize: renderSize,
            settings: timeline.canvasSettings
        )
        guard let overlay = timeline.overlay(at: presentationTime) else {
            return scaledSource.cropped(to: renderRect)
        }
        return overlay.composited(over: scaledSource).cropped(to: renderRect)
    }

    /// Normalizes the decoded source into the selected canvas. This is applied
    /// once at the final composed asset, so a project containing multiple clips
    /// receives exactly the same aspect/fit policy for every clip.
    private nonisolated static func transformedSourceFrame(
        _ source: CIImage,
        renderSize: CGSize,
        settings: VideoCanvasDisplaySettings
    ) -> CIImage {
        let extent = source.extent
        guard extent.width > 0, extent.height > 0,
              renderSize.width > 0, renderSize.height > 0 else {
            return source
        }

        let normalized = source.transformed(
            by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY)
        )
        let sourceSize = extent.size
        let target = CGRect(origin: .zero, size: renderSize)
        let destination: CGRect
        switch settings.fitMethod {
        case .stretch:
            destination = target
        case .fill:
            destination = aspectFillRect(contentSize: sourceSize, in: target)
        case .fit, .actual, .custom:
            destination = SubtitleOverlayPresentationMetrics.aspectFitRect(
                contentSize: sourceSize,
                in: target
            )
        }

        let baseTransform = CGAffineTransform(
            translationX: destination.minX,
            y: destination.minY
        ).concatenating(
            CGAffineTransform(
                scaleX: destination.width / sourceSize.width,
                y: destination.height / sourceSize.height
            )
        )
        let adjustedTransform: CGAffineTransform
        if settings.appliesCustomSourceTransform {
            let center = CGPoint(x: target.midX, y: target.midY)
            adjustedTransform = baseTransform
                .concatenating(CGAffineTransform(
                    translationX: -center.x,
                    y: -center.y
                ))
                .concatenating(CGAffineTransform(
                    scaleX: settings.effectiveScaleX,
                    y: settings.effectiveScaleY
                ))
                .concatenating(CGAffineTransform(
                    translationX: center.x + settings.effectivePosition.x,
                    y: center.y + settings.effectivePosition.y
                ))
        } else {
            adjustedTransform = baseTransform
        }

        let background = CIImage(color: CIColor.black).cropped(to: target)
        return normalized
            .transformed(by: adjustedTransform)
            .composited(over: background)
            .cropped(to: target)
    }

    private nonisolated static func aspectFillRect(contentSize: CGSize, in bounds: CGRect) -> CGRect {
        guard contentSize.width > 0, contentSize.height > 0,
              bounds.width > 0, bounds.height > 0 else { return bounds }
        let scale = max(bounds.width / contentSize.width, bounds.height / contentSize.height)
        let size = CGSize(width: contentSize.width * scale, height: contentSize.height * scale)
        return CGRect(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    nonisolated static func positionedOverlayImage(
        _ source: CIImage,
        layerFrame: CGRect,
        renderSize: CGSize
    ) -> CIImage {
        let extent = source.extent
        let normalized = source.transformed(
            by: CGAffineTransform(
                translationX: -extent.minX,
                y: -extent.minY
            )
        )
        let scaleX = extent.width > 0 ? layerFrame.width / extent.width : 1
        let scaleY = extent.height > 0 ? layerFrame.height / extent.height : 1
        return normalized
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .transformed(by: CGAffineTransform(
                translationX: layerFrame.minX,
                y: renderSize.height - layerFrame.maxY
            ))
    }

    nonisolated static func subtitleOverlayFrame(
        renderWidth: Int,
        renderHeight: Int,
        settings: SubtitleStyleSettings,
        presentationReferenceWidth: CGFloat? = nil
    ) -> CGRect {
        let safeRenderHeight = max(1, CGFloat(renderHeight))
        let desiredOverlayHeight = CGFloat(
            SubtitleVideoExportRenderer.overlayRenderHeight(
                settings: settings,
                width: renderWidth,
                height: renderHeight,
                presentationReferenceWidth: presentationReferenceWidth
            )
        )
        let bottomInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: CGFloat(renderWidth),
            containerHeight: CGFloat(renderHeight),
            referenceWidth: presentationReferenceWidth
                ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth
        )
        let effectiveBottomInset = min(
            bottomInset,
            max(0, safeRenderHeight - 1)
        )
        let availableOverlayHeight = max(1, safeRenderHeight - effectiveBottomInset)
        let overlayHeight = min(desiredOverlayHeight, availableOverlayHeight)
        let y = max(0, safeRenderHeight - overlayHeight - effectiveBottomInset)
        return CGRect(
            x: 0,
            y: y.rounded(.down),
            width: CGFloat(renderWidth),
            height: overlayHeight
        )
    }

    nonisolated static func outputFileIsUsable(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attributes[.size] as? NSNumber else {
            return false
        }
        return fileSize.int64Value > 0
    }

    nonisolated static func opacityAnimationKeyTimes(
        startTime: TimeInterval,
        endTime: TimeInterval,
        totalDuration: TimeInterval
    ) -> [Double] {
        let total = max(totalDuration, 0.001)
        let start = max(0, min(startTime / total, 1))
        let end = max(start, min(endTime / total, 1))
        let epsilon = min(0.0015, max(0.0001, 1 / max(total * 240, 1)))
        let before = max(0, start - epsilon)
        let visibleEnd = max(start, end - epsilon)

        return [0, before, start, visibleEnd, end, 1]
    }

    nonisolated static func normalizedRenderSize(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform
    ) -> CGSize {
        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(preferredTransform)
            .standardized
        let width = abs(transformedRect.width.rounded())
        let height = abs(transformedRect.height.rounded())
        if width > 0, height > 0 {
            return CGSize(width: width, height: height)
        }
        return CGSize(
            width: abs(naturalSize.width.rounded()),
            height: abs(naturalSize.height.rounded())
        )
    }

    nonisolated static func normalizedVideoTransform(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform
    ) -> CGAffineTransform {
        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(preferredTransform)
            .standardized
        guard transformedRect.width > 0, transformedRect.height > 0 else {
            return preferredTransform
        }
        return preferredTransform.concatenating(
            CGAffineTransform(
                translationX: -transformedRect.minX,
                y: -transformedRect.minY
            )
        )
    }

    private nonisolated static func normalizedRenderSize(for track: AVAssetTrack) async -> CGSize {
        let trackLoaded = try? await track.load(.naturalSize, .preferredTransform)
        return normalizedRenderSize(
            naturalSize: trackLoaded?.0 ?? .zero,
            preferredTransform: trackLoaded?.1 ?? .identity
        )
    }

    private nonisolated static func validDuration(_ duration: CMTime) -> CMTime {
        guard FrameTimeQuantizer.seconds(from: duration) > 0 else {
            return FrameTimeQuantizer.cmTime(seconds: 1, preferredTimescale: 600)
        }
        return duration
    }

    private nonisolated static func fileType(
        for format: EditorInterfaceSettings.VideoExportFormat
    ) -> AVFileType {
        switch format {
        case .mp4:
            return .mp4
        case .mov:
            return .mov
        }
    }

    private nonisolated static func even(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value + 1
    }

    private nonisolated static func sanitizedStem(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "subtitle_video" }
        let invalidCharacters = CharacterSet(charactersIn: "\\/:*?\"<>|")
        let parts = trimmed.components(separatedBy: invalidCharacters)
        let joined = parts.joined(separator: "_")
        return joined.isEmpty ? "subtitle_video" : joined
    }
}
