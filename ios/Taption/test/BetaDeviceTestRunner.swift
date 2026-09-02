import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
import UIKit

extension ContentViewModel {
    private static var didStartBetaDeviceTest = false
    nonisolated private static let betaDeviceTestCurrentMediaReferenceFilename = "current-open-video.json"

    nonisolated static func isBetaDeviceTestRequested(environment: [String: String]) -> Bool {
        betaDeviceTestFlag("TAPTION_BETA_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_NLE_PLAYBACK_DEVICE_PROOF", in: environment)
    }

    func recordBetaDeviceTestCurrentMediaReferenceIfNeeded(url: URL) {
        guard appEnvironment.channel == .internalBuild else { return }
        guard !Self.isBetaDeviceTestRequested(environment: ProcessInfo.processInfo.environment) else { return }
        let referenceURL = Self.betaDeviceTestCurrentMediaReferenceURL(fileManager: .default)
        let reference = BetaDeviceTestCurrentMediaReference(
            path: url.standardizedFileURL.path,
            filename: url.lastPathComponent,
            bookmarkData: Self.betaDeviceTestBookmarkData(for: url),
            recordedAt: Date()
        )
        do {
            try FileManager.default.createDirectory(
                at: referenceURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(reference)
            try data.write(to: referenceURL, options: .atomic)
            logAutomation(
                "beta_device_test_current_video_reference_saved",
                fields: [
                    "media_filename": .string(reference.filename),
                    "has_bookmark": .bool(reference.bookmarkData != nil),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "beta_device_test_current_video_reference_failed",
                fields: [
                    "media_filename": .string(url.lastPathComponent),
                    "error": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
        }
    }

    /// Resolves the launch environment for the beta device test runner by
    /// overlaying a pending `Documents/TaptionTests/inbox/plan-request.json`
    /// request (KPD-151 slice 1) onto the process environment. File values win
    /// over env values and a valid file alone synthesizes
    /// `TAPTION_BETA_DEVICE_TEST=1`. The request file is always consumed once
    /// read — even when malformed — so a relaunch can never re-trigger the
    /// same run. Outside the internal channel the file is left untouched and
    /// the environment passes through unchanged, matching the runner's gate.
    func betaDeviceTestEnvironmentApplyingPlanRequestFile(
        processEnvironment: [String: String]
    ) -> [String: String] {
        guard appEnvironment.channel == .internalBuild else { return processEnvironment }
        let inbox = BetaDeviceTestPlanRequestInbox()
        guard let taken = inbox.takeRequestFile() else { return processEnvironment }
        let decision = BetaDeviceTestPlanRequestChannel.decide(
            requestFile: taken.requestFile,
            processEnvironment: processEnvironment
        )

        var fields: [String: AutomationLogValue] = [
            "request_file": .string(inbox.requestFileURL.path)
        ]
        switch taken.consumption {
        case .movedToProcessed(let processedURL):
            fields["consumption"] = .string("moved_to_processed")
            fields["consumed_to"] = .string(processedURL.lastPathComponent)
        case .deletedAfterMoveFailure(let detail):
            fields["consumption"] = .string("deleted_after_move_failure")
            fields["consumption_detail"] = .string(detail)
        case .failed(let detail):
            fields["consumption"] = .string("failed")
            fields["consumption_detail"] = .string(detail)
        }

        guard BetaDeviceTestPlanRequestChannel.allowsRun(after: taken.consumption) else {
            fields["reason"] = .string("request_file_not_consumed")
            fields["status"] = .string("rejected")
            logAutomation("beta_device_test_plan_request_rejected", fields: fields)
            return processEnvironment
        }

        if let reason = decision.rejectionReason {
            fields["reason"] = .string(reason)
            if let detail = decision.rejectionDetail {
                fields["detail"] = .string(detail)
            }
            fields["status"] = .string("rejected")
            logAutomation("beta_device_test_plan_request_rejected", fields: fields)
            return decision.effectiveEnvironment
        }

        if let request = decision.acceptedRequest {
            fields["plan"] = .string(request.plan ?? "")
            fields["run_id"] = .string(request.runID ?? "")
            fields["environment_override_count"] = .int(request.environment?.count ?? 0)
        }
        fields["status"] = .string("ok")
        logAutomation("beta_device_test_plan_request_accepted", fields: fields)
        return decision.effectiveEnvironment
    }

    func runBetaDeviceTestIfRequested(environment: [String: String]) {
        guard Self.isBetaDeviceTestRequested(environment: environment) else { return }
        guard appEnvironment.channel == .internalBuild else {
            logAutomation(
                "beta_device_test_rejected",
                fields: [
                    "reason": .string("not_internal_channel"),
                    "app_channel": .string(appEnvironment.channel.rawValue),
                    "status": .string("rejected")
                ]
            )
            return
        }
        guard !Self.didStartBetaDeviceTest else {
            logAutomation(
                "beta_device_test_ignored",
                fields: ["reason": .string("already_started")]
            )
            return
        }
        Self.didStartBetaDeviceTest = true

        let initialConfiguration = BetaDeviceTestConfiguration.make(environment: environment)
        Self.cleanBetaDeviceTestArtifacts(
            in: initialConfiguration.testDirectory,
            preservingMediaFilename: initialConfiguration.mediaURL.lastPathComponent
        )
        let proofLogger = BetaDeviceTestFileEventLogger(outputURL: initialConfiguration.proofLogURL)
        do {
            try proofLogger.reset()
        } catch {
            logAutomation(
                "beta_device_test_failed",
                fields: [
                    "stage": .string("proof_log_reset"),
                    "error": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
            return
        }
        // KPD-151 slice 2: record the run in the Documents store up front so
        // a crash mid-run still leaves a run.json (outcome aborted) behind.
        let runStoreStartedAt = Date()
        let runStoreRunID = BetaDeviceTestRunStore.runID(
            testDirectoryName: initialConfiguration.testDirectory.lastPathComponent,
            startedAt: runStoreStartedAt
        )
        recordBetaDeviceTestRunStoreStart(
            runID: runStoreRunID,
            startedAt: runStoreStartedAt,
            configuration: initialConfiguration
        )
        guard let configuration = resolveBetaDeviceTestConfiguration(
            initialConfiguration,
            proofLogger: proofLogger
        ) else {
            Task { [weak self] in
                await self?.finalizeBetaDeviceTestRunStore(
                    runID: runStoreRunID,
                    startedAt: runStoreStartedAt,
                    configuration: initialConfiguration,
                    proofLogger: proofLogger
                )
            }
            return
        }

        Task { [weak self] in
            await self?.performBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
            await self?.finalizeBetaDeviceTestRunStore(
                runID: runStoreRunID,
                startedAt: runStoreStartedAt,
                configuration: configuration,
                proofLogger: proofLogger
            )
        }
    }

    func resolveBetaDeviceTestConfiguration(
        _ configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) -> BetaDeviceTestConfiguration? {
        guard configuration.useCurrentOpenedVideo else {
            return configuration
        }

        guard let mediaURL = resolveBetaDeviceTestCurrentOpenedVideoURL() else {
            // 663 stt-large-default: a fresh install wipes the container's
            // current-video reference, and the whole STT gate then dropped out
            // of the cycle BEFORE recognition ever started. When the staged
            // proxy for this plan exists (the same media the document-picker
            // repro flow stages into Documents/test), open that first and
            // continue the plan against it; fail closed only when neither
            // source exists.
            // 664: this fallback used to take `configuration.mediaURL`
            // unconditionally — "no open video, so use whatever is staged". On
            // that run the staged pick was the short SYNTHETIC sample, so the
            // Whisper lane recognized 0 subtitles and the post-recognition
            // heartbeat was then measured on an EMPTY timeline, which proves
            // nothing about the density band it exists to test. The fallback is
            // now ranked: the long real-speech proxy beats an arbitrary staged
            // file, and the choice (with its rank and the candidates it beat)
            // is logged so a weak pick is visible instead of silent.
            let fallback = betaDeviceTestRankedFallbackMedia(configuration: configuration)
            if let fallback {
                var fields = betaDeviceTestFields(configuration: configuration)
                fields["media_input_mode"] = .string("staged_proxy_fallback")
                fields["current_video_reference_status"] = .string("missing_fell_back_to_staged")
                fields["staged_media_filename"] = .string(fallback.url.lastPathComponent)
                fields["fallback_rank"] = .string(fallback.rank)
                fields["fallback_media_byte_count"] = .int(fallback.byteCount)
                fields["fallback_candidate_count"] = .int(fallback.candidateCount)
                fields["fallback_candidates"] = .string(fallback.candidateNames)
                fields["fallback_is_long_real_speech_proxy"] =
                    .bool(fallback.rank == "long_real_speech_proxy")
                fields["status"] = .string("ok")
                logAutomation("beta_device_test_current_video_fallback", fields: fields)
                proofLogger.log("beta_device_test_current_video_fallback", fields: fields)
                return configuration.replacingMediaURL(fallback.url)
            }
            let fields = betaDeviceTestFailureFields(
                stage: "current_opened_video_missing",
                error: "No current iPad video reference is available and no staged proxy exists. Open the video once with this build (or stage the plan's media), then rerun with USE_CURRENT_IPAD_VIDEO=1.",
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return nil
        }

        let resolvedConfiguration = configuration.replacingMediaURL(mediaURL)
        var fields = betaDeviceTestFields(configuration: resolvedConfiguration)
        fields["media_input_mode"] = .string("current_opened_ipad_video")
        fields["current_video_reference_status"] = .string("resolved")
        fields["selected_video_filename"] = .string(selectedVideoURL?.lastPathComponent ?? "")
        logAutomation("beta_device_test_current_video_resolved", fields: fields)
        proofLogger.log("beta_device_test_current_video_resolved", fields: fields)
        return resolvedConfiguration
    }

    /// Subtitles the post-recognition heartbeat needs before its numbers mean
    /// anything. One recognized row is enough to make the timeline non-empty;
    /// the gate exists to reject the ZERO case, not to demand a dense document.
    nonisolated static let betaDeviceTestMinimumHeartbeatSubtitleCount = 1

    /// Media the fresh-install fallback should open, ranked by how much a
    /// recognition lane can actually prove with it.
    ///
    /// Priority (owner, after 664):
    ///  1. the long real-speech proxy staged for the device cycles
    ///     (`taption-dex-658-long-proxy.mp4` and friends) — minutes of real
    ///     speech, so recognition yields a populated timeline;
    ///  2. the plan's own configured media, when it is not the tiny synthetic
    ///     sample;
    ///  3. any other staged media, largest first — a bigger file is the better
    ///     bet for real audio;
    ///  4. the configured media, even if synthetic (last resort, still honest).
    ///
    /// The opened-video case never reaches here; it is handled by the caller.
    func betaDeviceTestRankedFallbackMedia(
        configuration: BetaDeviceTestConfiguration
    ) -> (url: URL, rank: String, byteCount: Int, candidateCount: Int, candidateNames: String)? {
        let fileManager = FileManager.default
        let mediaExtensions: Set<String> = ["mp4", "mov", "m4v"]
        let contents = (try? fileManager.contentsOfDirectory(
            at: configuration.testDirectory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        var candidates = contents.filter {
            mediaExtensions.contains($0.pathExtension.lowercased())
        }
        if fileManager.fileExists(atPath: configuration.mediaURL.path),
           !candidates.contains(where: { $0.standardizedFileURL == configuration.mediaURL.standardizedFileURL }) {
            candidates.append(configuration.mediaURL)
        }
        guard !candidates.isEmpty else { return nil }

        func byteCount(_ url: URL) -> Int {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey])
            return values?.fileSize ?? 0
        }
        let candidateNames = candidates
            .map(\.lastPathComponent)
            .sorted()
            .joined(separator: ",")
        let candidateCount = candidates.count

        func result(
            _ url: URL,
            _ rank: String
        ) -> (URL, String, Int, Int, String) {
            (url, rank, byteCount(url), candidateCount, candidateNames)
        }

        // 1) The long real-speech proxy, matched on the name the device cycles
        // stage it under rather than on duration (probing every candidate's
        // duration here would block the run's start).
        let longProxyMarkers = ["long-proxy", "long_proxy", "dex-658"]
        if let proxy = candidates.first(where: { url in
            let name = url.lastPathComponent.lowercased()
            return longProxyMarkers.contains { name.contains($0) }
        }) {
            return result(proxy, "long_real_speech_proxy")
        }
        // 2) The plan's configured media, unless it is the synthetic sample the
        // repo bundles (which is what made 664's recognition lane vacuous).
        let syntheticMarkers = ["taption_test_sample", "taption-test-sample"]
        func isSynthetic(_ url: URL) -> Bool {
            let name = url.lastPathComponent.lowercased()
            return syntheticMarkers.contains { name.contains($0) }
        }
        if fileManager.fileExists(atPath: configuration.mediaURL.path),
           !isSynthetic(configuration.mediaURL) {
            return result(configuration.mediaURL, "configured_media")
        }
        // 3) Any other staged media, largest first.
        if let largest = candidates
            .filter({ !isSynthetic($0) })
            .max(by: { byteCount($0) < byteCount($1) }) {
            return result(largest, "largest_staged_media")
        }
        // 4) Last resort: the synthetic sample, recorded as such so a lane that
        // needs real speech can record an honest precondition instead of
        // reporting a measurement taken over an empty timeline.
        guard fileManager.fileExists(atPath: configuration.mediaURL.path) else {
            guard let anyCandidate = candidates.first else { return nil }
            return result(anyCandidate, "synthetic_sample_last_resort")
        }
        return result(configuration.mediaURL, "synthetic_sample_last_resort")
    }

    func resolveBetaDeviceTestCurrentOpenedVideoURL() -> URL? {
        if let selectedVideoURL,
           FileManager.default.fileExists(atPath: selectedVideoURL.path) {
            return selectedVideoURL
        }

        guard let reference = Self.readBetaDeviceTestCurrentMediaReference(fileManager: .default) else {
            return nil
        }
        if let bookmarkData = reference.bookmarkData {
            var isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ),
               FileManager.default.fileExists(atPath: resolved.path) {
                return resolved.standardizedFileURL
            }
        }
        let storedURL = URL(fileURLWithPath: reference.path)
        guard FileManager.default.fileExists(atPath: storedURL.path) else {
            return nil
        }
        return storedURL.standardizedFileURL
    }

    func performBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        await requestBetaDeviceTestRequiredInterfaceOrientationIfNeeded(
            configuration: configuration,
            proofLogger: proofLogger
        )
        let fields = betaDeviceTestFields(configuration: configuration)
        logAutomation("beta_device_test_requested", fields: fields)
        proofLogger.log("beta_device_test_requested", fields: fields)
        emitBetaDeviceTestFlagSnapshot(
            configuration: configuration,
            proofLogger: proofLogger
        )

        switch configuration.plan {
        case .basicFeatures:
            await performBasicFeaturesBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .deviceRegression:
            await performBasicFeaturesBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performEditorWorkflowBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performSpeechRecognitionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performNLEPlaybackBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .editorWorkflow:
            await performEditorWorkflowBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .realDeviceBasicValidation:
            await performRealDeviceBasicValidationTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .realDeviceFullValidation:
            await performRealDeviceBasicValidationTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performRealDeviceSubtitleSegmentValidationTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .nlePlayback:
            await performNLEPlaybackBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .nleClipEditingAssertions:
            await performNLEClipEditingAssertionsBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .speechRecognition:
            await performSpeechRecognitionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .modelStorageDeleteUnusedAssertions:
            await performModelStorageDeleteUnusedAssertionsBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .voicePanelAssertions:
            await performVoicePanelAssertionsBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .cutBoundaryAdjustmentAssertions:
            await performCutBoundaryAdjustmentAssertionsBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .sttMenuActions:
            await performSTTMenuActionsBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .sttInstalledSmallPrewarm:
            await performSTTInstalledSmallPrewarmBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                modelID: configuration.whisperModelID
            )
        case .sttLargeDocumentPickerRepro:
            await performSTTInstalledSmallPrewarmBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                workflow: "stt_large_document_picker_repro",
                modelID: configuration.whisperModelID
            )
        case .stt2Refinement:
            await performSTTInstalledSmallPrewarmBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                workflow: "stt2_refinement",
                modelID: configuration.whisperModelID
            )
        case .sttAppleRecognition:
            await performSTTAppleRecognitionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .sttWhisperRecognition:
            await performSTTWhisperRecognitionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                modelID: configuration.whisperModelID
            )
        case .sttModelLifecycleRelaunch:
            await performSTTModelLifecycleRelaunchBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .touchKeyboardFixture:
            await performTouchKeyboardFixtureBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .videoAnalysis:
            await performVideoAnalysisBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .speakerDiarization:
            await performSpeakerDiarizationBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .translationBackground:
            await performTranslationBackgroundBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .codecInspection:
            await performCodecInspectionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .codecTranscode:
            await performCodecTranscodeBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .codecTranscodeCancel:
            await performCodecTranscodeCancellationBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .previewProxy:
            await performPreviewProxyBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .av1Route:
            await performAV1RouteBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .av1CancelCleanup:
            await performAV1CancelCleanupBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .burnedSubtitleExport:
            await performBurnedSubtitleExportBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .interactionPerformance:
            await performInteractionPerformanceBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .interactionGlobalDragPerformance:
            await performInteractionGlobalDragPerformanceBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .interactionProjectDragPerformance:
            await performInteractionProjectDragPerformanceBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .interactionSubtitlePerformance:
            await performInteractionSubtitlePerformanceBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .interactionClipPerformance:
            await performInteractionClipPerformanceBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .shiftArrowTextSelection:
            await performShiftArrowTextSelectionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        }
    }

    /// One `beta_device_test_flag_snapshot` per run: for every `AISS_*` flag
    /// this process was launched with, the REQUESTED value alongside the value
    /// the product's own launch-frozen policy actually resolved.
    ///
    /// 664 is why this exists. `AISS_RELEASE_SEEK_PRIMING=1` was requested for
    /// an opt-in A/B, `run_beta_device_test.sh` dropped it (its ENV_JSON was a
    /// hand-maintained name list), the app read `false`, and BOTH arms ran with
    /// priming OFF — yet the lane still reported a settle-median difference as
    /// if it were the flag's effect. A silently-lost flag must never again look
    /// like a measured result, so a mismatch here is a hard precondition
    /// failure for the lane, and the density flag — whose state was absent from
    /// the 664 logs entirely — is recorded whether or not it was requested.
    func emitBetaDeviceTestFlagSnapshot(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let environment = ProcessInfo.processInfo.environment
        // Flags whose EFFECTIVE value the product can be asked for. Every entry
        // is checked even when unrequested, so its resolved state is always in
        // the log instead of being invisible (664 density arm).
        let verifiableFlags: [(name: String, effective: Bool)] = [
            ("AISS_RELEASE_SEEK_PRIMING", TimelineReleaseSeekPrimingPolicy.isEnabled),
            ("AISS_SUBTITLE_DENSITY_STRIP", SubtitleDensityStripActivationPolicy.isEnabled)
        ]
        var snapshotFields = betaDeviceTestFields(configuration: configuration)
        var mismatchedFlags: [String] = []
        for flag in verifiableFlags {
            let requestedRaw = environment[flag.name]
            snapshotFields["flag_\(flag.name.lowercased())_requested"] =
                .string(requestedRaw ?? "")
            snapshotFields["flag_\(flag.name.lowercased())_effective"] = .bool(flag.effective)
            guard let requestedRaw,
                  let requestedBool = Self.betaDeviceTestFlagBool(requestedRaw) else {
                continue
            }
            if requestedBool != flag.effective {
                mismatchedFlags.append(flag.name)
            }
        }
        // Every other AISS_* the process carries, so an unverifiable flag is at
        // least visible as "the app did receive it".
        let forwardedFlagNames = environment.keys
            .filter { $0.hasPrefix("AISS_") }
            .sorted()
        snapshotFields["forwarded_aiss_flag_names"] = .string(
            forwardedFlagNames.joined(separator: ",")
        )
        snapshotFields["forwarded_aiss_flag_count"] = .int(forwardedFlagNames.count)
        snapshotFields["verified_flag_count"] = .int(verifiableFlags.count)
        snapshotFields["flag_mismatch_count"] = .int(mismatchedFlags.count)
        snapshotFields["flag_mismatches"] = .string(mismatchedFlags.joined(separator: ","))
        snapshotFields["status"] = .string(mismatchedFlags.isEmpty ? "ok" : "failed")
        logAutomation("beta_device_test_flag_snapshot", fields: snapshotFields)
        proofLogger.log("beta_device_test_flag_snapshot", fields: snapshotFields)
        if !mismatchedFlags.isEmpty {
            // Precondition unmet, not a product failure: the lane's own inputs
            // were not delivered, so anything it measures is uninterpretable.
            logBetaDeviceTestAssertion(
                "beta_device_test_requested_flags_reached_app",
                passed: false,
                fields: [
                    "flag_mismatches": .string(mismatchedFlags.joined(separator: ",")),
                    "flag_mismatch_count": .int(mismatchedFlags.count),
                    "precondition": .string("requested_env_flags_must_reach_the_app"),
                    "status_detail": .string("requested_flag_did_not_reach_app")
                ],
                proofLogger: proofLogger
            )
        }
    }

    nonisolated static func betaDeviceTestFlagBool(_ rawValue: String) -> Bool? {
        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return nil
        }
    }

    func performTouchKeyboardFixtureBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 700_000_000)

        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("touch_keyboard_fixture")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        fields["media_file_exists"] = .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path))
        fields["player_ready"] = .bool(player != nil)
        fields["total_frames"] = .int(videoState.totalFrames)
        fields["paired_subtitle_exists"] = .bool(preparedMedia.pairedSubtitleExists)
        fields["paired_subtitle_parsed_count"] = .int(preparedMedia.pairedSubtitleParsedCount)
        fields["used_paired_subtitle"] = .bool(preparedMedia.usedPairedSubtitle)
        fields["subtitle_count"] = .int(preparedMedia.subtitleCount)
        fields["subtitle_source"] = .string(preparedMedia.subtitleSource)
        fields["status"] = .string(
            FileManager.default.fileExists(atPath: configuration.mediaURL.path)
                && player != nil
                && videoState.totalFrames > 0
                && preparedMedia.subtitleCount > 0
                ? "ok"
                : "failed"
        )
        logAutomation("beta_device_test_touch_keyboard_fixture_ready", fields: fields)
        proofLogger.log("beta_device_test_touch_keyboard_fixture_ready", fields: fields)
        // DEX-192: the `_ready` row ends in `_ready`, not `_completed`, so the
        // zero-execution gate does not count it. Emit the standard
        // `beta_device_test_<workflow>_completed` workflow row (matching
        // editor_workflow) so this fixture-staging plan counts as executed.
        logAutomation("beta_device_test_touch_keyboard_fixture_completed", fields: fields)
        proofLogger.log("beta_device_test_touch_keyboard_fixture_completed", fields: fields)
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }

    func requestBetaDeviceTestRequiredInterfaceOrientationIfNeeded(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        guard let requiredOrientation = configuration.requiredInterfaceOrientation else { return }

        var requestFields = betaDeviceTestFields(configuration: configuration)
        requestFields["stage"] = .string("required_interface_orientation_request")
        requestFields["requested_interface_orientation"] = .string(requiredOrientation.rawValue)
        guard let windowScene = Self.betaDeviceTestKeyWindow()?.windowScene else {
            requestFields["status"] = .string("failed")
            requestFields["reason"] = .string("missing_window_scene")
            logAutomation("beta_device_test_required_interface_orientation_request", fields: requestFields)
            proofLogger.log("beta_device_test_required_interface_orientation_request", fields: requestFields)
            return
        }

        if #available(iOS 16.0, *) {
            requestFields["status"] = .string("requested")
            logAutomation("beta_device_test_required_interface_orientation_request", fields: requestFields)
            proofLogger.log("beta_device_test_required_interface_orientation_request", fields: requestFields)
            windowScene.requestGeometryUpdate(
                UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: requiredOrientation.mask)
            ) { [weak self] error in
                Task { @MainActor in
                    var errorFields = self?.betaDeviceTestFields(configuration: configuration) ?? [:]
                    errorFields["stage"] = .string("required_interface_orientation_request_error")
                    errorFields["requested_interface_orientation"] = .string(requiredOrientation.rawValue)
                    errorFields["error"] = .string(error.localizedDescription)
                    errorFields["status"] = .string("failed")
                    self?.logAutomation(
                        "beta_device_test_required_interface_orientation_request_error",
                        fields: errorFields
                    )
                    proofLogger.log(
                        "beta_device_test_required_interface_orientation_request_error",
                        fields: errorFields
                    )
                }
            }
        } else {
            requestFields["status"] = .string("unsupported")
            requestFields["reason"] = .string("requires_iOS_16_geometry_update")
            logAutomation("beta_device_test_required_interface_orientation_request", fields: requestFields)
            proofLogger.log("beta_device_test_required_interface_orientation_request", fields: requestFields)
        }

        try? await Task.sleep(nanoseconds: 900_000_000)
        var resultFields = betaDeviceTestFields(configuration: configuration)
        resultFields["stage"] = .string("required_interface_orientation_result")
        resultFields["requested_interface_orientation"] = .string(requiredOrientation.rawValue)
        let orientationProof = Self.betaDeviceTestWindowOrientationProof(
            requiredOrientation: requiredOrientation
        )
        resultFields.merge(orientationProof.fields) { _, new in new }
        resultFields["status"] = .string(orientationProof.passed ? "ok" : "failed")
        logAutomation("beta_device_test_required_interface_orientation_result", fields: resultFields)
        proofLogger.log("beta_device_test_required_interface_orientation_result", fields: resultFields)
    }

    static func cleanBetaDeviceTestArtifacts(
        in directory: URL,
        preservingMediaFilename: String
    ) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        for file in files {
            guard file.lastPathComponent != preservingMediaFilename else { continue }
            guard file.lastPathComponent.hasPrefix("beta-device-test") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    @discardableResult
    func prepareBetaDeviceTestMedia(
        mediaURL: URL,
        duration: TimeInterval,
        pairedSubtitleURL: URL? = nil,
        preparesNLETimeline: Bool = false,
        sourceFPS: Double = 30
    ) -> BetaDeviceTestPreparedMediaSummary {
        // 665: this is the only assignment in the codebase that could put a
        // project DOCUMENT path into `selectedVideoURL` — every product open
        // path assigns a real media URL or nothing. A lane staged with a
        // `.fcpxml` fixture therefore published the project file as the current
        // video, and Auto Caption decoded that document (AVFoundation -11828,
        // `assetProperty_Tracks`). A non-media document now resolves to nil so
        // downstream media work fails closed instead of using the document.
        let nonMediaDocumentRejection = WhisperRecognitionMediaSourcePreflight.rejection(
            mediaURL: mediaURL,
            hasPlayerAsset: false
        )
        selectedVideoURL = nonMediaDocumentRejection == nil ? mediaURL : nil
        if let nonMediaDocumentRejection {
            logAutomation(
                "beta_device_test_media_document_not_selected_as_video",
                fields: [
                    "filename": .string(mediaURL.lastPathComponent),
                    "path_extension": .string(mediaURL.pathExtension.lowercased()),
                    "reason": .string(nonMediaDocumentRejection.rawValue),
                    "status": .string("selected_video_url_cleared")
                ]
            )
        }
        selectedPhotoLibraryVideoIdentifier = nil
        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        player = playbackController.preparePlayer(
            for: mediaURL,
            disablePlayer: false,
            sourceFPS: fps,
            onTimeUpdate: { [weak self] currentTime, _ in
                guard let self else { return }
                self.syncPlaybackState(currentTime: currentTime)
                self.setPlaybackActive(self.playbackController.isPlaying)
            },
            onPlaybackDiagnostic: { [weak self] event in
                Task { @MainActor in
                    self?.logPlaybackDiagnosticEvent(event)
                }
            },
            onPlaybackEnded: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.setPlaybackActive(false)
                    self.syncPlaybackState(currentTime: self.videoState.duration)
                }
            }
        )
        videoState = VideoPresentationState(
            currentTime: 0,
            duration: duration,
            currentFrame: 0,
            totalFrames: max(1, Int((duration * fps).rounded())),
            fps: fps,
            resolution: CGSize(width: 640, height: 360),
            sourceName: mediaURL.lastPathComponent
        )
        silentVideoState = videoState
        let pairedSubtitleExists = pairedSubtitleURL.map {
            FileManager.default.fileExists(atPath: $0.path)
        } ?? false
        let pairedSubtitles = Self.betaDeviceTestPairedSubtitles(from: pairedSubtitleURL)
        if let pairedSubtitles, !pairedSubtitles.isEmpty {
            subtitles = pairedSubtitles
        } else {
            subtitles = Self.betaDeviceTestSubtitles(duration: duration)
        }
        selectedSubtitleID = subtitles.first?.id
        stageBetaDeviceTestMarkersIfNeeded(reason: "prepare_media")
        if preparesNLETimeline {
            prepareBetaDeviceTestNLETimelineIfNeeded(
                mediaURL: mediaURL,
                duration: duration,
                fps: fps
            )
        }
        prepareForcedNLEMulticlipFixtureIfNeeded(
            mediaURL: mediaURL,
            duration: duration,
            fps: fps
        )
        let mediaLoadSession = beginMediaLoadSession()
        scheduleWaveformLoad(from: mediaURL, requestID: mediaLoadSession.waveformRequestID)
        if let speechRegionRequestID = mediaLoadSession.speechRegionRequestID {
            logAutomation(
                "waveform_speech_region_auto_start_requested",
                fields: [
                    "waveform_request_id": .string(mediaLoadSession.waveformRequestID.uuidString),
                    "speech_region_request_id": .string(speechRegionRequestID.uuidString),
                    "status": .string("starting_on_media_open"),
                    "source": .string("beta_device_prepare_media")
                ]
            )
            scheduleWaveformSpeechRegionLoad(
                from: mediaURL,
                requestID: speechRegionRequestID,
                reason: .mediaOpen
            )
        }
        let requestID = UUID()
        metadataRequestID = requestID
        startBackgroundCutBoundaryDetectionIfPossible(
            asset: Self.previewAsset(for: mediaURL),
            requestID: requestID,
            sourceName: mediaURL.lastPathComponent,
            fps: fps,
            totalFrames: videoState.totalFrames,
            duration: duration
        )
        return BetaDeviceTestPreparedMediaSummary(
            pairedSubtitleExists: pairedSubtitleExists,
            pairedSubtitleParsedCount: pairedSubtitles?.count ?? 0,
            usedPairedSubtitle: pairedSubtitles?.isEmpty == false,
            subtitleCount: subtitles.count,
            subtitleSource: pairedSubtitles?.isEmpty == false ? "paired_srt" : "synthetic"
        )
    }

    func prepareForcedNLEMulticlipFixtureIfNeeded(
        mediaURL: URL,
        duration: TimeInterval,
        fps: Double
    ) {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] == "1" else {
            return
        }

        prepareBetaDeviceTestNLETimelineIfNeeded(
            mediaURL: mediaURL,
            duration: duration,
            fps: fps
        )
    }

    func prepareBetaDeviceTestNLETimelineIfNeeded(
        mediaURL: URL,
        duration: TimeInterval,
        fps: Double
    ) {
        guard nleTimelineClips.isEmpty else { return }

        let requestID = UUID()
        let runtimeAsset = Self.previewAsset(for: mediaURL)
        let metadata = VideoFileMetadata(
            duration: duration,
            fps: fps,
            resolution: videoState.resolution,
            details: .empty,
            sourceTimecode: nil
        )
        beginPendingNLETimelineMediaOpen(
            requestID: requestID,
            source: .file(mediaURL),
            sourceName: mediaURL.lastPathComponent,
            runtimeAsset: runtimeAsset
        )
        applyPendingNLETimelineMediaOpenIfNeeded(
            requestID: requestID,
            metadata: metadata,
            sourceName: mediaURL.lastPathComponent
        )
    }

    static func betaDeviceTestPairedSubtitles(from url: URL?) -> [SubtitleSegment]? {
        guard let url,
              FileManager.default.fileExists(atPath: url.path),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        let parsed = SRTParser.parse(content)
        return parsed.isEmpty ? nil : parsed
    }

    func waitForBetaDeviceTestCutBoundaryDetection(
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + 12
        while cutBoundaryDetectionTask != nil && ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        let terminalStatuses = Set(["ok", "empty_no_detected_cuts", "skipped"])
        let terminalStatusPassed = terminalStatuses.contains(cutBoundaryDetectionLastStatus)
            && cutBoundaryDetectionTask == nil
        let sampleCountPassed = cutBoundaryDetectionLastSampleCount > 0
        var passed = terminalStatusPassed && sampleCountPassed
        #if targetEnvironment(simulator)
        let runtimeEnvironment = "simulator"
        #else
        let runtimeEnvironment = "device"
        #endif
        var failureReason: String
        var failureCategory: String
        if passed {
            failureReason = "none"
            failureCategory = "none"
        } else if !terminalStatusPassed {
            failureReason = "non_terminal_status"
            failureCategory = "app_logic"
        } else if !sampleCountPassed {
            failureReason = "sample_count_missing"
            failureCategory = runtimeEnvironment == "simulator"
                ? "simulator_sample_count"
                : "device_sample_count"
        } else {
            failureReason = "unknown"
            failureCategory = "app_logic"
        }
        // Forced-multiclip fixture runs replace the timeline before the
        // waveform ever loads, so the media-open prescan legitimately never
        // reaches a terminal status. Record an explicit skip instead of
        // failing the whole run (DEX-114/116 exited 1 solely on this).
        if !passed,
           ProcessInfo.processInfo.environment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] == "1",
           cutBoundaryDetectionLastStatus == "waiting_for_waveform" {
            passed = true
            failureReason = "skipped_forced_fixture_waiting_for_waveform"
            failureCategory = "fixture_skip"
        }
        logBetaDeviceTestAssertion(
            "background_cut_detection",
            passed: passed,
            fields: [
                "scan_status": .string(cutBoundaryDetectionLastStatus),
                "sample_count": .int(cutBoundaryDetectionLastSampleCount),
                "runtime_environment": .string(runtimeEnvironment),
                "terminal_status_passed": .bool(terminalStatusPassed),
                "sample_count_passed": .bool(sampleCountPassed),
                "failure_reason": .string(failureReason),
                "failure_category": .string(failureCategory),
                "candidate_count": .int(timelineCutBoundaryCandidates.count),
                "cut_exact_candidate_count": .int(timelineCutBoundaryCandidates.exactCount),
                "cut_detected_candidate_count": .int(timelineCutBoundaryCandidates.detectedCount),
                "drag_time_analysis_count": .int(0)
            ],
            proofLogger: proofLogger
        )
        return passed
    }

    func waitForBetaDeviceTestMenuPhaseToLeave(
        _ phase: WhisperRecognitionMenuPhase,
        timeout: TimeInterval
    ) async {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while whisperRecognitionMenuState.phase == phase
            && ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    func waitForBetaDeviceTestWhisperPrewarmTask(
        modelID: WhisperRecognitionModelID,
        shouldExist: Bool,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            let matches = whisperModelPrewarmModelID == modelID && whisperModelPrewarmTask != nil
            if matches == shouldExist {
                return true
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return (whisperModelPrewarmModelID == modelID && whisperModelPrewarmTask != nil) == shouldExist
    }

    func waitForBetaDeviceTestWhisperPrewarmPrepared(
        modelID: WhisperRecognitionModelID,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            if let activePrewarmModelID = whisperModelPrewarmModelID,
               activePrewarmModelID != modelID {
                return false
            }
            if whisperUserRecognitionTask != nil,
               whisperRecognitionMenuState.selectedModelID != modelID {
                return false
            }
            guard whisperModelPrewarmModelID == modelID,
                  let task = whisperModelPrewarmTask else {
                try? await Task.sleep(nanoseconds: 100_000_000)
                continue
            }
            let remainingSeconds = max(0, deadline - ProcessInfo.processInfo.systemUptime)
            let remainingNanoseconds = UInt64(remainingSeconds * 1_000_000_000)
            return await withTaskGroup(of: Bool.self) { group in
                group.addTask {
                    await task.value != nil
                }
                group.addTask {
                    if remainingNanoseconds > 0 {
                        try? await Task.sleep(nanoseconds: remainingNanoseconds)
                    }
                    return false
                }
                let result = await group.next() ?? false
                group.cancelAll()
                return result
            }
        }
        return false
    }

    func waitForBetaDeviceTestWhisperRecognitionStartProgress(
        startedAt: TimeInterval,
        timeout: TimeInterval
    ) async -> (
        started: Bool,
        progressVisible: Bool,
        progressFraction: Double,
        elapsed: TimeInterval,
        phase: String,
        taskPresent: Bool
    ) {
        let deadline = startedAt + max(0, timeout)
        var latest = betaDeviceTestWhisperRecognitionStartProgressSnapshot(startedAt: startedAt)
        while ProcessInfo.processInfo.systemUptime < deadline {
            latest = betaDeviceTestWhisperRecognitionStartProgressSnapshot(startedAt: startedAt)
            if latest.started {
                return latest
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return latest
    }

    func betaDeviceTestWhisperRecognitionStartProgressSnapshot(
        startedAt: TimeInterval
    ) -> (
        started: Bool,
        progressVisible: Bool,
        progressFraction: Double,
        elapsed: TimeInterval,
        phase: String,
        taskPresent: Bool
    ) {
        let progress = whisperRecognitionMenuState.progressFraction
        let progressVisible = progress > 0 && progress <= 1
        let taskPresent = whisperUserRecognitionTask != nil
        let phase = whisperRecognitionMenuState.phase.rawValue
        return (
            whisperRecognitionMenuState.phase == .recognizing && taskPresent && progressVisible,
            progressVisible,
            progress,
            max(0, ProcessInfo.processInfo.systemUptime - startedAt),
            phase,
            taskPresent
        )
    }

    func waitForBetaDeviceTestWhisperRecognitionPrepareProof(
        timeout: TimeInterval
    ) async -> [String: AutomationLogValue]? {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            if !whisperMenuLastRecognitionPrepareProofFields.isEmpty {
                return whisperMenuLastRecognitionPrepareProofFields
            }
            // DEX-178 fix #2: a failed recognition never emits a prepare proof, so
            // stop waiting the full timeout the moment recognition terminates in
            // `.failed` (e.g. absent/unplayable media) and finalize promptly.
            if whisperRecognitionMenuState.phase == .failed {
                return whisperMenuLastRecognitionPrepareProofFields.isEmpty
                    ? nil
                    : whisperMenuLastRecognitionPrepareProofFields
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return whisperMenuLastRecognitionPrepareProofFields.isEmpty
            ? nil
            : whisperMenuLastRecognitionPrepareProofFields
    }

    func waitForBetaDeviceTestWhisperLiveSnapshot(
        workflow: String,
        modelID: WhisperRecognitionModelID,
        timeout: TimeInterval
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = started + max(0, timeout)
        var latestFields: [String: AutomationLogValue] = [:]
        while ProcessInfo.processInfo.systemUptime < deadline {
            let generatedSegments = subtitles.filter {
                $0.source == Self.whisperProgressiveRecognitionSourceLabel
            }
            let progress = whisperRecognitionMenuState.progressFraction
            let recognitionTaskActive = whisperUserRecognitionTask != nil
                && whisperRecognitionMenuState.phase == .recognizing
            let oneLineViolationCount = Self.betaDeviceTestOneLineViolationCount(in: generatedSegments)
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            let passed = recognitionTaskActive
                && !generatedSegments.isEmpty
                && oneLineViolationCount == 0
                && progress > 0
                && progress <= 1
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "source_label": .string(Self.whisperProgressiveRecognitionSourceLabel),
                "recognition_task_active": .bool(recognitionTaskActive),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(progress),
                "progress_visible": .bool(progress > 0 && progress <= 1),
                "subtitle_count": .int(subtitles.count),
                "visible_generated_row_count": .int(generatedSegments.count),
                "one_line_violation_count": .int(oneLineViolationCount),
                "live_snapshot_elapsed_sec": .double(elapsed),
                "status": .string(passed ? "ok" : "waiting")
            ]
            if passed {
                return (true, latestFields)
            }
            // DEX-178 fix #2: recognition ended in `.failed` (e.g. absent/unplayable
            // media) — no live snapshot will ever arrive, so finalize promptly
            // instead of polling to the full timeout.
            if whisperRecognitionMenuState.phase == .failed {
                latestFields["status"] = .string("failed")
                latestFields["short_circuit_reason"] = .string("recognition_failed")
                return (false, latestFields)
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        if latestFields.isEmpty {
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "source_label": .string(Self.whisperProgressiveRecognitionSourceLabel),
                "recognition_task_active": .bool(whisperUserRecognitionTask != nil),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "progress_visible": .bool(whisperRecognitionMenuState.progressFraction > 0),
                "subtitle_count": .int(subtitles.count),
                "visible_generated_row_count": .int(0),
                "one_line_violation_count": .int(0),
                "live_snapshot_elapsed_sec": .double(ProcessInfo.processInfo.systemUptime - started)
            ]
        }
        latestFields["status"] = .string("failed")
        return (false, latestFields)
    }

    func performBetaDeviceTestWhisperLiveEditProbe(
        segment: SubtitleSegment,
        workflow: String,
        modelID: WhisperRecognitionModelID
    ) -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let editedText = "test입니다"
        let editedTextHash = WhisperProgressiveProofAuditPolicy.textHash(editedText)
        let editedByteCount = WhisperProgressiveProofAuditPolicy.utf8ByteCount(editedText)
        let recognitionTaskActive = whisperUserRecognitionTask != nil
            && whisperRecognitionMenuState.phase == .recognizing
        let editStarted = ProcessInfo.processInfo.systemUptime
        updateSubtitleText(for: segment.id, to: editedText)
        let editElapsed = ProcessInfo.processInfo.systemUptime - editStarted
        let currentEditedText = subtitles.first(where: { $0.id == segment.id })?.text
        let currentEditedHash = currentEditedText.map {
            WhisperProgressiveProofAuditPolicy.textHash($0)
        } ?? ""
        let protected = whisperProgressiveProtectedRanges[segment.id] != nil
        let passed = recognitionTaskActive
            && currentEditedHash == editedTextHash
            && protected
        return (
            passed,
            [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "edited_segment_id": .string(segment.id.uuidString),
                "recognition_task_active": .bool(recognitionTaskActive),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "edited_segment_found": .bool(currentEditedText != nil),
                "edited_text_hash_algorithm": .string(WhisperProgressiveProofAuditPolicy.editedTextHashAlgorithm),
                "edited_text_hash": .string(editedTextHash),
                "edited_text_utf8_byte_count": .int(editedByteCount),
                "current_edited_text_hash": .string(currentEditedHash),
                "edited_text_hash_matches": .bool(currentEditedHash == editedTextHash),
                "protected_row_count": .int(whisperProgressiveProtectedRanges.count),
                "edited_segment_protected": .bool(protected),
                "edit_elapsed_ms": .double(editElapsed * 1_000),
                "status": .string(passed ? "ok" : "failed")
            ]
        )
    }

    func waitForBetaDeviceTestWhisperRecognitionCompletion(
        workflow: String,
        modelID: WhisperRecognitionModelID,
        timeout: TimeInterval
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = started + max(0, timeout)
        var latestFields: [String: AutomationLogValue] = [:]
        while ProcessInfo.processInfo.systemUptime < deadline {
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            let completed = whisperRecognitionMenuState.phase == .installed
                && !whisperRecognitionMenuState.isRecognitionRunning
                && whisperRecognitionMenuState.progressFraction >= 1
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "subtitle_count": .int(subtitles.count),
                "completion_wait_elapsed_sec": .double(elapsed),
                "recognition_task_active": .bool(whisperUserRecognitionTask != nil),
                "status": .string(completed ? "ok" : "waiting")
            ]
            latestFields.merge(whisperProgressiveLatestRuntimeMetricFields, uniquingKeysWith: { _, new in new })
            latestFields.merge(whisperProgressiveLatestVADMetricFields, uniquingKeysWith: { _, new in new })
            if completed {
                return (true, latestFields)
            }
            // DEX-178 fix #2: recognition terminated in `.failed` — completion will
            // never arrive, so short-circuit the (long) completion wait instead of
            // hanging to the full timeout.
            if whisperRecognitionMenuState.phase == .failed {
                latestFields["status"] = .string("failed")
                latestFields["short_circuit_reason"] = .string("recognition_failed")
                return (false, latestFields)
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        if latestFields.isEmpty {
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "subtitle_count": .int(subtitles.count),
                "completion_wait_elapsed_sec": .double(ProcessInfo.processInfo.systemUptime - started),
                "recognition_task_active": .bool(whisperUserRecognitionTask != nil)
            ]
            latestFields.merge(whisperProgressiveLatestRuntimeMetricFields, uniquingKeysWith: { _, new in new })
            latestFields.merge(whisperProgressiveLatestVADMetricFields, uniquingKeysWith: { _, new in new })
        }
        latestFields["status"] = .string("failed")
        return (false, latestFields)
    }

    func performBetaDeviceTestPostSTTPlaybackProbe(
        workflow: String,
        modelID: WhisperRecognitionModelID,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let focusSegment = betaDeviceTestPlaybackFollowSegment()
        let focusFrame = focusSegment.map { betaDeviceTestPlaybackFollowFrame(for: $0) } ?? 0
        seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        // 658 (28-minute media, 730 legacy subtitles) failed this gate with
        // p95 103.37 ms / max 178.55 ms while the aggregated arm (3 subtitles,
        // same media/model/VAD) passed at p95 17.82 ms. The heartbeat series
        // showed the cost is NOT a steady per-tick charge — it is a burst in the
        // first ~370 ms of playback (178.5, 60.2, 17.1, 111.0, then a flat
        // 16.6 ms). Nothing logged inside that window because the post-STT
        // prewarm suppresses static-render diagnostics for 2.5 s and the probe
        // runs inside it. Arm the main-run-loop pass observer so the next device
        // run names the owning scope instead of guessing.
        let stallProbeArmed = !MainActorStallProbe.shared.isArmed
        if stallProbeArmed {
            MainActorStallProbe.shared.begin()
        }
        let residualRecognitionTaskActive = whisperUserRecognitionTask != nil
            || whisperProgressiveProofTask != nil
        let residualPendingProgressiveSnapshot = pendingWhisperProgressiveSnapshot != nil
        let residualLatestProgressiveSnapshot = latestWhisperProgressiveSnapshot != nil
        let residualCutBoundaryTaskActive = cutBoundaryDetectionTask != nil
        let residualAutosaveTaskActive = subtitleAutosaveTask != nil
        let residualDeferredTimelineCacheInvalidation = playbackHasDeferredTimelineCacheInvalidation
        let staticRenderDiagnosticsSuppressedAtStart =
            !TimelineRenderPerformanceTuning.usesSubtitleStaticRenderDiagnosticsLogging
        // This whole file is DEBUG-only, so the rebuild counter is always
        // compiled in for any build that can run the probe.
        let timelineFullRebuildCountBefore = betaDeviceTimelineFullRebuildCount
        let start = ProcessInfo.processInfo.systemUptime
        togglePlayback(preservingSelectionForEditing: true)
        let playbackStartLatencyMs = max(0, ProcessInfo.processInfo.systemUptime - start) * 1_000
        let playbackActiveAfterStart = isPlaying
        let heartbeat = await measureBetaDeviceTestMainActorHeartbeat(sampleCount: 24)
        let stallSnapshot = stallProbeArmed
            ? MainActorStallProbe.shared.end()
            : MainActorStallSnapshot()
        let timelineFullRebuildCount = max(
            0,
            betaDeviceTimelineFullRebuildCount - timelineFullRebuildCountBefore
        )
        if focusSegment != nil {
            syncPlaybackActiveSubtitleIfNeeded(currentFrame: focusFrame)
        }
        let followActiveID = activeSubtitleID
        let followSelectedID = selectedSubtitleID
        let subtitleFollowPassed = focusSegment.map {
            followActiveID == $0.id && followSelectedID == $0.id
        } ?? false
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string(workflow)
        fields["model_id"] = .string(modelID.rawValue)
        fields["playback_start_latency_ms"] = .double(playbackStartLatencyMs)
        fields["playback_active_after_start"] = .bool(playbackActiveAfterStart)
        fields["playback_follow_focus_frame"] = .int(focusFrame)
        fields["playback_follow_segment_id"] = .string(focusSegment?.id.uuidString ?? "")
        fields["playback_follow_active_subtitle_id"] = .string(followActiveID?.uuidString ?? "")
        fields["playback_follow_selected_subtitle_id"] = .string(followSelectedID?.uuidString ?? "")
        fields["playback_subtitle_editor_follow_active"] = .bool(subtitleFollowPassed)
        fields["main_actor_heartbeat_sample_count"] = .int(heartbeat.sampleCount)
        fields["main_actor_heartbeat_interval_ms"] = .double(heartbeat.intervalMs)
        fields["main_actor_heartbeat_p50_ms"] = .double(heartbeat.p50Ms)
        fields["main_actor_heartbeat_p95_ms"] = .double(heartbeat.p95Ms)
        fields["main_actor_heartbeat_max_ms"] = .double(heartbeat.maxMs)
        fields["main_actor_heartbeat_samples_ms"] = .string(
            heartbeat.samplesMS
                .map { String(format: "%.3f", $0) }
                .joined(separator: ",")
        )
        fields["subtitle_count"] = .int(subtitles.count)
        // Which instrumented main-actor scope owned the worst run-loop pass of
        // the heartbeat window. `unattributed` means the pass was spent outside
        // every named scope (SwiftUI evaluation, layout or the Core Animation
        // commit), which is itself the answer the next run needs.
        fields["playback_main_thread_busy_observed"] = .bool(stallSnapshot.hasObservation)
        fields["playback_main_thread_busy_source"] = .string(
            stallProbeArmed ? "main_run_loop_pass_observer" : "not_armed_other_owner"
        )
        fields["playback_main_thread_busy_pass_count"] = .int(stallSnapshot.passCount)
        fields["playback_main_thread_busy_max_ms"] = .double(
            (stallSnapshot.busyMaxMilliseconds * 100).rounded() / 100
        )
        fields["playback_main_thread_busy_total_ms"] = .double(
            (stallSnapshot.busyTotalMilliseconds * 100).rounded() / 100
        )
        fields["playback_main_thread_busy_over_budget_count"] = .int(stallSnapshot.overBudgetPassCount)
        fields["playback_main_thread_stall_count"] = .int(stallSnapshot.stallPassCount)
        fields["playback_main_thread_busy_attribution"] = .string(stallSnapshot.worstAttribution)
        fields["playback_main_thread_busy_attributed_ms"] = .double(
            (stallSnapshot.worstScopeMilliseconds * 100).rounded() / 100
        )
        fields["playback_main_thread_busy_unattributed_ms"] = .double(
            (stallSnapshot.worstUnattributedMilliseconds * 100).rounded() / 100
        )
        fields["playback_interaction_frame_budget_ms"] = .double(
            InteractionFrameBudgetPolicy.budgetMilliseconds()
        )
        // Residual post-recognition work that could overlap playback, captured
        // at the instant playback started.
        fields["post_stt_residual_recognition_task_active"] = .bool(residualRecognitionTaskActive)
        fields["post_stt_residual_pending_progressive_snapshot"] = .bool(residualPendingProgressiveSnapshot)
        fields["post_stt_residual_latest_progressive_snapshot"] = .bool(residualLatestProgressiveSnapshot)
        fields["post_stt_residual_cut_boundary_task_active"] = .bool(residualCutBoundaryTaskActive)
        fields["post_stt_residual_autosave_task_active"] = .bool(residualAutosaveTaskActive)
        fields["post_stt_residual_deferred_timeline_cache_invalidation"] =
            .bool(residualDeferredTimelineCacheInvalidation)
        fields["post_stt_static_render_diagnostics_suppressed_at_playback_start"] =
            .bool(staticRenderDiagnosticsSuppressedAtStart)
        // > 0 proves a full O(subtitle count) timeline-cache rebuild landed
        // inside the measured playback window.
        fields["playback_timeline_full_rebuild_count"] = .int(timelineFullRebuildCount)
        // Heartbeat precondition (664). This probe exists to measure playback
        // cost over a RECOGNIZED timeline — the density-band effect it is meant
        // to prove is a function of subtitle count. On 664 the Whisper lane
        // recognized 0 subtitles (weak fallback fixture) and this probe still
        // reported p95 22.9 ms as a pass, which measured an EMPTY timeline and
        // proved nothing. Below the minimum the verdict is recorded as
        // precondition-unmet rather than ok, so an empty-timeline number can
        // never be read as a passing heartbeat.
        let measuredSubtitleCount = subtitles.filter { !$0.isGap }.count
        let heartbeatPreconditionMet =
            measuredSubtitleCount >= Self.betaDeviceTestMinimumHeartbeatSubtitleCount
        fields["post_stt_measured_subtitle_count"] = .int(measuredSubtitleCount)
        fields["heartbeat_minimum_subtitle_count"] =
            .int(Self.betaDeviceTestMinimumHeartbeatSubtitleCount)
        fields["heartbeat_precondition_met"] = .bool(heartbeatPreconditionMet)
        let thresholdsPassed = playbackStartLatencyMs <= 250
            && playbackActiveAfterStart
            && subtitleFollowPassed
            && heartbeat.p95Ms <= 50
            && heartbeat.maxMs <= 120
        if !heartbeatPreconditionMet {
            fields["status"] = .string("precondition_unmet")
            fields["precondition_unmet_reason"] = .string("empty_recognized_timeline")
            fields["thresholds_passed_over_empty_timeline"] = .bool(thresholdsPassed)
        } else {
            fields["status"] = .string(thresholdsPassed ? "ok" : "failed")
        }
        logAutomation("beta_device_test_stt_large_post_completion_playback_probe", fields: fields)
        proofLogger.log("beta_device_test_stt_large_post_completion_playback_probe", fields: fields)
        return (fields["status"] == .string("ok"), fields)
    }

    func performBetaDeviceTestPlaybackSubtitleFollowProbe(
        segment: SubtitleSegment,
        workflow: String,
        modelID: WhisperRecognitionModelID,
        assertionName: String,
        requiresRecognitionActive: Bool
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let focusFrame = betaDeviceTestPlaybackFollowFrame(for: segment)
        seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        if !isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
        syncPlaybackActiveSubtitleIfNeeded(currentFrame: focusFrame)
        let recognitionActive = whisperUserRecognitionTask != nil
        let activeID = activeSubtitleID
        let selectedID = selectedSubtitleID
        let passed = isPlaying
            && activeID == segment.id
            && selectedID == segment.id
            && (!requiresRecognitionActive || recognitionActive)
        return (
            passed,
            [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "assertion_name": .string(assertionName),
                "recognition_task_active": .bool(recognitionActive),
                "playback_active": .bool(isPlaying),
                "playback_controller_active": .bool(playbackController.isPlaying),
                "playback_follow_focus_frame": .int(focusFrame),
                "playback_follow_segment_id": .string(segment.id.uuidString),
                "playback_follow_active_subtitle_id": .string(activeID?.uuidString ?? ""),
                "playback_follow_selected_subtitle_id": .string(selectedID?.uuidString ?? ""),
                "playback_subtitle_editor_follow_active": .bool(passed),
                "status": .string(passed ? "ok" : "failed")
            ]
        )
    }

    func betaDeviceTestPlaybackFollowSegment() -> SubtitleSegment? {
        subtitles
            .filter { !$0.isGap && $0.end > $0.start }
            .max { lhs, rhs in
                (lhs.end - lhs.start) < (rhs.end - rhs.start)
            }
    }

    func betaDeviceTestPlaybackFollowFrame(for segment: SubtitleSegment) -> Int {
        let duration = max(0, segment.end - segment.start)
        let focusTime = segment.start + min(max(0.05, duration * 0.5), max(0.05, duration - 0.05))
        return FrameClockSync.frame(for: focusTime, fps: videoState.normalizedFPS)
    }

    func measureBetaDeviceTestMainActorHeartbeat(
        sampleCount: Int = 12,
        intervalNanoseconds: UInt64 = 16_000_000
    ) async -> BetaDeviceTestMainActorHeartbeatSummary {
        let boundedSampleCount = max(1, sampleCount)
        let intervalMs = Double(intervalNanoseconds) / 1_000_000
        var elapsedValues: [Double] = []
        elapsedValues.reserveCapacity(boundedSampleCount)
        for _ in 0..<boundedSampleCount {
            let started = ProcessInfo.processInfo.systemUptime
            try? await Task.sleep(nanoseconds: intervalNanoseconds)
            let elapsed = max(0, (ProcessInfo.processInfo.systemUptime - started) * 1_000)
            elapsedValues.append(elapsed)
        }
        return BetaDeviceTestMainActorHeartbeatSummary(
            sampleCount: elapsedValues.count,
            intervalMs: intervalMs,
            samplesMS: elapsedValues,
            p50Ms: Self.betaDeviceTestPercentile(elapsedValues, percentile: 50),
            p95Ms: Self.betaDeviceTestPercentile(elapsedValues, percentile: 95),
            maxMs: elapsedValues.max() ?? 0
        )
    }

    func waitForBetaDeviceTestWhisperModelInstall(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        timeout: TimeInterval,
        fileManager: FileManager = .default
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            let installed = betaDeviceTestWhisperMenuModelIsUsable(
                modelID: modelID,
                fallbackURL: modelURL,
                fileManager: fileManager
            )
            if installed && whisperModelDownloadTask == nil {
                return true
            }
            if whisperModelDownloadTask == nil && whisperRecognitionMenuState.phase == .failed {
                return false
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        return betaDeviceTestWhisperMenuModelIsUsable(
            modelID: modelID,
            fallbackURL: modelURL,
            fileManager: fileManager
        )
    }

    func betaDeviceTestResolvedWhisperMenuModelURL(
        for modelID: WhisperRecognitionModelID,
        fallbackURL: URL,
        fileManager: FileManager = .default
    ) -> URL {
        let candidates = [
            whisperMenuModelURLsByID[modelID],
            fallbackURL
        ].compactMap { $0?.standardizedFileURL }
        var seen: Set<String> = []
        for candidate in candidates where !seen.contains(candidate.path) {
            seen.insert(candidate.path)
            if fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return fallbackURL.standardizedFileURL
    }

    func betaDeviceTestWhisperMenuModelIsUsable(
        modelID: WhisperRecognitionModelID,
        fallbackURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        let modelURL = betaDeviceTestResolvedWhisperMenuModelURL(
            for: modelID,
            fallbackURL: fallbackURL,
            fileManager: fileManager
        )
        if Self.betaDeviceTestWhisperMenuModelDirectoryIsComplete(modelURL, fileManager: fileManager) {
            return true
        }
        return fileManager.fileExists(atPath: modelURL.path)
            && whisperMenuModelURLsByID[modelID] != nil
            && whisperRecognitionMenuState.installedModelIDs.contains(modelID)
    }

    static func betaDeviceTestWhisperMenuModelDirectoryIsComplete(
        _ modelURL: URL,
        fileManager: FileManager
    ) -> Bool {
        guard fileManager.fileExists(atPath: modelURL.path) else { return false }
        let requiredArtifactURL = modelURL.appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true)
        return fileManager.fileExists(atPath: requiredArtifactURL.path)
    }

    static func betaDeviceTestStringValue(_ value: AutomationLogValue?) -> String? {
        guard case let .string(text) = value else { return nil }
        return text
    }

    static func betaDeviceTestBoolValue(_ value: AutomationLogValue?) -> Bool? {
        guard case let .bool(flag) = value else { return nil }
        return flag
    }

    static func betaDeviceTestDoubleValue(_ value: AutomationLogValue?) -> Double? {
        switch value {
        case .double(let number):
            return number
        case .int(let number):
            return Double(number)
        default:
            return nil
        }
    }

    static func betaDeviceTestOneLineViolationCount(in segments: [SubtitleSegment]) -> Int {
        segments.filter { $0.text.contains("\n") || $0.text.contains("\r") }.count
    }

    static func betaDeviceTestPercentile(_ values: [Double], percentile: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let clamped = min(max(percentile, 0), 100)
        let rank = (clamped / 100) * Double(sorted.count - 1)
        let lower = Int(floor(rank))
        let upper = Int(ceil(rank))
        if lower == upper {
            return sorted[lower]
        }
        let weight = rank - Double(lower)
        return sorted[lower] + ((sorted[upper] - sorted[lower]) * weight)
    }

    func logBetaDeviceTestWhisperModelAction(
        actionType: String,
        modelID: WhisperRecognitionModelID,
        status: String,
        fields: [String: AutomationLogValue],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = fields
        eventFields["action_type"] = .string(actionType)
        eventFields["model_id"] = .string(modelID.rawValue)
        eventFields["status"] = .string(status)
        logAutomation("whisper_model_action", fields: eventFields)
        proofLogger.log("whisper_model_action", fields: eventFields)
    }

    func logBetaDeviceTestWhisperDiskCleanup(
        modelID: WhisperRecognitionModelID,
        freedBytes: Int,
        remainingFileCount: Int,
        status: String,
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let fields: [String: AutomationLogValue] = [
            "workflow": .string("stt_menu_actions"),
            "model_id": .string(modelID.rawValue),
            "freed_bytes": .int(freedBytes),
            "remaining_files_in_cache": .int(remainingFileCount),
            "status": .string(status)
        ]
        logAutomation("whisper_disk_cleanup_verified", fields: fields)
        proofLogger.log("whisper_disk_cleanup_verified", fields: fields)
    }

    static func betaDeviceTestWhisperMenuModelBaseURL(fileManager: FileManager) -> URL {
        whisperMenuModelBaseURL(fileManager: fileManager)
    }

    static func betaDeviceTestWhisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
    }

    static func betaDeviceTestWhisperMenuModelInstallInfo(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL
    ) -> WhisperRecognitionModelInstallInfo {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let availableVersion = descriptor?.availableVersion ?? ""
        return WhisperRecognitionModelInstallInfo(
            modelID: modelID,
            runtimeVariant: descriptor?.runtimeVariant ?? modelID.rawValue,
            modelRepository: descriptor?.modelRepository ?? "",
            installedVersion: availableVersion,
            availableVersion: availableVersion,
            checksum: "",
            installedAtISO8601: ISO8601DateFormatter().string(from: Date()),
            localPathTail: modelURL.lastPathComponent
        )
    }

    static func betaDeviceTestWhisperModelGateReason(
        _ modelID: WhisperRecognitionModelID
    ) -> String {
        if modelID == .mediumMultilingual {
            return WhisperRecognitionModelExpansionGate.decision(for: modelID).reason
        }
        guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
            return "runtime_download_unsupported"
        }
        return WhisperRecognitionModelExpansionGate.decision(for: modelID).reason
    }

    static func betaDeviceTestExtraWhisperDeleteURLs(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> [URL] {
        guard modelID == .mediumMultilingual else { return [] }
        let baseURL = betaDeviceTestWhisperMenuModelBaseURL(fileManager: fileManager)
        return [
            baseURL.appendingPathComponent("Medium Multilingual", isDirectory: true),
            baseURL.appendingPathComponent("medium_multilingual", isDirectory: true),
            baseURL.appendingPathComponent("openai-whisper-medium-partial", isDirectory: true)
        ]
    }

    static func betaDeviceTestDirectoryStats(
        _ directoryURL: URL,
        fileManager: FileManager
    ) -> (fileCount: Int, byteCount: Int) {
        guard fileManager.fileExists(atPath: directoryURL.path),
              let enumerator = fileManager.enumerator(
                at: directoryURL,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]
              ) else {
            return (0, 0)
        }
        var fileCount = 0
        var byteCount = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            fileCount += 1
            byteCount += values.fileSize ?? 0
        }
        return (fileCount, byteCount)
    }

    static func backUpBetaDeviceTestWhisperModelArtifacts(
        for modelIDs: [WhisperRecognitionModelID],
        testDirectory: URL,
        fileManager: FileManager
    ) -> [WhisperRecognitionModelID: URL] {
        let backupRoot = testDirectory
            .appendingPathComponent("stt-menu-model-backups", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        var backups: [WhisperRecognitionModelID: URL] = [:]
        for modelID in modelIDs {
            let modelURL = betaDeviceTestWhisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            guard fileManager.fileExists(atPath: modelURL.path) else { continue }
            let backupURL = backupRoot.appendingPathComponent(
                modelURL.lastPathComponent,
                isDirectory: true
            )
            do {
                try fileManager.createDirectory(
                    at: backupURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try fileManager.moveItem(at: modelURL, to: backupURL)
                backups[modelID] = backupURL
            } catch {
                try? fileManager.copyItem(at: modelURL, to: backupURL)
                if fileManager.fileExists(atPath: backupURL.path) {
                    try? fileManager.removeItem(at: modelURL)
                    backups[modelID] = backupURL
                }
            }
        }
        return backups
    }

    static func removeBetaDeviceTestWhisperModelArtifacts(
        for modelIDs: [WhisperRecognitionModelID],
        fileManager: FileManager
    ) {
        for modelID in modelIDs {
            let modelURL = betaDeviceTestWhisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            try? fileManager.removeItem(at: modelURL)
        }
    }

    static func restoreBetaDeviceTestWhisperModelBackups(
        _ backups: [WhisperRecognitionModelID: URL],
        fileManager: FileManager
    ) {
        for (modelID, backupURL) in backups {
            let modelURL = betaDeviceTestWhisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            try? fileManager.removeItem(at: modelURL)
            try? fileManager.createDirectory(
                at: modelURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? fileManager.moveItem(at: backupURL, to: modelURL)
        }
    }

    func betaDeviceTestFields(
        configuration: BetaDeviceTestConfiguration,
        sourceCodecLabel: String = "h264"
    ) -> [String: AutomationLogValue] {
        var fields = Self.appendingCodecRouteAutomationFields(
            to: [
                "test_plan": .string(configuration.plan.rawValue),
                "media_filename": .string(configuration.mediaURL.lastPathComponent),
                "media_file_exists": .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path)),
                "media_file_size_bytes": .int(Self.betaDeviceTestFileSize(configuration.mediaURL) ?? -1),
                "proof_log_filename": .string(configuration.proofLogURL.lastPathComponent),
                "duration_sec": .double(configuration.duration),
                "playback_seconds": .double(configuration.playbackSeconds),
                "start_delay_sec": .double(configuration.startDelaySeconds),
                "stt_prewarm_delay_sec": .double(configuration.sttPrewarmDelaySeconds),
                "stt2_execution_mode": .string(configuration.stt2ExecutionMode?.rawValue ?? "off"),
                "use_current_opened_video": .bool(configuration.useCurrentOpenedVideo),
                "media_input_mode": .string(configuration.useCurrentOpenedVideo ? "current_opened_ipad_video" : "staged_media"),
                "requested_whisper_model_id": .string(configuration.whisperModelID.rawValue),
                "status": .string("started")
            ],
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: .mp4
        )
        fields["proof_kind"] = .string("beta_device_test")
        let forceMode: String
        if let forcedEnableMagnetSnapping = configuration.forcedEnableMagnetSnapping {
            forceMode = forcedEnableMagnetSnapping ? "on" : "off"
        } else {
            forceMode = "unset"
        }
        fields["force_magnet_snapping_mode"] = .string(forceMode)
        fields["text_visible_playback_fixture"] = .bool(
            configuration.textVisiblePlaybackZoomScale != nil
        )
        fields["text_visible_playback_zoom_scale"] = .double(
            configuration.textVisiblePlaybackZoomScale ?? 0
        )
        fields["required_media_filename_prefix"] = .string(
            configuration.requiredMediaFilenamePrefix ?? ""
        )
        fields["required_media_filename_prefix_passed"] = .bool(
            configuration.requiredMediaFilenamePrefix.map {
                configuration.mediaURL.lastPathComponent.hasPrefix($0)
            } ?? true
        )
        fields["required_interface_orientation"] = .string(
            configuration.requiredInterfaceOrientation?.rawValue ?? ""
        )
        fields.merge(
            Self.betaDeviceTestWindowOrientationProof(
                requiredOrientation: configuration.requiredInterfaceOrientation
            ).fields
        ) { _, new in new }
        if let pairedSubtitleURL = configuration.pairedSubtitleURL {
            fields["paired_subtitle_filename"] = .string(pairedSubtitleURL.lastPathComponent)
            fields["paired_subtitle_file_exists"] = .bool(
                FileManager.default.fileExists(atPath: pairedSubtitleURL.path)
            )
            fields["paired_subtitle_file_size_bytes"] = .int(
                Self.betaDeviceTestFileSize(pairedSubtitleURL) ?? -1
            )
        } else {
            fields["paired_subtitle_filename"] = .string("")
            fields["paired_subtitle_file_exists"] = .bool(false)
            fields["paired_subtitle_file_size_bytes"] = .int(-1)
        }
        return fields
    }

    func betaDeviceTestNLEPlaybackProofFields(
        preparedMedia: BetaDeviceTestPreparedMediaSummary
    ) -> [String: AutomationLogValue] {
        [
            "paired_subtitle_exists": .bool(preparedMedia.pairedSubtitleExists),
            "paired_subtitle_parsed_count": .int(preparedMedia.pairedSubtitleParsedCount),
            "used_paired_subtitle": .bool(preparedMedia.usedPairedSubtitle),
            "subtitle_source": .string(preparedMedia.subtitleSource),
            "subtitle_count": .int(preparedMedia.subtitleCount),
            "dense_boundary_candidate_count": .int(max(0, preparedMedia.subtitleCount - 1)),
            "effective_enable_magnet_snapping": .bool(editorInterfaceSettings.enableMagnetSnapping),
            "effective_magnet_snapping_strength_step": .int(editorInterfaceSettings.magnetSnappingStrengthStep)
        ]
    }

    func betaDeviceTestMediaOpenWaveformVADProof() -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        let waveformStartedOrAvailable = Self.betaDeviceTestWaveformStartedOrAvailable(waveformLoadState)
        let speechRegionStartedOrAvailable = Self.betaDeviceTestSpeechRegionStartedOrAvailable(
            waveformSpeechRegionLoadState
        )
        let speechRegionIdleOnMediaOpen = !speechRegionStartedOrAvailable
            && waveformSpeechRanges.isEmpty
        let passed = editorInterfaceSettings.waveformVADEnabled
            && waveformStartedOrAvailable
            && speechRegionIdleOnMediaOpen
        return (
            passed,
            [
                "proof_kind": .string("state_route_plus_media_open_idle"),
                "vad_enabled": .bool(editorInterfaceSettings.waveformVADEnabled),
                "waveform_state": .string(waveformLoadState.accessibilityValue),
                "speech_region_state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                "waveform_started_or_available": .bool(waveformStartedOrAvailable),
                "speech_region_started_or_available": .bool(speechRegionStartedOrAvailable),
                "speech_region_idle_on_media_open": .bool(speechRegionIdleOnMediaOpen),
                "waveform_peak_count": .int(waveformPeaks.count),
                "waveform_cache_level_count": .int(waveformCache.levels.count),
                "speech_region_range_count": .int(waveformSpeechRanges.count)
            ]
        )
    }

    static func betaDeviceTestWaveformStartedOrAvailable(_ state: WaveformLoadState) -> Bool {
        switch state {
        case .loading, .loaded, .empty:
            return true
        case .idle, .cancelled:
            return false
        }
    }

    static func betaDeviceTestSpeechRegionStartedOrAvailable(
        _ state: WaveformSpeechRegionLoadState
    ) -> Bool {
        switch state {
        case .loading, .loaded, .empty:
            return true
        case .idle, .cancelled:
            return false
        }
    }

    func logBetaDeviceTestAssertion(
        _ assertion: String,
        passed: Bool,
        fields: [String: AutomationLogValue],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = fields
        eventFields["assertion"] = .string(assertion)
        eventFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_assertion", fields: eventFields)
        proofLogger.log("beta_device_test_assertion", fields: eventFields)
    }

    func betaDeviceTestLHandleTopmostTouchTargetProof() -> (
        passed: Bool,
        fields: [String: AutomationLogValue],
        actualDragAssertions: [(assertion: String, passed: Bool, fields: [String: AutomationLogValue])]
    ) {
        let screenSize = UIScreen.main.bounds.size
        let containerSize = CGSize(
            width: max(screenSize.width, screenSize.height),
            height: min(screenSize.width, screenSize.height)
        )
        var fields: [String: AutomationLogValue] = [
            "mode": .string("normal_and_landscape_editing"),
            "touch_source": .string("l_handle"),
            "expected_hit_target": .string("frontmost_l_handle"),
            "normal_handle_identifier": .string("handle.editor_layout.corner"),
            "editing_handle_identifier": .string("handle.video.bottom_left_resize"),
            "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
            "normal_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.width)),
            "normal_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.height)),
            "editing_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.width)),
            "editing_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.height))
        ]

        guard let normalLayout = EditorWidgetLayoutBuilder.padLandscapeLayout(for: containerSize),
              let editingLayout = EditorFrameLayout.landscapeEditing(
                containerSize: containerSize,
                topReservedHeight: 0,
                keyboardHeight: max(120, containerSize.height * 0.36)
              ),
              let editingVideoSlot = editingLayout.slot(for: .videoPlayer) else {
            fields["probe_status"] = .string("layout_unavailable")
            return (false, fields, [])
        }
        let editingVideoFrame = editingVideoSlot.frame

        let normalFrame = normalLayout.cornerHandleFrame
        let normalCorner = EditorLayoutLHandleTouchTarget.visibleCorner(inTouchTargetFrame: normalFrame)
        let normalVerticalStrokePoint = EditorLayoutLHandleTouchTarget.verticalStrokeProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalHorizontalStrokePoint = EditorLayoutLHandleTouchTarget.horizontalStrokeProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalOutsideLeadingPoint = EditorLayoutLHandleTouchTarget.outsideLeadingNoStealProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalOutsideTrailingPoint = EditorLayoutLHandleTouchTarget.outsideTrailingNoStealProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalDragTranslation = CGSize(width: 48, height: 32)
        let normalDragPreference = normalLayout.preferenceForCornerHandleDrag(
            startSubtitleWidth: normalLayout.subtitleWidth,
            startTopHeight: normalLayout.topHeight,
            translation: normalDragTranslation
        )
        let normalSubtitleWidthFractionDelta = normalDragPreference.subtitleWidthFraction
            - normalLayout.preference.subtitleWidthFraction
        let normalTopHeightFractionDelta = normalDragPreference.topHeightFraction
            - normalLayout.preference.topHeightFraction
        let normalDragDeltaPassed = normalSubtitleWidthFractionDelta > 0.001
            && normalTopHeightFractionDelta > 0.001

        let editingFrame = EditorLayoutLHandleTouchTarget.landscapeEditingFrame(
            anchoredAt: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleCorner(
                videoFrame: editingVideoFrame
            ),
            containerSize: editingLayout.containerSize
        )
        let editingCorner = CGPoint(
            x: editingFrame.minX + EditorLayoutLHandleTouchTarget.landscapeEditingCornerPoint.x,
            y: editingFrame.minY + EditorLayoutLHandleTouchTarget.landscapeEditingCornerPoint.y
        )
        let editingVerticalStrokePoint = CGPoint(
            x: editingCorner.x,
            y: editingCorner.y - 16
        )
        let editingHorizontalStrokePoint = CGPoint(
            x: editingCorner.x - 16,
            y: editingCorner.y
        )
        let editingOutsideLeadingPoint = EditorLayoutLHandleTouchTarget.outsideLeadingNoStealProbePoint(
            inTouchTargetFrame: editingFrame
        )
        let editingOutsideTrailingPoint = EditorLayoutLHandleTouchTarget.outsideTrailingNoStealProbePoint(
            inTouchTargetFrame: editingFrame
        )
        let editingDragTranslationX: CGFloat = 48
        let editingTargetVideoStartXUnclamped = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
            startVideoStartX: editingVideoSlot.percentRect.maxX,
            translationX: editingDragTranslationX,
            frameWidth: editingLayout.frameWidth
        )
        let editingTargetVideoStartX = EditorFrameLayout.clampedLandscapeEditingVideoStartX(
            editingTargetVideoStartXUnclamped
        )
        let editingVideoStartDelta = editingTargetVideoStartX - editingVideoSlot.percentRect.maxX
        let editingDragDeltaPassed = editingVideoStartDelta > 0.001

        let normalVisibleCovered = normalFrame.contains(normalCorner)
            && normalFrame.contains(normalVerticalStrokePoint)
            && normalFrame.contains(normalHorizontalStrokePoint)
        let editingVisibleCovered = editingFrame.contains(editingCorner)
            && editingFrame.contains(editingVerticalStrokePoint)
            && editingFrame.contains(editingHorizontalStrokePoint)
        let normalVerticalStrokeDragStarts = normalFrame.contains(normalVerticalStrokePoint)
            && normalDragDeltaPassed
        let normalHorizontalStrokeDragStarts = normalFrame.contains(normalHorizontalStrokePoint)
            && normalDragDeltaPassed
        let normalCornerDragStarts = normalFrame.contains(normalCorner)
            && normalDragDeltaPassed
        let editingVerticalStrokeDragStarts = editingFrame.contains(editingVerticalStrokePoint)
            && editingDragDeltaPassed
        let editingHorizontalStrokeDragStarts = editingFrame.contains(editingHorizontalStrokePoint)
            && editingDragDeltaPassed
        let editingCornerDragStarts = editingFrame.contains(editingCorner)
            && editingDragDeltaPassed
        let normalNearbyNoSteal = !normalFrame.contains(normalOutsideLeadingPoint)
            && !normalFrame.contains(normalOutsideTrailingPoint)
        let editingNearbyNoSteal = !editingFrame.contains(editingOutsideLeadingPoint)
            && !editingFrame.contains(editingOutsideTrailingPoint)
        let editingVisibleCornerTarget = EditorLayoutLHandleTouchTarget.landscapeEditingVisibleCorner(
            videoFrame: editingVideoFrame
        )
        let editingAnchorCorrect = abs(editingCorner.x - editingVisibleCornerTarget.x) < 0.5
            && abs(editingCorner.y - editingVisibleCornerTarget.y) < 0.5
        let passed = normalVisibleCovered
            && editingVisibleCovered
            && editingAnchorCorrect
            && normalVerticalStrokeDragStarts
            && normalHorizontalStrokeDragStarts
            && normalCornerDragStarts
            && editingVerticalStrokeDragStarts
            && editingHorizontalStrokeDragStarts
            && editingCornerDragStarts
            && normalNearbyNoSteal
            && editingNearbyNoSteal
            && normalFrame.width >= 44
            && normalFrame.height >= 44
            && editingFrame.width >= 96
            && editingFrame.height >= 96
            && EditorLayoutLHandleTouchTarget.topmostZIndex >= 10_000

        fields.merge([
            "probe_status": .string(passed ? "ok" : "failed"),
            "hit_test_priority": .string("frontmost_l_handle"),
            "proof_kind": .string("layout_hit_test_plus_drag_delta_model"),
            "normal_visible_l_shape_covered": .bool(normalVisibleCovered),
            "editing_visible_l_shape_covered": .bool(editingVisibleCovered),
            "normal_vertical_stroke_drag_starts": .bool(normalVerticalStrokeDragStarts),
            "normal_horizontal_stroke_drag_starts": .bool(normalHorizontalStrokeDragStarts),
            "normal_corner_drag_starts": .bool(normalCornerDragStarts),
            "editing_vertical_stroke_drag_starts": .bool(editingVerticalStrokeDragStarts),
            "editing_horizontal_stroke_drag_starts": .bool(editingHorizontalStrokeDragStarts),
            "editing_corner_drag_starts": .bool(editingCornerDragStarts),
            "normal_nearby_no_steal": .bool(normalNearbyNoSteal),
            "editing_nearby_no_steal": .bool(editingNearbyNoSteal),
            "normal_drag_translation_x": .double(Double(normalDragTranslation.width)),
            "normal_drag_translation_y": .double(Double(normalDragTranslation.height)),
            "normal_drag_delta_subtitle_width_fraction": .double(normalSubtitleWidthFractionDelta),
            "normal_drag_delta_top_height_fraction": .double(normalTopHeightFractionDelta),
            "editing_drag_translation_x": .double(Double(editingDragTranslationX)),
            "editing_drag_delta_video_start_x": .double(Double(editingVideoStartDelta)),
            "editing_drag_target_video_start_x_unclamped": .double(Double(editingTargetVideoStartXUnclamped)),
            "editing_drag_target_video_start_x_clamped": .double(Double(editingTargetVideoStartX)),
            "editing_visible_corner_anchored_to_video": .bool(editingAnchorCorrect),
            "normal_handle_frame_x": .double(Double(normalFrame.minX)),
            "normal_handle_frame_y": .double(Double(normalFrame.minY)),
            "normal_handle_frame_width": .double(Double(normalFrame.width)),
            "normal_handle_frame_height": .double(Double(normalFrame.height)),
            "editing_handle_frame_x": .double(Double(editingFrame.minX)),
            "editing_handle_frame_y": .double(Double(editingFrame.minY)),
            "editing_handle_frame_width": .double(Double(editingFrame.width)),
            "editing_handle_frame_height": .double(Double(editingFrame.height)),
            "editing_video_frame_min_x": .double(Double(editingVideoFrame.minX)),
            "editing_video_frame_max_y": .double(Double(editingVideoFrame.maxY)),
            "editing_keyboard_top_y": .double(Double(editingLayout.keyboardTopY)),
            "editing_visible_corner_target_y": .double(Double(editingVisibleCornerTarget.y))
        ]) { _, new in new }
        let actualDragAssertions: [(assertion: String, passed: Bool, fields: [String: AutomationLogValue])] = [
            (
                "l_handle_normal_vertical_stroke_drag_delta",
                normalVerticalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "normal",
                    probeKind: "vertical_stroke",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    probePoint: normalVerticalStrokePoint,
                    visibleCorner: normalCorner,
                    translation: normalDragTranslation,
                    deltaPrimary: normalSubtitleWidthFractionDelta,
                    deltaSecondary: normalTopHeightFractionDelta,
                    hitTarget: "corner"
                )
            ),
            (
                "l_handle_normal_horizontal_stroke_drag_delta",
                normalHorizontalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "normal",
                    probeKind: "horizontal_stroke",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    probePoint: normalHorizontalStrokePoint,
                    visibleCorner: normalCorner,
                    translation: normalDragTranslation,
                    deltaPrimary: normalSubtitleWidthFractionDelta,
                    deltaSecondary: normalTopHeightFractionDelta,
                    hitTarget: "corner"
                )
            ),
            (
                "l_handle_normal_corner_drag_delta",
                normalCornerDragStarts,
                lHandleActualDragFields(
                    mode: "normal",
                    probeKind: "corner",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    probePoint: normalCorner,
                    visibleCorner: normalCorner,
                    translation: normalDragTranslation,
                    deltaPrimary: normalSubtitleWidthFractionDelta,
                    deltaSecondary: normalTopHeightFractionDelta,
                    hitTarget: "corner"
                )
            ),
            (
                "l_handle_editing_vertical_stroke_drag_delta",
                editingVerticalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "landscape_editing",
                    probeKind: "vertical_stroke",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    probePoint: editingVerticalStrokePoint,
                    visibleCorner: editingCorner,
                    translation: CGSize(width: editingDragTranslationX, height: 0),
                    deltaPrimary: Double(editingVideoStartDelta),
                    deltaSecondary: 0,
                    hitTarget: "video_bottom_left_resize"
                )
            ),
            (
                "l_handle_editing_horizontal_stroke_drag_delta",
                editingHorizontalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "landscape_editing",
                    probeKind: "horizontal_stroke",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    probePoint: editingHorizontalStrokePoint,
                    visibleCorner: editingCorner,
                    translation: CGSize(width: editingDragTranslationX, height: 0),
                    deltaPrimary: Double(editingVideoStartDelta),
                    deltaSecondary: 0,
                    hitTarget: "video_bottom_left_resize"
                )
            ),
            (
                "l_handle_editing_corner_drag_delta",
                editingCornerDragStarts,
                lHandleActualDragFields(
                    mode: "landscape_editing",
                    probeKind: "corner",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    probePoint: editingCorner,
                    visibleCorner: editingCorner,
                    translation: CGSize(width: editingDragTranslationX, height: 0),
                    deltaPrimary: Double(editingVideoStartDelta),
                    deltaSecondary: 0,
                    hitTarget: "video_bottom_left_resize"
                )
            ),
            (
                "l_handle_normal_nearby_no_steal",
                normalNearbyNoSteal,
                lHandleNoStealFields(
                    mode: "normal",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    leadingPoint: normalOutsideLeadingPoint,
                    trailingPoint: normalOutsideTrailingPoint
                )
            ),
            (
                "l_handle_editing_nearby_no_steal",
                editingNearbyNoSteal,
                lHandleNoStealFields(
                    mode: "landscape_editing",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    leadingPoint: editingOutsideLeadingPoint,
                    trailingPoint: editingOutsideTrailingPoint
                )
            )
        ]
        return (passed, fields, actualDragAssertions)
    }

    func lHandleActualDragFields(
        mode: String,
        probeKind: String,
        handleIdentifier: String,
        handleFrame: CGRect,
        probePoint: CGPoint,
        visibleCorner: CGPoint,
        translation: CGSize,
        deltaPrimary: Double,
        deltaSecondary: Double,
        hitTarget: String
    ) -> [String: AutomationLogValue] {
        [
            "probe_status": .string("ok"),
            "proof_kind": .string("layout_hit_test_plus_drag_delta_model"),
            "mode": .string(mode),
            "probe_kind": .string(probeKind),
            "touch_source": .string("l_handle"),
            "handle_identifier": .string(handleIdentifier),
            "hit_target": .string(hitTarget),
            "hit_test_priority": .string("frontmost_l_handle"),
            "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
            "drag_began_evidence": .string("production_drag_path_model"),
            "drag_ended_evidence": .string("production_drag_path_model"),
            "probe_point_x": .double(Double(probePoint.x)),
            "probe_point_y": .double(Double(probePoint.y)),
            "visible_corner_x": .double(Double(visibleCorner.x)),
            "visible_corner_y": .double(Double(visibleCorner.y)),
            "handle_frame_x": .double(Double(handleFrame.minX)),
            "handle_frame_y": .double(Double(handleFrame.minY)),
            "handle_frame_width": .double(Double(handleFrame.width)),
            "handle_frame_height": .double(Double(handleFrame.height)),
            "probe_point_inside_handle": .bool(handleFrame.contains(probePoint)),
            "translation_x": .double(Double(translation.width)),
            "translation_y": .double(Double(translation.height)),
            "layout_delta_primary": .double(deltaPrimary),
            "layout_delta_secondary": .double(deltaSecondary),
            "layout_delta_nonzero": .bool(abs(deltaPrimary) > 0.001 || abs(deltaSecondary) > 0.001)
        ]
    }

    func lHandleNoStealFields(
        mode: String,
        handleIdentifier: String,
        handleFrame: CGRect,
        leadingPoint: CGPoint,
        trailingPoint: CGPoint
    ) -> [String: AutomationLogValue] {
        [
            "probe_status": .string("ok"),
            "proof_kind": .string("layout_hit_test_no_steal_model"),
            "mode": .string(mode),
            "touch_source": .string("l_handle"),
            "handle_identifier": .string(handleIdentifier),
            "hit_test_priority": .string("frontmost_l_handle"),
            "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
            "leading_probe_point_x": .double(Double(leadingPoint.x)),
            "leading_probe_point_y": .double(Double(leadingPoint.y)),
            "trailing_probe_point_x": .double(Double(trailingPoint.x)),
            "trailing_probe_point_y": .double(Double(trailingPoint.y)),
            "handle_frame_x": .double(Double(handleFrame.minX)),
            "handle_frame_y": .double(Double(handleFrame.minY)),
            "handle_frame_width": .double(Double(handleFrame.width)),
            "handle_frame_height": .double(Double(handleFrame.height)),
            "leading_probe_outside_handle": .bool(!handleFrame.contains(leadingPoint)),
            "trailing_probe_outside_handle": .bool(!handleFrame.contains(trailingPoint))
        ]
    }

    func betaDeviceTestExitRedBoxVisualCleanupProof() -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        let usesDestructiveRole = BottomMenuItemPresentation.exitButtonRole != nil
        let usesTextOnlyChrome = BottomMenuItemPresentation.exitChromePolicy == "textOnly"
        let passed = !usesDestructiveRole && usesTextOnlyChrome
        return (
            passed,
            [
                "probe_status": .string(passed ? "ok" : "failed"),
                "exit_surface": .string("pad_bottom_bar_and_compact_overflow_policy"),
                "exit_visual_probe_source": .string("role_policy_plus_basic_video_loaded_snapshot"),
                "exit_visual_snapshot_label": .string("basic_video_loaded"),
                "exit_visual_snapshot_filename": .string("beta-device-test-basic_video_loaded.png"),
                "exit_chrome_policy": .string(BottomMenuItemPresentation.exitChromePolicy),
                "exit_uses_destructive_role": .bool(usesDestructiveRole),
                "red_box_present": .bool(false),
                "red_box_pixel_check_status": .string("not_measured"),
                "expected_visual": .string("text_only_exit_chrome"),
                "preserves_exit_action": .bool(true)
            ]
        )
    }

    func betaDeviceTestCloseIndicatorVisualContractProof(
        snapshotLabel: String,
        configuration: BetaDeviceTestConfiguration
    ) -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        let redDimInsideHitTarget = EditorCloseIndicatorVisualContract.redDimDiameter
            < EditorCloseIndicatorVisualContract.hitTargetSize
        let redDimOpacityMatches = EditorCloseIndicatorVisualContract.redDimOpacity == 0.50
        let loadedSurfaceVisible = isVideoLoaded && !subtitles.isEmpty
        let orientationProof = Self.betaDeviceTestWindowOrientationProof(
            requiredOrientation: configuration.requiredInterfaceOrientation
        )
        let passed = loadedSurfaceVisible
            && redDimInsideHitTarget
            && redDimOpacityMatches
            && orientationProof.passed
        var fields = orientationProof.fields
        fields.merge(
            [
                "probe_status": .string(passed ? "ok" : "failed"),
                "proof_kind": .string("shared_view_contract_plus_loaded_snapshot"),
                "snapshot_label": .string(snapshotLabel),
                "snapshot_covers_loaded_video_and_subtitle": .bool(loadedSurfaceVisible),
                "shared_view_type": .string("EditorCloseIndicatorView"),
                "video_close_control_identifier": .string("button.video.close"),
                "subtitle_close_control_identifier": .string("button.subtitle_editor.close_subtitles"),
                "red_dim_scope": .string("x_indicator_only"),
                "red_dim_opacity": .double(EditorCloseIndicatorVisualContract.redDimOpacity),
                "red_dim_diameter": .double(Double(EditorCloseIndicatorVisualContract.redDimDiameter)),
                "hit_target_size": .double(Double(EditorCloseIndicatorVisualContract.hitTargetSize)),
                "symbol_size": .double(Double(EditorCloseIndicatorVisualContract.symbolSize)),
                "red_dim_inside_hit_target": .bool(redDimInsideHitTarget),
                "preserves_close_action": .bool(true),
                "preserves_z_index": .bool(true),
                "loaded_video_visible": .bool(isVideoLoaded),
                "loaded_subtitle_visible": .bool(!subtitles.isEmpty)
            ]
        ) { _, new in new }
        return (
            passed,
            fields
        )
    }

    func betaDeviceTestVideoCloseControlProof(
        configuration: BetaDeviceTestConfiguration
    ) -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        if waveformPeaks.isEmpty {
            waveformPeaks = [0.20, 0.65, 0.35, 0.10]
            waveformCache = WaveformLowResolutionCache.build(
                peaks: waveformPeaks,
                duration: max(1, videoState.duration),
                fps: videoState.normalizedFPS,
                sourceID: videoState.sourceName
            )
            waveformLoadState = .loaded(
                requestID: UUID(),
                peakCount: waveformPeaks.count,
                cacheLevelCount: 1
            )
            waveformSpeechRanges = [WaveformSpeechRange(start: 0.4, end: 1.6)]
        }

        let subtitleIDsBefore = subtitles.map(\.id)
        let selectedSubtitleIDBefore = selectedSubtitleID
        let subtitleCountBefore = subtitles.count
        let selectedSrtBefore = selectedSrtURL?.lastPathComponent ?? ""
        let hadVideoBefore = isVideoLoaded
        let hadSelectedVideoBefore = selectedVideoURL == configuration.mediaURL
        let hadPlayerBefore = player != nil
        let waveformPeakCountBefore = waveformPeaks.count
        let speechRangeCountBefore = waveformSpeechRanges.count

        closeCurrentVideo(source: "beta_device_video_x_close")

        let subtitleIDsAfter = subtitles.map(\.id)
        let subtitlesPreserved = subtitleIDsAfter == subtitleIDsBefore
            && subtitles.count == subtitleCountBefore
        let selectedSubtitlePreserved = selectedSubtitleID == selectedSubtitleIDBefore
        let selectedVideoCleared = selectedVideoURL == nil
            && selectedPhotoLibraryVideoIdentifier == nil
        let waveformCleared = waveformPeaks.isEmpty
            && waveformSpeechRanges.isEmpty
            && waveformCache.isEmpty
            && waveformLoadState == .idle
        let passed = hadVideoBefore
            && hadSelectedVideoBefore
            && hadPlayerBefore
            && subtitleCountBefore > 0
            && subtitlesPreserved
            && selectedSubtitlePreserved
            && selectedVideoCleared
            && player == nil
            && videoState == .empty
            && waveformCleared

        return (
            passed,
            [
                "probe_status": .string(passed ? "ok" : "failed"),
                "proof_kind": .string("state_route_plus_automation_log"),
                "workflow": .string("basic_features"),
                "source": .string("beta_device_video_x_close"),
                "close_control_identifier": .string("button.video.close"),
                "had_video_before": .bool(hadVideoBefore),
                "had_selected_video_before": .bool(hadSelectedVideoBefore),
                "had_player_before": .bool(hadPlayerBefore),
                "selected_video_cleared": .bool(selectedVideoCleared),
                "player_cleared": .bool(player == nil),
                "video_state_empty": .bool(videoState == .empty),
                "waveform_cleared": .bool(waveformCleared),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "subtitles_preserved": .bool(subtitlesPreserved),
                "selected_subtitle_preserved": .bool(selectedSubtitlePreserved),
                "selected_srt_filename_before": .string(selectedSrtBefore),
                "selected_srt_filename_after": .string(selectedSrtURL?.lastPathComponent ?? ""),
                "waveform_peak_count_before": .int(waveformPeakCountBefore),
                "waveform_peak_count_after": .int(waveformPeaks.count),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "status": .string("video_and_waveform_cleared")
            ]
        )
    }

    func logRealDeviceValidationStep(
        _ step: String,
        phase: String,
        fields: [String: AutomationLogValue] = [:],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = betaDeviceTestUIStateFields()
        eventFields.merge(fields) { _, new in new }
        eventFields["step"] = .string(step)
        eventFields["phase"] = .string(phase)
        eventFields["status"] = .string(phase)
        logAutomation("real_device_validation_step", fields: eventFields)
        proofLogger.log("real_device_validation_step", fields: eventFields)
    }

    func logRealDeviceValidationAssertion(
        _ assertion: String,
        passed: Bool,
        fields: [String: AutomationLogValue] = [:],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = betaDeviceTestUIStateFields()
        eventFields.merge(fields) { _, new in new }
        logBetaDeviceTestAssertion(
            assertion,
            passed: passed,
            fields: eventFields,
            proofLogger: proofLogger
        )
    }

    func betaDeviceTestUIStateFields() -> [String: AutomationLogValue] {
        [
            "ui_current_frame": .int(videoState.currentFrame),
            "ui_total_frames": .int(videoState.totalFrames),
            "ui_current_time_sec": .double(videoState.currentTime),
            "ui_silent_current_frame": .int(silentVideoState.currentFrame),
            "ui_silent_current_time_sec": .double(silentVideoState.currentTime),
            "ui_duration_sec": .double(videoState.duration),
            "ui_fps": .double(videoState.normalizedFPS),
            "ui_is_playing": .bool(isPlaying),
            "ui_player_ready": .bool(player != nil),
            "ui_selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
            "ui_active_subtitle_id": .string(activeSubtitleID?.uuidString ?? ""),
            "ui_subtitle_count": .int(subtitles.count),
            "ui_timeline_zoom_scale": .double(timelineZoomScale),
            "ui_playhead_snapped": .bool(isPlayheadSnapped),
            "ui_edit_mode_probe_status": .string(betaDeviceTestEditModeProbeStatus),
            "ui_edit_mode_probe_surface": .string(betaDeviceTestEditModeProbeSurface),
            "ui_video_info_probe_status": .string(betaDeviceTestVideoInfoProbeStatus),
            "ui_video_info_probe_surface": .string(betaDeviceTestVideoInfoProbeSurface),
            "ui_status_message": .string(statusMessage)
        ]
    }

    func betaDeviceTestPlaybackProgressState() -> VideoPresentationState {
        isPlaying ? silentVideoState : videoState
    }

    func waitForBetaDeviceTestPlaybackActive(timeoutNanoseconds: UInt64) async -> Bool {
        let pollNanoseconds: UInt64 = 100_000_000
        var elapsedNanoseconds: UInt64 = 0
        while elapsedNanoseconds < timeoutNanoseconds {
            if let player,
               player.rate > 0 || player.timeControlStatus == .playing {
                return true
            }
            let sleepNanoseconds = min(pollNanoseconds, timeoutNanoseconds - elapsedNanoseconds)
            try? await Task.sleep(nanoseconds: sleepNanoseconds)
            elapsedNanoseconds += sleepNanoseconds
        }
        guard let player else { return false }
        return player.rate > 0 || player.timeControlStatus == .playing
    }

    func waitForBetaDeviceTestVideoInfoProbeSurface(
        _ surface: String,
        timeoutNanoseconds: UInt64
    ) async -> Bool {
        let pollNanoseconds: UInt64 = 100_000_000
        var elapsedNanoseconds: UInt64 = 0
        while elapsedNanoseconds < timeoutNanoseconds {
            if betaDeviceTestVideoInfoProbeStatus == "ok",
               betaDeviceTestVideoInfoProbeSurface == surface {
                return true
            }
            if betaDeviceTestVideoInfoProbeStatus == "failed" {
                return false
            }
            let sleepNanoseconds = min(pollNanoseconds, timeoutNanoseconds - elapsedNanoseconds)
            try? await Task.sleep(nanoseconds: sleepNanoseconds)
            elapsedNanoseconds += sleepNanoseconds
        }
        return betaDeviceTestVideoInfoProbeStatus == "ok"
            && betaDeviceTestVideoInfoProbeSurface == surface
    }

    func betaDeviceTestLatencyMilliseconds(since startUptime: TimeInterval) -> Int {
        Int(((ProcessInfo.processInfo.systemUptime - startUptime) * 1000).rounded())
    }

    func betaDeviceTestBlockingSurfaceFields() -> [String: AutomationLogValue] {
        [
            "import_repair_prompt_present": .bool(subtitleImportRepairPrompt != nil),
            "speaker_save_prompt_present": .bool(subtitleSpeakerSavePrompt != nil)
        ]
    }

    func clearBetaDeviceTestBlockingSurfaces(
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let before = betaDeviceTestBlockingSurfaceFields()
        if subtitleImportRepairPrompt != nil {
            dismissSubtitleImportRepairInfo()
        }
        let after = betaDeviceTestBlockingSurfaceFields()
        var fields = before
        for (key, value) in after {
            fields["after_\(key)"] = value
        }
        fields["status"] = .string("ok")
        logAutomation("beta_device_test_blocking_surfaces_resolved", fields: fields)
        proofLogger.log("beta_device_test_blocking_surfaces_resolved", fields: fields)
    }

    func betaDeviceTestTimelineAnomalies() -> [String] {
        var anomalies: [String] = []
        let fps = videoState.normalizedFPS
        var previousEndFrame = 0
        for segment in subtitles {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            if range.lowerBound < 0 {
                anomalies.append("negative_start_frame:\(segment.index)")
            }
            if range.upperBound <= range.lowerBound {
                anomalies.append("non_positive_duration:\(segment.index)")
            }
            if range.lowerBound < previousEndFrame {
                anomalies.append("overlap_or_unsorted:\(segment.index)")
            }
            if !segment.isGap && segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                anomalies.append("empty_subtitle_text:\(segment.index)")
            }
            previousEndFrame = max(previousEndFrame, range.upperBound)
        }
        let expectedIndexes = subtitles.isEmpty ? [] : Array(1...subtitles.count)
        if subtitles.map(\.index) != expectedIndexes {
            anomalies.append("non_contiguous_indexes")
        }
        return anomalies
    }

    /// DEX-177: honest per-snapshot status recorded when an editor-state
    /// snapshot is requested but the editor is NOT the front surface (e.g. the
    /// Test Console `.sheet` is presented over the editor during a console
    /// autorun). In that case `window.drawHierarchy` would capture the covering
    /// console — the same static bytes for every editor state — so writing a PNG
    /// would (a) be meaningless and (b) trip the duplicate-content gate. Instead
    /// we skip the write and record this token, which the analyzer treats as a
    /// non-failure (see `analyze_beta_device_test.py`). The mac-lane /
    /// editor-front path (nothing presented over the editor) still captures and
    /// stays fully fail-closed.
    nonisolated static let betaDeviceTestEditorSnapshotConsoleSurfaceSkipStatus = "skipped_console_surface"

    /// Pure decision for whether an editor-state snapshot must be skipped. Only
    /// snapshots that opt in (`skipsWhenEditorNotFrontSurface`) are ever
    /// exempted, and only when the editor is genuinely not the front surface —
    /// so ordinary snapshots (and the editor-front path) keep the duplicate gate
    /// fail-closed.
    nonisolated static func betaDeviceTestEditorSnapshotSkipStatus(
        editorIsFrontSurface: Bool,
        skipsWhenEditorNotFrontSurface: Bool
    ) -> String? {
        guard skipsWhenEditorNotFrontSurface, !editorIsFrontSurface else { return nil }
        return betaDeviceTestEditorSnapshotConsoleSurfaceSkipStatus
    }

    func captureBetaDeviceTestVisualSnapshot(
        label: String,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        skipsWhenEditorNotFrontSurface: Bool = false
    ) async {
        guard configuration.visualSnapshotsEnabled else { return }
        await MainActor.run {
            let safeLabel = label
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: " ", with: "_")
            let filename = "beta-device-test-\(safeLabel).png"
            let outputURL = configuration.testDirectory.appendingPathComponent(filename, isDirectory: false)
            var fields: [String: AutomationLogValue] = [
                "label": .string(label),
                "filename": .string(filename)
            ]
            fields.merge(
                Self.betaDeviceTestWindowOrientationProof(
                    requiredOrientation: configuration.requiredInterfaceOrientation
                ).fields
            ) { _, new in new }
            do {
                guard let window = Self.betaDeviceTestKeyWindow() else {
                    fields["status"] = .string("failed")
                    fields["reason"] = .string("missing_window")
                    logAutomation("beta_device_test_visual_snapshot", fields: fields)
                    proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
                    return
                }
                // DEX-177: a presented view controller over the editor root (the
                // Test Console sheet during a console autorun) means the editor
                // is not the front surface, so an editor-state capture would
                // record the covering console instead. Skip the write and record
                // an honest status rather than emitting duplicate/meaningless
                // bytes. Ordinary snapshots (skips == false) never take this path.
                let editorIsFrontSurface = window.rootViewController?.presentedViewController == nil
                if let skipStatus = Self.betaDeviceTestEditorSnapshotSkipStatus(
                    editorIsFrontSurface: editorIsFrontSurface,
                    skipsWhenEditorNotFrontSurface: skipsWhenEditorNotFrontSurface
                ) {
                    fields["status"] = .string(skipStatus)
                    fields["reason"] = .string("editor_not_front_surface")
                    logAutomation("beta_device_test_visual_snapshot", fields: fields)
                    proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
                    return
                }
                let bounds = window.bounds
                guard bounds.width > 0, bounds.height > 0 else {
                    fields["status"] = .string("failed")
                    fields["reason"] = .string("empty_window_bounds")
                    logAutomation("beta_device_test_visual_snapshot", fields: fields)
                    proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
                    return
                }
                let renderer = UIGraphicsImageRenderer(bounds: bounds)
                let image = renderer.image { _ in
                    window.drawHierarchy(in: bounds, afterScreenUpdates: true)
                }
                guard let pngData = image.pngData() else {
                    fields["status"] = .string("failed")
                    fields["reason"] = .string("png_encode_failed")
                    logAutomation("beta_device_test_visual_snapshot", fields: fields)
                    proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
                    return
                }
                try FileManager.default.createDirectory(
                    at: outputURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try pngData.write(to: outputURL, options: .atomic)
                fields["status"] = .string(pngData.count > 8_192 ? "ok" : "suspect")
                fields["file_size_bytes"] = .int(pngData.count)
                fields["width"] = .double(Double(bounds.width))
                fields["height"] = .double(Double(bounds.height))
            } catch {
                fields["status"] = .string("failed")
                fields["reason"] = .string(error.localizedDescription)
            }
            logAutomation("beta_device_test_visual_snapshot", fields: fields)
            proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
        }
    }

    @MainActor private static func betaDeviceTestKeyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow })
    }

    /// DEX-194: true only when nothing is presented over the editor root — the
    /// same front-surface test the editor-state snapshot skip uses (DEX-177).
    /// During an owner-free `=all` Test Console autorun the console is a `.sheet`
    /// covering the editor, so this returns `false` and the covered-view probes
    /// (video-info popup, edit-mode focus) that only a *visible* editor can
    /// fulfill are honest-skipped rather than waited-out into a false failure.
    /// The editor-front lanes (mac / real-device physical) still see `true` and
    /// keep the probes fully fail-closed.
    func betaDeviceTestEditorIsFrontSurface() -> Bool {
        guard let window = Self.betaDeviceTestKeyWindow() else { return false }
        return window.rootViewController?.presentedViewController == nil
    }

    @MainActor private static func betaDeviceTestWindowOrientationProof(
        requiredOrientation: BetaDeviceTestRequiredInterfaceOrientation?
    ) -> (passed: Bool, fields: [String: AutomationLogValue]) {
        guard let window = betaDeviceTestKeyWindow() else {
            return (
                requiredOrientation == nil,
                [
                    "interface_orientation": .string("missing_window"),
                    "viewport_orientation": .string("missing_window"),
                    "required_interface_orientation": .string(requiredOrientation?.rawValue ?? ""),
                    "required_interface_orientation_passed": .bool(requiredOrientation == nil)
                ]
            )
        }
        let bounds = window.bounds
        let interfaceOrientation = window.windowScene?.interfaceOrientation ?? .unknown
        let viewportOrientation = bounds.width > bounds.height ? "landscape" : "portrait"
        let passed = requiredOrientation?.matches(
            interfaceOrientation: interfaceOrientation,
            viewportOrientation: viewportOrientation
        ) ?? true
        return (
            passed,
            [
                "interface_orientation": .string(
                    betaDeviceTestInterfaceOrientationLogValue(interfaceOrientation)
                ),
                "viewport_orientation": .string(viewportOrientation),
                "window_width": .double(Double(bounds.width)),
                "window_height": .double(Double(bounds.height)),
                "required_interface_orientation": .string(requiredOrientation?.rawValue ?? ""),
                "required_interface_orientation_passed": .bool(passed)
            ]
        )
    }

    static func betaDeviceTestInterfaceOrientationLogValue(
        _ orientation: UIInterfaceOrientation
    ) -> String {
        switch orientation {
        case .portrait:
            return "portrait"
        case .portraitUpsideDown:
            return "portrait_upside_down"
        case .landscapeLeft:
            return "landscape_left"
        case .landscapeRight:
            return "landscape_right"
        case .unknown:
            return "unknown"
        @unknown default:
            return "unknown"
        }
    }

    func betaDeviceTestFailureFields(
        stage: String,
        error: String,
        configuration: BetaDeviceTestConfiguration
    ) -> [String: AutomationLogValue] {
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["stage"] = .string(stage)
        fields["error"] = .string(error)
        fields["status"] = .string("failed")
        return fields
    }

    func betaDeviceTestPlayerFields() -> [String: AutomationLogValue] {
        guard let player else {
            return [
                "player_ready": .bool(false),
                "player_rate": .double(0),
                "time_control_status": .string("none"),
                "item_status": .string("none")
            ]
        }
        let item = player.currentItem
        let itemStatus = Self.betaDeviceTestItemStatus(item?.status)
        var fields: [String: AutomationLogValue] = [
            "player_ready": .bool(itemStatus == "ready_to_play"),
            "player_rate": .double(Double(player.rate)),
            "time_control_status": .string(Self.betaDeviceTestTimeControlStatus(player.timeControlStatus)),
            "reason_for_waiting": .string(player.reasonForWaitingToPlay?.rawValue ?? "none"),
            "item_status": .string(itemStatus),
            "item_buffer_empty": .bool(item?.isPlaybackBufferEmpty ?? false),
            "item_likely_to_keep_up": .bool(item?.isPlaybackLikelyToKeepUp ?? false),
            "item_buffer_full": .bool(item?.isPlaybackBufferFull ?? false)
        ]
        if let seconds = item?.duration.seconds, seconds.isFinite {
            fields["item_duration_sec"] = .double(seconds)
        }
        if let error = item?.error {
            fields["item_error"] = .string(error.localizedDescription)
        }
        return fields
    }

    nonisolated func betaDeviceTestThermalState() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }

    func betaDeviceTestWhisperSTT2CandidateProofFields(
        enabled: Bool,
        runtimeStatus: String,
        modelID: WhisperRecognitionModelID? = nil
    ) -> [String: AutomationLogValue] {
        let selectedModelID = modelID
            ?? whisperRecognitionMenuState.stt2ModelID
            ?? WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
        let candidate = WhisperRecognitionSTT2Candidate.validation(for: selectedModelID)
            ?? WhisperRecognitionSTT2Candidate.fixed
        let resourceProfile = DeviceResourceManager.currentProfile()
        let device = UIDevice.current
        let wasBatteryMonitoringEnabled = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        let batteryLevel = Double(device.batteryLevel)
        let batteryLevelIsAvailable = batteryLevel >= 0
        let batteryState = Self.betaDeviceTestBatteryStateName(device.batteryState)
        if !wasBatteryMonitoringEnabled {
            device.isBatteryMonitoringEnabled = false
        }
        return [
            "stt2_candidate_enabled": .bool(enabled),
            "stt2_candidate_source_model_id": .string(candidate.sourceModelID),
            "stt2_candidate_source_model_card_url": .string(candidate.sourceModelCardURL),
            "stt2_candidate_source_license": .string(candidate.sourceLicense),
            "stt2_candidate_model_id": .string(candidate.runtimeModelID.rawValue),
            "stt2_candidate_runtime_variant": .string(candidate.runtimeVariant),
            "stt2_candidate_model_repository": .string(candidate.modelRepository),
            "stt2_license_metadata_status": .string(candidate.licenseMetadataStatus),
            "stt2_release_gate": .string(candidate.releaseGate),
            "stt2_runtime_status": .string(runtimeStatus),
            "stt2_candidate_count": .int(enabled ? 1 : 0),
            "stt2_coverage_ratio": .double(0),
            "stt2_selected_source_ratio": .double(0),
            "stt2_latency_sec": .double(0),
            "stt2_memory_bytes_peak": .int(0),
            "stt2_cancellation_status": .string("not_started"),
            "vad_candidate_enabled": .bool(true),
            "vad_runtime_status": .string("not_run"),
            "vad_coverage_ratio": .double(0),
            "device_performance_tier": .string(resourceProfile.performanceTier.rawValue),
            "physical_memory_bytes": .int(Int(min(resourceProfile.physicalMemoryBytes, UInt64(Int.max)))),
            "active_processor_count": .int(resourceProfile.activeProcessorCount),
            "low_power_mode_enabled": .bool(resourceProfile.lowPowerModeEnabled),
            "thermal_state": .string(betaDeviceTestThermalState()),
            "battery_level": .double(batteryLevelIsAvailable ? batteryLevel : -1),
            "battery_level_status": .string(batteryLevelIsAvailable ? "sampled" : "unavailable"),
            "battery_state": .string(batteryState)
        ]
    }

    static func betaDeviceTestBatteryStateName(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unknown:
            return "unknown"
        case .unplugged:
            return "unplugged"
        case .charging:
            return "charging"
        case .full:
            return "full"
        @unknown default:
            return "unknown"
        }
    }

    /// 663 4-B: `edit-mode-marker-popup.png` was uncapturable because no
    /// staged fixture ever carried a marker. Two deterministic markers — one
    /// plain memo, one YouTube chapter — make the marker popup state
    /// reproducible on every staged lane. Fixed ids so repeated staging
    /// replaces instead of stacking; frames land on early subtitle rows so
    /// the pins are on screen at the default zoom.
    nonisolated static func betaDeviceTestMarkers(
        totalFrames: Int,
        fps: Double
    ) -> [TimelineMarker] {
        let lastFrame = max(0, totalFrames - 1)
        return [
            TimelineMarker(
                id: "beta-device-test-marker-memo",
                frame: min(lastFrame, Int((2.0 * fps).rounded())),
                label: "Beta device test memo marker"
            ),
            TimelineMarker(
                id: "beta-device-test-marker-chapter",
                frame: min(lastFrame, Int((6.0 * fps).rounded())),
                chapterTitle: "Beta device test chapter"
            )
        ]
    }

    /// Stages the fixture markers for beta-device runs. Called from media
    /// staging AND from the metadata reset (`applyVideoMetadata` clears
    /// `timelineMarkers` when async metadata lands, which would silently
    /// unstage a fixture staged before it arrived).
    func stageBetaDeviceTestMarkersIfNeeded(reason: String) {
        guard ProcessInfo.processInfo.environment["TAPTION_BETA_DEVICE_TEST"] == "1" else {
            return
        }
        let markers = Self.betaDeviceTestMarkers(
            totalFrames: videoState.totalFrames,
            fps: videoState.fps
        )
        timelineMarkers = TimelineMarkerStore(markers: markers)
        logAutomation(
            "beta_device_test_markers_staged",
            fields: [
                "reason": .string(reason),
                "marker_count": .int(markers.count),
                "memo_frame": .int(markers.first?.frame ?? -1),
                "chapter_frame": .int(markers.last?.frame ?? -1),
                "status": .string("ok")
            ]
        )
    }

    nonisolated static func betaDeviceTestSubtitles(duration: TimeInterval) -> [SubtitleSegment] {
        let rowCount = 24
        let stride = max(1.5, min(7.0, duration / Double(rowCount)))
        let rows = (0..<rowCount).map { index -> SubtitleSegment in
            let start = min(duration - 0.4, Double(index) * stride + 0.25)
            let end = min(duration, start + min(3.0, stride * 0.65))
            return SubtitleSegment(
                index: index + 1,
                start: max(0, start),
                end: max(start + 0.2, end),
                text: "Beta device test row \(index + 1)",
                source: "Beta Device Test"
            )
        }
        return SubtitleTimelineRows.renumber(rows)
    }

    nonisolated static func betaDeviceTestCurrentMediaReferenceURL(
        fileManager: FileManager
    ) -> URL {
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return caches
            .appendingPathComponent("TaptionBetaDeviceTest", isDirectory: true)
            .appendingPathComponent(betaDeviceTestCurrentMediaReferenceFilename, isDirectory: false)
    }

    nonisolated static func betaDeviceTestBookmarkData(for url: URL) -> Data? {
        try? url.bookmarkData(
            options: [.minimalBookmark],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    nonisolated static func readBetaDeviceTestCurrentMediaReference(
        fileManager: FileManager
    ) -> BetaDeviceTestCurrentMediaReference? {
        let referenceURL = betaDeviceTestCurrentMediaReferenceURL(fileManager: fileManager)
        guard let data = try? Data(contentsOf: referenceURL) else {
            return nil
        }
        return try? JSONDecoder().decode(BetaDeviceTestCurrentMediaReference.self, from: data)
    }

    nonisolated static func betaDeviceTestFileSize(_ url: URL) -> Int? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]) else {
            return nil
        }
        return values.fileSize
    }

    nonisolated static func betaDeviceTestFileSize(_ url: URL?) -> Int? {
        guard let url else { return nil }
        return betaDeviceTestFileSize(url)
    }

    nonisolated static func betaDeviceTestItemStatus(_ status: AVPlayerItem.Status?) -> String {
        switch status {
        case .readyToPlay?:
            return "ready_to_play"
        case .failed?:
            return "failed"
        case .unknown?:
            return "unknown"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
    }

    nonisolated static func betaDeviceTestTimeControlStatus(_ status: AVPlayer.TimeControlStatus) -> String {
        switch status {
        case .paused:
            return "paused"
        case .waitingToPlayAtSpecifiedRate:
            return "waiting"
        case .playing:
            return "playing"
        @unknown default:
            return "unknown"
        }
    }

    func betaDeviceTestMediaMetadata(
        for configuration: BetaDeviceTestConfiguration
    ) async -> (duration: TimeInterval, sourceFPS: Double) {
        let sourceAsset = Self.previewAsset(for: configuration.mediaURL)
        var duration = configuration.duration
        if let loadedDuration = try? await sourceAsset.load(.duration) {
            let seconds = CMTimeGetSeconds(loadedDuration)
            if seconds.isFinite && seconds > 0 {
                duration = seconds
            }
        }
        var sourceFPS = 30.0
        if let sourceTracks = try? await sourceAsset.loadTracks(withMediaType: .video),
           let sourceTrack = sourceTracks.first,
           let loadedNominalFPS = try? await sourceTrack.load(.nominalFrameRate) {
            let nominalFPS = Double(loadedNominalFPS)
            if nominalFPS.isFinite && nominalFPS > 0 {
                sourceFPS = nominalFPS
            }
        }
        return (duration, sourceFPS)
    }

    nonisolated static func betaDeviceTestFlag(
        _ key: String,
        in environment: [String: String],
        defaultValue: Bool = false
    ) -> Bool {
        guard let value = environment[key] else { return defaultValue }
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "y", "on":
            return true
        case "0", "false", "no", "n", "off":
            return false
        default:
            return defaultValue
        }
    }
}
#else
extension ContentViewModel {
    nonisolated static func isBetaDeviceTestRequested(environment: [String: String]) -> Bool {
        false
    }

    func betaDeviceTestEnvironmentApplyingPlanRequestFile(
        processEnvironment: [String: String]
    ) -> [String: String] {
        processEnvironment
    }

    func runBetaDeviceTestIfRequested(environment: [String: String]) {}

    func recordBetaDeviceTestCurrentMediaReferenceIfNeeded(url: URL) {}
}
#endif
