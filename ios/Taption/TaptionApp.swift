//
//  TaptionApp.swift
//  Taption
//
//  Created by 소설가유모씨 on 5/17/26.
//

import SwiftUI
import AVFoundation
#if os(iOS)
import UIKit
#endif

@main
struct TaptionApp: App {
    @UIApplicationDelegateAdaptor(TaptionAppDelegate.self) private var appDelegate

    init() {
        #if os(iOS)
        AudioSessionManager.activatePlaybackSession()
        #endif
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()

        // HARD RELEASE CONTRACT: admin mode must never persist across launches.
        // Keep this nil reset. Startup is always non-admin; internal channel
        // eligibility only allows secret activation after launch, never default UI.
        AppEnvironment.adminModeOverride = nil
        let appEnvironment = AppEnvironment.current
        #if os(iOS)
        if appEnvironment.channel == .internalBuild {
            let wasIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
            AutomationLogger.shared.log(
                "debug_beta_idle_timer_policy_applied",
                fields: [
                    "app_channel": .string(appEnvironment.channel.rawValue),
                    "previous_idle_timer_disabled": .bool(wasIdleTimerDisabled),
                    "idle_timer_disabled": .bool(true),
                    "release_channel_follows_device_settings": .bool(true),
                    "status": .string("ok")
                ]
            )
        }
        #endif
        if NSClassFromString("XCTestCase") == nil && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            ProductManager(appEnvironment: appEnvironment).resetToChannelDefaults()
            MonetizationManager(appEnvironment: appEnvironment).resetToChannelDefaults()
        }

        // Real-time memory/core budget governor (owner mandate: smart adaptive
        // resource usage). Starts the kernel pressure/thermal observers once.
        AdaptiveResourceGovernor.shared.start()
        AdaptiveResourceGovernor.shared.register(cacheTrimLabel: "waveform_memory_caches") { level in
            guard level != .none else { return }
            Task {
                await WaveformAsyncLoader.purgeMemoryCaches()
                await WaveformSpeechRegionAsyncLoader.purgeMemoryCaches()
            }
        }

        let resourceProfile = DeviceResourceManager.currentProfile()
        AutomationLogger.shared.log(
            "app_launched",
            fields: [
                "version": .string(AppVersion.bundleShortVersion),
                "build": .string(AppVersion.bundleBuildNumber),
                "premium_backend_mode": .string(PremiumEntitlementBackend.currentMode.rawValue),
                "app_channel": .string(appEnvironment.channel.rawValue),
                "performance_tier": .string(resourceProfile.performanceTier.rawValue),
                "preview_max_resolution": .string(
                    "\(Int(resourceProfile.preferredPreviewMaximumResolution.width))x\(Int(resourceProfile.preferredPreviewMaximumResolution.height))"
                ),
                "preferred_waveform_resolution": .string(resourceProfile.preferredWaveformResolution.rawValue),
                "low_power_mode": .bool(resourceProfile.lowPowerModeEnabled),
                "orientation_policy": .string("landscape_plus_portrait_integrated")
            ]
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
