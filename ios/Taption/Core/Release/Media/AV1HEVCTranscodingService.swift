import CLibVLC
import AVFoundation
import CoreImage
import CoreMedia
import CoreVideo
import Darwin
import Foundation

struct AV1HEVCTranscodeRequest {
    let source: AV1HEVCTranscodeSource
    let outputDirectory: URL
}

enum AV1HEVCTranscodeSource {
    case sourceURL(URL)
    case asset(AVAsset)
}

struct AV1HEVCTranscodeResult {
    let outputURL: URL
    let strategy: AV1HEVCTranscodeStrategy
}

enum AV1HEVCTranscodeStrategy: String {
    case avFoundationDirect = "avfoundation_direct"
    case avFoundationComposition = "avfoundation_composition"
    case assetReaderWriter = "asset_reader_writer"
    case imageGenerator = "image_generator"
    case vlcFrameStream = "vlc_frame_stream"

    var initialStatusMessage: String {
        switch self {
        case .avFoundationDirect:
            return "Converting AV1 video to H.265..."
        case .avFoundationComposition:
            return "Retrying H.265 conversion with compatibility path..."
        case .assetReaderWriter:
            return "Converting AV1 video with software H.265 fallback..."
        case .imageGenerator:
            return "Converting AV1 video with frame-based H.265 fallback..."
        case .vlcFrameStream:
            return "Converting AV1 video with libVLC software H.265 fallback..."
        }
    }
}

struct AV1HEVCTranscodePreparedSession {
    let strategy: AV1HEVCTranscodeStrategy
    let preset: String
    let outputType: String
    let usesVideoComposition: Bool
    let includesAudio: Bool?
    let targetWidth: Int?
    let targetHeight: Int?
    let expectedFrameCount: Int?
}

struct AV1HEVCTranscodeRetryContext {
    let strategy: AV1HEVCTranscodeStrategy
    let reason: String
    let statusRaw: Int
    let errorDomain: String
    let errorCode: Int
}

struct AV1HEVCTranscodeFailureContext {
    let statusRaw: Int
    let error: NSError?
}

enum AV1HEVCTranscodeEvent {
    case statusMessage(String)
    case progress(Double)
    case sessionPrepared(AV1HEVCTranscodePreparedSession)
    case retrying(AV1HEVCTranscodeRetryContext)
}

typealias AV1HEVCTranscodeEventHandler = @Sendable (AV1HEVCTranscodeEvent) async -> Void

struct AV1HEVCTranscodeCancellationError: Error {}

final class AV1HEVCTranscodingService {
    private(set) var activeExportSession: AVAssetExportSession?
    private(set) var activeOutputURL: URL?
    private(set) var lastFailureContext: AV1HEVCTranscodeFailureContext?

    static func detectAV1Codec(in asset: AVAsset) async -> Bool {
        guard let tracks = try? await asset.load(.tracks) else { return false }
        for track in tracks {
            guard track.mediaType == .video else { continue }
            guard let formatDescriptions = try? await track.load(.formatDescriptions) else { continue }
            for desc in formatDescriptions {
                let codecType = CMFormatDescriptionGetMediaSubType(desc)
                let codecString = fourCharacterCode(codecType)
                if codecString == "av01" || codecString == "av1" {
                    return true
                }
            }
        }
        return false
    }

    func cancel() {
        activeExportSession?.cancelExport()
    }

    func transcode(
        request: AV1HEVCTranscodeRequest,
        onEvent: AV1HEVCTranscodeEventHandler? = nil
    ) async throws -> AV1HEVCTranscodeResult {
        lastFailureContext = nil
        clearActiveTranscodeState()
        defer {
            clearActiveTranscodeState()
        }
        try TaptionTemporaryWorkspace.ensureDirectory(request.outputDirectory)
        return try await withAV1TranscodeSourceAsset(request.source) { asset in
            try await transcodeAV1ToHEVC(
                source: request.source,
                asset: asset,
                outputDirectory: request.outputDirectory,
                onEvent: onEvent
            )
        }
    }

    private static func fourCharacterCode(_ code: FourCharCode) -> String {
        String(bytes: [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ], encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            .lowercased() ?? ""
    }

    private func transcodeAV1ToHEVC(
        source: AV1HEVCTranscodeSource,
        asset: AVAsset,
        outputDirectory: URL,
        onEvent: AV1HEVCTranscodeEventHandler?
    ) async throws -> AV1HEVCTranscodeResult {
        do {
            let outputURL = try await performAV1HEVCExport(
                for: asset,
                outputDirectory: outputDirectory,
                strategy: .avFoundationDirect,
                applyVideoComposition: true,
                onEvent: onEvent
            )
            return AV1HEVCTranscodeResult(
                outputURL: outputURL,
                strategy: .avFoundationDirect
            )
        } catch is AV1HEVCTranscodeCancellationError {
            throw AV1HEVCTranscodeCancellationError()
        } catch {
            let failureContext = captureFailureContext(defaultingTo: error)
            await emit(
                .retrying(
                    AV1HEVCTranscodeRetryContext(
                        strategy: .avFoundationDirect,
                        reason: failureContext.error?.localizedDescription ?? error.localizedDescription,
                        statusRaw: failureContext.statusRaw,
                        errorDomain: failureContext.error?.domain ?? "",
                        errorCode: failureContext.error?.code ?? 0
                    )
                ),
                to: onEvent
            )
            discardActiveOutputFile()
            clearActiveTranscodeState()
            guard let exportComposition = await AVAssetExportSessionFeasibility.makeExportComposition(from: asset) else {
                throw error
            }

            await emit(.progress(0.01), to: onEvent)
            await emit(.statusMessage("Retrying H.265 conversion..."), to: onEvent)
            do {
                let outputURL = try await performAV1HEVCExport(
                    for: exportComposition,
                    outputDirectory: outputDirectory,
                    strategy: .avFoundationComposition,
                    applyVideoComposition: false,
                    onEvent: onEvent
                )
                return AV1HEVCTranscodeResult(
                    outputURL: outputURL,
                    strategy: .avFoundationComposition
                )
            } catch is AV1HEVCTranscodeCancellationError {
                throw AV1HEVCTranscodeCancellationError()
            } catch {
                let retryFailureContext = captureFailureContext(defaultingTo: error)
                await emit(
                    .retrying(
                        AV1HEVCTranscodeRetryContext(
                            strategy: .avFoundationComposition,
                            reason: retryFailureContext.error?.localizedDescription ?? error.localizedDescription,
                            statusRaw: retryFailureContext.statusRaw,
                            errorDomain: retryFailureContext.error?.domain ?? "",
                            errorCode: retryFailureContext.error?.code ?? 0
                        )
                    ),
                    to: onEvent
                )
                discardActiveOutputFile()
                clearActiveTranscodeState()
                await emit(.progress(0.02), to: onEvent)
                await emit(.statusMessage("Switching to software H.265 conversion..."), to: onEvent)
                do {
                    let outputURL = try await performAV1HEVCReaderWriterExport(
                        for: asset,
                        outputDirectory: outputDirectory,
                        strategy: .assetReaderWriter,
                        onEvent: onEvent
                    )
                    return AV1HEVCTranscodeResult(
                        outputURL: outputURL,
                        strategy: .assetReaderWriter
                    )
                } catch is AV1HEVCTranscodeCancellationError {
                    throw AV1HEVCTranscodeCancellationError()
                } catch {
                    let readerWriterFailureContext = recordFailureContext(error: error)
                    discardActiveOutputFile()
                    clearActiveTranscodeState()
                    await emit(
                        .retrying(
                            AV1HEVCTranscodeRetryContext(
                                strategy: .assetReaderWriter,
                                reason: readerWriterFailureContext.error?.localizedDescription ?? error.localizedDescription,
                                statusRaw: readerWriterFailureContext.statusRaw,
                                errorDomain: readerWriterFailureContext.error?.domain ?? "",
                                errorCode: readerWriterFailureContext.error?.code ?? 0
                            )
                        ),
                        to: onEvent
                    )
                    await emit(.progress(0.03), to: onEvent)
                    await emit(.statusMessage("Switching to frame-based H.265 conversion..."), to: onEvent)
                    do {
                        let outputURL = try await performAV1HEVCImageGeneratorExport(
                            for: source,
                            asset: asset,
                            outputDirectory: outputDirectory,
                            strategy: .imageGenerator,
                            onEvent: onEvent
                        )
                        return AV1HEVCTranscodeResult(
                            outputURL: outputURL,
                            strategy: .imageGenerator
                        )
                    } catch is AV1HEVCTranscodeCancellationError {
                        throw AV1HEVCTranscodeCancellationError()
                    } catch {
                        let imageGeneratorFailureContext = recordFailureContext(error: error)
                        discardActiveOutputFile()
                        clearActiveTranscodeState()
                        await emit(
                            .retrying(
                                AV1HEVCTranscodeRetryContext(
                                    strategy: .imageGenerator,
                                    reason: imageGeneratorFailureContext.error?.localizedDescription ?? error.localizedDescription,
                                    statusRaw: imageGeneratorFailureContext.statusRaw,
                                    errorDomain: imageGeneratorFailureContext.error?.domain ?? "",
                                    errorCode: imageGeneratorFailureContext.error?.code ?? 0
                                )
                            ),
                            to: onEvent
                        )
                        await emit(.progress(0.04), to: onEvent)
                        await emit(.statusMessage("Switching to libVLC software H.265 conversion..."), to: onEvent)
                        do {
                            let outputURL = try await performAV1HEVCVLCExport(
                                for: source,
                                asset: asset,
                                outputDirectory: outputDirectory,
                                strategy: .vlcFrameStream,
                                onEvent: onEvent
                            )
                            return AV1HEVCTranscodeResult(
                                outputURL: outputURL,
                                strategy: .vlcFrameStream
                            )
                        } catch is AV1HEVCTranscodeCancellationError {
                            throw AV1HEVCTranscodeCancellationError()
                        } catch {
                            recordFailureContext(error: error)
                            throw error
                        }
                    }
                }
            }
        }
    }

    private func performAV1HEVCExport(
        for asset: AVAsset,
        outputDirectory: URL,
        strategy: AV1HEVCTranscodeStrategy,
        applyVideoComposition: Bool,
        onEvent: AV1HEVCTranscodeEventHandler?
    ) async throws -> URL {
        let exportConfiguration = try await makeAV1HEVCExportSession(
            for: asset,
            outputDirectory: outputDirectory,
            applyVideoComposition: applyVideoComposition
        )
        let exportSession = exportConfiguration.session
        let outputURL = exportConfiguration.outputURL
        let outputFileType = exportConfiguration.outputFileType

        setActiveTranscodeState(outputURL: outputURL, exportSession: exportSession)
        await emit(.statusMessage(strategy.initialStatusMessage), to: onEvent)
        await emit(
            .sessionPrepared(
                AV1HEVCTranscodePreparedSession(
                    strategy: strategy,
                    preset: exportSession.presetName,
                    outputType: outputFileType.rawValue,
                    usesVideoComposition: applyVideoComposition,
                    includesAudio: nil,
                    targetWidth: nil,
                    targetHeight: nil,
                    expectedFrameCount: nil
                )
            ),
            to: onEvent
        )

        let progressTask = monitorExportProgress(exportSession) { [weak self] progress in
            await self?.emit(.progress(min(max(progress, 0.02), 0.99)), to: onEvent)
        }
        do {
            try await runExportSession(
                exportSession,
                outputURL: outputURL,
                outputFileType: outputFileType
            )
        } catch {
            progressTask.cancel()
            await progressTask.value
            throw error
        }
        progressTask.cancel()
        await progressTask.value

        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            let error = NSError(
                domain: "AV1Transcoder",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "Export completed without a finalized output file."]
            )
            recordFailureContext(error: error)
            throw error
        }

        return outputURL
    }

    private func monitorExportProgress(
        _ exportSession: AVAssetExportSession,
        onProgress: @escaping @Sendable (Double) async -> Void
    ) -> Task<Void, Never> {
        Task {
            for await state in exportSession.states(updateInterval: 0.1) {
                guard !Task.isCancelled else { break }
                guard case .exporting(let progress) = state else {
                    continue
                }
                let fraction = progress.fractionCompleted
                guard fraction.isFinite else {
                    continue
                }
                await onProgress(min(max(fraction, 0), 1))
            }
        }
    }

    private func runExportSession(
        _ exportSession: AVAssetExportSession,
        outputURL: URL,
        outputFileType: AVFileType
    ) async throws {
        do {
            try await exportSession.export(to: outputURL, as: outputFileType)
        } catch is CancellationError {
            throw AV1HEVCTranscodeCancellationError()
        } catch {
            recordFailureContext(error: error)
            throw error
        }
    }

    private func performAV1HEVCReaderWriterExport(
        for asset: AVAsset,
        outputDirectory: URL,
        strategy: AV1HEVCTranscodeStrategy,
        onEvent: AV1HEVCTranscodeEventHandler?
    ) async throws -> URL {
        let configuration = try await makeAV1HEVCReaderWriterConfiguration(
            for: asset,
            outputDirectory: outputDirectory
        )

        setActiveTranscodeState(outputURL: configuration.outputURL)
        await emit(.progress(0.02), to: onEvent)
        await emit(.statusMessage(strategy.initialStatusMessage), to: onEvent)
        await emit(
            .sessionPrepared(
                AV1HEVCTranscodePreparedSession(
                    strategy: strategy,
                    preset: "asset_reader_writer",
                    outputType: configuration.outputFileType.rawValue,
                    usesVideoComposition: false,
                    includesAudio: configuration.audioTrack != nil,
                    targetWidth: nil,
                    targetHeight: nil,
                    expectedFrameCount: nil
                )
            ),
            to: onEvent
        )

        try await AV1ReaderWriterHEVCTranscoder.transcode(
            configuration: configuration
        ) { [weak self] progress in
            await self?.emit(.progress(min(max(progress, 0.02), 0.99)), to: onEvent)
        }

        await emit(.progress(0.99), to: onEvent)
        await emit(.statusMessage("Finalizing H.265 conversion..."), to: onEvent)
        return configuration.outputURL
    }

    private func performAV1HEVCVLCExport(
        for source: AV1HEVCTranscodeSource,
        asset: AVAsset,
        outputDirectory: URL,
        strategy: AV1HEVCTranscodeStrategy,
        onEvent: AV1HEVCTranscodeEventHandler?
    ) async throws -> URL {
        let configuration = try await makeAV1HEVCVLCConfiguration(
            for: asset,
            outputDirectory: outputDirectory
        )

        setActiveTranscodeState(outputURL: configuration.outputURL)
        await emit(.progress(0.03), to: onEvent)
        await emit(.statusMessage(strategy.initialStatusMessage), to: onEvent)
        await emit(
            .sessionPrepared(
                AV1HEVCTranscodePreparedSession(
                    strategy: strategy,
                    preset: "vlc_vmem_stream",
                    outputType: configuration.outputFileType.rawValue,
                    usesVideoComposition: false,
                    includesAudio: configuration.includesAudio,
                    targetWidth: Int(configuration.targetSize.width.rounded()),
                    targetHeight: Int(configuration.targetSize.height.rounded()),
                    expectedFrameCount: configuration.expectedFrameCount
                )
            ),
            to: onEvent
        )

        return try await withAV1TranscodeSourceFileURL(
            source,
            asset: asset,
            outputDirectory: outputDirectory
        ) { sourceURL in
            var didFinalizeOutput = false
            defer {
                if !didFinalizeOutput {
                    try? FileManager.default.removeItem(at: configuration.videoOnlyOutputURL)
                }
            }

            try await AV1VLCVideoOnlyHEVCTranscoder.transcode(
                sourceURL: sourceURL,
                configuration: configuration
            ) { progress in
                await Self.emitEvent(.progress(min(max(0.03 + (progress * 0.92), 0.03), 0.95)), to: onEvent)
            }

            await self.emit(.progress(0.95), to: onEvent)
            await self.emit(
                .statusMessage(
                    configuration.includesAudio
                        ? "Finalizing H.265 audio..."
                        : "Finalizing H.265 conversion..."
                ),
                to: onEvent
            )

            let finalURL = try await self.finalizeAV1VideoOnlyOutputIfNeeded(
                configuration: configuration,
                originalAsset: asset
            ) { progress in
                await self.emit(.progress(min(max(0.95 + (progress * 0.04), 0.95), 0.99)), to: onEvent)
            }
            didFinalizeOutput = true
            await self.emit(.progress(0.99), to: onEvent)
            return finalURL
        }
    }

    private func performAV1HEVCImageGeneratorExport(
        for source: AV1HEVCTranscodeSource,
        asset: AVAsset,
        outputDirectory: URL,
        strategy: AV1HEVCTranscodeStrategy,
        onEvent: AV1HEVCTranscodeEventHandler?
    ) async throws -> URL {
        let configuration = try await makeAV1HEVCVLCConfiguration(
            for: asset,
            outputDirectory: outputDirectory
        )

        setActiveTranscodeState(outputURL: configuration.outputURL)
        await emit(.progress(0.03), to: onEvent)
        await emit(.statusMessage(strategy.initialStatusMessage), to: onEvent)
        await emit(
            .sessionPrepared(
                AV1HEVCTranscodePreparedSession(
                    strategy: strategy,
                    preset: "avasset_image_generator",
                    outputType: configuration.outputFileType.rawValue,
                    usesVideoComposition: false,
                    includesAudio: configuration.includesAudio,
                    targetWidth: Int(configuration.targetSize.width.rounded()),
                    targetHeight: Int(configuration.targetSize.height.rounded()),
                    expectedFrameCount: configuration.expectedFrameCount
                )
            ),
            to: onEvent
        )

        return try await withAV1TranscodeSourceFileURL(
            source,
            asset: asset,
            outputDirectory: outputDirectory
        ) { sourceURL in
            var didFinalizeOutput = false
            defer {
                if !didFinalizeOutput {
                    try? FileManager.default.removeItem(at: configuration.videoOnlyOutputURL)
                }
            }

            try await AV1ImageGeneratorHEVCTranscoder.transcode(
                sourceURL: sourceURL,
                configuration: configuration
            ) { progress in
                await Self.emitEvent(.progress(min(max(0.03 + (progress * 0.92), 0.03), 0.95)), to: onEvent)
            }

            await self.emit(.progress(0.95), to: onEvent)
            await self.emit(
                .statusMessage(
                    configuration.includesAudio
                        ? "Finalizing H.265 audio..."
                        : "Finalizing H.265 conversion..."
                ),
                to: onEvent
            )

            let finalURL = try await self.finalizeAV1VideoOnlyOutputIfNeeded(
                configuration: configuration,
                originalAsset: asset
            ) { progress in
                await self.emit(.progress(min(max(0.95 + (progress * 0.04), 0.95), 0.99)), to: onEvent)
            }
            didFinalizeOutput = true
            await self.emit(.progress(0.99), to: onEvent)
            return finalURL
        }
    }

    private func makeAV1HEVCExportSession(
        for asset: AVAsset,
        outputDirectory: URL,
        applyVideoComposition: Bool
    ) async throws -> AV1HEVCExportSessionConfiguration {
        let profile = try await av1TranscodeVideoProfile(for: asset)
        let presetCandidates = BurnedSubtitleVideoEncodingPolicy.hevcPresetCandidates(
            renderWidth: profile.renderWidth,
            renderHeight: profile.renderHeight
        )
        guard let presetName = await firstCompatibleExportPreset(
            from: presetCandidates,
            for: asset
        ),
        let exportSession = AVAssetExportSession(asset: asset, presetName: presetName) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create a compatible HEVC export session."]
            )
        }

        let outputFileType = exportSession.supportedFileTypes.contains(.mp4)
            ? .mp4
            : (exportSession.supportedFileTypes.first ?? .mov)
        let outputURL = outputDirectory
            .appendingPathComponent("transcoded_\(UUID().uuidString)")
            .appendingPathExtension(preferredPathExtension(for: outputFileType))
        exportSession.outputURL = outputURL
        exportSession.outputFileType = outputFileType
        exportSession.shouldOptimizeForNetworkUse = true
        if applyVideoComposition {
            exportSession.videoComposition = profile.makeVideoComposition(for: asset)
        }
        return AV1HEVCExportSessionConfiguration(
            session: exportSession,
            outputURL: outputURL,
            outputFileType: outputFileType
        )
    }

    private func makeAV1HEVCReaderWriterConfiguration(
        for asset: AVAsset,
        outputDirectory: URL
    ) async throws -> AV1HEVCReaderWriterConfiguration {
        let profile = try await av1TranscodeVideoProfile(for: asset)
        let audioTrack = try await asset.loadTracks(withMediaType: .audio).first
        let audioFormatHint = try await audioTrack?.load(.formatDescriptions).first
        let outputFileType: AVFileType = .mp4
        let outputURL = outputDirectory
            .appendingPathComponent("transcoded_\(UUID().uuidString)")
            .appendingPathExtension(preferredPathExtension(for: outputFileType))
        return AV1HEVCReaderWriterConfiguration(
            asset: asset,
            videoTrack: profile.videoTrack,
            audioTrack: audioTrack,
            audioFormatHint: audioFormatHint,
            preferredTransform: profile.preferredTransform,
            encodedSize: profile.encodedSize,
            renderSize: profile.renderSize,
            duration: profile.duration,
            outputURL: outputURL,
            outputFileType: outputFileType
        )
    }

    private func makeAV1HEVCVLCConfiguration(
        for asset: AVAsset,
        outputDirectory: URL
    ) async throws -> AV1HEVCVLCConfiguration {
        let profile = try await av1TranscodeVideoProfile(for: asset)
        let includesAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
        let outputFileType: AVFileType = .mp4
        let outputURL = outputDirectory
            .appendingPathComponent("transcoded_\(UUID().uuidString)")
            .appendingPathExtension(preferredPathExtension(for: outputFileType))
        let videoOnlyOutputURL = outputDirectory
            .appendingPathComponent("transcoded_video_only_\(UUID().uuidString)")
            .appendingPathExtension(preferredPathExtension(for: outputFileType))
        let targetSize = CGSize(
            width: CGFloat(profile.renderWidth),
            height: CGFloat(profile.renderHeight)
        )
        return AV1HEVCVLCConfiguration(
            targetSize: targetSize,
            frameDuration: profile.frameDuration,
            fps: profile.fps,
            expectedFrameCount: max(1, FrameClockSync.frameCount(duration: profile.duration.seconds, fps: profile.fps)),
            duration: profile.duration,
            includesAudio: includesAudio,
            videoOnlyOutputURL: videoOnlyOutputURL,
            outputURL: outputURL,
            outputFileType: outputFileType
        )
    }

    private func withAV1TranscodeSourceFileURL<T>(
        _ source: AV1HEVCTranscodeSource,
        asset: AVAsset,
        outputDirectory: URL,
        perform operation: (URL) async throws -> T
    ) async throws -> T {
        switch source {
        case .sourceURL(let sourceURL):
            let didAccess = sourceURL.startAccessingSecurityScopedResource()
            let stagedSourceURL = try stageAV1TranscodeSourceFileToTemporaryURL(
                sourceURL,
                outputDirectory: outputDirectory
            )
            defer {
                try? FileManager.default.removeItem(at: stagedSourceURL)
                if didAccess {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }
            return try await operation(stagedSourceURL)
        case .asset:
            break
        }

        if let urlAsset = asset as? AVURLAsset, urlAsset.url.isFileURL {
            let stagedSourceURL = try stageAV1TranscodeSourceFileToTemporaryURL(
                urlAsset.url,
                outputDirectory: outputDirectory
            )
            defer {
                try? FileManager.default.removeItem(at: stagedSourceURL)
            }
            return try await operation(stagedSourceURL)
        }

        let stagedSourceURL = try await exportAV1TranscodeSourceAssetToTemporaryFile(
            asset,
            outputDirectory: outputDirectory
        )
        defer {
            try? FileManager.default.removeItem(at: stagedSourceURL)
        }
        return try await operation(stagedSourceURL)
    }

    private func stageAV1TranscodeSourceFileToTemporaryURL(
        _ sourceURL: URL,
        outputDirectory: URL
    ) throws -> URL {
        try TaptionTemporaryWorkspace.ensureDirectory(outputDirectory)
        let pathExtension = sourceURL.pathExtension.isEmpty ? "mp4" : sourceURL.pathExtension
        let stagedURL = outputDirectory
            .appendingPathComponent("av1_source_copy_\(UUID().uuidString)")
            .appendingPathExtension(pathExtension)
        try? FileManager.default.removeItem(at: stagedURL)
        try FileManager.default.copyItem(at: sourceURL, to: stagedURL)
        return stagedURL
    }

    private func exportAV1TranscodeSourceAssetToTemporaryFile(
        _ asset: AVAsset,
        outputDirectory: URL
    ) async throws -> URL {
        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetPassthrough
        ) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -51,
                userInfo: [NSLocalizedDescriptionKey: "Failed to stage the AV1 source for software conversion."]
            )
        }

        let outputFileType = exportSession.supportedFileTypes.contains(.mp4)
            ? .mp4
            : (exportSession.supportedFileTypes.first ?? .mov)
        let outputURL = outputDirectory
            .appendingPathComponent("av1_source_\(UUID().uuidString)")
            .appendingPathExtension(preferredPathExtension(for: outputFileType))
        try? FileManager.default.removeItem(at: outputURL)

        exportSession.outputURL = outputURL
        exportSession.outputFileType = outputFileType
        exportSession.shouldOptimizeForNetworkUse = false
        do {
            try await runExportSession(
                exportSession,
                outputURL: outputURL,
                outputFileType: outputFileType
            )
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            let error = NSError(
                domain: "AV1Transcoder",
                code: -52,
                userInfo: [NSLocalizedDescriptionKey: "Failed to stage the AV1 source for software conversion."]
            )
            recordFailureContext(error: error)
            throw error
        }
        return outputURL
    }

    private func finalizeAV1VideoOnlyOutputIfNeeded(
        configuration: AV1HEVCVLCConfiguration,
        originalAsset: AVAsset,
        progressHandler: @escaping @Sendable (Double) async -> Void
    ) async throws -> URL {
        guard configuration.includesAudio else {
            try? FileManager.default.removeItem(at: configuration.outputURL)
            try FileManager.default.moveItem(at: configuration.videoOnlyOutputURL, to: configuration.outputURL)
            return configuration.outputURL
        }

        let videoOnlyAsset = Self.previewAsset(for: configuration.videoOnlyOutputURL)
        let videoDuration = try await videoOnlyAsset.load(.duration)
        let originalDuration = try await originalAsset.load(.duration)
        let audioTracks = try await originalAsset.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty,
              let videoTrack = try await videoOnlyAsset.loadTracks(withMediaType: .video).first else {
            try? FileManager.default.removeItem(at: configuration.outputURL)
            try FileManager.default.moveItem(at: configuration.videoOnlyOutputURL, to: configuration.outputURL)
            return configuration.outputURL
        }

        let composition = AVMutableComposition()
        guard let compositionVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -53,
                userInfo: [NSLocalizedDescriptionKey: "Failed to prepare the H.265 composition video track."]
            )
        }
        try compositionVideoTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: videoDuration),
            of: videoTrack,
            at: .zero
        )

        let audioDuration = CMTimeMinimum(videoDuration, originalDuration)
        for audioTrack in audioTracks {
            guard let compositionAudioTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else {
                continue
            }
            try? compositionAudioTrack.insertTimeRange(
                CMTimeRange(start: .zero, duration: audioDuration),
                of: audioTrack,
                at: .zero
            )
        }

        let presetName = await firstCompatibleExportPreset(
            from: [
                AVAssetExportPresetPassthrough,
                AVAssetExportPresetHighestQuality
            ],
            for: composition
        ) ?? AVAssetExportPresetHighestQuality
        guard let exportSession = AVAssetExportSession(asset: composition, presetName: presetName) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -54,
                userInfo: [NSLocalizedDescriptionKey: "Failed to finalize the H.265 audio mix."]
            )
        }

        try? FileManager.default.removeItem(at: configuration.outputURL)
        let outputFileType = exportSession.supportedFileTypes.contains(configuration.outputFileType)
            ? configuration.outputFileType
            : (exportSession.supportedFileTypes.first ?? .mov)
        exportSession.outputURL = configuration.outputURL
        exportSession.outputFileType = outputFileType
        exportSession.shouldOptimizeForNetworkUse = true

        let progressTask = monitorExportProgress(exportSession, onProgress: progressHandler)
        do {
            try await runExportSession(
                exportSession,
                outputURL: configuration.outputURL,
                outputFileType: outputFileType
            )
        } catch {
            progressTask.cancel()
            await progressTask.value
            throw error
        }
        progressTask.cancel()
        await progressTask.value

        guard FileManager.default.fileExists(atPath: configuration.outputURL.path) else {
            let error = NSError(
                domain: "AV1Transcoder",
                code: -55,
                userInfo: [NSLocalizedDescriptionKey: "Failed to finalize the H.265 audio mix."]
            )
            recordFailureContext(error: error)
            throw error
        }

        try? FileManager.default.removeItem(at: configuration.videoOnlyOutputURL)
        return configuration.outputURL
    }

    private func withAV1TranscodeSourceAsset<T>(
        _ source: AV1HEVCTranscodeSource,
        perform operation: (AVAsset) async throws -> T
    ) async throws -> T {
        switch source {
        case .sourceURL(let sourceURL):
            let didAccess = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }
            return try await operation(Self.previewAsset(for: sourceURL))
        case .asset(let asset):
            return try await operation(asset)
        }
    }

    private func preferredPathExtension(for fileType: AVFileType) -> String {
        switch fileType {
        case .mp4:
            return "mp4"
        case .m4v:
            return "m4v"
        case .mov:
            return "mov"
        default:
            return "mov"
        }
    }

    private func av1TranscodeVideoProfile(for asset: AVAsset) async throws -> AV1TranscodeVideoProfile {
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -3,
                userInfo: [NSLocalizedDescriptionKey: "The source video track is missing."]
            )
        }

        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let nominalFrameRate = Double(try await videoTrack.load(.nominalFrameRate))
        let duration = try await asset.load(.duration)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let renderSize = CGSize(
            width: abs(transformedRect.width),
            height: abs(transformedRect.height)
        )
        let encodedSize = CGSize(
            width: abs(naturalSize.width),
            height: abs(naturalSize.height)
        )
        let fps = max(1, nominalFrameRate > 0 ? nominalFrameRate : 30)

        return AV1TranscodeVideoProfile(
            videoTrack: videoTrack,
            preferredTransform: preferredTransform,
            encodedSize: encodedSize,
            renderSize: renderSize,
            duration: duration,
            fps: fps,
            frameDuration: CMTime(
                seconds: 1.0 / fps,
                preferredTimescale: 600
            )
        )
    }

    private static func previewAsset(for url: URL) -> AVURLAsset {
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
        return AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
    }

    @discardableResult
    private func captureFailureContext(defaultingTo error: Error? = nil) -> AV1HEVCTranscodeFailureContext {
        let context = lastFailureContext ?? recordFailureContext(error: error)
        lastFailureContext = context
        return context
    }

    @discardableResult
    private func recordFailureContext(
        statusRaw: Int = -1,
        error: Error?
    ) -> AV1HEVCTranscodeFailureContext {
        let context = AV1HEVCTranscodeFailureContext(
            statusRaw: statusRaw,
            error: error.map { $0 as NSError }
        )
        lastFailureContext = context
        return context
    }

    private func firstCompatibleExportPreset(
        from presets: [String],
        for asset: AVAsset,
        outputFileType: AVFileType? = nil
    ) async -> String? {
        for preset in presets {
            if await AVAssetExportSession.compatibility(
                ofExportPreset: preset,
                with: asset,
                outputFileType: outputFileType
            ) {
                return preset
            }
        }
        return nil
    }

    private func setActiveTranscodeState(
        outputURL: URL,
        exportSession: AVAssetExportSession? = nil
    ) {
        activeExportSession = exportSession
        activeOutputURL = outputURL
    }

    private func clearActiveTranscodeState() {
        activeExportSession = nil
        activeOutputURL = nil
    }

    private func discardActiveOutputFile() {
        guard let activeOutputURL else { return }
        try? FileManager.default.removeItem(at: activeOutputURL)
    }

    private func emit(
        _ event: AV1HEVCTranscodeEvent,
        to handler: AV1HEVCTranscodeEventHandler?
    ) async {
        await Self.emitEvent(event, to: handler)
    }

    private static func emitEvent(
        _ event: AV1HEVCTranscodeEvent,
        to handler: AV1HEVCTranscodeEventHandler?
    ) async {
        guard let handler else { return }
        await handler(event)
    }
}

private struct AV1TranscodeVideoProfile {
    let videoTrack: AVAssetTrack
    let preferredTransform: CGAffineTransform
    let encodedSize: CGSize
    let renderSize: CGSize
    let duration: CMTime
    let fps: Double
    let frameDuration: CMTime

    var renderWidth: Int {
        max(2, Int(renderSize.width.rounded()))
    }

    var renderHeight: Int {
        max(2, Int(renderSize.height.rounded()))
    }

    func makeVideoComposition(for asset: AVAsset) -> AVMutableVideoComposition {
        let composition = AVMutableVideoComposition()
        composition.renderSize = CGSize(
            width: CGFloat(renderWidth),
            height: CGFloat(renderHeight)
        )
        composition.frameDuration = frameDuration

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(preferredTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        composition.instructions = [instruction]
        return composition
    }
}

private struct AV1HEVCExportSessionConfiguration {
    let session: AVAssetExportSession
    let outputURL: URL
    let outputFileType: AVFileType
}

private struct AV1HEVCReaderWriterConfiguration {
    let asset: AVAsset
    let videoTrack: AVAssetTrack
    let audioTrack: AVAssetTrack?
    let audioFormatHint: CMFormatDescription?
    let preferredTransform: CGAffineTransform
    let encodedSize: CGSize
    let renderSize: CGSize
    let duration: CMTime
    let outputURL: URL
    let outputFileType: AVFileType
}

private struct AV1HEVCVLCConfiguration {
    let targetSize: CGSize
    let frameDuration: CMTime
    let fps: Double
    let expectedFrameCount: Int
    let duration: CMTime
    let includesAudio: Bool
    let videoOnlyOutputURL: URL
    let outputURL: URL
    let outputFileType: AVFileType
}

private enum AV1ReaderWriterHEVCTranscoder {
    static func transcode(
        configuration: AV1HEVCReaderWriterConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        try? FileManager.default.createDirectory(
            at: configuration.outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: configuration.outputURL)

        let writer = try AVAssetWriter(outputURL: configuration.outputURL, fileType: configuration.outputFileType)
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: writerVideoOutputSettings(
                encodedSize: configuration.encodedSize,
                renderSize: configuration.renderSize
            )
        )
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = configuration.preferredTransform

        let pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: pixelBufferAttributes(size: configuration.encodedSize)
        )

        guard writer.canAdd(videoInput) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -4,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add HEVC video input."]
            )
        }
        writer.add(videoInput)

        var audioInput: AVAssetWriterInput?
        var audioOutput: AVAssetReaderTrackOutput?
        if let audioTrack = configuration.audioTrack {
            let candidateAudioInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: nil,
                sourceFormatHint: configuration.audioFormatHint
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

        let reader = try AVAssetReader(asset: configuration.asset)
        var exceptionMessage: NSString?
        guard let videoOutput = AISSAssetReaderOutputFactory.trackOutput(
            for: configuration.videoTrack,
            outputSettings: readerOutputSettings(),
            exceptionMessage: &exceptionMessage
        ) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -5,
                userInfo: [NSLocalizedDescriptionKey: exceptionMessage as String? ?? "Failed to create an AV1 reader output."]
            )
        }
        videoOutput.alwaysCopiesSampleData = false

        guard reader.canAdd(videoOutput) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -6,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add an AV1 video reader output."]
            )
        }
        reader.add(videoOutput)

        if let audioOutput {
            guard reader.canAdd(audioOutput) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -7,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to add an audio reader output."]
                )
            }
            reader.add(audioOutput)
        }

        guard writer.startWriting() else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -8,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start HEVC writer."]
            )
        }
        guard reader.startReading() else {
            writer.cancelWriting()
            throw reader.error ?? NSError(
                domain: "AV1Transcoder",
                code: -9,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start AV1 reader."]
            )
        }

        writer.startSession(atSourceTime: .zero)

        do {
            try await writeVideoSamples(
                from: videoOutput,
                to: videoInput,
                adaptor: pixelBufferAdaptor,
                duration: configuration.duration,
                progressHandler: progressHandler
            )
            videoInput.markAsFinished()

            if let audioInput, let audioOutput {
                try await writeAudioSamples(
                    from: audioOutput,
                    to: audioInput
                )
                audioInput.markAsFinished()
            }
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }

        if reader.status == .failed {
            writer.cancelWriting()
            throw reader.error ?? NSError(
                domain: "AV1Transcoder",
                code: -10,
                userInfo: [NSLocalizedDescriptionKey: "AV1 reader failed during H.265 conversion."]
            )
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: configuration.outputURL.path) else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -11,
                userInfo: [NSLocalizedDescriptionKey: "H.265 output file was not finalized."]
            )
        }
    }

    private static func writeVideoSamples(
        from output: AVAssetReaderTrackOutput,
        to input: AVAssetWriterInput,
        adaptor: AVAssetWriterInputPixelBufferAdaptor,
        duration: CMTime,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        guard let pool = adaptor.pixelBufferPool else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -12,
                userInfo: [NSLocalizedDescriptionKey: "Missing video pixel buffer pool."]
            )
        }

        let durationSeconds = max(duration.seconds, 0.001)
        var wroteAnyFrame = false

        while true {
            try throwIfCancelled()

            guard input.isReadyForMoreMediaData else {
                try await Task.sleep(nanoseconds: 2_000_000)
                continue
            }

            guard let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }
            guard let sourcePixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
                  let destinationPixelBuffer = makePixelBuffer(from: pool) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -13,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to prepare a video frame for H.265 encoding."]
                )
            }

            guard copyPixelBuffer(sourcePixelBuffer, to: destinationPixelBuffer) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -14,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to copy an AV1 frame into the H.265 buffer."]
                )
            }

            let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            guard adaptor.append(destinationPixelBuffer, withPresentationTime: presentationTime) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -15,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to append a video frame to the H.265 writer."]
                )
            }

            wroteAnyFrame = true
            let progress = min(max(presentationTime.seconds / durationSeconds, 0.02), 0.98)
            await progressHandler(progress)
        }

        guard wroteAnyFrame else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -16,
                userInfo: [NSLocalizedDescriptionKey: "The AV1 source did not produce any video frames."]
            )
        }
    }

    private static func writeAudioSamples(
        from output: AVAssetReaderTrackOutput,
        to input: AVAssetWriterInput
    ) async throws {
        while true {
            try throwIfCancelled()

            guard input.isReadyForMoreMediaData else {
                try await Task.sleep(nanoseconds: 2_000_000)
                continue
            }

            guard let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }

            guard input.append(sampleBuffer) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -17,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to append audio samples to the H.265 writer."]
                )
            }
        }
    }

    fileprivate static func throwIfCancelled() throws {
        if Task.isCancelled {
            throw AV1HEVCTranscodeCancellationError()
        }
    }

    private static func readerOutputSettings() -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
    }

    private static func pixelBufferAttributes(size: CGSize) -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(max(size.width.rounded(), 1)),
            kCVPixelBufferHeightKey as String: Int(max(size.height.rounded(), 1)),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
    }

    fileprivate static func writerVideoOutputSettings(
        encodedSize: CGSize,
        renderSize: CGSize
    ) -> [String: Any] {
        let width = Int(max(encodedSize.width.rounded(), 2))
        let height = Int(max(encodedSize.height.rounded(), 2))
        let bitrate = max(Int(renderSize.width * renderSize.height * 6), 2_000_000)
        return [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate
            ]
        ]
    }

    private static func makePixelBuffer(from pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }

    private static func copyPixelBuffer(_ source: CVPixelBuffer, to destination: CVPixelBuffer) -> Bool {
        CVPixelBufferLockBaseAddress(source, .readOnly)
        CVPixelBufferLockBaseAddress(destination, [])
        defer {
            CVPixelBufferUnlockBaseAddress(destination, [])
            CVPixelBufferUnlockBaseAddress(source, .readOnly)
        }

        guard let sourceBase = CVPixelBufferGetBaseAddress(source),
              let destinationBase = CVPixelBufferGetBaseAddress(destination) else {
            return false
        }

        let rows = min(CVPixelBufferGetHeight(source), CVPixelBufferGetHeight(destination))
        let sourceBytesPerRow = CVPixelBufferGetBytesPerRow(source)
        let destinationBytesPerRow = CVPixelBufferGetBytesPerRow(destination)
        let bytesPerRow = min(sourceBytesPerRow, destinationBytesPerRow)

        for row in 0..<rows {
            memcpy(
                destinationBase.advanced(by: row * destinationBytesPerRow),
                sourceBase.advanced(by: row * sourceBytesPerRow),
                bytesPerRow
            )
        }
        return true
    }
}

private enum AV1VLCVideoOnlyHEVCTranscoder {
    static func transcode(
        sourceURL: URL,
        configuration: AV1HEVCVLCConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        try? FileManager.default.createDirectory(
            at: configuration.videoOnlyOutputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: configuration.videoOnlyOutputURL)

        let writer = try AVAssetWriter(
            outputURL: configuration.videoOnlyOutputURL,
            fileType: configuration.outputFileType
        )
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: AV1ReaderWriterHEVCTranscoder.writerVideoOutputSettings(
                encodedSize: configuration.targetSize,
                renderSize: configuration.targetSize
            )
        )
        videoInput.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(max(configuration.targetSize.width.rounded(), 2)),
                kCVPixelBufferHeightKey as String: Int(max(configuration.targetSize.height.rounded(), 2)),
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
            ]
        )

        guard writer.canAdd(videoInput) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -60,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add the libVLC H.265 video input."]
            )
        }
        writer.add(videoInput)
        guard writer.startWriting() else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -61,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the libVLC H.265 writer."]
            )
        }
        writer.startSession(atSourceTime: .zero)

        let context = AV1VLCFrameWriterContext(
            writer: writer,
            videoInput: videoInput,
            adaptor: adaptor,
            targetSize: configuration.targetSize,
            frameDuration: configuration.frameDuration,
            expectedFrameCount: configuration.expectedFrameCount,
            progressHandler: progressHandler
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let instance = try makeInstance()
        let media = try makeMedia(sourceURL: sourceURL)
        guard let player = libvlc_media_player_new_from_media(instance, media) else {
            libvlc_media_release(media)
            libvlc_release(instance)
            Unmanaged<AV1VLCFrameWriterContext>.fromOpaque(opaque).release()
            throw NSError(
                domain: "AV1Transcoder",
                code: -62,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the libVLC AV1 player."]
            )
        }

        defer {
            context.requestCancellation()
            _ = libvlc_media_player_stop_async(player)
            waitForVLCQuiescence(player)
            libvlc_video_set_callbacks(player, nil, nil, nil, nil)
            context.clearDecodePool()
            libvlc_media_player_release(player)
            libvlc_media_release(media)
            libvlc_release(instance)
            Unmanaged<AV1VLCFrameWriterContext>.fromOpaque(opaque).release()
        }

        libvlc_video_set_callbacks(
            player,
            av1VLCLockCallback,
            av1VLCUnlockCallback,
            av1VLCDisplayCallback,
            opaque
        )
        libvlc_video_set_format_callbacks(
            player,
            av1VLCFormatCallback,
            av1VLCCleanupCallback
        )

        guard libvlc_media_player_play(player) == 0 else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -64,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the libVLC AV1 decoder."]
            )
        }

        let startUptime = ProcessInfo.processInfo.systemUptime
        var stopRequested = false
        var sawAnyFrame = false
        var lastObservedFrameCount = 0
        var lastFrameProgressUptime = startUptime
        var lastLoggedFrameCount = 0
        var didLogStallState = false

        while true {
            try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()

            if let error = context.snapshotError() {
                throw error
            }

            let frameCount = context.currentFrameCount
            if frameCount > 0 {
                sawAnyFrame = true
            }
            if frameCount != lastObservedFrameCount {
                lastObservedFrameCount = frameCount
                lastFrameProgressUptime = ProcessInfo.processInfo.systemUptime
                didLogStallState = false
            }
            if frameCount >= lastLoggedFrameCount + 180 {
                lastLoggedFrameCount = frameCount
                AutomationLogger.shared.log(
                    "av1_transcode_vlc_progress",
                    fields: [
                        "frame_count": .int(frameCount),
                        "expected_frame_count": .int(configuration.expectedFrameCount)
                    ]
                )
            }

            if context.didReachExpectedFrameCount, !stopRequested {
                stopRequested = true
                _ = libvlc_media_player_stop_async(player)
            }

            let state = libvlc_media_player_get_state(player)
            let hasVout = libvlc_media_player_has_vout(player) > 0
            if sawAnyFrame {
                let playbackPosition = libvlc_media_player_get_position(player)
                let playbackTimeMilliseconds = libvlc_media_player_get_time(player)
                let playbackTimeSeconds = playbackTimeMilliseconds > 0
                    ? Double(playbackTimeMilliseconds) / 1000.0
                    : 0
                let idleDuration = ProcessInfo.processInfo.systemUptime - lastFrameProgressUptime
                if (state == libvlc_Stopped || state == libvlc_Stopping),
                   idleDuration > max(0.5, configuration.frameDuration.seconds * 6) {
                    break
                }
                if stopRequested,
                   idleDuration > max(1.0, configuration.frameDuration.seconds * 12) {
                    break
                }
                let isNearPlaybackEnd = playbackPosition >= 0.995
                    || playbackTimeSeconds >= max(configuration.duration.seconds - 0.25, 0)
                if idleDuration > max(0.75, configuration.frameDuration.seconds * 10),
                   !didLogStallState {
                    didLogStallState = true
                    AutomationLogger.shared.log(
                        "av1_transcode_vlc_stall",
                        fields: [
                            "frame_count": .int(frameCount),
                            "expected_frame_count": .int(configuration.expectedFrameCount),
                            "state_raw": .int(Int(state.rawValue)),
                            "has_vout": .bool(hasVout),
                            "playback_position": .double(playbackPosition),
                            "playback_time_seconds": .double(playbackTimeSeconds),
                            "stop_requested": .bool(stopRequested)
                        ]
                    )
                }
                if isNearPlaybackEnd,
                   idleDuration > max(0.5, configuration.frameDuration.seconds * 6) {
                    break
                }
            }

            if state == libvlc_Error {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -65,
                    userInfo: [NSLocalizedDescriptionKey: "libVLC failed while decoding the AV1 source."]
                )
            }

            if !sawAnyFrame,
               ProcessInfo.processInfo.systemUptime - startUptime > 12 {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -66,
                    userInfo: [NSLocalizedDescriptionKey: "libVLC did not produce any AV1 video frames."]
                )
            }

            try await Task.sleep(nanoseconds: 50_000_000)
        }

        if let error = context.snapshotError() {
            throw error
        }
        try await context.finishWriting()
    }

    private static func makeInstance() throws -> OpaquePointer {
        let arguments = [
            "--no-video-title-show",
            "--no-snapshot-preview",
            "--avcodec-hw=none"
        ]
        let cArguments = arguments.map { strdup($0) }
        defer {
            for pointer in cArguments {
                free(pointer)
            }
        }

        let opaqueArguments = cArguments.map { UnsafePointer<CChar>($0) }
        let instance = opaqueArguments.withUnsafeBufferPointer { buffer -> OpaquePointer? in
            libvlc_new(Int32(buffer.count), buffer.baseAddress)
        }
        guard let instance else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -66,
                userInfo: [NSLocalizedDescriptionKey: "Failed to initialize the libVLC software decoder."]
            )
        }
        return instance
    }

    private static func makeMedia(sourceURL: URL) throws -> OpaquePointer {
        let media: OpaquePointer? = if sourceURL.isFileURL {
            sourceURL.path.withCString { libvlc_media_new_path($0) }
        } else {
            sourceURL.absoluteString.withCString { libvlc_media_new_location($0) }
        }

        guard let media else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -67,
                userInfo: [NSLocalizedDescriptionKey: "Failed to open the AV1 source in libVLC."]
            )
        }

        libvlc_media_add_option(media, ":no-audio")
        libvlc_media_add_option(media, ":no-sub-autodetect-file")
        libvlc_media_add_option(media, ":no-snapshot-preview")
        libvlc_media_add_option(media, ":avcodec-hw=none")
        libvlc_media_add_option(media, ":no-drop-late-frames")
        libvlc_media_add_option(media, ":no-skip-frames")
        return media
    }

    private static func waitForVLCQuiescence(_ player: OpaquePointer) {
        let deadline = ProcessInfo.processInfo.systemUptime + 1.5
        while ProcessInfo.processInfo.systemUptime < deadline {
            let state = libvlc_media_player_get_state(player)
            if (state == libvlc_Stopped || state == libvlc_Stopping || state == libvlc_Error),
               libvlc_media_player_has_vout(player) == 0 {
                return
            }
            usleep(20_000)
        }
    }
}

private enum AV1ImageGeneratorHEVCTranscoder {
    static func transcode(
        sourceURL: URL,
        configuration: AV1HEVCVLCConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        try? FileManager.default.createDirectory(
            at: configuration.videoOnlyOutputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: configuration.videoOnlyOutputURL)

        let writer = try AVAssetWriter(
            outputURL: configuration.videoOnlyOutputURL,
            fileType: configuration.outputFileType
        )
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: AV1ReaderWriterHEVCTranscoder.writerVideoOutputSettings(
                encodedSize: configuration.targetSize,
                renderSize: configuration.targetSize
            )
        )
        videoInput.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(max(configuration.targetSize.width.rounded(), 2)),
                kCVPixelBufferHeightKey as String: Int(max(configuration.targetSize.height.rounded(), 2)),
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
            ]
        )

        guard writer.canAdd(videoInput) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -71,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add the frame-generator H.265 video input."]
            )
        }
        writer.add(videoInput)
        guard writer.startWriting() else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -72,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the frame-generator H.265 writer."]
            )
        }
        writer.startSession(atSourceTime: .zero)

        guard let pixelBufferPool = adaptor.pixelBufferPool else {
            writer.cancelWriting()
            throw NSError(
                domain: "AV1Transcoder",
                code: -73,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the frame-generator pixel buffer pool."]
            )
        }

        let asset = AVURLAsset(url: sourceURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        let ciContext = CIContext(options: [.cacheIntermediates: false])
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let frameRect = CGRect(origin: .zero, size: configuration.targetSize)
        let durationSeconds = max(configuration.duration.seconds, configuration.frameDuration.seconds, 0.001)
        let estimatedFrameCount = max(configuration.expectedFrameCount, 1)
        var wroteAnyFrame = false

        do {
            for frameIndex in 0..<estimatedFrameCount {
                try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()

                while !videoInput.isReadyForMoreMediaData {
                    try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()
                    try await Task.sleep(nanoseconds: 2_000_000)
                }

                let presentationTime = CMTimeMultiply(
                    configuration.frameDuration,
                    multiplier: Int32(frameIndex)
                )
                if presentationTime.seconds >= durationSeconds + configuration.frameDuration.seconds {
                    break
                }

                let cgImage = try await generator.image(at: presentationTime).image

                var pixelBuffer: CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(
                    kCFAllocatorDefault,
                    pixelBufferPool,
                    &pixelBuffer
                ) == kCVReturnSuccess,
                let pixelBuffer else {
                    throw NSError(
                        domain: "AV1Transcoder",
                        code: -74,
                        userInfo: [NSLocalizedDescriptionKey: "Failed to allocate a frame-generator pixel buffer."]
                    )
                }

                let sourceImage = CIImage(cgImage: cgImage)
                let sourceExtent = sourceImage.extent
                let scaleX = frameRect.width / max(sourceExtent.width, 1)
                let scaleY = frameRect.height / max(sourceExtent.height, 1)
                let renderImage = sourceImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
                ciContext.render(renderImage, to: pixelBuffer, bounds: frameRect, colorSpace: colorSpace)

                guard adaptor.append(pixelBuffer, withPresentationTime: presentationTime) else {
                    throw writer.error ?? NSError(
                        domain: "AV1Transcoder",
                        code: -75,
                        userInfo: [NSLocalizedDescriptionKey: "Failed to append a frame-generator video frame to the H.265 writer."]
                    )
                }

                wroteAnyFrame = true
                await progressHandler(min(max(Double(frameIndex + 1) / Double(estimatedFrameCount), 0), 1))
            }
        } catch {
            generator.cancelAllCGImageGeneration()
            writer.cancelWriting()
            throw error
        }

        generator.cancelAllCGImageGeneration()

        guard wroteAnyFrame else {
            writer.cancelWriting()
            throw NSError(
                domain: "AV1Transcoder",
                code: -76,
                userInfo: [NSLocalizedDescriptionKey: "The AV1 source did not produce any frame-generator video frames."]
            )
        }

        videoInput.markAsFinished()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: configuration.videoOnlyOutputURL.path) else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -77,
                userInfo: [NSLocalizedDescriptionKey: "Frame-generator H.265 output file was not finalized."]
            )
        }
    }
}

private final class AV1VLCFrameWriterContext: @unchecked Sendable {
    nonisolated(unsafe) private let writer: AVAssetWriter
    nonisolated(unsafe) private let videoInput: AVAssetWriterInput
    nonisolated(unsafe) private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let targetSize: CGSize
    private let frameDuration: CMTime
    private let expectedFrameCount: Int
    private let progressFrameInterval: Int
    nonisolated(unsafe) private let progressHandler: (Double) async -> Void
    private let stateLock = NSLock()
    private let writerQueue = DispatchQueue(label: "com.taption.av1.vlc.writer")

    nonisolated(unsafe) private var decodePool: CVPixelBufferPool?
    nonisolated(unsafe) private var currentFrameCountStorage = 0
    nonisolated(unsafe) private var lastProgressFrameStorage = 0
    nonisolated(unsafe) private var didWriteAnyFrame = false
    nonisolated(unsafe) private var pendingError: Error?
    nonisolated(unsafe) private var cancellationRequested = false

    init(
        writer: AVAssetWriter,
        videoInput: AVAssetWriterInput,
        adaptor: AVAssetWriterInputPixelBufferAdaptor,
        targetSize: CGSize,
        frameDuration: CMTime,
        expectedFrameCount: Int,
        progressHandler: @escaping (Double) async -> Void
    ) {
        self.writer = writer
        self.videoInput = videoInput
        self.adaptor = adaptor
        self.targetSize = targetSize
        self.frameDuration = frameDuration
        self.expectedFrameCount = expectedFrameCount
        self.progressFrameInterval = max(1, expectedFrameCount / 100)
        self.progressHandler = progressHandler
    }

    nonisolated var currentFrameCount: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return currentFrameCountStorage
    }

    nonisolated var didReachExpectedFrameCount: Bool {
        currentFrameCount >= expectedFrameCount
    }

    nonisolated func snapshotError() -> Error? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return pendingError
    }

    nonisolated func requestCancellation() {
        stateLock.lock()
        cancellationRequested = true
        stateLock.unlock()
    }

    nonisolated func clearDecodePool() {
        stateLock.lock()
        decodePool = nil
        stateLock.unlock()
    }

    nonisolated func prepareDecodePoolFormat() -> (width: UInt32, height: UInt32, pitch: UInt32)? {
        let width = Int(max(targetSize.width.rounded(), 2))
        let height = Int(max(targetSize.height.rounded(), 2))

        let pool: CVPixelBufferPool? = {
            stateLock.lock()
            defer { stateLock.unlock() }
            if let decodePool {
                return decodePool
            }
            let poolAttributes: [String: Any] = [
                kCVPixelBufferPoolMinimumBufferCountKey as String: 6
            ]
            let pixelBufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
            ]

            var newPool: CVPixelBufferPool?
            let status = CVPixelBufferPoolCreate(
                kCFAllocatorDefault,
                poolAttributes as CFDictionary,
                pixelBufferAttributes as CFDictionary,
                &newPool
            )
            guard status == kCVReturnSuccess else {
                return nil
            }
            decodePool = newPool
            return newPool
        }()

        guard let pool else { return nil }
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess,
              let pixelBuffer else {
            return nil
        }
        let pitch = UInt32(CVPixelBufferGetBytesPerRow(pixelBuffer))
        return (width: UInt32(width), height: UInt32(height), pitch: pitch)
    }

    nonisolated func makeDecodePixelBuffer() -> CVPixelBuffer? {
        stateLock.lock()
        let pool = decodePool
        stateLock.unlock()
        guard let pool else { return nil }

        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }

    nonisolated func appendDecodedPixelBuffer(_ pixelBuffer: CVPixelBuffer) {
        writerQueue.sync {
            stateLock.lock()
            let shouldAbort = cancellationRequested || pendingError != nil || currentFrameCountStorage >= expectedFrameCount
            stateLock.unlock()
            guard !shouldAbort else { return }

            while !videoInput.isReadyForMoreMediaData {
                stateLock.lock()
                let cancelled = cancellationRequested || pendingError != nil
                stateLock.unlock()
                if cancelled {
                    return
                }
                usleep(2_000)
            }

            stateLock.lock()
            let frameIndex = currentFrameCountStorage
            stateLock.unlock()

            let presentationTime = CMTimeMultiply(frameDuration, multiplier: Int32(frameIndex))
            guard adaptor.append(pixelBuffer, withPresentationTime: presentationTime) else {
                let error = writer.error ?? NSError(
                    domain: "AV1Transcoder",
                    code: -68,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to append a libVLC-decoded AV1 frame to the H.265 writer."]
                )
                stateLock.lock()
                pendingError = error
                stateLock.unlock()
                return
            }

            stateLock.lock()
            currentFrameCountStorage += 1
            didWriteAnyFrame = true
            let currentFrameCount = currentFrameCountStorage
            let shouldReportProgress = currentFrameCount >= expectedFrameCount
                || currentFrameCount - lastProgressFrameStorage >= progressFrameInterval
            if shouldReportProgress {
                lastProgressFrameStorage = currentFrameCount
            }
            let progress = shouldReportProgress
                ? Double(currentFrameCount) / Double(max(expectedFrameCount, 1))
                : nil
            stateLock.unlock()
            if let progress {
                Task {
                    await progressHandler(min(max(progress, 0), 1))
                }
            }
        }
    }

    nonisolated func finishWriting() async throws {
        let finishError: Error? = writerQueue.sync {
            stateLock.lock()
            let pending = pendingError
            let wroteAnyFrame = didWriteAnyFrame
            stateLock.unlock()

            if let pending {
                return pending
            }
            guard wroteAnyFrame else {
                return NSError(
                    domain: "AV1Transcoder",
                    code: -69,
                    userInfo: [NSLocalizedDescriptionKey: "libVLC did not produce any AV1 frames for H.265 conversion."]
                )
            }
            videoInput.markAsFinished()
            return nil
        }

        if let finishError {
            writer.cancelWriting()
            throw finishError
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: writer.outputURL.path) else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -70,
                userInfo: [NSLocalizedDescriptionKey: "libVLC H.265 output file was not finalized."]
            )
        }
    }
}

nonisolated private func av1VLCFrameWriterContext(
    from opaque: UnsafeMutableRawPointer?
) -> AV1VLCFrameWriterContext? {
    guard let opaque else { return nil }
    return Unmanaged<AV1VLCFrameWriterContext>.fromOpaque(opaque).takeUnretainedValue()
}

nonisolated func av1VLCFormatCallback(
    opaque: UnsafeMutablePointer<UnsafeMutableRawPointer?>?,
    chroma: UnsafeMutablePointer<CChar>?,
    width: UnsafeMutablePointer<UInt32>?,
    height: UnsafeMutablePointer<UInt32>?,
    pitches: UnsafeMutablePointer<UInt32>?,
    lines: UnsafeMutablePointer<UInt32>?
) -> UInt32 {
    guard let opaque,
          let contextOpaque = opaque.pointee,
          let context = av1VLCFrameWriterContext(from: contextOpaque),
          let chroma,
          let width,
          let height,
          let pitches,
          let lines,
          let format = context.prepareDecodePoolFormat() else {
        return 0
    }

    width.pointee = format.width
    height.pointee = format.height
    pitches.pointee = format.pitch
    lines.pointee = format.height

    let bgra: (CChar, CChar, CChar, CChar) = (0x42, 0x47, 0x52, 0x41)
    chroma[0] = bgra.0
    chroma[1] = bgra.1
    chroma[2] = bgra.2
    chroma[3] = bgra.3
    return 6
}

nonisolated func av1VLCCleanupCallback(opaque: UnsafeMutableRawPointer?) {
    av1VLCFrameWriterContext(from: opaque)?.clearDecodePool()
}

nonisolated func av1VLCLockCallback(
    opaque: UnsafeMutableRawPointer?,
    planes: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
) -> UnsafeMutableRawPointer? {
    guard let context = av1VLCFrameWriterContext(from: opaque),
          let planes,
          let pixelBuffer = context.makeDecodePixelBuffer() else {
        return nil
    }

    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    planes[0] = CVPixelBufferGetBaseAddress(pixelBuffer)
    return Unmanaged.passRetained(pixelBuffer as AnyObject).toOpaque()
}

nonisolated func av1VLCUnlockCallback(
    opaque _: UnsafeMutableRawPointer?,
    picture: UnsafeMutableRawPointer?,
    planes _: UnsafePointer<UnsafeMutableRawPointer?>?
) {
    guard let picture else { return }
    let pixelBuffer = Unmanaged<AnyObject>.fromOpaque(picture).takeUnretainedValue() as! CVPixelBuffer
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
}

nonisolated func av1VLCDisplayCallback(
    opaque: UnsafeMutableRawPointer?,
    picture: UnsafeMutableRawPointer?
) {
    guard let picture,
          let context = av1VLCFrameWriterContext(from: opaque) else {
        return
    }
    let pixelBuffer = Unmanaged<AnyObject>.fromOpaque(picture).takeRetainedValue() as! CVPixelBuffer
    context.appendDecodedPixelBuffer(pixelBuffer)
}
