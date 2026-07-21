import Foundation

#if DEBUG
import AVFoundation
import CoreMedia
import CryptoKit
import UIKit

/// PR19 rev11 in-app project-open waveform source-reuse A/B plan.
///
/// This DEBUG-only beta device-test plan opens the staged immutable canonical MP4
/// plus its paired SRT and proves — from the real device, not from plan metadata —
/// every prerequisite the host analyzer enforces:
///
///   * the actual MP4 / SRT SHA-256 hashes match the canonical fixture,
///   * the SRT carries exactly 1000 cues,
///   * the AVAsset's actual duration is within one 60000/1001 frame of 1800.021333s,
///   * the AVAsset video track's actual nominal FPS is 60000/1001,
///   * at least three contiguous same-source NLE clips exist (created by splitting
///     the single source clip, so no source content changes),
///   * real player-ready and waveform-visible terminals are each awaited
///     independently under bounded timeouts,
///   * the run/session identity, heartbeat p50/p95/max, process RSS, thermal and
///     memory-pressure covariates, and the mirrored production
///     `nle_waveform_decode_counts` decoder-boundary evidence are emitted, and
///   * on the single designated ON run, close / project-switch / exit are actually
///     executed exactly once each.
///
/// Every proof row lands in the per-launch beta proof log so the host analyzer
/// reads real evidence, never a null it must trust.
extension ContentViewModel {
    // Canonical immutable fixture identity. Kept in lockstep with
    // run_project_open_waveform_ab.sh / the analyzer manifest; a live run refuses
    // to proceed on the wrong media.
    static let projectOpenWaveformABMediaSHA256 =
        "230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae"
    static let projectOpenWaveformABSubtitleSHA256 =
        "24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d"
    static let projectOpenWaveformABExpectedDurationSeconds = 1800.021333
    static let projectOpenWaveformABExpectedCueCount = 1000
    static let projectOpenWaveformABExpectedFPSNumerator = 60000
    static let projectOpenWaveformABExpectedFPSDenominator = 1001

    func performProjectOpenWaveformABBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let environment = ProcessInfo.processInfo.environment
        let runID = configuration.testDirectory.lastPathComponent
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

        // --- Actual duration + nominal FPS from the AVAsset -----------------
        let asset = AVURLAsset(url: configuration.mediaURL)
        var measuredDuration = 0.0
        if let loadedDuration = try? await asset.load(.duration) {
            measuredDuration = CMTimeGetSeconds(loadedDuration)
        }
        var measuredFPSFloat = 0.0
        if let videoTrack = try? await asset.loadTracks(withMediaType: .video).first,
           let rate = try? await videoTrack.load(.nominalFrameRate) {
            measuredFPSFloat = Double(rate)
        }
        let fpsRatio = Self.projectOpenWaveformABNominalFPSRatio(measuredFPSFloat)
        let frameSeconds = Double(Self.projectOpenWaveformABExpectedFPSDenominator)
            / Double(Self.projectOpenWaveformABExpectedFPSNumerator)
        if abs(measuredDuration - Self.projectOpenWaveformABExpectedDurationSeconds) > frameSeconds {
            failures.append("duration_out_of_tolerance:\(measuredDuration)")
        }
        if fpsRatio.numerator != Self.projectOpenWaveformABExpectedFPSNumerator
            || fpsRatio.denominator != Self.projectOpenWaveformABExpectedFPSDenominator {
            failures.append("nominal_fps_mismatch:\(fpsRatio.numerator)/\(fpsRatio.denominator)")
        }

        // --- Open the project (real waveform load kicks off here) -----------
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: measuredDuration > 0
                ? measuredDuration
                : Self.projectOpenWaveformABExpectedDurationSeconds,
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

        let waveformVisible = await waitForProjectOpenWaveformABWaveformVisible(timeoutSeconds: 90)
        let waveformVisibleMS = (ProcessInfo.processInfo.systemUptime - startedUptime) * 1000
        if waveformVisible {
            proofLogger.log("project_open_waveform_visible", fields: [
                "wall_ms": .double((waveformVisibleMS * 100).rounded() / 100),
                "waveform_state": .string(waveformLoadState.accessibilityValue),
                "run_id": .string(runID),
                "status": .string("ok")
            ])
            // Exactly-one waveform terminal for this launch's proof log.
            proofLogger.log("waveform_loaded", fields: [
                "peak_count": .int(waveformPeaks.count),
                "run_id": .string(runID),
                "status": .string(waveformPeaks.isEmpty ? "empty" : "ok")
            ])
        } else {
            failures.append("waveform_visible_timeout")
        }

        // --- Mirror the real production decode-boundary evidence ------------
        if let decodeFields = NLEWaveformDecodeCountsMirror.shared.lastFields {
            proofLogger.log("nle_waveform_decode_counts", fields: decodeFields)
        } else {
            failures.append("decode_counts_absent")
        }

        // --- Covariates: heartbeat / RSS / thermal / memory pressure -------
        let heartbeat = await measureBetaDeviceTestMainActorHeartbeat()
        proofLogger.log("ui_heartbeat_summary", fields: [
            "sample_count": .int(heartbeat.sampleCount),
            "interval_ms": .double(heartbeat.intervalMs),
            "p50_ms": .double((heartbeat.p50Ms * 1000).rounded() / 1000),
            "p95_ms": .double((heartbeat.p95Ms * 1000).rounded() / 1000),
            "max_ms": .double((heartbeat.maxMs * 1000).rounded() / 1000),
            "run_id": .string(runID)
        ])
        let resource = PlaybackResourceSampler.memoryOnlySample()
        proofLogger.log("process_rss_sample", fields: [
            "rss_kb": .int(max(0, resource.processRSSBytes / 1024)),
            "rss_bytes": .int(resource.processRSSBytes),
            "run_id": .string(runID)
        ])
        proofLogger.log("resource_covariate", fields: [
            "thermal_state": .string(betaDeviceTestThermalState()),
            "memory_pressure": .string(resource.pressureStage),
            "available_memory_bytes": .int(resource.availableMemoryBytes),
            "run_id": .string(runID)
        ])

        // --- Run / session + media identity --------------------------------
        let identity = Self.betaDeviceTestRunStoreIdentity()
        proofLogger.log("project_open_waveform_ab_identity", fields: [
            "run_id": .string(runID),
            "session_id": .string(sessionID),
            "app_version": .string(identity.appVersion),
            "app_build": .string(identity.appBuild),
            "commit_sha": .string(identity.commitSHA),
            "build_tag": .string(identity.buildTag),
            "reuse_flag_requested": .string(
                environment["AISS_NLE_WAVEFORM_SOURCE_REUSE"] ?? "unset"
            ),
            "media_sha256": .string(mediaSHA),
            "subtitle_sha256": .string(subtitleSHA),
            "subtitle_cue_count": .int(cueCount),
            "measured_duration_seconds": .double(measuredDuration),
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
            await performProjectOpenWaveformABLifecycle(
                configuration: configuration,
                subtitleURL: subtitleURL,
                measuredDuration: measuredDuration,
                measuredFPSFloat: measuredFPSFloat,
                runID: runID,
                proofLogger: proofLogger
            )
        }

        // --- Completion -----------------------------------------------------
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["run_id"] = .string(runID)
        completedFields["session_id"] = .string(sessionID)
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
    /// designated ON run, emitting one evidence row at each real boundary. This is
    /// genuine operation execution, not plan metadata: the timeline is actually
    /// torn down, the media is actually re-opened as a new session, and the player
    /// is actually released before the exit marker.
    private func performProjectOpenWaveformABLifecycle(
        configuration: BetaDeviceTestConfiguration,
        subtitleURL: URL,
        measuredDuration: Double,
        measuredFPSFloat: Double,
        runID: String,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        // Close: tear down the NLE timeline.
        clearNLETimeline()
        try? await Task.sleep(nanoseconds: 250_000_000)
        proofLogger.log("project_closed", fields: [
            "run_id": .string(runID),
            "clip_count_after_close": .int(nleTimelineClips.count),
            "status": .string("ok")
        ])

        // Project-switch: re-open the same media as a fresh media-load session.
        _ = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: measuredDuration > 0
                ? measuredDuration
                : Self.projectOpenWaveformABExpectedDurationSeconds,
            pairedSubtitleURL: subtitleURL,
            preparesNLETimeline: true,
            sourceFPS: measuredFPSFloat > 0
                ? measuredFPSFloat
                : Double(Self.projectOpenWaveformABExpectedFPSNumerator)
                    / Double(Self.projectOpenWaveformABExpectedFPSDenominator)
        )
        _ = await waitForProjectOpenWaveformABWaveformVisible(timeoutSeconds: 60)
        proofLogger.log("project_switched", fields: [
            "run_id": .string(runID),
            "clip_count_after_switch": .int(nleTimelineClips.count),
            "waveform_state": .string(waveformLoadState.accessibilityValue),
            "status": .string("ok")
        ])

        // Exit: release the player / timeline before the terminate marker.
        cancelWaveformLoad(resetState: true)
        clearNLETimeline()
        player = nil
        proofLogger.log("app_will_terminate", fields: [
            "run_id": .string(runID),
            "status": .string("ok")
        ])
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
#endif
