import Foundation
import UIKit

protocol DeviceResourceProcessInfo {
    var physicalMemory: UInt64 { get }
    var processorCount: Int { get }
    var activeProcessorCount: Int { get }
    var lowPowerModeEnabled: Bool { get }
    var thermalState: ProcessInfo.ThermalState { get }
}

protocol DeviceResourceDevice {
    var idiom: UIUserInterfaceIdiom { get }
    var systemVersion: String { get }
}

extension ProcessInfo: DeviceResourceProcessInfo {
    var lowPowerModeEnabled: Bool {
        isLowPowerModeEnabled
    }
}

extension UIDevice: DeviceResourceDevice {
    var idiom: UIUserInterfaceIdiom {
        userInterfaceIdiom
    }
}

enum DevicePerformanceTier: String, Codable, CaseIterable, Sendable {
    case low
    case medium
    case high
}

enum TaptionCompatibilityFeature: String, CaseIterable, Codable, Sendable {
    case editorCore = "editor_core"
    case subtitleVideoExport = "subtitle_video_export"
    case videoWithSubtitlesExport = "video_with_subtitles_export"
    case speechRecognition = "speech_recognition"
    case liveVAD = "live_vad"
    case speakerAvatars = "speaker_avatars"
}

struct TaptionFeatureCompatibility: Equatable, Sendable {
    let feature: TaptionCompatibilityFeature
    let isSupported: Bool
    let reason: String
}

struct DeviceResourceProfile: Equatable, Sendable {
    let idiom: UIUserInterfaceIdiom
    let systemVersion: String
    let physicalMemoryBytes: UInt64
    let processorCount: Int
    let activeProcessorCount: Int
    let lowPowerModeEnabled: Bool
    let thermalState: ProcessInfo.ThermalState
    let performanceTier: DevicePerformanceTier
    let preferredPreviewMaximumResolution: CGSize
    let preferredWaveformResolution: EditorInterfaceSettings.WaveformResolution
    let preferredForwardBufferDuration: TimeInterval
    let deferredMetadataLoadDelayNanoseconds: UInt64
    let deferredWaveformLoadDelayNanoseconds: UInt64
    let waveformExtractionPointsPerSecond: Int
    let waveformExtractionFrameStride: Int
}

enum DeviceResourceManager {
    static func currentProfile(
        processInfo: any DeviceResourceProcessInfo = ProcessInfo.processInfo,
        device: any DeviceResourceDevice = UIDevice.current
    ) -> DeviceResourceProfile {
        let memoryBytes = processInfo.physicalMemory
        let idiom = device.idiom
        let lowPowerModeEnabled = processInfo.lowPowerModeEnabled
        let thermalState = processInfo.thermalState
        let performanceTier = resolvePerformanceTier(
            physicalMemoryBytes: memoryBytes,
            activeProcessorCount: processInfo.activeProcessorCount,
            idiom: idiom,
            lowPowerModeEnabled: lowPowerModeEnabled,
            thermalState: thermalState
        )

        return DeviceResourceProfile(
            idiom: idiom,
            systemVersion: device.systemVersion,
            physicalMemoryBytes: memoryBytes,
            processorCount: processInfo.processorCount,
            activeProcessorCount: processInfo.activeProcessorCount,
            lowPowerModeEnabled: lowPowerModeEnabled,
            thermalState: thermalState,
            performanceTier: performanceTier,
            preferredPreviewMaximumResolution: previewMaximumResolution(for: performanceTier, idiom: idiom),
            preferredWaveformResolution: waveformResolution(for: performanceTier),
            preferredForwardBufferDuration: preferredForwardBufferDuration(for: performanceTier),
            deferredMetadataLoadDelayNanoseconds: deferredMetadataDelay(for: performanceTier),
            deferredWaveformLoadDelayNanoseconds: deferredWaveformDelay(for: performanceTier),
            waveformExtractionPointsPerSecond: waveformExtractionPointsPerSecond(for: performanceTier),
            waveformExtractionFrameStride: waveformExtractionFrameStride(for: performanceTier)
        )
    }

    static func compatibility(
        for feature: TaptionCompatibilityFeature,
        profile: DeviceResourceProfile = currentProfile()
    ) -> TaptionFeatureCompatibility {
        switch feature {
        case .editorCore, .subtitleVideoExport, .videoWithSubtitlesExport,
             .speechRecognition, .liveVAD, .speakerAvatars:
            return TaptionFeatureCompatibility(
                feature: feature,
                isSupported: true,
                reason: profile.performanceTier == .low
                    ? "supported_with_resource_tuning"
                    : "supported"
            )
        }
    }

    private static func resolvePerformanceTier(
        physicalMemoryBytes: UInt64,
        activeProcessorCount: Int,
        idiom: UIUserInterfaceIdiom,
        lowPowerModeEnabled: Bool,
        thermalState: ProcessInfo.ThermalState
    ) -> DevicePerformanceTier {
        let memoryGigabytes = Double(physicalMemoryBytes) / 1_073_741_824
        var tier: DevicePerformanceTier

        if memoryGigabytes >= 7, activeProcessorCount >= 6 {
            tier = .high
        } else if memoryGigabytes >= 4, activeProcessorCount >= 4 {
            tier = .medium
        } else {
            tier = .low
        }

        if idiom == .phone, tier == .high {
            tier = .medium
        }

        if lowPowerModeEnabled || thermalState == .serious || thermalState == .critical {
            switch tier {
            case .high:
                return .medium
            case .medium, .low:
                return .low
            }
        }

        return tier
    }

    private static func previewMaximumResolution(
        for tier: DevicePerformanceTier,
        idiom: UIUserInterfaceIdiom
    ) -> CGSize {
        switch (tier, idiom) {
        case (.high, .pad):
            return CGSize(width: 1920, height: 1080)
        case (.medium, _), (.high, .phone):
            return CGSize(width: 1280, height: 720)
        case (.low, _):
            return CGSize(width: 960, height: 540)
        default:
            return CGSize(width: 1280, height: 720)
        }
    }

    private static func waveformResolution(
        for tier: DevicePerformanceTier
    ) -> EditorInterfaceSettings.WaveformResolution {
        switch tier {
        case .high:
            return .high
        case .medium:
            return .standard
        case .low:
            return .low
        }
    }

    private static func preferredForwardBufferDuration(for tier: DevicePerformanceTier) -> TimeInterval {
        switch tier {
        case .high:
            return 0.25
        case .medium:
            return 0.35
        case .low:
            return 0.45
        }
    }

    private static func deferredMetadataDelay(for tier: DevicePerformanceTier) -> UInt64 {
        switch tier {
        case .high:
            return 80_000_000
        case .medium:
            return 120_000_000
        case .low:
            return 180_000_000
        }
    }

    private static func deferredWaveformDelay(for tier: DevicePerformanceTier) -> UInt64 {
        switch tier {
        case .high:
            return 260_000_000
        case .medium:
            return 420_000_000
        case .low:
            return 650_000_000
        }
    }

    private static func waveformExtractionPointsPerSecond(for tier: DevicePerformanceTier) -> Int {
        switch tier {
        case .high:
            return 96
        case .medium:
            return 72
        case .low:
            return 48
        }
    }

    private static func waveformExtractionFrameStride(for tier: DevicePerformanceTier) -> Int {
        switch tier {
        case .high:
            return 1
        case .medium:
            return 2
        case .low:
            return 4
        }
    }
}
