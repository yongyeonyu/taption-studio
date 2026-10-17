#if DEBUG
import Foundation

// MARK: - Help capture seam (DEBUG + internal channel only)
//
// Two launch-environment seams for the Help capture driver:
//
// 1. `AISS_HELP_START_STATE=<start-chN>` opens the chapter start state (a
//    `.finalier` package, built first when missing or when
//    `AISS_HELP_START_STATE_BUILD=1`) through the normal project open path.
// 2. A metrics reporter publishes the app's own state (clip count, subtitle
//    count, playhead frame, ...) as JSON through the existing 1x1
//    `status.beta_device_test` accessibility element and, when
//    `AISS_HELP_CAPTURE_STATE_PATH` is set, to that file. The capture driver
//    reads these numbers for the "what changed" chips; nothing is typed by hand.
//
// Every read goes through `HelpScreenshotForceState`, which refuses all seams
// unless the build is on the internal channel, and the whole file is compiled
// out of release builds.

extension ContentViewModel {
    /// Prefix of the accessibility value that carries the reported metrics JSON.
    static let helpCaptureStatePrefix = "help_capture_state:"

    private static var didStartHelpStartState = false

    /// Call once from the launch fixture hook.
    func runHelpStartStateIfRequested(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        guard !Self.didStartHelpStartState,
              let stateID = HelpScreenshotForceState.value(
                  HelpStartStateCatalog.launchStateKey, environment: environment
              ) else { return }
        Self.didStartHelpStartState = true
        let statePath = HelpScreenshotForceState.value(
            HelpStartStateCatalog.captureStatePathKey, environment: environment
        )
        let reporter = HelpCaptureStateReporter.shared
        reporter.start(model: self, startStateID: stateID, filePath: statePath)

        guard let recipe = HelpStartStateCatalog.recipe(id: stateID) else {
            logAutomation(
                "help_start_state_rejected",
                fields: ["reason": .string("unknown_state"), "state": .string(stateID), "status": .string("rejected")]
            )
            reporter.markReady(error: "unknown_state")
            return
        }
        guard recipe.opensProject else {
            reporter.markReady()
            return
        }

        let directory = HelpScreenshotForceState.value(
            HelpStartStateCatalog.launchDirectoryKey, environment: environment
        ).map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Self.defaultHelpStartStateDirectory
        let packageURL = directory.appendingPathComponent(recipe.fileName, isDirectory: true)
        let rebuild = HelpScreenshotForceState.isEnabled(
            HelpStartStateCatalog.launchBuildKey, environment: environment
        )
        if rebuild || !FileManager.default.fileExists(atPath: packageURL.path) {
            do {
                _ = try HelpStartStateBuilder.build(recipe, into: directory)
            } catch {
                logAutomation(
                    "help_start_state_build_failed",
                    fields: [
                        "state": .string(stateID),
                        "error": .string(String(describing: error)),
                        "status": .string("error")
                    ]
                )
                reporter.markReady(error: "build_failed")
                return
            }
        }
        logAutomation(
            "help_start_state_opening",
            fields: ["state": .string(stateID), "status": .string("opening")]
        )
        handleImportedFiles([packageURL])
        Task { @MainActor [weak self] in
            await self?.finishHelpStartState(recipe)
        }
    }

    static var defaultHelpStartStateDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("HelpStartStates", isDirectory: true)
    }

    /// Waits for the opened project, applies what a package cannot store (the
    /// selected subtitle) and tells the driver the state is ready.
    private func finishHelpStartState(_ recipe: HelpStartStateRecipe) async {
        let deadline = Date().addingTimeInterval(45)
        while Date() < deadline {
            let loaded = player != nil && videoState.totalFrames > 0 && loadedAISSProjectURL != nil
            let hasSubtitles = !recipe.hasSubtitles || subtitles.contains { !$0.isGap && !$0.isBlankSubtitle }
            if loaded && hasSubtitles { break }
            try? await Task.sleep(for: .milliseconds(200))
        }
        let ready = player != nil && videoState.totalFrames > 0
        if ready, let number = recipe.selectedSubtitleNumber {
            let rows = subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }
            if rows.indices.contains(number - 1) {
                selectedSubtitleID = rows[number - 1].id
            }
        }
        // Let the editor lay out and the first frame render before the driver looks.
        try? await Task.sleep(for: .milliseconds(1_200))
        logAutomation(
            "help_start_state_ready",
            fields: [
                "state": .string(recipe.id),
                "subtitle_count": .int(subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }.count),
                "total_frames": .int(videoState.totalFrames),
                "status": .string(ready ? "ok" : "timeout")
            ]
        )
        HelpCaptureStateReporter.shared.markReady(error: ready ? nil : "project_not_loaded")
    }
}

// MARK: - Reporter

@MainActor
final class HelpCaptureStateReporter {
    static let shared = HelpCaptureStateReporter()

    private weak var model: ContentViewModel?
    private var startStateID = ""
    private var filePath: String?
    private var isReady = false
    private var errorCode: String?
    private var sequence = 0
    private var lastPayload = ""
    private var task: Task<Void, Never>?

    func start(model: ContentViewModel, startStateID: String, filePath: String?) {
        self.model = model
        self.startStateID = startStateID
        self.filePath = filePath
        task?.cancel()
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.publish()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    func markReady(error: String? = nil) {
        isReady = error == nil
        errorCode = error
        publish()
    }

    /// Publishes only when the payload changed, so an idle editor is not
    /// re-evaluated by the reporter.
    private func publish() {
        guard let model else { return }
        let metrics = model.helpCaptureMetrics()
        let body: [String: Any] = [
            "schema": 1,
            "startState": startStateID,
            "ready": isReady,
            "error": errorCode ?? "",
            "metrics": metrics.mapValues { value -> Any in
                switch value {
                case .int(let number): return number
                case .string(let text): return text
                }
            }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8), json != lastPayload else { return }
        lastPayload = json
        sequence += 1
        model.betaDeviceTestAccessibilityStatus = ContentViewModel.helpCaptureStatePrefix + json
        if let filePath {
            let sequenced = json.dropLast() + ",\"sequence\":\(sequence)}"
            try? Data(sequenced.utf8).write(to: URL(fileURLWithPath: filePath), options: .atomic)
        }
    }
}

// MARK: - Metrics

extension ContentViewModel {
    /// Every metric the app can report today. A manifest step whose
    /// `metricsToCapture` names a metric missing from this set cannot be captured
    /// yet (the driver lists it instead of inventing a value).
    static let helpCaptureReportedMetricNames: Set<String> = [
        "clipCount", "subtitleCount", "silenceRowCount", "playheadFrame", "isPlaying",
        "selectedSubtitleIndex", "subtitleText", "subtitleStartFrame", "subtitleEndFrame",
        "undoDepth", "redoDepth", "cutCount", "speechRegionCount", "speakerCount",
        "markerCount", "transitionCount", "selectedClipIndex", "clipDurationFrames",
        "clipOrder", "loopActive", "analysisProgress", "recentProjectCount"
    ]

    func helpCaptureMetrics() -> [String: HelpGuideMetricValue] {
        let rows = subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }
        let fps = videoState.normalizedFPS
        var metrics: [String: HelpGuideMetricValue] = [
            "clipCount": .int(nleTimelineClips.count),
            "subtitleCount": .int(rows.count),
            "silenceRowCount": .int(subtitles.filter(\.isGap).count),
            "playheadFrame": .int(videoState.currentFrame),
            "isPlaying": .int(isPlaying ? 1 : 0),
            "undoDepth": .int(subtitleUndoCount),
            "redoDepth": .int(subtitleRedoCount),
            "cutCount": .int(timelineCutBoundaryCandidates.count),
            "speechRegionCount": .int(waveformSpeechRanges.count),
            "speakerCount": .int(Set(rows.compactMap(\.speaker)).count),
            "markerCount": .int(timelineMarkers.count),
            "transitionCount": .int(nleClipTransitions.count),
            "loopActive": .int(isSelectedSubtitleLoopPlaybackActive ? 1 : 0),
            "analysisProgress": .int(Int(((clipAnalysisProgress ?? 0) * 100).rounded())),
            "recentProjectCount": .int(recentProjects.count),
            "clipOrder": .string(nleTimelineClips.map(\.id).joined(separator: ","))
        ]
        if let selectedID = selectedSubtitleID,
           let offset = rows.firstIndex(where: { $0.id == selectedID }) {
            let selected = rows[offset]
            let range = FrameClockSync.segmentFrameRange(for: selected, fps: fps)
            metrics["selectedSubtitleIndex"] = .int(offset + 1)
            metrics["subtitleText"] = .string(selected.text)
            metrics["subtitleStartFrame"] = .int(range.lowerBound)
            metrics["subtitleEndFrame"] = .int(range.upperBound)
        } else {
            metrics["selectedSubtitleIndex"] = .int(0)
            metrics["subtitleText"] = .string("")
        }
        if let clipID = selectedNLEClipID,
           let offset = nleTimelineClips.firstIndex(where: { $0.id == clipID }) {
            metrics["selectedClipIndex"] = .int(offset + 1)
            let clip = nleTimelineClips[offset]
            metrics["clipDurationFrames"] = .int(clip.timelineEndFrame - clip.timelineStartFrame)
        } else {
            metrics["selectedClipIndex"] = .int(0)
        }
        return metrics
    }
}
#endif
