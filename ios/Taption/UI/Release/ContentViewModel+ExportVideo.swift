import Foundation
import Combine
import AVFoundation
import TaptionVideoOutputKit
import UIKit
#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
import TaptionAOMCodecs
import TaptionWebMCodecs
#endif

// MARK: - Export Video Helper Types
actor SubtitleVideoExportProgressRelay {
    private let update: @MainActor @Sendable (Double) -> Void

    init(update: @escaping @MainActor @Sendable (Double) -> Void) {
        self.update = update
    }

    func report(_ value: Double) async {
        await update(max(0, min(value, 1)))
    }
}

/// Last window bounds `ContentViewModel.subtitleExportActiveWindowBounds()`
/// resolved in this process; reused while no scene exposes a window.
@MainActor private var lastKnownSubtitleExportWindowBounds: CGRect?

// MARK: - Export Video Extension
extension ContentViewModel {
    var subtitleExportPresentationReferenceWidth: CGFloat? {
        guard let bounds = Self.subtitleExportActiveWindowBounds() else { return nil }
        let fallbackSize = CGSize(
            width: max(subtitleVideoExportLoadedVideoWidth ?? 0, 1),
            height: max(subtitleVideoExportLoadedVideoHeight ?? 0, 1)
        )
        let sourceSize = videoState.resolution.width > 0
                && videoState.resolution.height > 0
            ? videoState.resolution
            : fallbackSize
        return Self.subtitleExportPresentationReferenceWidth(
            sourceSize: sourceSize,
            canvasSettings: videoCanvasDisplaySettings,
            containerBounds: bounds
        )
    }

    /// Bounds of the foreground scene's key window: the fullscreen container
    /// whose aspect-fit video width is the authored 100% of every subtitle
    /// style. SUB018: shared with the caption-queue video output so a queue
    /// render and an editor export of the same project size glyphs identically.
    ///
    /// SUB018 follow-up: a queue run keeps rendering after the user leaves the
    /// app (Files, another app), when no scene is `foregroundActive` any more.
    /// Falling back to the canonical 3840 px reference there silently shrank
    /// every later glyph to ~1/2.8, so inactive/background scenes and the last
    /// bounds this process resolved are accepted before giving up.
    static func subtitleExportActiveWindowBounds() -> CGRect? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        func bounds(of scene: UIWindowScene) -> CGRect? {
            guard let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first else {
                return nil
            }
            return window.bounds
        }
        let resolved = subtitleExportWindowBounds(
            activeSceneBounds: scenes.first { $0.activationState == .foregroundActive }.flatMap(bounds),
            otherSceneBounds: scenes.filter { $0.activationState != .foregroundActive }.compactMap(bounds),
            lastKnown: lastKnownSubtitleExportWindowBounds
        )
        if let resolved { lastKnownSubtitleExportWindowBounds = resolved }
        return resolved
    }

    /// Pure resolution order for `subtitleExportActiveWindowBounds()`: the
    /// foreground-active scene, then any other connected scene with a window,
    /// then the last bounds this process resolved. Zero-sized candidates are
    /// skipped so a collapsing window never becomes the authored 100%.
    nonisolated static func subtitleExportWindowBounds(
        activeSceneBounds: CGRect?,
        otherSceneBounds: [CGRect],
        lastKnown: CGRect?
    ) -> CGRect? {
        func usable(_ rect: CGRect?) -> CGRect? {
            guard let rect, rect.width.isFinite, rect.height.isFinite,
                  rect.width > 0, rect.height > 0 else { return nil }
            return rect
        }
        if let active = usable(activeSceneBounds) { return active }
        if let other = otherSceneBounds.lazy.compactMap({ usable($0) }).first { return other }
        return usable(lastKnown)
    }

    /// Width of the canvas aspect-fitted into `containerBounds`; `nil` when it
    /// cannot be resolved so callers keep the canonical reference instead.
    nonisolated static func subtitleExportPresentationReferenceWidth(
        sourceSize: CGSize,
        canvasSettings: VideoCanvasDisplaySettings,
        containerBounds: CGRect
    ) -> CGFloat? {
        guard containerBounds.width > 0, containerBounds.height > 0 else { return nil }
        let videoRect = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: containerBounds,
            settings: canvasSettings
        )
        return videoRect.width.isFinite && videoRect.width > 0
            ? videoRect.width
            : nil
    }

    private static func jsonString(from timings: [String: Double]) -> String {
        let entries = timings.keys.sorted().compactMap { key -> String? in
            guard let value = timings[key] else { return nil }
            return "\(key)=\(String(format: "%.2f", value))"
        }
        return entries.joined(separator: ",")
    }

    /// Difference of final sample ends. This is timestamp evidence only;
    /// matching endpoints do not prove that picture and sound match.
    nonisolated static func avEndGapSeconds(
        videoEnd: Double?,
        audioEnd: Double?
    ) -> Double {
        guard let videoEnd, let audioEnd,
              videoEnd.isFinite, audioEnd.isFinite else {
            return -1
        }
        return audioEnd - videoEnd
    }

    /// Endpoint difference divided by duration, retained for log compatibility.
    /// This is not a measurement of progressive content drift.
    static func avDriftMillisecondsPerSecond(
        gapSeconds: Double,
        durationSeconds: Double
    ) -> Double {
        guard gapSeconds.isFinite, durationSeconds.isFinite, durationSeconds > 0 else {
            return -1
        }
        return (gapSeconds / durationSeconds) * 1000
    }

    /// Difference of Reader PTS spans. Content offsets require decoded comparison.
    private static func avSpanSeconds(
        videoFirst: Double?,
        videoLast: Double?,
        audioFirst: Double?,
        audioLast: Double?
    ) -> (video: Double, audio: Double, delta: Double) {
        guard let videoFirst, let videoLast, let audioFirst, let audioLast,
              videoFirst.isFinite, videoLast.isFinite,
              audioFirst.isFinite, audioLast.isFinite else {
            return (-1, -1, -1)
        }
        let videoSpan = videoLast - videoFirst
        let audioSpan = audioLast - audioFirst
        return (videoSpan, audioSpan, audioSpan - videoSpan)
    }

    /// First Reader timestamp difference; independent of decoded content alignment.
    nonisolated static func avStartOffsetSeconds(videoFirst: Double?, audioFirst: Double?) -> Double {
        guard let videoFirst, let audioFirst,
              videoFirst.isFinite, audioFirst.isFinite else { return -1 }
        return audioFirst - videoFirst
    }

    /// Effective track start difference after container edits. This does not
    /// decode AAC priming or measure alignment of picture and sound content.
    static func outputAudioStartOffsetSeconds(from url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.load(.tracks) else { return -1 }
        let video = tracks.first { $0.mediaType == .video }
        let audio = tracks.first { $0.mediaType == .audio }
        guard let video, let audio else { return -1 }
        guard let videoRange = try? await video.load(.timeRange),
              let audioRange = try? await audio.load(.timeRange) else {
            return -1
        }
        let videoStart = CMTimeGetSeconds(videoRange.start)
        let audioStart = CMTimeGetSeconds(audioRange.start)
        guard videoStart.isFinite, audioStart.isFinite else { return -1 }
        return audioStart - videoStart
    }

    /// Container timescale and median of the first decoded presentation intervals.
    /// A coarse timescale can alternate intervals; the short median is not proof
    /// of a speed change or a content-sync verdict. (-1,-1) means unavailable.
    static func outputVideoTimescaleAndInterval(from url: URL) async -> (Int, Double) {
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.load(.tracks),
              let video = tracks.first(where: { $0.mediaType == .video }) else {
            return (-1, -1)
        }
        let timescale = Int((try? await video.load(.naturalTimeScale)) ?? 0)
        // Sample the first frames' presentation times from the reader.
        var interval = -1.0
        if let reader = try? AVAssetReader(asset: asset) {
            let output = AVAssetReaderTrackOutput(track: video, outputSettings: nil)
            output.alwaysCopiesSampleData = false
            if reader.canAdd(output) {
                reader.add(output)
                reader.startReading()
                var pts: [Double] = []
                while pts.count < 12, let sample = output.copyNextSampleBuffer() {
                    let t = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
                    if t.isFinite { pts.append(t) }
                }
                reader.cancelReading()
                let deltas = zip(pts.dropFirst(), pts)
                    .map { ($0 - $1) * 1000 }
                    .filter { $0 > 0 }
                    .sorted()
                if !deltas.isEmpty { interval = deltas[deltas.count / 2] }
            }
        }
        return (timescale, interval)
    }

    private func hardwareEncoderDiagnosticsLogFields(
        _ diagnostics: HardwareVideoEncoderDiagnostics?
    ) -> [String: AutomationLogValue] {
        guard let diagnostics else {
            return ["hardware_diagnostics_available": .bool(false)]
        }
        let optionalStatus: (Int32?) -> AutomationLogValue = { value in
            .string(value.map { String(describing: $0) } ?? "nil")
        }
        let optionalFlag: (Bool?) -> AutomationLogValue = { value in
            .string(value.map { String(describing: $0) } ?? "nil")
        }
        return [
            "hardware_diagnostics_available": .bool(true),
            "hardware_encoder_codec": .string(diagnostics.codecFourCC),
            "hardware_encoder_width": .int(diagnostics.width),
            "hardware_encoder_height": .int(diagnostics.height),
            "hardware_encoder_fps": .double(diagnostics.frameRate),
            "hardware_encoder_session_create_status": optionalStatus(diagnostics.sessionCreateStatus),
            "hardware_encoder_supported_properties_status": optionalStatus(diagnostics.supportedPropertyQueryStatus),
            "hardware_encoder_preserve_alpha_supported": optionalFlag(diagnostics.preserveAlphaPropertySupported),
            "hardware_encoder_preserve_alpha_status": optionalStatus(diagnostics.preserveAlphaPropertyStatus),
            "hardware_encoder_alpha_mode_supported": optionalFlag(diagnostics.alphaModePropertySupported),
            "hardware_encoder_alpha_mode_status": optionalStatus(diagnostics.alphaModePropertyStatus),
            "hardware_encoder_prepare_status": optionalStatus(diagnostics.prepareStatus),
            "hardware_encoder_hardware_readback_status": optionalStatus(diagnostics.hardwareReadbackStatus),
            "hardware_encoder_using_hardware": optionalFlag(diagnostics.usingHardware),
            "hardware_encoder_id_readback_status": optionalStatus(diagnostics.encoderIDReadbackStatus),
            "hardware_encoder_id": .string(diagnostics.encoderID ?? "nil")
        ]
    }

    @discardableResult
    func beginSubtitleVideoExportSession() -> UUID {
        let sessionID = UUID()
        subtitleVideoExportSessionID = sessionID
        return sessionID
    }

    func ownsSubtitleVideoExportSession(_ sessionID: UUID) -> Bool {
        subtitleVideoExportSessionID == sessionID
    }

    func invalidateSubtitleVideoExportSession() {
        subtitleVideoExportSessionID = nil
    }

    func cancelActiveSubtitleVideoExport() {
        guard isSubtitleVideoExportInProgress else { return }
        // The Luma package build shares this progress surface but owns its own
        // preparation task, prepared files and cancelled message.
        if subtitleVideoExportOperation == .lumaProjectPackage {
            cancelActiveLumaProjectPackaging()
            return
        }
        invalidateSubtitleVideoExportSession()
        subtitleVideoExportTask?.cancel()
        subtitleVideoExportTask = nil
        isSubtitleVideoExportInProgress = false
        if subtitleVideoExportOperation == .fcpxmlIncludeVideo {
            subtitleVideoExportOperation = nil
            subtitleVideoExportProgress = 0
            clearPreparedFCPXMLExport(removeFile: true)
            statusMessage = AppUIStrings.fcpxmlExportCancelledMessage
            return
        }
        if let lease = videoExportContinuedAnalysisLease {
            ContinuedAnalysisTaskCoordinator.shared.finish(.videoExport, success: false, lease: lease)
            videoExportContinuedAnalysisLease = nil
        }
        pendingVideoExportResumeAction = nil
        clearPreparedSubtitleVideoExport(removeFile: true)
        statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
    }

    private func beginVideoExportContinuedTask() {
        if let lease = videoExportContinuedAnalysisLease {
            ContinuedAnalysisTaskCoordinator.shared.finish(.videoExport, success: false, lease: lease)
            videoExportContinuedAnalysisLease = nil
        }
        videoExportContinuedAnalysisLease = ContinuedAnalysisTaskCoordinator.shared.begin(
            components: [.videoExport],
            requiresGPU: false
        )
    }

    private func updateVideoExportContinuedTask(progress: Double) {
        guard let lease = videoExportContinuedAnalysisLease else { return }
        ContinuedAnalysisTaskCoordinator.shared.update(.videoExport, progress: progress, lease: lease)
    }

    private func finishVideoExportContinuedTask(success: Bool) {
        guard let lease = videoExportContinuedAnalysisLease else { return }
        ContinuedAnalysisTaskCoordinator.shared.finish(.videoExport, success: success, lease: lease)
        videoExportContinuedAnalysisLease = nil
    }

    func requestSubtitleVideoExport(
        styleSettings: SubtitleStyleSettings,
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?
    ) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        if isSubtitleVideoExportInProgress {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            logAutomation(
                "subtitle_video_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "reason": .string("already_running")
                ]
            )
            return
        }

        let exportSubtitles = subtitlesApplyingTypingEffectForExport(
            effectiveSubtitlePresentationSubtitles(for: correctedSubtitlesForCurrentFPS())
        )
        let exportEmphasis = subtitleEmphasisForExport(exportSubtitles)
        // DECVID1214: the transparent subtitle video draws the decoration too.
        let exportDecorData = decorExportData
        let normalizedSettings = styleSettings.normalized
        let normalizedFPS = FrameClockSync.normalizeFPS(videoState.totalFrames > 0 ? videoState.normalizedFPS : 30)
        let outputFormat = editorInterfaceSettings.videoExportFormat
        let plan: SubtitleVideoExportPlan
        do {
            plan = try SubtitleVideoExportRenderer.makePlan(
                subtitles: exportSubtitles,
                settings: normalizedSettings,
                outputFormat: outputFormat,
                widthMode: widthMode,
                customWidth: customWidth,
                loadedVideoWidth: subtitleVideoExportLoadedVideoWidth,
                loadedVideoHeight: subtitleVideoExportLoadedVideoHeight,
                loadedVideoDuration: videoState.duration > 0 ? videoState.duration : nil,
                canvasSettings: videoCanvasDisplaySettings,
                presentationReferenceWidth:
                    subtitleExportPresentationReferenceWidth,
                sourceDisplayName: subtitleVideoExportSourceDisplayName,
                fallbackBaseName: subtitleVideoExportBaseName,
                fps: normalizedFPS,
                hasDecor: exportDecorData != nil
            )
        } catch {
            statusMessage = error.localizedDescription.isEmpty
                ? AppUIStrings.subtitleVideoExportUnavailableMessage
                : error.localizedDescription
            logAutomation(
                "subtitle_video_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "output_format": .string(outputFormat.rawValue),
                    "width_mode": .string(widthMode.rawValue),
                    "custom_width": .int(customWidth ?? 0),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return
        }

        clearPreparedSubtitleVideoExport(removeFile: true)
        let sessionID = beginSubtitleVideoExportSession()
        isSubtitleVideoExportPickerPresented = false
        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .subtitleOnly
        subtitleVideoExportProgress = 0
        statusMessage = AppUIStrings.subtitleVideoExportPreparingMessage
        pendingVideoExportResumeAction = { [weak self] in
            self?.requestSubtitleVideoExport(
                styleSettings: normalizedSettings,
                widthMode: widthMode,
                customWidth: customWidth
            )
        }
        beginVideoExportContinuedTask()
        let executionPlan = BackgroundMediaExecutionPolicy.plan(
            for: .subtitleOnlyExport,
            budget: AdaptiveResourceGovernor.shared.currentBudget
        )
        logAutomation(
            "subtitle_video_export_requested",
            fields: [
                "status": .string("started"),
                "output_format": .string(plan.outputFormat.rawValue),
                "width_mode": .string(widthMode.rawValue),
                "custom_width": .int(customWidth ?? 0),
                "render_width": .int(plan.renderWidth),
                "render_height": .int(plan.renderHeight),
                "total_frames": .int(plan.totalFrames),
                "output_filename": .string(plan.outputFilename),
                "task_priority": .string(executionPlan.priorityLabel)
            ]
        )
        logAutomation(
            MemorySnapshot.eventName,
            fields: MemorySnapshot.capture(reason: "subtitle_video_export_start")
        )

        subtitleVideoExportTask = Task(priority: executionPlan.priority) { [weak self] in
            do {
                let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                    guard let self, self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    self.subtitleVideoExportProgress = progress
                    self.updateVideoExportContinuedTask(progress: progress)
                    // The 0…1 tick reached the bar but never the status log,
                    // so a multi-minute burn-in read as "preparing" and then
                    // nothing. Bucketed + coalesced onto one row.
                    self.reportBurnedVideoExportProgress(progress)
                }
                let renderStartedUptime = ProcessInfo.processInfo.systemUptime
                let renderResult = try await SubtitleVideoExportRenderer.renderWithDiagnostics(
                    plan: plan,
                    subtitles: exportSubtitles,
                    settings: normalizedSettings,
                    reportProgress: { progress in
                        await progressRelay.report(progress)
                    },
                    emphasis: exportEmphasis,
                    decorData: exportDecorData
                )
                let outputURL = renderResult.0

                await MainActor.run {
                    guard let self,
                          self.ownsSubtitleVideoExportSession(sessionID) else {
                        try? FileManager.default.removeItem(at: outputURL)
                        return
                    }
                    self.subtitleVideoExportTask = nil
                    self.subtitleVideoExportProgress = 1
                    self.copyForcedPreparedExportIfNeeded(sourceURL: outputURL, operation: .subtitleOnly)
                    let renderElapsedSeconds = max(0, ProcessInfo.processInfo.systemUptime - renderStartedUptime)
                    let renderedBytes = ((try? FileManager.default.attributesOfItem(atPath: outputURL.path))?[.size] as? NSNumber)?.int64Value ?? 0
                    let renderFramesPerSecond = renderElapsedSeconds > 0
                        ? Double(plan.totalFrames) / renderElapsedSeconds
                        : 0
                    var renderedFields: [String: AutomationLogValue] = [
                        "status": .string("ok"),
                        "output_format": .string(plan.outputFormat.rawValue),
                        "output_filename": .string(plan.outputFilename),
                        "render_width": .int(plan.renderWidth),
                        "render_height": .int(plan.renderHeight),
                        "total_frames": .int(plan.totalFrames),
                        "elapsed_ms": .double(renderElapsedSeconds * 1000),
                        "frames_per_second": .double(renderFramesPerSecond),
                        "output_bytes": .int(Int(renderedBytes)),
                        "encoding_backend": .string(renderResult.1.encodingBackend),
                        "hardware_encoder_used": .bool(renderResult.1.hardwareEncoderUsed),
                        "effective_encoder_id": .string(renderResult.1.effectiveEncoderID ?? "unknown"),
                        "codec": .string(renderResult.1.codec)
                    ]
                    renderedFields.merge(
                        self.hardwareEncoderDiagnosticsLogFields(
                            renderResult.1.hardwareEncoderDiagnostics
                        ),
                        uniquingKeysWith: { _, newValue in newValue }
                    )
                    self.logAutomation("subtitle_video_export_rendered", fields: renderedFields)
                    FinalierAnalytics.exportFinished(
                        elapsedMilliseconds: Int(renderElapsedSeconds * 1000),
                        outputBytes: renderedBytes,
                        format: plan.outputFormat.rawValue
                    )
                    self.logAutomation(
                        MemorySnapshot.eventName,
                        fields: MemorySnapshot.capture(reason: "subtitle_video_export_end")
                    )
                    self.finalizeRenderedVideoExport(
                        outputURL: outputURL,
                        operation: .subtitleOnly,
                        completedFilename: plan.outputFilename,
                        sessionID: sessionID
                    )
                }
            } catch let error as SubtitleVideoExportRenderError {
                await MainActor.run {
                    guard let self,
                          self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    if case .cancelled = error {
                        FinalierAnalytics.feature("export", "cancel", result: .cancel)
                    } else {
                        FinalierAnalytics.feature("export", "finish", result: .fail)
                        FinalierAnalytics.error(error, feature: "export")
                    }
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.pendingVideoExportResumeAction = nil
                    self.finishVideoExportContinuedTask(success: false)
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    switch error {
                    case .cancelled:
                        self.statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
                    case .hardwareEncoderUnavailable:
                        self.statusMessage = AppUIStrings.videoHardwareEncoderUnavailableMessage
                    default:
                        self.statusMessage = AppUIStrings.subtitleVideoExportFailed(
                            error.localizedDescription
                        )
                        self.isSubtitleVideoExportPickerPresented = true
                    }
                    let failureReason: String
                    let hardwareDiagnostics = error.hardwareEncoderDiagnostics
                    if case .hardwareEncoderUnavailable(
                        let technicalReason,
                        _
                    ) = error {
                        failureReason = technicalReason
                    } else {
                        failureReason = error.localizedDescription
                    }
                    var failureFields: [String: AutomationLogValue] = [
                        "status": .string(error == .cancelled ? "cancelled" : "error"),
                        "output_format": .string(plan.outputFormat.rawValue),
                        "output_filename": .string(plan.outputFilename),
                        "reason": .string(failureReason)
                    ]
                    failureFields.merge(
                        self.hardwareEncoderDiagnosticsLogFields(hardwareDiagnostics),
                        uniquingKeysWith: { _, newValue in newValue }
                    )
                    self.logAutomation(
                        "subtitle_video_export_failed",
                        fields: failureFields
                    )
                }
            } catch {
                await MainActor.run {
                    guard let self,
                          self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.pendingVideoExportResumeAction = nil
                    self.finishVideoExportContinuedTask(success: false)
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    self.isSubtitleVideoExportPickerPresented = true
                    self.statusMessage = AppUIStrings.subtitleVideoExportFailed(error.localizedDescription)
                    self.logAutomation(
                        "subtitle_video_export_failed",
                        fields: [
                            "status": .string("error"),
                            "output_format": .string(plan.outputFormat.rawValue),
                            "output_filename": .string(plan.outputFilename),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        }
    }

    func requestSubtitleStyleFooterExport(
        destination: SubtitleStyleFooterExportDestination,
        styleSettings: SubtitleStyleSettings
    ) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        let normalizedSettings = styleSettings.normalized
        if destination.isDirectSubtitleFileExport {
            if destination == .srt {
                applySubtitleStyleSettings(normalizedSettings)
            }
            logAutomation(
                "subtitle_style_footer_export_requested",
                fields: [
                    "destination": .string(destination.rawValue),
                    "status": .string("direct_subtitle_export")
                ]
            )
            switch destination {
            case .srt:
                requestSubtitleSRTExport(requestSource: "main_footer_export_menu")
            case .translatedSRT:
                break
            case .webVTT:
                requestWebVTTExport()
            case .transcriptText:
                requestTranscriptExport(style: .plainText)
            case .transcriptMarkdown:
                requestTranscriptExport(style: .markdown)
            case .qcReportCSV:
                requestQCReportExport(format: .csv)
            case .qcReportText:
                requestQCReportExport(format: .plainText)
            case .transparentMOV, .videoWithSubtitles, .smartCutVideo:
                break
            }
            return
        }
        guard isVideoLoaded else {
            switch destination {
            case .videoWithSubtitles:
                statusMessage = AppUIStrings.videoWithSubtitlesExportNoVideoMessage
            case .smartCutVideo:
                statusMessage = AppUIStrings.smartCutExportNoVideoMessage
            default:
                statusMessage = AppUIStrings.transparentSubtitleExportNoVideoMessage
            }
            return
        }
        applySubtitleStyleSettings(normalizedSettings)
        if let activeSaveTask = explicitProjectSaveTask {
            subtitleStyleFooterExportWaitTask?.cancel()
            logAutomation(
                "subtitle_style_footer_export_requested",
                fields: [
                    "destination": .string(destination.rawValue),
                    "reason": .string("project_save_already_in_progress"),
                    "status": .string("queued")
                ]
            )
            subtitleStyleFooterExportWaitTask = Task { @MainActor [weak self] in
                await activeSaveTask.value
                guard let self, !Task.isCancelled else { return }
                self.subtitleStyleFooterExportWaitTask = nil
                self.requestSubtitleStyleFooterExport(
                    destination: destination,
                    styleSettings: normalizedSettings
                )
            }
            return
        }

        statusMessage = AppUIStrings.localProjectSavingMessage
        refreshSubtitleLintForCurrentDocument(includeSemanticReview: true)
        logAutomation(
            "subtitle_style_footer_export_requested",
            fields: [
                "destination": .string(destination.rawValue),
                "status": .string("waiting_for_project_save")
            ]
        )
        explicitProjectSaveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let saved = await self.saveCurrentProjectAsFCPXMLForSaveAction(
                reason: "subtitle_style_footer_export"
            )
            self.explicitProjectSaveTask = nil
            guard !Task.isCancelled, saved else {
                self.logAutomation(
                    "subtitle_style_footer_export_save_completed",
                    fields: [
                        "destination": .string(destination.rawValue),
                        "status": .string(Task.isCancelled ? "cancelled" : "failed")
                    ]
                )
                return
            }
            self.logAutomation(
                "subtitle_style_footer_export_save_completed",
                fields: [
                    "destination": .string(destination.rawValue),
                    "status": .string("ok")
                ]
            )
            switch destination {
            case .transparentMOV:
                self.requestSubtitleVideoExport(
                    styleSettings: normalizedSettings,
                    widthMode: .matchLoadedVideo,
                    customWidth: nil
                )
            case .videoWithSubtitles:
                self.requestVideoWithSubtitlesExport(styleSettings: normalizedSettings)
            case .smartCutVideo:
                self.requestSmartCutVideoExport()
            case .srt, .translatedSRT, .webVTT, .transcriptText, .transcriptMarkdown, .qcReportCSV, .qcReportText:
                return
            }
        }
    }

    /// REV389: a burned export needs something to draw: a caption with text,
    /// or visible decoration (the renderer accepts decoration alone).
    static func videoWithSubtitlesExportHasContent(subtitles: [SubtitleSegment], hasDecor: Bool) -> Bool {
        hasDecor || subtitles.contains {
            !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    func requestVideoWithSubtitlesExport(styleSettings: SubtitleStyleSettings) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        guard featureAccessSnapshot.videoWithSubtitlesExport.isVisible else {
            statusMessage = AppUIStrings.videoWithSubtitlesExportUnavailableMessage
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("blocked"),
                    "reason": .string("hidden_in_current_surface")
                ]
            )
            return
        }
        guard !isSubtitleVideoExportInProgress else {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            return
        }

        let exportSource = burnedSubtitleVideoExportSource
        guard exportSource != nil || !nleTimelineClips.isEmpty else {
            statusMessage = AppUIStrings.videoWithSubtitlesExportNoVideoMessage
            return
        }
        let exportSubtitles = subtitlesApplyingTypingEffectForExport(
            effectiveSubtitlePresentationSubtitles(for: correctedSubtitlesForCurrentFPS())
        )
        guard Self.videoWithSubtitlesExportHasContent(
            subtitles: exportSubtitles,
            hasDecor: decorExportData != nil
        ) else {
            statusMessage = AppUIStrings.subtitleVideoExportNoSubtitleMessage
            return
        }

        let normalizedSettings = styleSettings.normalized
        let fps = FrameClockSync.normalizeFPS(
            videoState.totalFrames > 0 ? videoState.normalizedFPS : nleTimelinePrimaryFPS
        )
        let outputFormat = editorInterfaceSettings.videoExportFormat
        let sourceName = subtitleVideoExportSourceDisplayName
            ?? loadedAISSProjectURL?.deletingPathExtension().lastPathComponent
            ?? nleTimelineClips.first?.displayName
            ?? "FINALiER"
        logAutomation(
            "video_with_subtitles_export_requested",
            fields: [
                "status": .string("started"),
                "output_format": .string(outputFormat.rawValue),
                "source_name": .string(sourceName),
                "task_priority": .string("user_initiated_background_job")
            ]
        )
        startBackgroundBurnedSubtitleVideoExport(
            source: exportSource,
            subtitles: exportSubtitles,
            styleSettings: normalizedSettings,
            outputFormat: outputFormat,
            sourceDisplayName: sourceName,
            fps: fps,
            canvasSettings: videoCanvasDisplaySettings,
            presentationReferenceWidth: subtitleExportPresentationReferenceWidth
        )
    }

    /// LLC929F253 smart-cut export: the hard-cut timeline without burned
    /// subtitles. Source samples are copied between keyframes, only the GOPs
    /// at each cut are re-encoded, and subtitles ride as a soft `tx3g` track.
    /// Reuses the shared export session/progress/Photos-save state.
    func requestSmartCutVideoExport() {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        guard !isSubtitleVideoExportInProgress else {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            return
        }
        guard nleClipTransitions.isEmpty, timelineFillerState.isEmpty else {
            statusMessage = AppUIStrings.smartCutExportUnsupportedTimelineMessage
            logAutomation(
                "smart_cut_export_requested",
                fields: [
                    "status": .string("blocked"),
                    "reason": .string("transitions_or_filler")
                ]
            )
            return
        }
        let clips = nleTimelineClips
        let collectionProjectURL = loadedAISSProjectURL
        let timelineFPS = nleTimelinePrimaryFPS
        let loadedSource = clips.isEmpty ? burnedSubtitleVideoExportSource : nil
        let ranges: [SmartCutTimelineRequestBuilder.ClipRange]
        if clips.isEmpty {
            guard loadedSource != nil else {
                statusMessage = AppUIStrings.videoWithSubtitlesExportNoVideoMessage
                return
            }
            ranges = []
        } else {
            do {
                ranges = try SmartCutTimelineRequestBuilder.clipRanges(
                    clips: clips,
                    timelineFPS: timelineFPS
                )
            } catch {
                statusMessage = AppUIStrings.smartCutExportUnsupportedTimelineMessage
                logAutomation(
                    "smart_cut_export_requested",
                    fields: [
                        "status": .string("blocked"),
                        "reason": .string(String(describing: error))
                    ]
                )
                return
            }
        }
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        let cues = SmartCutTimelineRequestBuilder.cues(
            subtitles: subtitlesApplyingTypingEffectForExport(
                effectiveSubtitlePresentationSubtitles(for: correctedSubtitlesForCurrentFPS()),
                fps: fps
            ),
            fps: fps
        )
        let baseName = subtitleVideoExportSourceDisplayName
            ?? loadedAISSProjectURL?.deletingPathExtension().lastPathComponent
            ?? clips.first?.displayName
            ?? "FINALiER"
        // The export-name owner reserves the ordinal before writing, including
        // across app restarts. Delivery retains the user-facing filename.
        let outputDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SmartCutExport", isDirectory: true)

        // Assets resolve on the main actor from the NLE runtime registry; one
        // AVAsset per source so the exporter reads each file once.
        var assetBySourceKey: [String: AVAsset] = [:]
        var pendingPhotoClips: [(index: Int, clip: AISSProjectMappedClip)] = []
        var segmentAssets: [AVAsset?] = []
        for (index, clip) in clips.sorted(by: {
            ($0.timelineStartFrame, $0.order) < ($1.timelineStartFrame, $1.order)
        }).enumerated() {
            let key = clip.sourceURL?.absoluteString ?? "instance:\(clip.sourceInstanceID)"
            if let asset = assetBySourceKey[key] {
                segmentAssets.append(asset)
            } else if let asset = nleRuntimeAssetByClipID[clip.id] ?? fileBackedRuntimeAsset(for: clip) {
                assetBySourceKey[key] = asset
                segmentAssets.append(asset)
            } else {
                segmentAssets.append(nil)
                pendingPhotoClips.append((index, clip))
            }
        }

        clearPreparedSubtitleVideoExport(removeFile: true)
        let sessionID = beginSubtitleVideoExportSession()
        isSubtitleVideoExportPickerPresented = false
        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .smartCutVideo
        subtitleVideoExportProgress = 0
        // CANVENC1201: Speed Cut copies source samples, so a canvas change
        // cannot reach its output. Say so, then export (owner decision).
        let canvasNotApplied = !videoCanvasDisplaySettings.isSourcePresentation
        statusMessage = canvasNotApplied
            ? AppUIStrings.smartCutExportCanvasNotAppliedMessage
            : AppUIStrings.smartCutExportPreparingMessage
        pendingVideoExportResumeAction = { [weak self] in
            self?.requestSmartCutVideoExport()
        }
        beginVideoExportContinuedTask()
        logAutomation(
            "smart_cut_export_requested",
            fields: [
                "status": .string("started"),
                "clip_count": .int(clips.count),
                "cue_count": .int(cues.count),
                "canvas_not_applied": .bool(canvasNotApplied)
            ]
        )

        subtitleVideoExportTask = Task(priority: .userInitiated) { [weak self] in
            do {
                let outputURL = try await SmartCutExportNameStore.shared.reserveOutputURL(
                    baseName: baseName, directory: outputDirectory
                )
                let outputFilename = outputURL.lastPathComponent
                self?.logAutomation("smart_cut_export_name_reserved", fields: [
                    "status": .string("ok"), "output_filename": .string(outputFilename)
                ])
                var resolvedAssets = segmentAssets
                var photoAssetByKey: [String: AVAsset] = [:]
                for pending in pendingPhotoClips {
                    let key = pending.clip.sourceURL?.absoluteString
                        ?? "instance:\(pending.clip.sourceInstanceID)"
                    if let asset = photoAssetByKey[key] {
                        resolvedAssets[pending.index] = asset
                        continue
                    }
                    guard let sourceURL = pending.clip.sourceURL,
                          let identifier = PhotoLibraryVideoPlaybackPipeline
                            .candidateLocalIdentifiers(from: sourceURL.absoluteString).first else {
                        throw SmartCutVideoExportError.missingVideoTrack
                    }
                    let asset = try await PhotoLibraryVideoPlaybackPipeline
                        .load(localIdentifier: identifier).asset
                    photoAssetByKey[key] = asset
                    resolvedAssets[pending.index] = asset
                }
                let originalBinding = try await Task.detached(priority: .utility) {
                    try collectionProjectURL.flatMap { try BatchCaptionCollectionStore.originalBinding(for: $0) }
                }.value
                let originalAccessURL = try originalBinding?.original.resolve()
                let originalAccess = originalAccessURL?.startAccessingSecurityScopedResource() ?? false
                defer { if originalAccess { originalAccessURL?.stopAccessingSecurityScopedResource() } }
                if let originalBinding {
                    resolvedAssets = try await SmartCutOriginalSourceAdapter.replacingProxyAssets(
                        clips: clips.sorted { ($0.timelineStartFrame, $0.order) < ($1.timelineStartFrame, $1.order) },
                        assets: resolvedAssets, binding: originalBinding)
                }
                var segments: [SmartCutVideoSegment] = []
                if let loadedSource {
                    let asset = try await loadedSource.loadAsset()
                    let duration = try await asset.load(.duration)
                    segments = [SmartCutVideoSegment(
                        asset: asset,
                        sourceStart: .zero,
                        sourceEnd: duration,
                        outputStart: .zero,
                        outputEnd: duration
                    )]
                } else {
                    for (range, asset) in zip(ranges, resolvedAssets) {
                        guard let asset else { throw SmartCutVideoExportError.missingVideoTrack }
                        segments.append(SmartCutVideoSegment(
                            asset: asset,
                            sourceStart: range.sourceStart,
                            sourceEnd: range.sourceEnd,
                            outputStart: range.outputStart,
                            outputEnd: range.outputEnd
                        ))
                    }
                }
                let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                    guard let self, self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    self.subtitleVideoExportProgress = progress
                    self.updateVideoExportContinuedTask(progress: progress)
                }
                let startedUptime = ProcessInfo.processInfo.systemUptime
                let diagnostics = try await SmartCutVideoExporter.export(
                    request: SmartCutVideoExportRequest(
                        segments: segments,
                        cues: cues,
                        // The spoken language is not tracked per project.
                        subtitleLanguageCode: "und",
                        outputURL: outputURL
                    ),
                    reportProgress: { progress in
                        await progressRelay.report(progress)
                    }
                )
                await MainActor.run {
                    guard let self, self.ownsSubtitleVideoExportSession(sessionID) else {
                        try? FileManager.default.removeItem(at: outputURL)
                        return
                    }
                    self.subtitleVideoExportProgress = 1
                    self.logAutomation(
                        "smart_cut_export_rendered",
                        fields: [
                            "status": .string("ok"),
                            "codec": .string(diagnostics.codec),
                            "segment_count": .int(diagnostics.segmentCount),
                            "copied_frames": .int(diagnostics.copiedFrameCount),
                            "reencoded_frames": .int(diagnostics.reencodedFrameCount),
                            "fully_reencoded_segments": .int(diagnostics.fullyReencodedSegmentCount),
                            "fallback_reasons": .string(diagnostics.fallbackReasons.joined(separator: ",")),
                            "subtitle_samples": .int(diagnostics.subtitleSampleCount),
                            "has_audio": .bool(diagnostics.hasAudio),
                            "elapsed_ms": .double(
                                (ProcessInfo.processInfo.systemUptime - startedUptime) * 1000
                            )
                        ]
                    )
                    self.finalizeRenderedVideoExport(
                        outputURL: outputURL,
                        operation: .smartCutVideo,
                        completedFilename: outputFilename,
                        sessionID: sessionID
                    )
                }
            } catch {
                await MainActor.run {
                    guard let self, self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.pendingVideoExportResumeAction = nil
                    self.finishVideoExportContinuedTask(success: false)
                    self.clearPreparedSubtitleVideoExport(removeFile: false)
                    let reason = (error as? SmartCutVideoExportError)?.diagnosticReason
                        ?? error.localizedDescription
                    switch error as? SmartCutVideoExportError {
                    case .cancelled?:
                        self.statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
                    case .unsupportedCodec?, .incompatibleSources?:
                        self.statusMessage = AppUIStrings.smartCutExportUnsupportedSourceMessage
                    default:
                        self.statusMessage = AppUIStrings.smartCutExportFailed(reason)
                    }
                    self.logAutomation(
                        "smart_cut_export_failed",
                        fields: [
                            "status": .string("error"),
                            "reason": .string(reason)
                        ]
                    )
                }
            }
        }
    }

    func handleSubtitleVideoExportPickerCompletion(
        _ result: Result<URL, Error>,
        preparedURL expectedPreparedURL: URL? = nil
    ) {
        if let expectedPreparedURL,
           expectedPreparedURL != subtitleVideoExportPreparedURL {
            try? FileManager.default.removeItem(at: expectedPreparedURL)
            return
        }
        EditorExportReceipt.resolve(self, "video", result)
        let tempURL = expectedPreparedURL ?? subtitleVideoExportPreparedURL
        let operation = subtitleVideoExportOperation
        subtitleVideoExportTask = nil
        invalidateSubtitleVideoExportSession()
        isSubtitleVideoExportInProgress = false
        isSubtitleVideoExportPickerPresented = false
        subtitleVideoExportProgress = 0

        switch result {
        case .success(let url):
            switch operation {
            case .videoWithSubtitles:
                statusMessage = AppUIStrings.videoWithSubtitlesExportCompletedMessage(url.lastPathComponent)
            case .smartCutVideo:
                statusMessage = AppUIStrings.smartCutExportCompletedMessage(url.lastPathComponent)
            default:
                statusMessage = AppUIStrings.subtitleVideoExportCompletedMessage(url.lastPathComponent)
            }
            logAutomation(
                operation == .videoWithSubtitles
                    ? "video_with_subtitles_export_completed"
                    : "subtitle_video_export_completed",
                fields: [
                    "status": .string("ok"),
                    "output_filename": .string(AutomationLogger.pathTail(url))
                ]
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
                logAutomation(
                    operation == .videoWithSubtitles
                        ? "video_with_subtitles_export_completed"
                        : "subtitle_video_export_completed",
                    fields: [
                        "status": .string("cancelled")
                    ]
                )
            } else {
                switch operation {
                case .videoWithSubtitles:
                    statusMessage = AppUIStrings.videoWithSubtitlesExportFailed(error.localizedDescription)
                case .smartCutVideo:
                    statusMessage = AppUIStrings.smartCutExportFailed(error.localizedDescription)
                default:
                    statusMessage = AppUIStrings.subtitleVideoExportFailed(error.localizedDescription)
                }
                logAutomation(
                    operation == .videoWithSubtitles
                        ? "video_with_subtitles_export_completed"
                        : "subtitle_video_export_completed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }

        subtitleVideoExportPreparedURL = nil
        subtitleVideoExportOperation = nil
        if let tempURL {
            try? FileManager.default.removeItem(at: tempURL)
        }
    }

    func clearPreparedSubtitleVideoExport(removeFile: Bool) {
        if removeFile, let subtitleVideoExportPreparedURL {
            try? FileManager.default.removeItem(at: subtitleVideoExportPreparedURL)
        }
        subtitleVideoExportPreparedURL = nil
        subtitleVideoExportOperation = nil
        subtitleVideoExportProgress = 0
    }

    func inProgressStatusMessage(for operation: SubtitleVideoExportProgressOperation?) -> String {
        switch operation {
        case .videoWithSubtitles:
            return AppUIStrings.videoWithSubtitlesExportInProgressMessage
        case .smartCutVideo:
            return AppUIStrings.smartCutExportInProgressMessage
        case .fcpxmlIncludeVideo:
            return AppUIStrings.fcpxmlExportInProgressMessage
        case .lumaProjectPackage:
            return AppUIStrings.lumaProjectPackagingInProgressMessage
        case .subtitleOnly, .none:
            return AppUIStrings.subtitleVideoExportInProgressMessage
        }
    }

    /// Removes a finished export file and, when the renderer wrote it into its
    /// own `<prefix>-<UUID>` folder under the temporary export directory, that
    /// folder too. A shared directory is never removed.
    nonisolated static func removeExportOutputAndScopedDirectory(at outputURL: URL) {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: outputURL)
        let directory = outputURL.deletingLastPathComponent().standardizedFileURL
        let exportDirectory = TaptionTemporaryWorkspace.exportDirectory().standardizedFileURL
        guard directory.deletingLastPathComponent().standardizedFileURL.path == exportDirectory.path,
              UUID(uuidString: String(directory.lastPathComponent.suffix(36))) != nil else {
            return
        }
        try? fileManager.removeItem(at: directory)
    }

    private func finalizeRenderedVideoExport(
        outputURL: URL,
        operation: SubtitleVideoExportProgressOperation,
        completedFilename: String,
        sessionID: UUID
    ) {
        pendingVideoExportResumeAction = nil
        subtitleVideoExportTask = Task { [weak self] in
            guard let self,
                  self.ownsSubtitleVideoExportSession(sessionID) else {
                ContentViewModel.removeExportOutputAndScopedDirectory(at: outputURL)
                return
            }
            do {
                _ = try await PhotoLibraryVideoSavePipeline.saveVideo(at: outputURL)
                EditorExportReceipt.current?.finish(true)
                await MainActor.run {
                    guard self.ownsSubtitleVideoExportSession(sessionID) else {
                        ContentViewModel.removeExportOutputAndScopedDirectory(at: outputURL)
                        return
                    }
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.isSubtitleVideoExportPickerPresented = false
                    self.subtitleVideoExportPreparedURL = nil
                    self.subtitleVideoExportOperation = nil
                    self.subtitleVideoExportProgress = 0
                    self.finishVideoExportContinuedTask(success: true)
                    let savedMessage: String
                    switch operation {
                    case .videoWithSubtitles:
                        savedMessage = AppUIStrings.videoWithSubtitlesExportSavedToPhotosMessage(completedFilename)
                    case .smartCutVideo:
                        savedMessage = AppUIStrings.smartCutExportSavedToPhotosMessage(completedFilename)
                    default:
                        savedMessage = AppUIStrings.subtitleVideoExportSavedToPhotosMessage(completedFilename)
                    }
                    self.statusMessage = savedMessage
                    self.logAutomation(
                        operation == .videoWithSubtitles
                            ? "video_with_subtitles_export_saved_to_photos"
                            : "subtitle_video_export_saved_to_photos",
                        fields: [
                            "status": .string("ok"),
                            "output_filename": .string(completedFilename)
                        ]
                    )
                    ContentViewModel.removeExportOutputAndScopedDirectory(at: outputURL)
                }
            } catch {
                await MainActor.run {
                    guard self.ownsSubtitleVideoExportSession(sessionID) else {
                        ContentViewModel.removeExportOutputAndScopedDirectory(at: outputURL)
                        return
                    }
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.finishVideoExportContinuedTask(success: false)
                    EditorExportReceipt.bind(self, "video")
                    self.subtitleVideoExportPreparedURL = outputURL
                    self.subtitleVideoExportOperation = operation
                    self.isSubtitleVideoExportPickerPresented = true
                    // L-5: this is the CATCH path — saving to Photos failed and
                    // we fall back to the file picker. Reporting "ready" here
                    // hid a real failure; say what failed and why, then that
                    // the file can still be saved manually.
                    self.statusMessage = AppUIStrings.subtitleVideoExportPhotosFallback(
                        reason: error.localizedDescription,
                        filename: completedFilename
                    )
                    self.logAutomation(
                        operation == .videoWithSubtitles
                            ? "video_with_subtitles_export_saved_to_photos"
                            : "subtitle_video_export_saved_to_photos",
                        fields: [
                            "status": .string("fallback_to_files"),
                            "output_filename": .string(completedFilename),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        }
    }
}
