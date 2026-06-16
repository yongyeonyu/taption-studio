import AVFoundation
import Foundation

enum AV1HEVCAVFoundationExportSupport {
    static func makeExportConfiguration(
        asset: AVAsset,
        outputDirectory: URL,
        profile: AV1TranscodeVideoProfile,
        applyVideoComposition: Bool
    ) async throws -> AV1HEVCExportSessionConfiguration {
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

    static func monitorProgress(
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

    static func runExportSession(
        _ exportSession: AVAssetExportSession,
        outputURL: URL,
        outputFileType: AVFileType
    ) async throws {
        do {
            try await exportSession.export(to: outputURL, as: outputFileType)
        } catch is CancellationError {
            throw AV1HEVCTranscodeCancellationError()
        }
    }

    static func firstCompatibleExportPreset(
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

    static func preferredPathExtension(for fileType: AVFileType) -> String {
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
}
