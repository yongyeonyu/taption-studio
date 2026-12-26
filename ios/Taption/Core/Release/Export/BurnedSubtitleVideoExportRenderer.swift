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
    var renderWidth: Int
    var renderHeight: Int
    let canvasSettings: VideoCanvasDisplaySettings
    let presentationReferenceWidth: CGFloat?
    let fps: Double
    let duration: TimeInterval
    let outputFilename: String
    let sourceCodec: String?
    let sourceBitrate: Int?
    let sourceColorPrimaries: String?
    let sourceTransferFunction: String?
    var outputCodec: BurnedSubtitleVideoOutputCodec
    var outputProfileLevel: String
    var outputBitDepth: Int
    var outputColorSpace: HEVCEncodeParameters.ColorSpace
    var outputAverageBitRate: Int
    let highestFidelitySourceIndex: Int
    let inspectedSourceCount: Int
    let sourceAudioTrackCount: Int
    let sourceAudioPreservationPolicy: String
    let deviceTier: String
    var encoderPerformanceMode: BurnedSubtitleVideoEncoderPerformanceMode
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
    /// Reader timestamps. Endpoint differences do not establish content sync.
    var videoFirstPTSSeconds: Double? = nil
    var videoLastPTSSeconds: Double? = nil
    var audioFirstPTSSeconds: Double? = nil
    var audioLastPTSSeconds: Double? = nil
    /// Content ends (last PTS + that sample's duration) — the only A/V end
    /// comparison that is not skewed by the length of the final buffer.
    var videoLastContentEndSeconds: Double? = nil
    var audioLastContentEndSeconds: Double? = nil
    /// A/V-drift debugging mirror of the diagnostics fields (see
    /// BurnedSubtitleVideoExportDiagnostics): which audio route ran and the
    /// composition audio scale profile that feeds progressive drift.
    var audioRoute: String = "unknown"
    var audioSegmentCount: Int = 0
    var audioNonUnitScaleSegmentCount: Int = 0
    var audioMaxScaleDeviation: Double = 0
    var audioWorstSlipSeconds: Double = 0
    var videoEarlyFrameIntervalMilliseconds: Double = 0
    var audioReaderSampleRate: Double = -1
    var timingTraceJSON: String = ""

    nonisolated mutating func applyFrozenOutputConfiguration(
        _ configuration: BackgroundBurnedExportOutputConfiguration
    ) throws {
        let frameRate = FrameTimeQuantizer.rate(for: fps)
        guard configuration.outputFormat == outputFormat,
              configuration.frameRateNumerator == Int64(frameRate.numerator),
              configuration.frameRateDenominator == Int64(frameRate.denominator),
              let codec = BurnedSubtitleVideoOutputCodec(rawValue: configuration.videoCodecIdentifier),
              let colorSpace = HEVCEncodeParameters.ColorSpace(rawValue: configuration.colorSpaceIdentifier),
              let performanceMode = BurnedSubtitleVideoEncoderPerformanceMode(
                  rawValue: configuration.performanceModeIdentifier
              ) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "The frozen MP4/MOV output configuration is invalid."
            )
        }
        renderWidth = configuration.renderWidth
        renderHeight = configuration.renderHeight
        outputCodec = codec
        outputProfileLevel = configuration.profileIdentifier
        outputBitDepth = configuration.bitDepth
        outputColorSpace = colorSpace
        outputAverageBitRate = configuration.videoAverageBitRate
        encoderPerformanceMode = performanceMode
    }

    nonisolated mutating func applyFrozenAV1OutputConfiguration(
        _ configuration: BackgroundBurnedExportOutputConfiguration,
        profile: MediaCodecAV1OutputProfile
    ) throws {
        let frameRate = FrameTimeQuantizer.rate(for: fps)
        guard configuration.outputFormat == .webmAV1,
              configuration.profileIdentifier == profile.rawValue,
              configuration.frameRateNumerator == Int64(frameRate.numerator),
              configuration.frameRateDenominator == Int64(frameRate.denominator),
              configuration.bitDepth == profile.bitDepth else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "The frozen WebM/AV1 output configuration is invalid."
            )
        }
        renderWidth = configuration.renderWidth
        renderHeight = configuration.renderHeight
        outputAverageBitRate = configuration.videoAverageBitRate
    }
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

nonisolated struct BurnedSubtitleVideoFrameRange: Equatable, Sendable {
    let startFrame: Int
    let endFrame: Int

    var frameCount: Int { endFrame - startFrame }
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
    /// Reader timestamps, not decoded output content alignment.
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
    /// Audio route and composition scale diagnostics; content sync is measured separately.
    let audioRoute: String
    let audioSegmentCount: Int
    let audioNonUnitScaleSegmentCount: Int
    let audioMaxScaleDeviation: Double
    let audioWorstSlipSeconds: Double
    /// Initial Reader cadence; does not describe the whole output.
    let videoEarlyFrameIntervalMilliseconds: Double
    /// Reader sample rate. Resampling itself does not imply content drift.
    let audioReaderSampleRate: Double
    let timingTraceJSON: String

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
        audioLastContentEndSeconds: Double? = nil,
        audioRoute: String = "unknown",
        audioSegmentCount: Int = 0,
        audioNonUnitScaleSegmentCount: Int = 0,
        audioMaxScaleDeviation: Double = 0,
        audioWorstSlipSeconds: Double = 0,
        videoEarlyFrameIntervalMilliseconds: Double = 0,
        audioReaderSampleRate: Double = -1,
        timingTraceJSON: String = ""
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
        self.audioRoute = audioRoute
        self.audioSegmentCount = audioSegmentCount
        self.audioNonUnitScaleSegmentCount = audioNonUnitScaleSegmentCount
        self.audioMaxScaleDeviation = audioMaxScaleDeviation
        self.audioWorstSlipSeconds = audioWorstSlipSeconds
        self.videoEarlyFrameIntervalMilliseconds = videoEarlyFrameIntervalMilliseconds
        self.audioReaderSampleRate = audioReaderSampleRate
        self.timingTraceJSON = timingTraceJSON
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
    /// First few video PTS values as the reader actually delivers them, so the
    /// per-frame interval can be measured. A 59.94 source is 16.683 ms/frame;
    /// if these come back 16.667 ms apart the reader/composition has snapped the
    /// timeline onto a 60.00 fps grid, which is the A/V-drift source the fps
    /// value (correctly 59.94 everywhere) cannot reveal.
    private var earlyVideoPTS: [Double] = []
    /// The sample rate the reader ACTUALLY emitted on the first audio buffer.
    /// If this differs from the writer's AAC AVSampleRateKey, AVAssetWriter
    /// silently rate-converts, producing accumulating A/V drift. This is the
    /// decisive value for the "audio runs late" bug.
    private var audioReaderSampleRate: Double?

    func recordAudioReaderSampleRate(_ rate: Double) {
        guard rate > 0 else { return }
        lock.lock()
        if audioReaderSampleRate == nil { audioReaderSampleRate = rate }
        lock.unlock()
    }

    func audioReaderSampleRateValue() -> Double {
        lock.lock(); defer { lock.unlock() }
        return audioReaderSampleRate ?? -1
    }

    func recordVideo(_ seconds: Double, duration: Double = 0) {
        guard seconds.isFinite else { return }
        lock.lock()
        if videoFirst == nil { videoFirst = seconds }
        videoLast = seconds
        videoLastEnd = seconds + (duration.isFinite && duration > 0 ? duration : 0)
        if earlyVideoPTS.count < 12 { earlyVideoPTS.append(seconds) }
        lock.unlock()
    }

    /// Median of the first video frame intervals in milliseconds (0 if unknown).
    func earlyVideoIntervalMilliseconds() -> Double {
        lock.lock()
        defer { lock.unlock() }
        guard earlyVideoPTS.count >= 3 else { return 0 }
        let deltas = zip(earlyVideoPTS.dropFirst(), earlyVideoPTS)
            .map { ($0 - $1) * 1000 }
            .filter { $0 > 0 }
            .sorted()
        guard !deltas.isEmpty else { return 0 }
        return deltas[deltas.count / 2]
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
        private let rangeStartSeconds: TimeInterval
        private let duration: TimeInterval
        private let profile: MediaCodecAV1OutputProfile
        private let sourcePreferredTransform: CGAffineTransform
        private let gridFrameRange: BurnedSubtitleVideoFrameRange?
        private let context: CIContext
        private let softwareContext: CIContext
        private let reportProgress: @Sendable (Double) async -> Void

        init(
            reader: AVAssetReader,
            output: AVAssetReaderOutput,
            timeline: OverlayTimeline,
            width: Int,
            height: Int,
            fps: Double,
            rangeStartSeconds: TimeInterval,
            duration: TimeInterval,
            profile: MediaCodecAV1OutputProfile,
            sourcePreferredTransform: CGAffineTransform,
            gridFrameRange: BurnedSubtitleVideoFrameRange?,
            reportProgress: @escaping @Sendable (Double) async -> Void
        ) {
            self.reader = reader
            self.output = output
            self.timeline = timeline
            self.width = width
            self.height = height
            self.fps = fps
            self.rangeStartSeconds = rangeStartSeconds
            self.duration = duration
            self.profile = profile
            self.sourcePreferredTransform = sourcePreferredTransform
            self.gridFrameRange = gridFrameRange
            self.context = CIContext(options: [CIContextOption.useSoftwareRenderer: false])
            self.softwareContext = CIContext(options: [
                CIContextOption.useSoftwareRenderer: true,
                CIContextOption.cacheIntermediates: false
            ])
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
            var gridResampler = gridFrameRange.map {
                SourceFrameGridResampler<CMSampleBuffer>(
                    startFrame: $0.startFrame,
                    frameCount: $0.frameCount,
                    fps: fps
                )
            }
            while true {
                let gridOutput = gridResampler?.next {
                    output.copyNextSampleBuffer().map {
                        BurnedSubtitleVideoExportRenderer.gridResamplerInput($0, fps: fps)
                    }
                }
                guard let sampleBuffer = gridResampler == nil
                    ? output.copyNextSampleBuffer()
                    : gridOutput?.sample else { break }
                try Task.checkCancellation()
                // A frame the resampler repeated or moved is stamped with its
                // grid slot; an on-grid source frame keeps its own timing.
                let gridFrame = gridOutput.flatMap { $0.keepsSourceTiming ? nil : $0.gridFrame }
                let gridStartFrame = gridFrameRange?.startFrame ?? 0
                let presentationTime = gridFrame.map {
                    FrameTimeQuantizer.cmTime(for: gridStartFrame + $0, fps: fps)
                } ?? CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                let seconds = presentationTime.seconds
                guard presentationTime.isValid, presentationTime.isNumeric,
                      seconds.isFinite, seconds >= 0 else {
                    throw AV1WebMExportError.encoderFailure(
                        "The AV1 source produced an invalid video timestamp."
                    )
                }
                if seconds < rangeStartSeconds { continue }
                let relativeSeconds = seconds - rangeStartSeconds
                guard relativeSeconds < duration else { break }
                frameIndex += 1
                guard frameIndex <= maximumFrames,
                      let sourcePixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                    throw AV1WebMExportError.encoderFailure(
                        "The AV1 source produced an invalid or excessive video frame sequence."
                    )
                }
                let frameDuration = gridFrame.map {
                    CMTimeSubtract(
                        FrameTimeQuantizer.cmTime(for: gridStartFrame + $0 + 1, fps: fps),
                        presentationTime
                    )
                } ?? CMSampleBufferGetDuration(sampleBuffer)
                let sourceFrameDuration: TimeInterval
                if frameDuration.isValid, frameDuration.isNumeric,
                   frameDuration.seconds.isFinite, frameDuration.seconds > 0 {
                    sourceFrameDuration = frameDuration.seconds
                } else {
                    sourceFrameDuration = 1 / max(fps, 1)
                }
                let durationNanoseconds = max(
                    1,
                    Int64((min(sourceFrameDuration, duration - relativeSeconds) * 1_000_000_000).rounded())
                )
                let timestampNanoseconds = max(0, Int64((relativeSeconds * 1_000_000_000).rounded()))

                let source = BurnedSubtitleVideoExportRenderer.transformedSourceFrame(
                    BurnedSubtitleVideoExportRenderer.displayOrientedSourceFrame(
                        CIImage(cvPixelBuffer: sourcePixelBuffer),
                        preferredTransform: sourcePreferredTransform
                    ),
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
                let activeContext = (AppForegroundState.shared.isBackground
                    && !BackgroundBurnedExportCoordinator.allowsBackgroundGPUExecution)
                    ? softwareContext
                    : context
                activeContext.render(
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
                    min(relativeSeconds / max(duration, 0.001), 0.98)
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
        frameRange: BurnedSubtitleVideoFrameRange? = nil,
        includeAudio: Bool = true,
        outputConfiguration: BackgroundBurnedExportOutputConfiguration? = nil,
        renderResources: SubtitleVideoExportRenderResources? = nil,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in },
        reportEncodingNotice: @escaping @Sendable (String) async -> Void = { _ in }
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan) {
        guard let source else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoSource
        }

        guard containsRenderableSubtitle(in: subtitles) || renderResources?.decorData != nil else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }

        let asset = try await source.loadAsset()
        let sourceProfiles = await loadSourceProfiles(
            from: source.qualitySourceAssets(fallback: asset)
        )
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile()
        var plan = try await makePlan(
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
        if let outputConfiguration {
            try plan.applyFrozenOutputConfiguration(outputConfiguration)
            try validateFrozenOutputConfiguration(outputConfiguration, against: plan)
        }
        let cues = makeCues(
            from: subtitles,
            settings: settings,
            fps: plan.fps,
            duration: plan.duration,
            renderResources: renderResources
        )
        guard !cues.isEmpty || renderResources?.decorData != nil else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }
        let (outputURL, diagnostics) = try await render(
            asset: asset,
            sourceVideoComposition: source.runtimeVideoComposition,
            sourceAudioMix: source.runtimeAudioMix,
            plan: plan,
            cues: cues,
            settings: renderResources?.normalized(settings) ?? settings.normalized,
            runtimeOptions: runtimeOptions,
            frameRange: frameRange,
            includeAudio: includeAudio,
            renderResources: renderResources,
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
        renderedPlan.audioRoute = diagnostics.audioRoute
        renderedPlan.audioSegmentCount = diagnostics.audioSegmentCount
        renderedPlan.audioNonUnitScaleSegmentCount = diagnostics.audioNonUnitScaleSegmentCount
        renderedPlan.audioMaxScaleDeviation = diagnostics.audioMaxScaleDeviation
        renderedPlan.audioWorstSlipSeconds = diagnostics.audioWorstSlipSeconds
        renderedPlan.videoEarlyFrameIntervalMilliseconds = diagnostics.videoEarlyFrameIntervalMilliseconds
        renderedPlan.audioReaderSampleRate = diagnostics.audioReaderSampleRate
        renderedPlan.timingTraceJSON = diagnostics.timingTraceJSON
        return (outputURL, renderedPlan)
    }

    nonisolated static func resolveBackgroundOutputConfiguration(
        source: BurnedSubtitleVideoExportSource,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fallbackBaseName: String,
        fps: Double,
        canvasSettings: VideoCanvasDisplaySettings,
        presentationReferenceWidth: CGFloat,
        outputProfileIdentifier: String
    ) async throws -> BackgroundBurnedExportOutputConfiguration {
        let asset = try await source.loadAsset()
        let sourceProfiles = await loadSourceProfiles(
            from: source.qualitySourceAssets(fallback: asset)
        )
        let tracks = try await asset.load(.tracks)
        let audioTracks = tracks.filter { $0.mediaType == .audio }
        let audioTrack = audioTracks.first
        var audioSampleRate = 48_000
        var audioChannelCount = 2
        if let audioTrack,
           let description = (try? await audioTrack.load(.formatDescriptions))?.first,
           let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description) {
            if basic.pointee.mSampleRate > 0 {
                audioSampleRate = Int(basic.pointee.mSampleRate.rounded())
            }
            if basic.pointee.mChannelsPerFrame > 0 {
                audioChannelCount = min(2, Int(basic.pointee.mChannelsPerFrame))
            }
        }
        let plan = try await makePlan(
            asset: asset,
            sourceDisplayName: source.displayName,
            fallbackBaseName: fallbackBaseName,
            outputFormat: outputFormat,
            fps: fps,
            sourceProfiles: sourceProfiles,
            deviceProfile: BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile(),
            canvasSettings: canvasSettings,
            requiresAudioMix: source.runtimeAudioMix != nil,
            outputCodecOverride: outputFormat == .webmAV1 ? .h264 : nil,
            presentationReferenceWidth: presentationReferenceWidth
        )
        let frameRate = FrameTimeQuantizer.rate(for: plan.fps)
        if outputFormat == .webmAV1 {
            #if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
            guard let profile = MediaCodecAV1OutputProfile(rawValue: outputProfileIdentifier) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "The frozen AV1 output profile is unsupported."
                )
            }
            return BackgroundBurnedExportOutputConfiguration(
                outputFormat: outputFormat,
                renderWidth: plan.renderWidth,
                renderHeight: plan.renderHeight,
                frameRateNumerator: Int64(frameRate.numerator),
                frameRateDenominator: Int64(frameRate.denominator),
                videoCodecIdentifier: "av1",
                profileIdentifier: profile.rawValue,
                bitDepth: profile.bitDepth,
                colorSpaceIdentifier: profile.rawValue,
                videoAverageBitRate: max(64_000, plan.outputAverageBitRate),
                performanceModeIdentifier: "not_applicable",
                av1PresetIdentifier: MediaCodecAV1OutputPreset.fast.rawValue,
                av1RateControlIdentifier: "bitrate",
                av1ColorMetadata: [
                    profile.colorMetadata.primaries,
                    profile.colorMetadata.transferCharacteristics,
                    profile.colorMetadata.matrixCoefficients,
                    profile.colorMetadata.colorRange
                ],
                audioCodecIdentifier: "opus",
                audioSampleRate: 48_000,
                audioChannelCount: audioTracks.isEmpty ? 2 : audioChannelCount,
                audioBitRate: nil
            )
            #else
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "WebM/AV1 output is unavailable in this build."
            )
            #endif
        }
        let channels = audioTracks.isEmpty ? 2 : max(1, audioChannelCount)
        return BackgroundBurnedExportOutputConfiguration(
            outputFormat: outputFormat,
            renderWidth: plan.renderWidth,
            renderHeight: plan.renderHeight,
            frameRateNumerator: Int64(frameRate.numerator),
            frameRateDenominator: Int64(frameRate.denominator),
            videoCodecIdentifier: plan.outputCodec.rawValue,
            profileIdentifier: plan.outputProfileLevel,
            bitDepth: plan.outputBitDepth,
            colorSpaceIdentifier: plan.outputColorSpace.rawValue,
            videoAverageBitRate: plan.outputAverageBitRate,
            performanceModeIdentifier: plan.encoderPerformanceMode.rawValue,
            av1PresetIdentifier: nil,
            av1RateControlIdentifier: nil,
            av1ColorMetadata: nil,
            audioCodecIdentifier: "aac",
            audioSampleRate: audioTracks.isEmpty ? 48_000 : audioSampleRate,
            audioChannelCount: channels,
            audioBitRate: channels > 1 ? 192_000 : 128_000
        )
    }

    private nonisolated static func validateFrozenOutputConfiguration(
        _ configuration: BackgroundBurnedExportOutputConfiguration,
        against plan: BurnedSubtitleVideoExportPlan
    ) throws {
        let frameRate = FrameTimeQuantizer.rate(for: plan.fps)
        guard configuration.outputFormat == plan.outputFormat,
              configuration.renderWidth == plan.renderWidth,
              configuration.renderHeight == plan.renderHeight,
              configuration.frameRateNumerator == Int64(frameRate.numerator),
              configuration.frameRateDenominator == Int64(frameRate.denominator),
              configuration.videoCodecIdentifier == plan.outputCodec.rawValue,
              configuration.profileIdentifier == plan.outputProfileLevel,
              configuration.bitDepth == plan.outputBitDepth,
              configuration.colorSpaceIdentifier == plan.outputColorSpace.rawValue,
              configuration.videoAverageBitRate == plan.outputAverageBitRate,
              configuration.performanceModeIdentifier == plan.encoderPerformanceMode.rawValue else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "The resumed MP4/MOV render plan no longer matches its frozen output configuration."
            )
        }
    }

    #if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
    private nonisolated static func validateFrozenAV1OutputConfiguration(
        _ configuration: BackgroundBurnedExportOutputConfiguration,
        against plan: BurnedSubtitleVideoExportPlan,
        profile: MediaCodecAV1OutputProfile
    ) throws {
        let frameRate = FrameTimeQuantizer.rate(for: plan.fps)
        let colorMetadata = [
            profile.colorMetadata.primaries,
            profile.colorMetadata.transferCharacteristics,
            profile.colorMetadata.matrixCoefficients,
            profile.colorMetadata.colorRange
        ]
        guard configuration.outputFormat == .webmAV1,
              configuration.videoCodecIdentifier == "av1",
              configuration.profileIdentifier == profile.rawValue,
              configuration.renderWidth == plan.renderWidth,
              configuration.renderHeight == plan.renderHeight,
              configuration.frameRateNumerator == Int64(frameRate.numerator),
              configuration.frameRateDenominator == Int64(frameRate.denominator),
              configuration.bitDepth == profile.bitDepth,
              configuration.videoAverageBitRate == max(64_000, plan.outputAverageBitRate),
              configuration.av1PresetIdentifier == MediaCodecAV1OutputPreset.fast.rawValue,
              configuration.av1RateControlIdentifier == "bitrate",
              configuration.av1ColorMetadata == colorMetadata,
              configuration.audioCodecIdentifier == "opus",
              configuration.audioSampleRate == 48_000 else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "The resumed WebM/AV1 render plan no longer matches its frozen output configuration."
            )
        }
    }
    #endif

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
        frameRange: BurnedSubtitleVideoFrameRange? = nil,
        includeAudio: Bool = true,
        outputConfiguration: BackgroundBurnedExportOutputConfiguration? = nil,
        renderResources: SubtitleVideoExportRenderResources? = nil,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan, AV1WebMExportResult) {
        guard let source else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoSource
        }
        guard containsRenderableSubtitle(in: subtitles) || renderResources?.decorData != nil else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }
        let asset = try await source.loadAsset()
        let sourceProfiles = await loadSourceProfiles(
            from: source.qualitySourceAssets(fallback: asset)
        )
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.currentDeviceProfile()
        var plan = try await makePlan(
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
        if let outputConfiguration {
            try plan.applyFrozenAV1OutputConfiguration(outputConfiguration, profile: profile)
            try validateFrozenAV1OutputConfiguration(
                outputConfiguration,
                against: plan,
                profile: profile
            )
        }
        let cues = makeCues(
            from: subtitles,
            settings: settings,
            fps: plan.fps,
            duration: plan.duration,
            renderResources: renderResources
        )
        guard !cues.isEmpty || renderResources?.decorData != nil else {
            throw BurnedSubtitleVideoExportValidationError.noSubtitles
        }
        return try await renderAV1(
            asset: asset,
            sourceVideoComposition: source.runtimeVideoComposition,
            sourceAudioMix: source.runtimeAudioMix,
            plan: plan,
            cues: cues,
            settings: renderResources?.normalized(settings) ?? settings.normalized,
            profile: profile,
            frameRange: frameRange,
            includeAudio: includeAudio,
            outputConfiguration: outputConfiguration,
            renderResources: renderResources,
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
        renderedPlan.audioRoute = diagnostics.audioRoute
        renderedPlan.audioSegmentCount = diagnostics.audioSegmentCount
        renderedPlan.audioNonUnitScaleSegmentCount = diagnostics.audioNonUnitScaleSegmentCount
        renderedPlan.audioMaxScaleDeviation = diagnostics.audioMaxScaleDeviation
        renderedPlan.audioWorstSlipSeconds = diagnostics.audioWorstSlipSeconds
        renderedPlan.videoEarlyFrameIntervalMilliseconds = diagnostics.videoEarlyFrameIntervalMilliseconds
        renderedPlan.audioReaderSampleRate = diagnostics.audioReaderSampleRate
        renderedPlan.timingTraceJSON = diagnostics.timingTraceJSON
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

    /// Scaled edits need resampling; multiple runs also need decoded PCM so
    /// source cuts are resolved at sample boundaries rather than AAC packets.
    private nonisolated static func compositionAudioRequiresRendering(
        _ audioTracks: [AVAssetTrack]
    ) async -> Bool {
        for track in audioTracks {
            guard let compositionTrack = track as? AVCompositionTrack else { continue }
            if compositionTrack.segments.count > 1 { return true }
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

    /// Mapping diagnostics only: duration ratios and the sum of absolute
    /// source/target duration differences. These do not measure decoded content
    /// delay; waveform correlation is required to establish content sync.
    private nonisolated static func audioSegmentScaleSummary(
        _ audioTracks: [AVAssetTrack]
    ) -> (segmentCount: Int, nonUnitCount: Int, maxScaleDeviation: Double, worstSlipSeconds: Double) {
        var segmentCount = 0
        var nonUnitCount = 0
        var maxScaleDeviation = 0.0
        var worstSlipSeconds = 0.0
        for track in audioTracks {
            guard let compositionTrack = track as? AVCompositionTrack else { continue }
            for segment in compositionTrack.segments {
                let source = segment.timeMapping.source.duration
                let target = segment.timeMapping.target.duration
                guard source > .zero, target > .zero else { continue }
                segmentCount += 1
                let sourceSeconds = CMTimeGetSeconds(source)
                let targetSeconds = CMTimeGetSeconds(target)
                guard sourceSeconds.isFinite, targetSeconds.isFinite,
                      sourceSeconds > 0, targetSeconds > 0 else { continue }
                // scale = target / source. content played at source rate over a
                // target-long window slips by |target - source| by that segment's
                // end when it is NOT resampled.
                let scale = targetSeconds / sourceSeconds
                let deviation = abs(scale - 1.0)
                if source != target {
                    nonUnitCount += 1
                    maxScaleDeviation = max(maxScaleDeviation, deviation)
                    worstSlipSeconds += abs(targetSeconds - sourceSeconds)
                }
            }
        }
        return (segmentCount, nonUnitCount, maxScaleDeviation, worstSlipSeconds)
    }

    // NLEMultisourceCompositionBuilder normalizes source clock differences up
    // to 0.2%. Resample those near-unit edits directly: spectral processing
    // introduces progressive content drift, while timeDomain adds pulse jitter.
    // Larger authored retimes retain the existing pitch-preserving algorithm.
    nonisolated static func audioTimePitchAlgorithm(maxScaleDeviation: Double) -> AVAudioTimePitchAlgorithm {
        maxScaleDeviation <= 0.002 ? .varispeed : .spectral
    }

    /// Preserve source rate/channels. Matching rates alone do not prove sync.
    private nonisolated static func aacOutputSettings(
        for audioTracks: [AVAssetTrack],
        outputConfiguration: BackgroundBurnedExportOutputConfiguration? = nil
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
        if let outputConfiguration {
            sampleRate = Double(outputConfiguration.audioSampleRate)
            channelCount = outputConfiguration.audioChannelCount
        }
        let bitRate = outputConfiguration?.audioBitRate
            ?? (channelCount >= 2 ? 192_000 : 128_000)
        return [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVEncoderBitRateKey: bitRate
        ]
    }

    /// Explicit interleaved PCM format for the AAC writer. AudioMixOutput also
    /// decodes when audioSettings is nil; explicit settings select sample format
    /// and rate, rather than enabling decoding or proving a sync fix.
    private nonisolated static func lpcmReaderSettings(
        for audioTracks: [AVAssetTrack],
        outputConfiguration: BackgroundBurnedExportOutputConfiguration? = nil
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
        if let outputConfiguration {
            sampleRate = Double(outputConfiguration.audioSampleRate)
            channelCount = outputConfiguration.audioChannelCount
        }
        return [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
    }

    nonisolated static func measureContinuousAudio(
        source: BurnedSubtitleVideoExportSource,
        duration: CMTime,
        outputConfiguration: BackgroundBurnedExportOutputConfiguration
    ) async throws -> StreamingLoudnessMeasurement? {
        let asset = try await source.loadAsset()
        let loadedTracks = try await asset.load(.tracks)
        let tracks = loadedTracks.filter { $0.mediaType == .audio }
        guard !tracks.isEmpty else { return nil }
        let reader = try AVAssetReader(asset: asset)
        let sampleRate = outputConfiguration.audioSampleRate
        let channels = outputConfiguration.audioChannelCount
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: settings)
        output.audioTimePitchAlgorithm = audioTimePitchAlgorithm(
            maxScaleDeviation: audioSegmentScaleSummary(tracks).maxScaleDeviation
        )
        if let sourceAudioMix = source.runtimeAudioMix {
            output.audioMix = sourceAudioMix
        } else {
            let mix = AVMutableAudioMix()
            mix.inputParameters = tracks.map { track in
                let parameters = AVMutableAudioMixInputParameters(track: track)
                parameters.setVolume(1, at: .zero)
                return parameters
            }
            output.audioMix = mix
        }
        guard reader.canAdd(output) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The loudness analysis reader is unavailable.")
        }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: .zero, duration: duration)
        guard reader.startReading() else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                reader.error?.localizedDescription ?? unavailableReason
            )
        }
        guard var analyzer = StreamingLoudnessAnalyzer(sampleRate: sampleRate, channelCount: channels) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The loudness analysis PCM format is unsupported.")
        }
        do {
            while let sample = output.copyNextSampleBuffer() {
                try Task.checkCancellation()
                guard let block = CMSampleBufferGetDataBuffer(sample) else {
                    throw StreamingLoudnessError.invalidPCM
                }
                let byteCount = CMBlockBufferGetDataLength(block)
                var pcm = Data(repeating: 0, count: byteCount)
                let status = pcm.withUnsafeMutableBytes { destination in
                    CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: byteCount, destination: destination.baseAddress!)
                }
                guard status == kCMBlockBufferNoErr else { throw StreamingLoudnessError.invalidPCM }
                try analyzer.append(interleavedS16LE: pcm)
            }
            guard reader.status == .completed else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    reader.error?.localizedDescription ?? "The loudness analysis reader did not complete."
                )
            }
            return analyzer.finish()
        } catch {
            reader.cancelReading()
            throw error
        }
    }

    nonisolated static func measureEncodedAACAudio(
        at url: URL,
        outputConfiguration: BackgroundBurnedExportOutputConfiguration
    ) async throws -> StreamingLoudnessMeasurement? {
        let asset = AVURLAsset(url: url)
        let loadedTracks = try await asset.load(.tracks)
        guard let track = loadedTracks.first(where: { $0.mediaType == .audio }) else { return nil }
        let reader = try AVAssetReader(asset: asset)
        let channels = outputConfiguration.audioChannelCount
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: outputConfiguration.audioSampleRate,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw StreamingLoudnessError.invalidPCM }
        reader.add(output)
        guard reader.startReading(),
              var analyzer = StreamingLoudnessAnalyzer(
                sampleRate: outputConfiguration.audioSampleRate,
                channelCount: channels
              ) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                reader.error?.localizedDescription ?? "The encoded AAC readback could not start."
            )
        }
        do {
            while let sample = output.copyNextSampleBuffer() {
                try Task.checkCancellation()
                guard let block = CMSampleBufferGetDataBuffer(sample) else { throw StreamingLoudnessError.invalidPCM }
                let byteCount = CMBlockBufferGetDataLength(block)
                var pcm = Data(repeating: 0, count: byteCount)
                let status = pcm.withUnsafeMutableBytes { destination in
                    CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: byteCount, destination: destination.baseAddress!)
                }
                guard status == kCMBlockBufferNoErr else { throw StreamingLoudnessError.invalidPCM }
                try analyzer.append(interleavedS16LE: pcm)
            }
            guard reader.status == .completed else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    reader.error?.localizedDescription ?? "The encoded AAC readback did not complete."
                )
            }
            return analyzer.finish()
        } catch {
            reader.cancelReading()
            throw error
        }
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
        let audioRequiresRendering = await compositionAudioRequiresRendering(audioTracksForScaleCheck)
        let effectiveRequiresAudioMix = requiresAudioMix || audioRequiresRendering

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
        let baseName = SubtitleExportFileNaming.sanitizedStem(
            URL(fileURLWithPath: sourceDisplayName).deletingPathExtension().lastPathComponent.isEmpty
                ? fallbackBaseName
                : URL(fileURLWithPath: sourceDisplayName).deletingPathExtension().lastPathComponent
        )
        let outputQuality = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: sourceProfiles,
            outputFormat: outputFormat,
            renderWidth: SubtitleExportFileNaming.even(Int(renderSize.width.rounded())),
            renderHeight: SubtitleExportFileNaming.even(Int(renderSize.height.rounded())),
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
            renderWidth: SubtitleExportFileNaming.even(Int(renderSize.width.rounded())),
            renderHeight: SubtitleExportFileNaming.even(Int(renderSize.height.rounded())),
            requireHEVCOutput: outputQuality.codec == .hevc
        )

        return BurnedSubtitleVideoExportPlan(
            outputFormat: outputFormat,
            renderWidth: SubtitleExportFileNaming.even(Int(renderSize.width.rounded())),
            renderHeight: SubtitleExportFileNaming.even(Int(renderSize.height.rounded())),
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
        frameRange: BurnedSubtitleVideoFrameRange? = nil,
        includeAudio: Bool = true,
        renderResources: SubtitleVideoExportRenderResources? = nil,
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
                frameRange: frameRange,
                includeAudio: includeAudio,
                renderResources: renderResources,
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
    /// every decoded source frame keeps its own PTS. Content synchronization is
    /// verified separately. The simulator must reject this hardware route.
    private nonisolated static func renderViaAVAssetWriter(
        asset: AVAsset,
        sourceVideoComposition: AVVideoComposition?,
        sourceAudioMix: AVAudioMix?,
        plan: BurnedSubtitleVideoExportPlan,
        cues: [Cue],
        settings: SubtitleStyleSettings,
        runtimeOptions: BurnedSubtitleVideoExportRuntimeOptions,
        frameRange: BurnedSubtitleVideoFrameRange?,
        includeAudio: Bool,
        renderResources: SubtitleVideoExportRenderResources?,
        reportProgress: @escaping @Sendable (Double) async -> Void,
        reportEncodingNotice: @escaping @Sendable (String) async -> Void
    ) async throws -> (URL, BurnedSubtitleVideoExportDiagnostics) {
        let tracks = try? await asset.load(.tracks)
        let videoTracks = tracks?.filter { $0.mediaType == .video } ?? []
        guard let videoTrack = videoTracks.first else {
            throw BurnedSubtitleVideoExportRenderError.missingVideoTrack
        }
        let audioTracks = includeAudio
            ? (tracks?.filter { $0.mediaType == .audio } ?? [])
            : []
        let audioTrack = audioTracks.first

        // Decode scaled or multi-run edits so sample content follows the map.
        let audioRequiresRendering = includeAudio
            ? await compositionAudioRequiresRendering(audioTracks)
            : false
        // A/V-drift diagnostics: profile the composition audio scale so a
        // progressive drift is visible per segment in the log, and record which
        // audio route actually ran.
        let audioScaleSummary = audioSegmentScaleSummary(audioTracks)
        var audioRoute = audioTracks.isEmpty ? "none" : "unknown"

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
                ),
                // CANVENC1201: BOKKI Encoder HEVC writer rule.
                maxKeyFrameInterval: plan.outputCodec == .hevc
                    ? BokkiHEVCWriterEngine.maxKeyFrameInterval(frameRate: plan.fps)
                    : nil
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

        let outputFileType = SubtitleExportFileNaming.fileType(for: plan.outputFormat)
        let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "burned-subtitle-video-writer-export"
        )
        // The caller owns the folder only once a render succeeds; a failed or
        // cancelled export must not strand its partial output until the next
        // launch sweep.
        var keepsScopedOutput = false
        defer {
            if !keepsScopedOutput {
                try? FileManager.default.removeItem(at: tempDirectoryURL)
            }
        }
        let outputURL = tempDirectoryURL.appendingPathComponent(plan.outputFilename)
        try? FileManager.default.removeItem(at: outputURL)

        let compositor = HardwareVideoCompositor(prefersSoftwareRenderer: {
            AppForegroundState.shared.isBackground
                && !BackgroundBurnedExportCoordinator.allowsBackgroundGPUExecution
        })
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
        // Preserve the rational frame grid in the container. Rounding absolute
        // timestamps to 1/600 s is bounded; it does not establish content drift.
        videoInput.mediaTimeScale = FrameTimeQuantizer.rate(for: plan.fps).numerator
        guard writer.canAdd(videoInput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        writer.add(videoInput)
        let composedHandwritingAudio = includeAudio
            ? try await DecorHandwritingAudioMixComposer.composeAudioAsset(
                sourceAsset: asset,
                sourceAudioMix: sourceAudioMix,
                decorData: renderResources?.decorData,
                fps: plan.fps
            )
            : nil
        let effectiveAudioAsset = composedHandwritingAudio?.asset ?? asset
        let effectiveAudioTracks = composedHandwritingAudio?.audioTracks ?? audioTracks
        let effectiveAudioMix = composedHandwritingAudio?.audioMix ?? sourceAudioMix
        let effectiveAudioRequiresRendering = audioRequiresRendering || composedHandwritingAudio != nil

        var audioInput: AVAssetWriterInput?
        var audioOutput: AVAssetReaderOutput?
        if (effectiveAudioMix != nil || runtimeOptions.reencodesAudioAsAAC || effectiveAudioRequiresRendering), !effectiveAudioTracks.isEmpty {
            let candidateAudioInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: await aacOutputSettings(for: effectiveAudioTracks)
            )
            candidateAudioInput.expectsMediaDataInRealTime = false
            guard writer.canAdd(candidateAudioInput) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "edited_audio_fallback_unavailable"
                )
            }
            writer.add(candidateAudioInput)
            audioInput = candidateAudioInput
            audioRoute = composedHandwritingAudio != nil ? "reencode_lpcm_handwriting_sfx" : "reencode_lpcm"
            let candidateAudioOutput = AVAssetReaderAudioMixOutput(
                audioTracks: effectiveAudioTracks,
                audioSettings: await lpcmReaderSettings(for: effectiveAudioTracks)
            )
            candidateAudioOutput.audioTimePitchAlgorithm = audioTimePitchAlgorithm(
                maxScaleDeviation: audioScaleSummary.maxScaleDeviation
            )
            if let effectiveAudioMix {
                candidateAudioOutput.audioMix = effectiveAudioMix
            } else {
                let audioMix = AVMutableAudioMix()
                audioMix.inputParameters = effectiveAudioTracks.map { track in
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
            audioRoute = "passthrough"
            let candidateAudioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
            candidateAudioOutput.alwaysCopiesSampleData = false
            audioOutput = candidateAudioOutput
        }

        let reader = try AVAssetReader(asset: asset)
        // Decode the audio and video streams with independent Reader lifetimes.
        let audioReader = try audioOutput.map { _ in try AVAssetReader(asset: effectiveAudioAsset) }
        defer { audioReader?.cancelReading() }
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
            compositedOutput.alwaysCopiesSampleData = true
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
            trackOutput.alwaysCopiesSampleData = true
            videoOutput = trackOutput
        }
        // A plain track output hands back sensor-oriented buffers, while the
        // render size is already display-oriented. The composition output
        // applies its own layer transforms, so only the direct branch rotates.
        let sourcePreferredTransform: CGAffineTransform = sourceVideoComposition == nil
            ? ((try? await videoTrack.load(.preferredTransform)) ?? .identity)
            : .identity
        guard reader.canAdd(videoOutput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        reader.add(videoOutput)
        if let audioOutput, let audioReader {
            guard audioReader.canAdd(audioOutput) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
            }
            audioReader.add(audioOutput)
        }

        // Bound container padding to the requested timeline. This endpoint
        // bound does not establish or repair content synchronization.
        let frameRate = FrameTimeQuantizer.rate(for: plan.fps)
        let resolvedRange = frameRange ?? BurnedSubtitleVideoFrameRange(
            startFrame: 0,
            endFrame: FrameTimeQuantizer.frame(
                for: plan.duration,
                rate: frameRate,
                mode: .ceil
            )
        )
        guard resolvedRange.startFrame >= 0,
              resolvedRange.endFrame > resolvedRange.startFrame else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The requested video frame range is invalid.")
        }
        let rangeStartTime = frameRange.map {
            FrameTimeQuantizer.cmTime(for: $0.startFrame, fps: plan.fps)
        } ?? .zero
        let timelineDuration = frameRange.map { range in
            CMTimeSubtract(
                FrameTimeQuantizer.cmTime(for: range.endFrame, fps: plan.fps),
                rangeStartTime
            )
        } ?? FrameTimeQuantizer.cmTime(seconds: plan.duration, preferredTimescale: 600)
        guard timelineDuration.isValid, timelineDuration.isNumeric, timelineDuration > .zero else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The requested video time range is invalid.")
        }
        if timelineDuration.isValid, timelineDuration > .zero {
            reader.timeRange = CMTimeRange(start: rangeStartTime, duration: timelineDuration)
            audioReader?.timeRange = reader.timeRange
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
        if let audioReader, !audioReader.startReading() {
            reader.cancelReading()
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                audioReader.error?.localizedDescription ?? unavailableReason
            )
        }
        stageAccumulator.add("reader_start", startedAt: readerStartStartedAt)
        writer.startSession(atSourceTime: .zero)

        let overlaySetupStartedAt = ProcessInfo.processInfo.systemUptime
        let timeline = makeOverlayTimeline(
            plan: plan,
            cues: cues,
            settings: settings,
            renderResources: renderResources
        )
        stageAccumulator.add("overlay_setup", startedAt: overlaySetupStartedAt)
        let compositorBackend = compositor.backend
        guard let pool = directEncoder.compressionPixelBufferPool else {
            reader.cancelReading()
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
        }
        let durationSeconds = max(FrameTimeQuantizer.seconds(from: timelineDuration), 0.001)

        await reportProgress(0)

        func cancelAndThrowCancelled() throws -> Never {
            reader.cancelReading()
            audioReader?.cancelReading()
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.cancelled
        }

        // Hard ceilings so a stalled/failed writer can never hang the export (or a
        // test run) indefinitely. A healthy CFR pass drains ~duration*fps frames.
        let maxVideoFrames = resolvedRange.frameCount * 4 + 240
        var processedVideoFrames = 0
        // A background chunk must hold exactly its planned frame count. The
        // composition output already samples on the frame grid; a direct
        // source is resampled so a variable-frame-rate file still fills it.
        var gridResampler: SourceFrameGridResampler<CMSampleBuffer>? =
            sourceVideoComposition == nil && frameRange != nil
            ? SourceFrameGridResampler(
                startFrame: resolvedRange.startFrame,
                frameCount: resolvedRange.frameCount,
                fps: plan.fps
            )
            : nil
        let ptsRecorder = BurnedSubtitlePTSRecorder()
        let timingTrace = BurnedSubtitleExportTimingTrace(
            tracks: tracks ?? [],
            audioTimePitchAlgorithm: (audioOutput as? AVAssetReaderAudioMixOutput)?.audioTimePitchAlgorithm.rawValue,
            full: ProcessInfo.processInfo.environment["TAPTION_EXPORT_FULL_TIMING"] == "1"
        )
        let stallMonitor = timingTrace.makeStallMonitor()
        defer { stallMonitor.cancel() }
        defer {
            if let data = try? timingTrace.json() {
                try? data.write(to: outputURL.appendingPathExtension("timing.json"), options: .atomic)
            }
        }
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
        var thermalPacer = ExportThermalPacer()
        do {
            // Feed audio on its own writer-ready queue. The writer still bounds
            // both inputs, while audio copy/encoding can now overlap the serial
            // decode/composite/video submission path instead of consuming one
            // sample per video-loop turn.
            async let audioPump: Void = pumpAudio(
                input: audioInput,
                output: audioOutput,
                reader: audioReader ?? reader,
                videoReader: reader,
                writer: writer,
                stageAccumulator: stageAccumulator,
                ptsRecorder: ptsRecorder,
                timingTrace: timingTrace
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
                timingTrace.beginOperation("encoder_receive", frame: processedVideoFrames)
                // Drain a short burst after writer stalls without starving audio or cancellation.
                var drained = 0
                while drained < 3, !videoFinished, videoInput.isReadyForMoreMediaData,
                   let compressedSample = try directEncoder.takeNextEncodedSampleIfAvailable() {
                    drained += 1
                    let muxStartedAt = ProcessInfo.processInfo.systemUptime
                    timingTrace.record("encoder_output", sample: compressedSample, formatHint: formatDescription)
                    timingTrace.beginOperation("writer_video_append", frame: processedVideoFrames)
                    guard videoInput.append(compressedSample) else {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed(unavailableReason)
                    }
                    timingTrace.record("writer_video_append", sample: compressedSample)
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
                    timingTrace.beginOperation("video_read", frame: processedVideoFrames)
                    let gridOutput = gridResampler?.next {
                        autoreleasepool(invoking: { videoOutput.copyNextSampleBuffer() }).map {
                            gridResamplerInput($0, fps: plan.fps)
                        }
                    }
                    if let sampleBuffer = gridResampler == nil
                        ? autoreleasepool(invoking: { videoOutput.copyNextSampleBuffer() })
                        : gridOutput?.sample {
                        timingTrace.beginOperation("video_prepare", frame: processedVideoFrames)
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
                        // A frame the resampler repeated or moved is stamped
                        // with its grid slot; an on-grid source frame keeps its
                        // own timing, exactly as before.
                        let gridFrame = gridOutput.flatMap { $0.keepsSourceTiming ? nil : $0.gridFrame }
                        let presentationTime = gridFrame.map {
                            FrameTimeQuantizer.cmTime(for: resolvedRange.startFrame + $0, fps: plan.fps)
                        } ?? CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                        let relativePresentationTime = CMTimeSubtract(presentationTime, rangeStartTime)
                        guard relativePresentationTime.isValid,
                              relativePresentationTime.isNumeric,
                              relativePresentationTime >= .zero,
                              relativePresentationTime < timelineDuration else {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                                "The video reader returned a sample outside the requested frame range."
                            )
                        }
                        let frameDuration = gridFrame.map {
                            CMTimeSubtract(
                                FrameTimeQuantizer.cmTime(
                                    for: resolvedRange.startFrame + $0 + 1,
                                    fps: plan.fps
                                ),
                                presentationTime
                            )
                        } ?? BurnedSubtitleExportTimingTrace.videoDuration(
                            CMSampleBufferGetDuration(sampleBuffer), fps: plan.fps
                        )
                        let remainingDuration = CMTimeSubtract(timelineDuration, relativePresentationTime)
                        let encodedDuration = frameDuration > remainingDuration
                            ? remainingDuration
                            : frameDuration
                        guard encodedDuration.isValid,
                              encodedDuration.isNumeric,
                              encodedDuration > .zero else {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                                "The video reader returned a frame with no duration inside the requested range."
                            )
                        }
                        timingTrace.record("reader_video", sample: sampleBuffer)
                        ptsRecorder.recordVideo(
                            FrameTimeQuantizer.seconds(from: presentationTime),
                            duration: FrameTimeQuantizer.seconds(from: frameDuration)
                        )
                        let subtitleRasterStartedAt = ProcessInfo.processInfo.systemUptime
                        timingTrace.beginOperation("subtitle_raster", frame: processedVideoFrames)
                        let overlay = autoreleasepool {
                            timeline.overlay(at: presentationTime)
                        }
                        stageAccumulator.add("subtitle_raster", startedAt: subtitleRasterStartedAt)
                        autoreleasepool {
                            let compositingStartedAt = ProcessInfo.processInfo.systemUptime
                            let source = transformedSourceFrame(
                                displayOrientedSourceFrame(
                                    CIImage(cvPixelBuffer: sourcePixelBuffer),
                                    preferredTransform: sourcePreferredTransform
                                ),
                                renderSize: timeline.renderSize,
                                settings: timeline.canvasSettings
                            )
                            let composited = (overlay?.composited(over: source) ?? source)
                                .cropped(to: timeline.renderRect)
                            stageAccumulator.add("compositing", startedAt: compositingStartedAt)
                            let pixelBufferConversionStartedAt = ProcessInfo.processInfo.systemUptime
                            timingTrace.beginOperation("compositor_render", frame: processedVideoFrames)
                            compositor.render(
                                composited,
                                to: destinationPixelBuffer,
                                bounds: timeline.renderRect,
                                colorSpace: plan.outputColorSpace
                            )
                            stageAccumulator.add("pixel_buffer_conversion", startedAt: pixelBufferConversionStartedAt)
                        }
                        let encodeSubmitStartedAt = ProcessInfo.processInfo.systemUptime
                        timingTrace.beginOperation("encoder_submit", frame: processedVideoFrames)
                        try directEncoder.submit(
                            pixelBuffer: destinationPixelBuffer,
                            presentationTime: relativePresentationTime,
                            duration: encodedDuration
                        )
                        timingTrace.record("encoder_submit", sample: sampleBuffer, duration: encodedDuration)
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
                        timingTrace.beginOperation("thermal_wait", frame: processedVideoFrames)
                        let thermalStartedAt = ProcessInfo.processInfo.systemUptime
                        if let decision = thermalPacer.evaluateIfDue(at: thermalStartedAt),
                           case .pause = decision {
                            while !ExportThermalThrottlePolicy.canResumeFromPause(
                                thermalState: AdaptiveResourceGovernor.shared.currentThermalState
                            ) {
                                if Task.isCancelled { try cancelAndThrowCancelled() }
                                try await Task.sleep(nanoseconds: 200_000_000)
                            }
                            thermalPacer.resumedFromPause(
                                at: ProcessInfo.processInfo.systemUptime,
                                after: decision
                            )
                        }
                        let thermalDelay = thermalPacer.takePendingDelay()
                        if thermalDelay > 0 {
                            try await Task.sleep(
                                nanoseconds: UInt64(thermalDelay * 1_000_000_000)
                            )
                        }
                        stageAccumulator.add("thermal_throttle", startedAt: thermalStartedAt)

                        // No floor. The old `max(..., 0.02)` pinned the bar at 2%
                        // until the source passed 2.5% of its duration, and the
                        // label rounds to whole percents, so a healthy 20-minute
                        // export opened with ~30s of a motionless "2%" that read
                        // as a stalled bar. The ceiling stays: 100% is reported
                        // only after `finishWriting`.
                        let progress = min(
                            FrameTimeQuantizer.seconds(from: relativePresentationTime) / durationSeconds,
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
                        guard reader.status == .completed else {
                            audioReader?.cancelReading()
                            writer.cancelWriting()
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                                reader.error?.localizedDescription ?? unavailableReason
                            )
                        }
                        timingTrace.beginOperation("encoder_complete", frame: processedVideoFrames)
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
            timingTrace.beginOperation("audio_completion", frame: processedVideoFrames)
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

        if reader.status == .failed || audioReader?.status == .failed {
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                reader.error?.localizedDescription ?? audioReader?.error?.localizedDescription ?? unavailableReason
            )
        }

        timingTrace.beginOperation("writer_finish", frame: processedVideoFrames)
        let writerFinishStartedAt = ProcessInfo.processInfo.systemUptime
        writer.endSession(atSourceTime: timelineDuration)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }
        stallMonitor.cancel()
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
        keepsScopedOutput = true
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
                audioLastContentEndSeconds: contentEnds.audio,
                audioRoute: audioRoute,
                audioSegmentCount: audioScaleSummary.segmentCount,
                audioNonUnitScaleSegmentCount: audioScaleSummary.nonUnitCount,
                audioMaxScaleDeviation: audioScaleSummary.maxScaleDeviation,
                audioWorstSlipSeconds: audioScaleSummary.worstSlipSeconds,
                videoEarlyFrameIntervalMilliseconds: ptsRecorder.earlyVideoIntervalMilliseconds(),
                audioReaderSampleRate: ptsRecorder.audioReaderSampleRateValue(),
                timingTraceJSON: String(decoding: try timingTrace.json(), as: UTF8.self)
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
        frameRange: BurnedSubtitleVideoFrameRange?,
        includeAudio: Bool,
        outputConfiguration: BackgroundBurnedExportOutputConfiguration?,
        renderResources: SubtitleVideoExportRenderResources?,
        reportProgress: @escaping @Sendable (Double) async -> Void
    ) async throws -> (URL, BurnedSubtitleVideoExportPlan, AV1WebMExportResult) {
        let tracks = try? await asset.load(.tracks)
        let videoTracks = tracks?.filter { $0.mediaType == .video } ?? []
        guard let videoTrack = videoTracks.first else {
            throw BurnedSubtitleVideoExportValidationError.missingVideoTrack
        }
        let audioTracks = includeAudio && frameRange == nil
            ? (tracks?.filter { $0.mediaType == .audio } ?? [])
            : []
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
        // Same direct-branch orientation rule as the VideoToolbox writer.
        let sourcePreferredTransform: CGAffineTransform = sourceVideoComposition == nil
            ? ((try? await videoTrack.load(.preferredTransform)) ?? .identity)
            : .identity
        guard reader.canAdd(videoOutput) else {
            throw AV1WebMExportError.encoderFailure("The AV1 video reader output is unavailable.")
        }
        reader.add(videoOutput)

        let composedAV1HandwritingAudio = try await DecorHandwritingAudioMixComposer.composeAudioAsset(
            sourceAsset: asset,
            sourceAudioMix: sourceAudioMix,
            decorData: renderResources?.decorData,
            fps: plan.fps
        )
        let effectiveAV1AudioTracks = composedAV1HandwritingAudio?.audioTracks ?? audioTracks
        let effectiveAV1AudioMix = composedAV1HandwritingAudio?.audioMix ?? sourceAudioMix
        let audioReaderForAV1: AVAssetReader? = composedAV1HandwritingAudio != nil
            ? (try composedAV1HandwritingAudio.map { try AVAssetReader(asset: $0.asset) })
            : nil
        defer { audioReaderForAV1?.cancelReading() }

        let audioTrack = effectiveAV1AudioTracks.first
        let audioChannels = await av1AudioChannelCount(for: audioTrack)
        var audioOutput: AVAssetReaderOutput?
        if !effectiveAV1AudioTracks.isEmpty {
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
                audioTracks: effectiveAV1AudioTracks,
                audioSettings: settings
            )
            let mix: AVAudioMix
            if let effectiveAV1AudioMix {
                mix = effectiveAV1AudioMix
            } else {
                let mutableMix = AVMutableAudioMix()
                mutableMix.inputParameters = effectiveAV1AudioTracks.map { track in
                    let parameters = AVMutableAudioMixInputParameters(track: track)
                    parameters.setVolume(1, at: .zero)
                    return parameters
                }
                mix = mutableMix
            }
            candidate.audioMix = mix
            candidate.alwaysCopiesSampleData = false
            let targetAudioReader = audioReaderForAV1 ?? reader
            guard targetAudioReader.canAdd(candidate) else {
                throw AV1WebMExportError.encoderFailure("The AV1 audio reader output is unavailable.")
            }
            targetAudioReader.add(candidate)
            audioOutput = candidate
        }

        let frameRate = FrameTimeQuantizer.rate(for: plan.fps)
        let resolvedRange = frameRange ?? BurnedSubtitleVideoFrameRange(
            startFrame: 0,
            endFrame: FrameTimeQuantizer.frame(
                for: plan.duration,
                rate: frameRate,
                mode: .ceil
            )
        )
        guard resolvedRange.startFrame >= 0,
              resolvedRange.endFrame > resolvedRange.startFrame else {
            throw AV1WebMExportError.encoderFailure("The requested AV1 frame range is invalid.")
        }
        let rangeStartTime = frameRange.map {
            FrameTimeQuantizer.cmTime(for: $0.startFrame, fps: plan.fps)
        } ?? .zero
        let rangeDuration = frameRange.map { range in
            CMTimeSubtract(
                FrameTimeQuantizer.cmTime(for: range.endFrame, fps: plan.fps),
                rangeStartTime
            )
        } ?? FrameTimeQuantizer.cmTime(seconds: plan.duration, preferredTimescale: 600)
        guard rangeDuration.isValid, rangeDuration.isNumeric, rangeDuration > .zero else {
            throw AV1WebMExportError.encoderFailure("The requested AV1 time range is invalid.")
        }
        reader.timeRange = CMTimeRange(start: rangeStartTime, duration: rangeDuration)
        audioReaderForAV1?.timeRange = reader.timeRange

        guard reader.startReading() else {
            throw AV1WebMExportError.encoderFailure(
                reader.error?.localizedDescription ?? "The AV1 source reader could not start."
            )
        }
        if let audioReaderForAV1, !audioReaderForAV1.startReading() {
            throw AV1WebMExportError.encoderFailure(
                audioReaderForAV1.error?.localizedDescription ?? "The AV1 handwriting audio reader could not start."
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

        let timeline = makeOverlayTimeline(
            plan: plan,
            cues: cues,
            settings: settings,
            renderResources: renderResources
        )
        let pump = AV1WebMVideoFramePump(
            reader: reader,
            output: videoOutput,
            timeline: timeline,
            width: plan.renderWidth,
            height: plan.renderHeight,
            fps: plan.fps,
            rangeStartSeconds: rangeStartTime.seconds,
            duration: rangeDuration.seconds,
            profile: profile,
            sourcePreferredTransform: sourcePreferredTransform,
            gridFrameRange: sourceVideoComposition == nil ? frameRange : nil,
            reportProgress: reportProgress
        )
        let outputDirectory = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.exportDirectory(),
            prefix: "av1-webm-export"
        )
        var keepsScopedOutput = false
        defer {
            if !keepsScopedOutput {
                try? FileManager.default.removeItem(at: outputDirectory)
            }
        }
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
                preset: outputConfiguration?.av1PresetIdentifier
                    .flatMap { MediaCodecAV1OutputPreset(rawValue: $0) } ?? .fast,
                profile: profile,
                rateControl: .bitrate(
                    bitsPerSecond: outputConfiguration?.videoAverageBitRate
                        ?? max(64_000, plan.outputAverageBitRate)
                ),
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
            keepsScopedOutput = true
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

    nonisolated static func renderContinuousOpusAudio(
        source: BurnedSubtitleVideoExportSource,
        duration: CMTime,
        outputURL: URL,
        outputConfiguration: BackgroundBurnedExportOutputConfiguration? = nil,
        gainDB: Double = 0,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> Bool {
        let asset = try await source.loadAsset()
        let tracks = try await asset.load(.tracks)
        let audioTracks = tracks.filter { $0.mediaType == .audio }
        guard !audioTracks.isEmpty else { return false }
        guard outputConfiguration.map({
            $0.outputFormat == .webmAV1
                && $0.audioCodecIdentifier == "opus"
                && $0.audioSampleRate == 48_000
                && (1...2).contains($0.audioChannelCount)
                && $0.audioBitRate == nil
        }) ?? true else {
            throw AV1WebMExportError.encoderFailure("The frozen Opus configuration is invalid.")
        }
        let reader = try AVAssetReader(asset: asset)
        let channels: Int
        if let outputConfiguration {
            channels = outputConfiguration.audioChannelCount
        } else {
            channels = await av1AudioChannelCount(for: audioTracks.first)
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: settings)
        output.audioTimePitchAlgorithm = audioTimePitchAlgorithm(
            maxScaleDeviation: audioSegmentScaleSummary(audioTracks).maxScaleDeviation
        )
        if let sourceAudioMix = source.runtimeAudioMix {
            output.audioMix = sourceAudioMix
        } else {
            let mix = AVMutableAudioMix()
            mix.inputParameters = audioTracks.map { track in
                let parameters = AVMutableAudioMixInputParameters(track: track)
                parameters.setVolume(1, at: .zero)
                return parameters
            }
            output.audioMix = mix
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw AV1WebMExportError.encoderFailure("The continuous Opus reader is unavailable.")
        }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: .zero, duration: duration)
        guard reader.startReading() else {
            throw AV1WebMExportError.encoderFailure(
                reader.error?.localizedDescription ?? "The continuous Opus reader could not start."
            )
        }
        let encoder = try AV1WebMOpusEncoder(configuration: .audio(channels: Int32(channels)))
        let spool = try AV1WebMOpusPacketSpoolWriter(
            url: outputURL,
            channels: Int32(channels),
            sampleRate: 48_000,
            codecPrivate: encoder.codecPrivate
        )
        var pcmFrameCount = 0
        var fallbackTimestamp: Int64 = 0
        var lastProgressAt = ProcessInfo.processInfo.systemUptime
        do {
            while let sampleBuffer = output.copyNextSampleBuffer() {
                try Task.checkCancellation()
                guard let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                    throw AV1WebMExportError.encoderFailure("A continuous Opus PCM sample has no data buffer.")
                }
                let byteCount = CMBlockBufferGetDataLength(dataBuffer)
                let bytesPerFrame = channels * MemoryLayout<Int16>.size
                guard byteCount > 0, byteCount % bytesPerFrame == 0 else {
                    throw AV1WebMExportError.encoderFailure("A continuous Opus PCM sample has an invalid frame size.")
                }
                var pcm = Data(repeating: 0, count: byteCount)
                let copyStatus = pcm.withUnsafeMutableBytes { destination in
                    CMBlockBufferCopyDataBytes(
                        dataBuffer,
                        atOffset: 0,
                        dataLength: byteCount,
                        destination: destination.baseAddress!
                    )
                }
                guard copyStatus == kCMBlockBufferNoErr else {
                    throw AV1WebMExportError.encoderFailure("A continuous Opus PCM sample could not be copied.")
                }
                if gainDB != 0 {
                    try StreamingPCMUniformGain.apply(decibels: gainDB, toInterleavedS16LE: &pcm)
                }
                let samplePTS = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
                let timestamp = samplePTS.isFinite && samplePTS >= 0
                    ? Int64((samplePTS * 1_000_000_000).rounded())
                    : fallbackTimestamp
                let frameCount = byteCount / bytesPerFrame
                for packet in try encoder.append(
                    pcmS16LE: pcm,
                    frameCount: frameCount,
                    timestampNanoseconds: timestamp
                ) {
                    try spool.append(packet)
                }
                pcmFrameCount += frameCount
                fallbackTimestamp = timestamp + Int64((Double(frameCount) * 1_000_000_000 / 48_000).rounded())
                let now = ProcessInfo.processInfo.systemUptime
                if now - lastProgressAt >= 0.25 {
                    await reportProgress(min(0.99, max(0, samplePTS / max(duration.seconds, 0.001))))
                    lastProgressAt = now
                }
            }
            guard reader.status == .completed else {
                throw AV1WebMExportError.encoderFailure(
                    reader.error?.localizedDescription ?? "The continuous Opus reader did not complete."
                )
            }
            for packet in try encoder.finish() {
                try spool.append(packet)
            }
            try spool.finish()
            guard pcmFrameCount > 0,
                  FileManager.default.fileExists(atPath: outputURL.path) else {
                throw AV1WebMExportError.encoderFailure("The continuous Opus encoder produced no audio.")
            }
            await reportProgress(1)
            AutomationLogger.shared.log("background_burned_audio_committed", fields: [
                "route": .string("continuous_opus_packet_spool"),
                "pcm_frame_count": .int(pcmFrameCount),
                "sample_rate": .int(48_000),
                "channels": .int(channels),
                "output_bytes": .int(Int(((try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size]) as? NSNumber)?.int64Value ?? 0))
            ])
            return true
        } catch {
            reader.cancelReading()
            try? FileManager.default.removeItem(at: outputURL)
            if error is CancellationError {
                throw AV1WebMExportError.cancelled
            }
            throw error
        }
    }
#endif

    nonisolated static func renderContinuousAACAudio(
        source: BurnedSubtitleVideoExportSource,
        duration: CMTime,
        outputURL: URL,
        outputConfiguration: BackgroundBurnedExportOutputConfiguration? = nil,
        gainDB: Double = 0,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> Bool {
        let asset = try await source.loadAsset()
        let tracks = try await asset.load(.tracks)
        let audioTracks = tracks.filter { $0.mediaType == .audio }
        guard !audioTracks.isEmpty else { return false }
        guard outputConfiguration.map({
            $0.outputFormat != .webmAV1
                && $0.audioCodecIdentifier == "aac"
                && $0.audioSampleRate > 0
                && (1...2).contains($0.audioChannelCount)
                && ($0.audioBitRate ?? 0) > 0
        }) ?? true else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "The frozen AAC configuration is invalid."
            )
        }
        let reader = try AVAssetReader(asset: asset)
        let pcmOutput = AVAssetReaderAudioMixOutput(
            audioTracks: audioTracks,
            audioSettings: await lpcmReaderSettings(
                for: audioTracks,
                outputConfiguration: outputConfiguration
            )
        )
        pcmOutput.audioTimePitchAlgorithm = audioTimePitchAlgorithm(
            maxScaleDeviation: audioSegmentScaleSummary(audioTracks).maxScaleDeviation
        )
        if let sourceAudioMix = source.runtimeAudioMix {
            pcmOutput.audioMix = sourceAudioMix
        } else {
            let mix = AVMutableAudioMix()
            mix.inputParameters = audioTracks.map { track in
                let parameters = AVMutableAudioMixInputParameters(track: track)
                parameters.setVolume(1, at: .zero)
                return parameters
            }
            pcmOutput.audioMix = mix
        }
        pcmOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(pcmOutput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The continuous audio reader is unavailable.")
        }
        reader.add(pcmOutput)
        reader.timeRange = CMTimeRange(start: .zero, duration: duration)

        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: outputURL)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .m4a)
        let audioInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: await aacOutputSettings(
                for: audioTracks,
                outputConfiguration: outputConfiguration
            )
        )
        audioInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(audioInput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The continuous AAC writer is unavailable.")
        }
        writer.add(audioInput)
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

        var pendingSample: CMSampleBuffer?
        var appendedSamples = 0
        var lastProgressAt = ProcessInfo.processInfo.systemUptime
        var lastWorkAt = lastProgressAt
        var lastProgress = 0.0
        do {
            while true {
                try Task.checkCancellation()
                if writer.status == .failed || writer.status == .cancelled {
                    throw BurnedSubtitleVideoExportRenderError.exportFailed(
                        writer.error?.localizedDescription ?? unavailableReason
                    )
                }
                if pendingSample == nil {
                    pendingSample = pcmOutput.copyNextSampleBuffer()
                    if pendingSample == nil {
                        switch reader.status {
                        case .completed:
                            break
                        case .failed, .cancelled:
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                                reader.error?.localizedDescription ?? unavailableReason
                            )
                        default:
                            try await Task.sleep(nanoseconds: 100_000)
                            continue
                        }
                    }
                }
                guard let sample = pendingSample else { break }
                if audioInput.isReadyForMoreMediaData {
                    let sampleToAppend = gainDB == 0 ? sample : try sampleBufferByApplyingUniformGain(sample, decibels: gainDB)
                    guard audioInput.append(sampleToAppend) else {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed(
                            writer.error?.localizedDescription ?? "The continuous AAC sample could not be appended."
                        )
                    }
                    appendedSamples += CMSampleBufferGetNumSamples(sample)
                    pendingSample = nil
                    lastWorkAt = ProcessInfo.processInfo.systemUptime
                    let timestamp = CMSampleBufferGetPresentationTimeStamp(sample)
                    let progress = min(
                        0.99,
                        max(0, FrameTimeQuantizer.seconds(from: timestamp)
                            / max(FrameTimeQuantizer.seconds(from: duration), 0.001))
                    )
                    let now = ProcessInfo.processInfo.systemUptime
                    if progress - lastProgress >= 0.005 || now - lastProgressAt >= 0.25 {
                        await reportProgress(progress)
                        lastProgress = progress
                        lastProgressAt = now
                    }
                } else {
                    guard ProcessInfo.processInfo.systemUptime - lastWorkAt < writerStallCeilingSeconds else {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed("The continuous AAC writer stalled.")
                    }
                    try await Task.sleep(nanoseconds: 100_000)
                }
            }
            guard appendedSamples > 0 else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed("The source audio produced no samples.")
            }
            audioInput.markAsFinished()
            writer.endSession(atSourceTime: duration)
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                writer.finishWriting { continuation.resume() }
            }
            guard writer.status == .completed, outputFileIsUsable(outputURL) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    writer.error?.localizedDescription ?? unavailableReason
                )
            }
            await reportProgress(1)
            AutomationLogger.shared.log("background_burned_audio_committed", fields: [
                "route": .string("continuous_aac"),
                "pcm_sample_count": .int(appendedSamples),
                "duration_seconds": .double(FrameTimeQuantizer.seconds(from: duration)),
                "output_bytes": .int(Int(((try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size]) as? NSNumber)?.int64Value ?? 0))
            ])
            return true
        } catch {
            let audioError = error as NSError
            AutomationLogger.shared.log("background_burned_audio_failed", fields: [
                "route": .string("continuous_aac"),
                "reader_status": .int(reader.status.rawValue),
                "writer_status": .int(writer.status.rawValue),
                "writer_error": .string(writer.error?.localizedDescription ?? "none"),
                "error_domain": .string(audioError.domain),
                "error_code": .int(audioError.code),
                "error": .string(audioError.localizedDescription),
                "output_exists": .bool(FileManager.default.fileExists(atPath: outputURL.path)),
                "pcm_sample_count": .int(appendedSamples),
                "duration_seconds": .double(FrameTimeQuantizer.seconds(from: duration))
            ])
            reader.cancelReading()
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: outputURL)
            if error is CancellationError {
                throw BurnedSubtitleVideoExportRenderError.cancelled
            }
            throw error
        }
    }

    private nonisolated static func sampleBufferByApplyingUniformGain(
        _ sampleBuffer: CMSampleBuffer,
        decibels: Double
    ) throws -> CMSampleBuffer {
        guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            throw StreamingLoudnessError.invalidPCM
        }
        let byteCount = CMBlockBufferGetDataLength(block)
        guard byteCount > 0, byteCount.isMultiple(of: MemoryLayout<Int16>.size),
              CMBlockBufferAssureBlockMemory(block) == kCMBlockBufferNoErr else {
            throw StreamingLoudnessError.invalidPCM
        }
        var pcm = Data(repeating: 0, count: byteCount)
        let copyStatus = pcm.withUnsafeMutableBytes { destination in
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: byteCount, destination: destination.baseAddress!)
        }
        guard copyStatus == kCMBlockBufferNoErr else { throw StreamingLoudnessError.invalidPCM }
        try StreamingPCMUniformGain.apply(decibels: decibels, toInterleavedS16LE: &pcm)
        let replaceStatus = pcm.withUnsafeBytes { bytes in
            CMBlockBufferReplaceDataBytes(
                with: bytes.baseAddress!,
                blockBuffer: block,
                offsetIntoDestination: 0,
                dataLength: byteCount
            )
        }
        guard replaceStatus == kCMBlockBufferNoErr else { throw StreamingLoudnessError.invalidPCM }
        return sampleBuffer
    }

    nonisolated static func assembleMP4OrMOV(
        chunks: [(url: URL, range: BackgroundBurnedExportFrameRange)],
        audioURL: URL?,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        fps: Double,
        totalFrameCount: Int,
        outputURL: URL,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws {
        guard !chunks.isEmpty, totalFrameCount > 0 else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("No completed video chunks are available for assembly.")
        }
        let sortedChunks = chunks.sorted { $0.range.startFrame < $1.range.startFrame }
        var nextFrame = 0
        var firstVideoFormat: CMFormatDescription?
        var videoSpecifications: [(asset: AVURLAsset, track: AVAssetTrack, offset: CMTime)] = []
        for chunk in sortedChunks {
            guard chunk.range.startFrame == nextFrame,
                  chunk.range.frameCount > 0 else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed("Video chunks are not contiguous.")
            }
            let asset = AVURLAsset(url: chunk.url)
            let tracks = try await asset.load(.tracks)
            guard let track = tracks.first(where: { $0.mediaType == .video }),
                  let format = (try await track.load(.formatDescriptions)).first else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed("A completed video chunk has no video format.")
            }
            if let firstVideoFormat {
                guard CMFormatDescriptionEqual(
                    firstVideoFormat,
                    otherFormatDescription: format
                ) else {
                    throw BurnedSubtitleVideoExportRenderError.exportFailed("Video chunk codec formats do not match.")
                }
            } else {
                firstVideoFormat = format
            }
            videoSpecifications.append((asset, track, FrameTimeQuantizer.cmTime(for: chunk.range.startFrame, fps: fps)))
            nextFrame = chunk.range.endFrame
        }
        guard nextFrame == totalFrameCount, let firstVideoFormat else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The completed video chunks do not cover the output timeline.")
        }

        var audioSpecification: (asset: AVURLAsset, track: AVAssetTrack, format: CMFormatDescription)?
        if let audioURL {
            let asset = AVURLAsset(url: audioURL)
            let tracks = try await asset.load(.tracks)
            if let track = tracks.first(where: { $0.mediaType == .audio }),
               let format = (try await track.load(.formatDescriptions)).first {
                audioSpecification = (asset, track, format)
            }
        }

        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: outputURL)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: SubtitleExportFileNaming.fileType(for: outputFormat))
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: nil,
            sourceFormatHint: firstVideoFormat
        )
        videoInput.expectsMediaDataInRealTime = false
        videoInput.mediaTimeScale = FrameTimeQuantizer.rate(for: fps).numerator
        guard writer.canAdd(videoInput) else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("The assembled video track is unsupported.")
        }
        writer.add(videoInput)
        var audioInput: AVAssetWriterInput?
        if let audioSpecification {
            let input = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: nil,
                sourceFormatHint: audioSpecification.format
            )
            input.expectsMediaDataInRealTime = false
            guard writer.canAdd(input) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed("The assembled audio track is unsupported.")
            }
            writer.add(input)
            audioInput = input
        }

        let audioReader: AVAssetReader?
        let audioOutput: AVAssetReaderTrackOutput?
        if let audioSpecification {
            let reader = try AVAssetReader(asset: audioSpecification.asset)
            let output = AVAssetReaderTrackOutput(track: audioSpecification.track, outputSettings: nil)
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed("The continuous audio reader could not be configured.")
            }
            reader.add(output)
            audioReader = reader
            audioOutput = output
        } else {
            audioReader = nil
            audioOutput = nil
        }
        guard writer.startWriting() else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(writer.error?.localizedDescription ?? unavailableReason)
        }
        if let audioReader, !audioReader.startReading() {
            writer.cancelWriting()
            throw BurnedSubtitleVideoExportRenderError.exportFailed(audioReader.error?.localizedDescription ?? unavailableReason)
        }
        writer.startSession(atSourceTime: .zero)

        var videoReaderIndex = 0
        var currentVideoReader: AVAssetReader?
        var currentVideoOutput: AVAssetReaderTrackOutput?
        var currentVideoEmptySampleCount = 0
        var videoSample: CMSampleBuffer?
        var audioSample: CMSampleBuffer?
        var videoFinished = false
        var audioFinished = audioOutput == nil
        var appendedVideoFrames = 0
        var appendedAudioSamples = 0
        var lastWorkAt = ProcessInfo.processInfo.systemUptime
        do {
            while !videoFinished || !audioFinished {
                try Task.checkCancellation()
                if writer.status == .failed || writer.status == .cancelled {
                    throw BurnedSubtitleVideoExportRenderError.exportFailed(writer.error?.localizedDescription ?? unavailableReason)
                }
                if videoSample == nil, !videoFinished {
                    while videoReaderIndex < videoSpecifications.count {
                        if currentVideoReader == nil {
                            let specification = videoSpecifications[videoReaderIndex]
                            let reader = try AVAssetReader(asset: specification.asset)
                            let output = AVAssetReaderTrackOutput(track: specification.track, outputSettings: nil)
                            output.alwaysCopiesSampleData = false
                            guard reader.canAdd(output) else {
                                throw BurnedSubtitleVideoExportRenderError.exportFailed("A video chunk reader could not be configured.")
                            }
                            reader.add(output)
                            guard reader.startReading() else {
                                throw BurnedSubtitleVideoExportRenderError.exportFailed(reader.error?.localizedDescription ?? unavailableReason)
                            }
                            currentVideoReader = reader
                            currentVideoOutput = output
                            currentVideoEmptySampleCount = 0
                        }
                        guard let reader = currentVideoReader,
                              let output = currentVideoOutput else {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed("A video chunk reader was not initialized.")
                        }
                        if let sample = output.copyNextSampleBuffer() {
                            guard CMSampleBufferGetNumSamples(sample) > 0 else {
                                currentVideoEmptySampleCount += 1
                                continue
                            }
                            videoSample = try sampleBufferByAddingOffset(
                                sample,
                                offset: videoSpecifications[videoReaderIndex].offset,
                                fallbackDuration: FrameTimeQuantizer.cmTime(for: 1, fps: fps)
                            )
                            break
                        }
                        if reader.status == .failed || reader.status == .cancelled {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(reader.error?.localizedDescription ?? unavailableReason)
                        }
                        if reader.status == .completed {
                            let range = sortedChunks[videoReaderIndex].range
                            AutomationLogger.shared.log("background_burned_chunk_reader_completed", fields: [
                                "frame_range": .string("\(range.startFrame)-\(range.endFrame)"),
                                "empty_sample_count": .int(currentVideoEmptySampleCount),
                                "reader_status": .int(reader.status.rawValue)
                            ])
                            videoReaderIndex += 1
                            currentVideoReader = nil
                            currentVideoOutput = nil
                            continue
                        }
                        break
                    }
                    if videoReaderIndex >= videoSpecifications.count, videoSample == nil {
                        videoFinished = true
                        videoInput.markAsFinished()
                    }
                }
                if audioSample == nil, !audioFinished, let audioOutput {
                    audioSample = audioOutput.copyNextSampleBuffer()
                    if audioSample == nil, let audioReader {
                        if audioReader.status == .failed || audioReader.status == .cancelled {
                            throw BurnedSubtitleVideoExportRenderError.exportFailed(audioReader.error?.localizedDescription ?? unavailableReason)
                        }
                        if audioReader.status == .completed {
                            audioFinished = true
                            audioInput?.markAsFinished()
                        }
                    }
                }
                var didWork = false
                if let sample = videoSample, videoInput.isReadyForMoreMediaData {
                    guard videoInput.append(sample) else {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed(writer.error?.localizedDescription ?? unavailableReason)
                    }
                    appendedVideoFrames += CMSampleBufferGetNumSamples(sample)
                    videoSample = nil
                    didWork = true
                }
                if let sample = audioSample, let audioInput, audioInput.isReadyForMoreMediaData {
                    guard audioInput.append(sample) else {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed(writer.error?.localizedDescription ?? unavailableReason)
                    }
                    appendedAudioSamples += CMSampleBufferGetNumSamples(sample)
                    audioSample = nil
                    didWork = true
                }
                if didWork {
                    lastWorkAt = ProcessInfo.processInfo.systemUptime
                    await reportProgress(min(0.99, Double(appendedVideoFrames) / Double(totalFrameCount)))
                } else {
                    guard ProcessInfo.processInfo.systemUptime - lastWorkAt < writerStallCeilingSeconds else {
                        throw BurnedSubtitleVideoExportRenderError.exportFailed("The final container writer stalled.")
                    }
                    try await Task.sleep(nanoseconds: 100_000)
                }
            }
            guard appendedVideoFrames == totalFrameCount,
                  audioInput == nil || appendedAudioSamples > 0 else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed("The final container has an incomplete media track.")
            }
            let duration = FrameTimeQuantizer.cmTime(for: totalFrameCount, fps: fps)
            writer.endSession(atSourceTime: duration)
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                writer.finishWriting { continuation.resume() }
            }
            guard writer.status == .completed, outputFileIsUsable(outputURL) else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(writer.error?.localizedDescription ?? unavailableReason)
            }
            await reportProgress(1)
            AutomationLogger.shared.log("background_burned_output_assembled", fields: [
                "format": .string(outputFormat.rawValue),
                "video_frame_count": .int(appendedVideoFrames),
                "audio_sample_count": .int(appendedAudioSamples),
                "chunk_count": .int(sortedChunks.count),
                "duration_seconds": .double(FrameTimeQuantizer.seconds(from: duration))
            ])
        } catch {
            currentVideoReader?.cancelReading()
            audioReader?.cancelReading()
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: outputURL)
            if error is CancellationError {
                throw BurnedSubtitleVideoExportRenderError.cancelled
            }
            throw error
        }
    }

    private nonisolated static func sampleBufferByAddingOffset(
        _ sampleBuffer: CMSampleBuffer,
        offset: CMTime,
        fallbackDuration: CMTime
    ) throws -> CMSampleBuffer {
        var timingCount = 0
        let sizingStatus = CMSampleBufferGetSampleTimingInfoArray(
            sampleBuffer,
            entryCount: 0,
            arrayToFill: nil,
            entriesNeededOut: &timingCount
        )
        guard sizingStatus == noErr
                || sizingStatus == kCMSampleBufferError_ArrayTooSmall
                || sizingStatus == kCMSampleBufferError_BufferHasNoSampleTimingInfo else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed(
                "Compressed sample timing could not be sized (status \(sizingStatus))."
            )
        }
        if timingCount == 0 {
            let sampleCount = CMSampleBufferGetNumSamples(sampleBuffer)
            let presentation = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            let sampleDuration = CMSampleBufferGetDuration(sampleBuffer)
            let decode = CMSampleBufferGetDecodeTimeStamp(sampleBuffer)
            guard sampleCount == 1,
                  presentation.isValid, presentation.isNumeric,
                  fallbackDuration.isValid, fallbackDuration.isNumeric, fallbackDuration > .zero else {
                AutomationLogger.shared.log("background_burned_assembly_missing_timing", fields: [
                    "sample_count": .int(sampleCount),
                    "sizing_status": .int(Int(sizingStatus)),
                    "pts_seconds": .double(presentation.seconds),
                    "duration_seconds": .double(sampleDuration.seconds),
                    "dts_seconds": .double(decode.seconds)
                ])
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "Compressed sample has no usable timing (samples=\(sampleCount), status=\(sizingStatus), "
                        + "pts=\(presentation.seconds), duration=\(sampleDuration.seconds), dts=\(decode.seconds))."
                )
            }
            let duration = sampleDuration.isValid && sampleDuration.isNumeric && sampleDuration > .zero
                ? sampleDuration
                : fallbackDuration
            let timing = CMSampleTimingInfo(
                duration: duration,
                presentationTimeStamp: CMTimeAdd(presentation, offset),
                decodeTimeStamp: decode.isValid && decode.isNumeric ? CMTimeAdd(decode, offset) : .invalid
            )
            var adjustedSample: CMSampleBuffer?
            let copyStatus = withUnsafePointer(to: timing) { timingPointer in
                CMSampleBufferCreateCopyWithNewTiming(
                    allocator: kCFAllocatorDefault,
                    sampleBuffer: sampleBuffer,
                    sampleTimingEntryCount: 1,
                    sampleTimingArray: timingPointer,
                    sampleBufferOut: &adjustedSample
                )
            }
            guard copyStatus == noErr, let adjustedSample else {
                throw BurnedSubtitleVideoExportRenderError.exportFailed(
                    "Compressed sample timestamps could not be reconstructed (status \(copyStatus))."
                )
            }
            return adjustedSample
        }
        var timings = Array(
            repeating: CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .invalid, decodeTimeStamp: .invalid),
            count: timingCount
        )
        let readStatus = timings.withUnsafeMutableBufferPointer { buffer in
            CMSampleBufferGetSampleTimingInfoArray(
                sampleBuffer,
                entryCount: timingCount,
                arrayToFill: buffer.baseAddress,
                entriesNeededOut: &timingCount
            )
        }
        guard readStatus == noErr else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("Compressed sample timing could not be read.")
        }
        for index in timings.indices {
            if timings[index].presentationTimeStamp.isValid,
               timings[index].presentationTimeStamp.isNumeric {
                timings[index].presentationTimeStamp = CMTimeAdd(timings[index].presentationTimeStamp, offset)
            }
            if timings[index].decodeTimeStamp.isValid,
               timings[index].decodeTimeStamp.isNumeric {
                timings[index].decodeTimeStamp = CMTimeAdd(timings[index].decodeTimeStamp, offset)
            }
        }
        var adjusted: CMSampleBuffer?
        let copyStatus = timings.withUnsafeBufferPointer { buffer in
            CMSampleBufferCreateCopyWithNewTiming(
                allocator: kCFAllocatorDefault,
                sampleBuffer: sampleBuffer,
                sampleTimingEntryCount: timings.count,
                sampleTimingArray: buffer.baseAddress,
                sampleBufferOut: &adjusted
            )
        }
        guard copyStatus == noErr, let adjusted else {
            throw BurnedSubtitleVideoExportRenderError.exportFailed("Compressed sample timestamps could not be rebased.")
        }
        return adjusted
    }

    private nonisolated static func pumpAudio(
        input: AVAssetWriterInput?,
        output: AVAssetReaderOutput?,
        reader: AVAssetReader,
        videoReader: AVAssetReader,
        writer: AVAssetWriter,
        stageAccumulator: BurnedSubtitleVideoStageAccumulator,
        ptsRecorder: BurnedSubtitlePTSRecorder,
        timingTrace: BurnedSubtitleExportTimingTrace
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
                            videoReader.cancelReading()
                            reader.cancelReading()
                            completion.fail(
                                BurnedSubtitleVideoExportRenderError.exportFailed(
                                    writer.error?.localizedDescription ?? unavailableReason
                                )
                            )
                            return
                        }
                        if reader.status == .failed || reader.status == .cancelled {
                            videoReader.cancelReading()
                            writer.cancelWriting()
                            completion.fail(
                                BurnedSubtitleVideoExportRenderError.exportFailed(
                                    reader.error?.localizedDescription ?? unavailableReason
                                )
                            )
                            return
                        }
                        guard let sample = autoreleasepool(invoking: { output.copyNextSampleBuffer() }) else {
                            guard reader.status == .completed else {
                                videoReader.cancelReading()
                                writer.cancelWriting()
                                completion.fail(BurnedSubtitleVideoExportRenderError.exportFailed(
                                    reader.error?.localizedDescription ?? unavailableReason
                                ))
                                return
                            }
                            input.markAsFinished()
                            completion.succeed()
                            return
                        }
                        let audioCopyStartedAt = ProcessInfo.processInfo.systemUptime
                        let audioPresentationDuration = CMSampleBufferGetDuration(sample)
                        if let fmt = CMSampleBufferGetFormatDescription(sample),
                           let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fmt) {
                            ptsRecorder.recordAudioReaderSampleRate(asbd.pointee.mSampleRate)
                        }
                        ptsRecorder.recordAudio(
                            FrameTimeQuantizer.seconds(
                                from: CMSampleBufferGetPresentationTimeStamp(sample)
                            ),
                            duration: audioPresentationDuration.isValid
                                ? FrameTimeQuantizer.seconds(from: audioPresentationDuration)
                                : 0
                        )
                        timingTrace.record("reader_audio", sample: sample)
                        guard input.append(sample) else {
                            videoReader.cancelReading()
                            reader.cancelReading()
                            writer.cancelWriting()
                            completion.fail(
                                BurnedSubtitleVideoExportRenderError.exportFailed(
                                    writer.error?.localizedDescription ?? unavailableReason
                                )
                            )
                            return
                        }
                        timingTrace.record("writer_audio_append", sample: sample)
                        stageAccumulator.add("audio_copy", startedAt: audioCopyStartedAt)
                    }
                }
            }
        } onCancel: {
            videoReader.cancelReading()
            reader.cancelReading()
            writer.cancelWriting()
            completion.fail(BurnedSubtitleVideoExportRenderError.cancelled)
        }
    }

    private nonisolated static func makeCues(
        from subtitles: [SubtitleSegment],
        settings: SubtitleStyleSettings,
        fps: Double,
        duration: TimeInterval,
        renderResources: SubtitleVideoExportRenderResources? = nil
    ) -> [Cue] {
        let rawCues = subtitles
            .enumerated()
            .filter { !$0.element.isGap }
            .compactMap { ordinal, segment -> (ordinal: Int, renderedCue: SubtitleVideoExportRenderedCue)? in
                let renderedCue = SubtitleVideoExportRenderer.renderedCue(
                    for: segment,
                    settings: settings,
                    renderResources: renderResources
                )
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
        /// TXTDCR1205: decoration drawn under every subtitle layer. nil when
        /// the project has none, which leaves this timeline as it was.
        private let decorOverlay: DecorExportOverlay?

        private let signatures: [String]
        private let renderedCues: [SubtitleVideoExportRenderedCue]
        private let segments: [SubtitleSegment]?
        private let settings: SubtitleStyleSettings?
        private let renderResources: SubtitleVideoExportRenderResources?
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
        private var lastKey: (cue: String, frame: CGRect, opacity: Double, signature: String)?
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
            renderResources: SubtitleVideoExportRenderResources? = nil,
            renderer: SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer,
            placement: CGAffineTransform? = nil,
            renderSize: CGSize,
            canvasSettings: VideoCanvasDisplaySettings = .default,
            compositionPlan: ExportOverlayCompositionPlan? = nil,
            decorOverlay: DecorExportOverlay? = nil,
            capacity: Int
        ) {
            self.decorOverlay = decorOverlay
            self.startTimes = startTimes
            self.endTimes = endTimes
            self.startFrames = startFrames
            self.endFramesExclusive = endFramesExclusive
            self.fps = fps
            self.signatures = signatures
            self.renderedCues = renderedCues
            self.segments = segments
            self.settings = settings
            self.renderResources = renderResources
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
            var result: CIImage? = decorOverlay?.overlay(atFrame: frame)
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
                    fps: fps,
                    renderResources: renderResources
                )
            } else {
                renderedCue = renderedCues[index]
            }
            let layerFrame = layer?.canvasFrame ?? renderRect
            let opacity = layer?.opacity ?? 1
            lock.lock()
            let signature: String
            if let lastKey, lastKey.frame == layerFrame, lastKey.opacity == opacity,
               lastKey.cue == renderedCue.renderSignature {
                signature = lastKey.signature
            } else {
                signature = [
                    renderedCue.renderSignature,
                    String(format: "%.3f,%.3f,%.3f,%.3f", layerFrame.minX, layerFrame.minY, layerFrame.width, layerFrame.height),
                    String(format: "%.4f", opacity)
                ].joined(separator: "|")
                lastKey = (renderedCue.renderSignature, layerFrame, opacity, signature)
            }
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
        settings: SubtitleStyleSettings,
        renderResources: SubtitleVideoExportRenderResources?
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
            presentationReferenceWidth: plan.presentationReferenceWidth,
            renderResources: renderResources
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
            renderResources: renderResources,
            renderer: overlayRenderer,
            renderSize: renderSize,
            canvasSettings: plan.canvasSettings,
            compositionPlan: compositionPlan,
            decorOverlay: DecorExportOverlay.make(
                data: renderResources?.decorData, fps: plan.fps, renderSize: renderSize),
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
    nonisolated static func transformedSourceFrame(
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

        // CANVENC1201: scale into the destination size first, then move to
        // its origin. Translating first scaled the letterbox offset too, so a
        // fit or fill picture on a canvas of another aspect sat off-centre.
        let baseTransform = CGAffineTransform(
            scaleX: destination.width / sourceSize.width,
            y: destination.height / sourceSize.height
        ).concatenating(
            CGAffineTransform(
                translationX: destination.minX,
                y: destination.minY
            )
        )
        let adjustedTransform: CGAffineTransform
        if settings.appliesCustomSourceTransform {
            let center = CGPoint(x: target.midX, y: target.midY)
            // CANVENC1201: the stored canvas fraction in render pixels, the
            // same conversion the preview uses. Core Image's origin is the
            // bottom-left, so the canvas's +Y (down) becomes -Y here.
            let offset = VideoCanvasDisplayLayout.positionOffset(
                settings: settings,
                frameSize: renderSize
            )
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
                    translationX: center.x + offset.x,
                    y: center.y - offset.y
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

    /// Maps a sensor-oriented reader frame into display orientation. Core
    /// Image is bottom-left based and `preferredTransform` is top-left based,
    /// so the track transform is wrapped in a vertical flip on each side.
    nonisolated static func displayOrientationImageTransform(
        sourceExtent: CGRect,
        preferredTransform: CGAffineTransform
    ) -> CGAffineTransform {
        let displaySize = normalizedRenderSize(
            naturalSize: sourceExtent.size,
            preferredTransform: preferredTransform
        )
        let imageToVideoSpace = CGAffineTransform(
            a: 1, b: 0, c: 0, d: -1,
            tx: -sourceExtent.minX, ty: sourceExtent.maxY
        )
        let videoToImageSpace = CGAffineTransform(
            a: 1, b: 0, c: 0, d: -1,
            tx: 0, ty: displaySize.height
        )
        return imageToVideoSpace
            .concatenating(normalizedVideoTransform(
                naturalSize: sourceExtent.size,
                preferredTransform: preferredTransform
            ))
            .concatenating(videoToImageSpace)
    }

    /// An identity transform returns the frame untouched, so an upright source
    /// renders exactly as it did before.
    nonisolated static func displayOrientedSourceFrame(
        _ source: CIImage,
        preferredTransform: CGAffineTransform
    ) -> CIImage {
        let extent = source.extent
        guard !preferredTransform.isIdentity,
              !extent.isInfinite, extent.width > 0, extent.height > 0 else {
            return source
        }
        return source.transformed(by: displayOrientationImageTransform(
            sourceExtent: extent,
            preferredTransform: preferredTransform
        ))
    }

    /// Places reader frames on the output frame grid: every grid slot takes the
    /// source frame whose timestamp is nearest, so a gap repeats a frame and a
    /// burst drops one. A source that is already on the grid passes through one
    /// frame per slot with `keepsSourceTiming` set.
    nonisolated struct SourceFrameGridResampler<Sample> {
        nonisolated struct Input {
            let sample: Sample
            let presentationSeconds: TimeInterval
            let durationSeconds: TimeInterval
        }

        nonisolated struct Output {
            let sample: Sample
            /// Slot index relative to `startFrame`.
            let gridFrame: Int
            let keepsSourceTiming: Bool
        }

        /// Covers a 1/600 s container rounding of an on-grid timestamp.
        static var onGridToleranceSeconds: TimeInterval { 0.001 }

        let startFrame: Int
        let frameCount: Int
        let fps: Double
        private var held: Input?
        private var heldWasEmitted = false
        private var lookahead: Input?
        private var sourceEnded = false
        private var nextGridFrame = 0

        init(startFrame: Int, frameCount: Int, fps: Double) {
            self.startFrame = startFrame
            self.frameCount = frameCount
            self.fps = fps
        }

        /// Returns the frame for the next grid slot, or `nil` once every slot
        /// is filled (after draining the source) or the source is empty.
        mutating func next(read: () -> Input?) -> Output? {
            while nextGridFrame < frameCount {
                if held == nil {
                    guard !sourceEnded, let first = read() else {
                        sourceEnded = true
                        return nil
                    }
                    held = first
                    heldWasEmitted = false
                }
                if lookahead == nil, !sourceEnded {
                    if let upcoming = read() {
                        lookahead = upcoming
                    } else {
                        sourceEnded = true
                    }
                }
                guard let current = held else { return nil }
                let gridSeconds = FrameTimeQuantizer.time(for: startFrame + nextGridFrame, fps: fps)
                if let upcoming = lookahead,
                   gridSeconds - current.presentationSeconds
                    > upcoming.presentationSeconds - gridSeconds {
                    held = upcoming
                    heldWasEmitted = false
                    lookahead = nil
                    continue
                }
                let slotSeconds = FrameTimeQuantizer.time(
                    for: startFrame + nextGridFrame + 1,
                    fps: fps
                ) - gridSeconds
                let output = Output(
                    sample: current.sample,
                    gridFrame: nextGridFrame,
                    keepsSourceTiming: !heldWasEmitted
                        && abs(current.presentationSeconds - gridSeconds)
                            <= Self.onGridToleranceSeconds
                        && abs(current.durationSeconds - slotSeconds)
                            <= Self.onGridToleranceSeconds
                )
                heldWasEmitted = true
                nextGridFrame += 1
                return output
            }
            while !sourceEnded {
                if read() == nil { sourceEnded = true }
            }
            held = nil
            lookahead = nil
            return nil
        }
    }

    nonisolated static func gridResamplerInput(
        _ sampleBuffer: CMSampleBuffer,
        fps: Double
    ) -> SourceFrameGridResampler<CMSampleBuffer>.Input {
        SourceFrameGridResampler<CMSampleBuffer>.Input(
            sample: sampleBuffer,
            presentationSeconds: CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds,
            durationSeconds: BurnedSubtitleExportTimingTrace.videoDuration(
                CMSampleBufferGetDuration(sampleBuffer),
                fps: fps
            ).seconds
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
}
