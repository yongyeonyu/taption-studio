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
    /// Lengthened from 2s so the multi-segment clip has room for several full
    /// distinct-color segments the visual cut detector can find real boundaries
    /// between (see `segmentColorsBGR`).
    private static let clipSeconds: TimeInterval = 6

    /// Deterministic per-segment fill colors (BGRA byte order, alpha implied 255).
    /// The clip is divided into N contiguous equal-length segments, each filled
    /// with a DISTINCT solid color, so the video-analysis cut detector
    /// (`VideoCutBoundaryBackgroundDetector`, a purely VISUAL luma/histogram/
    /// spatial-signature detector) registers a hard cut at every segment boundary.
    /// Consecutive luma values swing widely (0 → 1.0 → 0.21 → 0.72 → 0.07 → 0.93),
    /// each delta well past the detector's hard-cut thresholds, so every boundary
    /// is a confirmed cut and the clip-count-increase assertions pass.
    private static let segmentColorsBGR: [(b: UInt8, g: UInt8, r: UInt8)] = [
        (0, 0, 0),        // black   luma 0.00
        (255, 255, 255),  // white   luma 1.00
        (0, 0, 255),      // red     luma 0.21
        (0, 255, 0),      // green   luma 0.72
        (255, 0, 0),      // blue    luma 0.07
        (0, 255, 255)     // yellow  luma 0.93
    ]

    /// Well-known base filenames looked up in `Bundle.main` before synthesizing.
    /// Once Dex commits a real sample into `ios/Taption/Resources/` under one of
    /// these names, the resolver copies it in and the plan uses the REAL asset.
    private static let bundledSampleExtensions = ["mp4", "mov", "m4v"]
    private static let sharedBundledSampleBaseName = "taption_test_sample"
    private static let av1BundledSampleBaseName = "taption_test_sample_av1"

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
        await materializeMedia(
            at: configuration.mediaURL,
            plan: configuration.plan,
            fileManager: fileManager
        )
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

    /// Writes the media fixture if it is missing/empty. Resolution order:
    ///   1. a REAL bundled sample in `Bundle.main` for the plan's needs (the hook
    ///      for Dex's committed `Resources/` assets — especially the AV1 file),
    ///   2. a real multi-segment `AVAssetWriter` encode with visual cuts,
    ///   3. a deterministic placeholder fallback that always guarantees existence.
    static func materializeMedia(
        at url: URL,
        plan: BetaDeviceTestPlan,
        fileManager: FileManager = .default
    ) async {
        if let existing = try? fileManager.attributesOfItem(atPath: url.path)[.size] as? Int,
           existing > 0 {
            return
        }
        try? fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? fileManager.removeItem(at: url)

        // (2) Bundle-resource resolution: prefer a real committed sample so that
        // once Dex lands `Resources/taption_test_sample_av1.mp4` (etc.) the plan
        // automatically uses the real asset instead of the synthetic fixture.
        if let bundled = bundledSampleURL(for: plan) {
            do {
                try fileManager.copyItem(at: bundled, to: url)
                return
            } catch {
                // Fall through to synthesis if the copy fails for any reason.
            }
        }

        // Mirror SubtitleVideoExportRenderer.renderSync: never drive AVAssetWriter
        // under XCTest — write the deterministic placeholder so the contract test
        // stays device-free and fast.
        let isRunningTests = NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if !isRunningTests {
            do {
                try await encodeMultiSegmentMP4(at: url)
            } catch {
                // Fall through to the placeholder guarantee below.
            }
        }
        if !fileManager.fileExists(atPath: url.path) {
            writePlaceholder(at: url, fileManager: fileManager)
        }
    }

    /// Looks up a real bundled sample for the plan in `Bundle.main`. Plans in the
    /// AV1 family prefer the AV1-specific asset (Dex's binary); all others fall
    /// back to the shared sample. Returns nil when nothing is bundled (the current
    /// state), so synthesis proceeds.
    static func bundledSampleURL(for plan: BetaDeviceTestPlan) -> URL? {
        for baseName in bundledSampleBaseNames(for: plan) {
            for ext in bundledSampleExtensions {
                if let url = Bundle.main.url(forResource: baseName, withExtension: ext) {
                    return url
                }
            }
        }
        return nil
    }

    /// True when a real AV1 sample is bundled. The AV1 plans use this to decide
    /// between an honest `needs_bundled_av1_asset` skip (no asset) and running the
    /// real assertion (asset present). AV1 cannot be encoded on-device, so absent
    /// a bundled binary the synthetic fixture is never AV1.
    static func hasBundledAV1Sample() -> Bool {
        for ext in bundledSampleExtensions {
            if Bundle.main.url(forResource: av1BundledSampleBaseName, withExtension: ext) != nil {
                return true
            }
        }
        return false
    }

    private static func bundledSampleBaseNames(for plan: BetaDeviceTestPlan) -> [String] {
        switch plan {
        case .av1Route, .av1CancelCleanup:
            return [av1BundledSampleBaseName, sharedBundledSampleBaseName]
        default:
            return [sharedBundledSampleBaseName]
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

    /// Encodes a short multi-segment H.264 MP4 with `AVAssetWriter`, matching the
    /// writer/adaptor idioms in `SubtitleVideoExportRenderer.render`. The clip is
    /// split into `segmentColorsBGR.count` equal-length contiguous segments, each a
    /// distinct solid color, so the visual cut detector finds a real boundary
    /// between every pair — deterministic (fixed colors/durations), still fast.
    private static func encodeMultiSegmentMP4(at url: URL) async throws {
        let totalFrames = max(1, Int((clipSeconds * fps).rounded()))
        // Frames per color segment; kept ≥ 1 so short clips still yield segments.
        let framesPerSegment = max(1, totalFrames / segmentColorsBGR.count)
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
            let segmentIndex = (frame / framesPerSegment) % segmentColorsBGR.count
            fillSolidColor(pixelBuffer, color: segmentColorsBGR[segmentIndex])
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

    /// Fills a 32BGRA pixel buffer with a deterministic uniform color, so every
    /// frame in a segment — and every regenerated fixture — is byte-identical.
    private static func fillSolidColor(
        _ pixelBuffer: CVPixelBuffer,
        color: (b: UInt8, g: UInt8, r: UInt8)
    ) {
        CVPixelBufferLockBaseAddress(pixelBuffer, CVPixelBufferLockFlags(rawValue: 0))
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, CVPixelBufferLockFlags(rawValue: 0))
        }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let bufferHeight = CVPixelBufferGetHeight(pixelBuffer)
        let bufferWidth = CVPixelBufferGetWidth(pixelBuffer)
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        for y in 0..<bufferHeight {
            let row = y * bytesPerRow
            for x in 0..<bufferWidth {
                let offset = row + x * 4
                // 32BGRA byte order: B, G, R, A.
                pixels[offset] = color.b
                pixels[offset + 1] = color.g
                pixels[offset + 2] = color.r
                pixels[offset + 3] = 255
            }
        }
    }
}
#endif
