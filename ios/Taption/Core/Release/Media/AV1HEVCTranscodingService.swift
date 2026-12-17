import AVFoundation
import CoreMedia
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
    case dav1dFrameStream = "dav1d_frame_stream"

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
        case .dav1dFrameStream:
            return "Converting AV1 video with dav1d software decode..."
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
        var didCompleteTranscode = false
        defer {
            if !didCompleteTranscode {
                discardActiveOutputFile()
            }
            clearActiveTranscodeState()
        }
        try TaptionTemporaryWorkspace.ensureDirectory(request.outputDirectory)
        let result = try await withAV1TranscodeSourceAsset(request.source) { asset in
            try await transcodeAV1ToHEVC(
                source: request.source,
                asset: asset,
                outputDirectory: request.outputDirectory,
                onEvent: onEvent
            )
        }
        didCompleteTranscode = true
        return result
    }

    nonisolated static func fourCharacterCode(_ code: FourCharCode) -> String {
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
            await prepareRetry(
                strategy: .avFoundationDirect,
                error: error,
                failureContextSource: .latestRecorded,
                onEvent: onEvent
            )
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
                await prepareRetry(
                    strategy: .avFoundationComposition,
                    error: error,
                    failureContextSource: .latestRecorded,
                    onEvent: onEvent
                )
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
                    await prepareRetry(
                        strategy: .assetReaderWriter,
                        error: error,
                        failureContextSource: .currentError,
                        onEvent: onEvent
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
                        await prepareRetry(
                            strategy: .imageGenerator,
                            error: error,
                            failureContextSource: .currentError,
                            onEvent: onEvent
                        )
                        await emit(.progress(0.04), to: onEvent)
                        await emit(.statusMessage("Switching to dav1d AV1 software decode..."), to: onEvent)
                        do {
                            let outputURL = try await performAV1HEVCDav1dExport(
                                for: source,
                                asset: asset,
                                outputDirectory: outputDirectory,
                                strategy: .dav1dFrameStream,
                                onEvent: onEvent
                            )
                            return AV1HEVCTranscodeResult(
                                outputURL: outputURL,
                                strategy: .dav1dFrameStream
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
        let profile = try await av1TranscodeVideoProfile(for: asset)
        let exportConfiguration = try await makeAV1HEVCExportSession(
            for: asset,
            outputDirectory: outputDirectory,
            profile: profile,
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

        let progressTask = AV1HEVCAVFoundationExportSupport.monitorProgress(exportSession) { [weak self] progress in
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

        do {
            try await validateAV1HEVCOutputContract(
                outputURL: outputURL,
                expectedDuration: profile.duration,
                expectedFPS: profile.fps,
                strategy: strategy
            )
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            recordFailureContext(error: error)
            throw error
        }

        return outputURL
    }

    private func runExportSession(
        _ exportSession: AVAssetExportSession,
        outputURL: URL,
        outputFileType: AVFileType
    ) async throws {
        do {
            try await AV1HEVCAVFoundationExportSupport.runExportSession(
                exportSession,
                outputURL: outputURL,
                outputFileType: outputFileType
            )
        } catch is AV1HEVCTranscodeCancellationError {
            throw AV1HEVCTranscodeCancellationError()
        } catch {
            // Keep failure ownership in the service so retry telemetry and temp cleanup stay synchronized.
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

        try await validateAV1HEVCOutputContract(
            outputURL: configuration.outputURL,
            expectedDuration: configuration.duration,
            expectedFPS: configuration.fps,
            strategy: strategy
        )

        await emit(.progress(0.99), to: onEvent)
        await emit(.statusMessage("Finalizing H.265 conversion..."), to: onEvent)
        return configuration.outputURL
    }

    private func performAV1HEVCDav1dExport(
        for source: AV1HEVCTranscodeSource,
        asset: AVAsset,
        outputDirectory: URL,
        strategy: AV1HEVCTranscodeStrategy,
        onEvent: AV1HEVCTranscodeEventHandler?
    ) async throws -> URL {
        let configuration = try await makeAV1HEVCFrameConfiguration(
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
                    preset: "dav1d_frame_stream",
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

            try await AV1Dav1dVideoOnlyHEVCTranscoder.transcode(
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
            try await self.validateAV1HEVCOutputContract(
                outputURL: finalURL,
                expectedDuration: configuration.duration,
                expectedFPS: configuration.fps,
                strategy: strategy
            )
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
        let configuration = try await makeAV1HEVCFrameConfiguration(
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
            try await self.validateAV1HEVCOutputContract(
                outputURL: finalURL,
                expectedDuration: configuration.duration,
                expectedFPS: configuration.fps,
                strategy: strategy
            )
            didFinalizeOutput = true
            await self.emit(.progress(0.99), to: onEvent)
            return finalURL
        }
    }

    private func makeAV1HEVCExportSession(
        for asset: AVAsset,
        outputDirectory: URL,
        profile: AV1TranscodeVideoProfile,
        applyVideoComposition: Bool
    ) async throws -> AV1HEVCExportSessionConfiguration {
        return try await AV1HEVCAVFoundationExportSupport.makeExportConfiguration(
            asset: asset,
            outputDirectory: outputDirectory,
            profile: profile,
            applyVideoComposition: applyVideoComposition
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
            .appendingPathExtension(AV1HEVCAVFoundationExportSupport.preferredPathExtension(for: outputFileType))
        return AV1HEVCReaderWriterConfiguration(
            asset: asset,
            videoTrack: profile.videoTrack,
            audioTrack: audioTrack,
            audioFormatHint: audioFormatHint,
            preferredTransform: profile.preferredTransform,
            encodedSize: profile.encodedSize,
            renderSize: profile.renderSize,
            duration: profile.duration,
            fps: profile.fps,
            outputURL: outputURL,
            outputFileType: outputFileType
        )
    }

    private func makeAV1HEVCFrameConfiguration(
        for asset: AVAsset,
        outputDirectory: URL
    ) async throws -> AV1HEVCFrameConfiguration {
        let profile = try await av1TranscodeVideoProfile(for: asset)
        let includesAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
        let outputFileType: AVFileType = .mp4
        let outputURL = outputDirectory
            .appendingPathComponent("transcoded_\(UUID().uuidString)")
            .appendingPathExtension(AV1HEVCAVFoundationExportSupport.preferredPathExtension(for: outputFileType))
        let videoOnlyOutputURL = outputDirectory
            .appendingPathComponent("transcoded_video_only_\(UUID().uuidString)")
            .appendingPathExtension(AV1HEVCAVFoundationExportSupport.preferredPathExtension(for: outputFileType))
        let targetSize = CGSize(
            width: CGFloat(profile.renderWidth),
            height: CGFloat(profile.renderHeight)
        )
        return AV1HEVCFrameConfiguration(
            preferredTransform: profile.preferredTransform,
            targetSize: targetSize,
            frameDuration: profile.frameDuration,
            fps: profile.fps,
            expectedFrameCount: max(
                1,
                FrameTimeQuantizer.frameCount(duration: profile.duration, fps: profile.fps)
            ),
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
            defer {
                if didAccess {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }
            let stagedSourceURL = try stageAV1TranscodeSourceFileToTemporaryURL(
                sourceURL,
                outputDirectory: outputDirectory
            )
            defer {
                try? FileManager.default.removeItem(at: stagedSourceURL)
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
            .appendingPathExtension(AV1HEVCAVFoundationExportSupport.preferredPathExtension(for: outputFileType))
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
        configuration: AV1HEVCFrameConfiguration,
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

        let presetName = await AV1HEVCAVFoundationExportSupport.firstCompatibleExportPreset(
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

        let progressTask = AV1HEVCAVFoundationExportSupport.monitorProgress(exportSession, onProgress: progressHandler)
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

    private func validateAV1HEVCOutputContract(
        outputURL: URL,
        expectedDuration: CMTime,
        expectedFPS: Double,
        strategy: AV1HEVCTranscodeStrategy
    ) async throws {
        let outputAsset = Self.previewAsset(for: outputURL)
        let outputDuration = try await outputAsset.load(.duration)
        let fps = FrameClockSync.normalizeFPS(expectedFPS)
        let expectedFrameCount = max(
            1,
            FrameTimeQuantizer.frameCount(duration: expectedDuration, fps: fps)
        )
        let outputFrameCount = FrameTimeQuantizer.frameCount(duration: outputDuration, fps: fps)
        let expectedDurationSeconds = FrameTimeQuantizer.seconds(from: expectedDuration)
        let outputDurationSeconds = FrameTimeQuantizer.seconds(from: outputDuration)
        let durationDelta = abs(outputDurationSeconds - expectedDurationSeconds)
        let frameToleranceSeconds = FrameTimeQuantizer.time(forFrameCount: 0.5, fps: fps)
        guard outputFrameCount == expectedFrameCount,
              durationDelta <= frameToleranceSeconds else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -18,
                userInfo: [
                    NSLocalizedDescriptionKey: "H.265 output did not preserve the AV1 source frame contract.",
                    "strategy": strategy.rawValue,
                    "expected_frame_count": expectedFrameCount,
                    "output_frame_count": outputFrameCount,
                    "expected_duration_seconds": expectedDurationSeconds,
                    "output_duration_seconds": outputDurationSeconds
                ]
            )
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
            frameDuration: FrameTimeQuantizer.frameDuration(fps: fps)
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

    private enum RetryFailureContextSource {
        case latestRecorded
        case currentError
    }

    @discardableResult
    private func prepareRetry(
        strategy: AV1HEVCTranscodeStrategy,
        error: Error,
        failureContextSource: RetryFailureContextSource,
        onEvent: AV1HEVCTranscodeEventHandler?
    ) async -> AV1HEVCTranscodeFailureContext {
        // Keep retry cleanup centralized so stale output/failure context cannot
        // drift between AVFoundation, reader/writer, image, and dav1d fallbacks.
        let failureContext: AV1HEVCTranscodeFailureContext
        switch failureContextSource {
        case .latestRecorded:
            failureContext = captureFailureContext(defaultingTo: error)
        case .currentError:
            failureContext = recordFailureContext(error: error)
        }
        discardActiveOutputFile()
        clearActiveTranscodeState()
        await emit(
            .retrying(
                AV1HEVCTranscodeRetryContext(
                    strategy: strategy,
                    reason: failureContext.error?.localizedDescription ?? error.localizedDescription,
                    statusRaw: failureContext.statusRaw,
                    errorDomain: failureContext.error?.domain ?? "",
                    errorCode: failureContext.error?.code ?? 0
                )
            ),
            to: onEvent
        )
        return failureContext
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
