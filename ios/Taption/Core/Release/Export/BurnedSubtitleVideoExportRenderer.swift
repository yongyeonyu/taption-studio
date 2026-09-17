import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import QuartzCore
import TaptionVideoOutputKit

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
import TaptionAOMCodecs
import TaptionWebMCodecs
#endif

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
private extension MediaCodecAV1OutputProfile {
    nonisolated var renderPixelFormat: OSType {
        bitDepth > 8 ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA
    }

    nonisolated var renderColorSpace: CGColorSpace? {
        switch self {
        case .main8Bit420SDR, .main10Bit420SDR:
            CGColorSpace(name: CGColorSpace.itur_709)
        case .main10Bit420HLG:
            CGColorSpace(name: CGColorSpace.itur_2100_HLG)
        case .main10Bit420PQ:
            CGColorSpace(name: CGColorSpace.itur_2100_PQ)
        case .professional12Bit420:
            CGColorSpace(name: CGColorSpace.itur_2020)
        }
    }
}
#endif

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

typealias BurnedSubtitleVideoEncoderPerformanceMode = HardwareVideoEncoderPerformanceMode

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
    /// When the bar first read each percent, in milliseconds from the start of
    /// the video loop. Carried next to the stage timings so the UI can log it
    /// without reaching back into the renderer.
    var progressMilestonesMilliseconds: [String: Double] = [:]
    /// Encoded A/V alignment evidence: first/last source PTS appended per
    /// writer input. A video/audio end-time gap is the encoded drift signal.
    var videoFirstPTSSeconds: Double? = nil
    var videoLastPTSSeconds: Double? = nil
    var audioFirstPTSSeconds: Double? = nil
    var audioLastPTSSeconds: Double? = nil
    /// Content ends (last PTS + that sample's duration) — the only A/V end
    /// comparison that is not skewed by the length of the final buffer.
    var videoLastContentEndSeconds: Double? = nil
    var audioLastContentEndSeconds: Double? = nil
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

/// Wall-clock offsets at which the export progress bar first crossed each
/// milestone, measured from entering the video loop.
///
/// The popup renders the fraction as `Int((progress * 100).rounded())`, so a bar
/// that looks frozen can only be diagnosed by knowing *when* each percent was
/// reached. A per-report event stream would add thousands of lines to every
/// export, so the curve is sampled at 1% steps up to 10% — the window where a
/// startup stall would show — and at 10% steps afterwards.
nonisolated struct BurnedSubtitleVideoExportProgressMilestones: Equatable {
    /// Percentages that get a timestamp, ascending.
    static let percentages: [Int] =
        Array(1...10) + Array(stride(from: 20, through: 90, by: 10))

    private var offsets: [String: Double] = [:]
    private var nextIndex = 0

    /// Declared explicitly: the stored properties are private, so the implicit
    /// memberwise initializer would be private too and the recorder could not be
    /// constructed outside this file.
    init() {}

    /// Records every milestone the frame has just passed. Milestones are crossed
    /// in order and never revisited, so one monotonic cursor is enough even when
    /// a single frame jumps several steps.
    mutating func record(progress: Double, elapsedSeconds: TimeInterval) {
        guard progress.isFinite, elapsedSeconds.isFinite, elapsedSeconds >= 0 else { return }
        while nextIndex < Self.percentages.count,
              progress >= Double(Self.percentages[nextIndex]) / 100 {
            offsets[Self.key(forPercent: Self.percentages[nextIndex])] = elapsedSeconds * 1000
            nextIndex += 1
        }
    }

    /// Milestone key to milliseconds elapsed since the video loop started.
    var millisecondsByMilestone: [String: Double] { offsets }

    /// `p01`…`p09`, then `p10`, `p20`… so the keys sort chronologically.
    static func key(forPercent percent: Int) -> String {
        percent < 10 ? "p0\(percent)" : "p\(percent)"
    }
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
    /// When the bar first read each percent, in milliseconds from the start of
    /// the video loop. Answers "how long did the bar sit on N%?" for a device
    /// log without emitting one event per progress report.
    let progressMilestonesMilliseconds: [String: Double]
    /// First/last source presentation timestamps actually appended to each
    /// writer input. Both tracks share the composition timeline, so a growing
    /// gap between the video and audio spans is the direct evidence of an
    /// encoded-file A/V drift that the preview (AVPlayer) never shows.
    let videoFirstPTSSeconds: Double?
    let videoLastPTSSeconds: Double?
    let audioFirstPTSSeconds: Double?
    let audioLastPTSSeconds: Double?
    /// Last appended presentation timestamp **plus that sample's duration** —
    /// i.e. where each stream's content actually stops. `audioLastPTSSeconds`
    /// alone is the start of the final buffer and is not comparable across
    /// streams whose buffers differ in length.
    let videoLastContentEndSeconds: Double?
    let audioLastContentEndSeconds: Double?

    init(
        encodingBackend: String,
        hardwareEncoderUsed: Bool,
        effectiveEncoderID: String?,
        prioritizeEncodingSpeedOverQualityApplied: Bool,
        compositorBackend: String,
        stageTimingsMilliseconds: [String: Double],
        progressMilestonesMilliseconds: [String: Double] = [:],
        videoFirstPTSSeconds: Double? = nil,
        videoLastPTSSeconds: Double? = nil,
        audioFirstPTSSeconds: Double? = nil,
        audioLastPTSSeconds: Double? = nil,
        videoLastContentEndSeconds: Double? = nil,
        audioLastContentEndSeconds: Double? = nil
    ) {
        self.encodingBackend = encodingBackend
        self.hardwareEncoderUsed = hardwareEncoderUsed
        self.effectiveEncoderID = effectiveEncoderID
        self.prioritizeEncodingSpeedOverQualityApplied =
            prioritizeEncodingSpeedOverQualityApplied
        self.compositorBackend = compositorBackend
        self.stageTimingsMilliseconds = stageTimingsMilliseconds
        self.progressMilestonesMilliseconds = progressMilestonesMilliseconds
        self.videoFirstPTSSeconds = videoFirstPTSSeconds
        self.videoLastPTSSeconds = videoLastPTSSeconds
        self.audioFirstPTSSeconds = audioFirstPTSSeconds
        self.audioLastPTSSeconds = audioLastPTSSeconds
        self.videoLastContentEndSeconds = videoLastContentEndSeconds
        self.audioLastContentEndSeconds = audioLastContentEndSeconds
    }
}

/// Lock-protected first/last PTS recorder shared by the video loop and the
/// audio pump. Both run on different queues, so the values must not be read
/// until the writer inputs are finished.
private nonisolated final class BurnedSubtitlePTSRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var videoFirst: Double?
    private var videoLast: Double?
    private var audioFirst: Double?
    private var audioLast: Double?
    /// Content end of the last appended sample = its presentation timestamp plus
    /// its duration. The bare last PTS is the *start* of the final buffer, so
    /// `audioLast - videoLast` is short by up to one whole audio buffer —
    /// measured at 160 ms on a 48 kHz AAC re-encode, and it varies with the
    /// buffer the reader happens to return. Only the content end is comparable
    /// between the two streams.
    private var videoLastEnd: Double?
    private var audioLastEnd: Double?

    func recordVideo(_ seconds: Double, duration: Double = 0) {
        guard seconds.isFinite else { return }
        lock.lock()
        if videoFirst == nil { videoFirst = seconds }
        videoLast = seconds
        videoLastEnd = seconds + (duration.isFinite && duration > 0 ? duration : 0)
        lock.unlock()
    }

    func recordAudio(_ seconds: Double, duration: Double = 0) {
        guard seconds.isFinite else { return }
        lock.lock()
        if audioFirst == nil { audioFirst = seconds }
        audioLast = seconds
        audioLastEnd = seconds + (duration.isFinite && duration > 0 ? duration : 0)
        lock.unlock()
    }

    func snapshot() -> (
        videoFirst: Double?,
        videoLast: Double?,
        audioFirst: Double?,
        audioLast: Double?
    ) {
        lock.lock()
        defer { lock.unlock() }
        return (videoFirst, videoLast, audioFirst, audioLast)
    }

    func contentEnds() -> (video: Double?, audio: Double?) {
        lock.lock()
        defer { lock.unlock() }
        return (videoLastEnd, audioLastEnd)
    }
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
typealias TaptionEncoderHardwarePipelinePolicy = HardwareVideoPipelinePolicy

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

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
    private nonisolated final class AV1WebMVideoFramePump: @unchecked Sendable {
        private let reader: AVAssetReader
        private let output: AVAssetReaderOutput
        private let timeline: OverlayTimeline
        private let width: Int
        private let height: Int
        private let fps: Double
        private let duration: TimeInterval
        private let profile: MediaCodecAV1OutputProfile
        private let context: CIContext
        private let reportProgress: @Sendable (Double) async -> Void

        init(
            reader: AVAssetReader,
            output: AVAssetReaderOutput,
            timeline: OverlayTimeline,
            width: Int,
            height: Int,
            fps: Double,
            duration: TimeInterval,
            profile: MediaCodecAV1OutputProfile,
            reportProgress: @escaping @Sendable (Double) async -> Void
        ) {
            self.reader = reader
            self.output = output
            self.timeline = timeline
            self.width = width
            self.height = height
            self.fps = fps
            self.duration = duration
            self.profile = profile
            self.context = CIContext(options: [CIContextOption.useSoftwareRenderer: false])
            self.reportProgress = reportProgress
        }

        func stream() -> AV1WebMVideoFrameStream {
            let stream = AV1WebMVideoFrameStream(capacity: 2)
            let pump = self
            Task {
                do {
                    try await pump.run(stream: stream)
                    await stream.finish()
                } catch {
                    await stream.finish(throwing: error)
                }
            }
            return stream
        }

        private func run(
            stream: AV1WebMVideoFrameStream
        ) async throws {
            var frameIndex = 0
            let maximumFrames = max(1, Int((duration * max(fps, 1)).rounded(.up)) * 4 + 240)
            while let sampleBuffer = output.copyNextSampleBuffer() {
                try Task.checkCancellation()
                frameIndex += 1
                guard frameIndex <= maximumFrames,
                      let sourcePixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                    throw AV1WebMExportError.encoderFailure(
                        "The AV1 source produced an invalid or excessive video frame sequence."
                    )
                }
                let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                let seconds = presentationTime.seconds
                guard presentationTime.isValid, presentationTime.isNumeric,
                      seconds.isFinite, seconds >= 0 else {
                    throw AV1WebMExportError.encoderFailure(
                        "The AV1 source produced an invalid video timestamp."
                    )
                }
                let frameDuration = CMSampleBufferGetDuration(sampleBuffer)
                let durationNanoseconds: Int64
                if frameDuration.isValid, frameDuration.isNumeric,
                   frameDuration.seconds.isFinite, frameDuration.seconds > 0 {
                    durationNanoseconds = max(1, Int64((frameDuration.seconds * 1_000_000_000).rounded()))
                } else {
                    durationNanoseconds = max(1, Int64((1_000_000_000.0 / max(fps, 1)).rounded()))
                }
                let timestampNanoseconds = max(0, Int64((seconds * 1_000_000_000).rounded()))

                let source = BurnedSubtitleVideoExportRenderer.transformedSourceFrame(
                    CIImage(cvPixelBuffer: sourcePixelBuffer),
                    renderSize: timeline.renderSize,
                    settings: timeline.canvasSettings
                )
                let composited = (timeline.overlay(at: presentationTime)?.composited(over: source) ?? source)
                    .cropped(to: timeline.renderRect)
                guard let destination = makePixelBuffer() else {
                    throw AV1WebMExportError.encoderFailure(
                        "The AV1 output pixel buffer could not be allocated."
                    )
                }
                context.render(
                    composited,
                    to: destination,
                    bounds: timeline.renderRect,
                    colorSpace: profile.renderColorSpace
                )
                let frame = try Self.i420Frame(
                    from: destination,
                    width: width,
                    height: height,
                    pixelFormat: profile.renderPixelFormat,
                    bitDepth: profile.bitDepth,
                    timestampNanoseconds: timestampNanoseconds,
                    durationNanoseconds: durationNanoseconds,
                    forceKeyFrame: frameIndex == 1
                )
                try await stream.send(frame)
                // Same no-floor rule as the HEVC loop: the old `0.02` floor held
                // the label on "2%" for the first few percent of every export.
                await reportProgress(
                    min(seconds / max(duration, 0.001), 0.98)
                )
                await Task.yield()
            }
            guard reader.status != .failed else {
                throw AV1WebMExportError.encoderFailure(
                    reader.error?.localizedDescription ?? "The AV1 source reader failed."
                )
            }
            guard frameIndex > 0 else {
                throw AV1WebMExportError.encoderFailure("The AV1 source contains no video frames.")
            }
        }

        private func makePixelBuffer() -> CVPixelBuffer? {
            let pixelFormat = profile.renderPixelFormat
            var pixelBuffer: CVPixelBuffer?
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferBytesPerRowAlignmentKey as String: profile.bitDepth > 8
                    ? width * 8
                    : width * 4,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]
            ]
            guard CVPixelBufferCreate(
                kCFAllocatorDefault,
                width,
                height,
                pixelFormat,
                attributes as CFDictionary,
                &pixelBuffer
            ) == kCVReturnSuccess else {
                return nil
            }
            return pixelBuffer
        }

        private static func i420Frame(
            from pixelBuffer: CVPixelBuffer,
            width: Int,
            height: Int,
            pixelFormat: OSType,
            bitDepth: Int,
            timestampNanoseconds: Int64,
            durationNanoseconds: Int64,
            forceKeyFrame: Bool
        ) throws -> AV1WebMVideoFrame {
            guard CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly) == kCVReturnSuccess,
                  let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
                throw AV1WebMExportError.encoderFailure(
                    "The rendered AV1 pixel buffer could not be read."
                )
            }
            defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
            let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
            let bytesPerSample = bitDepth > 8 ? MemoryLayout<UInt16>.size : MemoryLayout<UInt8>.size
            var yPlane = Data(repeating: 0, count: width * height * bytesPerSample)
            var uPlane = Data(repeating: 0, count: width * height / 4 * bytesPerSample)
            var vPlane = Data(repeating: 0, count: width * height / 4 * bytesPerSample)
            let source = baseAddress.assumingMemoryBound(to: UInt8.self)
            let maximumSample = (1 << bitDepth) - 1
            func component(at row: Int, column: Int, channel: Int) -> Int {
                if pixelFormat == kCVPixelFormatType_64RGBAHalf {
                    let halfSource = baseAddress.assumingMemoryBound(to: UInt16.self)
                    let halfIndex = row * (bytesPerRow / MemoryLayout<UInt16>.size) + column * 4 + channel
                    let value = max(0, min(1, Float(Float16(bitPattern: halfSource[halfIndex]))))
                    return Int((value * Float(maximumSample)).rounded())
                }
                let pixelIndex = row * bytesPerRow + column * 4
                let sourceChannel = channel == 0 ? 2 : channel == 1 ? 1 : 0
                let value = Int(source[pixelIndex + sourceChannel])
                return Int((Double(value) * Double(maximumSample) / 255).rounded())
            }
            func store(_ value: UInt16, in bytes: UnsafeMutableRawBufferPointer, index: Int) {
                if bytesPerSample == MemoryLayout<UInt16>.size {
                    bytes.storeBytes(of: value, toByteOffset: index * bytesPerSample, as: UInt16.self)
                } else {
                    bytes[index] = UInt8(clamping: value)
                }
            }
            yPlane.withUnsafeMutableBytes { yBytes in
                uPlane.withUnsafeMutableBytes { uBytes in
                    vPlane.withUnsafeMutableBytes { vBytes in
                        for row in 0..<height {
                            for column in 0..<width {
                                store(Self.luma(
                                    red: component(at: row, column: column, channel: 0),
                                    green: component(at: row, column: column, channel: 1),
                                    blue: component(at: row, column: column, channel: 2),
                                    maximumSample: maximumSample
                                ), in: yBytes, index: row * width + column)
                            }
                        }
                        for row in stride(from: 0, to: height, by: 2) {
                            for column in stride(from: 0, to: width, by: 2) {
                                var red = 0
                                var green = 0
                                var blue = 0
                                for subRow in 0..<2 {
                                    for subColumn in 0..<2 {
                                        blue += component(
                                            at: row + subRow,
                                            column: column + subColumn,
                                            channel: 2
                                        )
                                        green += component(
                                            at: row + subRow,
                                            column: column + subColumn,
                                            channel: 1
                                        )
                                        red += component(
                                            at: row + subRow,
                                            column: column + subColumn,
                                            channel: 0
                                        )
                                    }
                                }
                                let index = (row / 2) * (width / 2) + column / 2
                                store(Self.chromaU(
                                    red: red / 4,
                                    green: green / 4,
                                    blue: blue / 4,
                                    maximumSample: maximumSample
                                ), in: uBytes, index: index)
                                store(Self.chromaV(
                                    red: red / 4,
                                    green: green / 4,
                                    blue: blue / 4,
                                    maximumSample: maximumSample
                                ), in: vBytes, index: index)
                            }
                        }
                    }
                }
            }
            return AV1WebMVideoFrame(
                yPlane: yPlane,
                uPlane: uPlane,
                vPlane: vPlane,
                yStrideBytes: Int32(width * bytesPerSample),
                uStrideBytes: Int32(width / 2 * bytesPerSample),
                vStrideBytes: Int32(width / 2 * bytesPerSample),
                timestampNanoseconds: timestampNanoseconds,
                durationNanoseconds: durationNanoseconds,
                forceKeyFrame: forceKeyFrame,
                bitDepth: bitDepth
            )
        }

        private static func luma(
            red: Int,
            green: Int,
            blue: Int,
            maximumSample: Int
        ) -> UInt16 {
            UInt16(clamping: (54 * red + 183 * green + 19 * blue + 128) >> 8)
        }

        private static func chromaU(
            red: Int,
            green: Int,
            blue: Int,
            maximumSample: Int
        ) -> UInt16 {
            UInt16(clamping: (-29 * red - 99 * green + 128 * blue + 128 * maximumSample + 128) >> 8)
        }

    private static func chromaV(
        red: Int,
        green: Int,
        blue: Int,
        maximumSample: Int
    ) -> UInt16 {
            UInt16(clamping: (128 * red - 116 * green - 12 * blue + 128 * maximumSample + 128) >> 8)
        }
    }
#endif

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
        renderedPlan.progressMilestonesMilliseconds = diagnostics.progressMilestonesMilliseconds
        renderedPlan.videoFirstPTSSeconds = diagnostics.videoFirstPTSSeconds
        renderedPlan.videoLastPTSSeconds = diagnostics.videoLastPTSSeconds
        renderedPlan.audioFirstPTSSeconds = diagnostics.audioFirstPTSSeconds
        renderedPlan.audioLastPTSSeconds = diagnostics.audioLastPTSSeconds
        renderedPlan.videoLastContentEndSeconds = diagnostics.videoLastContentEndSeconds
        renderedPlan.audioLastContentEndSeconds = diagnostics.audioLastContentEndSeconds
        return (outputURL, renderedPlan)
    }

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
    /// AV1 output shares the exact source transform and subtitle timeline with
    /// the VideoToolbox writer, then converts each composited BGRA frame to
    /// I420 for the approved libaom/WebM path. Audio is decoded to interleaved
    /// 16-bit PCM and encoded through the bundled libopus bridge.
    nonisolated static func prepareAndRenderAV1(
        source: BurnedSubtitleVideoExportSource?,
        subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        fallbackBaseName: String,
        fps: Double,
        profile: MediaCodecAV1OutputProfile = .main8Bit420SDR,
        canvasSettings: VideoCanvasDisplaySettings = .default,
        presentationReferenceWidth: CGFloat? = nil,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan, AV1WebMExportResult) {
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
            outputFormat: .webmAV1,
            fps: fps,
            sourceProfiles: sourceProfiles,
            deviceProfile: deviceProfile,
            canvasSettings: canvasSettings,
            requiresAudioMix: source.runtimeAudioMix != nil,
            outputCodecOverride: .h264,
            presentationReferenceWidth: presentationReferenceWidth
        )
        let cues = makeCues(
            from: subtitles,
            settings: settings,
            fps: plan.fps,
            duration: plan.duration
        )
        guard !cues.isEmpty else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }
        return try await renderAV1(
            asset: asset,
            sourceVideoComposition: source.runtimeVideoComposition,
            sourceAudioMix: source.runtimeAudioMix,
            plan: plan,
            cues: cues,
            settings: settings.normalized,
            profile: profile,
            reportProgress: reportProgress
        )
    }
#endif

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
        renderedPlan.progressMilestonesMilliseconds = diagnostics.progressMilestonesMilliseconds
        renderedPlan.videoFirstPTSSeconds = diagnostics.videoFirstPTSSeconds
        renderedPlan.videoLastPTSSeconds = diagnostics.videoLastPTSSeconds
        renderedPlan.audioFirstPTSSeconds = diagnostics.audioFirstPTSSeconds
        renderedPlan.audioLastPTSSeconds = diagnostics.audioLastPTSSeconds
        renderedPlan.videoLastContentEndSeconds = diagnostics.videoLastContentEndSeconds
        renderedPlan.audioLastContentEndSeconds = diagnostics.audioLastContentEndSeconds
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

    /// Wall-clock ceiling for a single unbroken idle run, matching the package
    /// stall budget so the guarantee does not depend on how long one wait is.
    nonisolated static var writerStallCeilingSeconds: TimeInterval {
        TimeInterval(TaptionEncoderHardwarePipelinePolicy.maximumWriterStallNanoseconds)
            / 1_000_000_000
    }

    /// Adaptive wait for a writer/encoder that cannot take a frame yet.
    ///
    /// A long export spends about half its time here (measured 495.7s of
    /// 1003.4s), so a flat 0.1ms poll means roughly five million suspend/resume
    /// cycles. Lengthening the poll outright would instead add latency on every
    /// frame, which is worse when the encoder frees quickly. Backing off only
    /// after a wait has already proven long keeps short waits short and drops
    /// the cycle count once the encoder is clearly saturated.
    nonisolated static func backpressureWaitNanoseconds(idleSpins: Int) -> UInt64 {
        let base = TaptionEncoderHardwarePipelinePolicy.writerBackpressureNanoseconds
        switch idleSpins {
        case ..<8:
            return base
        case ..<64:
            return base * 10
        default:
            return base * 40
        }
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

    /// Detects whether any audio track segment in a composition has a non-unit
    /// time scale (i.e. `scaleTimeRange` was applied). When this is true, the
    /// compressed-audio passthrough branch must NOT be used: passthrough copies
    /// compressed packets verbatim and only rewrites PTS, so the audio *content*
    /// plays at the original speed while video follows the scaled timeline —
    /// producing progressive A/V drift that grows linearly toward the end.
    ///
    /// See: `export-av-drift-root-cause.md` (TestFlight 215 investigation).
    private nonisolated static func compositionAudioHasNonUnitScale(
        _ audioTracks: [AVAssetTrack]
    ) async -> Bool {
        for track in audioTracks {
            guard let compositionTrack = track as? AVCompositionTrack else { continue }
            for segment in compositionTrack.segments {
                let sourceDuration = segment.timeMapping.source.duration
                let targetDuration = segment.timeMapping.target.duration
                guard sourceDuration > .zero, targetDuration > .zero else { continue }
                if sourceDuration != targetDuration {
                    return true
                }
            }
        }
        return false
    }

    /// AAC output settings that follow the *source* audio grid instead of
    /// imposing a fixed one.
    ///
    /// The previous literal (`48_000 Hz / 2 ch / 192 kbps`) forced every
    /// re-encoded export onto a 48 kHz stereo grid regardless of the source.
    /// A 44.1 kHz source was silently resampled and a mono source was upmixed
    /// to two channels, which is exactly the "audio does not match the frame
    /// and quantisation grid" mismatch the owner reported: the export then
    /// compares against an audio grid the source never had, and the mismatch
    /// shows up at every segment boundary. Preserving the source rate and
    /// channel count keeps the re-encode a pure codec swap.
    private nonisolated static func aacOutputSettings(
        for audioTracks: [AVAssetTrack]
    ) async -> [String: Any] {
        var sampleRate = 48_000.0
        var channelCount = 2
        if let track = audioTracks.first,
           let description = (try? await track.load(.formatDescriptions))?.first,
           let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description) {
            let rate = basic.pointee.mSampleRate
            if rate > 0 { sampleRate = rate }
            let channels = Int(basic.pointee.mChannelsPerFrame)
            if channels > 0 { channelCount = min(channels, 2) }
        }
        let bitRate = channelCount >= 2 ? 192_000 : 128_000
        return [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVEncoderBitRateKey: bitRate
        ]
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

        // Check for non-unit audio scale at plan time so the preservation
        // policy label is accurate and the plan reflects the forced reencode.
        let audioTracksForScaleCheck = tracks?.filter { $0.mediaType == .audio } ?? []
        let audioHasNonUnitScale = await compositionAudioHasNonUnitScale(audioTracksForScaleCheck)
        let effectiveRequiresAudioMix = requiresAudioMix || audioHasNonUnitScale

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
            outputFilename: "\(baseName)_\(outputFilenameSuffix).\(outputFormat == .webmAV1 ? "webm" : outputFormat.rawValue)",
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
                requiresAudioMix: effectiveRequiresAudioMix
            ),
            deviceTier: deviceProfile.tierLabel,
            encoderPerformanceMode: TaptionEncoderHardwarePipelinePolicy.finalOutputPerformanceMode,
            presetCandidates: sessionPolicy.presetCandidates,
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

        // Detect non-unit audio scale (clock-skew normalization or any other
        // scaleTimeRange applied to composition audio). When present, force
        // the reencode branch — passthrough only rewrites PTS, not content,
        // causing progressive A/V drift. (TestFlight 215 root cause fix.)
        let audioHasNonUnitScale = await compositionAudioHasNonUnitScale(audioTracks)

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

        let directEncoder: HardwareVideoEncoder
        do {
            if runtimeOptions.simulatesHardwareEncoderUnavailable {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "beta_device_test_forced_hardware_encoder_unavailable"
                )
            }
            let candidate = try HardwareVideoEncoder(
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

        let compositor = HardwareVideoCompositor()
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
        if (sourceAudioMix != nil || runtimeOptions.reencodesAudioAsAAC || audioHasNonUnitScale), !audioTracks.isEmpty {
            let candidateAudioInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: await aacOutputSettings(for: audioTracks)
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

        // Stage timings start before the writer/reader handshake: on a long
        // multi-segment composition `startWriting`/`startReading` are the
        // unmeasured setup costs that a wall-clock-only `elapsed_ms` hides.
        let stageAccumulator = BurnedSubtitleVideoStageAccumulator()
        let writerStartStartedAt = ProcessInfo.processInfo.systemUptime
        guard writer.startWriting() else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                writer.error?.localizedDescription ?? unavailableReason
            )
        }
        stageAccumulator.add("writer_start", startedAt: writerStartStartedAt)
        let readerStartStartedAt = ProcessInfo.processInfo.systemUptime
        guard reader.startReading() else {
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                reader.error?.localizedDescription ?? unavailableReason
            )
        }
        stageAccumulator.add("reader_start", startedAt: readerStartStartedAt)
        writer.startSession(atSourceTime: .zero)

        let overlaySetupStartedAt = ProcessInfo.processInfo.systemUptime
        let timeline = makeOverlayTimeline(plan: plan, cues: cues, settings: settings)
        stageAccumulator.add("overlay_setup", startedAt: overlaySetupStartedAt)
        let compositorBackend = compositor.backend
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
        let ptsRecorder = BurnedSubtitlePTSRecorder()
        // Progress is published for the UI only. Reporting it once per frame
        // suspends the loop on an actor hop tens of thousands of times per
        // export, so it is gated by both a wall-clock interval and a visible
        // progress delta; the terminal 0 and 1 reports are unconditional.
        var lastReportedProgress = 0.0
        var lastReportUptime = ProcessInfo.processInfo.systemUptime
        // Highest progress derived from a real submitted frame. The render loop
        // spends about half of a long export in the writer/encoder backpressure
        // branch (measured 495.7s of 1003.4s on a 1250s 4K10 HEVC export), and
        // that branch processes no frame, so it has no progress of its own to
        // publish. Carrying the last real value lets the backpressure branch
        // keep the UI heartbeat alive instead of leaving the bar frozen.
        var latestFrameProgress = 0.0
        // When each percent was first reached, so a device log can separate a
        // genuinely slow start from a bar that simply could not move.
        var progressMilestones = BurnedSubtitleVideoExportProgressMilestones()
        // Thermal throttle state. The policy delay is a *sleep budget per
        // evaluation window*, not a per-frame penalty: see the block below.
        var pendingThermalDelay: TimeInterval = 0
        var nextThermalEvaluationAt = ProcessInfo.processInfo.systemUptime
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
                stageAccumulator: stageAccumulator,
                ptsRecorder: ptsRecorder
            )
            var videoSourceFinished = false
            var videoFinished = false
            var idleSpins = 0
            let maximumIdleSpins = TaptionEncoderHardwarePipelinePolicy.maximumWriterIdleSpins()
            // Time from entering the loop to the first compressed sample coming back
            // out of the hardware encoder. This is the only way to tell an encoder
            // warm-up stall (first output is late, then the stream flows) from a
            // queue-saturation stall (steady micro-waits for the whole export);
            // both of them land in "encoder_backpressure" otherwise.
            let videoLoopStartedAt = ProcessInfo.processInfo.systemUptime
            var didRecordFirstEncodedSample = false
            // Start of the current unbroken idle run, used to keep the sixty
            // second stall ceiling measured in wall clock rather than in spins.
            var idleWindowStartedAt: TimeInterval? = nil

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
                    if !didRecordFirstEncodedSample {
                        didRecordFirstEncodedSample = true
                        stageAccumulator.add(
                            "first_encoded_sample",
                            startedAt: videoLoopStartedAt
                        )
                    }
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
                        let samplePresentationDuration = CMSampleBufferGetDuration(sampleBuffer)
                        ptsRecorder.recordVideo(
                            FrameTimeQuantizer.seconds(from: presentationTime),
                            duration: samplePresentationDuration.isValid
                                ? FrameTimeQuantizer.seconds(from: samplePresentationDuration)
                                : 0
                        )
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
                        compositor.render(
                            composited,
                            to: destinationPixelBuffer,
                            bounds: timeline.renderRect,
                            colorSpace: plan.outputColorSpace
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

                        // Thermal throttle (the hook this rewrite unlocks for the
                        // burned path), same policy the overlay path uses — but
                        // applied as a wall-clock duty cycle instead of a per-frame
                        // penalty.
                        //
                        // `ExportThermalThrottlePolicy` returns an *inter-frame*
                        // delay, which is the right shape for a loop whose frame
                        // costs about that much work. This loop's frame cost is
                        // fixed by the source frame rate instead, so paying the
                        // delay on every frame compounds it: a 1250 s / 74,944-frame
                        // 4K60 export measured 3,747 s of pure throttle sleep
                        // (57% of a 6,585 s export) while the device sat at
                        // `.serious` from the first sample to the last and only
                        // returned to `.nominal` after `finishWriting`. The sleep
                        // bought no recovery and only stretched the hot period.
                        //
                        // The delay is now spent at most once per `delay * 2` of
                        // wall time — sleep for the delay, work for the delay,
                        // re-evaluate — which holds a 50% duty cycle (still half
                        // the sustained power) without turning a 60 fps source
                        // into 15 fps of progress.
                        let thermalStartedAt = ProcessInfo.processInfo.systemUptime
                        if thermalStartedAt >= nextThermalEvaluationAt {
                            let decision = ExportThermalThrottlePolicy.decision(
                                thermalState: AdaptiveResourceGovernor.shared.currentThermalState,
                                lowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled
                            )
                            switch decision {
                            case .proceed:
                                pendingThermalDelay = 0
                                nextThermalEvaluationAt =
                                    thermalStartedAt
                                    + SubtitleVideoExportRenderer.thermalReevaluationInterval(
                                        for: decision
                                    )
                            case .slow(let interFrameDelaySec):
                                pendingThermalDelay = interFrameDelaySec
                                nextThermalEvaluationAt =
                                    thermalStartedAt
                                    + SubtitleVideoExportRenderer.thermalReevaluationInterval(
                                        for: decision
                                    )
                            case .pause:
                                pendingThermalDelay = 0
                                while !ExportThermalThrottlePolicy.canResumeFromPause(
                                    thermalState: AdaptiveResourceGovernor.shared.currentThermalState
                                ) {
                                    if Task.isCancelled { try cancelAndThrowCancelled() }
                                    try await Task.sleep(nanoseconds: 200_000_000)
                                }
                                nextThermalEvaluationAt =
                                    ProcessInfo.processInfo.systemUptime
                                    + SubtitleVideoExportRenderer.thermalReevaluationInterval(
                                        for: decision
                                    )
                            }
                        }
                        if pendingThermalDelay > 0 {
                            try await Task.sleep(
                                nanoseconds: UInt64(pendingThermalDelay * 1_000_000_000)
                            )
                            pendingThermalDelay = 0
                        }
                        stageAccumulator.add("thermal_throttle", startedAt: thermalStartedAt)

                        // No floor. The old `max(..., 0.02)` pinned the bar at 2%
                        // until the source passed 2.5% of its duration, and the
                        // label rounds to whole percents, so a healthy 20-minute
                        // export opened with ~30s of a motionless "2%" that read
                        // as a stalled bar. The ceiling stays: 100% is reported
                        // only after `finishWriting`.
                        let progress = min(
                            FrameTimeQuantizer.seconds(from: presentationTime) / durationSeconds,
                            0.98
                        )
                        latestFrameProgress = max(latestFrameProgress, progress)
                        progressMilestones.record(
                            progress: progress,
                            elapsedSeconds: ProcessInfo.processInfo.systemUptime - videoLoopStartedAt
                        )
                        let progressUptime = ProcessInfo.processInfo.systemUptime
                        // 0.001 instead of 0.005: on a 1250s source the old gate
                        // quantized a long export to one report per 6.25s of
                        // video, which reads as a stalled bar even while frames
                        // are being produced.
                        if progress - lastReportedProgress >= 0.001
                            || progressUptime - lastReportUptime >= 0.25 {
                            let progressStartedAt = progressUptime
                            await reportProgress(progress)
                            stageAccumulator.add("progress_report", startedAt: progressStartedAt)
                            lastReportedProgress = progress
                            lastReportUptime = ProcessInfo.processInfo.systemUptime
                        }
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
                    idleWindowStartedAt = nil
                } else {
                    // Taption Encoder's cooperative 0.1ms wait replaces the old
                    // 2ms polling gap. Keep the same sixty-second hard ceiling so
                    // a failed writer/encoder still cannot hang indefinitely.
                    //
                    // The wait itself is now adaptive. A fixed 0.1ms poll costs
                    // about five million suspend/resume cycles across a long
                    // export (measured 495.7s of backpressure), but simply
                    // lengthening it would add up to that much latency per frame
                    // while the encoder is saturated, which is the common case.
                    // So a short wait stays short, and only a wait that has
                    // already gone long backs off.
                    if idleWindowStartedAt == nil {
                        idleWindowStartedAt = ProcessInfo.processInfo.systemUptime
                    }
                    idleSpins += 1
                    // The spin budget is derived from a fixed 0.1ms wait, so it
                    // no longer bounds wall clock once the wait grows. Bound the
                    // idle window by elapsed time as well and keep the ceiling at
                    // sixty seconds.
                    if idleSpins > maximumIdleSpins
                        || ProcessInfo.processInfo.systemUptime
                            - (idleWindowStartedAt ?? ProcessInfo.processInfo.systemUptime)
                            > Self.writerStallCeilingSeconds {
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
                        nanoseconds: Self.backpressureWaitNanoseconds(
                            idleSpins: idleSpins
                        )
                    )
                    stageAccumulator.add(
                        videoInput.isReadyForMoreMediaData
                            ? "encoder_backpressure"
                            : "writer_backpressure",
                        startedAt: backpressureStartedAt
                    )
                    // The encoder is still draining queued frames here, but no
                    // frame is submitted, so the branch above never runs and the
                    // bar would sit on a stale value for the whole wait. Re-publish
                    // the last real progress on the same 0.25s cadence.
                    let idleReportUptime = ProcessInfo.processInfo.systemUptime
                    if idleReportUptime - lastReportUptime >= 0.25 {
                        let idleProgressStartedAt = idleReportUptime
                        let idleProgress = max(latestFrameProgress, lastReportedProgress)
                        await reportProgress(idleProgress)
                        stageAccumulator.add(
                            "progress_report",
                            startedAt: idleProgressStartedAt
                        )
                        lastReportUptime = ProcessInfo.processInfo.systemUptime
                    }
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

        let writerFinishStartedAt = ProcessInfo.processInfo.systemUptime
        writer.endSession(atSourceTime: CMTime(seconds: durationSeconds, preferredTimescale: 600))
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }
        stageAccumulator.add("writer_finish", startedAt: writerFinishStartedAt)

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
        stageTimings["thermal_throttle", default: 0] += 0
        stageTimings["progress_report", default: 0] += 0
        // Present even when the encoder never produced a sample, so "absent"
        // and "0 ms" stay distinguishable in a device log.
        stageTimings["first_encoded_sample", default: -1] += 0
        let pts = ptsRecorder.snapshot()
        let contentEnds = ptsRecorder.contentEnds()
        return (
            outputURL,
            BurnedSubtitleVideoExportDiagnostics(
                encodingBackend: "VideoToolbox.hardware",
                hardwareEncoderUsed: true,
                effectiveEncoderID: directEncoder.encoderID,
                prioritizeEncodingSpeedOverQualityApplied: directEncoder.prioritizeEncodingSpeedOverQualityApplied,
                compositorBackend: compositorBackend,
                stageTimingsMilliseconds: stageTimings,
                progressMilestonesMilliseconds: progressMilestones.millisecondsByMilestone,
                videoFirstPTSSeconds: pts.videoFirst,
                videoLastPTSSeconds: pts.videoLast,
                audioFirstPTSSeconds: pts.audioFirst,
                audioLastPTSSeconds: pts.audioLast,
                videoLastContentEndSeconds: contentEnds.video,
                audioLastContentEndSeconds: contentEnds.audio
            )
        )
    }

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
    private nonisolated static func renderAV1(
        asset: AVAsset,
        sourceVideoComposition: AVVideoComposition?,
        sourceAudioMix: AVAudioMix?,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        profile: MediaCodecAV1OutputProfile,
        reportProgress: @escaping @Sendable (Double) async -> Void
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan, AV1WebMExportResult) {
        let tracks = try? await asset.load(.tracks)
        let videoTracks = tracks?.filter { $0.mediaType == .video } ?? []
        guard let videoTrack = videoTracks.first else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoTrack
        }
        let audioTracks = tracks?.filter { $0.mediaType == .audio } ?? []
        let reader = try AVAssetReader(asset: asset)
        let videoSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: profile.renderPixelFormat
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
                throw AV1WebMExportError.encoderFailure(
                    exceptionMessage as String? ?? "The AV1 source reader could not be created."
                )
            }
            trackOutput.alwaysCopiesSampleData = false
            videoOutput = trackOutput
        }
        guard reader.canAdd(videoOutput) else {
            throw AV1WebMExportError.encoderFailure("The AV1 video reader output is unavailable.")
        }
        reader.add(videoOutput)

        let audioTrack = audioTracks.first
        let audioChannels = await av1AudioChannelCount(for: audioTrack)
        var audioOutput: AVAssetReaderOutput?
        if !audioTracks.isEmpty {
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: audioChannels,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            let candidate = AVAssetReaderAudioMixOutput(
                audioTracks: audioTracks,
                audioSettings: settings
            )
            let mix: AVAudioMix
            if let sourceAudioMix {
                mix = sourceAudioMix
            } else {
                let mutableMix = AVMutableAudioMix()
                mutableMix.inputParameters = audioTracks.map { track in
                    let parameters = AVMutableAudioMixInputParameters(track: track)
                    parameters.setVolume(1, at: .zero)
                    return parameters
                }
                mix = mutableMix
            }
            candidate.audioMix = mix
            candidate.alwaysCopiesSampleData = false
            guard reader.canAdd(candidate) else {
                throw AV1WebMExportError.encoderFailure("The AV1 audio reader output is unavailable.")
            }
            reader.add(candidate)
            audioOutput = candidate
        }

        guard reader.startReading() else {
            throw AV1WebMExportError.encoderFailure(
                reader.error?.localizedDescription ?? "The AV1 source reader could not start."
            )
        }

        var opusEncoder: AV1WebMOpusEncoder?
        if audioOutput != nil {
            opusEncoder = try AV1WebMOpusEncoder(
                configuration: .audio(channels: Int32(audioChannels))
            )
        }
        var opusPackets: [AV1WebMOpusPacket] = []
        if let audioOutput, let opusEncoder {
            var fallbackAudioTimestamp: Int64 = 0
            while let sampleBuffer = audioOutput.copyNextSampleBuffer() {
                try Task.checkCancellation()
                guard let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                    throw AV1WebMExportError.encoderFailure("The AV1 audio sample has no PCM buffer.")
                }
                let byteCount = CMBlockBufferGetDataLength(dataBuffer)
                let bytesPerFrame = audioChannels * MemoryLayout<Int16>.size
                guard byteCount > 0, byteCount % bytesPerFrame == 0 else {
                    throw AV1WebMExportError.encoderFailure("The AV1 audio sample is not interleaved S16 PCM.")
                }
                var data = Data(repeating: 0, count: byteCount)
                let copyResult = data.withUnsafeMutableBytes { destination in
                    CMBlockBufferCopyDataBytes(
                        dataBuffer,
                        atOffset: 0,
                        dataLength: byteCount,
                        destination: destination.baseAddress!
                    )
                }
                guard copyResult == kCMBlockBufferNoErr else {
                    throw AV1WebMExportError.encoderFailure("The AV1 audio sample could not be copied.")
                }
                let samplePTS = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
                let timestamp = samplePTS.isFinite && samplePTS >= 0
                    ? Int64((samplePTS * 1_000_000_000).rounded())
                    : fallbackAudioTimestamp
                let frameCount = byteCount / bytesPerFrame
                opusPackets.append(contentsOf: try opusEncoder.append(
                    pcmS16LE: data,
                    frameCount: frameCount,
                    timestampNanoseconds: timestamp
                ))
                fallbackAudioTimestamp = timestamp +
                    Int64((Double(frameCount) * 1_000_000_000.0 / 48_000.0).rounded())
            }
            opusPackets.append(contentsOf: try opusEncoder.finish())
        }

        let timeline = makeOverlayTimeline(plan: plan, cues: cues, settings: settings)
        let pump = AV1WebMVideoFramePump(
            reader: reader,
            output: videoOutput,
            timeline: timeline,
            width: plan.renderWidth,
            height: plan.renderHeight,
            fps: plan.fps,
            duration: plan.duration,
            profile: profile,
            reportProgress: reportProgress
        )
        let outputDirectory = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "av1-webm-export"
        )
        let outputURL = outputDirectory.appendingPathComponent(plan.outputFilename)
        let request = AV1WebMExportRequest(
            outputURL: outputURL,
            width: Int32(plan.renderWidth),
            height: Int32(plan.renderHeight),
            defaultVideoDurationNanoseconds: max(
                1,
                Int64((1_000_000_000.0 / max(plan.fps, 1)).rounded())
            ),
            av1Request: MediaCodecAV1OutputRequest(
                preset: .fast,
                profile: profile,
                rateControl: .bitrate(bitsPerSecond: max(64_000, plan.outputAverageBitRate)),
                requestsAlpha: false
            ),
            opusCodecPrivate: opusEncoder?.codecPrivate,
            audioChannels: opusEncoder == nil ? 0 : Int32(audioChannels),
            audioSampleRate: opusEncoder == nil ? 0 : 48_000
        )
        do {
            let result = try await AV1WebMExportCoordinator().export(
                request: request,
                videoFrames: pump.stream(),
                audioPackets: opusPackets
            )
            await reportProgress(1)
            return (result.outputURL, plan, result)
        } catch {
            reader.cancelReading()
            throw error
        }
    }

    private nonisolated static func av1AudioChannelCount(for track: AVAssetTrack?) async -> Int {
        guard let track,
              let descriptions = try? await track.load(.formatDescriptions) else {
            return 2
        }
        for description in descriptions {
            guard let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee else {
                continue
            }
            let channels = Int(streamDescription.mChannelsPerFrame)
            if channels > 0 {
                return min(2, channels)
            }
        }
        return 2
    }
#endif

    private nonisolated static func pumpAudio(
        input: AVAssetWriterInput?,
        output: AVAssetReaderOutput?,
        reader: AVAssetReader,
        writer: AVAssetWriter,
        stageAccumulator: BurnedSubtitleVideoStageAccumulator,
        ptsRecorder: BurnedSubtitlePTSRecorder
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
                        let audioPresentationDuration = CMSampleBufferGetDuration(sample)
                        ptsRecorder.recordAudio(
                            FrameTimeQuantizer.seconds(
                                from: CMSampleBufferGetPresentationTimeStamp(sample)
                            ),
                            duration: audioPresentationDuration.isValid
                                ? FrameTimeQuantizer.seconds(from: audioPresentationDuration)
                                : 0
                        )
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
        // The raster already reserves the bottom safe inset INSIDE the strip.
        // `makeRenderStyle` seeds `bottomInset` from the shared render plan and
        // `makeFrameImage` lays the text out at `verticalOffset + bottomInset`
        // above the strip's own bottom edge. The player displays that same
        // raster flush with the bottom of the video content rect, so lifting the
        // strip here reserves the inset a second time and burns the subtitle one
        // inset higher than the preview shows. Measured on device at 1280x720:
        // player bottom gap 53px vs burned bottom gap 65px with inset 12px.
        let availableOverlayHeight = max(1, safeRenderHeight)
        let overlayHeight = min(desiredOverlayHeight, availableOverlayHeight)
        let y = max(0, safeRenderHeight - overlayHeight)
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
        case .webmAV1:
            // AV1 WebM bypasses AVAssetWriter in prepareAndRenderAV1. Keep
            // this legacy writer fallback exhaustive and opaque.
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
