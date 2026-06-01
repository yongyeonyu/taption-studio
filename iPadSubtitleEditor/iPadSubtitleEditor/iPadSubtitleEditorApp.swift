//
//  iPadSubtitleEditorApp.swift
//  iPadSubtitleEditor
//
//  Created by 소설가유모씨 on 5/17/26.
//

import SwiftUI

@main
struct iPadSubtitleEditorApp: App {
    init() {
        let resourceProfile = DeviceResourceManager.currentProfile()
        AutomationLogger.shared.log(
            "app_launched",
            fields: [
                "version": .string(AppVersion.current),
                "build": .string(AppVersion.bundleBuildNumber),
                "performance_tier": .string(resourceProfile.performanceTier.rawValue),
                "preview_max_resolution": .string(
                    "\(Int(resourceProfile.preferredPreviewMaximumResolution.width))x\(Int(resourceProfile.preferredPreviewMaximumResolution.height))"
                ),
                "preferred_waveform_resolution": .string(resourceProfile.preferredWaveformResolution.rawValue),
                "low_power_mode": .bool(resourceProfile.lowPowerModeEnabled)
            ]
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
