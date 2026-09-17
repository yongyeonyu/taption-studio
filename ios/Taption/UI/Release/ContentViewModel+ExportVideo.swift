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

// MARK: - Export Video Extension
extension ContentViewModel {
    private var subtitleExportPresentationReferenceWidth: CGFloat? {
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard let window = activeScene?.windows.first(where: \.isKeyWindow)
                ?? activeScene?.windows.first,
              window.bounds.width > 0,
              window.bounds.height > 0 else {
            return nil
        }
        let fallbackSize = CGSize(
            width: max(subtitleVideoExportLoadedVideoWidth ?? 0, 1),
            height: max(subtitleVideoExportLoadedVideoHeight ?? 0, 1)
        )
        let sourceSize = videoState.resolution.width > 0
                && videoState.resolution.height > 0
            ? videoState.resolution
            : fallbackSize
        let videoRect = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: window.bounds,
            settings: videoCanvasDisplaySettings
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

    /// Encoded A/V alignment: how far the audio content stops from where the
    /// video content stops, on the shared composition timeline. A non-zero
    /// value that grows with timeline length is the drift signal the preview
    /// (AVPlayer) cannot show.
    ///
    /// Both arguments must be **content ends** (last presentation timestamp +
    /// that sample's duration), never bare last PTS. The last audio buffer can
    /// be an order of magnitude longer than a video frame — 160 ms was measured
    /// on a 48 kHz AAC re-encode, against a 16.68 ms frame at 60000/1001 — so
    /// `audioLastPTS - videoLastPTS` reports a large negative gap even when the
    /// two streams are identical in content. Build 218's device log shows
    /// exactly that artifact: `-113.7 ms` at a drift the controlled experiment
    /// puts under a millisecond.
    static func avEndGapSeconds(
        videoEnd: Double?,
        audioEnd: Double?
    ) -> Double {
        guard let videoEnd, let audioEnd,
              videoEnd.isFinite, audioEnd.isFinite else {
            return -1
        }
        return audioEnd - videoEnd
    }

    /// The same gap expressed as a rate, so a device log can be read without
    /// knowing the export length. Positive means audio behind.
    static func avDriftMillisecondsPerSecond(
        gapSeconds: Double,
        durationSeconds: Double
    ) -> Double {
        guard gapSeconds.isFinite, durationSeconds.isFinite, durationSeconds > 0 else {
            return -1
        }
        return (gapSeconds / durationSeconds) * 1000
    }

    /// Wall-clock span each stream actually covered, and how far they disagree.
    ///
    /// `av_end_gap_seconds` alone cannot see a progressive drift: the
    /// composition pads every audio run back to its requested timeline end
    /// (`NLEMultisourceCompositionBuilder` -> `insertGapIfNeeded`), so a
    /// stretched audio stream still *finishes* on time and the end gap reads
    /// ~0 while the middle is seconds out. Comparing the two spans exposes
    /// exactly that: a linear stretch of `r` shows up as
    /// `av_span_delta_seconds ≈ videoSpan * r` — e.g. the 0.2% audio
    /// clock-skew correction in `audioTimelineMapping` would read ~2.5 s over
    /// the 1250 s owner export, which is the reported "drift grows toward the
    /// end" symptom.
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
        clearPreparedSubtitleVideoExport(removeFile: true)
        statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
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

        let exportSubtitles = effectiveSubtitlePresentationSubtitles(
            for: correctedSubtitlesForCurrentFPS()
        )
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
                fps: normalizedFPS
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
                    }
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
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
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
        if destination == .srt {
            applySubtitleStyleSettings(normalizedSettings)
            logAutomation(
                "subtitle_style_footer_export_requested",
                fields: [
                    "destination": .string(destination.rawValue),
                    "status": .string("direct_subtitle_export")
                ]
            )
            requestSubtitleSRTExport(requestSource: "main_footer_export_menu")
            return
        }
        guard isVideoLoaded else {
            statusMessage = destination == .videoWithSubtitles
                ? AppUIStrings.videoWithSubtitlesExportNoVideoMessage
                : AppUIStrings.subtitleVideoExportUnavailableMessage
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
            case .srt:
                return
            }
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

        if isSubtitleVideoExportInProgress {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "reason": .string("already_running")
                ]
            )
            return
        }

        guard let exportSource = burnedSubtitleVideoExportSource else {
            statusMessage = AppUIStrings.videoWithSubtitlesExportNoVideoMessage
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "reason": .string("missing_video_source")
                ]
            )
            return
        }

        let exportSubtitles = effectiveSubtitlePresentationSubtitles(
            for: correctedSubtitlesForCurrentFPS()
        )
        guard exportSubtitles.contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            statusMessage = AppUIStrings.subtitleVideoExportNoSubtitleMessage
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "reason": .string("no_subtitles")
                ]
            )
            return
        }

        let normalizedSettings = styleSettings.normalized
        let normalizedFPS = FrameClockSync.normalizeFPS(videoState.totalFrames > 0 ? videoState.normalizedFPS : 30)
        let outputFormat = editorInterfaceSettings.videoExportFormat
        let fallbackBaseName = subtitleVideoExportBaseName
        let canvasSettings = videoCanvasDisplaySettings
        let presentationReferenceWidth =
            subtitleExportPresentationReferenceWidth
        #if DEBUG
        let runtimeOptions = betaDeviceTestBurnedExportRuntimeOptions ?? .standard
        #else
        let runtimeOptions = BurnedSubtitleVideoExportRuntimeOptions.standard
        #endif

        clearPreparedSubtitleVideoExport(removeFile: true)
        let sessionID = beginSubtitleVideoExportSession()
        isSubtitleVideoExportPickerPresented = false
        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .videoWithSubtitles
        subtitleVideoExportProgress = 0
        statusMessage = AppUIStrings.videoWithSubtitlesExportPreparingMessage
        let executionPlan = BackgroundMediaExecutionPolicy.plan(
            for: .burnedSubtitleExport,
            budget: AdaptiveResourceGovernor.shared.currentBudget
        )
        logAutomation(
            "video_with_subtitles_export_requested",
            fields: [
                "status": .string("started"),
                "output_format": .string(outputFormat.rawValue),
                "source_name": .string(exportSource.displayName),
                "task_priority": .string(executionPlan.priorityLabel)
            ]
        )
        logAutomation(
            MemorySnapshot.eventName,
            fields: MemorySnapshot.capture(reason: "video_with_subtitles_export_start")
        )

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
        if outputFormat == .webmAV1 {
            let av1Profile = editorInterfaceSettings.videoExportAV1Profile
            subtitleVideoExportTask = Task(priority: executionPlan.priority) { [weak self] in
                do {
                    let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                        guard let self, self.ownsSubtitleVideoExportSession(sessionID) else { return }
                        self.subtitleVideoExportProgress = progress
                    }
                    let exportResult = try await BurnedSubtitleVideoExportRenderer.prepareAndRenderAV1(
                        source: exportSource,
                        subtitles: exportSubtitles,
                        settings: normalizedSettings,
                        fallbackBaseName: fallbackBaseName,
                        fps: normalizedFPS,
                        profile: av1Profile,
                        canvasSettings: canvasSettings,
                        presentationReferenceWidth: presentationReferenceWidth,
                        reportProgress: { progress in
                            await progressRelay.report(progress)
                        }
                    )
                    await MainActor.run {
                        guard let self,
                              self.ownsSubtitleVideoExportSession(sessionID) else {
                            try? FileManager.default.removeItem(at: exportResult.0)
                            return
                        }
                        self.subtitleVideoExportTask = nil
                        self.subtitleVideoExportProgress = 1
                        self.copyForcedPreparedExportIfNeeded(
                            sourceURL: exportResult.0,
                            operation: .videoWithSubtitles
                        )
                        let outputBytes = ((try? FileManager.default.attributesOfItem(
                            atPath: exportResult.0.path
                        ))?[.size] as? NSNumber)?.int64Value ?? 0
                        self.logAutomation(
                            "video_with_subtitles_export_rendered",
                            fields: Self.appendingCodecRouteAutomationFields(
                                to: [
                                    "status": .string("ok"),
                                    "output_format": .string(outputFormat.rawValue),
                                    "output_filename": .string(exportResult.1.outputFilename),
                                    "render_width": .int(exportResult.1.renderWidth),
                                    "render_height": .int(exportResult.1.renderHeight),
                                    "output_codec": .string("av1"),
                                    "audio_codec": .string(exportResult.2.hasOpusTrack ? "opus" : "none"),
                                    "encoded_packet_count": .int(exportResult.2.encodedPacketCount),
                                    "readback_packet_count": .int(exportResult.2.readbackPacketCount),
                                    "output_bytes": .int(Int(outputBytes)),
                                    "encoding_backend": .string("libaom"),
                                    "compositor_backend": .string("CoreImage.BGRA-to-I420")
                                ],
                                sourceCodecLabel: exportResult.1.sourceCodec,
                                outputContainer: .webm
                            )
                        )
                        self.logAutomation(
                            MemorySnapshot.eventName,
                            fields: MemorySnapshot.capture(reason: "video_with_subtitles_export_end")
                        )
                        self.finalizeRenderedVideoExport(
                            outputURL: exportResult.0,
                            operation: .videoWithSubtitles,
                            completedFilename: exportResult.1.outputFilename,
                            sessionID: sessionID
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
                        self.clearPreparedSubtitleVideoExport(removeFile: true)
                        let cancelled = (error as? AV1WebMExportError) == .cancelled
                        self.statusMessage = cancelled
                            ? AppUIStrings.subtitleVideoExportCancelledMessage
                            : AppUIStrings.videoWithSubtitlesExportFailed(error.localizedDescription)
                        self.logAutomation(
                            "video_with_subtitles_export_failed",
                            fields: [
                                "status": .string(cancelled ? "cancelled" : "error"),
                                "reason": .string(error.localizedDescription),
                                "output_format": .string(outputFormat.rawValue)
                            ]
                        )
                    }
                }
            }
            return
        }
#endif

        subtitleVideoExportTask = Task(priority: executionPlan.priority) { [weak self] in
            do {
                let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                    guard let self, self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    self.subtitleVideoExportProgress = progress
                }
                let renderStartedUptime = ProcessInfo.processInfo.systemUptime
                let exportResult = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                    source: exportSource,
                    subtitles: exportSubtitles,
                    settings: normalizedSettings,
                    outputFormat: outputFormat,
                    fallbackBaseName: fallbackBaseName,
                    fps: normalizedFPS,
                    canvasSettings: canvasSettings,
                    presentationReferenceWidth:
                        presentationReferenceWidth,
                    runtimeOptions: runtimeOptions,
                    reportProgress: { progress in
                        await progressRelay.report(progress)
                    },
                    reportEncodingNotice: { [weak self] message in
                        await MainActor.run {
                            guard let self,
                                  self.ownsSubtitleVideoExportSession(sessionID) else { return }
                            self.statusMessage = message
                        }
                    }
                )

                await MainActor.run {
                    guard let self,
                          self.ownsSubtitleVideoExportSession(sessionID) else {
                        try? FileManager.default.removeItem(at: exportResult.0)
                        return
                    }
                    self.subtitleVideoExportTask = nil
                    self.subtitleVideoExportProgress = 1
                    self.copyForcedPreparedExportIfNeeded(sourceURL: exportResult.0, operation: .videoWithSubtitles)
                    let renderElapsedSeconds = max(0, ProcessInfo.processInfo.systemUptime - renderStartedUptime)
                    let renderedBytes = ((try? FileManager.default.attributesOfItem(atPath: exportResult.0.path))?[.size] as? NSNumber)?.int64Value ?? 0
                    let avSpan = Self.avSpanSeconds(
                        videoFirst: exportResult.1.videoFirstPTSSeconds,
                        videoLast: exportResult.1.videoLastPTSSeconds,
                        audioFirst: exportResult.1.audioFirstPTSSeconds,
                        audioLast: exportResult.1.audioLastPTSSeconds
                    )
                    self.logAutomation(
                        "video_with_subtitles_export_rendered",
                        fields: Self.appendingCodecRouteAutomationFields(
                            to: [
                                "status": .string("ok"),
                                "output_format": .string(exportResult.1.outputFormat.rawValue),
                                "output_filename": .string(exportResult.1.outputFilename),
                                "render_width": .int(exportResult.1.renderWidth),
                                "render_height": .int(exportResult.1.renderHeight),
                                "source_codec": .string(exportResult.1.sourceCodec ?? "unknown"),
                                "source_bitrate": .int(exportResult.1.sourceBitrate ?? 0),
                                "source_color_primaries": .string(exportResult.1.sourceColorPrimaries ?? "unknown"),
                                "source_transfer_function": .string(exportResult.1.sourceTransferFunction ?? "unknown"),
                                "output_codec": .string(exportResult.1.outputCodec.rawValue),
                                "output_profile_level": .string(exportResult.1.outputProfileLevel),
                                "output_bit_depth": .int(exportResult.1.outputBitDepth),
                                "output_color_space": .string(exportResult.1.outputColorSpace.rawValue),
                                "output_average_bitrate": .int(exportResult.1.outputAverageBitRate),
                                "highest_fidelity_source_index": .int(exportResult.1.highestFidelitySourceIndex),
                                "inspected_source_count": .int(exportResult.1.inspectedSourceCount),
                                "source_audio_track_count": .int(exportResult.1.sourceAudioTrackCount),
                                "source_audio_preservation_policy": .string(exportResult.1.sourceAudioPreservationPolicy),
                                "device_tier": .string(exportResult.1.deviceTier),
                                "preset_candidates": .string(exportResult.1.presetCandidates.joined(separator: "|")),
                                "encoding_backend": .string(exportResult.1.encodingBackend),
                                "hardware_encoder_used": .bool(exportResult.1.hardwareEncoderUsed),
                                "effective_encoder_id": .string(exportResult.1.effectiveEncoderID ?? "unknown"),
                                "encoder_performance_mode": .string(exportResult.1.encoderPerformanceMode.rawValue),
                                "prioritize_encoding_speed_over_quality_requested": .bool(
                                    exportResult.1.encoderPerformanceMode.prioritizesEncodingSpeedOverQuality
                                ),
                                "prioritize_encoding_speed_over_quality_applied": .bool(
                                    exportResult.1.prioritizeEncodingSpeedOverQualityApplied
                                ),
                                "compositor_backend": .string(exportResult.1.compositorBackend),
                                "stage_timings_ms": .string(Self.jsonString(from: exportResult.1.stageTimingsMilliseconds)),
                                // When the bar first read each percent, in ms from the start of the
                                // video loop. The popup labels whole percents, so the gap between
                                // consecutive keys is exactly how long the bar showed that percent.
                                "progress_milestones_ms": .string(Self.jsonString(
                                    from: exportResult.1.progressMilestonesMilliseconds
                                )),
                                "video_first_pts_seconds": .double(exportResult.1.videoFirstPTSSeconds ?? -1),
                                "video_last_pts_seconds": .double(exportResult.1.videoLastPTSSeconds ?? -1),
                                "audio_first_pts_seconds": .double(exportResult.1.audioFirstPTSSeconds ?? -1),
                                "audio_last_pts_seconds": .double(exportResult.1.audioLastPTSSeconds ?? -1),
                                "video_last_content_end_seconds": .double(
                                    exportResult.1.videoLastContentEndSeconds ?? -1
                                ),
                                "audio_last_content_end_seconds": .double(
                                    exportResult.1.audioLastContentEndSeconds ?? -1
                                ),
                                "av_end_gap_seconds": .double(Self.avEndGapSeconds(
                                    videoEnd: exportResult.1.videoLastContentEndSeconds,
                                    audioEnd: exportResult.1.audioLastContentEndSeconds
                                )),
                                "av_drift_ms_per_second": .double(Self.avDriftMillisecondsPerSecond(
                                    gapSeconds: Self.avEndGapSeconds(
                                        videoEnd: exportResult.1.videoLastContentEndSeconds,
                                        audioEnd: exportResult.1.audioLastContentEndSeconds
                                    ),
                                    durationSeconds: exportResult.1.videoLastContentEndSeconds ?? -1
                                )),
                                "video_span_seconds": .double(avSpan.video),
                                "audio_span_seconds": .double(avSpan.audio),
                                "av_span_delta_seconds": .double(avSpan.delta),
                                "encoding_policy": .string("hardware_required"),
                                "elapsed_ms": .double(renderElapsedSeconds * 1000),
                                "output_bytes": .int(Int(renderedBytes))
                            ],
                            sourceCodecLabel: exportResult.1.sourceCodec,
                            outputContainer: Self.mediaCodecContainer(for: exportResult.1.outputFormat)
                        )
                    )
                    self.logAutomation(
                        MemorySnapshot.eventName,
                        fields: MemorySnapshot.capture(reason: "video_with_subtitles_export_end")
                    )
                    self.finalizeRenderedVideoExport(
                        outputURL: exportResult.0,
                        operation: .videoWithSubtitles,
                        completedFilename: exportResult.1.outputFilename,
                        sessionID: sessionID
                    )
                }
            } catch let error as BurnedSubtitleVideoExportValidationError {
                await MainActor.run {
                    guard let self,
                          self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    self.statusMessage = error.localizedDescription
                    self.logAutomation(
                        "video_with_subtitles_export_failed",
                        fields: [
                            "status": .string("validation_failed"),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            } catch let error as BurnedSubtitleVideoExportRenderError {
                await MainActor.run {
                    guard let self,
                          self.ownsSubtitleVideoExportSession(sessionID) else { return }
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    switch error {
                    case .cancelled:
                        self.statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
                    case .hardwareEncoderUnavailable:
                        self.statusMessage = AppUIStrings.videoHardwareEncoderUnavailableMessage
                    default:
                        self.statusMessage = AppUIStrings.videoWithSubtitlesExportFailed(
                            error.localizedDescription
                        )
                    }
                    self.logAutomation(
                        "video_with_subtitles_export_failed",
                        fields: [
                            "status": .string(error == .cancelled ? "cancelled" : "error"),
                            "reason": .string(error.localizedDescription)
                        ]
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
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    self.statusMessage = AppUIStrings.videoWithSubtitlesExportFailed(error.localizedDescription)
                    self.logAutomation(
                        "video_with_subtitles_export_failed",
                        fields: [
                            "status": .string("error"),
                            "reason": .string(error.localizedDescription)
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
        let tempURL = expectedPreparedURL ?? subtitleVideoExportPreparedURL
        let operation = subtitleVideoExportOperation
        subtitleVideoExportTask = nil
        invalidateSubtitleVideoExportSession()
        isSubtitleVideoExportInProgress = false
        isSubtitleVideoExportPickerPresented = false
        subtitleVideoExportProgress = 0

        switch result {
        case .success(let url):
            statusMessage = operation == .videoWithSubtitles
                ? AppUIStrings.videoWithSubtitlesExportCompletedMessage(url.lastPathComponent)
                : AppUIStrings.subtitleVideoExportCompletedMessage(url.lastPathComponent)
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
                statusMessage = operation == .videoWithSubtitles
                    ? AppUIStrings.videoWithSubtitlesExportFailed(error.localizedDescription)
                    : AppUIStrings.subtitleVideoExportFailed(error.localizedDescription)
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
        case .fcpxmlIncludeVideo:
            return AppUIStrings.fcpxmlExportInProgressMessage
        case .lumaProjectPackage:
            return AppUIStrings.lumaProjectPackagingInProgressMessage
        case .subtitleOnly, .none:
            return AppUIStrings.subtitleVideoExportInProgressMessage
        }
    }

    private func finalizeRenderedVideoExport(
        outputURL: URL,
        operation: SubtitleVideoExportProgressOperation,
        completedFilename: String,
        sessionID: UUID
    ) {
        subtitleVideoExportTask = Task { [weak self] in
            guard let self,
                  self.ownsSubtitleVideoExportSession(sessionID) else {
                try? FileManager.default.removeItem(at: outputURL)
                return
            }
            do {
                _ = try await PhotoLibraryVideoSavePipeline.saveVideo(at: outputURL)
                await MainActor.run {
                    guard self.ownsSubtitleVideoExportSession(sessionID) else {
                        try? FileManager.default.removeItem(at: outputURL)
                        return
                    }
                    self.subtitleVideoExportTask = nil
                    self.invalidateSubtitleVideoExportSession()
                    self.isSubtitleVideoExportInProgress = false
                    self.isSubtitleVideoExportPickerPresented = false
                    self.subtitleVideoExportPreparedURL = nil
                    self.subtitleVideoExportOperation = nil
                    self.subtitleVideoExportProgress = 0
                    let savedMessage = operation == .videoWithSubtitles
                        ? AppUIStrings.videoWithSubtitlesExportSavedToPhotosMessage(completedFilename)
                        : AppUIStrings.subtitleVideoExportSavedToPhotosMessage(completedFilename)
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
                    try? FileManager.default.removeItem(at: outputURL)
                }
            } catch {
                await MainActor.run {
                    guard self.ownsSubtitleVideoExportSession(sessionID) else {
                        try? FileManager.default.removeItem(at: outputURL)
                        return
                    }
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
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
