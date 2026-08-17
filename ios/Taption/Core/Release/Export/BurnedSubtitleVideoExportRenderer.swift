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

    init(
        sourceID: String,
        displayName: String,
        asset: AVAsset,
        videoComposition: AVVideoComposition? = nil,
        audioMix: AVAudioMix? = nil
    ) {
        self.sourceID = sourceID
        self.displayName = displayName
        self.asset = asset
        self.videoComposition = videoComposition
        self.audioMix = audioMix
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
}

struct BurnedSubtitleVideoExportPlan: Equatable, Sendable {
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let renderWidth: Int
    let renderHeight: Int
    let canvasSettings: VideoCanvasDisplaySettings
    let fps: Double
    let duration: TimeInterval
    let outputFilename: String
    let sourceCodec: String?
    let sourceBitrate: Int?
    let sourceColorPrimaries: String?
    let sourceTransferFunction: String?
    let sourceAudioTrackCount: Int
    let sourceAudioPreservationPolicy: String
    let deviceTier: String
    let presetCandidates: [String]
    let allowsMultiPass: Bool
    let progressPollNanoseconds: UInt64
    /// Runtime evidence from the writer path. These fields are deliberately
    /// plain values so the export result can be logged by the UI actor without
    /// reaching back into VideoToolbox objects.
    var encodingBackend: String = "unknown"
    var hardwareEncoderUsed: Bool = false
    var effectiveEncoderID: String? = nil
    var compositorBackend: String = "unknown"
    var stageTimingsMilliseconds: [String: Double] = [:]
    var softwareFallbackReason: String? = nil
}

/// Runtime evidence for one burned-video export. Capability catalogs are not
/// enough here: the encoder is marked hardware-backed only after a required
/// VideoToolbox session is created and its read-only hardware property is
/// queried.
struct BurnedSubtitleVideoExportDiagnostics: Equatable, Sendable {
    let encodingBackend: String
    let hardwareEncoderUsed: Bool
    let effectiveEncoderID: String?
    let compositorBackend: String
    let stageTimingsMilliseconds: [String: Double]
    let softwareFallbackReason: String?
}

nonisolated struct BurnedSubtitleVideoEncoderProbe: Sendable {
    let codecName: String
    let usingHardware: Bool
    let encoderID: String?
    let failureReason: String?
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

/// Owns a VideoToolbox session and returns compressed samples in presentation
/// order. The first attempt can require hardware; the fallback attempt uses the
/// same direct path without that requirement so the effective encoder remains
/// queryable. AVAssetWriter receives the samples in passthrough mode and only
/// owns container muxing and audio.
private nonisolated final class BurnedSubtitleVideoEncoderCallbackBox: @unchecked Sendable {
    var receive: ((OSStatus, CMSampleBuffer?) -> Void)?
}

private nonisolated final class BurnedSubtitleVideoDirectEncoder: @unchecked Sendable {
    private var session: VTCompressionSession!
    private let semaphore = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var pendingSamples: [CMSampleBuffer] = []
    private var callbackError: OSStatus?
    private let callbackBox: BurnedSubtitleVideoEncoderCallbackBox
    private let codec: CMVideoCodecType
    private let width: Int
    private let height: Int
    private let averageBitRate: Int
    private let frameRate: Double
    private let profileLevel: String
    private let colorSpace: HEVCEncodeParameters.ColorSpace
    private let sourceImageBufferAttributes: CFDictionary
    private let requiresHardware: Bool

    private(set) var encoderID: String?
    private(set) var usingHardware = false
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
        requiresHardware: Bool
    ) throws {
        self.codec = codec
        self.width = width
        self.height = height
        self.averageBitRate = averageBitRate
        self.frameRate = frameRate
        self.profileLevel = profileLevel
        self.colorSpace = colorSpace
        self.sourceImageBufferAttributes = sourceImageBufferAttributes
        self.requiresHardware = requiresHardware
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
        lock.lock()
        pendingSamples.removeAll(keepingCapacity: true)
        callbackError = nil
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
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) rejected frame (\(status))"
            )
        }
        let waitStatus = VTCompressionSessionCompleteFrames(
            session,
            untilPresentationTimeStamp: CMTime.invalid
        )
        guard waitStatus == noErr else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) wait failed (\(waitStatus))"
            )
        }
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

        lock.lock()
        defer { lock.unlock() }
        if let callbackError {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) callback failed (\(callbackError))"
            )
        }
        guard let sample = pendingSamples.first else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "\(encoderModeLabel) produced an empty sample"
            )
        }
        if formatDescription == nil {
            formatDescription = CMSampleBufferGetFormatDescription(sample)
        }
        pendingSamples.removeFirst()
        return sample
    }

    func prepareFormatHint(width: Int, height: Int, sourceImageBufferAttributes: CFDictionary) throws {
        guard formatDescription == nil else { return }
        var pixelBuffer: CVPixelBuffer?
        let pixelBufferStatus = CVPixelBufferCreate(
            kCFAllocatorDefault,
            max(16, width),
            max(16, height),
            kCVPixelFormatType_32BGRA,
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
        try setRequiredProperty(kVTCompressionPropertyKey_RealTime, value: kCFBooleanFalse, name: "real-time")
        try setRequiredProperty(kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse, name: "frame-reordering")
        try setRequiredProperty(kVTCompressionPropertyKey_AverageBitRate, value: averageBitRate as CFNumber, name: "bit-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ExpectedFrameRate, value: frameRate as CFNumber, name: "frame-rate")
        try setRequiredProperty(kVTCompressionPropertyKey_ProfileLevel, value: profileLevel as CFString, name: "profile")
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
        if requiresHardware, !usingHardware {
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

    private var encoderSpecification: CFDictionary? {
        guard requiresHardware else { return nil }
        return [
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: kCFBooleanTrue as Any
        ] as CFDictionary
    }

    private var encoderModeLabel: String {
        requiresHardware ? "required hardware encoder" : "software-capable encoder"
    }

    private func receive(status: OSStatus, sampleBuffer: CMSampleBuffer?) {
        lock.lock()
        if status != noErr {
            callbackError = status
        } else if let sampleBuffer {
            pendingSamples.append(sampleBuffer)
        }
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
    case exportSessionUnavailable
    case unsupportedFileType
    case videoCompositionUnavailable
    case exportFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingVideoTrack, .videoCompositionUnavailable, .exportSessionUnavailable, .unsupportedFileType:
            return AppUIStrings.videoWithSubtitlesExportUnavailableMessage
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
        allowExportSessionFallback: Bool = true,
        canvasSettings: VideoCanvasDisplaySettings = .default,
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
        let metadata = await VideoFileMetadata.load(from: asset)
        let sourceProfile = BurnedSubtitleVideoEncodingPolicy.sourceProfile(from: metadata)
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile()
        let plan = try await makePlan(
            asset: asset,
            sourceDisplayName: source.displayName,
            fallbackBaseName: fallbackBaseName,
            outputFormat: outputFormat,
            fps: fps,
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            canvasSettings: canvasSettings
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
            allowExportSessionFallback: allowExportSessionFallback,
            reportProgress: reportProgress,
            reportEncodingNotice: reportEncodingNotice
        )
        var renderedPlan = plan
        renderedPlan.encodingBackend = diagnostics.encodingBackend
        renderedPlan.hardwareEncoderUsed = diagnostics.hardwareEncoderUsed
        renderedPlan.effectiveEncoderID = diagnostics.effectiveEncoderID
        renderedPlan.compositorBackend = diagnostics.compositorBackend
        renderedPlan.stageTimingsMilliseconds = diagnostics.stageTimingsMilliseconds
        renderedPlan.softwareFallbackReason = diagnostics.softwareFallbackReason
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
        let metadata = await VideoFileMetadata.load(from: asset)
        let sourceProfile = BurnedSubtitleVideoEncodingPolicy.sourceProfile(from: metadata)
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile()
        let plan = try await makePlan(
            asset: asset,
            sourceDisplayName: source.displayName,
            fallbackBaseName: fallbackBaseName,
            outputFormat: outputFormat,
            fps: fps,
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            canvasSettings: canvasSettings,
            outputFilenameSuffix: "flattened"
        )
        let (outputURL, diagnostics) = try await render(
            asset: asset,
            sourceVideoComposition: source.runtimeVideoComposition,
            sourceAudioMix: source.runtimeAudioMix,
            plan: plan,
            cues: [],
            settings: .desktopDefault,
            allowExportSessionFallback: true,
            reportProgress: reportProgress
        )
        var renderedPlan = plan
        renderedPlan.encodingBackend = diagnostics.encodingBackend
        renderedPlan.hardwareEncoderUsed = diagnostics.hardwareEncoderUsed
        renderedPlan.effectiveEncoderID = diagnostics.effectiveEncoderID
        renderedPlan.compositorBackend = diagnostics.compositorBackend
        renderedPlan.stageTimingsMilliseconds = diagnostics.stageTimingsMilliseconds
        renderedPlan.softwareFallbackReason = diagnostics.softwareFallbackReason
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
            !segment.isGap && !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private nonisolated static func makePlan(
        asset: AVAsset,
        sourceDisplayName: String,
        fallbackBaseName: String,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fps: Double,
        sourceProfile: BurnedSubtitleVideoSourceProfile,
        deviceProfile: BurnedSubtitleVideoDeviceProfile,
        canvasSettings: VideoCanvasDisplaySettings,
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
        let sessionPolicy = BurnedSubtitleVideoEncodingPolicy.sessionPolicy(
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            outputFormat: outputFormat,
            renderWidth: even(Int(renderSize.width.rounded())),
            renderHeight: even(Int(renderSize.height.rounded())),
            requireHEVCOutput: true
        )

        return BurnedSubtitleVideoExportPlan(
            outputFormat: outputFormat,
            renderWidth: even(Int(renderSize.width.rounded())),
            renderHeight: even(Int(renderSize.height.rounded())),
            canvasSettings: canvasSettings,
            fps: normalizedFPS,
            duration: duration,
            outputFilename: "\(baseName)_\(outputFilenameSuffix).\(outputFormat.rawValue)",
            sourceCodec: sourceProfile.codec,
            sourceBitrate: sourceProfile.bitrate,
            sourceColorPrimaries: sourceProfile.colorPrimaries,
            sourceTransferFunction: sourceProfile.transferFunction,
            sourceAudioTrackCount: sourceAudioTrackCount,
            sourceAudioPreservationPolicy: sourceAudioTrackCount > 0
                ? "copy_source_audio_tracks"
                : "no_audio_fallback",
            deviceTier: deviceProfile.tierLabel,
            presetCandidates: sessionPolicy.presetCandidates,
            allowsMultiPass: sessionPolicy.allowsMultiPass,
            progressPollNanoseconds: sessionPolicy.progressPollNanoseconds
        )
    }

    /// P2: prefer the `AVAssetWriter` reader→burn→writer path, which controls the
    /// HEVC bitrate/profile/color (via `HEVCExportSettingsBuilder`) that the
    /// `AVAssetExportSession` preset could not, and exposes a per-frame thermal
    /// hook. Any non-cancel failure falls back to the proven session path, which
    /// stays intact until the writer path is device-proven (hvc1 sample entry, HDR
    /// color are the remaining Dex device-confirm items).
    private nonisolated static func render(
        asset: AVAsset,
        sourceVideoComposition: AVVideoComposition?,
        sourceAudioMix: AVAudioMix?,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        allowExportSessionFallback: Bool = true,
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
                reportProgress: reportProgress,
                reportEncodingNotice: reportEncodingNotice
            )
        } catch BurnedSubtitleVideoExportRenderError.cancelled {
            throw BurnedSubtitleVideoExportRenderError.cancelled
        } catch is CancellationError {
            throw BurnedSubtitleVideoExportRenderError.cancelled
        } catch {
            // Writer path failed for a non-cancel reason — fall back to the proven
            // AVAssetExportSession path so a P2 regression never blocks an export.
            // Tests pass `allowExportSessionFallback: false` to force the writer
            // path so a writer-path failure surfaces instead of being masked.
            // A runtime A/B composition must never silently fall back to the
            // legacy single-track exporter: doing so would produce a valid file
            // with missing transition frames or unmixed audio.
            guard allowExportSessionFallback,
                  sourceVideoComposition == nil,
                  sourceAudioMix == nil else { throw error }
            await reportEncodingNotice(AppUIStrings.videoWithSubtitlesSoftwareEncodingFallbackMessage)
            return try await renderViaExportSession(
                asset: asset,
                plan: plan,
                cues: cues,
                settings: settings,
                reportProgress: reportProgress
            )
        }
    }

    private nonisolated static func renderViaExportSession(
        asset: AVAsset,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        reportProgress: @escaping @Sendable (Double) async -> Void
    ) async throws -> (URL, BurnedSubtitleVideoExportDiagnostics) {
        let exportAsset = await AVAssetExportSessionFeasibility.makeExportComposition(from: asset) ?? asset
        let tracks = try? await exportAsset.load(.tracks)
        guard let videoTrack = tracks?.first(where: { $0.mediaType == .video }) else {
            throw BurnedSubtitleVideoExportRenderError.missingVideoTrack
        }
        guard let videoComposition = await makeVideoComposition(
            asset: exportAsset,
            videoTrack: videoTrack,
            plan: plan,
            cues: cues,
            settings: settings
        ) else {
            throw BurnedSubtitleVideoExportRenderError.videoCompositionUnavailable
        }

        let outputFileType = fileType(for: plan.outputFormat)
        guard let session = exportSession(
            asset: exportAsset,
            presetCandidates: plan.presetCandidates,
            outputFileType: outputFileType
        ) else {
            throw BurnedSubtitleVideoExportRenderError.exportSessionUnavailable
        }

        let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "burned-subtitle-video-export"
        )
        let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
        try? FileManager.default.removeItem(at: outputURL)

        session.outputURL = outputURL
        session.outputFileType = outputFileType
        session.shouldOptimizeForNetworkUse = false
        session.canPerformMultiplePassesOverSourceMediaData = plan.allowsMultiPass
        session.videoComposition = videoComposition
        session.metadata = await copiedMetadata(from: asset)

        await reportProgress(0)
        // Use the async state stream instead of deprecated status polling while export(to:as:) runs.
        let progressTask = Task {
            var lastReportedProgress = 0.0
            var lastReportedPercent = 0
            for await state in session.states(updateInterval: max(0.05, Double(plan.progressPollNanoseconds) / 1_000_000_000)) {
                guard !Task.isCancelled else { break }
                guard case .exporting(let exportProgress) = state else {
                    continue
                }
                let progress = max(
                    lastReportedProgress,
                    streamedProgressValue(rawProgress: exportProgress.fractionCompleted)
                )
                let percent = Int((progress * 100).rounded(.down))
                if percent != lastReportedPercent {
                    lastReportedPercent = percent
                    lastReportedProgress = progress
                    await reportProgress(progress)
                }
            }
        }

        do {
            try await session.export(to: outputURL, as: outputFileType)
        } catch is CancellationError {
            progressTask.cancel()
            _ = await progressTask.result
            throw BurnedSubtitleVideoExportRenderError.cancelled
        } catch {
            progressTask.cancel()
            _ = await progressTask.result
            throw BurnedSubtitleVideoExportRenderError.exportFailed(error.localizedDescription)
        }
        progressTask.cancel()
        _ = await progressTask.result

        guard outputFileIsUsable(outputURL) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }

        await reportProgress(1)
        return (
            outputURL,
            BurnedSubtitleVideoExportDiagnostics(
                encodingBackend: "AVAssetExportSession",
                hardwareEncoderUsed: false,
                effectiveEncoderID: nil,
                compositorBackend: "AVFoundation",
                stageTimingsMilliseconds: [:],
                softwareFallbackReason: "writer_path_failed"
            )
        )
    }

    /// P2 encode: `AVAssetReader` (source video BGRA + audio passthrough) →
    /// per-frame CIFilter subtitle burn-in (shared `compositeSourceFrame`) →
    /// `AVAssetWriter` HEVC output built from `HEVCExportSettingsBuilder` (bitrate/
    /// profile/color). CFR: every decoded source frame is appended at its own PTS,
    /// so video stays frame-locked to the passthrough audio. Runs on the iOS
    /// Simulator (SDR/bt709); hvc1-strict + HDR color are Dex device-confirm items.
    private nonisolated static func renderViaAVAssetWriter(
        asset: AVAsset,
        sourceVideoComposition: AVVideoComposition?,
        sourceAudioMix: AVAudioMix?,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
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

        let transferFunction = (plan.sourceTransferFunction ?? "").lowercased()
        let primaries = (plan.sourceColorPrimaries ?? "").lowercased()
        let hdrIsHLG = transferFunction.contains("hlg")
        let isHDR = hdrIsHLG
            || transferFunction.contains("pq")
            || transferFunction.contains("2084")
            || primaries.contains("2020")
        // Keep the source color intent in the direct VT session and in the
        // AVAssetWriter fallback settings. The compositor remains in the source
        // pixel format; only the encoder metadata/profile changes here.
        let parameters = HEVCExportBitratePolicy.parameters(
            width: width,
            height: height,
            fps: plan.fps,
            tier: .balanced,
            isHDR: isHDR,
            hdrIsHLG: hdrIsHLG
        )
        // Adaptive codec: HEVC when a real encoder exists (device), graceful H.264
        // fallback when it does not (the iOS Simulator has no HEVC encoder — the
        // writer input would otherwise never become ready and the export stalls).
        // The reader→CIFilter burn→writer→mux pipeline is identical either way;
        // only the codec byte differs, so the whole path stays device-free testable.
        let codec = isHEVCEncoderAvailable() ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264
        var encoderProbe = hardwareEncoderProbe(
            codec: codec,
            width: width,
            height: height
        )
        let useHEVC = codec == kCMVideoCodecType_HEVC
        var sourcePixelBufferAttributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(
            width: width,
            height: height
        )
        sourcePixelBufferAttributes[kCVPixelBufferMetalCompatibilityKey as String] = true
        let profileLevel = useHEVC
            ? HEVCExportSettingsBuilder.profileLevel(parameters.profile)
            : AVVideoProfileLevelH264HighAutoLevel

        func makeDirectEncoder(requiresHardware: Bool) throws -> BurnedSubtitleVideoDirectEncoder {
            let candidate = try BurnedSubtitleVideoDirectEncoder(
                codec: codec,
                width: width,
                height: height,
                averageBitRate: parameters.averageBitRateBitsPerSecond,
                frameRate: Double(parameters.expectedFrameRate),
                profileLevel: profileLevel,
                colorSpace: parameters.colorSpace,
                sourceImageBufferAttributes: sourcePixelBufferAttributes as CFDictionary,
                requiresHardware: requiresHardware
            )
            try candidate.prepareFormatHint(
                width: width,
                height: height,
                sourceImageBufferAttributes: sourcePixelBufferAttributes as CFDictionary
            )
            return candidate
        }

        var directEncoder: BurnedSubtitleVideoDirectEncoder?
        if encoderProbe.usingHardware {
            do {
                let candidate = try makeDirectEncoder(requiresHardware: true)
                directEncoder = candidate
                encoderProbe = BurnedSubtitleVideoEncoderProbe(
                    codecName: encoderProbe.codecName,
                    usingHardware: true,
                    encoderID: candidate.encoderID,
                    failureReason: nil
                )
            } catch {
                directEncoder = nil
                encoderProbe = BurnedSubtitleVideoEncoderProbe(
                    codecName: encoderProbe.codecName,
                    usingHardware: false,
                    encoderID: nil,
                    failureReason: "hardware_encoder_runtime_creation_failed"
                )
            }
        }
        if directEncoder == nil {
            let hardwareFailureReason = encoderProbe.failureReason
                ?? "hardware_encoder_unavailable"
            await reportEncodingNotice(AppUIStrings.videoWithSubtitlesSoftwareEncodingFallbackMessage)
            do {
                // Keep compressed output on the direct VideoToolbox path even
                // when hardware cannot be required. This is the only fallback
                // that still lets us report the effective encoder instead of
                // inferring it from AVAssetWriter settings.
                let candidate = try makeDirectEncoder(requiresHardware: false)
                directEncoder = candidate
                encoderProbe = BurnedSubtitleVideoEncoderProbe(
                    codecName: encoderProbe.codecName,
                    usingHardware: candidate.usingHardware,
                    encoderID: candidate.encoderID,
                    failureReason: candidate.usingHardware ? nil : hardwareFailureReason
                )
            } catch {
                encoderProbe = BurnedSubtitleVideoEncoderProbe(
                    codecName: encoderProbe.codecName,
                    usingHardware: false,
                    encoderID: nil,
                    failureReason: "\(hardwareFailureReason);software_capable_encoder_creation_failed"
                )
            }
        }
        let videoOutputSettings: [String: Any] = useHEVC
            ? (directEncoder == nil
                ? HEVCExportSettingsBuilder.videoOutputSettings(
                width: width,
                height: height,
                parameters: parameters
                ) : [:])
            : (directEncoder == nil
                ? h264FallbackVideoOutputSettings(
                    width: width,
                    height: height,
                    parameters: parameters
                )
                : [:])

        let outputFileType = fileType(for: plan.outputFormat)
        let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "burned-subtitle-video-writer-export"
        )
        let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
        try? FileManager.default.removeItem(at: outputURL)

        let metalDevice = MTLCreateSystemDefaultDevice()
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: outputFileType)
        guard directEncoder != nil || writer.canApply(outputSettings: videoOutputSettings, forMediaType: .video) else {
            throw BurnedSubtitleVideoExportRenderError.unsupportedFileType
        }
        let videoInput: AVAssetWriterInput
        if let directEncoder, let formatDescription = directEncoder.formatDescription {
            videoInput = AVAssetWriterInput(
                mediaType: .video,
                outputSettings: nil,
                sourceFormatHint: formatDescription
            )
        } else {
            videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoOutputSettings)
        }
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = .identity
        guard writer.canAdd(videoInput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        writer.add(videoInput)
        var pixelBufferAttributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(
            width: width,
            height: height
        )
        if metalDevice != nil {
            pixelBufferAttributes[kCVPixelBufferMetalCompatibilityKey as String] = true
        }
        let adaptor: AVAssetWriterInputPixelBufferAdaptor?
        if directEncoder == nil {
            adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: videoInput,
                sourcePixelBufferAttributes: pixelBufferAttributes
            )
        } else {
            adaptor = nil
        }

        var audioInput: AVAssetWriterInput?
        var audioOutput: AVAssetReaderOutput?
        if let sourceAudioMix, !audioTracks.isEmpty {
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
            if writer.canAdd(candidateAudioInput) {
                writer.add(candidateAudioInput)
                audioInput = candidateAudioInput
                let candidateAudioOutput = AVAssetReaderAudioMixOutput(
                    audioTracks: audioTracks,
                    audioSettings: nil
                )
                candidateAudioOutput.audioMix = sourceAudioMix
                candidateAudioOutput.alwaysCopiesSampleData = false
                audioOutput = candidateAudioOutput
            }
        } else if let audioTrack {
            let formatHint = (try? await audioTrack.load(.formatDescriptions))?.first
            let candidateAudioInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: nil,
                sourceFormatHint: formatHint
            )
            candidateAudioInput.expectsMediaDataInRealTime = false
            if writer.canAdd(candidateAudioInput) {
                writer.add(candidateAudioInput)
                audioInput = candidateAudioInput
                let candidateAudioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
                candidateAudioOutput.alwaysCopiesSampleData = false
                audioOutput = candidateAudioOutput
            }
        }

        let reader = try AVAssetReader(asset: asset)
        let videoSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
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
        var pixelBufferPool: CVPixelBufferPool?
        if let adaptor {
            pixelBufferPool = adaptor.pixelBufferPool
        } else {
            CVPixelBufferPoolCreate(
                kCFAllocatorDefault,
                nil,
                pixelBufferAttributes as CFDictionary,
                &pixelBufferPool
            )
        }
        guard let pool = pixelBufferPool else {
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
            // Drain video and audio in INTERLEAVE, not video-then-audio. AVAssetWriter
            // will not buffer one input unboundedly while the other lags, so a
            // "finish all video, then all audio" pass deadlocks: the video input goes
            // permanently not-ready (~a few dozen frames in) waiting for the audio
            // track to advance, which never starts. Feeding whichever input is ready
            // each turn keeps both tracks moving together.
            var videoFinished = false
            var audioFinished = (audioInput == nil || audioOutput == nil)
            var idleSpins = 0

            while !(videoFinished && audioFinished) {
                if Task.isCancelled { try cancelAndThrowCancelled() }
                // Once the writer fails, its inputs never become ready again — detect
                // it rather than spinning forever.
                if writer.status == .failed {
                    throw BurnedSubtitleVideoExportRenderError.exportFailed(
                        writer.error?.localizedDescription ?? unavailableReason
                    )
                }

                var didWork = false

                let decodeStartedAt = ProcessInfo.processInfo.systemUptime
                if !videoFinished, videoInput.isReadyForMoreMediaData {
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
                        ciContext.render(composited, to: destinationPixelBuffer)
                        stageAccumulator.add("pixel_buffer_conversion", startedAt: pixelBufferConversionStartedAt)
                        let encodeStartedAt = ProcessInfo.processInfo.systemUptime
                        if let directEncoder {
                            let sourceDuration = CMSampleBufferGetDuration(sampleBuffer)
                            let frameDuration = sourceDuration.isValid && sourceDuration.value > 0
                                ? sourceDuration
                                : CMTime(
                                    seconds: 1.0 / max(plan.fps, 1),
                                    preferredTimescale: 60_000
                                )
                            let compressedSample = try directEncoder.encode(
                                pixelBuffer: destinationPixelBuffer,
                                presentationTime: presentationTime,
                                duration: frameDuration
                            )
                            guard videoInput.append(compressedSample) else {
                                throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
                            }
                        } else if let adaptor,
                                  !adaptor.append(destinationPixelBuffer, withPresentationTime: presentationTime) {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
                        }
                        stageAccumulator.add("encode_mux", startedAt: encodeStartedAt)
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
                        videoInput.markAsFinished()
                        videoFinished = true
                        didWork = true
                    }
                }

                if !audioFinished, let audioInput, let audioOutput, audioInput.isReadyForMoreMediaData {
                    if let audioSample = audioOutput.copyNextSampleBuffer() {
                        let audioCopyStartedAt = ProcessInfo.processInfo.systemUptime
                        guard audioInput.append(audioSample) else {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
                        }
                        stageAccumulator.add("audio_copy", startedAt: audioCopyStartedAt)
                        didWork = true
                    } else {
                        audioInput.markAsFinished()
                        audioFinished = true
                        didWork = true
                    }
                }

                if didWork {
                    idleSpins = 0
                } else {
                    // Both inputs are applying backpressure this turn — wait briefly.
                    // Bounded (~60s of 2ms waits) so a genuine stall throws with a
                    // diagnostic instead of hanging indefinitely.
                    idleSpins += 1
                    if idleSpins > 30_000 {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed(
                            "writer stalled: no input drained ["
                                + "writerStatus=\(writer.status.rawValue) "
                                + "readerStatus=\(reader.status.rawValue) "
                                + "videoDone=\(videoFinished) audioDone=\(audioFinished) "
                                + "framesDrained=\(processedVideoFrames)]"
                        )
                    }
                    try await Task.sleep(nanoseconds: 2_000_000)
                }
            }
        } catch let error as BurnedSubtitleVideoExportRenderError {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        } catch is CancellationError {
            // A cooperative cancel raised by any `Task.sleep` in the thermal/idle
            // paths surfaces here as CancellationError. It MUST map to `.cancelled`,
            // not `.exportFailed`: otherwise `render` treats it as a writer failure
            // and restarts the whole export via the AVAssetExportSession fallback
            // instead of terminating it (a user cancel during throttling/backpressure
            // would relaunch the encode).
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
        return (
            outputURL,
            BurnedSubtitleVideoExportDiagnostics(
                encodingBackend: directEncoder == nil
                    ? "AVAssetWriter.unverified"
                    : (encoderProbe.usingHardware
                        ? "VideoToolbox.hardware"
                        : "VideoToolbox.software"),
                hardwareEncoderUsed: encoderProbe.usingHardware,
                effectiveEncoderID: encoderProbe.encoderID,
                compositorBackend: compositorBackend,
                stageTimingsMilliseconds: stageTimings,
                softwareFallbackReason: encoderProbe.failureReason
            )
        )
    }

    /// True when this host can actually *instantiate* an HEVC encode session.
    /// Returns false on the iOS Simulator, which drives the H.264 fallback so the
    /// burned export never stalls on an encoder it cannot create.
    /// `internal` (not `private`) so the export test asserts against the same
    /// decision the renderer makes.
    ///
    /// NOTE: `VTCopyVideoEncoderList` is a *capability catalog* — the Simulator
    /// lists an HEVC entry but fails to create the session (Fig err -12900), which
    /// stalls the writer input forever. The only reliable signal is trying to
    /// create the session; the simulator is additionally short-circuited so the
    /// device-free path is deterministic.
    nonisolated static func isHEVCEncoderAvailable() -> Bool {
        hardwareEncoderProbe(codec: kCMVideoCodecType_HEVC, width: 1280, height: 720).usingHardware
    }

    /// A required-hardware VideoToolbox creation is the only capability check
    /// used by the burned writer. `VTCopyVideoEncoderList` and AVAssetWriter
    /// settings describe possibilities, not the encoder actually selected.
    nonisolated static func hardwareEncoderProbe(
        codec: CMVideoCodecType,
        width: Int,
        height: Int
    ) -> BurnedSubtitleVideoEncoderProbe {
        #if targetEnvironment(simulator)
        return BurnedSubtitleVideoEncoderProbe(
            codecName: codec == kCMVideoCodecType_HEVC ? "HEVC" : "H.264",
            usingHardware: false,
            encoderID: nil,
            failureReason: "hardware_encoder_unavailable_on_simulator"
        )
        #else
        guard #available(iOS 17.4, *) else {
            return BurnedSubtitleVideoEncoderProbe(
                codecName: codec == kCMVideoCodecType_HEVC ? "HEVC" : "H.264",
                usingHardware: false,
                encoderID: nil,
                failureReason: "hardware_encoder_requirement_unavailable"
            )
        }
        let specification = [
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: kCFBooleanTrue as Any
        ] as CFDictionary
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(max(16, width)),
            height: Int32(max(16, height)),
            codecType: codec,
            encoderSpecification: specification,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else {
            return BurnedSubtitleVideoEncoderProbe(
                codecName: codec == kCMVideoCodecType_HEVC ? "HEVC" : "H.264",
                usingHardware: false,
                encoderID: nil,
                failureReason: "required_hardware_encoder_creation_failed_\(status)"
            )
        }
        defer { VTCompressionSessionInvalidate(session) }

        let prepareStatus = VTCompressionSessionPrepareToEncodeFrames(session)
        guard prepareStatus == noErr else {
            return BurnedSubtitleVideoEncoderProbe(
                codecName: codec == kCMVideoCodecType_HEVC ? "HEVC" : "H.264",
                usingHardware: false,
                encoderID: nil,
                failureReason: "required_hardware_encoder_preparation_failed_\(prepareStatus)"
            )
        }

        var hardwareValue: CFTypeRef?
        let hardwareStatus = VTSessionCopyProperty(
            session,
            key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder,
            allocator: nil,
            valueOut: &hardwareValue
        )
        var encoderIDValue: CFTypeRef?
        _ = VTSessionCopyProperty(
            session,
            key: kVTCompressionPropertyKey_EncoderID,
            allocator: nil,
            valueOut: &encoderIDValue
        )
        let usingHardware = hardwareStatus == noErr
            && (hardwareValue as? NSNumber)?.boolValue == true
        let encoderID = (encoderIDValue as? String)
            ?? (encoderIDValue as? NSString).map(String.init)
        return BurnedSubtitleVideoEncoderProbe(
            codecName: codec == kCMVideoCodecType_HEVC ? "HEVC" : "H.264",
            usingHardware: usingHardware,
            encoderID: encoderID,
            failureReason: usingHardware ? nil : "hardware_encoder_property_not_confirmed"
        )
        #endif
    }

    /// H.264 mirror of `HEVCExportSettingsBuilder.videoOutputSettings` — same
    /// controllable bitrate / frame-rate / color, swapped codec + H.264 profile.
    /// Used only when no HEVC encoder is available.
    private nonisolated static func h264FallbackVideoOutputSettings(
        width: Int,
        height: Int,
        parameters: HEVCEncodeParameters
    ) -> [String: Any] {
        let compression: [String: Any] = [
            AVVideoAverageBitRateKey: parameters.averageBitRateBitsPerSecond,
            AVVideoExpectedSourceFrameRateKey: parameters.expectedFrameRate,
            AVVideoAllowFrameReorderingKey: parameters.allowFrameReordering,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
        ]
        return [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: max(2, width),
            AVVideoHeightKey: max(2, height),
            AVVideoCompressionPropertiesKey: compression,
            AVVideoColorPropertiesKey: HEVCExportSettingsBuilder.colorProperties(parameters.colorSpace)
        ]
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
                      segment.end > 0,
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
            guard source.endTime.isFinite, source.endTime > 0 else { return nil }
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

        private let signatures: [String]
        private let renderedCues: [SubtitleVideoExportRenderedCue]
        private let segments: [SubtitleSegment]?
        private let settings: SubtitleStyleSettings?
        private let renderer: SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer
        // Constant transform that scales an overlay bitmap and positions it into the
        // render frame's (bottom-left origin) CoreImage space. Every overlay shares
        // the same source dimensions, so the caller computes this once.
        private let placement: CGAffineTransform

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
            placement: CGAffineTransform,
            renderSize: CGSize,
            canvasSettings: VideoCanvasDisplaySettings = .default,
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
            self.placement = placement
            self.renderSize = renderSize
            self.renderRect = CGRect(origin: .zero, size: renderSize)
            self.canvasSettings = canvasSettings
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
            guard let candidate = BurnedSubtitleVideoExportRenderer.activeCueIndex(
                frame: frame,
                startFrames: startFrames,
                endFramesExclusive: endFramesExclusive
            ) else {
                return nil
            }
            return positionedOverlay(forCueAt: candidate, frame: frame)
        }

        /// Cues are sorted by start time and resolved to be non-overlapping, so the
        /// active cue at `time` is the last one whose start is `<= time` — found by
        /// binary search and then validated against its exclusive end.
        func overlay(at time: TimeInterval) -> CIImage? {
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
            let frame = fps > 0
                ? max(0, FrameClockSync.frame(for: time, fps: fps, mode: .floor))
                : nil
            return positionedOverlay(forCueAt: candidate, frame: frame)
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
        private func positionedOverlay(forCueAt index: Int, frame: Int?) -> CIImage? {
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
            let signature = renderedCue.renderSignature
            lock.lock()
            if let cached = cache[signature] {
                touch(signature)
                lock.unlock()
                return cached
            }
            lock.unlock()

            let positioned: CIImage? = renderer.image(for: renderedCue).map {
                CIImage(cgImage: $0).transformed(by: placement)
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

    /// Builds the on-demand subtitle `OverlayTimeline` + the constant placement
    /// transform shared by BOTH export paths: the `AVAssetExportSession`
    /// composition handler (`makeVideoComposition`) and the `AVAssetWriter`
    /// reader loop (`renderViaAVAssetWriter`). Extracted so the writer path reuses
    /// the exact same compositing (LRU rasterization, DEX-001 flip, placement)
    /// as the proven session path — only the encode differs.
    private nonisolated static func makeOverlayTimeline(
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings
    ) -> OverlayTimeline {
        let renderSize = CGSize(width: plan.renderWidth, height: plan.renderHeight)
        let overlayFrame = subtitleOverlayFrame(
            renderWidth: plan.renderWidth,
            renderHeight: plan.renderHeight,
            settings: settings
        )
        let overlayImageHeight = Int(overlayFrame.height.rounded())
        let overlayRenderer = SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer(
            width: plan.renderWidth,
            height: overlayImageHeight,
            settings: settings,
            referenceHeight: CGFloat(plan.renderHeight)
        )
        let overlayExtent = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(plan.renderWidth),
            height: CGFloat(overlayImageHeight)
        )
        let scaleX = overlayExtent.width > 0 ? overlayFrame.width / overlayExtent.width : 1
        let scaleY = overlayExtent.height > 0 ? overlayFrame.height / overlayExtent.height : 1
        // DEX-001 vertical flip: CoreImage y grows upward, the overlay bitmap is
        // drawn top-left; flip it inside its own extent so it composites upright.
        let verticalFlip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: overlayExtent.maxY + overlayExtent.minY)
        let placement = verticalFlip
            .concatenating(CGAffineTransform(scaleX: scaleX, y: scaleY))
            .concatenating(CGAffineTransform(
                translationX: overlayFrame.minX,
                y: renderSize.height - overlayFrame.maxY
            ))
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
            placement: placement,
            renderSize: renderSize,
            canvasSettings: plan.canvasSettings,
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

    private nonisolated static func makeVideoComposition(
        asset: AVAsset,
        videoTrack: AVAssetTrack,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings
    ) async -> AVMutableVideoComposition? {
        let renderSize = CGSize(width: plan.renderWidth, height: plan.renderHeight)
        let nominalFrameRate = (try? await videoTrack.load(.nominalFrameRate)) ?? 0

        // Shared on-demand LRU compositing (see makeOverlayTimeline): the overlay
        // is rasterized on first active use and kept behind a small signature-keyed
        // cache; the handler composites just the single active cue.
        let timeline = makeOverlayTimeline(plan: plan, cues: cues, settings: settings)

        guard let composition = try? await AVMutableVideoComposition.videoComposition(
            with: asset,
            applyingCIFiltersWithHandler: { request in
                autoreleasepool {
                    let composited = compositeSourceFrame(
                        request.sourceImage,
                        overlayTimeline: timeline,
                        presentationTime: request.compositionTime
                    )
                    request.finish(with: composited, context: nil)
                }
            }
        ) else {
            return nil
        }

        composition.renderSize = renderSize
        composition.frameDuration = frameDuration(
            requestedFPS: plan.fps,
            trackFPS: Double(nominalFrameRate)
        )
        return composition
    }

    nonisolated static func subtitleOverlayFrame(
        renderWidth: Int,
        renderHeight: Int,
        settings: SubtitleStyleSettings
    ) -> CGRect {
        let safeRenderHeight = max(1, CGFloat(renderHeight))
        let desiredOverlayHeight = CGFloat(
            SubtitleVideoExportRenderer.overlayRenderHeight(
                settings: settings,
                width: renderWidth,
                height: renderHeight
            )
        )
        let bottomInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: CGFloat(renderWidth),
            containerHeight: CGFloat(renderHeight)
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

    nonisolated static func streamedProgressValue(rawProgress: Double) -> Double {
        let clampedProgress = max(0, min(1, rawProgress.isFinite ? rawProgress : 0))
        return min(0.98, max(0.01, clampedProgress))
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

    private nonisolated static func exportSession(
        asset: AVAsset,
        presetCandidates: [String],
        outputFileType: AVFileType
    ) -> AVAssetExportSession? {
        for preset in presetCandidates {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                continue
            }
            if session.supportedFileTypes.contains(outputFileType) {
                return session
            }
        }
        return nil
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

    private nonisolated static func frameDuration(
        requestedFPS: Double,
        trackFPS: Double
    ) -> CMTime {
        let fps = [requestedFPS, trackFPS, 30]
            .first { $0.isFinite && $0 > 0 } ?? 30
        return CMTime(value: 1, timescale: CMTimeScale(max(fps.rounded(), 1)))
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

    private nonisolated static func copiedMetadata(from asset: AVAsset) async -> [AVMetadataItem] {
        (try? await asset.load(.commonMetadata)) ?? []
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
