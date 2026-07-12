import Foundation

extension ContentViewModel {
    /// Repo-owned playable sample video bundled in `Taption/Resources/`
    /// (`taption_test_sample.mp4`). Resolvable on a physical device — unlike a
    /// host Mac path — so real-touch UI tests have a real fixture to load.
    static func bundledPreloadSampleVideoURL() -> URL? {
        for ext in ["mp4", "mov", "m4v"] {
            if let url = Bundle.main.url(forResource: "taption_test_sample", withExtension: ext) {
                return url
            }
        }
        return nil
    }

    /// Optional bundled subtitle companion; nil when none is bundled (the
    /// current branch ships only the video sample, which is all the playback /
    /// scrub / cut-boundary owner-pain tests need).
    static func bundledPreloadSampleSubtitleURL() -> URL? {
        Bundle.main.url(forResource: "taption_test_sample", withExtension: "srt")
    }

    func preloadLocalFixturesIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_PRELOAD_LOCAL_FIXTURE"] == "1" else { return }

        var preloadURLs: [URL] = []
        var missingPaths: [String] = []
        // KPD-219e: a physical-device XCUITest cannot read a host Mac path
        // (`AISS_PRELOAD_VIDEO_PATH=/Users/.../bench.mp4`), which made every
        // real-touch owner-pain test fail on a missing fixture (DEX-198: 48/57).
        // Resolve a repo-owned, on-device, PLAYABLE sample bundled in
        // `Taption/Resources/` instead: it is used whenever the bundled sample
        // is explicitly requested, or when the requested video path is
        // absent/unreadable on this device.
        let bundledRequested = env["AISS_PRELOAD_BUNDLED_SAMPLE"] == "1"
        if selectedVideoURL == nil {
            let requestedVideoPath = env["AISS_PRELOAD_VIDEO_PATH"].flatMap { $0.isEmpty ? nil : $0 }
            let requestedVideoExists = requestedVideoPath.map { FileManager.default.fileExists(atPath: $0) } ?? false
            if let path = requestedVideoPath, requestedVideoExists {
                preloadURLs.append(URL(fileURLWithPath: path))
            } else if let bundled = Self.bundledPreloadSampleVideoURL(), bundledRequested || requestedVideoPath == nil || !requestedVideoExists {
                preloadURLs.append(bundled)
            } else if let path = requestedVideoPath {
                preloadURLs.append(URL(fileURLWithPath: path))
                missingPaths.append(path)
            }
        }
        if selectedSrtURL == nil {
            let requestedSrtPath = env["AISS_PRELOAD_SRT_PATH"].flatMap { $0.isEmpty ? nil : $0 }
            let requestedSrtExists = requestedSrtPath.map { FileManager.default.fileExists(atPath: $0) } ?? false
            if let path = requestedSrtPath, requestedSrtExists {
                preloadURLs.append(URL(fileURLWithPath: path))
            } else if let bundled = Self.bundledPreloadSampleSubtitleURL(), bundledRequested || requestedSrtPath == nil || !requestedSrtExists {
                preloadURLs.append(bundled)
            } else if let path = requestedSrtPath, !bundledRequested {
                // DEX-203: only surface a missing SRT when a real host SRT was
                // expected. With the bundled sample (no paired .srt is shipped),
                // omit the unreachable host SRT entirely — the fixture is a valid
                // VIDEO-ONLY load (playback / scrub / cut-boundary need no
                // subtitles), so this must not log missing_fixture_files.
                preloadURLs.append(URL(fileURLWithPath: path))
                missingPaths.append(path)
            }
        }
        guard !preloadURLs.isEmpty else { return }

        let expandedURLs = PairedFileResolver.expandedImportURLs(for: preloadURLs)
        // A missing host fixture used to fail SILENTLY here: no media opened, so
        // downstream forced fixtures (e.g. nle_multiclip_forced_fixture) never
        // fired and tests timed out with an empty filtered log (DEX-113).
        // Surface the exact missing path in the automation log instead.
        logAutomation(
            "fixture_preload_resolved",
            fields: [
                "selected_count": .int(preloadURLs.count),
                "resolved_count": .int(expandedURLs.count),
                "missing_count": .int(missingPaths.count),
                "missing_paths": .string(missingPaths.joined(separator: ";")),
                "status": .string(missingPaths.isEmpty ? "ok" : "missing_fixture_files")
            ]
        )
        handleImportedFiles(expandedURLs)
        applyForcedGlobalCanvasOverlapIfNeeded()
        applyForcedUnsavedChangeMarkersForSnapshotIfNeeded()
        createPreloadedVoiceInputPlaceholderIfNeeded()
        requestForcedSeekToFirstSubtitleIfNeeded()
        requestForcedAV1TranscodeConfirmationIfNeeded()
        requestForcedVideoWithSubtitlesExportIfNeeded()
        requestForcedSubtitleOnlyExportIfNeeded()
        requestForcedFCPXMLExportIfNeeded()
        #if DEBUG
        requestForcedProjectBrowserFixtureIfNeeded()
        #endif
    }

    #if DEBUG
    /// Seeds a genuine managed `.aissproj`, then presents the production
    /// project browser so XCUITest can press its real row. This closes the gap
    /// between launch fixtures and `projectBrowserSheet`: save, listing,
    /// row-touch feedback, project reader, media attach and timing trace all
    /// stay on their production paths. The hook is Debug + internal-channel +
    /// explicit-env gated and cannot run in a release build.
    private func requestForcedProjectBrowserFixtureIfNeeded() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AISS_FORCE_PROJECT_BROWSER_FIXTURE"] == "1",
              environment["AISS_APP_CHANNEL"] == "internal",
              !didRequestForcedProjectBrowserFixture else {
            return
        }
        didRequestForcedProjectBrowserFixture = true
        if environment[ProjectBrowserAutomationFixture.photosFixtureEnvironmentKey] == "1" {
            Task { @MainActor [weak self] in
                await self?.prepareForcedPhotosProjectBrowserFixture()
            }
        } else {
            attemptForcedProjectBrowserFixture(attempt: 0)
        }
    }

    private func prepareForcedPhotosProjectBrowserFixture() async {
        let projectDirectory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent("project", isDirectory: true)
        let identifiers = ProjectBrowserAutomationFixture.photoLibraryIdentifiers(
            in: projectDirectory
        )
        guard !identifiers.isEmpty else {
            logAutomation(
                "project_browser_photos_fixture_source_resolved",
                fields: [
                    "candidate_count": .int(0),
                    "status": .string("missing_project_photo_identifiers")
                ]
            )
            return
        }

        var failureCount = 0
        for (index, identifier) in identifiers.enumerated() {
            do {
                let video = try await PhotoLibraryVideoPlaybackPipeline.load(
                    localIdentifier: identifier
                )
                selectedPhotoLibraryVideoIdentifier = video.localIdentifier
                loadPhotoLibraryVideo(video)
                logAutomation(
                    "project_browser_photos_fixture_source_resolved",
                    fields: [
                        "candidate_count": .int(identifiers.count),
                        "candidate_index": .int(index),
                        "failed_candidate_count": .int(failureCount),
                        "display_name": .string(video.displayName),
                        "status": .string("ok")
                    ]
                )
                attemptForcedProjectBrowserFixture(attempt: 0)
                return
            } catch {
                failureCount += 1
            }
        }

        logAutomation(
            "project_browser_photos_fixture_source_resolved",
            fields: [
                "candidate_count": .int(identifiers.count),
                "failed_candidate_count": .int(failureCount),
                "status": .string("no_resolvable_photo_asset")
            ]
        )
    }

    private func attemptForcedProjectBrowserFixture(attempt: Int) {
        guard !didForceProjectBrowserFixture else { return }
        let isReady = ProjectBrowserAutomationFixture.hasReadyMediaSource(
            selectedVideoURL: selectedVideoURL,
            selectedPhotoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier
        )
            && player != nil
            && videoState.totalFrames > 0
            && videoState.durationFrameTime > 0
        guard isReady else {
            guard attempt < ProjectBrowserAutomationFixture.maximumReadyAttempts else {
                logAutomation(
                    "project_browser_fixture_seeded",
                    fields: [
                        "attempt": .int(attempt),
                        "has_video_url": .bool(selectedVideoURL != nil),
                        "has_photo_identifier": .bool(
                            selectedPhotoLibraryVideoIdentifier?.isEmpty == false
                        ),
                        "has_player": .bool(player != nil),
                        "total_frames": .int(videoState.totalFrames),
                        "status": .string("timeout_waiting_for_media")
                    ]
                )
                return
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: ProjectBrowserAutomationFixture.retryDelayNanoseconds)
                self?.attemptForcedProjectBrowserFixture(attempt: attempt + 1)
            }
            return
        }

        let denseSubtitles = ProjectBrowserAutomationFixture.makeDenseSubtitles(
            duration: videoState.durationFrameTime
        )
        subtitles = denseSubtitles
        selectedSubtitleID = denseSubtitles.first?.id

        let isPhotosFixture = ProcessInfo.processInfo.environment[
            ProjectBrowserAutomationFixture.photosFixtureEnvironmentKey
        ] == "1"
        guard let result = saveCurrentLocalProjectSnapshot(
            reason: "project_browser_xcui_fixture",
            updatesStatus: false,
            projectNameOverride: isPhotosFixture
                ? ProjectBrowserAutomationFixture.photosProjectName
                : ProjectBrowserAutomationFixture.projectName
        ) else {
            logAutomation(
                "project_browser_fixture_seeded",
                fields: [
                    "attempt": .int(attempt),
                    "subtitle_count": .int(denseSubtitles.count),
                    "status": .string("save_failed")
                ]
            )
            return
        }

        didForceProjectBrowserFixture = true
        logAutomation(
            "project_browser_fixture_seeded",
            fields: [
                "project_filename": .string(AutomationLogger.pathTail(result.projectURL)),
                "subtitle_count": .int(result.subtitleCount),
                "project_open_scenario": .string(
                    isPhotosFixture ? "photos_backed_current_identifier" : "large_subtitle_reference"
                ),
                "media_source": .string(isPhotosFixture ? "photo_library" : "file"),
                "has_photo_identifier": .bool(
                    isPhotosFixture && selectedPhotoLibraryVideoIdentifier?.isEmpty == false
                ),
                "status": .string("ok")
            ]
        )
        presentProjectBrowser()
    }
    #endif

    /// Automation hook: with `AISS_FORCE_SUBTITLE_ONLY_EXPORT=1`, run the
    /// subtitle-only (transparent-strip, VFR) export once subtitles are ready.
    /// Combined with `AISS_FORCE_EXPORT_COPY_PATH` the rendered file is copied to
    /// a known location; the `subtitle_video_export_rendered` event then carries
    /// `elapsed_ms` / `frames_per_second` / `output_bytes` for the perf loop.
    private func requestForcedSubtitleOnlyExportIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_SUBTITLE_ONLY_EXPORT"] == "1",
              !didForceSubtitleOnlyExport else {
            return
        }

        let hasExportableSubtitle = correctedSubtitlesForCurrentFPS().contains {
            !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        // `.matchLoadedVideo` resolves the render width from the loaded video's
        // resolution, so the video must finish loading before we fire. Firing on
        // subtitle-readiness alone raced ahead of the video load and failed with
        // `missingLoadedVideoWidth` ("No loaded video") — DEX-001.
        let isVideoLoaded = subtitleVideoExportLoadedVideoWidth != nil
        guard hasExportableSubtitle, isVideoLoaded else {
            guard attempt < 20 else {
                logAutomation(
                    "subtitle_only_export_forced",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt),
                        "has_subtitle": .bool(hasExportableSubtitle),
                        "video_loaded": .bool(isVideoLoaded)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.requestForcedSubtitleOnlyExportIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceSubtitleOnlyExport = true
        logAutomation(
            "subtitle_only_export_forced",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            self.requestSubtitleVideoExport(
                styleSettings: self.subtitleStyleSettings,
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                bypassesAdGate: true
            )
        }
    }

    private func requestForcedAV1TranscodeConfirmationIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_AV1_TRANSCODE_CONFIRM"] == "1",
              !didForceAV1TranscodeConfirmation else {
            return
        }

        guard av1TranscodingPrompt != nil else {
            guard attempt < 40 else {
                logAutomation(
                    "av1_transcode_forced_confirmation",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.requestForcedAV1TranscodeConfirmationIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceAV1TranscodeConfirmation = true
        logAutomation(
            "av1_transcode_forced_confirmation",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.confirmAV1Transcoding()
        }
    }

    func requestForcedSRTExportAdGateIfNeeded() {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_SRT_EXPORT_AD_GATE"] == "1",
              !didForceSRTExportAdGate else {
            return
        }
        didForceSRTExportAdGate = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.requestSRTExport()
            self.requestForcedSRTExportAdActionIfNeeded()
        }
    }

    private func requestForcedSRTExportAdActionIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard let action = env["AISS_FORCE_SRT_EXPORT_AD_ACTION"]?.lowercased(),
              !didForceSRTExportAdAction else {
            return
        }

        guard srtExportAdGatePresentation != nil else {
            guard attempt < 20 else {
                logAutomation(
                    "srt_export_ad_gate_forced_action",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt),
                        "action": .string(action)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.requestForcedSRTExportAdActionIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceSRTExportAdAction = true
        logAutomation(
            "srt_export_ad_gate_forced_action",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt),
                "action": .string(action)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            switch action {
            case "save":
                self.continueSRTExportAfterAdGate()
            case "save_as", "saveas":
                self.continueSRTSaveAsAfterAdGate()
            case "cancel":
                self.cancelSRTExportAdGate()
            default:
                self.didForceSRTExportAdAction = false
                self.logAutomation(
                    "srt_export_ad_gate_forced_action",
                    fields: [
                        "status": .string("unsupported"),
                        "attempt": .int(attempt),
                        "action": .string(action)
                    ]
                )
            }
        }
    }

    private func requestForcedVideoWithSubtitlesExportIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_VIDEO_WITH_SUBTITLES_EXPORT"] == "1",
              !didForceVideoWithSubtitlesExport else {
            return
        }

        let canExport = burnedSubtitleVideoExportSource != nil &&
            correctedSubtitlesForCurrentFPS().contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        guard canExport else {
            guard attempt < 20 else {
                logAutomation(
                    "video_with_subtitles_export_forced",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.requestForcedVideoWithSubtitlesExportIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceVideoWithSubtitlesExport = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            self.requestVideoWithSubtitlesExport(styleSettings: self.subtitleStyleSettings)
        }
    }

    private func requestForcedFCPXMLExportIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard let rawMode = env["AISS_FORCE_FCPXML_EXPORT"]?.lowercased(),
              !rawMode.isEmpty,
              !didForceFCPXMLExport else {
            return
        }

        let videoMode: FinalCutProjectExportVideoMode
        switch rawMode {
        case "1", "include_video", "includevideo", "video":
            videoMode = .ipad
        case "exclude_video", "excludevideo", "subtitle_only", "subtitles_only":
            videoMode = .excludeVideo
        default:
            logAutomation(
                "fcpxml_export_forced",
                fields: [
                    "status": .string("unsupported"),
                    "mode": .string(rawMode)
                ]
            )
            return
        }

        let hasExportableVideo = selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier != nil
        let hasExportableSubtitle = correctedSubtitlesForCurrentFPS().contains {
            !$0.isGap && !$0.text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty
        }
        guard hasExportableVideo, hasExportableSubtitle else {
            guard attempt < 20 else {
                logAutomation(
                    "fcpxml_export_forced",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt),
                        "mode": .string(rawMode)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.requestForcedFCPXMLExportIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceFCPXMLExport = true
        logAutomation(
            "fcpxml_export_forced",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt),
                "mode": .string(videoMode.rawValue)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.requestFCPXMLExport(videoMode: videoMode)
        }
    }

    func copyForcedPreparedExportIfNeeded(sourceURL: URL, operation: SubtitleVideoExportProgressOperation) {
        guard let rawPath = ProcessInfo.processInfo.environment["AISS_FORCE_EXPORT_COPY_PATH"],
              !rawPath.isEmpty else {
            return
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
                "forced_export_copied",
                fields: [
                    "status": .string("ok"),
                    "operation": .string(exportProgressOperationName(operation)),
                    "filename": .string(destinationURL.lastPathComponent)
                ]
            )
        } catch {
            logAutomation(
                "forced_export_copied",
                fields: [
                    "status": .string("error"),
                    "operation": .string(exportProgressOperationName(operation)),
                    "filename": .string(destinationURL.lastPathComponent),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func exportProgressOperationName(_ operation: SubtitleVideoExportProgressOperation?) -> String {
        switch operation {
        case .subtitleOnly:
            return "subtitle_only"
        case .videoWithSubtitles:
            return "video_with_subtitles"
        case .fcpxmlIncludeVideo:
            return "fcpxml_include_video"
        case .none:
            return "unknown"
        }
    }
}

nonisolated enum ProjectBrowserAutomationFixture {
    static let projectName = "Taption Project Browser Timing Fixture"
    static let photosProjectName = "Taption Photos Project Browser Fixture"
    static let photosFixtureEnvironmentKey = "AISS_FORCE_PROJECT_BROWSER_PHOTOS_FIXTURE"
    static let subtitleCount = 320
    static let minimumSubtitleTimelineDuration: TimeInterval = 180
    static let maximumReadyAttempts = 80
    static let retryDelayNanoseconds: UInt64 = 250_000_000

    static func hasReadyMediaSource(
        selectedVideoURL: URL?,
        selectedPhotoLibraryVideoIdentifier: String?
    ) -> Bool {
        selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier?.isEmpty == false
    }

    static func photoLibraryIdentifiers(
        in projectDirectory: URL,
        fileManager: FileManager = .default
    ) -> [String] {
        let files = (try? fileManager.contentsOfDirectory(
            at: projectDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        var identifiers: [String] = []
        for url in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
        where url.lastPathComponent.lowercased().hasSuffix(".taption.json") {
            guard let data = try? Data(contentsOf: url),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let media = root["media"] as? [String: Any],
                  let rawIdentifier = media["photo_library_identifier"] as? String else {
                continue
            }
            let identifier = rawIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !identifier.isEmpty, !identifiers.contains(identifier) else { continue }
            identifiers.append(identifier)
        }
        return identifiers
    }

    static func makeDenseSubtitles(duration: TimeInterval) -> [SubtitleSegment] {
        let resolvedDuration = max(duration, minimumSubtitleTimelineDuration)
        let slot = resolvedDuration / Double(subtitleCount)
        let cueDuration = min(max(slot * 0.72, 0.04), slot)
        return (0..<subtitleCount).map { offset in
            let start = min(Double(offset) * slot, resolvedDuration - 0.001)
            let end = min(resolvedDuration, max(start + 0.001, start + cueDuration))
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: end,
                text: "Project browser timing subtitle \(offset + 1)",
                source: "Project Browser Automation Fixture"
            )
        }
    }
}
