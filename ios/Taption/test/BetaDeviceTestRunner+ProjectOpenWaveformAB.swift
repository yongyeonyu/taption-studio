import Foundation

#if DEBUG
import AVFoundation
import CoreMedia
import CryptoKit
import UIKit

/// PR19 rev12 in-app project-open waveform source-reuse A/B plan.
///
/// This DEBUG-only beta device-test plan opens the staged immutable canonical MP4
/// plus its paired SRT and proves — from the real device, not from plan metadata —
/// every prerequisite the host analyzer enforces:
///
///   * the actual MP4 / SRT SHA-256 hashes match the canonical fixture,
///   * the SRT carries exactly 1000 cues,
///   * the AVAsset's actual video-timeline duration (AVURLAsset.duration, what the
///     NLE timeline uses) is within one 60000/1001 frame of 1800.003s, with the
///     video-track and container/audio durations recorded as separate evidence,
///   * the AVAsset video track's actual nominal FPS is 60000/1001,
///   * at least three contiguous same-source NLE clips exist (created by splitting
///     the single source clip, so no source content changes),
///   * real player-ready and waveform-visible terminals are each awaited
///     independently under bounded timeouts,
///   * the host-forwarded run identity (unique run index/id/group/namespace/flag)
///     and the build identity (app version/build/commit) are emitted verbatim,
///   * heartbeat stall and process RSS are sampled *throughout* the project open /
///     load window — not idle after completion — and summarized (p50/p95/max, RSS
///     peak),
///   * the mirrored production `nle_waveform_decode_counts` decoder-boundary
///     evidence and the real production `waveform_loaded` terminal (with its
///     media-load-session generation) are emitted, never a synthesized marker, and
///   * on the single designated ON run, close / project-switch / exit are actually
///     executed and each proves its postcondition (timeline torn down, a distinct
///     awaited second load with its own correlated terminal, player released).
///
/// Any failed prerequisite is counted; the completion row reports the honest
/// failure count and an `ok`/`failed` status the host analyzer rejects when not ok.
extension ContentViewModel {
    // Canonical immutable fixture identity. Kept in lockstep with
    // run_project_open_waveform_ab.sh / the analyzer manifest; a live run refuses
    // to proceed on the wrong media.
    static let projectOpenWaveformABMediaSHA256 =
        "230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae"
    static let projectOpenWaveformABSubtitleSHA256 =
        "24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d"
    /// The app's real VIDEO-TIMELINE duration = `AVURLAsset.duration`, which is the
    /// value `prepareBetaDeviceTestMedia` feeds the NLE timeline and every frame /
    /// timecode projection consumes. This is the duration the acceptance gate must
    /// match — measured on device as 1800.003s (ffprobe reports the video *stream* at
    /// 1800.002300s; `AVURLAsset.duration` rounds it to the container timescale). It
    /// is a DISTINCT meaning from the container/audio duration below and must never be
    /// conflated with it (rev14 compared the video-timeline value against the
    /// container value and failed one frame short).
    static let projectOpenWaveformABExpectedVideoTimelineDurationSeconds = 1800.003
    /// The container / audio duration of the same fixture — the trailing audio runs
    /// ~0.018s past the last video frame, so the container is 1800.021333s. Recorded
    /// as SEPARATE evidence only; it is never the video-timeline acceptance gate. The
    /// immutable fixture identity itself is already pinned by the MP4/SRT SHA-256, so
    /// this value needs no independent tolerance gate to guard against a wrong file.
    static let projectOpenWaveformABExpectedContainerDurationSeconds = 1800.021333
    static let projectOpenWaveformABExpectedCueCount = 1000
    static let projectOpenWaveformABExpectedFPSNumerator = 60000
    static let projectOpenWaveformABExpectedFPSDenominator = 1001

    func performProjectOpenWaveformABBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let environment = ProcessInfo.processInfo.environment
        // The host forwards a UNIQUE per-launch run id; the remote directory name is
        // shared between a cold launch and its warm pair, so it can never identify a
        // single launch. Fall back to the directory only when the host id is absent.
        let runID = Self.projectOpenWaveformABNonEmpty(
            environment["TAPTION_BETA_DEVICE_TEST_HOST_RUN_ID"]
        ) ?? configuration.testDirectory.lastPathComponent
        let hostRunIndex = Self.projectOpenWaveformABNonEmpty(
            environment["TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX"]
        ) ?? "unset"
        let hostGroup = Self.projectOpenWaveformABNonEmpty(
            environment["TAPTION_BETA_DEVICE_TEST_HOST_GROUP"]
        ) ?? "unset"
        let hostNamespace = Self.projectOpenWaveformABNonEmpty(
            environment["TAPTION_BETA_DEVICE_TEST_HOST_NAMESPACE"]
        ) ?? "unset"
        let sessionID = AutomationLogger.automationSessionID
        var failures: [String] = []

        func fail(_ reason: String) {
            let fields = betaDeviceTestFailureFields(
                stage: reason,
                error: reason,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
        }

        // A fresh terminal-mirror window for this launch so the terminals it reads
        // belong to this plan's own loads, not a prior process's.
        NLEWaveformTerminalMirror.shared.reset()

        // --- Media presence -------------------------------------------------
        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            fail("media_missing")
            return
        }
        guard let subtitleURL = configuration.pairedSubtitleURL,
              FileManager.default.fileExists(atPath: subtitleURL.path) else {
            fail("paired_subtitle_missing")
            return
        }

        // --- Actual fixture hashes / cue count ------------------------------
        let mediaSHA = Self.projectOpenWaveformABFileSHA256(configuration.mediaURL) ?? "unreadable"
        let subtitleSHA = Self.projectOpenWaveformABFileSHA256(subtitleURL) ?? "unreadable"
        if mediaSHA != Self.projectOpenWaveformABMediaSHA256 {
            failures.append("media_sha256_mismatch:\(mediaSHA)")
        }
        if subtitleSHA != Self.projectOpenWaveformABSubtitleSHA256 {
            failures.append("subtitle_sha256_mismatch:\(subtitleSHA)")
        }
        let cueCount = Self.projectOpenWaveformABCueCount(subtitleURL)
        if cueCount != Self.projectOpenWaveformABExpectedCueCount {
            failures.append("cue_count_mismatch:\(cueCount)")
        }

        // --- Actual durations + nominal FPS from the AVAsset -----------------
        // Three distinct, deterministic durations of the canonical fixture, each
        // recorded below as SEPARATE evidence — never one number stretched by a wider
        // tolerance to paper over a semantic mismatch:
        //   * video-timeline  = AVURLAsset.duration (what prepareBetaDeviceTestMedia
        //                        feeds the NLE timeline)  — the acceptance gate,
        //   * video-track     = the video track's own CMTimeRange duration
        //                        (the ffprobe video *stream* duration),
        //   * container/audio = the audio track's CMTimeRange duration (runs ~0.018s
        //                        past the last video frame).
        let asset = AVURLAsset(url: configuration.mediaURL)
        var measuredDuration = 0.0
        if let loadedDuration = try? await asset.load(.duration) {
            measuredDuration = CMTimeGetSeconds(loadedDuration)
        }
        var measuredFPSFloat = 0.0
        var measuredVideoTrackDuration = 0.0
        if let videoTrack = try? await asset.loadTracks(withMediaType: .video).first {
            if let rate = try? await videoTrack.load(.nominalFrameRate) {
                measuredFPSFloat = Double(rate)
            }
            if let range = try? await videoTrack.load(.timeRange) {
                measuredVideoTrackDuration = CMTimeGetSeconds(range.duration)
            }
        }
        var measuredAudioTrackDuration = 0.0
        if let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
           let range = try? await audioTrack.load(.timeRange) {
            measuredAudioTrackDuration = CMTimeGetSeconds(range.duration)
        }
        let fpsRatio = Self.projectOpenWaveformABNominalFPSRatio(measuredFPSFloat)
        let frameSeconds = Double(Self.projectOpenWaveformABExpectedFPSDenominator)
            / Double(Self.projectOpenWaveformABExpectedFPSNumerator)
        // Acceptance gate: the app's real video-timeline duration must land within one
        // frame of the expected VIDEO-TIMELINE duration — NOT the container value.
        if abs(measuredDuration - Self.projectOpenWaveformABExpectedVideoTimelineDurationSeconds) > frameSeconds {
            failures.append("duration_out_of_tolerance:\(measuredDuration)")
        }
        if fpsRatio.numerator != Self.projectOpenWaveformABExpectedFPSNumerator
            || fpsRatio.denominator != Self.projectOpenWaveformABExpectedFPSDenominator {
            failures.append("nominal_fps_mismatch:\(fpsRatio.numerator)/\(fpsRatio.denominator)")
        }

        // --- Sample heartbeat stall + RSS THROUGHOUT the open/load window ---
        // Started before the project open and stopped only once the waveform is
        // visible, so the p50/p95/max stall and RSS peak describe the actual load,
        // not an idle process after everything already settled.
        let loadSampler = ProjectOpenWaveformABLoadSampler()
        let samplingTask = Task { @MainActor [weak self] in
            await self?.projectOpenWaveformABSampleDuringLoad(loadSampler)
        }

        // --- Open the project (real waveform load kicks off here) -----------
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: measuredDuration > 0
                ? measuredDuration
                : Self.projectOpenWaveformABExpectedVideoTimelineDurationSeconds,
            pairedSubtitleURL: subtitleURL,
            preparesNLETimeline: true,
            sourceFPS: measuredFPSFloat > 0
                ? measuredFPSFloat
                : Double(Self.projectOpenWaveformABExpectedFPSNumerator)
                    / Double(Self.projectOpenWaveformABExpectedFPSDenominator)
        )

        // --- >= 3 contiguous same-source clips ------------------------------
        let clipCount = projectOpenWaveformABEnsureContiguousClips(minimumClips: 3)
        if clipCount < 3 {
            failures.append("insufficient_clips:\(clipCount)")
        }

        // The media-load-session generation this project-open drives. The production
        // waveform terminal + decode-boundary counts for THIS generation are the real
        // completion signal; the waveform-visible UI milestone (which a warm cached
        // preview reaches early) is not. Captured after the seed rebuild so it names
        // the load that will produce the terminal.
        let loadGeneration = projectSwitchGeneration

        // --- Independently await player-ready and waveform-visible ----------
        let playerReady = await waitForProjectOpenWaveformABPlayerReady(timeoutSeconds: 30)
        let playerReadyMS = (ProcessInfo.processInfo.systemUptime - startedUptime) * 1000
        if playerReady {
            proofLogger.log("project_open_player_ready", fields: [
                "wall_ms": .double((playerReadyMS * 100).rounded() / 100),
                "item_status": .string(Self.projectOpenWaveformABItemStatusName(
                    player?.currentItem?.status
                )),
                "run_id": .string(runID),
                "status": .string("ok")
            ])
        } else {
            failures.append("player_ready_timeout")
        }

        // Waveform-visible is a UI milestone only: a warm cached preview reaches it
        // (waveformLoadState == .loaded) well before the real production waveform
        // pipeline finishes, so it is NOT the completion signal — just recorded.
        let waveformVisible = await waitForProjectOpenWaveformABWaveformVisible(timeoutSeconds: 90)
        let waveformVisibleMS = (ProcessInfo.processInfo.systemUptime - startedUptime) * 1000
        if waveformVisible {
            proofLogger.log("project_open_waveform_visible", fields: [
                "wall_ms": .double((waveformVisibleMS * 100).rounded() / 100),
                "waveform_state": .string(waveformLoadState.accessibilityValue),
                "run_id": .string(runID),
                "status": .string("ok")
            ])
        } else {
            failures.append("waveform_visible_timeout")
        }

        // Now wait (fail-closed) for THIS load generation's PRODUCTION terminal —
        // both the mirrored `waveform_loaded` terminal AND its paired decode-boundary
        // counts, correlated by generation — before recording them and completing. A
        // run that reached the cached preview but never the production terminal fails
        // here; it never silently passes at the preview.
        let productionTerminalReached = await waitForProjectOpenWaveformABProductionTerminal(
            generation: loadGeneration,
            timeoutSeconds: 120
        )
        let productionTerminalMS = (ProcessInfo.processInfo.systemUptime - startedUptime) * 1000

        // Stop sampling now that the load reached its PRODUCTION terminal (or timed
        // out): the during-load window ends at the real terminal, not at the preview.
        // Await the sampler task so its samples are fully recorded before summary.
        loadSampler.stop()
        _ = await samplingTask.value

        if !productionTerminalReached {
            failures.append("production_terminal_timeout")
        }

        // --- Real production terminal for THIS load generation --------------
        // Read the mirrored production `waveform_loaded` terminal for the EXACT
        // (generation, requestID) pair the decode-boundary counts belong to — never
        // by generation alone (an earlier source/placeholder/composition/retry
        // terminal in the same generation must not be cross-assembled with a later
        // request's decode counts), and never a synthesized marker.
        let initialTerminals = NLEWaveformTerminalMirror.shared.terminals
        let initialDecodeRequestID = NLEWaveformDecodeCountsMirror.shared.lastRequestID
        if let terminal = initialTerminals.last(where: {
            $0.generation == loadGeneration && $0.requestID == initialDecodeRequestID
        }) {
            proofLogger.log("waveform_loaded", fields: [
                "peak_count": .int(terminal.peakCount),
                "load_generation": .int(terminal.generation),
                "load_request_id": .string(terminal.requestID.uuidString),
                "cache_source": .string(terminal.cacheSource),
                "waveform_state": .string(terminal.state),
                "run_id": .string(runID),
                "production_terminal_ms": .double((productionTerminalMS * 100).rounded() / 100),
                "status": .string(terminal.peakCount == 0 ? "empty" : "ok")
            ])
        } else {
            failures.append("waveform_terminal_absent")
        }
        let initialTerminalCount = initialTerminals.count

        // --- Mirror the real production decode-boundary evidence ------------
        // The decode-counts must belong to THIS load generation AND carry a request
        // id (the fields already embed load_generation + waveform_request_id); a
        // stale prior generation's counts are not proof of this open.
        if let decodeFields = NLEWaveformDecodeCountsMirror.shared.lastFields,
           NLEWaveformDecodeCountsMirror.shared.lastGeneration == loadGeneration,
           NLEWaveformDecodeCountsMirror.shared.lastRequestID != nil {
            proofLogger.log("nle_waveform_decode_counts", fields: decodeFields)
        } else {
            failures.append("decode_counts_absent")
        }

        // --- Covariates: heartbeat stall (during load) / RSS peak ----------
        let stall = loadSampler.summary()
        if stall.sampleCount < 1 {
            failures.append("during_load_heartbeat_absent")
        }
        proofLogger.log("ui_heartbeat_stall_summary", fields: [
            "phase": .string("during_load"),
            "sample_count": .int(stall.sampleCount),
            "p50_ms": .double((stall.p50Ms * 1000).rounded() / 1000),
            "p95_ms": .double((stall.p95Ms * 1000).rounded() / 1000),
            "max_ms": .double((stall.maxMs * 1000).rounded() / 1000),
            "rss_peak_kb": .int(stall.rssPeakKB),
            "run_id": .string(runID)
        ])
        // Retain the idle covariates too (thermal / memory pressure vocabulary).
        let resource = PlaybackResourceSampler.memoryOnlySample()
        proofLogger.log("resource_covariate", fields: [
            "thermal_state": .string(betaDeviceTestThermalState()),
            "memory_pressure": .string(resource.pressureStage),
            "available_memory_bytes": .int(resource.availableMemoryBytes),
            "run_id": .string(runID)
        ])

        // --- Run / session + build + media identity ------------------------
        let identity = Self.betaDeviceTestRunStoreIdentity()
        proofLogger.log("project_open_waveform_ab_identity", fields: [
            "run_id": .string(runID),
            "session_id": .string(sessionID),
            "host_run_index": .string(hostRunIndex),
            "host_group": .string(hostGroup),
            "host_namespace": .string(hostNamespace),
            "app_version": .string(identity.appVersion),
            "app_build": .string(identity.appBuild),
            // Authoritative exact-SHA identity: the full git HEAD compiled into this
            // artifact's Info.plist at build time. The analyzer compares this against
            // the runner's independent `git rev-parse HEAD` manifest expectation, so a
            // stale/parent-SHA or unstamped binary fails. NOT the source pin.
            "commit_sha": .string(BuildInfo.compiledCommitSHA),
            // Informational only (source pin; cannot equal the commit that changes it).
            "source_commit_sha": .string(identity.commitSHA),
            "build_tag": .string(identity.buildTag),
            "reuse_flag_requested": .string(
                environment["AISS_NLE_WAVEFORM_SOURCE_REUSE"] ?? "unset"
            ),
            "media_sha256": .string(mediaSHA),
            "subtitle_sha256": .string(subtitleSHA),
            "subtitle_cue_count": .int(cueCount),
            // Video-timeline duration = AVURLAsset.duration (the app timeline value
            // the acceptance gate matches). Kept as `measured_duration_seconds` for
            // the analyzer's duration gate; re-emitted under an explicit name too.
            "measured_duration_seconds": .double(measuredDuration),
            "measured_video_timeline_duration_seconds": .double(measuredDuration),
            "expected_video_timeline_duration_seconds": .double(
                Self.projectOpenWaveformABExpectedVideoTimelineDurationSeconds
            ),
            // The other two meanings recorded as SEPARATE evidence (not the gate).
            "measured_video_track_duration_seconds": .double(measuredVideoTrackDuration),
            "measured_audio_track_duration_seconds": .double(measuredAudioTrackDuration),
            "expected_container_duration_seconds": .double(
                Self.projectOpenWaveformABExpectedContainerDurationSeconds
            ),
            "measured_nominal_fps": .string("\(fpsRatio.numerator)/\(fpsRatio.denominator)"),
            "measured_nominal_fps_numerator": .int(fpsRatio.numerator),
            "measured_nominal_fps_denominator": .int(fpsRatio.denominator),
            "measured_nominal_fps_float": .double((measuredFPSFloat * 1_000_000).rounded() / 1_000_000),
            "clip_count": .int(clipCount),
            "subtitle_model_count": .int(preparedMedia.subtitleCount)
        ])

        // --- Designated ON lifecycle: close / project-switch / exit --------
        let lifecycleRequested = environment["AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE"] == "1"
        if lifecycleRequested {
            let lifecycleFailures = await performProjectOpenWaveformABLifecycle(
                configuration: configuration,
                subtitleURL: subtitleURL,
                measuredDuration: measuredDuration,
                measuredFPSFloat: measuredFPSFloat,
                runID: runID,
                initialTerminalCount: initialTerminalCount,
                proofLogger: proofLogger
            )
            failures.append(contentsOf: lifecycleFailures)
        }

        // --- Completion -----------------------------------------------------
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["run_id"] = .string(runID)
        completedFields["session_id"] = .string(sessionID)
        completedFields["host_run_index"] = .string(hostRunIndex)
        completedFields["clip_count"] = .int(clipCount)
        completedFields["player_ready"] = .bool(playerReady)
        completedFields["waveform_visible"] = .bool(waveformVisible)
        completedFields["measured_duration_seconds"] = .double(measuredDuration)
        completedFields["measured_nominal_fps"] = .string("\(fpsRatio.numerator)/\(fpsRatio.denominator)")
        completedFields["lifecycle_requested"] = .bool(lifecycleRequested)
        completedFields["failure_count"] = .int(failures.count)
        completedFields["failures"] = .string(failures.joined(separator: ","))
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["status"] = .string(failures.isEmpty ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    /// Executes real close / project-switch / exit operations on the single
    /// designated ON run and proves each postcondition. Returns the list of
    /// postcondition failures so the caller folds them into the honest completion
    /// status — a lifecycle step that did not actually happen fails the run rather
    /// than logging an unconditional `ok`.
    private func performProjectOpenWaveformABLifecycle(
        configuration: BetaDeviceTestConfiguration,
        subtitleURL: URL,
        measuredDuration: Double,
        measuredFPSFloat: Double,
        runID: String,
        initialTerminalCount: Int,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> [String] {
        var lifecycleFailures: [String] = []

        // Close: tear down the NLE timeline and release the player. The proof row
        // reports the ACTUAL postcondition (clips torn down, player released), and
        // its status is derived from that postcondition, not asserted blindly.
        clearNLETimeline()
        player = nil
        cancelWaveformLoad(resetState: true)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let clipCountAfterClose = nleTimelineClips.count
        let playerPresentAfterClose = player != nil
        let closeOK = clipCountAfterClose == 0 && !playerPresentAfterClose
        if !closeOK {
            lifecycleFailures.append("close_postcondition:clips=\(clipCountAfterClose),player=\(playerPresentAfterClose)")
        }
        proofLogger.log("project_closed", fields: [
            "run_id": .string(runID),
            "clip_count_after_close": .int(clipCountAfterClose),
            "player_present_after_close": .bool(playerPresentAfterClose),
            "waveform_state_after_close": .string(waveformLoadState.accessibilityValue),
            "status": .string(closeOK ? "ok" : "failed")
        ])

        // Project-switch: re-open the same media as a genuinely new media-load
        // session (a fresh switch generation) and AWAIT its waveform-visible
        // result. The status honors the awaited result; a switch that never became
        // visible fails rather than logging `ok`.
        let switchGenerationBefore = projectSwitchGeneration
        _ = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: measuredDuration > 0
                ? measuredDuration
                : Self.projectOpenWaveformABExpectedVideoTimelineDurationSeconds,
            pairedSubtitleURL: subtitleURL,
            preparesNLETimeline: true,
            sourceFPS: measuredFPSFloat > 0
                ? measuredFPSFloat
                : Double(Self.projectOpenWaveformABExpectedFPSNumerator)
                    / Double(Self.projectOpenWaveformABExpectedFPSDenominator)
        )
        let switchGenerationAdvanced = projectSwitchGeneration > switchGenerationBefore
        let switchLoadGeneration = projectSwitchGeneration
        let switchVisible = await waitForProjectOpenWaveformABWaveformVisible(timeoutSeconds: 60)
        // The switch's waveform-visible is a UI milestone too; wait (fail-closed) for
        // the switch generation's production terminal + decode counts before reading
        // the second terminal, so the switch load also proves its real terminal. The
        // returned result is REQUIRED in switchOK — a switch that never reached its
        // production terminal fails the run rather than passing on any new terminal.
        let switchProductionTerminalReached = await waitForProjectOpenWaveformABProductionTerminal(
            generation: switchLoadGeneration,
            timeoutSeconds: 90
        )
        let clipCountAfterSwitch = nleTimelineClips.count
        // The switch's decode-boundary evidence: it must belong to the switch
        // generation and carry a request id. The (generation, requestID) pair is the
        // production request identity the second terminal must match exactly.
        let switchDecodeGeneration = NLEWaveformDecodeCountsMirror.shared.lastGeneration
        let switchRequestID = NLEWaveformDecodeCountsMirror.shared.lastRequestID
        // A real distinct second load must have produced a NEW terminal whose EXACT
        // (generation, requestID) equals the switch generation's decode counts. There
        // is NO fallback to "any new terminal" and NO generation-only match: the
        // second terminal generation must be switchLoadGeneration exactly, and its
        // request id must equal the switch decode counts' request id.
        let terminalsAfterSwitch = NLEWaveformTerminalMirror.shared.terminals
        let secondTerminal = terminalsAfterSwitch.last(where: {
            $0.generation == switchLoadGeneration && $0.requestID == switchRequestID
        })
        let secondTerminalDistinct = secondTerminal != nil
            && terminalsAfterSwitch.prefix(initialTerminalCount).allSatisfy {
                $0.generation != switchLoadGeneration
            }
        let switchOK = switchGenerationAdvanced && switchVisible
            && clipCountAfterSwitch > 0 && secondTerminalDistinct
            && switchProductionTerminalReached
            && switchDecodeGeneration == switchLoadGeneration
            && switchRequestID != nil
        if !switchOK {
            lifecycleFailures.append(
                "switch_postcondition:gen=\(switchGenerationAdvanced),visible=\(switchVisible),clips=\(clipCountAfterSwitch),terminal=\(secondTerminalDistinct),production_terminal=\(switchProductionTerminalReached),decode_gen_match=\(switchDecodeGeneration == switchLoadGeneration)"
            )
        }
        proofLogger.log("project_switched", fields: [
            "run_id": .string(runID),
            "clip_count_after_switch": .int(clipCountAfterSwitch),
            "switch_waveform_visible": .bool(switchVisible),
            "switch_generation_advanced": .bool(switchGenerationAdvanced),
            // Explicit switch production-terminal / decode identity evidence the host
            // analyzer requires and cross-checks against the second terminal + the
            // second decode-counts row (all must be present and mutually consistent).
            "switch_production_terminal_reached": .bool(switchProductionTerminalReached),
            "switch_terminal_generation": secondTerminal.map { .int($0.generation) } ?? .string("absent"),
            "switch_terminal_request_id": secondTerminal.map { .string($0.requestID.uuidString) } ?? .string("absent"),
            "switch_decode_generation": switchDecodeGeneration.map { .int($0) } ?? .string("absent"),
            "switch_decode_request_id": switchRequestID.map { .string($0.uuidString) } ?? .string("absent"),
            "waveform_state": .string(waveformLoadState.accessibilityValue),
            "status": .string(switchOK ? "ok" : "failed")
        ])
        // Emit the real SECOND terminal, correlated by its exact (generation,
        // requestID) pair.
        if let terminal = secondTerminal {
            proofLogger.log("waveform_loaded", fields: [
                "peak_count": .int(terminal.peakCount),
                "load_generation": .int(terminal.generation),
                "load_request_id": .string(terminal.requestID.uuidString),
                "cache_source": .string(terminal.cacheSource),
                "waveform_state": .string(terminal.state),
                "run_id": .string(runID),
                "status": .string(terminal.peakCount == 0 ? "empty" : "ok")
            ])
        }
        // Emit the second exactly-correlated decode-boundary row for the switch load
        // (the fields embed load_generation + waveform_request_id), so the switch
        // terminal has its own paired decode counts in the proof log — never the
        // initial open's counts reused. A switch whose decode counts never landed for
        // this generation fails the run.
        if let switchDecodeFields = NLEWaveformDecodeCountsMirror.shared.lastFields,
           switchDecodeGeneration == switchLoadGeneration,
           switchRequestID != nil {
            proofLogger.log("nle_waveform_decode_counts", fields: switchDecodeFields)
        } else {
            lifecycleFailures.append("switch_decode_counts_absent")
        }

        // Exit: release the player / timeline before the terminate marker and
        // prove the release postcondition.
        cancelWaveformLoad(resetState: true)
        clearNLETimeline()
        player = nil
        let playerPresentAfterTerminate = player != nil
        let clipCountAfterTerminate = nleTimelineClips.count
        let terminateOK = !playerPresentAfterTerminate && clipCountAfterTerminate == 0
        if !terminateOK {
            lifecycleFailures.append(
                "terminate_postcondition:player=\(playerPresentAfterTerminate),clips=\(clipCountAfterTerminate)"
            )
        }
        proofLogger.log("app_will_terminate", fields: [
            "run_id": .string(runID),
            "player_present_after_terminate": .bool(playerPresentAfterTerminate),
            "clip_count_after_terminate": .int(clipCountAfterTerminate),
            "status": .string(terminateOK ? "ok" : "failed")
        ])
        return lifecycleFailures
    }

    /// Runs a bounded main-actor sampling loop that records the scheduling stall
    /// (elapsed beyond the requested sleep) and the process RSS while the caller
    /// drives the project open / load. Cooperative: it stops as soon as the sampler
    /// is told to, and it interleaves with the load's own `await` suspension points.
    private func projectOpenWaveformABSampleDuringLoad(
        _ sampler: ProjectOpenWaveformABLoadSampler
    ) async {
        let intervalNanoseconds: UInt64 = 16_000_000
        let intervalMs = Double(intervalNanoseconds) / 1_000_000
        // Hard cap so a pathological load cannot spin the sampler unbounded.
        var iterations = 0
        while sampler.isRunning() && iterations < 6_000 {
            iterations += 1
            let started = ProcessInfo.processInfo.systemUptime
            try? await Task.sleep(nanoseconds: intervalNanoseconds)
            let elapsedMs = max(0, (ProcessInfo.processInfo.systemUptime - started) * 1_000)
            let stallMs = max(0, elapsedMs - intervalMs)
            let rss = PlaybackResourceSampler.memoryOnlySample()
            sampler.record(stallMs: stallMs, rssKB: max(0, rss.processRSSBytes / 1024))
        }
    }

    /// Splits the single source clip into contiguous same-source clips until at
    /// least `minimumClips` exist. Splitting preserves the source; no source
    /// content, timing, or ordering changes.
    func projectOpenWaveformABEnsureContiguousClips(minimumClips: Int) -> Int {
        var iterations = 0
        while nleTimelineClips.count < minimumClips && iterations < minimumClips * 2 {
            iterations += 1
            guard let clip = nleTimelineClips.max(by: {
                ($0.timelineEndFrame - $0.timelineStartFrame)
                    < ($1.timelineEndFrame - $1.timelineStartFrame)
            }) else { break }
            let span = clip.timelineEndFrame - clip.timelineStartFrame
            guard span >= 4 else { break }
            let splitFrame = clip.timelineStartFrame + max(2, span / 2)
            guard let result = NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: clip.id,
                at: splitFrame,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
            ) else { break }
            let previousClips = nleTimelineClips
            reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
            nleTimelineClips = result.clips
            selectedNLEClipID = result.originalClipID
            refreshNLETimelineUnsavedChanges()
        }
        refreshNLETimelinePresentation(
            focusFrame: nleTimelineClips.first?.timelineStartFrame ?? 0,
            sourceName: "\(nleTimelineClips.count) clips",
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "project_open_waveform_ab_seed",
            focusFrame: nleTimelineClips.first?.timelineStartFrame ?? 0
        )
        return nleTimelineClips.count
    }

    func waitForProjectOpenWaveformABPlayerReady(timeoutSeconds: Double) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeoutSeconds)
        while ProcessInfo.processInfo.systemUptime < deadline {
            switch player?.currentItem?.status {
            case .readyToPlay:
                return true
            case .failed:
                return false
            default:
                break
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return player?.currentItem?.status == .readyToPlay
    }

    /// Fail-closed wait for the real production waveform terminal of `generation`:
    /// BOTH the mirrored `waveform_loaded` terminal AND its paired decode-boundary
    /// counts for that same media-load generation. The waveform-visible UI milestone
    /// (reachable early by a warm cached preview) is deliberately NOT part of this
    /// predicate, so the plan completes only on the production terminal. Returns false
    /// on timeout — a run that never reached the terminal is a failure, never a pass.
    func waitForProjectOpenWaveformABProductionTerminal(
        generation: Int,
        timeoutSeconds: Double
    ) async -> Bool {
        func reached() -> Bool {
            ProjectOpenWaveformABTerminalGate.productionTerminalReached(
                requiredGeneration: generation,
                terminals: NLEWaveformTerminalMirror.shared.terminals.map {
                    ProjectOpenWaveformABTerminalGate.TerminalIdentity(
                        generation: $0.generation,
                        requestID: $0.requestID
                    )
                },
                decodeCountsGeneration: NLEWaveformDecodeCountsMirror.shared.lastGeneration,
                decodeCountsRequestID: NLEWaveformDecodeCountsMirror.shared.lastRequestID,
                decodeCountsPresent: NLEWaveformDecodeCountsMirror.shared.lastFields != nil
            )
        }
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeoutSeconds)
        while ProcessInfo.processInfo.systemUptime < deadline {
            if reached() { return true }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        return reached()
    }

    func waitForProjectOpenWaveformABWaveformVisible(timeoutSeconds: Double) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeoutSeconds)
        while ProcessInfo.processInfo.systemUptime < deadline {
            switch waveformLoadState {
            case .loaded, .empty:
                return true
            case .cancelled:
                return false
            case .idle, .loading:
                break
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        switch waveformLoadState {
        case .loaded, .empty:
            return true
        default:
            return false
        }
    }

    static func projectOpenWaveformABItemStatusName(_ status: AVPlayerItem.Status?) -> String {
        switch status {
        case .readyToPlay:
            return "ready_to_play"
        case .failed:
            return "failed"
        case .unknown:
            return "unknown"
        case .none:
            return "no_item"
        @unknown default:
            return "unrecognized"
        }
    }

    static func projectOpenWaveformABNonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    /// Streaming SHA-256 so a multi-minute media file is hashed without loading it
    /// whole into memory.
    static func projectOpenWaveformABFileSHA256(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = (try? handle.read(upToCount: 1 << 20)) ?? nil
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Counts SRT cues by counting `-->` timing lines, matching the host analyzer's
    /// immutable-cue gate exactly.
    static func projectOpenWaveformABCueCount(_ url: URL) -> Int {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return -1 }
        return content.components(separatedBy: "-->").count - 1
    }

    /// Snaps a measured nominal frame rate to the nearest standard broadcast
    /// rational. A true 60000/1001 source resolves to exactly (60000, 1001); an
    /// off-spec source resolves to a non-matching rational the analyzer rejects.
    static func projectOpenWaveformABNominalFPSRatio(_ fps: Double) -> (numerator: Int, denominator: Int) {
        let candidates: [(Int, Int)] = [
            (60000, 1001), (30000, 1001), (24000, 1001),
            (24, 1), (25, 1), (30, 1), (50, 1), (60, 1)
        ]
        var best: (Int, Int)?
        var bestDelta = Double.greatestFiniteMagnitude
        for candidate in candidates {
            let value = Double(candidate.0) / Double(candidate.1)
            let delta = abs(value - fps)
            if delta < bestDelta {
                bestDelta = delta
                best = candidate
            }
        }
        if let best, bestDelta <= 0.05 {
            return (best.0, best.1)
        }
        return (Int((fps * 1000).rounded()), 1000)
    }
}

/// Main-actor accumulator for the during-load heartbeat-stall / RSS sampler. Kept
/// tiny and lock-free because it is only ever touched on the main actor (the plan
/// and its sampling task both run there).
@MainActor
final class ProjectOpenWaveformABLoadSampler {
    struct Summary {
        let sampleCount: Int
        let p50Ms: Double
        let p95Ms: Double
        let maxMs: Double
        let rssPeakKB: Int
    }

    private var stallSamplesMs: [Double] = []
    private var rssPeakKB: Int = 0
    private var running = true

    func isRunning() -> Bool { running }
    func stop() { running = false }

    func record(stallMs: Double, rssKB: Int) {
        stallSamplesMs.append(stallMs)
        rssPeakKB = max(rssPeakKB, rssKB)
    }

    func summary() -> Summary {
        Summary(
            sampleCount: stallSamplesMs.count,
            p50Ms: Self.percentile(stallSamplesMs, percentile: 50),
            p95Ms: Self.percentile(stallSamplesMs, percentile: 95),
            maxMs: stallSamplesMs.max() ?? 0,
            rssPeakKB: rssPeakKB
        )
    }

    private static func percentile(_ values: [Double], percentile: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let ordered = values.sorted()
        if ordered.count == 1 { return ordered[0] }
        let rank = (percentile / 100.0) * Double(ordered.count - 1)
        let low = Int(rank)
        let high = min(low + 1, ordered.count - 1)
        let frac = rank - Double(low)
        return ordered[low] + (ordered[high] - ordered[low]) * frac
    }
}
#endif
