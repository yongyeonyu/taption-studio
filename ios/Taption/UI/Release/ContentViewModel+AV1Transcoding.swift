import AVFoundation
import Foundation

extension ContentViewModel {
    func detectAV1Codec(in asset: AVAsset) async -> Bool {
        await AV1HEVCTranscodingService.detectAV1Codec(in: asset)
    }

    func confirmAV1Transcoding() {
        guard let prompt = av1TranscodingPrompt else { return }
        guard !isAV1TranscodingInProgress, activeAV1TranscodeTask == nil else { return }

        isAV1TranscodingInProgress = true
        av1TranscodingProgress = 0.01
        av1TranscodingPrompt = nil
        statusMessage = AppUIStrings.h265ConversionPreparingMessage
        logAutomation(
            "av1_transcode_started",
            fields: Self.appendingCodecRouteAutomationFields(
                to: [
                    "filename": .string(prompt.displayName)
                ],
                sourceCodecLabel: prompt.sourceCodec.displayName
            )
        )

        let transcodeService = AV1HEVCTranscodingService()
        let webMTranscodeService = WebMHEVCTranscodingService()
        let usesMatroskaTranscoder = Self.shouldUseMatroskaCompatibilityTranscoder(
            sourceCodec: prompt.sourceCodec,
            sourceContainer: prompt.sourceContainer
        )
        activeAV1TranscodeService = usesMatroskaTranscoder ? nil : transcodeService
        activeWebMTranscodeService = usesMatroskaTranscoder ? webMTranscodeService : nil

        let transcodeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let isAccessingSource = prompt.sourceURL?.startAccessingSecurityScopedResource() == true
            defer {
                if isAccessingSource {
                    prompt.sourceURL?.stopAccessingSecurityScopedResource()
                }
                self.activeAV1TranscodeTask = nil
                self.activeAV1TranscodeService = nil
                self.activeWebMTranscodeService = nil
            }
            await Task.yield()
            let localDirectory = TaptionTemporaryWorkspace.videoCompatibilityDirectory()
            do {
                if usesMatroskaTranscoder {
                    try await self.performWebMCompatibilityTranscode(
                        prompt: prompt,
                        outputDirectory: localDirectory,
                        service: webMTranscodeService
                    )
                    return
                }
                let displayName = prompt.displayName
                let owner = self
                let request = try makeAV1TranscodeRequest(
                    from: prompt,
                    outputDirectory: localDirectory
                )
                let transcodeResult = try await transcodeService.transcode(
                    request: request
                ) { event in
                    await owner.handleAV1TranscodeEvent(
                        event,
                        displayName: displayName
                    )
                }
                guard Self.shouldPublishAV1TranscodeCompletion(
                    taskIsCancelled: Task.isCancelled,
                    isTranscodingInProgress: self.isAV1TranscodingInProgress
                ) else {
                    Self.removeStaleAV1TranscodeOutput(transcodeResult.outputURL)
                    throw CancellationError()
                }
                let outputURL = transcodeResult.outputURL

                // KPD-220: the permanent `<name>_HEVC.mp4` copy next to the
                // source is OFF by default (owner: it silently accumulated a
                // full-size video per AV1 transcode and the app never used it —
                // playback uses the temp-workspace output loaded below). Opt in
                // with the `AISSKeepConvertedHEVCCopy` default or the
                // `AISS_KEEP_AV1_HEVC_SIBLING_COPY` env when a persistent
                // compatible copy next to the original is actually wanted.
                let siblingOutputURL = Self.shouldKeepConvertedHEVCSiblingCopy()
                    ? self.copyAV1TranscodeOutputNextToSourceIfPossible(
                        prompt: prompt,
                        transcodedURL: outputURL
                    )
                    : nil
                let managedCacheOutputURL: URL?
                if let sourceURL = prompt.sourceURL {
                    let storeTask = Task.detached(
                        priority: .utility
                    ) {
                        try? AV1EncodedMediaCache.store(
                            transcodedURL: outputURL,
                            sourceURL: sourceURL,
                            sourceDuration: prompt.sourceDuration,
                            sourceCodec: prompt.sourceCodec,
                            sourceContainer: prompt.sourceContainer,
                            outputCodec: .hevc,
                            outputContainer: .mp4,
                            conversionPolicyID: AV1EncodedMediaCachePolicy
                                .av1ToHEVCMP4
                        )
                    }
                    managedCacheOutputURL = await withTaskCancellationHandler {
                        await storeTask.value
                    } onCancel: {
                        storeTask.cancel()
                    }
                } else {
                    managedCacheOutputURL = nil
                }
                guard Self.shouldPublishAV1TranscodeCompletion(
                    taskIsCancelled: Task.isCancelled,
                    isTranscodingInProgress: self.isAV1TranscodingInProgress
                ) else {
                    Self.removeStaleAV1TranscodeOutput(outputURL)
                    if let siblingOutputURL {
                        Self.removeStaleAV1TranscodeOutput(siblingOutputURL)
                    }
                    throw CancellationError()
                }
                self.isAV1TranscodingInProgress = false
                self.av1TranscodingProgress = 1.0
                let copiedOutputURL = self.copyForcedAV1TranscodeOutputIfNeeded(sourceURL: outputURL)
                self.logAutomation(
                    "av1_transcode_completed",
                    fields: Self.appendingCodecRouteAutomationFields(
                        to: [
                            "status": .string("ok"),
                            "filename": .string(prompt.displayName),
                            "strategy": .string(transcodeResult.strategy.rawValue),
                            "output_filename": .string(AutomationLogger.pathTail(outputURL)),
                            "managed_cache_filename": .string(managedCacheOutputURL.map(AutomationLogger.pathTail) ?? ""),
                            "managed_cache_stored": .bool(managedCacheOutputURL != nil),
                            "sibling_output_filename": .string(siblingOutputURL.map(AutomationLogger.pathTail) ?? ""),
                            "copied_output_filename": .string(copiedOutputURL.map(AutomationLogger.pathTail) ?? "")
                        ],
                        sourceCodecLabel: prompt.sourceCodec.displayName
                    )
                )

                let playbackURL = managedCacheOutputURL ?? outputURL
                if managedCacheOutputURL != nil, playbackURL != outputURL {
                    try? FileManager.default.removeItem(at: outputURL)
                }
                self.loadVideoDirectlyIfAllowed(
                    from: playbackURL,
                    displayName: prompt.displayName,
                    skipAV1Prompt: true
                )
            } catch is AV1HEVCTranscodeCancellationError {
                return
            } catch is CancellationError {
                self.isAV1TranscodingInProgress = false
                self.av1TranscodingProgress = 0.0
                return
            } catch {
                if Task.isCancelled {
                    self.isAV1TranscodingInProgress = false
                    self.av1TranscodingProgress = 0.0
                    return
                }
                let failureContext = transcodeService.lastFailureContext
                let exportError = failureContext?.error
                let statusRaw = failureContext?.statusRaw ?? -1
                self.isAV1TranscodingInProgress = false
                if let outputURL = transcodeService.activeOutputURL {
                    try? FileManager.default.removeItem(at: outputURL)
                }
                self.statusMessage = AppUIStrings.h265ConversionFailed(error.localizedDescription)
                self.logAutomation(
                    "av1_transcode_completed",
                    fields: Self.appendingCodecRouteAutomationFields(
                        to: [
                            "status": .string("error"),
                            "filename": .string(prompt.displayName),
                            "reason": .string(exportError?.localizedDescription ?? error.localizedDescription),
                            "status_raw": .int(statusRaw),
                            "error_domain": .string(exportError?.domain ?? ""),
                            "error_code": .int(exportError?.code ?? 0)
                        ],
                        sourceCodecLabel: prompt.sourceCodec.displayName
                    )
                )
            }
        }
        activeAV1TranscodeTask = transcodeTask
    }

    nonisolated static func shouldPublishAV1TranscodeCompletion(
        taskIsCancelled: Bool,
        isTranscodingInProgress: Bool
    ) -> Bool {
        !taskIsCancelled && isTranscodingInProgress
    }

    nonisolated static func shouldUseMatroskaCompatibilityTranscoder(
        sourceCodec: MediaCodecVideoCodec,
        sourceContainer: String
    ) -> Bool {
        let container = sourceContainer.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).lowercased()
        return ["webm", "mkv"].contains(container)
            && [.av1, .vp8, .vp9].contains(sourceCodec)
    }

    nonisolated static func removeStaleAV1TranscodeOutput(
        _ outputURL: URL,
        fileManager: FileManager = .default
    ) {
        try? fileManager.removeItem(at: outputURL)
    }

    @MainActor
    private func performWebMCompatibilityTranscode(
        prompt: AV1TranscodingAlertPromptState,
        outputDirectory: URL,
        service: WebMHEVCTranscodingService
    ) async throws {
        guard let sourceURL = prompt.sourceURL else {
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -20,
                userInfo: [NSLocalizedDescriptionKey: "Missing WebM transcode source."]
            )
        }
        let owner = self
        let result = try await service.transcode(
            sourceURL: sourceURL,
            outputDirectory: outputDirectory
        ) { progress in
            await MainActor.run {
                guard owner.isAV1TranscodingInProgress else { return }
                owner.av1TranscodingProgress = min(max(progress, 0), 0.99)
            }
        }
        guard Self.shouldPublishAV1TranscodeCompletion(
            taskIsCancelled: Task.isCancelled,
            isTranscodingInProgress: isAV1TranscodingInProgress
        ) else {
            Self.removeStaleAV1TranscodeOutput(result.outputURL)
            throw CancellationError()
        }
        let storeTask = Task.detached(
            priority: .utility
        ) {
            try? AV1EncodedMediaCache.store(
                transcodedURL: result.outputURL,
                sourceURL: sourceURL,
                sourceDuration: prompt.sourceDuration,
                sourceCodec: prompt.sourceCodec,
                sourceContainer: prompt.sourceContainer,
                outputCodec: .hevc,
                outputContainer: .mp4,
                conversionPolicyID: AV1EncodedMediaCachePolicy
                    .matroskaToHEVCAACMP4
            )
        }
        let managedCacheOutputURL = await withTaskCancellationHandler {
            await storeTask.value
        } onCancel: {
            storeTask.cancel()
        }
        guard Self.shouldPublishAV1TranscodeCompletion(
            taskIsCancelled: Task.isCancelled,
            isTranscodingInProgress: isAV1TranscodingInProgress
        ) else {
            Self.removeStaleAV1TranscodeOutput(result.outputURL)
            throw CancellationError()
        }
        let playbackURL = managedCacheOutputURL ?? result.outputURL
        isAV1TranscodingInProgress = false
        av1TranscodingProgress = 1
        logAutomation(
            "webm_transcode_completed",
            fields: Self.appendingCodecRouteAutomationFields(
                to: [
                    "status": .string("ok"),
                    "filename": .string(prompt.displayName),
                    "output_filename": .string(AutomationLogger.pathTail(playbackURL)),
                    "managed_cache_stored": .bool(managedCacheOutputURL != nil),
                    "source_duration_sec": .double(result.sourceInspection.durationSeconds),
                    "output_duration_sec": .double(result.outputInspection.durationSeconds),
                    "decoded_audio_sample_count": .int(result.decodedAudioSampleCount)
                ],
                sourceCodecLabel: prompt.sourceCodec.displayName
            )
        )
        if managedCacheOutputURL != nil, playbackURL != result.outputURL {
            try? FileManager.default.removeItem(at: result.outputURL)
        }
        loadVideoDirectlyIfAllowed(
            from: playbackURL,
            displayName: prompt.displayName,
            skipAV1Prompt: true
        )
    }

    func cancelAV1Transcoding() {
        if let prompt = av1TranscodingPrompt {
            logAutomation(
                "av1_transcode_prompt_dismissed",
                fields: [
                    "status": .string("cancelled"),
                    "filename": .string(prompt.displayName)
                ]
            )
        }
        av1TranscodingPrompt = nil
    }

    func cancelAV1TranscodingActive() {
        let progressAtCancel = av1TranscodingProgress
        let outputURL = activeAV1TranscodeService?.activeOutputURL
            ?? activeWebMTranscodeService?.activeOutputURL
        let outputExistedBeforeRemoval = outputURL.map {
            FileManager.default.fileExists(atPath: $0.path)
        } ?? false
        var outputRemovalSucceeded = false
        var outputRemovalError = ""

        activeAV1TranscodeTask?.cancel()
        activeAV1TranscodeService?.cancel()
        activeWebMTranscodeService?.cancel()
        isAV1TranscodingInProgress = false
        av1TranscodingProgress = 0.0
        if let outputURL {
            do {
                if FileManager.default.fileExists(atPath: outputURL.path) {
                    try FileManager.default.removeItem(at: outputURL)
                    outputRemovalSucceeded = true
                }
            } catch {
                outputRemovalError = error.localizedDescription
            }
        }
        statusMessage = AppUIStrings.h265ConversionCancelledMessage
        logAutomation(
            "av1_transcode_completed",
            fields: Self.appendingCodecRouteAutomationFields(
                to: [
                    "status": .string("cancelled"),
                    "progress_at_cancel": .double(progressAtCancel),
                    "output_filename": .string(outputURL.map(AutomationLogger.pathTail) ?? ""),
                    "output_existed_before_removal": .bool(outputExistedBeforeRemoval),
                    "output_removed": .bool(outputRemovalSucceeded),
                    "output_exists_after_removal": .bool(outputURL.map {
                        FileManager.default.fileExists(atPath: $0.path)
                    } ?? false),
                    "output_removal_error": .string(outputRemovalError)
                ],
                sourceCodecLabel: "AV1"
            )
        )
    }

    private func makeAV1TranscodeRequest(
        from prompt: AV1TranscodingAlertPromptState,
        outputDirectory: URL
    ) throws -> AV1HEVCTranscodeRequest {
        if let sourceURL = prompt.sourceURL {
            return AV1HEVCTranscodeRequest(
                source: .sourceURL(sourceURL),
                outputDirectory: outputDirectory
            )
        }
        if let photoAsset = prompt.photoAsset {
            return AV1HEVCTranscodeRequest(
                source: .asset(photoAsset.asset),
                outputDirectory: outputDirectory
            )
        }
        throw NSError(
            domain: "AV1Transcoder",
            code: -3,
            userInfo: [NSLocalizedDescriptionKey: "Missing AV1 transcode source."]
        )
    }

    @MainActor
    private func handleAV1TranscodeEvent(
        _ event: AV1HEVCTranscodeEvent,
        displayName: String
    ) {
        switch event {
        case .statusMessage(let message):
            statusMessage = message
        case .progress(let progress):
            // A cancelled transcode clears `isAV1TranscodingInProgress` and
            // resets `av1TranscodingProgress` to 0 in `cancelAV1TranscodingActive()`.
            // The transcode service may still deliver an in-flight progress event
            // after that (the event closure hops to the main actor), which would
            // overwrite the reset value and leave a stale progress reading behind.
            // Ignore progress once a transcode is no longer active so cancel wins.
            guard isAV1TranscodingInProgress else { return }
            av1TranscodingProgress = min(max(progress, 0), 0.99)
        case .sessionPrepared(let context):
            logAV1TranscodePreparedSession(
                context,
                displayName: displayName
            )
        case .retrying(let context):
            logAV1TranscodeRetry(
                context,
                displayName: displayName
            )
        }
    }

    private func logAV1TranscodePreparedSession(
        _ context: AV1HEVCTranscodePreparedSession,
        displayName: String
    ) {
        var fields: [String: AutomationLogValue] = [
            "filename": .string(displayName),
            "strategy": .string(context.strategy.rawValue),
            "preset": .string(context.preset),
            "output_type": .string(context.outputType),
            "uses_video_composition": .bool(context.usesVideoComposition)
        ]
        if let includesAudio = context.includesAudio {
            fields["includes_audio"] = .bool(includesAudio)
        }
        if let targetWidth = context.targetWidth {
            fields["target_width"] = .int(targetWidth)
        }
        if let targetHeight = context.targetHeight {
            fields["target_height"] = .int(targetHeight)
        }
        if let expectedFrameCount = context.expectedFrameCount {
            fields["expected_frame_count"] = .int(expectedFrameCount)
        }
        logAutomation(
            "av1_transcode_session_prepared",
            fields: Self.appendingCodecRouteAutomationFields(
                to: fields,
                sourceCodecLabel: "AV1"
            )
        )
    }

    private func logAV1TranscodeRetry(
        _ context: AV1HEVCTranscodeRetryContext,
        displayName: String
    ) {
        logAutomation(
            "av1_transcode_retrying",
            fields: Self.appendingCodecRouteAutomationFields(
                to: [
                    "filename": .string(displayName),
                    "strategy": .string(context.strategy.rawValue),
                    "reason": .string(context.reason),
                    "status_raw": .int(context.statusRaw),
                    "error_domain": .string(context.errorDomain),
                    "error_code": .int(context.errorCode)
                ],
                sourceCodecLabel: "AV1"
            )
        )
    }

    private func copyForcedAV1TranscodeOutputIfNeeded(sourceURL: URL) -> URL? {
        guard let rawPath = ProcessInfo.processInfo.environment["AISS_FORCE_AV1_TRANSCODE_OUTPUT_PATH"],
              !rawPath.isEmpty else {
            return nil
        }

        let destinationURL = URL(fileURLWithPath: rawPath)
        do {
            let parentURL = destinationURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            logAutomation(
                "av1_transcode_output_copied",
                fields: [
                    "status": .string("ok"),
                    "filename": .string(destinationURL.lastPathComponent)
                ]
            )
            return destinationURL
        } catch {
            logAutomation(
                "av1_transcode_output_copied",
                fields: [
                    "status": .string("error"),
                    "filename": .string(destinationURL.lastPathComponent),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return nil
        }
    }

    /// Whether an AV1 transcode should also leave a permanent `<name>_HEVC.mp4`
    /// next to the source. Default OFF (KPD-220): the app plays the
    /// temp-workspace output, so this copy was pure, unbounded storage growth.
    /// Re-enable per user via the `AISSKeepConvertedHEVCCopy` UserDefaults flag,
    /// or per launch via `AISS_KEEP_AV1_HEVC_SIBLING_COPY=1` (used by the AV1
    /// device test to still exercise the copy path).
    nonisolated static func shouldKeepConvertedHEVCSiblingCopy(
        userDefaults: UserDefaults = .standard,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if environment["AISS_KEEP_AV1_HEVC_SIBLING_COPY"] == "1" {
            return true
        }
        return userDefaults.bool(forKey: "AISSKeepConvertedHEVCCopy")
    }

    private func copyAV1TranscodeOutputNextToSourceIfPossible(
        prompt: AV1TranscodingAlertPromptState,
        transcodedURL: URL
    ) -> URL? {
        guard let sourceURL = prompt.sourceURL,
              sourceURL.isFileURL else {
            return nil
        }

        let destinationURL = av1SiblingHEVCOutputURL(
            for: sourceURL,
            transcodedURL: transcodedURL
        )
        do {
            try FileManager.default.copyItem(at: transcodedURL, to: destinationURL)
            logAutomation(
                "av1_transcode_sibling_output_copied",
                fields: [
                    "status": .string("ok"),
                    "filename": .string(destinationURL.lastPathComponent)
                ]
            )
            return destinationURL
        } catch {
            logAutomation(
                "av1_transcode_sibling_output_copied",
                fields: [
                    "status": .string("error"),
                    "filename": .string(destinationURL.lastPathComponent),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return nil
        }
    }

    private func av1SiblingHEVCOutputURL(
        for sourceURL: URL,
        transcodedURL: URL
    ) -> URL {
        let directoryURL = sourceURL.deletingLastPathComponent()
        let fileExtension = transcodedURL.pathExtension.isEmpty ? "mp4" : transcodedURL.pathExtension
        let baseName = sourceURL.deletingPathExtension().lastPathComponent + "_HEVC"
        var candidateURL = directoryURL
            .appendingPathComponent(baseName)
            .appendingPathExtension(fileExtension)
        var duplicateIndex = 1
        while FileManager.default.fileExists(atPath: candidateURL.path) {
            candidateURL = directoryURL
                .appendingPathComponent("\(baseName)_\(duplicateIndex)")
                .appendingPathExtension(fileExtension)
            duplicateIndex += 1
        }
        return candidateURL
    }
}
