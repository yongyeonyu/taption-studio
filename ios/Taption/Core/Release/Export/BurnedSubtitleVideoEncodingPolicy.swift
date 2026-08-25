import AVFoundation
import Foundation
import TaptionVideoOutputKit

struct BurnedSubtitleVideoSourceProfile: Equatable, Sendable {
    let codec: String?
    let bitrate: Int?
    let colorPrimaries: String?
    let transferFunction: String?
    let hdrSummary: String?
    let bitDepth: Int?
    let chromaSubsampling: String?
    let pixelFormat: String?
    let resolutionWidth: Int
    let resolutionHeight: Int
    let fps: Double

    nonisolated var isAV1: Bool {
        guard let codec else { return false }
        let lowered = codec.lowercased()
        return lowered.contains("av1") || lowered.contains("av01")
    }

    nonisolated var isHDR: Bool {
        let summary = (hdrSummary ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let transfer = (transferFunction ?? "").lowercased()
        return summary.contains("hdr")
            || summary.contains("hlg")
            || summary.contains("pq")
            || summary.contains("dolby vision")
            || transfer.contains("hlg")
            || transfer.contains("pq")
            || transfer.contains("2084")
    }

    nonisolated var usesHLGTransfer: Bool {
        (transferFunction ?? "").localizedCaseInsensitiveContains("hlg")
            || (hdrSummary ?? "").localizedCaseInsensitiveContains("hlg")
    }

    nonisolated var prefersHEVCPipeline: Bool {
        if isAV1 {
            return true
        }
        if let codec, codec.localizedCaseInsensitiveContains("HEVC") {
            return true
        }
        if isHDR {
            return true
        }
        if let transferFunction {
            let lowered = transferFunction.lowercased()
            if lowered.contains("hlg") || lowered.contains("pq") {
                return true
            }
        }
        return false
    }

    nonisolated var requiresCompatibilityProxy: Bool {
        false
    }
}

enum BurnedSubtitleVideoOutputCodec: String, Equatable, Sendable {
    case h264
    case hevc

    nonisolated var codecType: CMVideoCodecType {
        switch self {
        case .h264: return kCMVideoCodecType_H264
        case .hevc: return kCMVideoCodecType_HEVC
        }
    }
}

/// Frozen quality contract for one export. The selected canvas and project FPS
/// stay authoritative; source profiles only decide the minimum codec, bit depth,
/// color intent and rate control needed to avoid lowering the best clip.
struct BurnedSubtitleVideoOutputQuality: Equatable, Sendable {
    let codec: BurnedSubtitleVideoOutputCodec
    let profileLevel: String
    let bitDepth: Int
    let colorSpace: HEVCEncodeParameters.ColorSpace
    let averageBitRate: Int
    let highestFidelitySourceIndex: Int
    let inspectedSourceCount: Int

    nonisolated var isHDR: Bool {
        colorSpace != .bt709
    }

    nonisolated var pixelFormat: OSType {
        bitDepth > 8
            ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            : kCVPixelFormatType_32BGRA
    }
}

struct BurnedSubtitleVideoDeviceProfile: Equatable, Sendable {
    let processorCount: Int
    let physicalMemoryBytes: UInt64
    let lowPowerModeEnabled: Bool
    let thermalStateRawValue: Int

    nonisolated var tierLabel: String {
        if processorCount >= 8, physicalMemoryBytes >= 6_000_000_000, !lowPowerModeEnabled, thermalStateRawValue < 2 {
            return "high"
        }
        if processorCount >= 6, physicalMemoryBytes >= 4_000_000_000, thermalStateRawValue < 3 {
            return "balanced"
        }
        return "safe"
    }
}

struct BurnedSubtitleVideoSessionPolicy: Equatable, Sendable {
    let presetCandidates: [String]
    let allowsMultiPass: Bool
    let shouldOptimizeForNetworkUse: Bool
    let progressPollNanoseconds: UInt64
}

enum BurnedSubtitleVideoEncodingPolicy {
    nonisolated static func sourceProfile(from metadata: VideoFileMetadata) -> BurnedSubtitleVideoSourceProfile {
        BurnedSubtitleVideoSourceProfile(
            codec: metadata.details.codec,
            bitrate: metadata.details.bitrate,
            colorPrimaries: metadata.details.colorPrimaries,
            transferFunction: metadata.details.transferFunction,
            hdrSummary: metadata.details.hdrSummary,
            bitDepth: metadata.details.videoBitDepth,
            chromaSubsampling: metadata.details.chromaSubsampling,
            pixelFormat: metadata.details.pixelFormat,
            resolutionWidth: Int(metadata.resolution.width.rounded()),
            resolutionHeight: Int(metadata.resolution.height.rounded()),
            fps: metadata.fps
        )
    }

    nonisolated static func outputQuality(
        sourceProfiles: [BurnedSubtitleVideoSourceProfile],
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        renderWidth: Int,
        renderHeight: Int,
        fps: Double,
        outputCodecOverride: BurnedSubtitleVideoOutputCodec? = nil
    ) -> BurnedSubtitleVideoOutputQuality {
        let profiles = sourceProfiles.isEmpty
            ? [BurnedSubtitleVideoSourceProfile(
                codec: nil,
                bitrate: nil,
                colorPrimaries: nil,
                transferFunction: nil,
                hdrSummary: nil,
                bitDepth: nil,
                chromaSubsampling: nil,
                pixelFormat: nil,
                resolutionWidth: renderWidth,
                resolutionHeight: renderHeight,
                fps: fps
            )]
            : sourceProfiles
        let selected = profiles.enumerated().max { lhs, rhs in
            fidelityRank(lhs.element) < fidelityRank(rhs.element)
        } ?? (0, profiles[0])
        let winner = selected.element
        let isHDR = profiles.contains(where: \.isHDR)
        let hdrIsHLG = winner.isHDR && winner.usesHLGTransfer
        let bitDepth = max(
            profiles.compactMap(\.bitDepth).max() ?? (isHDR ? 10 : 8),
            isHDR ? 10 : 8
        )
        let derivedCodec: BurnedSubtitleVideoOutputCodec = (
            profiles.contains(where: \.prefersHEVCPipeline) || bitDepth > 8
        )
            ? .hevc
            : .h264
        let codec = outputCodecOverride ?? derivedCodec
        let base = HEVCExportBitratePolicy.parameters(
            width: renderWidth,
            height: renderHeight,
            fps: fps,
            tier: .high,
            isHDR: isHDR,
            hdrIsHLG: hdrIsHLG
        )
        let outputPixels = max(renderWidth * renderHeight, 1)
        let scaledSourceBitrate = profiles.compactMap { profile -> Int? in
            guard let bitrate = profile.bitrate else { return nil }
            let sourcePixels = max(
                profile.resolutionWidth * profile.resolutionHeight,
                1
            )
            let scale = min(1, Double(outputPixels) / Double(sourcePixels))
            return Int((Double(max(bitrate, 1)) * scale).rounded(.up))
        }.max() ?? 0
        let targetBitrate = min(120_000_000, max(base.averageBitRateBitsPerSecond, scaledSourceBitrate))
        let profileLevel: String
        switch codec {
        case .h264:
            profileLevel = AVVideoProfileLevelH264HighAutoLevel
        case .hevc:
            profileLevel = HEVCExportSettingsBuilder.profileLevel(bitDepth > 8 ? .main10 : .main)
        }
        _ = outputFormat // Container choice does not lower the derived source quality.
        return BurnedSubtitleVideoOutputQuality(
            codec: codec,
            profileLevel: profileLevel,
            bitDepth: bitDepth,
            colorSpace: isHDR ? (hdrIsHLG ? .bt2020HLG : .bt2020PQ) : .bt709,
            averageBitRate: targetBitrate,
            highestFidelitySourceIndex: selected.offset,
            inspectedSourceCount: sourceProfiles.count
        )
    }

    private nonisolated static func fidelityRank(
        _ profile: BurnedSubtitleVideoSourceProfile
    ) -> (Int, Int, Int, Int, Int) {
        return (
            profile.isHDR ? 1 : 0,
            profile.bitDepth ?? 8,
            max(profile.resolutionWidth, 0) * max(profile.resolutionHeight, 0),
            profile.bitrate ?? 0,
            profile.prefersHEVCPipeline ? 1 : 0
        )
    }

    nonisolated static func currentDeviceProfile() -> BurnedSubtitleVideoDeviceProfile {
        makeDeviceProfile(
            processorCount: ProcessInfo.processInfo.processorCount,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory,
            lowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermalStateRawValue: ProcessInfo.processInfo.thermalState.rawValue
        )
    }

    nonisolated static func makeDeviceProfile(
        processorCount: Int,
        physicalMemoryBytes: UInt64,
        lowPowerModeEnabled: Bool,
        thermalStateRawValue: Int
    ) -> BurnedSubtitleVideoDeviceProfile {
        BurnedSubtitleVideoDeviceProfile(
            processorCount: processorCount,
            physicalMemoryBytes: physicalMemoryBytes,
            lowPowerModeEnabled: lowPowerModeEnabled,
            thermalStateRawValue: thermalStateRawValue
        )
    }

    nonisolated static func sessionPolicy(
        sourceProfile: BurnedSubtitleVideoSourceProfile,
        deviceProfile: BurnedSubtitleVideoDeviceProfile,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        renderWidth: Int,
        renderHeight: Int,
        requireHEVCOutput: Bool = false
    ) -> BurnedSubtitleVideoSessionPolicy {
        var presetCandidates: [String] = []
        let hevcPresetCandidates = hevcPresetCandidates(
            renderWidth: renderWidth,
            renderHeight: renderHeight
        )

        if requireHEVCOutput || sourceProfile.prefersHEVCPipeline || outputFormat == .mov {
            presetCandidates.append(contentsOf: hevcPresetCandidates)
        }

        if !requireHEVCOutput {
            presetCandidates.append(contentsOf: [
                AVAssetExportPresetHighestQuality,
                AVAssetExportPreset1920x1080,
                AVAssetExportPreset1280x720,
                AVAssetExportPresetMediumQuality
            ])
        }

        let uniquePresetCandidates = Array(NSOrderedSet(array: presetCandidates)) as? [String] ?? presetCandidates
        let allowsMultiPass = deviceProfile.tierLabel != "safe"
        let progressPollNanoseconds: UInt64
        switch deviceProfile.tierLabel {
        case "high":
            progressPollNanoseconds = 60_000_000
        case "balanced":
            progressPollNanoseconds = 90_000_000
        default:
            progressPollNanoseconds = 140_000_000
        }

        return BurnedSubtitleVideoSessionPolicy(
            presetCandidates: uniquePresetCandidates,
            allowsMultiPass: allowsMultiPass,
            shouldOptimizeForNetworkUse: false,
            progressPollNanoseconds: progressPollNanoseconds
        )
    }

    nonisolated static func hevcPresetCandidates(
        renderWidth: Int,
        renderHeight: Int
    ) -> [String] {
        let longestEdge = max(renderWidth, renderHeight)
        var presetCandidates: [String] = []
        if longestEdge >= 3840 {
            presetCandidates.append(AVAssetExportPresetHEVC3840x2160)
        }
        if longestEdge >= 1920 {
            presetCandidates.append(AVAssetExportPresetHEVC1920x1080)
        }
        presetCandidates.append(AVAssetExportPresetHEVCHighestQuality)
        return presetCandidates
    }
}
