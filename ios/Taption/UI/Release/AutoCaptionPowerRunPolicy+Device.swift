import TaptionSpeechPolicy
import UIKit

enum AutoCaptionPowerDeviceSnapshot {
    static func currentRoute() -> AutoCaptionPowerRoute {
        UIDevice.current.isBatteryMonitoringEnabled = true
        switch UIDevice.current.batteryState {
        case .charging, .full:
            return .externalPower
        case .unplugged:
            return .battery
        case .unknown:
            return .unknown
        @unknown default:
            return .unknown
        }
    }
}
