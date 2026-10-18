import AVFoundation
import Foundation
import TaptionVideoOutputKit

typealias BurnedSubtitleVideoSourceProfile = TaptionVideoOutputSourceProfile
typealias BurnedSubtitleVideoOutputCodec = TaptionVideoOutputCodec
typealias BurnedSubtitleVideoOutputQuality = TaptionVideoOutputQuality

struct BurnedSubtitleVideoDeviceProfile: Equatable, Sendable {
    let processorCount: Int
    let physicalMemoryBytes: UInt64
    let lowPowerModeEnabled: Bool
    let thermalStateRawValue: Int

    /// THM018 heat ladder: a device at `.critical` encodes on the safe tier;
    /// `.fair` and `.serious` keep the hardware tier.
    nonisolated var isThermallyDegraded: Bool {
        ThermalWorkloadPolicy.isDegraded(
            ProcessInfo.ThermalState(rawValue: thermalStateRawValue) ?? .critical
        )
    }

    nonisolated var tierLabel: String {
        if processorCount >= 8, physicalMemoryBytes >= 6_000_000_000, !lowPowerModeEnabled, !isThermallyDegraded {
            return "high"
        }
        if processorCount >= 6, physicalMemoryBytes >= 4_000_000_000, !isThermallyDegraded {
            return "balanced"
        }
        return "safe"
    }
}

struct BurnedSubtitleVideoSessionPolicy: Equatable, Sendable {
    // No multi-pass flag. This pipeline hands VideoToolbox-compressed samples
    // to an AVAssetWriterInput built with a nil outputSettings dictionary, so
    // the writer never re-encodes and multi-pass cannot apply. Carrying the
    // flag only produced a diagnostic field that read as a real setting.
    let presetCandidates: [String]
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
        _ = outputFormat
        return TaptionVideoOutputQualityResolver.resolve(
            sourceProfiles: sourceProfiles,
            renderWidth: renderWidth,
            renderHeight: renderHeight,
            fps: fps,
            outputCodecOverride: outputCodecOverride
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
