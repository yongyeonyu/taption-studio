import AVFoundation
import CoreGraphics
import FinalierDecorKit
import FinalierDecorRenderKit
import Foundation
import ImageIO
import TaptionCoreEngine
import TaptionVideoOutputKit
import UniformTypeIdentifiers

/// FCPEMO1214: writes the media of the emoticon clips planned by
/// `FinalCutDecorExportPlanner`: one transparent PNG per still or keyframed
/// item, one short HEVC-with-alpha movie per item whose motion has no keyframe
/// form. Drawing goes through `DecorRenderer`, the same path as the preview and
/// the burned export.
nonisolated enum FinalCutDecorExportMedia {
    enum MediaError: LocalizedError, Equatable {
        case imageFailed(String)
        case movieFailed(String)

        var errorDescription: String? {
            switch self {
            case .imageFailed(let name): "Emoticon image could not be written: \(name)"
            case .movieFailed(let reason): "Emoticon movie could not be written: \(reason)"
            }
        }
    }

    /// Writes every item's media into `directory` and returns the bundle copy list.
    static func write(
        _ items: [FinalCutDecorExportItem],
        canvasWidth: Int,
        canvasHeight: Int,
        exportFPS: Double,
        into directory: URL,
        images: DecorImageProvider = .shared
    ) async throws -> [FinalCutProjectBundleExport.MediaFile] {
        var files: [FinalCutProjectBundleExport.MediaFile] = []
        for item in items {
            try Task.checkCancellation()
            let environment = environment(
                canvasWidth: canvasWidth, canvasHeight: canvasHeight, fps: item.decorFPS, images: images)
            let url = directory.appendingPathComponent(item.mediaFilename)
            switch item.form {
            case .still, .keyframed:
                guard let image = makeImage(item, atDecorFrame: item.renderItem.startFrame, environment: environment),
                      writePNG(image, to: url) else {
                    throw MediaError.imageFailed(item.mediaFilename)
                }
            case .movie:
                try await writeMovie(item, environment: environment, exportFPS: exportFPS, to: url)
            }
            files.append(.init(sourceURL: url, bundleFilename: item.mediaFilename))
        }
        return files
    }

    static func environment(
        canvasWidth: Int, canvasHeight: Int, fps: Double, images: DecorImageProvider
    ) -> DecorRenderEnvironment {
        DecorRenderEnvironment(
            canvasSize: CGSize(width: canvasWidth, height: canvasHeight),
            framesPerSecond: fps,
            calmsMotion: false,
            image: { source, elapsed in images.image(for: source, elapsedFrames: elapsed, framesPerSecond: fps) },
            fillImage: { sha256 in
                images.image(
                    for: .blob(sha256: sha256, byteSize: 0, typeIdentifier: "public.png"),
                    elapsedFrames: 0, framesPerSecond: fps)
            }
        )
    }

    /// The item drawn about the centre of a transparent image of the media size.
    static func makeImage(
        _ item: FinalCutDecorExportItem, atDecorFrame frame: Int, environment: DecorRenderEnvironment
    ) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: item.mediaWidth, height: item.mediaHeight, bitsPerComponent: 8,
                bytesPerRow: item.mediaWidth * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        draw(item, atDecorFrame: frame, in: context, environment: environment)
        return context.makeImage()
    }

    /// Draws into an unflipped Core Graphics context of the media size.
    static func draw(
        _ item: FinalCutDecorExportItem, atDecorFrame frame: Int, in context: CGContext,
        environment: DecorRenderEnvironment
    ) {
        context.saveGState()
        context.translateBy(x: 0, y: CGFloat(item.mediaHeight))
        context.scaleBy(x: 1, y: -1)
        context.translateBy(x: CGFloat(item.mediaWidth) / 2, y: CGFloat(item.mediaHeight) / 2)
        DecorRenderer.draw(item.renderItem, atFrame: frame, in: context, environment: environment)
        context.restoreGState()
    }

    static func writePNG(_ image: CGImage, to url: URL) -> Bool {
        try? FileManager.default.removeItem(at: url)
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }

    /// One frame per export frame of the item, encoded by the transparent
    /// subtitle video's HEVC-with-alpha encoder.
    static func writeMovie(
        _ item: FinalCutDecorExportItem, environment: DecorRenderEnvironment, exportFPS: Double, to url: URL
    ) async throws {
        try? FileManager.default.removeItem(at: url)
        let width = item.mediaWidth
        let height = item.mediaHeight
        let frameCount = max(1, item.durationFrames)
        let encoder: HardwareVideoEncoder
        do {
            encoder = try SubtitleVideoExportRenderer.makeHardwareAlphaEncoder(
                width: width, height: height, fps: exportFPS)
        } catch {
            throw MediaError.movieFailed(error.localizedDescription)
        }
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov),
              let formatDescription = encoder.formatDescription else {
            throw MediaError.movieFailed("writer unavailable")
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: formatDescription)
        input.expectsMediaDataInRealTime = false
        input.transform = .identity
        guard writer.canAdd(input) else { throw MediaError.movieFailed("writer input unavailable") }
        writer.add(input)

        var attributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(width: width, height: height)
        attributes[kCVPixelBufferMetalCompatibilityKey as String] = true
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attributes as CFDictionary, &pool)
        guard let pool, writer.startWriting() else { throw MediaError.movieFailed("pixel buffers unavailable") }
        writer.startSession(atSourceTime: .zero)
        var completed = false
        defer {
            if !completed, writer.status == .writing {
                input.markAsFinished()
                writer.cancelWriting()
            }
        }
        let pipeline = VideoOutputSamplePipeline(
            encoder: encoder, input: input, writer: writer,
            maximumQueuedFrames: VideoOutputSamplePipeline.frameLimit(width: width, height: height))
        let frameDuration = FrameTimeQuantizer.cmTime(for: 1, fps: exportFPS)
        for local in 0..<frameCount {
            try Task.checkCancellation()
            try await pipeline.waitForCapacity()
            guard let pixels = SubtitleVideoExportRenderBuffers.makePixelBuffer(from: pool) else {
                throw MediaError.movieFailed("pixel buffer unavailable")
            }
            let decorFrame = item.renderItem.startFrame
                + FinalCutDecorExportPlanner.exportFrame(local, decorFPS: exportFPS, exportFPS: item.decorFPS)
            let drawn = autoreleasepool {
                SubtitleVideoExportRenderBuffers.drawPixelBuffer(pixels) { context in
                    draw(item, atDecorFrame: decorFrame, in: context, environment: environment)
                }
            }
            guard drawn else { throw MediaError.movieFailed("frame \(local) not drawn") }
            CVBufferSetAttachment(
                pixels, kCVImageBufferAlphaChannelModeKey, kCVImageBufferAlphaChannelMode_PremultipliedAlpha,
                .shouldPropagate)
            try pipeline.submit(
                pixels, at: FrameTimeQuantizer.cmTime(for: local, fps: exportFPS), duration: frameDuration,
                completedTimelineFrames: local + 1)
            try pipeline.drainAvailable()
        }
        try await pipeline.finish()
        writer.endSession(atSourceTime: FrameTimeQuantizer.cmTime(for: frameCount, fps: exportFPS))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw MediaError.movieFailed(writer.error?.localizedDescription ?? "finalize failed")
        }
        completed = true
    }
}
