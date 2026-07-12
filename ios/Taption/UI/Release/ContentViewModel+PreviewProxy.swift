import Foundation

extension ContentViewModel {
    func schedulePreviewProxyGeneration(
        sourceURL: URL,
        displayName: String,
        sourceDuration: TimeInterval,
        plan: VideoPreviewProxyPlan
    ) {
        previewProxyGenerationTask?.cancel()
        logAutomation(
            "preview_proxy_generation_started",
            fields: [
                "filename": .string(displayName),
                "target_resolution": .string(plan.label),
                "task_priority": .string("utility"),
                "status": .string("started")
            ]
        )
        previewProxyGenerationTask = Task(priority: .utility) { [weak self] in
            let isAccessing = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if isAccessing { sourceURL.stopAccessingSecurityScopedResource() }
            }
            do {
                let proxyURL = try await VideoPreviewProxyService.generateAndStore(
                    sourceURL: sourceURL,
                    sourceDuration: sourceDuration,
                    plan: plan
                )
                guard !Task.isCancelled else { return }
                let size = ((try? FileManager.default.attributesOfItem(atPath: proxyURL.path)[.size]) as? NSNumber)?.intValue ?? 0
                self?.logAutomation(
                    "preview_proxy_generation_completed",
                    fields: [
                        "filename": .string(displayName),
                        "proxy_filename": .string(proxyURL.lastPathComponent),
                        "target_resolution": .string(plan.label),
                        "output_file_size_bytes": .int(size),
                        "status": .string("ok")
                    ]
                )
            } catch is CancellationError {
                self?.logAutomation(
                    "preview_proxy_generation_completed",
                    fields: [
                        "filename": .string(displayName),
                        "target_resolution": .string(plan.label),
                        "status": .string("cancelled")
                    ]
                )
            } catch {
                self?.logAutomation(
                    "preview_proxy_generation_completed",
                    fields: [
                        "filename": .string(displayName),
                        "target_resolution": .string(plan.label),
                        "reason": .string(error.localizedDescription),
                        "status": .string("error")
                    ]
                )
            }
            self?.previewProxyGenerationTask = nil
        }
    }
}
