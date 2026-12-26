import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import TaptionSubtitlePolicy
import VideoToolbox

public enum ServerSubtitleHostRenderError: LocalizedError, Equatable, Sendable {
    case burnedVideoRequiresSourceHost
    case outputAlreadyExists
    case outputDirectoryUnavailable
    case rasterizationFailed
    case encoderUnavailable(String)
    case writerUnavailable(String)
    case appendFailed(String)

    public var errorDescription: String? {
        switch self {
        case .burnedVideoRequiresSourceHost:
            return "Burned video requires a source-reader/compositor host."
        case .outputAlreadyExists:
            return "The output file already exists."
        case .outputDirectoryUnavailable:
            return "The output directory is unavailable."
        case .rasterizationFailed:
            return "CoreText subtitle rasterization failed."
        case .encoderUnavailable(let detail):
            return "Transparent HEVC encoder unavailable: \(detail)"
        case .writerUnavailable(let detail):
            return "Transparent MOV writer unavailable: \(detail)"
        case .appendFailed(let detail):
            return "Transparent MOV append failed: \(detail)"
        }
    }
}

/// Sequential frame lookup. Overlapping cues use the last original input
/// index, matching the server preview. IDs need not be unique.
struct ServerSubtitleCueSchedule {
    private struct Entry {
        let index: Int
        let range: ServerSubtitleFrameRange
    }

    private let entries: [Entry]
    private var next = 0
    private var active: [Entry] = []

    init(cues: [ServerSubtitleCueDTO], fps: Double) {
        entries = cues.enumerated().compactMap { index, cue in
            guard !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let range = ServerSubtitleRenderAdapter.frameRange(for: cue, fps: fps) else { return nil }
            return Entry(index: index, range: range)
        }.sorted {
            if $0.range.startFrame == $1.range.startFrame { return $0.index < $1.index }
            return $0.range.startFrame < $1.range.startFrame
        }
    }

    /// Frames must be requested in increasing order.
    mutating func cueIndex(at frame: Int) -> Int? {
        active.removeAll { $0.range.endFrameExclusive <= frame }
        while next < entries.count, entries[next].range.startFrame <= frame {
            if entries[next].range.endFrameExclusive > frame { active.append(entries[next]) }
            next += 1
        }
        return active.max { $0.index < $1.index }?.index
    }
}

/// A complete subtitle-only transparent MOV host.
///
/// This is intentionally separate from the burned-video path: it owns CoreText
/// rasterization, a BGRA alpha frame buffer, the required-hardware HEVC-alpha
/// encoder and MOV sample muxing. The source-video reader/compositor needed for
/// burned output remains an injected host concern.
public enum ServerSubtitleTransparentMOVRenderer {
    public static func render(
        request: ServerSubtitleOutputRequest,
        reportProgress: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> URL {
        guard request.kind == .transparentMOV else {
            throw ServerSubtitleHostRenderError.burnedVideoRequiresSourceHost
        }
        let outputURL = try resolvedOutputURL(request.outputURL)
        let width = SubtitlePresentationGeometry.safeEvenDimension(request.width)
        let height = SubtitlePresentationGeometry.safeEvenDimension(request.height)
        let totalFrames = max(
            1,
            request.cues.compactMap {
                ServerSubtitleRenderAdapter.frameRange(for: $0, fps: request.fps)?.endFrameExclusive
            }.max() ?? 1
        )
        let attributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(
            width: width,
            height: height,
            pixelFormat: kCVPixelFormatType_32BGRA
        )
        let parameters = HEVCExportBitratePolicy.parameters(
            width: width,
            height: height,
            fps: request.fps,
            tier: .high,
            isHDR: false
        )
        let encoder: HardwareVideoEncoder
        do {
            encoder = try HardwareVideoEncoder(
                codec: kCMVideoCodecType_HEVC,
                width: width,
                height: height,
                averageBitRate: parameters.averageBitRateBitsPerSecond,
                frameRate: request.fps,
                profileLevel: HEVCExportSettingsBuilder.profileLevel(.main),
                colorSpace: .bt709,
                sourceImageBufferAttributes: attributes as CFDictionary,
                performanceMode: HardwareVideoPipelinePolicy.transparentAlphaPerformanceMode,
                pixelFormat: kCVPixelFormatType_32BGRA,
                preservesAlpha: true,
                sourceFrameCount: totalFrames
            )
        } catch let error as HardwareVideoEncoderError {
            throw ServerSubtitleHostRenderError.encoderUnavailable(error.localizedDescription)
        }

        do {
            try encoder.prepareFormatHint(
                width: width,
                height: height,
                sourceImageBufferAttributes: attributes as CFDictionary
            )
        } catch let error as HardwareVideoEncoderError {
            throw ServerSubtitleHostRenderError.encoderUnavailable(error.localizedDescription)
        }
        guard let formatDescription = encoder.formatDescription else {
            throw ServerSubtitleHostRenderError.encoderUnavailable("missing HEVC format description")
        }

        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        } catch {
            throw ServerSubtitleHostRenderError.writerUnavailable(error.localizedDescription)
        }
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: nil,
            sourceFormatHint: formatDescription
        )
        input.expectsMediaDataInRealTime = false
        input.transform = .identity
        guard writer.canAdd(input) else {
            throw ServerSubtitleHostRenderError.writerUnavailable("video input cannot be added")
        }
        writer.add(input)
        var pixelBufferPool: CVPixelBufferPool?
        var poolAttributes = attributes
        poolAttributes[kCVPixelBufferMetalCompatibilityKey as String] = true
        CVPixelBufferPoolCreate(
            kCFAllocatorDefault,
            nil,
            poolAttributes as CFDictionary,
            &pixelBufferPool
        )
        guard let pixelBufferPool else {
            throw ServerSubtitleHostRenderError.encoderUnavailable("alpha pixel buffer pool unavailable")
        }
        guard writer.startWriting() else {
            throw ServerSubtitleHostRenderError.writerUnavailable(
                writer.error?.localizedDescription ?? "startWriting failed"
            )
        }
        writer.startSession(atSourceTime: .zero)

        var schedule = ServerSubtitleCueSchedule(cues: request.cues, fps: request.fps)
        // A full-canvas raster can be large. Retain only the current cue's
        // image, keyed by input index so duplicate IDs cannot reuse stale text.
        var rasterCache: (index: Int, image: CGImage)?
        let frameDuration = CMTime(
            seconds: 1 / request.fps,
            preferredTimescale: 600
        )
        do {
            for frame in 0..<totalFrames {
                if Task.isCancelled {
                    writer.cancelWriting()
                    throw HardwareVideoEncoderError.cancelled
                }
                let activeIndex = schedule.cueIndex(at: frame)
                let image: CGImage?
                if let activeIndex {
                    if let cached = rasterCache, cached.index == activeIndex {
                        image = cached.image
                    } else {
                        let rendered = ServerSubtitleCoreTextRasterizer.rasterize(
                            text: request.cues[activeIndex].text,
                            style: request.style,
                            width: width,
                            height: height,
                            surface: .subtitleVideo
                        )
                        guard let rendered else {
                            throw ServerSubtitleHostRenderError.rasterizationFailed
                        }
                        rasterCache = (activeIndex, rendered)
                        image = rendered
                    }
                } else {
                    rasterCache = nil
                    image = nil
                }
                guard let pixelBuffer = SubtitleVideoExportRenderBuffers.makePixelBuffer(from: pixelBufferPool),
                      SubtitleVideoExportRenderBuffers.clearPixelBuffer(pixelBuffer, image: image) else {
                    throw ServerSubtitleHostRenderError.encoderUnavailable("alpha pixel buffer unavailable")
                }
                let presentationTime = CMTime(
                    seconds: Double(frame) / request.fps,
                    preferredTimescale: 600
                )
                let sample = try encoder.encode(
                    pixelBuffer: pixelBuffer,
                    presentationTime: presentationTime,
                    duration: frameDuration
                )
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing else {
                        throw ServerSubtitleHostRenderError.appendFailed(
                            writer.error?.localizedDescription ?? "writer stopped"
                        )
                    }
                    try await Task.sleep(nanoseconds: 2_000_000)
                }
                guard input.append(sample) else {
                    throw ServerSubtitleHostRenderError.appendFailed(
                        writer.error?.localizedDescription ?? "append returned false"
                    )
                }
                await reportProgress(Double(frame + 1) / Double(totalFrames))
            }
            try encoder.completeFrames()
            input.markAsFinished()
            await writer.finishWriting()
        } catch {
            writer.cancelWriting()
            throw error
        }
        guard writer.status == .completed else {
            throw ServerSubtitleHostRenderError.writerUnavailable(
                writer.error?.localizedDescription ?? "finishWriting did not complete"
            )
        }
        return outputURL
    }

    private static func resolvedOutputURL(_ requested: URL?) throws -> URL {
        let outputURL = requested
            ?? FileManager.default.temporaryDirectory
                .appendingPathComponent("taption-subtitle-\(UUID().uuidString).mov")
        if FileManager.default.fileExists(atPath: outputURL.path) {
            throw ServerSubtitleHostRenderError.outputAlreadyExists
        }
        let directory = outputURL.deletingLastPathComponent()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw ServerSubtitleHostRenderError.outputDirectoryUnavailable
        }
        return outputURL
    }
}

public extension ServerSubtitleVideoOutputAdapter {
    static func coreTextTransparentMOV() -> Self {
        Self { request, reportProgress in
            try await ServerSubtitleTransparentMOVRenderer.render(
                request: request,
                reportProgress: reportProgress
            )
        }
    }
}
