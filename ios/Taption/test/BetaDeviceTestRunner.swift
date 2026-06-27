import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
import UIKit

private enum BetaDeviceTestPlan: String {
    case basicFeatures = "basic_features"
    case deviceRegression = "device_regression"
    case editorWorkflow = "editor_workflow"
    case nlePlayback = "nle_playback"
    case speechRecognition = "speech_recognition"
    case av1Route = "av1_route"
    case av1CancelCleanup = "av1_cancel_cleanup"
}

private struct BetaDeviceTestConfiguration {
    let plan: BetaDeviceTestPlan
    let testDirectory: URL
    let mediaURL: URL
    let proofLogURL: URL
    let duration: TimeInterval
    let playbackSeconds: TimeInterval
    let startDelaySeconds: TimeInterval
    let visualSnapshotsEnabled: Bool

    nonisolated static func make(
        environment: [String: String],
        fileManager: FileManager = .default
    ) -> BetaDeviceTestConfiguration {
        let planValue = Self.string(
            "TAPTION_BETA_DEVICE_TEST_PLAN",
            in: environment,
            defaultValue: environment["TAPTION_DEVICE_TEST_PLAN"] ?? "nle_playback"
        )
        let plan = BetaDeviceTestPlan(rawValue: planValue) ?? .nlePlayback
        let mediaFilename = Self.string(
            "TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME",
            in: environment,
            defaultValue: environment["TAPTION_NLE_PLAYBACK_DEVICE_PROOF_MEDIA_FILENAME"]
                ?? "taption-heydealer-first180s.mp4"
        )
        let logFilename = Self.string(
            "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME",
            in: environment,
            defaultValue: environment["TAPTION_NLE_PLAYBACK_DEVICE_PROOF_LOG_FILENAME"]
                ?? "beta-device-test.jsonl"
        )
        let duration = Self.double(
            "TAPTION_BETA_DEVICE_TEST_DURATION",
            in: environment,
            defaultValue: Self.double(
                "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_DURATION",
                in: environment,
                defaultValue: 180
            )
        )
        let playbackSeconds = Self.double(
            "TAPTION_BETA_DEVICE_TEST_PLAY_SECONDS",
            in: environment,
            defaultValue: Self.double(
                "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_PLAY_SECONDS",
                in: environment,
                defaultValue: 16
            )
        )
        let startDelaySeconds = Self.double(
            "TAPTION_BETA_DEVICE_TEST_START_DELAY",
            in: environment,
            defaultValue: Self.double(
                "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_START_DELAY",
                in: environment,
                defaultValue: 4
            )
        )
        let testDirectory = Self.testDirectory(fileManager: fileManager)
        let visualSnapshotsEnabled = Self.flag(
            "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS",
            in: environment,
            defaultValue: true
        )
        let mediaURL: URL
        if let path = environment["TAPTION_BETA_DEVICE_TEST_MEDIA_PATH"],
           !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            mediaURL = URL(fileURLWithPath: path)
        } else if let path = environment["TAPTION_NLE_PLAYBACK_DEVICE_PROOF_MEDIA_PATH"],
                  !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            mediaURL = URL(fileURLWithPath: path)
        } else {
            mediaURL = testDirectory.appendingPathComponent(mediaFilename, isDirectory: false)
        }
        return BetaDeviceTestConfiguration(
            plan: plan,
            testDirectory: testDirectory,
            mediaURL: mediaURL,
            proofLogURL: testDirectory.appendingPathComponent(logFilename, isDirectory: false),
            duration: duration,
            playbackSeconds: playbackSeconds,
            startDelaySeconds: startDelaySeconds,
            visualSnapshotsEnabled: visualSnapshotsEnabled
        )
    }

    private nonisolated static func testDirectory(fileManager: FileManager) -> URL {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return documents.appendingPathComponent("test", isDirectory: true)
    }

    private nonisolated static func string(
        _ key: String,
        in environment: [String: String],
        defaultValue: String
    ) -> String {
        guard let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return defaultValue
        }
        return value
    }

    private nonisolated static func double(
        _ key: String,
        in environment: [String: String],
        defaultValue: Double
    ) -> Double {
        guard let value = environment[key],
              let parsed = Double(value),
              parsed.isFinite,
              parsed >= 0 else {
            return defaultValue
        }
        return parsed
    }

    private nonisolated static func flag(
        _ key: String,
        in environment: [String: String],
        defaultValue: Bool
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

private final class BetaDeviceTestFileEventLogger: @unchecked Sendable {
    let outputURL: URL

    private let clock: @Sendable () -> Date
    private let lock = NSLock()
    private let encoder = JSONEncoder()

    init(outputURL: URL, clock: @escaping @Sendable () -> Date = Date.init) {
        self.outputURL = outputURL
        self.clock = clock
        encoder.outputFormatting = [.sortedKeys]
    }

    func reset() throws {
        lock.lock()
        defer { lock.unlock() }
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data().write(to: outputURL, options: .atomic)
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:]) {
        lock.lock()
        defer { lock.unlock() }

        do {
            var resolvedFields = fields
            if resolvedFields["automation_session_id"] == nil {
                resolvedFields["automation_session_id"] = .string(AutomationLogger.automationSessionID)
            }
            try FileManager.default.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let record = AutomationLogRecord(
                event: event,
                timestamp: AutomationLogger.timestampString(from: clock()),
                fields: resolvedFields
            )
            var data = try encoder.encode(record)
            data.append(0x0A)

            if FileManager.default.fileExists(atPath: outputURL.path) {
                let handle = try FileHandle(forWritingTo: outputURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: outputURL, options: .atomic)
            }
        } catch {
            print("Beta device test logger failed: \(error.localizedDescription)")
        }
    }
}

extension ContentViewModel {
    private static var didStartBetaDeviceTest = false

    nonisolated static func isBetaDeviceTestRequested(environment: [String: String]) -> Bool {
        betaDeviceTestFlag("TAPTION_BETA_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_NLE_PLAYBACK_DEVICE_PROOF", in: environment)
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

        let configuration = BetaDeviceTestConfiguration.make(environment: environment)
        Self.cleanBetaDeviceTestArtifacts(
            in: configuration.testDirectory,
            preservingMediaFilename: configuration.mediaURL.lastPathComponent
        )
        let proofLogger = BetaDeviceTestFileEventLogger(outputURL: configuration.proofLogURL)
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

        Task { [weak self] in
            await self?.performBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        }
    }

    private func performBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let fields = betaDeviceTestFields(configuration: configuration)
        logAutomation("beta_device_test_requested", fields: fields)
        proofLogger.log("beta_device_test_requested", fields: fields)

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
        case .nlePlayback:
            await performNLEPlaybackBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .speechRecognition:
            await performSpeechRecognitionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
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
        }
    }

    private static func cleanBetaDeviceTestArtifacts(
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

    private func performBasicFeaturesBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("basic_features")
        startFields["stage"] = .string("started")
        startFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        logAutomation("beta_device_test_basic_features_started", fields: startFields)
        proofLogger.log("beta_device_test_basic_features_started", fields: startFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 700_000_000)
        let cutBoundaryDetectionPassed = await waitForBetaDeviceTestCutBoundaryDetection(proofLogger: proofLogger)

        logBetaDeviceTestAssertion(
            "video_load",
            passed: FileManager.default.fileExists(atPath: configuration.mediaURL.path)
                && player != nil
                && videoState.totalFrames > 0
                && !subtitles.isEmpty,
            fields: [
                "media_file_exists": .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path)),
                "player_ready": .bool(player != nil),
                "total_frames": .int(videoState.totalFrames),
                "subtitle_count": .int(subtitles.count)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_video_loaded",
            configuration: configuration,
            proofLogger: proofLogger
        )

        betaDeviceTestVideoInfoProbeStatus = "requested"
        betaDeviceTestVideoInfoProbeRequestID = UUID()
        try? await Task.sleep(nanoseconds: 450_000_000)
        let videoInfoProbePassed = betaDeviceTestVideoInfoProbeStatus == "ok"
        logBetaDeviceTestAssertion(
            "video_info_popup",
            passed: videoInfoProbePassed,
            fields: [
                "probe_status": .string(betaDeviceTestVideoInfoProbeStatus),
                "source_name": .string(videoState.sourceName),
                "resolution": .string(videoState.sourceInfoText)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_video_info_popup",
            configuration: configuration,
            proofLogger: proofLogger
        )
        try? await Task.sleep(nanoseconds: 900_000_000)

        let frameDisplayText = FrameClockSync.clockText(
            frame: videoState.currentFrame,
            fps: videoState.normalizedFPS
        )
        logBetaDeviceTestAssertion(
            "frame_display",
            passed: !frameDisplayText.isEmpty && videoState.currentFrame == 0,
            fields: [
                "current_frame": .int(videoState.currentFrame),
                "frame_display_text": .string(frameDisplayText)
            ],
            proofLogger: proofLogger
        )

        let playheadTargetFrame = min(max(1, videoState.totalFrames / 20), max(1, videoState.totalFrames - 1))
        seek(toFrame: playheadTargetFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        logBetaDeviceTestAssertion(
            "playhead_seek",
            passed: videoState.currentFrame == playheadTargetFrame,
            fields: [
                "target_frame": .int(playheadTargetFrame),
                "actual_frame": .int(videoState.currentFrame)
            ],
            proofLogger: proofLogger
        )

        let globalCanvasTargetFrame = min(playheadTargetFrame + 45, max(1, videoState.totalFrames - 1))
        scrubTimelineNavigation(
            toFrame: globalCanvasTargetFrame,
            finished: false,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        scrubTimelineNavigation(
            toFrame: globalCanvasTargetFrame,
            finished: true,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        logBetaDeviceTestAssertion(
            "global_canvas_navigation",
            passed: videoState.currentFrame == globalCanvasTargetFrame,
            fields: [
                "target_frame": .int(globalCanvasTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "frame_mapping": .string("overview_fraction")
            ],
            proofLogger: proofLogger
        )

        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 900_000_000)
        let didStartPlayback = isPlaying
        logBetaDeviceTestAssertion(
            "playback_start",
            passed: didStartPlayback,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 350_000_000)
        logBetaDeviceTestAssertion(
            "playback_stop",
            passed: !isPlaying,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_playback_stopped",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let editSegmentID = subtitles.first(where: { !$0.isGap })?.id
        if let editSegmentID {
            selectedSubtitleID = editSegmentID
            betaDeviceTestEditModeProbeStatus = "requested"
            betaDeviceTestEditModeProbeSegmentID = editSegmentID
            betaDeviceTestEditModeProbeRequestID = UUID()
            try? await Task.sleep(nanoseconds: 900_000_000)
        }
        logBetaDeviceTestAssertion(
            "edit_mode_probe",
            passed: betaDeviceTestEditModeProbeStatus == "ok",
            fields: [
                "segment_id": .string(editSegmentID?.uuidString ?? ""),
                "probe_status": .string(betaDeviceTestEditModeProbeStatus)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_edit_mode",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let orderedRealSubtitles = subtitles
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
        let boundarySegmentID = orderedRealSubtitles.first?.id
        let boundaryOriginalEndFrame = orderedRealSubtitles.first.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
        } ?? -1
        let boundaryNextStartFrame = orderedRealSubtitles.dropFirst().first.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        } ?? videoState.totalFrames
        let boundaryTargetFrame = max(
            boundaryOriginalEndFrame,
            min(boundaryOriginalEndFrame + 16, max(boundaryOriginalEndFrame, boundaryNextStartFrame - 1))
        )
        var boundaryPassed = false
        var boundaryResultFrame = -1
        if let boundarySegmentID {
            beginSubtitleBoundaryDrag(segmentID: boundarySegmentID, edge: .end, behavior: .singleEdge)
            finishSubtitleBoundaryDrag(
                segmentID: boundarySegmentID,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: boundaryTargetFrame
            )
            boundaryResultFrame = subtitles.first(where: { $0.id == boundarySegmentID }).map {
                FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
            } ?? -1
            boundaryPassed = boundaryTargetFrame > boundaryOriginalEndFrame
                && boundaryResultFrame > boundaryOriginalEndFrame
                && boundaryResultFrame <= boundaryNextStartFrame
        }
        logBetaDeviceTestAssertion(
            "subtitle_segment_boundary_adjustment",
            passed: boundaryPassed,
            fields: [
                "segment_id": .string(boundarySegmentID?.uuidString ?? ""),
                "original_end_frame": .int(boundaryOriginalEndFrame),
                "next_start_frame": .int(boundaryNextStartFrame),
                "expected_end_frame": .int(boundaryTargetFrame),
                "actual_end_frame": .int(boundaryResultFrame),
                "accepts_snap_to_next_start": .bool(true)
            ],
            proofLogger: proofLogger
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("basic_features")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["current_frame"] = .int(videoState.currentFrame)
        completedFields["is_playing"] = .bool(isPlaying)
        completedFields["edit_mode_probe_status"] = .string(betaDeviceTestEditModeProbeStatus)
        completedFields["video_info_probe_status"] = .string(betaDeviceTestVideoInfoProbeStatus)
        completedFields["cut_boundary_detection_passed"] = .bool(cutBoundaryDetectionPassed)
        completedFields["cut_boundary_detection_status"] = .string(cutBoundaryDetectionLastStatus)
        completedFields["cut_boundary_detection_sample_count"] = .int(cutBoundaryDetectionLastSampleCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        let passed = anomalies.isEmpty
            && !isPlaying
            && betaDeviceTestEditModeProbeStatus == "ok"
            && videoInfoProbePassed
            && cutBoundaryDetectionPassed
            && boundaryPassed
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_basic_features_completed", fields: completedFields)
        proofLogger.log("beta_device_test_basic_features_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    private func performEditorWorkflowBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 700_000_000)

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("editor_workflow")
        startFields["stage"] = .string("started")
        startFields["subtitle_count"] = .int(subtitles.count)
        logAutomation("beta_device_test_editor_workflow_started", fields: startFields)
        proofLogger.log("beta_device_test_editor_workflow_started", fields: startFields)
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_initial",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let boundaryLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Boundary left", source: "Beta Device Test")
        let boundaryRight = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Boundary right", source: "Beta Device Test")
        subtitles = [boundaryLeft, boundaryRight]
        selectedSubtitleID = boundaryLeft.id
        beginSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge)
        finishSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge, targetFrame: 45)
        let boundaryResult = subtitles.first(where: { $0.id == boundaryLeft.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
        } ?? -1
        let boundaryPassed = boundaryResult == 45
        logBetaDeviceTestAssertion(
            "boundary_resize",
            passed: boundaryPassed,
            fields: [
                "expected_end_frame": .int(45),
                "actual_end_frame": .int(boundaryResult)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_boundary_resize",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous", source: "Beta Device Test")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Move me", source: "Beta Device Test")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next", source: "Beta Device Test")
        subtitles = [previous, current, next]
        selectedSubtitleID = current.id
        beginSubtitleSegmentMove(segmentID: current.id)
        finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)
        let moveResult = subtitles.first(where: { $0.id == current.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        } ?? -1
        let movePassed = moveResult == 30
        logBetaDeviceTestAssertion(
            "segment_move",
            passed: movePassed,
            fields: [
                "expected_start_frame": .int(30),
                "actual_start_frame": .int(moveResult)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_segment_move",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        let assertionFailureCount = [boundaryPassed, movePassed].filter { !$0 }.count
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("editor_workflow")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["selected_subtitle_id"] = .string(selectedSubtitleID?.uuidString ?? "")
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(anomalies.isEmpty && assertionFailureCount == 0 ? "ok" : "failed")
        logAutomation("beta_device_test_editor_workflow_completed", fields: completedFields)
        proofLogger.log("beta_device_test_editor_workflow_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    private func performSpeechRecognitionBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 500_000_000)

        let sourceLabel = SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: "ko-KR"
        )
        let recognized = [
            SubtitleSegment(index: 1, start: 0.25, end: 1.8, text: "beta speech recognition one", source: sourceLabel),
            SubtitleSegment(index: 2, start: 2.2, end: 4.0, text: "beta speech recognition two", source: sourceLabel),
            SubtitleSegment(index: 3, start: 4.3, end: 6.2, text: "beta speech recognition three", source: sourceLabel)
        ]
        applySpeechAutoCaptionSegments(recognized, sourceLabel: sourceLabel)
        await captureBetaDeviceTestVisualSnapshot(
            label: "speech_recognition_applied",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        let nonEmptyTextCount = subtitles.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        let sourceMatches = subtitles.allSatisfy { $0.source == sourceLabel }
        let passed = anomalies.isEmpty && subtitles.count == recognized.count && nonEmptyTextCount == recognized.count && sourceMatches
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("speech_recognition")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        fields["recognized_fixture_count"] = .int(recognized.count)
        fields["subtitle_count"] = .int(subtitles.count)
        fields["non_empty_text_count"] = .int(nonEmptyTextCount)
        fields["source_label"] = .string(sourceLabel)
        fields["source_matches"] = .bool(sourceMatches)
        fields["anomaly_count"] = .int(anomalies.count)
        fields["anomalies"] = .string(anomalies.joined(separator: ","))
        fields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_speech_recognition_completed", fields: fields)
        proofLogger.log("beta_device_test_speech_recognition_completed", fields: fields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
        }
    }

    private func performNLEPlaybackBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let clampedStartDelaySeconds = min(max(0, configuration.startDelaySeconds), 10)
        if clampedStartDelaySeconds > 0 {
            try? await Task.sleep(nanoseconds: UInt64(clampedStartDelaySeconds * 1_000_000_000))
        }

        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            let fields = betaDeviceTestFailureFields(
                stage: "media_missing",
                error: configuration.mediaURL.path,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 1_000_000_000)

        var requestedFields = betaDeviceTestFields(configuration: configuration)
        requestedFields.merge(betaDeviceTestPlayerFields()) { _, new in new }
        requestedFields["subtitle_count"] = .int(subtitles.count)
        requestedFields["playback_preview_ready"] = .bool(player != nil)
        logAutomation("media_codec_route_diagnostic", fields: requestedFields)
        logAutomation("beta_device_test_media_ready", fields: requestedFields)
        proofLogger.log("beta_device_test_media_ready", fields: requestedFields)

        guard player?.currentItem?.status != .failed else {
            let fields = betaDeviceTestFailureFields(
                stage: "player_item_failed",
                error: player?.currentItem?.error?.localizedDescription ?? "unknown",
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        seek(toFrame: 0, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 750_000_000)
        logAutomation("beta_device_test_player_ready", fields: betaDeviceTestPlayerFields())
        proofLogger.log("beta_device_test_player_ready", fields: betaDeviceTestPlayerFields())
        await captureBetaDeviceTestVisualSnapshot(
            label: "playback_ready",
            configuration: configuration,
            proofLogger: proofLogger
        )

        togglePlayback(preservingSelectionForEditing: true)
        var startedFields = betaDeviceTestPlayerFields()
        startedFields["playback_active_after_start"] = .bool(isPlaying)
        startedFields["current_frame"] = .int(videoState.currentFrame)
        startedFields["status"] = .string(isPlaying ? "ok" : "not_playing")
        logAutomation("beta_device_test_playback_started", fields: startedFields)
        proofLogger.log("beta_device_test_playback_started", fields: startedFields)

        let clampedPlaybackSeconds = min(max(1, configuration.playbackSeconds), 30)
        try? await Task.sleep(nanoseconds: UInt64(clampedPlaybackSeconds * 1_000_000_000))
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        try? await Task.sleep(nanoseconds: 250_000_000)
        logPlaybackSwiftUIPublishBudgetSample()
        await captureBetaDeviceTestVisualSnapshot(
            label: "playback_completed",
            configuration: configuration,
            proofLogger: proofLogger
        )

        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields.merge(betaDeviceTestPlayerFields()) { _, new in new }
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["requested_playback_sec"] = .double(clampedPlaybackSeconds)
        completedFields["current_frame"] = .int(videoState.currentFrame)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["is_playing"] = .bool(isPlaying)
        let anomalies = betaDeviceTestTimelineAnomalies()
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(anomalies.isEmpty ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func performAV1RouteBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            let fields = betaDeviceTestFailureFields(
                stage: "media_missing",
                error: configuration.mediaURL.path,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        let cleanedGeneratedOutputs = cleanBetaDeviceTestAV1GeneratedOutputs(
            for: configuration.mediaURL,
            in: configuration.testDirectory
        )
        var startedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        startedFields["workflow"] = .string("av1_route")
        startedFields["stage"] = .string("started")
        startedFields["thermal_state_start"] = .string(betaDeviceTestThermalState())
        startedFields["cleaned_generated_output_count"] = .int(cleanedGeneratedOutputs.count)
        logAutomation("beta_device_test_av1_route_started", fields: startedFields)
        proofLogger.log("beta_device_test_av1_route_started", fields: startedFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        let sourceIsAV1 = await detectAV1Codec(in: Self.previewAsset(for: configuration.mediaURL))
        logBetaDeviceTestAssertion(
            "av1_source_detected",
            passed: sourceIsAV1,
            fields: [
                "source_path": .string(configuration.mediaURL.lastPathComponent),
                "source_codec_expected": .string("av1")
            ],
            proofLogger: proofLogger
        )
        guard sourceIsAV1 else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_route")
            fields["status"] = .string("failed")
            fields["reason"] = .string("source_not_av1")
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        loadVideoDirectlyIfAllowed(
            from: configuration.mediaURL,
            displayName: configuration.mediaURL.lastPathComponent,
            skipAV1Prompt: false
        )

        let promptAppeared = await waitForBetaDeviceTestAV1Prompt(timeout: 15)
        logBetaDeviceTestAssertion(
            "av1_prompt_presented",
            passed: promptAppeared,
            fields: [
                "prompt_present": .bool(av1TranscodingPrompt != nil),
                "selected_source": .string(av1TranscodingPrompt?.displayName ?? "")
            ],
            proofLogger: proofLogger
        )
        guard promptAppeared else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_route")
            fields["status"] = .string("failed")
            fields["reason"] = .string("prompt_timeout")
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        confirmAV1Transcoding()
        let timeout = max(45, min(360, configuration.duration * 5))
        let transcodeWait = await waitForBetaDeviceTestAV1TranscodeCompletion(timeout: timeout)
        let transcodeElapsed = ProcessInfo.processInfo.systemUptime - startedUptime
        let outputURL = selectedVideoURL
        let outputCodec = await betaDeviceTestFirstVideoCodecFourCC(outputURL)
        let outputDuration = await betaDeviceTestVideoDuration(outputURL)
        let outputArtifactURL = copyBetaDeviceTestAV1OutputIfPossible(
            outputURL,
            to: configuration.testDirectory
        )
        let outputIsHEVC = ["hvc1", "hev1"].contains(outputCodec)
        let outputLoaded = transcodeWait
            && outputIsHEVC
            && outputURL != nil
            && outputURL?.standardizedFileURL != configuration.mediaURL.standardizedFileURL
            && player != nil
            && videoState.totalFrames > 0

        logBetaDeviceTestAssertion(
            "av1_transcode_completed",
            passed: transcodeWait && outputURL != nil,
            fields: [
                "transcode_elapsed_sec": .double(transcodeElapsed),
                "progress": .double(av1TranscodingProgress),
                "is_transcoding": .bool(isAV1TranscodingInProgress),
                "output_filename": .string(outputURL.map(AutomationLogger.pathTail) ?? "")
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_output_codec_hevc",
            passed: outputIsHEVC,
            fields: [
                "output_codec_fourcc": .string(outputCodec ?? ""),
                "output_duration_sec": .double(outputDuration ?? -1),
                "output_file_size_bytes": .int(Self.betaDeviceTestFileSize(outputURL) ?? -1)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_output_loaded_for_editing",
            passed: outputLoaded,
            fields: [
                "player_ready": .bool(player != nil),
                "total_frames": .int(videoState.totalFrames),
                "duration_sec": .double(videoState.duration),
                "selected_output_differs_from_source": .bool(outputURL?.standardizedFileURL != configuration.mediaURL.standardizedFileURL)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_output_artifact_copied",
            passed: outputArtifactURL != nil,
            fields: [
                "artifact_filename": .string(outputArtifactURL?.lastPathComponent ?? ""),
                "artifact_file_size_bytes": .int(Self.betaDeviceTestFileSize(outputArtifactURL) ?? -1)
            ],
            proofLogger: proofLogger
        )

        await captureBetaDeviceTestVisualSnapshot(
            label: "av1_route_loaded",
            configuration: configuration,
            proofLogger: proofLogger
        )

        var completedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        completedFields["workflow"] = .string("av1_route")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["transcode_elapsed_sec"] = .double(transcodeElapsed)
        completedFields["output_codec_fourcc"] = .string(outputCodec ?? "")
        completedFields["output_duration_sec"] = .double(outputDuration ?? -1)
        completedFields["output_file_size_bytes"] = .int(Self.betaDeviceTestFileSize(outputURL) ?? -1)
        completedFields["artifact_filename"] = .string(outputArtifactURL?.lastPathComponent ?? "")
        completedFields["thermal_state_end"] = .string(betaDeviceTestThermalState())
        completedFields["player_ready"] = .bool(player != nil)
        completedFields["total_frames"] = .int(videoState.totalFrames)
        completedFields["status"] = .string(outputLoaded && outputArtifactURL != nil ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func performAV1CancelCleanupBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            let fields = betaDeviceTestFailureFields(
                stage: "media_missing",
                error: configuration.mediaURL.path,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        let cleanedGeneratedOutputs = cleanBetaDeviceTestAV1GeneratedOutputs(
            for: configuration.mediaURL,
            in: configuration.testDirectory
        )
        let tempFilesBefore = betaDeviceTestAV1TranscodeTempFilenames()
        let selectedURLBeforeCancel = selectedVideoURL
        var startedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        startedFields["workflow"] = .string("av1_cancel_cleanup")
        startedFields["stage"] = .string("started")
        startedFields["thermal_state_start"] = .string(betaDeviceTestThermalState())
        startedFields["cleaned_generated_output_count"] = .int(cleanedGeneratedOutputs.count)
        startedFields["cleaned_generated_output_filenames"] = .string(cleanedGeneratedOutputs.filenames)
        startedFields["temp_file_count_before"] = .int(tempFilesBefore.count)
        logAutomation("beta_device_test_av1_cancel_cleanup_started", fields: startedFields)
        proofLogger.log("beta_device_test_av1_cancel_cleanup_started", fields: startedFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        let sourceIsAV1 = await detectAV1Codec(in: Self.previewAsset(for: configuration.mediaURL))
        logBetaDeviceTestAssertion(
            "av1_source_detected",
            passed: sourceIsAV1,
            fields: [
                "source_path": .string(configuration.mediaURL.lastPathComponent),
                "source_codec_expected": .string("av1")
            ],
            proofLogger: proofLogger
        )
        guard sourceIsAV1 else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_cancel_cleanup")
            fields["status"] = .string("failed")
            fields["reason"] = .string("source_not_av1")
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        loadVideoDirectlyIfAllowed(
            from: configuration.mediaURL,
            displayName: configuration.mediaURL.lastPathComponent,
            skipAV1Prompt: false
        )

        let promptAppeared = await waitForBetaDeviceTestAV1Prompt(timeout: 15)
        logBetaDeviceTestAssertion(
            "av1_prompt_presented",
            passed: promptAppeared,
            fields: [
                "prompt_present": .bool(av1TranscodingPrompt != nil),
                "selected_source": .string(av1TranscodingPrompt?.displayName ?? "")
            ],
            proofLogger: proofLogger
        )
        guard promptAppeared else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_cancel_cleanup")
            fields["status"] = .string("failed")
            fields["reason"] = .string("prompt_timeout")
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        confirmAV1Transcoding()
        let startState = await waitForBetaDeviceTestAV1TranscodeStart(timeout: 30)
        let outputURLAtCancel = startState.outputURL
        logBetaDeviceTestAssertion(
            "av1_transcode_started_before_cancel",
            passed: startState.started && outputURLAtCancel != nil,
            fields: [
                "is_transcoding": .bool(isAV1TranscodingInProgress),
                "progress": .double(startState.progress),
                "output_filename": .string(outputURLAtCancel.map(AutomationLogger.pathTail) ?? "")
            ],
            proofLogger: proofLogger
        )

        cancelAV1TranscodingActive()
        let settleState = await waitForBetaDeviceTestAV1CancellationSettle(
            outputURL: outputURLAtCancel,
            tempFilesBefore: tempFilesBefore,
            timeout: 12
        )
        let selectedURLAfterCancel = selectedVideoURL
        let selectedVideoUnchanged = selectedURLAfterCancel?.standardizedFileURL
            == selectedURLBeforeCancel?.standardizedFileURL

        logBetaDeviceTestAssertion(
            "av1_cancel_state_cleared",
            passed: settleState.settled,
            fields: [
                "prompt_present": .bool(av1TranscodingPrompt != nil),
                "is_transcoding": .bool(isAV1TranscodingInProgress),
                "active_task_present": .bool(activeAV1TranscodeTask != nil),
                "active_service_present": .bool(activeAV1TranscodeService != nil),
                "progress": .double(av1TranscodingProgress)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_cancel_output_removed",
            passed: outputURLAtCancel != nil && !settleState.outputExistsAfterCancel,
            fields: [
                "output_filename": .string(outputURLAtCancel.map(AutomationLogger.pathTail) ?? ""),
                "output_exists_after_cancel": .bool(settleState.outputExistsAfterCancel)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_cancel_temp_cleanup",
            passed: settleState.newTempFilesAfterCancel.isEmpty,
            fields: [
                "new_temp_file_count_after_cancel": .int(settleState.newTempFilesAfterCancel.count),
                "new_temp_filenames_after_cancel": .string(Self.betaDeviceTestJoinedFilenames(settleState.newTempFilesAfterCancel))
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_cancel_did_not_load_output",
            passed: selectedVideoUnchanged,
            fields: [
                "selected_before": .string(selectedURLBeforeCancel.map(AutomationLogger.pathTail) ?? ""),
                "selected_after": .string(selectedURLAfterCancel.map(AutomationLogger.pathTail) ?? "")
            ],
            proofLogger: proofLogger
        )

        await captureBetaDeviceTestVisualSnapshot(
            label: "av1_cancel_cleanup_settled",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let passed = startState.started
            && outputURLAtCancel != nil
            && settleState.settled
            && !settleState.outputExistsAfterCancel
            && settleState.newTempFilesAfterCancel.isEmpty
            && selectedVideoUnchanged
        var completedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        completedFields["workflow"] = .string("av1_cancel_cleanup")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["progress_at_cancel"] = .double(startState.progress)
        completedFields["output_filename"] = .string(outputURLAtCancel.map(AutomationLogger.pathTail) ?? "")
        completedFields["new_temp_file_count_after_cancel"] = .int(settleState.newTempFilesAfterCancel.count)
        completedFields["thermal_state_end"] = .string(betaDeviceTestThermalState())
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func prepareBetaDeviceTestMedia(mediaURL: URL, duration: TimeInterval) {
        selectedVideoURL = mediaURL
        selectedPhotoLibraryVideoIdentifier = nil
        let fps: Double = 30
        player = playbackController.preparePlayer(
            for: mediaURL,
            disablePlayer: false,
            sourceFPS: fps,
            onTimeUpdate: { [weak self] currentTime, _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.syncPlaybackState(currentTime: currentTime)
                    self.setPlaybackActive(self.playbackController.isPlaying)
                }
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
        subtitles = Self.betaDeviceTestSubtitles(duration: duration)
        selectedSubtitleID = subtitles.first?.id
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
    }

    private func waitForBetaDeviceTestCutBoundaryDetection(
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + 12
        while cutBoundaryDetectionTask != nil && ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        let terminalStatuses = Set(["ok", "empty_no_detected_cuts", "skipped"])
        let passed = terminalStatuses.contains(cutBoundaryDetectionLastStatus)
            && cutBoundaryDetectionTask == nil
            && cutBoundaryDetectionLastSampleCount > 0
        logBetaDeviceTestAssertion(
            "background_cut_detection",
            passed: passed,
            fields: [
                "scan_status": .string(cutBoundaryDetectionLastStatus),
                "sample_count": .int(cutBoundaryDetectionLastSampleCount),
                "candidate_count": .int(timelineCutBoundaryCandidates.count),
                "cut_exact_candidate_count": .int(timelineCutBoundaryCandidates.exactCount),
                "cut_detected_candidate_count": .int(timelineCutBoundaryCandidates.detectedCount),
                "drag_time_analysis_count": .int(0)
            ],
            proofLogger: proofLogger
        )
        return passed
    }

    private func betaDeviceTestFields(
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
                "status": .string("started")
            ],
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: .mp4
        )
        fields["proof_kind"] = .string("beta_device_test")
        return fields
    }

    private func logBetaDeviceTestAssertion(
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

    private func betaDeviceTestBlockingSurfaceFields() -> [String: AutomationLogValue] {
        [
            "launch_interstitial_blocking": .bool(isLaunchInterstitialBlocking),
            "launch_interstitial_requested": .bool(didRequestLaunchInterstitial),
            "launch_interstitial_ordering_resolved": .bool(didResolveLaunchInterstitialOrdering),
            "import_repair_prompt_present": .bool(subtitleImportRepairPrompt != nil),
            "speaker_save_prompt_present": .bool(subtitleSpeakerSavePrompt != nil)
        ]
    }

    private func clearBetaDeviceTestBlockingSurfaces(
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let before = betaDeviceTestBlockingSurfaceFields()
        if isLaunchInterstitialBlocking {
            resolveLaunchInterstitialOrdering()
        }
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

    private func betaDeviceTestTimelineAnomalies() -> [String] {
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

    private func captureBetaDeviceTestVisualSnapshot(
        label: String,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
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
            do {
                guard let window = Self.betaDeviceTestKeyWindow() else {
                    fields["status"] = .string("failed")
                    fields["reason"] = .string("missing_window")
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

    private func betaDeviceTestFailureFields(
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

    private func betaDeviceTestPlayerFields() -> [String: AutomationLogValue] {
        guard let player else {
            return [
                "player_ready": .bool(false),
                "player_rate": .double(0),
                "time_control_status": .string("none"),
                "item_status": .string("none")
            ]
        }
        let item = player.currentItem
        var fields: [String: AutomationLogValue] = [
            "player_ready": .bool(true),
            "player_rate": .double(Double(player.rate)),
            "time_control_status": .string(Self.betaDeviceTestTimeControlStatus(player.timeControlStatus)),
            "reason_for_waiting": .string(player.reasonForWaitingToPlay?.rawValue ?? "none"),
            "item_status": .string(Self.betaDeviceTestItemStatus(item?.status)),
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

    private func waitForBetaDeviceTestAV1Prompt(timeout: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if av1TranscodingPrompt != nil {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return av1TranscodingPrompt != nil
    }

    private func waitForBetaDeviceTestAV1TranscodeCompletion(timeout: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if !isAV1TranscodingInProgress,
               av1TranscodingPrompt == nil,
               selectedVideoURL != nil,
               player != nil,
               videoState.totalFrames > 0 {
                return true
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        return false
    }

    private func waitForBetaDeviceTestAV1TranscodeStart(
        timeout: TimeInterval
    ) async -> (started: Bool, outputURL: URL?, progress: Double) {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            let outputURL = activeAV1TranscodeService?.activeOutputURL
            if isAV1TranscodingInProgress,
               av1TranscodingPrompt == nil,
               outputURL != nil {
                return (true, outputURL, av1TranscodingProgress)
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return (
            isAV1TranscodingInProgress,
            activeAV1TranscodeService?.activeOutputURL,
            av1TranscodingProgress
        )
    }

    private func waitForBetaDeviceTestAV1CancellationSettle(
        outputURL: URL?,
        tempFilesBefore: Set<String>,
        timeout: TimeInterval
    ) async -> (settled: Bool, outputExistsAfterCancel: Bool, newTempFilesAfterCancel: Set<String>) {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var stableSince: TimeInterval?
        var latestOutputExists = outputURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        var latestNewTempFiles: Set<String> = []

        while ProcessInfo.processInfo.systemUptime < deadline {
            latestOutputExists = outputURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            latestNewTempFiles = betaDeviceTestAV1TranscodeTempFilenames().subtracting(tempFilesBefore)
            let stateCleared = !isAV1TranscodingInProgress
                && av1TranscodingPrompt == nil
                && activeAV1TranscodeTask == nil
                && activeAV1TranscodeService == nil
                && av1TranscodingProgress == 0
            let clean = stateCleared && !latestOutputExists && latestNewTempFiles.isEmpty
            let now = ProcessInfo.processInfo.systemUptime
            if clean {
                if stableSince == nil {
                    stableSince = now
                }
                if let stableSince, now - stableSince >= 1.0 {
                    return (true, latestOutputExists, latestNewTempFiles)
                }
            } else {
                stableSince = nil
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }

        return (false, latestOutputExists, latestNewTempFiles)
    }

    private func betaDeviceTestAV1TranscodeTempFilenames() -> Set<String> {
        let directory = TaptionTemporaryWorkspace.videoCompatibilityDirectory()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return Set(
            files
                .map(\.lastPathComponent)
                .filter { $0.hasPrefix("transcoded_") }
        )
    }

    private func cleanBetaDeviceTestAV1GeneratedOutputs(
        for sourceURL: URL,
        in testDirectory: URL
    ) -> (count: Int, filenames: String) {
        guard sourceURL.deletingLastPathComponent().standardizedFileURL == testDirectory.standardizedFileURL,
              let files = try? FileManager.default.contentsOfDirectory(
                at: testDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
              ) else {
            return (0, "")
        }
        let sourceStem = sourceURL.deletingPathExtension().lastPathComponent
        let generatedPrefix = "\(sourceStem)_HEVC"
        var removedFilenames: [String] = []
        for file in files {
            let filename = file.lastPathComponent
            guard filename.hasPrefix(generatedPrefix),
                  file.pathExtension.lowercased() == "mp4" else {
                continue
            }
            do {
                try FileManager.default.removeItem(at: file)
                removedFilenames.append(filename)
            } catch {
                logAutomation(
                    "beta_device_test_av1_generated_output_cleanup_failed",
                    fields: [
                        "status": .string("failed"),
                        "filename": .string(filename),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
        return (removedFilenames.count, removedFilenames.sorted().joined(separator: ","))
    }

    private nonisolated static func betaDeviceTestJoinedFilenames(_ filenames: Set<String>) -> String {
        filenames.sorted().joined(separator: ",")
    }

    private func copyBetaDeviceTestAV1OutputIfPossible(
        _ outputURL: URL?,
        to directory: URL
    ) -> URL? {
        guard let outputURL,
              FileManager.default.fileExists(atPath: outputURL.path) else {
            return nil
        }
        let destinationURL = directory.appendingPathComponent(
            "beta-device-test-av1-hevc-output.mp4",
            isDirectory: false
        )
        do {
            try FileManager.default.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: outputURL, to: destinationURL)
            return destinationURL
        } catch {
            logAutomation(
                "beta_device_test_av1_output_copy_failed",
                fields: [
                    "status": .string("failed"),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return nil
        }
    }

    private func betaDeviceTestFirstVideoCodecFourCC(_ url: URL?) async -> String? {
        guard let url else { return nil }
        let asset = AVURLAsset(url: url)
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first,
              let formatDescription = try? await videoTrack.load(.formatDescriptions).first else {
            return nil
        }
        return Self.betaDeviceTestFourCharacterCode(CMFormatDescriptionGetMediaSubType(formatDescription))
    }

    private func betaDeviceTestVideoDuration(_ url: URL?) async -> Double? {
        guard let url else { return nil }
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds,
              duration.isFinite else {
            return nil
        }
        return duration
    }

    private nonisolated static func betaDeviceTestFourCharacterCode(_ code: FourCharCode) -> String {
        String(bytes: [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ], encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            .lowercased() ?? ""
    }

    private nonisolated func betaDeviceTestThermalState() -> String {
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

    private nonisolated static func betaDeviceTestSubtitles(duration: TimeInterval) -> [SubtitleSegment] {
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

    private nonisolated static func betaDeviceTestFileSize(_ url: URL) -> Int? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]) else {
            return nil
        }
        return values.fileSize
    }

    private nonisolated static func betaDeviceTestFileSize(_ url: URL?) -> Int? {
        guard let url else { return nil }
        return betaDeviceTestFileSize(url)
    }

    private nonisolated static func betaDeviceTestItemStatus(_ status: AVPlayerItem.Status?) -> String {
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

    private nonisolated static func betaDeviceTestTimeControlStatus(_ status: AVPlayer.TimeControlStatus) -> String {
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

    private nonisolated static func betaDeviceTestFlag(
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

    func runBetaDeviceTestIfRequested(environment: [String: String]) {}
}
#endif
