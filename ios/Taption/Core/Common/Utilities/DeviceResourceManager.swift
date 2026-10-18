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

nonisolated enum DevicePerformanceTier: String, Codable, CaseIterable, Sendable {
    case low
    case medium
    case high
}

nonisolated enum TaptionCompatibilityFeature: String, CaseIterable, Codable, Sendable {
    case editorCore = "editor_core"
    case subtitleVideoExport = "subtitle_video_export"
    case videoWithSubtitlesExport = "video_with_subtitles_export"
    case speechRecognition = "speech_recognition"
    case liveVAD = "live_vad"
    case speakerAvatars = "speaker_avatars"
}

nonisolated struct TaptionFeatureCompatibility: Equatable, Sendable {
    let feature: TaptionCompatibilityFeature
    let isSupported: Bool
    let reason: String
}

nonisolated struct DeviceResourceProfile: Equatable, Sendable {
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

    /// Stable hardware baseline. `performanceTier` may be temporarily lowered
    /// by thermal or Low Power Mode at the instant this profile is sampled, but
    /// the adaptive governor must retain the hardware tier so it can recover
    /// after those transient signals clear.
    var hardwarePerformanceTier: DevicePerformanceTier {
        DeviceResourceManager.hardwarePerformanceTier(
            physicalMemoryBytes: physicalMemoryBytes,
            activeProcessorCount: activeProcessorCount,
            idiom: idiom
        )
    }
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
        let hardwarePerformanceTier = hardwarePerformanceTier(
            physicalMemoryBytes: memoryBytes,
            activeProcessorCount: processInfo.activeProcessorCount,
            idiom: idiom
        )
        let performanceTier = transientPerformanceTier(
            hardwareTier: hardwarePerformanceTier,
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

    nonisolated static func hardwarePerformanceTier(
        physicalMemoryBytes: UInt64,
        activeProcessorCount: Int,
        idiom: UIUserInterfaceIdiom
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

        return tier
    }

    private static func transientPerformanceTier(
        hardwareTier: DevicePerformanceTier,
        lowPowerModeEnabled: Bool,
        thermalState: ProcessInfo.ThermalState
    ) -> DevicePerformanceTier {
        // Heat lowers the transient tier only on the THM018 degraded rung.
        if lowPowerModeEnabled
            || ThermalWorkloadPolicy.degradation(for: .editorPresentation, thermalState: thermalState)
                .lowersPerformanceTier {
            switch hardwareTier {
            case .high:
                return .medium
            case .medium, .low:
                return .low
            }
        }

        return hardwareTier
    }

    private static func previewMaximumResolution(
        for tier: DevicePerformanceTier,
        idiom: UIUserInterfaceIdiom
    ) -> CGSize {
        switch (tier, idiom) {
        case (.high, .pad):
            return .zero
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
            return 0.45
        case .medium:
            return 0.35
        case .low:
            return 0.45
        }
    }

    private static func deferredMetadataDelay(for tier: DevicePerformanceTier) -> UInt64 {
        switch tier {
        case .high:
            return 0
        case .medium:
            return 60_000_000
        case .low:
            return 120_000_000
        }
    }

    private static func deferredWaveformDelay(for tier: DevicePerformanceTier) -> UInt64 {
        switch tier {
        case .high:
            return 0
        case .medium:
            return 40_000_000
        case .low:
            return 180_000_000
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
            return 2
        case .medium:
            return 2
        case .low:
            return 4
        }
    }
}
