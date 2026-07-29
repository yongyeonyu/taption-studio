import AVFoundation
import CoreGraphics
import Foundation
import QuartzCore

nonisolated struct AVAssetExportSessionFeasibilityReport: Equatable, Sendable {
    var isFeasible: Bool
    var selectedPreset: String?
    var outputFileType: String
    var compatibleFileTypes: [String]
    var videoTrackCount: Int
    var audioTrackCount: Int
    var naturalSize: CGSize
    var nominalFrameRate: Double
    var durationSeconds: Double
    var failureReason: AVAssetExportSessionFeasibilityFailure?
}

nonisolated enum AVAssetExportSessionFeasibilityFailure: String, Equatable, Sendable {
    case missingVideoTrack
    case exportSessionUnavailable
    case unsupportedFileType
    case videoCompositionUnavailable
    case exportFailed
}

enum AVAssetExportSessionFeasibility {
    nonisolated static let presetCandidates = [
        AVAssetExportPresetMediumQuality,
        AVAssetExportPreset1280x720,
        AVAssetExportPreset1920x1080,
        AVAssetExportPresetHighestQuality
    ]

    nonisolated static func evaluate(
        asset: AVAsset,
        outputFileType: AVFileType = .mp4,
        requireVideoComposition: Bool = true
    ) async -> AVAssetExportSessionFeasibilityReport {
        let metadata = await metadata(for: asset)
        guard metadata.videoTrackCount > 0 else {
            return makeReport(
                metadata: metadata,
                outputFileType: outputFileType,
                isFeasible: false,
                selectedPreset: nil,
                compatibleFileTypes: [],
                failureReason: .missingVideoTrack
            )
        }

        var videoComposition: AVMutableVideoComposition?
        if requireVideoComposition {
            videoComposition = await makeSubtitleOverlayVideoComposition(asset: asset)
            guard videoComposition != nil else {
                return makeReport(
                    metadata: metadata,
                    outputFileType: outputFileType,
                    isFeasible: false,
                    selectedPreset: nil,
                    compatibleFileTypes: [],
                    failureReason: .videoCompositionUnavailable
                )
            }
        }

        var sawExportSession = false
        var lastCompatibleFileTypes: [String] = []
        for preset in presetCandidates {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                continue
            }
            sawExportSession = true
            if let videoComposition {
                session.videoComposition = videoComposition
            }

            let compatibleFileTypes = session.supportedFileTypes.map(\.rawValue).sorted()
            lastCompatibleFileTypes = compatibleFileTypes
            guard session.supportedFileTypes.contains(outputFileType) else {
                continue
            }

            return makeReport(
                metadata: metadata,
                outputFileType: outputFileType,
                isFeasible: true,
                selectedPreset: preset,
                compatibleFileTypes: compatibleFileTypes,
                failureReason: nil
            )
        }

        return makeReport(
            metadata: metadata,
            outputFileType: outputFileType,
            isFeasible: false,
            selectedPreset: nil,
            compatibleFileTypes: lastCompatibleFileTypes,
            failureReason: sawExportSession ? .unsupportedFileType : .exportSessionUnavailable
        )
    }

    nonisolated static func exportCompatibilityProof(
        asset: AVAsset,
        outputURL: URL,
        outputFileType: AVFileType = .mp4
    ) async -> AVAssetExportSessionFeasibilityReport {
        let exportAsset = await makeExportComposition(from: asset) ?? asset
        let feasibility = await evaluate(
            asset: exportAsset,
            outputFileType: outputFileType,
            requireVideoComposition: false
        )
        guard feasibility.isFeasible, let selectedPreset = feasibility.selectedPreset else {
            return feasibility
        }
        guard let session = AVAssetExportSession(asset: exportAsset, presetName: selectedPreset) else {
            return feasibility.replacing(isFeasible: false, failureReason: .exportSessionUnavailable)
        }

        try? FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: outputURL)
        session.outputURL = outputURL
        session.outputFileType = outputFileType
        session.shouldOptimizeForNetworkUse = true

        do {
            try await session.export(to: outputURL, as: outputFileType)
        } catch {
            return feasibility.replacing(isFeasible: false, failureReason: .exportFailed)
        }

        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            return feasibility.replacing(isFeasible: false, failureReason: .exportFailed)
        }
        return feasibility
    }

    nonisolated static func makeExportComposition(from asset: AVAsset) async -> AVMutableComposition? {
        let tracks = try? await asset.load(.tracks)
        guard let sourceVideoTrack = tracks?.first(where: { $0.mediaType == .video }) else {
            return nil
        }

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            return nil
        }

        let duration = (try? await asset.load(.duration)) ?? .zero
        let timeRange = CMTimeRange(start: .zero, duration: validDuration(duration))
        let preferredTransform = (try? await sourceVideoTrack.load(.preferredTransform)) ?? .identity
        do {
            try videoTrack.insertTimeRange(timeRange, of: sourceVideoTrack, at: .zero)
            videoTrack.preferredTransform = preferredTransform
        } catch {
            return nil
        }

        let audioTracks = tracks?.filter { $0.mediaType == .audio } ?? []
        for audioTrack in audioTracks {
            guard let compositionAudioTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else {
                continue
            }
            try? compositionAudioTrack.insertTimeRange(timeRange, of: audioTrack, at: .zero)
        }

        return composition
    }

    nonisolated static func makeSubtitleOverlayVideoComposition(
        asset: AVAsset,
        overlayText: String = "Subtitle Preview",
        fps: Double? = nil
    ) async -> AVMutableVideoComposition? {
        let tracks = try? await asset.load(.tracks)
        guard let videoTrack = tracks?.first(where: { $0.mediaType == .video }) else {
            return nil
        }

        let trackLoaded = try? await videoTrack.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let naturalSize = trackLoaded?.0 ?? .zero
        let preferredTransform = trackLoaded?.1 ?? .identity
        let nominalFrameRate = trackLoaded?.2 ?? 0
        let renderSize = BurnedSubtitleVideoExportRenderer.normalizedRenderSize(
            naturalSize: naturalSize,
            preferredTransform: preferredTransform
        )
        guard renderSize.width > 0, renderSize.height > 0 else {
            return nil
        }

        let composition = AVMutableVideoComposition()
        composition.renderSize = renderSize
        composition.frameDuration = frameDuration(
            requestedFPS: fps,
            trackFPS: Double(nominalFrameRate)
        )

        let duration = (try? await asset.load(.duration)) ?? .zero
        let validDuration = validDuration(duration)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: validDuration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(
            BurnedSubtitleVideoExportRenderer.normalizedVideoTransform(
                naturalSize: naturalSize,
                preferredTransform: preferredTransform
            ),
            at: .zero
        )
        instruction.layerInstructions = [layerInstruction]
        composition.instructions = [instruction]

        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)

        let videoLayer = CALayer()
        videoLayer.frame = parentLayer.frame
        parentLayer.addSublayer(videoLayer)

        let subtitleLayer = makeSubtitleLayer(text: overlayText, renderSize: renderSize)
        parentLayer.addSublayer(subtitleLayer)

        composition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )
        return composition
    }

    private nonisolated static func metadata(for asset: AVAsset) async -> MediaMetadata {
        let tracks = (try? await asset.load(.tracks)) ?? []
        let videoTracks = tracks.filter { $0.mediaType == .video }
        let audioTracks = tracks.filter { $0.mediaType == .audio }
        let videoTrack = videoTracks.first
        let duration = (try? await asset.load(.duration)) ?? .zero
        let videoTrackLoaded = try? await videoTrack?.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        return MediaMetadata(
            videoTrackCount: videoTracks.count,
            audioTrackCount: audioTracks.count,
            naturalSize: normalizedRenderSize(
                naturalSize: videoTrackLoaded?.0 ?? .zero,
                preferredTransform: videoTrackLoaded?.1 ?? .identity
            ),
            nominalFrameRate: Double(videoTrackLoaded?.2 ?? 0),
            durationSeconds: FrameTimeQuantizer.seconds(from: validDuration(duration))
        )
    }

    private nonisolated static func makeReport(
        metadata: MediaMetadata,
        outputFileType: AVFileType,
        isFeasible: Bool,
        selectedPreset: String?,
        compatibleFileTypes: [String],
        failureReason: AVAssetExportSessionFeasibilityFailure?
    ) -> AVAssetExportSessionFeasibilityReport {
        AVAssetExportSessionFeasibilityReport(
            isFeasible: isFeasible,
            selectedPreset: selectedPreset,
            outputFileType: outputFileType.rawValue,
            compatibleFileTypes: compatibleFileTypes,
            videoTrackCount: metadata.videoTrackCount,
            audioTrackCount: metadata.audioTrackCount,
            naturalSize: metadata.naturalSize,
            nominalFrameRate: metadata.nominalFrameRate,
            durationSeconds: metadata.durationSeconds,
            failureReason: failureReason
        )
    }

    private nonisolated static func normalizedRenderSize(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform
    ) -> CGSize {
        BurnedSubtitleVideoExportRenderer.normalizedRenderSize(
            naturalSize: naturalSize,
            preferredTransform: preferredTransform
        )
    }

    private nonisolated static func frameDuration(requestedFPS: Double?, trackFPS: Double) -> CMTime {
        let fps = [requestedFPS ?? 0, trackFPS, 30]
            .first { $0.isFinite && $0 > 0 } ?? 30
        return CMTime(value: 1, timescale: CMTimeScale(max(fps.rounded(), 1)))
    }

    private nonisolated static func validDuration(_ duration: CMTime) -> CMTime {
        guard FrameTimeQuantizer.seconds(from: duration) > 0 else {
            return FrameTimeQuantizer.cmTime(seconds: 1, preferredTimescale: 600)
        }
        return duration
    }

    private nonisolated static func makeSubtitleLayer(text: String, renderSize: CGSize) -> CALayer {
        let fontSize = min(max(renderSize.height * 0.055, 18), 44)
        let horizontalPadding = fontSize * 0.85
        let verticalPadding = fontSize * 0.38
        let layerWidth = min(renderSize.width * 0.82, max(renderSize.width - 40, 1))
        let layerHeight = fontSize + verticalPadding * 2
        let layerFrame = CGRect(
            x: (renderSize.width - layerWidth) / 2,
            y: renderSize.height - layerHeight - max(renderSize.height * 0.09, 18),
            width: layerWidth,
            height: layerHeight
        )

        let backgroundLayer = CALayer()
        backgroundLayer.frame = layerFrame
        backgroundLayer.backgroundColor = CGColor(red: 0, green: 0, blue: 0, alpha: 0.68)
        backgroundLayer.cornerRadius = min(8, layerHeight * 0.18)
        backgroundLayer.masksToBounds = true

        let textLayer = CATextLayer()
        textLayer.frame = backgroundLayer.bounds.insetBy(dx: horizontalPadding, dy: verticalPadding)
        textLayer.string = text
        textLayer.alignmentMode = .center
        textLayer.truncationMode = .end
        textLayer.fontSize = fontSize
        textLayer.foregroundColor = CGColor(gray: 1, alpha: 1)
        textLayer.contentsScale = 2
        backgroundLayer.addSublayer(textLayer)
        return backgroundLayer
    }
}

private nonisolated struct MediaMetadata: Sendable {
    var videoTrackCount: Int
    var audioTrackCount: Int
    var naturalSize: CGSize
    var nominalFrameRate: Double
    var durationSeconds: Double
}

private extension AVAssetExportSessionFeasibilityReport {
    nonisolated func replacing(
        isFeasible: Bool,
        failureReason: AVAssetExportSessionFeasibilityFailure
    ) -> AVAssetExportSessionFeasibilityReport {
        AVAssetExportSessionFeasibilityReport(
            isFeasible: isFeasible,
            selectedPreset: selectedPreset,
            outputFileType: outputFileType,
            compatibleFileTypes: compatibleFileTypes,
            videoTrackCount: videoTrackCount,
            audioTrackCount: audioTrackCount,
            naturalSize: naturalSize,
            nominalFrameRate: nominalFrameRate,
            durationSeconds: durationSeconds,
            failureReason: failureReason
        )
    }
}
