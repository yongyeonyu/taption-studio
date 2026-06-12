import AVFoundation
import Foundation

struct BurnedSubtitleVideoSourceProfile: Equatable, Sendable {
    let codec: String?
    let bitrate: Int?
    let colorPrimaries: String?
    let transferFunction: String?
    let hdrSummary: String?
    let resolutionWidth: Int
    let resolutionHeight: Int
    let fps: Double

    nonisolated var isAV1: Bool {
        guard let codec else { return false }
        let lowered = codec.lowercased()
        return lowered.contains("av1") || lowered.contains("av01")
    }

    nonisolated var prefersHEVCPipeline: Bool {
        if isAV1 {
            return true
        }
        if let codec, codec.localizedCaseInsensitiveContains("HEVC") {
            return true
        }
        if let hdrSummary, !hdrSummary.isEmpty {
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
        isAV1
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
            resolutionWidth: Int(metadata.resolution.width.rounded()),
            resolutionHeight: Int(metadata.resolution.height.rounded()),
            fps: metadata.fps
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

    nonisolated static func openSourceNoticeRequiredForEncodingPath() -> Bool {
        false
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
