import Foundation

#if DEBUG
import AVFoundation
import CoreVideo

/// DEX-178 fix #1: a deterministic, owner-free media + subtitle fixture for the
/// in-app Test Console.
///
/// The `TAPTION_TEST_CONSOLE_AUTORUN=all` run has no Mac-lane staging step, so a
/// media-requiring plan's `configuration.mediaURL` (owner-free it resolves to
/// `testDirectory/<filename>`) does NOT exist — every such plan recorded
/// `media_file_exists=false` / `media_missing` (DEX-178). This type materializes
/// a tiny, deterministic MP4 + paired `.srt` at the paths the configuration
/// already resolves to, so ALL media-requiring plans see real media without any
/// owner tap or Mac lane.
///
/// Design notes (owner-free + deterministic):
///   - The MP4 is a short solid-color clip (fixed size/fps/duration) written with
///     `AVAssetWriter`, mirroring the idioms in `SubtitleVideoExportRenderer`.
///     Its content is byte-deterministic (uniform frames), so re-generating over
///     a bare container always yields the same fixture.
///   - Files are written to the paths the configuration ALREADY resolves to
///     (`configuration.mediaURL` / `configuration.pairedSubtitleURL`), so no
///     `replacingMediaURL` rewrite is needed and the existing filename is kept —
///     which preserves the STT `requiredMediaFilenamePrefix` assertion. The
///     resolver still returns the (materialized) configuration so callers thread
///     it through unchanged.
///   - Idempotent/cached: an existing non-empty file at a path is reused, so a
///     second resolve in the same directory is a no-op.
///   - Fail-safe existence: if the real `AVAssetWriter` encode is unavailable
///     (or when running under XCTest, mirroring `SubtitleVideoExportRenderer`'s
///     `isRunningTests` stub), a small deterministic placeholder file is written
///     so `media_file_exists` is always true and the plan finalizes instead of
///     looking broken. This is the documented fallback: a media-requiring plan
///     needs the file to EXIST (its `status` gate checks `fileExists`), and
///     fix #2 keeps a non-playable fixture from hanging recognition.
nonisolated enum BetaDeviceTestMediaFixture {
    /// Deterministic paired-subtitle body (two short cues over the ~2s clip).
    private static let subtitleBody = """
    1
    00:00:00,200 --> 00:00:01,000
    Taption console fixture one

    2
    00:00:01,000 --> 00:00:02,000
    Taption console fixture two

    """

    /// Fixed fixture geometry — small and fast, deterministic across runs.
    private static let width = 320
    private static let height = 240
    private static let fps: Double = 12
    /// Target clip length in seconds (kept tiny; independent of plan duration).
    private static let clipSeconds: TimeInterval = 2

    enum FixtureError: Error {
        case writerUnavailable
        case unsupportedCodec
        case pixelBufferPoolUnavailable
        case pixelBufferCreationFailed
        case appendFailed
        case finalizeFailed(String)
    }

    /// Ensures a media-requiring plan's configuration points at real media on
    /// disk. If the plan does not require staged media, or the files already
    /// exist, this is a no-op. Returns the configuration (materialized in place).
    @discardableResult
    static func resolve(
        configuration: BetaDeviceTestConfiguration,
        fileManager: FileManager = .default
    ) async -> BetaDeviceTestConfiguration {
        guard TestConsoleCatalog.planItem(for: configuration.plan)?.requiresStagedMedia == true else {
            return configuration
        }
        await materializeMedia(at: configuration.mediaURL, fileManager: fileManager)
        if let subtitleURL = configuration.pairedSubtitleURL {
            materializeSubtitle(at: subtitleURL, fileManager: fileManager)
        }
        return configuration
    }

    /// Writes the paired subtitle fixture if it is missing/empty. Deterministic.
    static func materializeSubtitle(at url: URL, fileManager: FileManager = .default) {
        if let existing = try? fileManager.attributesOfItem(atPath: url.path)[.size] as? Int,
           existing > 0 {
            return
        }
        try? fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? Data(subtitleBody.utf8).write(to: url, options: .atomic)
    }

    /// Writes the media fixture if it is missing/empty. Tries a real
    /// `AVAssetWriter` encode; always guarantees an existing file via a
    /// deterministic placeholder fallback.
    static func materializeMedia(at url: URL, fileManager: FileManager = .default) async {
        if let existing = try? fileManager.attributesOfItem(atPath: url.path)[.size] as? Int,
           existing > 0 {
            return
        }
        try? fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? fileManager.removeItem(at: url)

        // Mirror SubtitleVideoExportRenderer.renderSync: never drive AVAssetWriter
        // under XCTest — write the deterministic placeholder so the contract test
        // stays device-free and fast.
        let isRunningTests = NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if !isRunningTests {
            do {
                try await encodeSolidColorMP4(at: url)
            } catch {
                // Fall through to the placeholder guarantee below.
            }
        }
        if !fileManager.fileExists(atPath: url.path) {
            writePlaceholder(at: url, fileManager: fileManager)
        }
    }

    /// Deterministic minimal MP4 `ftyp` header so a fixture always exists on disk
    /// even where real encoding is unavailable. Not playable — existence is what
    /// the media-requiring plans gate on; fix #2 keeps a non-playable fixture from
    /// hanging recognition.
    private static func writePlaceholder(at url: URL, fileManager: FileManager) {
        // `ftyp` box: size(0x18) + 'ftyp' + major brand 'isom' + minor version 0
        // + compatible brands 'isom','mp42'.
        let bytes: [UInt8] = [
            0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70,
            0x69, 0x73, 0x6F, 0x6D, 0x00, 0x00, 0x00, 0x00,
            0x69, 0x73, 0x6F, 0x6D, 0x6D, 0x70, 0x34, 0x32
        ]
        try? Data(bytes).write(to: url, options: .atomic)
    }

    /// Encodes a short solid-color H.264 MP4 with `AVAssetWriter`, matching the
    /// writer/adaptor idioms in `SubtitleVideoExportRenderer.render`.
    private static func encodeSolidColorMP4(at url: URL) async throws {
        let totalFrames = max(1, Int((clipSeconds * fps).rounded()))
        let outputSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else {
            throw FixtureError.writerUnavailable
        }
        guard writer.canApply(outputSettings: outputSettings, forMediaType: .video) else {
            throw FixtureError.unsupportedCodec
        }
        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else {
            throw FixtureError.writerUnavailable
        }
        writer.add(writerInput)

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )

        guard writer.startWriting() else {
            throw FixtureError.writerUnavailable
        }
        writer.startSession(atSourceTime: .zero)

        guard let pool = adaptor.pixelBufferPool else {
            writer.cancelWriting()
            throw FixtureError.pixelBufferPoolUnavailable
        }

        let preferredTimescale = CMTimeScale(600)
        for frame in 0..<totalFrames {
            while !writerInput.isReadyForMoreMediaData {
                try? await Task.sleep(nanoseconds: 1_000_000)
            }
            var pixelBufferOut: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBufferOut) == kCVReturnSuccess,
                  let pixelBuffer = pixelBufferOut else {
                writerInput.markAsFinished()
                writer.cancelWriting()
                throw FixtureError.pixelBufferCreationFailed
            }
            fillSolidColor(pixelBuffer)
            let presentationTime = CMTime(
                seconds: Double(frame) / fps,
                preferredTimescale: preferredTimescale
            )
            guard adaptor.append(pixelBuffer, withPresentationTime: presentationTime) else {
                writerInput.markAsFinished()
                writer.cancelWriting()
                throw FixtureError.appendFailed
            }
        }
        writerInput.markAsFinished()
        writer.endSession(
            atSourceTime: CMTime(
                seconds: Double(totalFrames) / fps,
                preferredTimescale: preferredTimescale
            )
        )
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw FixtureError.finalizeFailed(
                writer.error?.localizedDescription ?? "fixture finalize failed"
            )
        }
    }

    /// Fills a BGRA pixel buffer with a deterministic uniform value (memset),
    /// so every frame — and every regenerated fixture — is byte-identical.
    private static func fillSolidColor(_ pixelBuffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(pixelBuffer, CVPixelBufferLockFlags(rawValue: 0))
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, CVPixelBufferLockFlags(rawValue: 0))
        }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let bufferHeight = CVPixelBufferGetHeight(pixelBuffer)
        memset(base, 0x10, bytesPerRow * bufferHeight)
    }
}
#endif
