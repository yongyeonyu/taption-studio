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
        // BUG-006: time the synchronous work before the first frame, one field per step.
        let initClock = ContinuousClock()
        let initStart = initClock.now
        var stepStart = initStart
        var stepMilliseconds: [String: AutomationLogValue] = [:]
        func endStep(_ name: String) {
            let now = initClock.now
            let elapsed = (now - stepStart).components
            stepMilliseconds[name] = .double(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15)
            stepStart = now
        }
        // Unit-test host only: earlier runs' temporary folders are never read
        // again and would eventually exhaust the host's file descriptors.
        TaptionTemporaryWorkspace.clearUnitTestHostTemporaryLeftovers()
        // Release main-stack budget on iPad: see PublishedKeyPathPrewarm.
        PublishedKeyPathPrewarm.run()
        #if os(iOS)
        if #available(iOS 26.0, *) {
            BackgroundBurnedExportCoordinator.shared.registerBackgroundTaskAtLaunch()
        }
        #endif
        endStep("launch_registration_ms")
        do {
            let moved = try TaptionFileStorageLayout.prepare()
            AutomationLogger.shared.log("files_private_storage_migration", fields: [
                "moved_item_count": .int(moved), "status": .string("ok")
            ])
        } catch {
            AutomationLogger.shared.log("files_private_storage_migration", fields: [
                "status": .string("deferred"), "reason": .string(error.localizedDescription)
            ])
        }
        endStep("file_layout_ms")
        _ = CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)
        endStep("font_catalog_ms")
        let deferredE5RTPurgeRequested = TaptionManagedCacheWorkspace.isE5RTPurgeDeferred()
        // BUG6ME1126: the in-place purge took ~0.4 s on the main thread for a
        // 750 MB cache. Move the cache aside here (one rename, before any Core
        // ML load) and delete it off the main thread; purge in place only when
        // the move is refused. Also reclaims a folder a killed launch left.
        let e5rtDetach = TaptionManagedCacheWorkspace.detachDeferredE5RTIfNeeded()
        Task.detached(priority: .utility) {
            let removed = TaptionManagedCacheWorkspace.purgeDetachedE5RTFolders()
            guard e5rtDetach == .detached || removed.fileCount > 0 else { return }
            AutomationLogger.shared.log(
                "e5rt_cache_cold_launch_purge_completed",
                fields: [
                    "removed_logical_byte_count": .int(Int(removed.byteCount)),
                    "removed_allocated_byte_count": .int(Int(removed.allocatedByteCount)),
                    "removed_file_count": .int(removed.fileCount),
                    "route": .string("detached_background"),
                    "status": .string("ok")
                ]
            )
        }
        if e5rtDetach == .fallbackRequired {
            do {
                let removed = try TaptionManagedCacheWorkspace.purgeDeferredE5RTIfNeeded()
                AutomationLogger.shared.log(
                    "e5rt_cache_cold_launch_purge_completed",
                    fields: [
                        "removed_logical_byte_count": .int(Int(removed.byteCount)),
                        "removed_allocated_byte_count": .int(Int(removed.allocatedByteCount)),
                        "removed_file_count": .int(removed.fileCount),
                        "status": .string(removed.e5rtPurgeDeferred ? "deferred" : "ok")
                    ]
                )
            } catch let error as TaptionE5RTPurgeFailure {
                AutomationLogger.shared.log(
                    "e5rt_cache_cold_launch_purge_completed",
                    fields: [
                        "removed_logical_byte_count": .int(Int(error.removedUsage.byteCount)),
                        "removed_allocated_byte_count": .int(Int(error.removedUsage.allocatedByteCount)),
                        "removed_file_count": .int(error.removedUsage.fileCount),
                        "reason": .string(error.reason),
                        "status": .string("failed")
                    ]
                )
            } catch {
                AutomationLogger.shared.log(
                    "e5rt_cache_cold_launch_purge_completed",
                    fields: [
                        "reason": .string(error.localizedDescription),
                        "status": .string("failed")
                    ]
                )
            }
        }
        endStep("e5rt_purge_ms")
        stepMilliseconds["e5rt_purge_requested"] = .bool(deferredE5RTPurgeRequested)
        let total = (initClock.now - initStart).components
        stepMilliseconds["total_ms"] = .double(Double(total.seconds) * 1000 + Double(total.attoseconds) / 1e15)
        AutomationLogger.shared.log("app_init_step_timing", fields: stepMilliseconds)
        // PHG1208A01: `launch_ms` is this synchronous init, not time to first frame.
        let analytics = FinalierAnalyticsSDK.start()
        FinalierAnalytics.appOpen(
            launchMilliseconds: Int(Double(total.seconds) * 1000 + Double(total.attoseconds) / 1e15),
            isFirstOpen: analytics.isFirstOpen
        )
        // HARD RELEASE CONTRACT: admin mode was removed wholesale (owner
        // 2026-07-29) — there is no runtime override to reset here any more. The
        // internal channel is DEBUG, or a Release build with an embedded
        // provisioning profile (development / ad hoc). App Store and TestFlight
        // installs resolve to `.release` and follow the device idle-timer setting.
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
        Task.detached(priority: .utility) {
            do {
                _ = try SpeakerAvatarImageSheetStore.shared.synchronizeUserPacks()
            } catch {
                AutomationLogger.shared.log("avatar_private_storage_migration", fields: [
                    "status": .string("deferred"), "reason": .string(error.localizedDescription)
                ])
            }
        }
        Task.detached(priority: .background) {
            let before = TaptionManagedCacheWorkspace.inventory()
            let resetCompleted = await TaptionManagedCacheWorkspace.reconcileIfIdle {
                !TaptionManagedCacheTransactionCoordinator.hasActiveStorage
            }
            let evicted = TaptionManagedCacheWorkspace.enforceAggregateBudget()
            let after = TaptionManagedCacheWorkspace.inventory()
            let beforeBytes = before.reduce(Int64(0)) { $0 + $1.logicalByteCount }
            let afterBytes = after.reduce(Int64(0)) { $0 + $1.logicalByteCount }
            AutomationLogger.shared.log(
                "temporary_storage_idle_reconciliation_completed",
                fields: [
                    "schema_reset_completed": .bool(resetCompleted),
                    "before_logical_byte_count": .int(Int(beforeBytes)),
                    "after_logical_byte_count": .int(Int(afterBytes)),
                    "evicted_logical_byte_count": .int(Int(evicted.byteCount)),
                    "evicted_file_count": .int(evicted.fileCount),
                    "aggregate_budget_byte_count": .int(
                        Int(TaptionManagedCacheBudgetPolicy.aggregateMaximumByteCount)
                    ),
                    "status": .string(resetCompleted ? "ok" : "deferred")
                ]
            )
        }
        let resourceProfile = DeviceResourceManager.currentProfile()

        // Measure every main-run-loop input/state pass against the 240 Hz
        // synchronous work budget. The observer records scalars and signposts
        // only; formatting and file I/O never run in the input callback.
        AppWideRealtimeBudgetMonitor.shared.start()

        // Public-release bug collection stage 1: subscribe to MetricKit once so
        // crash / hang / CPU-exception payloads Apple delivers on the next
        // launch are summarized into the diagnostics directory the log package
        // already reads. Local only — no network, no third-party SDK.
        MetricKitDiagnosticsSubscriber.registerAtStartup()

        // Real-time memory/core budget governor (owner mandate: smart adaptive
        // resource usage). Starts the kernel pressure/thermal observers once.
        AdaptiveResourceGovernor.shared.noteBaselinePerformanceTier(
            resourceProfile.hardwarePerformanceTier
        )
        AdaptiveResourceGovernor.shared.start()
        AdaptiveResourceGovernor.shared.register(cacheTrimLabel: "waveform_memory_caches") { level in
            Task {
                // A warning trims only the oldest half. Purging every warm
                // waveform/VAD entry for `.trimHalf` caused avoidable cold
                // reloads while the active editor still had ample iPad memory.
                await WaveformAsyncLoader.shedMemoryCaches(level)
                await WaveformSpeechRegionAsyncLoader.shedMemoryCaches(level)
            }
        }
        let thumbnailProvider = ProjectThumbnailProvider.shared
        AdaptiveResourceGovernor.shared.register(cacheTrimLabel: "preview_memory_caches") {
            [weak thumbnailProvider] level in
            Task { @MainActor in
                thumbnailProvider?.applyAdaptiveCacheBudget(level)
                ProjectBrowserVideoPathResolver.applyAdaptiveCacheBudget(level)
            }
            PhotoLibraryVideoPlaybackPipeline.applyAdaptiveCacheBudget(level)
        }

        AutomationLogger.shared.log(
            "app_launched",
            fields: [
                "version": .string(AppVersion.bundleShortVersion),
                "build": .string(AppVersion.bundleBuildNumber),
                "commit_sha": .string(BuildInfo.commitSHA),
                "build_tag": .string(BuildInfo.buildTag),
                "app_channel": .string(appEnvironment.channel.rawValue),
                "performance_tier": .string(resourceProfile.performanceTier.rawValue),
                "hardware_performance_tier": .string(
                    resourceProfile.hardwarePerformanceTier.rawValue
                ),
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
            LaunchSplashGate { ContentView() }
                #if DEBUG
                .overlay(alignment: .topLeading) {
                    if ProcessInfo.processInfo.environment["AISS_UI_TEST_SCENE_COUNT_PROBE"] == "1" {
                        ExitSecondarySceneRequestView()
                        ExitSceneCountProbe()
                    }
                }
                #endif
        }
        #if DEBUG
        WindowGroup(id: "exit-ui-test-secondary", for: String.self) { _ in
            LaunchSplashGate { ContentView() }
                .overlay(alignment: .topLeading) {
                    if ProcessInfo.processInfo.environment["AISS_UI_TEST_SCENE_COUNT_PROBE"] == "1" {
                        ExitSecondarySceneRequestView()
                        ExitSceneCountProbe()
                    }
                }
        }
        #endif
    }
}

#if DEBUG
private struct ExitSecondarySceneRequestView: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Button {
            openWindow(id: "exit-ui-test-secondary", value: UUID().uuidString)
        } label: {
            Color.clear
                .frame(width: 44, height: 44)
        }
        .accessibilityIdentifier("button.debug.openSecondaryScene")
        .accessibilityLabel(appUILocalization.text("Open secondary scene"))
    }
}

private struct ExitSceneCountProbe: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var sceneCount = UIApplication.shared.connectedScenes.count
    @State private var openSessionCount = UIApplication.shared.openSessions.count
    @State private var exitSnapshotCount = 0
    @State private var requestedDestructionCount = 0
    @State private var hasDestructionError = false
    @State private var destructionErrorDescription = "none"

    var body: some View {
        VStack(spacing: 0) {
            Text(appUILocalization.text("Connected scenes: \(sceneCount)"))
                .font(.system(size: 1))
                .frame(width: 1, height: 1)
                .accessibilityIdentifier("label.debug.connectedSceneCount")
                .accessibilityValue(
                    "c\(sceneCount),o\(openSessionCount),b\(exitSnapshotCount),r\(requestedDestructionCount),e\(hasDestructionError ? 1 : 0)"
                )
            Text(destructionErrorDescription)
                .font(.system(size: 1))
                .frame(width: 1, height: 1)
                .accessibilityIdentifier("label.debug.sceneDestructionError")
        }
            .task {
                while !Task.isCancelled {
                    refreshSceneCount()
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
    }

    private func refreshSceneCount() {
        sceneCount = UIApplication.shared.connectedScenes.count
        openSessionCount = UIApplication.shared.openSessions.count
        exitSnapshotCount = AppExitUITestProbeState.lastSnapshotCount
        requestedDestructionCount = AppExitUITestProbeState.lastRequestedDestructionCount
        hasDestructionError = AppExitUITestProbeState.lastDestructionError != nil
        destructionErrorDescription = AppExitUITestProbeState.lastDestructionError ?? "none"
    }
}
#endif
