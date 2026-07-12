import Foundation

#if DEBUG
extension ContentViewModel {
    func performPreviewProxyBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let started = ProcessInfo.processInfo.systemUptime
        let fileManager = FileManager.default
        let proxyRoot = TaptionManagedCacheWorkspace.previewProxyCacheDirectory()
        try? fileManager.removeItem(at: proxyRoot)
        guard fileManager.fileExists(atPath: configuration.mediaURL.path) else {
            let fields = betaDeviceTestFailureFields(
                stage: "media_missing",
                error: configuration.mediaURL.path,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        let sourceMetadata = await VideoFileMetadata.load(from: configuration.mediaURL)
        guard let plan = VideoPreviewProxyPolicy.plan(
            sourceResolution: sourceMetadata.resolution,
            maximumResolution: VideoPreviewPerformancePolicy.proxyMaximumResolution
        ) else {
            var fields = betaDeviceTestFields(configuration: configuration)
            fields["workflow"] = .string("preview_proxy")
            fields["status"] = .string("failed")
            fields["reason"] = .string("proxy_plan_unavailable")
            fields["source_width"] = .int(Int(sourceMetadata.resolution.width))
            fields["source_height"] = .int(Int(sourceMetadata.resolution.height))
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        loadVideoDirectlyIfAllowed(
            from: configuration.mediaURL,
            displayName: configuration.mediaURL.lastPathComponent,
            skipAV1Prompt: false
        )
        let generatedURL = await waitForBetaDeviceTestPreviewProxy(
            sourceURL: configuration.mediaURL,
            sourceDuration: sourceMetadata.duration,
            plan: plan,
            timeout: max(60, configuration.duration * 4)
        )
        let generated = generatedURL != nil
        logBetaDeviceTestAssertion(
            "preview_proxy_generated",
            passed: generated,
            fields: [
                "source_resolution": .string("\(Int(sourceMetadata.resolution.width))x\(Int(sourceMetadata.resolution.height))"),
                "target_resolution": .string(plan.label),
                "proxy_filename": .string(generatedURL?.lastPathComponent ?? ""),
                "first_open_uses_original": .bool(activePreviewProxyURL == nil)
            ],
            proofLogger: proofLogger
        )

        let proxyMetadata = generatedURL.map { url in
            Task { await VideoFileMetadata.load(from: url) }
        }
        let resolvedProxyMetadata = await proxyMetadata?.value
        let proxyWithinTarget = resolvedProxyMetadata.map { metadata in
            max(metadata.resolution.width, metadata.resolution.height)
                <= max(plan.maximumResolution.width, plan.maximumResolution.height) + 1
        } ?? false
        logBetaDeviceTestAssertion(
            "preview_proxy_resolution_downscaled",
            passed: proxyWithinTarget,
            fields: [
                "proxy_width": .int(Int(resolvedProxyMetadata?.resolution.width ?? 0)),
                "proxy_height": .int(Int(resolvedProxyMetadata?.resolution.height ?? 0)),
                "target_resolution": .string(plan.label)
            ],
            proofLogger: proofLogger
        )

        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedVideoURL = nil
        activePreviewProxyURL = nil
        loadVideoDirectlyIfAllowed(
            from: configuration.mediaURL,
            displayName: configuration.mediaURL.lastPathComponent,
            skipAV1Prompt: false
        )
        let reused = await waitForBetaDeviceTestPreviewProxyReuse(
            expectedProxyURL: generatedURL,
            sourceURL: configuration.mediaURL,
            timeout: 15
        )
        logBetaDeviceTestAssertion(
            "preview_proxy_reused_on_reopen",
            passed: reused,
            fields: [
                "active_proxy_filename": .string(activePreviewProxyURL?.lastPathComponent ?? ""),
                "selected_source_filename": .string(selectedVideoURL?.lastPathComponent ?? ""),
                "generation_task_active": .bool(previewProxyGenerationTask != nil)
            ],
            proofLogger: proofLogger
        )

        let originalSourcePreserved = selectedVideoURL?.standardizedFileURL
                == configuration.mediaURL.standardizedFileURL
            && nleTimelineClips.last?.sourceURL?.standardizedFileURL
                == configuration.mediaURL.standardizedFileURL
            && videoState.resolution == sourceMetadata.resolution
        logBetaDeviceTestAssertion(
            "preview_proxy_preserves_original_project_source",
            passed: originalSourcePreserved,
            fields: [
                "selected_source_is_original": .bool(
                    selectedVideoURL?.standardizedFileURL == configuration.mediaURL.standardizedFileURL
                ),
                "timeline_source_is_original": .bool(
                    nleTimelineClips.last?.sourceURL?.standardizedFileURL
                        == configuration.mediaURL.standardizedFileURL
                ),
                "metadata_width": .int(Int(videoState.resolution.width)),
                "metadata_height": .int(Int(videoState.resolution.height))
            ],
            proofLogger: proofLogger
        )

        await captureBetaDeviceTestVisualSnapshot(
            label: "preview_proxy_reused",
            configuration: configuration,
            proofLogger: proofLogger
        )
        let passed = generated && proxyWithinTarget && reused && originalSourcePreserved
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("preview_proxy")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - started)
        fields["source_resolution"] = .string("\(Int(sourceMetadata.resolution.width))x\(Int(sourceMetadata.resolution.height))")
        fields["proxy_resolution"] = .string(
            "\(Int(resolvedProxyMetadata?.resolution.width ?? 0))x\(Int(resolvedProxyMetadata?.resolution.height ?? 0))"
        )
        fields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }

    private func waitForBetaDeviceTestPreviewProxy(
        sourceURL: URL,
        sourceDuration: TimeInterval,
        plan: VideoPreviewProxyPlan,
        timeout: TimeInterval
    ) async -> URL? {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if case .hit(let url) = VideoPreviewProxyCache.lookup(
                sourceURL: sourceURL,
                sourceDuration: sourceDuration,
                plan: plan
            ) {
                return url
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return nil
    }

    private func waitForBetaDeviceTestPreviewProxyReuse(
        expectedProxyURL: URL?,
        sourceURL: URL,
        timeout: TimeInterval
    ) async -> Bool {
        guard let expected = expectedProxyURL?.standardizedFileURL else { return false }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if activePreviewProxyURL?.standardizedFileURL == expected,
               selectedVideoURL?.standardizedFileURL == sourceURL.standardizedFileURL,
               player != nil,
               videoState.totalFrames > 0 {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return false
    }
}
#endif
