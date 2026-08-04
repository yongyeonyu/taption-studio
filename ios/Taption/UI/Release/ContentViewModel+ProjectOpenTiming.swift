import AVFoundation
import Foundation

extension ContentViewModel {
    private static let projectOpenTimingPendingTraceTTL: TimeInterval = 3
    private static let projectOpenResponsivenessSampleCount = 12
    private static let projectOpenResponsivenessIntervalNanoseconds: UInt64 = 16_000_000

    func recordProjectRowTouchDown(_ entry: RecentProjectEntry, surface: String) {
        guard shouldInstrumentProjectOpenTiming(for: entry) else { return }
        beginProjectOpenTimingTrace(
            for: entry,
            surface: surface,
            touchDownSource: "touch_down"
        )
    }

    func recordProjectBrowserDismissStarted(for entry: RecentProjectEntry, surface: String) {
        guard ensureProjectOpenTimingTrace(for: entry, surface: surface) else { return }
        markProjectBrowserDismissStartedIfNeeded(
            surface: surface,
            browserPresented: true
        )
    }

    private func shouldInstrumentProjectOpenTiming(for entry: RecentProjectEntry) -> Bool {
        entry.sourceKind == .aissProject || entry.sourceKind == .fcpxmlProject
    }

    @discardableResult
    func ensureProjectOpenTimingTrace(
        for entry: RecentProjectEntry,
        surface: String
    ) -> Bool {
        guard shouldInstrumentProjectOpenTiming(for: entry) else { return false }
        if let trace = projectOpenTimingTrace,
           !trace.didLogOpenComplete,
           projectOpenTimingTraceMatches(trace, entry: entry),
           ProcessInfo.processInfo.systemUptime - trace.createdUptime <= Self.projectOpenTimingPendingTraceTTL {
            return true
        }
        beginProjectOpenTimingTrace(
            for: entry,
            surface: surface,
            touchDownSource: "open_action_fallback"
        )
        return true
    }

    @discardableResult
    private func beginProjectOpenTimingTrace(
        for entry: RecentProjectEntry,
        surface: String,
        touchDownSource: String
    ) -> ProjectOpenTimingTrace {
        let trace = ProjectOpenTimingTrace(
            traceID: UUID().uuidString,
            entryID: entry.id,
            projectPath: entry.path,
            displayName: entry.displayName,
            sourceKind: entry.sourceKind.rawValue,
            surface: surface,
            createdUptime: ProcessInfo.processInfo.systemUptime
        )
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_row_touch_down",
            fields: [
                "touch_down_source": .string(touchDownSource),
                "status": .string("started")
            ]
        )
        return trace
    }

    private func projectOpenTimingTraceMatches(
        _ trace: ProjectOpenTimingTrace,
        entry: RecentProjectEntry
    ) -> Bool {
        trace.entryID == entry.id || trace.projectPath == entry.path
    }

    func markProjectBrowserDismissStartedIfNeeded(
        surface: String,
        browserPresented: Bool
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogBrowserDismissStarted else {
            return
        }
        trace.didLogBrowserDismissStarted = true
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_browser_dismiss_started",
            fields: [
                "surface": .string(surface),
                "browser_presented": .bool(browserPresented),
                "status": .string(browserPresented ? "dismissing" : "not_presented")
            ]
        )
        completeProjectOpenTimingIfReady()
    }

    func markProjectShellInteractiveIfNeeded(
        projectURL: URL,
        subtitleCount: Int
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogShellInteractive else {
            return
        }
        trace.didLogShellInteractive = true
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_shell_interactive",
            fields: [
                "filename": .string(AutomationLogger.pathTail(projectURL)),
                "subtitle_count": .int(subtitleCount),
                "has_loaded_project_url": .bool(loadedAISSProjectURL != nil),
                "status": .string("interactive")
            ]
        )
        completeProjectOpenTimingIfReady()
    }

    func markProjectSubtitlesFirstPaintedIfNeeded(
        projectURL: URL,
        subtitleCount: Int
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogSubtitlesFirstPainted else {
            return
        }
        trace.didLogSubtitlesFirstPainted = true
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_subtitles_first_painted",
            fields: [
                "filename": .string(AutomationLogger.pathTail(projectURL)),
                "subtitle_count": .int(subtitleCount),
                "timeline_total_frames": .int(timelineTotalFrames),
                "status": .string("paint_ready")
            ]
        )
        completeProjectOpenTimingIfReady()
    }

    func markProjectOpenMediaAttachStartedIfNeeded(
        source: String,
        requestID: UUID? = nil,
        status: String = "starting"
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogMediaAttachStarted else {
            return
        }
        trace.didLogMediaAttachStarted = true
        projectOpenTimingTrace = trace
        var fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "status": .string(status)
        ]
        if let requestID {
            fields["metadata_request_id"] = .string(requestID.uuidString)
        }
        logProjectOpenTimingEvent("media_attach_started", fields: fields)
        completeProjectOpenTimingIfReady()
    }

    func markProjectOpenMediaAttachReadyIfNeeded(
        source: String,
        requestID: UUID? = nil,
        status: String = "ready"
    ) {
        guard let existing = projectOpenTimingTrace,
              !existing.didLogMediaAttachReady else {
            return
        }
        // project-open-timing-media-attach-order: some device paths (e.g. an
        // already-attached/fast media path) reach "ready" before "started" was
        // ever marked. The timing analyzer computes
        // media_attach_duration = ready − started, so an out-of-order pair
        // yields a negative duration and a failed_event_order classification.
        // Back-fill "started" first so the two events are always emitted in
        // contract order (duration collapses to ~0 when start was never
        // separately observed).
        if !existing.didLogMediaAttachStarted {
            markProjectOpenMediaAttachStartedIfNeeded(source: source, requestID: requestID)
        }
        guard var trace = projectOpenTimingTrace,
              !trace.didLogMediaAttachReady else {
            return
        }
        trace.didLogMediaAttachReady = true
        projectOpenTimingTrace = trace
        var fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "has_player": .bool(player != nil),
            "has_selected_video": .bool(selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier != nil),
            "status": .string(status)
        ]
        if let requestID {
            fields["metadata_request_id"] = .string(requestID.uuidString)
        }
        logProjectOpenTimingEvent("media_attach_ready", fields: fields)
        completeProjectOpenTimingIfReady()
    }

    func markProjectOpenWaveformDeferredStartedIfNeeded(
        requestID: UUID? = nil,
        delayNanoseconds: UInt64? = nil,
        status: String = "deferred"
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogWaveformDeferredStarted else {
            return
        }
        trace.didLogWaveformDeferredStarted = true
        projectOpenTimingTrace = trace
        var fields: [String: AutomationLogValue] = [
            "status": .string(status)
        ]
        if let requestID {
            fields["waveform_request_id"] = .string(requestID.uuidString)
        }
        if let delayNanoseconds {
            fields["delay_ms"] = .double(Double(delayNanoseconds) / 1_000_000)
        }
        logProjectOpenTimingEvent("waveform_deferred_started", fields: fields)
        completeProjectOpenTimingIfReady()
    }

    func markProjectOpenNoRuntimeMediaIfNeeded(reason: String) {
        markProjectOpenMediaAttachStartedIfNeeded(
            source: reason,
            status: "no_runtime_media"
        )
        markProjectOpenMediaAttachReadyIfNeeded(
            source: reason,
            status: "no_runtime_media"
        )
        markProjectOpenWaveformDeferredStartedIfNeeded(
            status: "not_scheduled_no_runtime_media"
        )
    }

    private func completeProjectOpenTimingIfReady() {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogOpenComplete,
              trace.didLogBrowserDismissStarted,
              trace.didLogShellInteractive,
              trace.didLogSubtitlesFirstPainted,
              trace.didLogMediaAttachStarted,
              trace.didLogMediaAttachReady,
              trace.didLogWaveformDeferredStarted else {
            return
        }
        trace.didLogOpenComplete = true
        projectOpenTimingTrace = trace
        // Arms the "project open -> first real pan callback" contract window.
        // The next drag summary carries the measured milliseconds exactly once,
        // so the device log owns that number instead of inferring it from the
        // XCUI drag action (which also contains harness accessibility queries).
        ProjectOpenFirstInputLatencyProbe.shared.markProjectOpenComplete()
        logProjectOpenTimingEvent(
            "project_open_complete",
            fields: [
                "subtitle_count": .int(subtitles.count),
                "has_player": .bool(player != nil),
                "has_waveform_task": .bool(waveformLoadTask != nil),
                "status": .string("ok")
            ]
        )
        projectOpenTimingTrace = nil
    }

    func currentProjectOpenTraceContext() -> ProjectOpenTraceContext? {
        projectOpenTimingTrace.map(ProjectOpenTraceContext.init(trace:))
    }

    func projectOpenTraceFields(
        _ context: ProjectOpenTraceContext?
    ) -> [String: AutomationLogValue] {
        guard let context else { return [:] }
        return [
            "project_open_trace_id": .string(context.traceID),
            "project_open_entry_id": .string(context.entryID),
            "project_open_path": .string(DiagnosticsUserContentMask.path(context.projectPath)),
            "project_open_display_name": .string(
                DiagnosticsUserContentMask.displayName(context.displayName)
            ),
            "project_open_surface": .string(context.surface),
            "source_kind": .string(context.sourceKind)
        ]
    }

    func fieldsWithProjectOpenTrace(
        _ fields: [String: AutomationLogValue],
        context: ProjectOpenTraceContext?
    ) -> [String: AutomationLogValue] {
        var resolvedFields = fields
        resolvedFields.merge(projectOpenTraceFields(context)) { _, new in new }
        return resolvedFields
    }

    @discardableResult
    func logProjectOpenMainActorPhase(
        _ phase: String,
        source: String,
        phaseStartedUptime: TimeInterval,
        openStartedUptime: TimeInterval,
        context: ProjectOpenTraceContext?,
        fields: [String: AutomationLogValue] = [:]
    ) -> TimeInterval {
        let finishedUptime = ProcessInfo.processInfo.systemUptime
        var resolvedFields = fieldsWithProjectOpenTrace([
            "phase": .string(phase),
            "source": .string(source),
            "phase_elapsed_ms": .double(
                max(0, finishedUptime - phaseStartedUptime) * 1_000
            ),
            "open_elapsed_ms": .double(
                max(0, finishedUptime - openStartedUptime) * 1_000
            ),
            "thread": .string(Thread.isMainThread ? "main" : "background"),
            "status": .string("finished")
        ], context: context)
        for (key, value) in fields {
            resolvedFields[key] = value
        }
        logAutomation("project_open_main_actor_phase", fields: resolvedFields)
        return ProcessInfo.processInfo.systemUptime
    }

    /// Starts before synchronous project application. The first-resume delay
    /// measures how long the main actor could not service queued work; the
    /// following 16 ms samples catch immediate SwiftUI/player follow-up stalls.
    /// This is one bounded probe per project open and never runs per frame.
    func scheduleProjectOpenMainActorResponsivenessProbe(
        source: String,
        scheduledUptime: TimeInterval,
        context: ProjectOpenTraceContext?
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let firstResumeDelayMS = max(
                0,
                ProcessInfo.processInfo.systemUptime - scheduledUptime
            ) * 1_000
            let intervalNanoseconds = Self.projectOpenResponsivenessIntervalNanoseconds
            let intervalMS = Double(intervalNanoseconds) / 1_000_000
            var samplesMS: [Double] = []
            samplesMS.reserveCapacity(Self.projectOpenResponsivenessSampleCount)
            for _ in 0..<Self.projectOpenResponsivenessSampleCount {
                let started = ProcessInfo.processInfo.systemUptime
                try? await Task.sleep(nanoseconds: intervalNanoseconds)
                samplesMS.append(
                    max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
                )
            }
            let sortedSamples = samplesMS.sorted()
            let p50 = Self.projectOpenTimingPercentile(sortedSamples, percentile: 0.50)
            let p95 = Self.projectOpenTimingPercentile(sortedSamples, percentile: 0.95)
            self.logAutomation(
                "project_open_main_actor_responsiveness",
                fields: self.fieldsWithProjectOpenTrace([
                    "source": .string(source),
                    "first_resume_delay_ms": .double(firstResumeDelayMS),
                    "sample_count": .int(samplesMS.count),
                    "target_interval_ms": .double(intervalMS),
                    "sample_p50_ms": .double(p50),
                    "sample_p95_ms": .double(p95),
                    "sample_max_ms": .double(samplesMS.max() ?? 0),
                    "samples_ms": .string(
                        samplesMS.map { String(format: "%.2f", $0) }.joined(separator: ",")
                    ),
                    "status": .string("finished")
                ], context: context)
            )
        }
    }

    private nonisolated static func projectOpenTimingPercentile(
        _ sortedValues: [Double],
        percentile: Double
    ) -> Double {
        guard !sortedValues.isEmpty else { return 0 }
        let clamped = min(max(percentile, 0), 1)
        let index = Int(
            (Double(sortedValues.count - 1) * clamped).rounded(.toNearestOrAwayFromZero)
        )
        return sortedValues[min(max(index, 0), sortedValues.count - 1)]
    }

    private func logProjectOpenTimingEvent(
        _ event: String,
        fields: [String: AutomationLogValue]
    ) {
        guard let trace = projectOpenTimingTrace else { return }
        var resolvedFields = projectOpenTraceFields(ProjectOpenTraceContext(trace: trace))
        for (key, value) in fields {
            resolvedFields[key] = value
        }
        logAutomation(event, fields: resolvedFields)
    }

}
