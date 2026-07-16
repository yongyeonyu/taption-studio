import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// A point-in-time reading of the device power state the run policy needs.
struct BatchStudioPowerSnapshot: Sendable, Equatable {
    /// Charging or full (`UIDevice.batteryState` == `.charging` / `.full`).
    var isPowerConnected: Bool
    /// 0...1 battery fraction, or `-1` when unknown / monitoring unavailable.
    var batteryLevel: Double

    static let unknown = BatchStudioPowerSnapshot(isPowerConnected: false, batteryLevel: -1)
}

/// The device-facing signals `BatchStudioQueue` depends on, behind a protocol so
/// the engine is unit-testable without a battery or the app lifecycle. All
/// requirements are async so a `@MainActor` UIKit-backed implementation can
/// satisfy them from an off-main actor.
protocol BatchStudioSystemEnvironment: Sendable {
    /// Current power/battery reading (drives start + low-battery-stop policy).
    func powerSnapshot() async -> BatchStudioPowerSnapshot
    /// Hold or release keep-awake (`isIdleTimerDisabled`) for the run.
    func setKeepAwake(_ enabled: Bool) async
}

#if canImport(UIKit)
/// Live implementation over `UIDevice` battery monitoring and
/// `UIApplication.isIdleTimerDisabled`. Battery monitoring is toggled around the
/// read the same way the existing Whisper battery snapshot does
/// (`ContentViewModel+WhisperMenuRecognition.whisperMenuBatterySnapshot`), so we
/// don't leave monitoring enabled globally.
struct LiveBatchStudioSystemEnvironment: BatchStudioSystemEnvironment {
    func powerSnapshot() async -> BatchStudioPowerSnapshot {
        await MainActor.run {
            let device = UIDevice.current
            let wasMonitoring = device.isBatteryMonitoringEnabled
            if !wasMonitoring { device.isBatteryMonitoringEnabled = true }
            defer { if !wasMonitoring { device.isBatteryMonitoringEnabled = false } }
            let state = device.batteryState
            let isConnected = state == .charging || state == .full
            // batteryLevel is -1 when unknown; pass that straight through so the
            // policy treats an unknown level as "no low-battery trigger".
            let level = device.batteryLevel
            return BatchStudioPowerSnapshot(
                isPowerConnected: isConnected,
                batteryLevel: level < 0 ? -1 : Double(level)
            )
        }
    }

    func setKeepAwake(_ enabled: Bool) async {
        await MainActor.run {
            UIApplication.shared.isIdleTimerDisabled = enabled
        }
    }
}
#endif
