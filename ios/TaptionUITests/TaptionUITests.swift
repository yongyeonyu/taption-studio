//
//  TaptionUITests.swift
//  TaptionUITests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import Foundation
import XCTest

final class TaptionUITests: XCTestCase {
    private let localVideoPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    private let localSrtPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt"
    private let longScrollbarSrtPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/subtitle_editor_scrollbar_long.srt"
    private let subtitleChromeGapRestoreSrtPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/subtitle_chrome_gap_restore_repro.srt"
    private let ipadBurstReproBenchVideoPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    private let ipadBurstReproSrtPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/ipad_keyboard_burst_repro.srt"
    private let longReproVideoPath = "/Users/u_mo_c/Library/Application Support/AI Subtitle Studio/dataset/video_preview_cache/X5_시승기_후반_b412cadc4a33d21adff5_preview_720p_hevc.mp4"
    private let longReproSrtPath = "/Users/u_mo_c/Library/Application Support/AI Subtitle Studio/projects/X5_시승기_후반.assets/subtitles/final.srt"
    private let firstSubtitleText = "감사합니다"
    private let openFileTitle = "File"
    private let videoTitle = "Video"
    private let voiceLiveVADTitle = "Live VAD"
    private let voiceMarkStartTitle = "Mark Start"
    private let saveTitle = "Save"
    private let settingsTitle = "Settings"
    private let addRowTitle = "Row"
    private let addSubTitle = "Cap"
    private let captionTitle = "Caption"
    private let helpTitle = "Help"
    private let exitTitle = "Exit"
    private let seekZeroTitle = "Zero"
    private var currentDiagnosticsStartDate: Date?
    private var currentDiagnosticsRootURL: URL?

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    private func makeUITestApplication(
        forceKeyboardLayout: Bool = false,
        forceHelpScreen: Bool = false,
        preloadLocalFixture: Bool = true,
        maxPreloadSegments: String = "40",
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication()
        let diagnosticsRoot: URL = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_LOG_ROOT"].map { containerPath in
            URL(fileURLWithPath: containerPath, isDirectory: true)
                .appendingPathComponent("tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
        } ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionUITestDiagnostics", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        currentDiagnosticsRootURL = diagnosticsRoot
        try? FileManager.default.removeItem(at: diagnosticsRoot)
        try? FileManager.default.createDirectory(
            at: diagnosticsRoot,
            withIntermediateDirectories: true
        )
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = diagnosticsRoot
            .appendingPathComponent("latest.jsonl", isDirectory: false)
            .path
        app.launchEnvironment["AISS_INTERACTION_LOG_PATH"] = diagnosticsRoot
            .appendingPathComponent("input.jsonl", isDirectory: false)
            .path
        if preloadLocalFixture {
            app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
            app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = maxPreloadSegments
            app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
            app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        }
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        if forceKeyboardLayout {
            app.launchEnvironment["AISS_FORCE_KEYBOARD_LAYOUT"] = "1"
        }
        if forceHelpScreen {
            app.launchEnvironment["AISS_FORCE_HELP_SCREEN"] = "1"
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        currentDiagnosticsStartDate = Date().addingTimeInterval(-0.25)
        return app
    }

    private func launchAppWithLocalFixture(
        forceKeyboardLayout: Bool = false,
        forceHelpScreen: Bool = false,
        maxPreloadSegments: String = "40",
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = makeUITestApplication(
            forceKeyboardLayout: forceKeyboardLayout,
            forceHelpScreen: forceHelpScreen,
            preloadLocalFixture: true,
            maxPreloadSegments: maxPreloadSegments,
            extraEnvironment: extraEnvironment
        )
        app.launch()
        return app
    }

    private func launchAppFromHome(
        forceKeyboardLayout: Bool = false,
        forceHelpScreen: Bool = false,
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = makeUITestApplication(
            forceKeyboardLayout: forceKeyboardLayout,
            forceHelpScreen: forceHelpScreen,
            preloadLocalFixture: false,
            extraEnvironment: extraEnvironment
        )
        app.launch()
        return app
    }

    private func diagnosticsLogURL(fileName: String) throws -> URL {
        guard let currentDiagnosticsRootURL else {
            throw NSError(
                domain: "TaptionUITests.Diagnostics",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "missing current diagnostics root"]
            )
        }
        return currentDiagnosticsRootURL
            .appendingPathComponent(fileName, isDirectory: false)
    }

    private func diagnosticsTimestamp(_ value: Any?) -> Date? {
        guard let timestamp = value as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: timestamp)
    }

    private func currentDiagnosticsEntriesSnapshot(fileName: String) throws -> [[String: Any]] {
        let url = try diagnosticsLogURL(fileName: fileName)
        let contents = try String(contentsOf: url, encoding: .utf8)
        let lines = contents.split(whereSeparator: \.isNewline)
        let startDate = currentDiagnosticsStartDate ?? .distantPast
        return lines.compactMap { line -> [String: Any]? in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let dictionary = object as? [String: Any] else {
                return nil
            }
            guard let timestamp = diagnosticsTimestamp(dictionary["timestamp"]) else {
                return nil
            }
            return timestamp >= startDate ? dictionary : nil
        }
    }

    private func waitForTimelineRenderBackendSample(
        _ expectedBackend: String,
        timeout: TimeInterval = 8
    ) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastSamples: [[String: Any]] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            let samples = entries.filter { ($0["event"] as? String) == "timeline_render_packet_sample" }
            lastSamples = samples
            if let sample = samples.last(where: { ($0["render_backend"] as? String) == expectedBackend }) {
                return sample
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        throw NSError(
            domain: "TaptionUITests.TimelineRenderBackend",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Missing timeline_render_packet_sample backend=\(expectedBackend); samples=\(lastSamples)"
            ]
        )
    }

    private func waitForTimelineRenderPacketSample(
        timeout: TimeInterval = 8,
        since checkpoint: Date? = nil,
        where predicate: ([String: Any]) -> Bool
    ) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastSamples: [[String: Any]] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            let samples = entries.filter { entry in
                guard (entry["event"] as? String) == "timeline_render_packet_sample" else {
                    return false
                }
                guard let checkpoint else {
                    return true
                }
                guard let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= checkpoint
            }
            lastSamples = samples
            if let sample = samples.last(where: predicate) {
                return sample
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        throw NSError(
            domain: "TaptionUITests.TimelineRenderPacketSample",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Missing matching timeline_render_packet_sample; samples=\(lastSamples)"
            ]
        )
    }

    private func waitForAutomationEvent(
        _ expectedEvent: String,
        timeout: TimeInterval = 8,
        since checkpoint: Date? = nil,
        where predicate: (([String: Any]) -> Bool)? = nil
    ) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastEntries: [[String: Any]] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            let filtered = entries.filter { entry in
                guard (entry["event"] as? String) == expectedEvent else {
                    return false
                }
                guard let checkpoint else {
                    return true
                }
                guard let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= checkpoint
            }
            lastEntries = filtered
            if let entry = filtered.last(where: { predicate?($0) ?? true }) {
                return entry
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        throw NSError(
            domain: "TaptionUITests.AutomationEvent",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Missing automation event \(expectedEvent); entries=\(lastEntries)"
            ]
        )
    }

    private func waitForTimelineInputOverlaySample(
        targetKind: String,
        phase expectedPhase: String? = nil,
        allowedPhases: Set<String>? = nil,
        timeout: TimeInterval = 8
    ) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastSamples: [[String: Any]] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            let samples = entries.filter { ($0["event"] as? String) == "timeline_input_overlay_sample" }
            lastSamples = samples
            if let sample = samples.last(where: {
                let phase = $0["phase"] as? String
                let phaseMatches =
                    expectedPhase.map { phase == $0 }
                    ?? allowedPhases.map { phases in phase.map { phases.contains($0) } ?? false }
                    ?? true
                return ($0["target_kind"] as? String) == targetKind &&
                ($0["capture_decision"] as? String) == "capture" &&
                phaseMatches
            }) {
                return sample
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        throw NSError(
            domain: "TaptionUITests.TimelineInputOverlay",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Missing timeline_input_overlay_sample target_kind=\(targetKind); samples=\(lastSamples)"
            ]
        )
    }

    private func waitForTimelineInputOverlayBoundaryTargetSnapshot(
        boundaryKind expectedBoundaryKind: String? = nil,
        allowsMovingMode expectedAllowsMovingMode: Bool? = nil,
        snapshotRole expectedSnapshotRole: String? = nil,
        since checkpoint: Date? = nil,
        timeout: TimeInterval = 8
    ) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastSnapshots: [[String: Any]] = []
        var lastRenderSummaries: [String] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            let snapshots = entries.filter {
                guard ($0["event"] as? String) == "timeline_input_overlay_boundary_target_snapshot" else {
                    return false
                }
                guard let checkpoint else {
                    return true
                }
                guard let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                    return false
                }
                return timestamp >= checkpoint
            }
            lastSnapshots = snapshots
            let renderSamples = entries.filter {
                guard ($0["event"] as? String) == "timeline_render_packet_sample" else {
                    return false
                }
                guard let checkpoint else {
                    return true
                }
                guard let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                    return false
                }
                return timestamp >= checkpoint
            }
            lastRenderSummaries = renderSamples.suffix(5).map { sample in
                let visibleSegmentCount = sample["visible_segment_count"] as? Int ?? -1
                let boundaryInputTargetCount = sample["boundary_input_target_count"] as? Int ?? -1
                let movingModeArrowTargetCount = sample["moving_mode_arrow_target_count"] as? Int ?? -1
                let arrowTargetCount = sample["arrow_target_count"] as? Int ?? -1
                let diamondTargetCount = sample["diamond_target_count"] as? Int ?? -1
                let contentWidth = Int((sample["content_width"] as? Double ?? -1).rounded())
                let viewportWidth = Int((sample["viewport_width"] as? Double ?? -1).rounded())
                return "visible=\(visibleSegmentCount),targets=\(boundaryInputTargetCount),movingArrows=\(movingModeArrowTargetCount),arrows=\(arrowTargetCount),diamonds=\(diamondTargetCount),content=\(contentWidth),viewport=\(viewportWidth)"
            }
            if let snapshot = snapshots.last(where: { snapshot in
                let contentY = snapshot["boundary_content_mid_y"] as? Double
                let overlayHeight = snapshot["overlay_window_height"] as? Double
                let hasVisibleY = contentY.map { y in
                    y >= 0 && overlayHeight.map { y <= $0 } == true
                } == true
                return (snapshot["render_backend"] as? String) == "metal"
                    && (snapshot["boundary_target_count"] as? Int ?? 0) > 0
                    && (expectedBoundaryKind == nil || snapshot["boundary_kind"] as? String == expectedBoundaryKind)
                    && (expectedAllowsMovingMode == nil || snapshot["boundary_allows_moving_mode"] as? Bool == expectedAllowsMovingMode)
                    && (expectedSnapshotRole == nil || snapshot["boundary_snapshot_role"] as? String == expectedSnapshotRole)
                    && (snapshot["boundary_content_mid_x"] as? Double) != nil
                    && (snapshot["boundary_content_mid_y"] as? Double) != nil
                    && (snapshot["overlay_window_min_x"] as? Double) != nil
                    && (snapshot["overlay_window_min_y"] as? Double) != nil
                    && hasVisibleY
            }) {
                return snapshot
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        throw NSError(
            domain: "TaptionUITests.TimelineInputOverlayBoundaryTargetSnapshot",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Missing timeline_input_overlay_boundary_target_snapshot kind=\(expectedBoundaryKind ?? "any") allowsMovingMode=\(expectedAllowsMovingMode.map(String.init(describing:)) ?? "any") role=\(expectedSnapshotRole ?? "any"); snapshots=\(lastSnapshots); render_samples=\(lastRenderSummaries)"
            ]
        )
    }

    private func timelineInputOverlaySamples(
        targetKind: String,
        since checkpoint: Date
    ) -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { entry in
                guard (entry["event"] as? String) == "timeline_input_overlay_sample",
                      (entry["target_kind"] as? String) == targetKind,
                      (entry["capture_decision"] as? String) == "capture",
                      let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= checkpoint
            }
    }

    private func timelineInputOverlayPointInsideSamples(since checkpoint: Date) -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { entry in
                guard (entry["event"] as? String) == "timeline_input_overlay_point_inside",
                      let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= checkpoint
            }
    }

    private func latestTimelineRenderContentOffset(backend: String) -> Double? {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .last {
                ($0["event"] as? String) == "timeline_render_packet_sample"
                    && ($0["render_backend"] as? String) == backend
                    && ($0["content_offset_x"] as? Double) != nil
            }?["content_offset_x"] as? Double
    }

    private func timelineBoundaryWindowPoint(
        from snapshot: [String: Any],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> CGPoint {
        guard let overlayWindowMinX = snapshot["overlay_window_min_x"] as? Double,
              let overlayWindowMinY = snapshot["overlay_window_min_y"] as? Double,
              let boundaryContentY = snapshot["boundary_content_mid_y"] as? Double else {
            XCTFail("Boundary target snapshot should include overlay origin and content Y: \(snapshot)", file: file, line: line)
            throw NSError(domain: "TaptionUITests.TimelineInputOverlayBoundaryPoint", code: 1)
        }
        guard let boundaryContentX = snapshot["boundary_content_mid_x"] as? Double else {
            XCTFail("Boundary target snapshot should include content X: \(snapshot)", file: file, line: line)
            throw NSError(domain: "TaptionUITests.TimelineInputOverlayBoundaryPoint", code: 2)
        }
        let renderBackend = snapshot["render_backend"] as? String ?? "metal"
        let currentContentOffsetX = latestTimelineRenderContentOffset(backend: renderBackend)
            ?? snapshot["content_offset_x"] as? Double
            ?? 0
        let boundaryWindowY = snapshot["boundary_window_mid_y"] as? Double
            ?? (overlayWindowMinY + boundaryContentY)
        return CGPoint(x: overlayWindowMinX + boundaryContentX + currentContentOffsetX, y: boundaryWindowY)
    }

    private func metalDefaultCandidateEnvironment(
        extra: [String: String] = [:]
    ) -> [String: String] {
        var environment = [
            "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
            "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
            "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
            "AISS_TIMELINE_RENDER_BACKEND": "metal",
            "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
            "AISS_TIMELINE_UIKIT_INPUT_OVERLAY": "1",
            "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "1",
            "AISS_TIMELINE_ON_DEMAND_HANDLES": "1",
            "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS": "1",
            "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW": "1"
        ]
        environment.merge(extra, uniquingKeysWith: { _, new in new })
        return environment
    }

    private func metalDefaultCandidateNormalModeEnvironment(
        extra: [String: String] = [:]
    ) -> [String: String] {
        var environment = [
            "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
            "AISS_TIMELINE_RENDER_BACKEND": "metal",
            "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
            "AISS_TIMELINE_UIKIT_INPUT_OVERLAY": "1",
            "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "1",
            "AISS_TIMELINE_ON_DEMAND_HANDLES": "1",
            "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS": "1",
            "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW": "1"
        ]
        environment.merge(extra, uniquingKeysWith: { _, new in new })
        return environment
    }

    private func metalRenderOnlyCandidateEnvironment(
        extra: [String: String] = [:]
    ) -> [String: String] {
        var environment = [
            "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
            "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
            "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
            "AISS_TIMELINE_RENDER_BACKEND": "metal",
            "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
            "AISS_TIMELINE_UIKIT_INPUT_OVERLAY": "0",
            "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "0",
            "AISS_TIMELINE_ON_DEMAND_HANDLES": "0",
            "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS": "0",
            "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW": "0"
        ]
        environment.merge(extra, uniquingKeysWith: { _, new in new })
        return environment
    }

    private func metalRenderOnlyCandidateNormalModeEnvironment(
        extra: [String: String] = [:]
    ) -> [String: String] {
        var environment = [
            "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
            "AISS_TIMELINE_RENDER_BACKEND": "metal",
            "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
            "AISS_TIMELINE_UIKIT_INPUT_OVERLAY": "0",
            "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "0",
            "AISS_TIMELINE_ON_DEMAND_HANDLES": "0",
            "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS": "0",
            "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW": "0"
        ]
        environment.merge(extra, uniquingKeysWith: { _, new in new })
        return environment
    }

    private func metalDefaultCandidatePlaybackMetricEnvironment() -> [String: String] {
        metalRenderOnlyCandidateEnvironment(
            extra: [
                "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "0",
                "AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "0",
                "AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION": "1",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_AUTOSTART_PLAYBACK_FOR_UI_TESTS": "1"
            ]
        )
    }

    private func assertMetalDefaultCandidateRenderSample(
        _ renderSample: [String: Any],
        expectedUIKitInputOverlayEnabled: Bool = true,
        expectedSwiftUIOverlayNodesPerSegment: Int = 3,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(renderSample["render_backend"] as? String, "metal", file: file, line: line)
        XCTAssertGreaterThanOrEqual(renderSample["display_hz"] as? Int ?? 0, 60, file: file, line: line)
        XCTAssertEqual(renderSample["uikit_input_overlay_enabled"] as? Bool, expectedUIKitInputOverlayEnabled, file: file, line: line)
        XCTAssertEqual(renderSample["metal_boundary_handle_chrome_enabled"] as? Bool, true, file: file, line: line)
        XCTAssertEqual(renderSample["on_demand_handles_enabled"] as? Bool, true, file: file, line: line)
        XCTAssertEqual(renderSample["on_demand_chrome_overlays_enabled"] as? Bool, true, file: file, line: line)
        XCTAssertEqual(renderSample["render_only_drag_preview_enabled"] as? Bool, true, file: file, line: line)
        XCTAssertEqual(renderSample["playback_render_fps_cap"] as? Int, 120, file: file, line: line)
        let visibleSegmentCount = renderSample["visible_segment_count"] as? Int
        let swiftUINodeCountEstimate = renderSample["swiftui_node_count_estimate"] as? Int
        XCTAssertNotNil(visibleSegmentCount, file: file, line: line)
        XCTAssertNotNil(swiftUINodeCountEstimate, file: file, line: line)
        if let visibleSegmentCount, let swiftUINodeCountEstimate {
            XCTAssertEqual(
                swiftUINodeCountEstimate,
                visibleSegmentCount * expectedSwiftUIOverlayNodesPerSegment,
                "Metal candidate should keep the SwiftUI overlay estimate aligned with the requested boundary-handle chrome path",
                file: file,
                line: line
            )
        }
    }

    private func assertMetalRenderOnlyCandidateRenderSample(
        _ renderSample: [String: Any],
        expectedSwiftUIOverlayNodesPerSegment: Int = 3,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(renderSample["render_backend"] as? String, "metal", file: file, line: line)
        XCTAssertGreaterThanOrEqual(renderSample["display_hz"] as? Int ?? 0, 60, file: file, line: line)
        XCTAssertEqual(renderSample["uikit_input_overlay_enabled"] as? Bool, false, file: file, line: line)
        XCTAssertEqual(renderSample["metal_boundary_handle_chrome_enabled"] as? Bool, false, file: file, line: line)
        XCTAssertEqual(renderSample["on_demand_handles_enabled"] as? Bool, false, file: file, line: line)
        XCTAssertEqual(renderSample["on_demand_chrome_overlays_enabled"] as? Bool, false, file: file, line: line)
        XCTAssertEqual(renderSample["render_only_drag_preview_enabled"] as? Bool, false, file: file, line: line)
        XCTAssertEqual(renderSample["playback_render_fps_cap"] as? Int, 120, file: file, line: line)
        let visibleSegmentCount = renderSample["visible_segment_count"] as? Int
        let swiftUINodeCountEstimate = renderSample["swiftui_node_count_estimate"] as? Int
        XCTAssertNotNil(visibleSegmentCount, file: file, line: line)
        XCTAssertNotNil(swiftUINodeCountEstimate, file: file, line: line)
        if let visibleSegmentCount, let swiftUINodeCountEstimate {
            XCTAssertEqual(
                swiftUINodeCountEstimate,
                visibleSegmentCount * expectedSwiftUIOverlayNodesPerSegment,
                "Metal render-only candidate should keep SwiftUI chrome and input fallback mounted",
                file: file,
                line: line
            )
        }
    }

    private struct TimelinePlaybackMetricSummary {
        let backend: String
        let sampleCount: Int
        let maxElapsedMilliseconds: Int
        let firstFrame: Int
        let lastFrame: Int
        let totalFrames: Int
        let cpuP95: Double
        let rssP95: Double
        let frameDropP95Milliseconds: Double
        let frameDropCount: Int
        let frameDropEvents: [[String: Any]]
        let timelineRenderPacketSampleCount: Int
        let timelinePacketInvalidationTraceCount: Int
        let timelineRenderCadenceTraceCount: Int
        let timelineMetalFrameTraceCount: Int
        let timelineMetalDrawableSkipTraceCount: Int
        let metalCommandBufferCommitCountMax: Int
        let metalDrawableSkipCountMax: Int
        let metalStaticGeometryRebuildCountMax: Int
        let metalBufferReallocCountMax: Int
        let subtitleSurfaceTimelineMetalFrameTraceCount: Int
        let subtitleSurfaceCommandBufferCommitCountMax: Int
        let subtitleSurfaceStaticGeometryRebuildCountMax: Int
        let subtitleSurfaceBufferReallocCountMax: Int
    }

    private func writeTimelinePlaybackMetricSummary(
        _ summary: TimelinePlaybackMetricSummary,
        testName: String
    ) throws {
        let sourceFileURL = URL(fileURLWithPath: #filePath)
        let iosRootURL = sourceFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let reportRootURL = iosRootURL
            .appendingPathComponent("Reports", isDirectory: true)
            .appendingPathComponent("Phase8Metrics", isDirectory: true)
        try FileManager.default.createDirectory(
            at: reportRootURL,
            withIntermediateDirectories: true
        )
        let timestamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "")
        let deviceName = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "unknown-simulator"
        let fileURL = reportRootURL
            .appendingPathComponent("\(timestamp)-\(deviceName)-\(summary.backend)-\(testName).json")
        let object: [String: Any] = [
            "test_name": testName,
            "simulator_device_name": deviceName,
            "backend": summary.backend,
            "sample_count": summary.sampleCount,
            "max_elapsed_ms": summary.maxElapsedMilliseconds,
            "first_frame": summary.firstFrame,
            "last_frame": summary.lastFrame,
            "total_frames": summary.totalFrames,
            "cpu_p95": summary.cpuP95,
            "rss_p95": summary.rssP95,
            "frame_drop_p95_ms": summary.frameDropP95Milliseconds,
            "frame_drop_count": summary.frameDropCount,
            "frame_drop_p95_source": summary.frameDropCount == 0 ? "no_drop_events" : "drop_events",
            "frame_drop_events": summary.frameDropEvents,
            "timeline_render_packet_sample_count": summary.timelineRenderPacketSampleCount,
            "timeline_packet_invalidation_trace_count": summary.timelinePacketInvalidationTraceCount,
            "timeline_render_cadence_trace_count": summary.timelineRenderCadenceTraceCount,
            "timeline_metal_frame_trace_count": summary.timelineMetalFrameTraceCount,
            "timeline_metal_drawable_skip_trace_count": summary.timelineMetalDrawableSkipTraceCount,
            "metal_command_buffer_commit_count_max": summary.metalCommandBufferCommitCountMax,
            "metal_drawable_skip_count_max": summary.metalDrawableSkipCountMax,
            "metal_static_geometry_rebuild_count_max": summary.metalStaticGeometryRebuildCountMax,
            "metal_buffer_realloc_count_max": summary.metalBufferReallocCountMax,
            "subtitle_surface_timeline_metal_frame_trace_count": summary.subtitleSurfaceTimelineMetalFrameTraceCount,
            "subtitle_surface_command_buffer_commit_count_max": summary.subtitleSurfaceCommandBufferCommitCountMax,
            "subtitle_surface_static_geometry_rebuild_count_max": summary.subtitleSurfaceStaticGeometryRebuildCountMax,
            "subtitle_surface_buffer_realloc_count_max": summary.subtitleSurfaceBufferReallocCountMax
        ]
        let data = try JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys]
        )
        try data.write(to: fileURL, options: .atomic)
    }

    private func waitForTimelinePlaybackMetricSummary(
        backend expectedBackend: String,
        minimumElapsedMilliseconds: Int,
        timeout: TimeInterval
    ) throws -> TimelinePlaybackMetricSummary {
        let deadline = Date().addingTimeInterval(timeout)
        var lastSummary: TimelinePlaybackMetricSummary?
        while Date() < deadline {
            let summary = try currentTimelinePlaybackMetricSummary(backend: expectedBackend)
            lastSummary = summary
            if let summary,
               summary.maxElapsedMilliseconds >= minimumElapsedMilliseconds {
                return summary
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        throw NSError(
            domain: "TaptionUITests.TimelinePlaybackMetrics",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Missing 60s playback metrics backend=\(expectedBackend); lastSummary=\(String(describing: lastSummary))"
            ]
        )
    }

    private func currentTimelinePlaybackMetricSummary(
        backend expectedBackend: String
    ) throws -> TimelinePlaybackMetricSummary? {
        let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
        let samples = entries
            .filter {
                ($0["event"] as? String) == "playback_performance_sample"
                    && ($0["render_backend"] as? String) == expectedBackend
            }
        guard !samples.isEmpty else { return nil }

        let sessionGroups = Dictionary(grouping: samples) { sample in
            (sample["session_id"] as? String) ?? ""
        }
        guard let selectedSamples = sessionGroups.values.max(by: { lhs, rhs in
            Self.maxElapsedMilliseconds(in: lhs) < Self.maxElapsedMilliseconds(in: rhs)
        }) else {
            return nil
        }
        let orderedSamples = selectedSamples.sorted {
            (($0["sample_index"] as? Int) ?? 0) < (($1["sample_index"] as? Int) ?? 0)
        }
        let firstFrame = orderedSamples.compactMap { $0["current_frame"] as? Int }.first ?? 0
        let lastFrame = orderedSamples.compactMap { $0["current_frame"] as? Int }.last ?? firstFrame
        let totalFrames = orderedSamples.compactMap { $0["total_frames"] as? Int }.last ?? 0
        let firstSampleDate = orderedSamples.compactMap { diagnosticsTimestamp($0["timestamp"]) }.first
        let lastSampleDate = orderedSamples.compactMap { diagnosticsTimestamp($0["timestamp"]) }.last
        let metricWindowEntries = entries.filter { entry in
            guard let firstSampleDate,
                  let lastSampleDate,
                  let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                return false
            }
            return timestamp >= firstSampleDate.addingTimeInterval(-1)
                && timestamp <= lastSampleDate.addingTimeInterval(1)
        }
        let backendWindowEntries = metricWindowEntries.filter {
            ($0["render_backend"] as? String) == expectedBackend
        }
        let subtitleSurfaceEntries = backendWindowEntries.filter {
            (Self.maxIntValue(in: [$0], key: "visible_segment_count")) > 0
        }
        let cpuValues = orderedSamples.compactMap { $0["process_cpu_percent"] as? Double }
        let rssValues = orderedSamples.compactMap { entry -> Double? in
            if let intValue = entry["process_rss_bytes"] as? Int {
                return Double(intValue)
            }
            return entry["process_rss_bytes"] as? Double
        }
        let frameDropEntries = entries
            .filter {
                ($0["event"] as? String) == "timeline_playback_render_frame_drop"
                    && ($0["render_backend"] as? String) == expectedBackend
            }
        let frameDrops = frameDropEntries.compactMap { $0["frame_drop_ms"] as? Double }
        let frameDropEvents = frameDropEntries
            .compactMap { entry -> [String: Any]? in
                guard let frameDrop = entry["frame_drop_ms"] as? Double else { return nil }
                var event: [String: Any] = [
                    "frame_drop_ms": frameDrop
                ]
                if let timestamp = entry["timestamp"] as? String {
                    event["timestamp"] = timestamp
                }
                if let missedFrames = entry["missed_frames"] as? Int {
                    event["missed_frames"] = missedFrames
                }
                if let anchorFrame = entry["anchor_frame"] as? Int {
                    event["anchor_frame"] = anchorFrame
                }
                if let predictedFrame = entry["predicted_frame"] as? Int {
                    event["predicted_frame"] = predictedFrame
                }
                if let expectedMilliseconds = entry["expected_ms"] as? Double {
                    event["expected_ms"] = expectedMilliseconds
                }
                if let actualMilliseconds = entry["actual_ms"] as? Double {
                    event["actual_ms"] = actualMilliseconds
                }
                if let displayFPS = entry["display_fps"] as? Int {
                    event["display_fps"] = displayFPS
                }
                if let displayHz = entry["display_hz"] as? Int {
                    event["display_hz"] = displayHz
                }
                event["nearby_events"] = nearbyDiagnosticsEvents(
                    around: entry,
                    entries: entries
                )
                return event
            }
            .sorted {
                (($0["frame_drop_ms"] as? Double) ?? 0) > (($1["frame_drop_ms"] as? Double) ?? 0)
            }
            .prefix(12)
            .map { $0 }
        return TimelinePlaybackMetricSummary(
            backend: expectedBackend,
            sampleCount: orderedSamples.count,
            maxElapsedMilliseconds: Self.maxElapsedMilliseconds(in: orderedSamples),
            firstFrame: firstFrame,
            lastFrame: lastFrame,
            totalFrames: totalFrames,
            cpuP95: percentile(cpuValues, p: 0.95) ?? 0,
            rssP95: percentile(rssValues, p: 0.95) ?? 0,
            frameDropP95Milliseconds: percentile(frameDrops, p: 0.95) ?? 0,
            frameDropCount: frameDrops.count,
            frameDropEvents: frameDropEvents,
            timelineRenderPacketSampleCount: backendWindowEntries.filter {
                ($0["event"] as? String) == "timeline_render_packet_sample"
            }.count,
            timelinePacketInvalidationTraceCount: backendWindowEntries.filter {
                ($0["event"] as? String) == "timeline_packet_invalidation_trace"
            }.count,
            timelineRenderCadenceTraceCount: backendWindowEntries.filter {
                ($0["event"] as? String) == "timeline_render_cadence_trace"
            }.count,
            timelineMetalFrameTraceCount: backendWindowEntries.filter {
                ($0["event"] as? String) == "timeline_metal_frame_trace"
            }.count,
            timelineMetalDrawableSkipTraceCount: backendWindowEntries.filter {
                ($0["event"] as? String) == "timeline_metal_drawable_skip"
            }.count,
            metalCommandBufferCommitCountMax: Self.maxIntValue(
                in: backendWindowEntries,
                key: "command_buffer_commit_count"
            ),
            metalDrawableSkipCountMax: Self.maxIntValue(
                in: backendWindowEntries,
                key: "drawable_skip_count"
            ),
            metalStaticGeometryRebuildCountMax: Self.maxIntValue(
                in: backendWindowEntries,
                key: "static_geometry_rebuild_count"
            ),
            metalBufferReallocCountMax: Self.maxIntValue(
                in: backendWindowEntries,
                key: "buffer_realloc_count"
            ),
            subtitleSurfaceTimelineMetalFrameTraceCount: subtitleSurfaceEntries.filter {
                ($0["event"] as? String) == "timeline_metal_frame_trace"
            }.count,
            subtitleSurfaceCommandBufferCommitCountMax: Self.maxIntValue(
                in: subtitleSurfaceEntries,
                key: "command_buffer_commit_count"
            ),
            subtitleSurfaceStaticGeometryRebuildCountMax: Self.maxIntValue(
                in: subtitleSurfaceEntries,
                key: "static_geometry_rebuild_count"
            ),
            subtitleSurfaceBufferReallocCountMax: Self.maxIntValue(
                in: subtitleSurfaceEntries,
                key: "buffer_realloc_count"
            )
        )
    }

    private static func maxElapsedMilliseconds(in samples: [[String: Any]]) -> Int {
        samples.compactMap { $0["elapsed_ms"] as? Int }.max() ?? 0
    }

    private static func maxIntValue(in entries: [[String: Any]], key: String) -> Int {
        entries.compactMap { entry -> Int? in
            if let value = entry[key] as? Int {
                return value
            }
            if let value = entry[key] as? Double {
                return Int(value)
            }
            return nil
        }.max() ?? 0
    }

    private func nearbyDiagnosticsEvents(
        around dropEntry: [String: Any],
        entries: [[String: Any]]
    ) -> [[String: Any]] {
        guard let dropDate = diagnosticsTimestamp(dropEntry["timestamp"]) else {
            return []
        }
        let interestingEvents: Set<String> = [
            "playback_active_subtitle_synced",
            "timeline_render_packet_sample",
            "playback_performance_sample",
            "timeline_input_overlay_sample",
            "video_playback_started",
            "video_playback_resumed",
            "video_playback_paused",
            "video_playback_state_changed"
        ]
        return entries.compactMap { entry -> [String: Any]? in
            guard let eventName = entry["event"] as? String,
                  interestingEvents.contains(eventName),
                  let eventDate = diagnosticsTimestamp(entry["timestamp"]) else {
                return nil
            }
            let deltaMilliseconds = eventDate.timeIntervalSince(dropDate) * 1000
            guard abs(deltaMilliseconds) <= 350 else {
                return nil
            }
            var event: [String: Any] = [
                "event": eventName,
                "delta_ms": (deltaMilliseconds * 100).rounded() / 100
            ]
            if let currentFrame = entry["current_frame"] as? Int {
                event["current_frame"] = currentFrame
            }
            if let predictedFrame = entry["predicted_frame"] as? Int {
                event["predicted_frame"] = predictedFrame
            }
            if let anchorFrame = entry["anchor_frame"] as? Int {
                event["anchor_frame"] = anchorFrame
            }
            if let segmentID = entry["segment_id"] as? String {
                event["segment_id"] = segmentID
            }
            if let status = entry["status"] as? String {
                event["status"] = status
            }
            for doubleKey in [
                "sync_elapsed_ms",
                "timeline_state_elapsed_ms"
            ] {
                if let value = entry[doubleKey] as? Double {
                    event[doubleKey] = value
                }
            }
            for boolKey in [
                "selection_changed",
                "used_indexed_entry"
            ] {
                if let value = entry[boolKey] as? Bool {
                    event[boolKey] = value
                }
            }
            return event
        }
        .sorted {
            abs(($0["delta_ms"] as? Double) ?? 0) < abs(($1["delta_ms"] as? Double) ?? 0)
        }
        .prefix(12)
        .map { $0 }
    }

    private func percentile(_ values: [Double], p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let clamped = min(1, max(0, p))
        let index = max(0, min(sorted.count - 1, Int(ceil(Double(sorted.count) * clamped)) - 1))
        return sorted[index]
    }

    private func readDiagnosticsEntries(
        fileName: String,
        timeout: TimeInterval = 2
    ) -> [[String: Any]] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastErrorDescription = "missing \(fileName)"

        while Date() < deadline {
            do {
                let entries = try currentDiagnosticsEntriesSnapshot(fileName: fileName)
                if !entries.isEmpty {
                    return entries
                }
                lastErrorDescription = "no current-run entries in \(fileName)"
            } catch {
                lastErrorDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("Failed to load current-run diagnostics from \(fileName): \(lastErrorDescription)")
        return []
    }

    private func inputDiagnosticsEntries(timeout: TimeInterval = 2) -> [[String: Any]] {
        readDiagnosticsEntries(fileName: "input.jsonl", timeout: timeout)
    }

    private func latestDiagnosticsEntries(timeout: TimeInterval = 2) -> [[String: Any]] {
        readDiagnosticsEntries(fileName: "latest.jsonl", timeout: timeout)
    }

    private func playbackToggleEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "video_playback_toggled" }
    }

    private func waitForPlaybackToggle(
        after initialCount: Int,
        isPlaying expectedIsPlaying: Bool,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Int {
        let deadline = Date().addingTimeInterval(5)
        var latestEntries = playbackToggleEntries()

        while Date() < deadline {
            latestEntries = playbackToggleEntries()
            if latestEntries.count > initialCount,
               let latest = latestEntries.last,
               (latest["is_playing"] as? Bool) == expectedIsPlaying {
                return latestEntries.count
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        let recentEntries = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []).suffix(20)
        XCTFail(
            "\(step) missing video_playback_toggled is_playing=\(expectedIsPlaying); entries=\(latestEntries); recent=\(Array(recentEntries))",
            file: file,
            line: line
        )
        return latestEntries.count
    }

    private func waitForHittableElement(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists, element.isEnabled, element.isHittable {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return element.exists && element.isEnabled && element.isHittable
    }

    private func elementDebugSummary(_ element: XCUIElement) -> String {
        guard element.exists else {
            return "exists=false"
        }
        return "exists=true enabled=\(element.isEnabled) hittable=\(element.isHittable) frame=\(element.frame)"
    }

    private func startPlaybackFromFooterTransport(
        app: XCUIApplication,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let playButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 8), "\(step) missing footer play button", file: file, line: line)
        let centerPlaybackButton = app.descendants(matching: .any)["button.video.center_toggle_panel"].firstMatch
        let fallbackPlaybackButton = app.descendants(matching: .any)["button.trackpad.special.playback"].firstMatch

        let initialPlaybackToggleCount = playbackToggleEntries().count
        if waitForHittableElement(playButton, timeout: 4) {
            playButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else if centerPlaybackButton.waitForExistence(timeout: 4),
                  waitForHittableElement(centerPlaybackButton, timeout: 4) {
            centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            XCTAssertTrue(
                fallbackPlaybackButton.waitForExistence(timeout: 8),
                "\(step) footer play button not hittable and missing center/touch-widget playback fallback; footer=\(elementDebugSummary(playButton)) center=\(elementDebugSummary(centerPlaybackButton))",
                file: file,
                line: line
            )
            XCTAssertTrue(
                waitForHittableElement(fallbackPlaybackButton, timeout: 8),
                "\(step) touch-widget playback fallback not hittable; footer=\(elementDebugSummary(playButton)) fallback=\(elementDebugSummary(fallbackPlaybackButton))",
                file: file,
                line: line
            )
            fallbackPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        _ = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "\(step) footer=\(elementDebugSummary(playButton)) center=\(elementDebugSummary(centerPlaybackButton)) fallback=\(elementDebugSummary(fallbackPlaybackButton))",
            file: file,
            line: line
        )
    }

    private func assertRecentNextTouchUsesTouchDownOrdering(step: String) {
        let inputEntries = inputDiagnosticsEntries(timeout: 3)

        guard let beganIndex = inputEntries.lastIndex(where: {
            ($0["event"] as? String) == "input_touch_special_button"
                && ($0["action"] as? String) == "next"
                && ($0["phase"] as? String) == "began"
        }) else {
            XCTFail("\(step) missing next-button touch-began diagnostics")
            return
        }

        let beganEntry = inputEntries[beganIndex]
        let subsequentEntries = inputEntries.suffix(from: beganIndex + 1)

        guard let actionEntry = subsequentEntries.first(where: {
            ($0["event"] as? String) == "input_trackpad_special_action"
                && ($0["action"] as? String) == "edit_next"
        }) else {
            XCTFail("\(step) missing edit_next diagnostics after touch-began")
            return
        }

        guard let endedEntry = subsequentEntries.first(where: {
            ($0["event"] as? String) == "input_touch_special_button"
                && ($0["action"] as? String) == "next"
                && ($0["phase"] as? String) == "ended"
        }) else {
            XCTFail("\(step) missing next-button touch-ended diagnostics")
            return
        }

        guard let beganDate = diagnosticsTimestamp(beganEntry["timestamp"]),
              let actionDate = diagnosticsTimestamp(actionEntry["timestamp"]),
              let endedDate = diagnosticsTimestamp(endedEntry["timestamp"]) else {
            XCTFail("\(step) missing readable touch-order timestamps")
            return
        }

        XCTAssertLessThan(
            beganDate,
            actionDate,
            "\(step) should start next-button interaction on touch-down before edit_next fires"
        )
        XCTAssertLessThan(
            actionDate,
            endedDate,
            "\(step) should keep the touch active until after edit_next fires"
        )
        XCTAssertGreaterThan(
            endedDate.timeIntervalSince(beganDate),
            0.03,
            "\(step) should keep a real touch-down window instead of a tap-up-only immediate action"
        )
    }

    private func assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
        step: String,
        since checkpoint: Date? = nil
    ) {
        let inputEntries = inputDiagnosticsEntries(timeout: 3).filter { entry in
            guard let checkpoint else { return true }
            guard let timestamp = diagnosticsTimestamp(entry["timestamp"]) else { return false }
            return timestamp >= checkpoint
        }
        let latestEntries = latestDiagnosticsEntries(timeout: 3).filter { entry in
            guard let checkpoint else { return true }
            guard let timestamp = diagnosticsTimestamp(entry["timestamp"]) else { return false }
            return timestamp >= checkpoint
        }
        let scope = checkpoint == nil ? "current run" : "checked interval"

        let inputFailures = inputEntries.filter {
            ($0["event"] as? String) == "input_text_focus"
                && ($0["phase"] as? String) == "focus_retry_exhausted"
        }
        XCTAssertTrue(
            inputFailures.isEmpty,
            "\(step) should not emit focus_retry_exhausted in the \(scope)"
        )

        let keyboardHideDismissals = inputEntries.filter {
            ($0["event"] as? String) == "input_editor_trace"
                && ($0["action"] as? String) == "keyboard_hide"
        }
        XCTAssertTrue(
            keyboardHideDismissals.isEmpty,
            "\(step) should not emit keyboard-hide diagnostics in the \(scope)"
        )

        let focusDropsToNormal = inputEntries.filter {
            ($0["event"] as? String) == "input_editor_trace"
                && ($0["action"] as? String) == "text_focus"
                && ($0["phase"] as? String) == "blur_dropped_to_normal"
        }
        XCTAssertTrue(
            focusDropsToNormal.isEmpty,
            "\(step) should not drop the inline editor to normal from a blur event in the \(scope)"
        )

        let editorSessionExits = latestEntries.filter {
            ($0["event"] as? String) == "editor_session_exited"
        }
        XCTAssertTrue(
            editorSessionExits.isEmpty,
            "\(step) should not emit editor_session_exited in the \(scope)"
        )
    }

    private func assertCurrentRunDiagnosticsHaveNoBoundaryStressDropSignals(
        step: String,
        since checkpoint: Date? = nil
    ) {
        let inputEntries = inputDiagnosticsEntries(timeout: 3).filter { entry in
            guard let checkpoint else { return true }
            guard let timestamp = diagnosticsTimestamp(entry["timestamp"]) else { return false }
            return timestamp >= checkpoint
        }
        let latestEntries = latestDiagnosticsEntries(timeout: 3).filter { entry in
            guard let checkpoint else { return true }
            guard let timestamp = diagnosticsTimestamp(entry["timestamp"]) else { return false }
            return timestamp >= checkpoint
        }
        let scope = checkpoint == nil ? "current run" : "checked interval"

        let inputFailures = inputEntries.filter {
            ($0["event"] as? String) == "input_text_focus"
                && ($0["phase"] as? String) == "focus_retry_exhausted"
        }
        XCTAssertTrue(
            inputFailures.isEmpty,
            "\(step) should not emit focus_retry_exhausted in the \(scope)"
        )

        let unsafeKeyboardHideDiagnostics = inputEntries.filter {
            guard ($0["event"] as? String) == "input_editor_trace",
                  ($0["action"] as? String) == "keyboard_hide" else {
                return false
            }
            let phase = $0["phase"] as? String ?? ""
            let isExplicitOrFinalize =
                phase == "will_hide_dismiss_editing"
                || phase == "did_hide_finalize_editing"
                || phase == "explicit_keyboard_hide_queued"
                || phase == "explicit_keyboard_hide_consumed_after_transition"
            let isUnprevented =
                ($0["keyboard_hide_prevented"] as? Bool) == false
                || ($0["keyboard_dismiss_prevented"] as? Bool) == false
            return isExplicitOrFinalize || isUnprevented
        }
        XCTAssertTrue(
            unsafeKeyboardHideDiagnostics.isEmpty,
            "\(step) should not emit unsafe keyboard-hide diagnostics in the \(scope): \(unsafeKeyboardHideDiagnostics)"
        )

        let focusDropsToNormal = inputEntries.filter {
            ($0["event"] as? String) == "input_editor_trace"
                && ($0["action"] as? String) == "text_focus"
                && ($0["phase"] as? String) == "blur_dropped_to_normal"
        }
        XCTAssertTrue(
            focusDropsToNormal.isEmpty,
            "\(step) should not drop the inline editor to normal from a blur event in the \(scope)"
        )

        let editorSessionExits = latestEntries.filter {
            ($0["event"] as? String) == "editor_session_exited"
        }
        XCTAssertTrue(
            editorSessionExits.isEmpty,
            "\(step) should not emit editor_session_exited in the \(scope)"
        )
    }

    private func assertCurrentRunDiagnosticsSuppressScrubTransfer(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing scrub-transfer diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let suppressedEntry = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "selected_subtitle_change"
                        && ($0["phase"] as? String) == "applied_without_text_transfer"
                        && ($0["suppressed_text_transfer"] as? Bool) == true
                }) else {
                    lastFailureDescription = "missing scrub-driven selected_subtitle_change suppression diagnostics"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let suppressedDate = diagnosticsTimestamp(suppressedEntry["timestamp"]) else {
                    lastFailureDescription = "missing readable suppression timestamp"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let scrubBeginEntry = inputEntries.last(where: {
                    guard ($0["event"] as? String) == "input_editor_trace",
                          ($0["action"] as? String) == "timeline_user_navigation",
                          ($0["phase"] as? String) == "began",
                          ($0["cancels_pending_text_editing_transfer"] as? Bool) == true,
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp <= suppressedDate
                }) else {
                    lastFailureDescription = "missing timeline scrub begin diagnostics with transfer cancellation before suppression"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                let scrubBeginDate = diagnosticsTimestamp(scrubBeginEntry["timestamp"]) ?? suppressedDate

                guard let cancelledEntry = inputEntries.last(where: {
                    guard ($0["event"] as? String) == "input_text_navigation_lifecycle",
                          ($0["phase"] as? String) == "focus_transfer_cancelled_preserved",
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= scrubBeginDate && timestamp <= suppressedDate
                }) else {
                    lastFailureDescription = "missing focus_transfer_cancelled_preserved between scrub begin and suppression"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    cancelledEntry["pending_transfer_id"] as? String ?? "",
                    "",
                    "\(step) should clear the pending transfer when scrub begins"
                )

                let suppressionSource = suppressedEntry["suppression_source"] as? String ?? ""
                XCTAssertTrue(
                    suppressionSource == "globalCanvas" || suppressionSource == "timelineTrackpad",
                    "\(step) should suppress transfer only for scrub-driven selection changes, got \(suppressionSource)"
                )
                XCTAssertEqual(
                    suppressedEntry["keyboard_pending_transfer_id"] as? String ?? "",
                    "",
                    "\(step) should not leave a pending transfer after scrub-driven selection change"
                )
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func assertCurrentRunDiagnosticsResumeNextWithoutStaleTransfer(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing resumed-next diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let resumedNextTouchBegan = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_touch_special_button"
                        && ($0["action"] as? String) == "next"
                        && ($0["phase"] as? String) == "began"
                }) else {
                    lastFailureDescription = "missing resumed-next touch-began diagnostics"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let resumedNextDate = diagnosticsTimestamp(resumedNextTouchBegan["timestamp"]) else {
                    lastFailureDescription = "missing readable resumed-next timestamp"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let existingTargetEntry = inputEntries.first(where: {
                    guard ($0["event"] as? String) == "input_editor_trace",
                          ($0["action"] as? String) == "selected_subtitle_change",
                          ($0["phase"] as? String) == "applied_existing_editing_target",
                          ($0["is_existing_editing_target"] as? Bool) == true,
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= resumedNextDate
                }) else {
                    lastFailureDescription = "missing applied_existing_editing_target after resumed next"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    existingTargetEntry["keyboard_pending_transfer_id"] as? String ?? "",
                    "",
                    "\(step) should not leave a pending transfer after resumed next"
                )
                XCTAssertEqual(
                    existingTargetEntry["stale_pending_transfer_id"] as? String ?? "",
                    "",
                    "\(step) should not carry a stale transfer id when the existing editing target is reused"
                )
                XCTAssertEqual(
                    existingTargetEntry["selected_segment_is_gap"] as? Bool ?? true,
                    false,
                    "\(step) should resume inline editing on a non-gap subtitle after next"
                )
                XCTAssertEqual(
                    existingTargetEntry["video_current_frame"] as? Int,
                    existingTargetEntry["selected_segment_start_frame"] as? Int,
                    "\(step) should sync playback to the resumed target segment start frame"
                )
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func assertCurrentRunDiagnosticsRecentNextSyncsPlayback(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing next-playback sync diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let nextTouchBegan = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_touch_special_button"
                        && ($0["action"] as? String) == "next"
                        && ($0["phase"] as? String) == "began"
                }) else {
                    lastFailureDescription = "missing recent next touch-began diagnostics"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let nextDate = diagnosticsTimestamp(nextTouchBegan["timestamp"]) else {
                    lastFailureDescription = "missing readable next touch timestamp"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let syncEntry = inputEntries.first(where: {
                    guard ($0["event"] as? String) == "input_editor_trace",
                          ($0["action"] as? String) == "selected_subtitle_change",
                          let phase = $0["phase"] as? String,
                          (phase == "applied_text_transfer" || phase == "applied_existing_editing_target"),
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= nextDate
                }) else {
                    lastFailureDescription = "missing selected_subtitle_change sync entry after next"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    syncEntry["selected_segment_is_gap"] as? Bool ?? true,
                    false,
                    "\(step) should keep next-row playback sync on a non-gap subtitle"
                )
                XCTAssertEqual(
                    syncEntry["video_current_frame"] as? Int,
                    syncEntry["selected_segment_start_frame"] as? Int,
                    "\(step) should sync playback to the target segment start frame after next"
                )
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func assertCurrentRunDiagnosticsRecordKeyboardPreservingTouch(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing keyboard-preserving touch diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let beganEntry = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_text_navigation_lifecycle"
                        && ($0["phase"] as? String) == "keyboard_navigation_interaction_began"
                }) else {
                    lastFailureDescription = "missing keyboard_navigation_interaction_began"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                let beganDate = diagnosticsTimestamp(beganEntry["timestamp"]) ?? .distantPast
                guard let endedEntry = inputEntries.first(where: {
                    guard ($0["event"] as? String) == "input_text_navigation_lifecycle",
                          ($0["phase"] as? String) == "keyboard_navigation_interaction_ended_preserved",
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= beganDate
                }) else {
                    lastFailureDescription = "missing keyboard_navigation_interaction_ended_preserved"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    endedEntry["preserve_retention"] as? Bool ?? false,
                    true,
                    "\(step) should preserve keyboard retention when the recent touch ends"
                )
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func assertCurrentRunDiagnosticsPreserveSameSegmentBlur(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing same-segment blur preservation diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let injectedEntry = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "text_focus"
                        && ($0["phase"] as? String) == "synthetic_same_segment_blur_injected"
                }) else {
                    lastFailureDescription = "missing synthetic_same_segment_blur_injected"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                let injectedDate = diagnosticsTimestamp(injectedEntry["timestamp"]) ?? .distantPast
                guard let preservedEntry = inputEntries.first(where: {
                    guard ($0["event"] as? String) == "input_editor_trace",
                          ($0["action"] as? String) == "text_focus",
                          ($0["phase"] as? String) == "blur_preserved_same_segment_refocus",
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= injectedDate
                }) else {
                    lastFailureDescription = "missing blur_preserved_same_segment_refocus after synthetic injection"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    preservedEntry["target_segment_id"] as? String ?? "",
                    preservedEntry["selected_segment_id"] as? String ?? "",
                    "\(step) should preserve a blur that lands on the still-selected segment"
                )
                XCTAssertEqual(
                    preservedEntry["had_any_recent_keyboard_preserving_touch"] as? Bool ?? false,
                    true,
                    "\(step) should preserve the same-segment blur only when a recent keyboard-preserving touch is still active"
                )
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func isolatedFixtureVideoPath(sourcePath: String, linkName: String) -> String {
        let fileManager = FileManager.default
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent("taption-uitest-fixtures", isDirectory: true)
        let linkURL = directoryURL.appendingPathComponent(linkName, isDirectory: false)
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try? fileManager.removeItem(at: linkURL)
        try? fileManager.createSymbolicLink(
            at: linkURL,
            withDestinationURL: URL(fileURLWithPath: sourcePath)
        )
        return linkURL.path
    }

    private func srtTimestamp(milliseconds: Int) -> String {
        let totalMilliseconds = max(0, milliseconds)
        let hours = totalMilliseconds / 3_600_000
        let minutes = (totalMilliseconds % 3_600_000) / 60_000
        let seconds = (totalMilliseconds % 60_000) / 1_000
        let ms = totalMilliseconds % 1_000
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, ms)
    }

    private func makeRecentProjectCompressedRestoreFixture(segmentCount: Int = 120) throws -> URL {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("taption-uitest-projects", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let subtitlesDirectory = directory
            .appendingPathComponent("Recent Restore Fixture.assets", isDirectory: true)
            .appendingPathComponent("subtitles", isDirectory: true)
        try fileManager.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)

        let projectURL = directory.appendingPathComponent("Recent Restore Fixture.aissproj", isDirectory: false)
        let finalSRTURL = subtitlesDirectory.appendingPathComponent("final.srt", isDirectory: false)

        let segmentDurationMilliseconds = 500
        var srtLines: [String] = []
        srtLines.reserveCapacity(segmentCount * 4)
        for index in 0..<segmentCount {
            let startMilliseconds = index * segmentDurationMilliseconds
            let endMilliseconds = (index + 1) * segmentDurationMilliseconds
            srtLines.append(String(index + 1))
            srtLines.append("\(srtTimestamp(milliseconds: startMilliseconds)) --> \(srtTimestamp(milliseconds: endMilliseconds))")
            srtLines.append("Recent restore row \(index + 1)")
            srtLines.append("")
        }
        try srtLines.joined(separator: "\n").write(to: finalSRTURL, atomically: true, encoding: .utf8)

        let totalDurationSeconds = Double(segmentCount * segmentDurationMilliseconds) / 1_000
        let totalFrames = Int((totalDurationSeconds * 30).rounded())
        let projectContents = """
        {
          "project_name": "Recent Restore Fixture",
          "mode": "single",
          "video": {
            "primary_path": "project_video.mp4",
            "media_kind": "video",
            "duration_sec": \(String(format: "%.3f", totalDurationSeconds)),
            "primary_fps": 30,
            "total_frames": \(totalFrames),
            "width": 1366,
            "height": 1024
          },
          "timeline": {
            "total_duration": \(String(format: "%.3f", totalDurationSeconds)),
            "timebase": {
              "primary_fps": 30,
              "total_frames": \(totalFrames)
            },
            "tracks": []
          },
          "subtitles": {
            "srt_path": "Recent Restore Fixture.assets/subtitles/final.srt",
            "storage": "external_srt",
            "segment_count": \(segmentCount),
            "external_tracks": {
              "final": {
                "key": "final",
                "path": "Recent Restore Fixture.assets/subtitles/final.srt",
                "format": "srt",
                "source": "FINAL",
                "segment_count": \(segmentCount)
              }
            }
          },
          "asset_storage": {
            "mode": "external_srt",
            "base_dir": "Recent Restore Fixture.assets",
            "timebase": {
              "unit": "frame",
              "primary_fps": 30
            },
            "tracks": {
              "final": {
                "key": "final",
                "path": "Recent Restore Fixture.assets/subtitles/final.srt",
                "format": "srt",
                "source": "FINAL",
                "segment_count": \(segmentCount)
              }
            }
          },
          "editor_state": {
            "media_files": ["project_video.mp4"],
            "workspace": {
              "last_playhead": 0.75,
              "last_edited_segment": {
                "cue_index": 2,
                "start_frame": 15,
                "end_frame": 30,
                "start_time": 0.5,
                "end_time": 1.0
              }
            }
          }
        }
        """
        try projectContents.write(to: projectURL, atomically: true, encoding: .utf8)
        return projectURL
    }

    private func openHelpScreen(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons[helpTitle].waitForExistence(timeout: 5), "Missing Help button")
        app.buttons[helpTitle].tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5), "Missing Help screen")
    }

    private func keyboardNavigationDebugSummary(_ app: XCUIApplication) -> String {
        let textInputs = app.textViews.allElementsBoundByIndex.prefix(6).map { element in
            "\(element.identifier):exists=\(element.exists),hittable=\(element.isHittable)"
        }.joined(separator: ";")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        let previousCount = app.buttons.matching(identifier: "button.trackpad.special.previous").count
        let nextCount = app.buttons.matching(identifier: "button.trackpad.special.next").count
        let editorValue = app.descendants(matching: .any)["screen.editor"].value as? String ?? "nil"
        return [
            "keyboard=\(app.keyboards.firstMatch.exists)",
            "previous=\(previousButton.exists)/\(previousButton.isHittable)/count=\(previousCount)/frame=\(NSCoder.string(for: previousButton.frame))",
            "next=\(nextButton.exists)/\(nextButton.isHittable)/count=\(nextCount)/frame=\(NSCoder.string(for: nextButton.frame))",
            "cursorLeft=\(cursorLeftButton.exists)/\(cursorLeftButton.isHittable)",
            "cursorRight=\(cursorRightButton.exists)/\(cursorRightButton.isHittable)",
            "editorValue=\(editorValue)",
            "textInputs=[\(textInputs)]"
        ].joined(separator: " ")
    }

    private func specialElement(_ app: XCUIApplication, id: String) -> XCUIElement {
        app.buttons[id].firstMatch
    }

    private func tapSpecialElement(_ element: XCUIElement, failureMessage: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 2), failureMessage)
        if element.isHittable {
            element.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    private func keyboardHideCount(_ app: XCUIApplication) -> Int {
        let editorValue = app.descendants(matching: .any)["screen.editor"].value as? String ?? ""
        let pattern = #"keyboardHide\s+(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: editorValue, range: NSRange(editorValue.startIndex..., in: editorValue)),
              let range = Range(match.range(at: 1), in: editorValue),
              let count = Int(editorValue[range]) else {
            return 0
        }
        return count
    }

    private func editorDebugMetric(_ app: XCUIApplication, key: String) -> Int? {
        let editorValue = app.descendants(matching: .any)["screen.editor"].value as? String ?? ""
        let pattern = #"\#(key)\s+(-?\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: editorValue, range: NSRange(editorValue.startIndex..., in: editorValue)),
              let range = Range(match.range(at: 1), in: editorValue),
              let value = Int(editorValue[range]) else {
            return nil
        }
        return value
    }

    private func waitForEditorDebugMetric(
        _ app: XCUIApplication,
        key: String,
        equals expectedValue: Int,
        timeout: TimeInterval = 4
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if editorDebugMetric(app, key: key) == expectedValue {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertEqual(
            editorDebugMetric(app, key: key),
            expectedValue,
            "Missing stable editor metric \(key)=\(expectedValue): \(keyboardNavigationDebugSummary(app))"
        )
    }

    private func assertTimelineNavigationContextRemainsRouted(
        _ app: XCUIApplication,
        step: String
    ) {
        XCTAssertEqual(
            editorDebugMetric(app, key: "route"),
            1,
            "\(step) should keep special-arrow navigation routed to text editing: \(keyboardNavigationDebugSummary(app))"
        )
    }

    private func attachKeyboardAuditSnapshot(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let summary = XCTAttachment(string: keyboardNavigationDebugSummary(app))
        summary.name = "\(name)-debug"
        summary.lifetime = .keepAlways
        add(summary)
    }

    @discardableResult
    private func writeVisualProofScreenshot(
        _ screenshot: XCUIScreenshot,
        baseName: String
    ) throws -> String {
        let rawDeviceName = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "simulator"
        let sanitizedDeviceName = rawDeviceName
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        let outputURL = URL(fileURLWithPath: "/Users/u_mo_c/Documents/taption/ios/Reports/Snapshots", isDirectory: true)
            .appendingPathComponent("\(baseName)_\(sanitizedDeviceName).png", isDirectory: false)
        try screenshot.pngRepresentation.write(to: outputURL, options: .atomic)
        return outputURL.path
    }

    private func assertKeyboardRemainsVisibleWithoutHideEvent(
        _ app: XCUIApplication,
        initialHideCount: Int,
        step: String
    ) {
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "\(step) should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "\(step) must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
        attachKeyboardAuditSnapshot(app, name: step)
    }

    private func activeTimelineTextInputIdentifier(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> String {
        let timelineTextInput = app.textViews
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
            .firstMatch
        XCTAssertTrue(
            timelineTextInput.waitForExistence(timeout: timeout),
            "Missing active timeline text input: \(keyboardNavigationDebugSummary(app))"
        )
        return timelineTextInput.identifier
    }

    private func globalCanvasDebugValue(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> String {
        let elements = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        let firstElement = elements.firstMatch
        XCTAssertTrue(
            firstElement.waitForExistence(timeout: timeout),
            "Missing global canvas accessibility element: \(keyboardNavigationDebugSummary(app))"
        )
        let value = elements.allElementsBoundByIndex
            .compactMap { $0.value as? String }
            .first { $0.contains("frame ") }
        XCTAssertNotNil(
            value,
            "Missing readable global-canvas frame value: \(keyboardNavigationDebugSummary(app))"
        )
        return value ?? "nil"
    }

    private func globalCanvasPlayheadFrame(_ app: XCUIApplication) -> Int? {
        let canvasValue = globalCanvasDebugValue(app)
        let pattern = #"frame\s+(\d+)\s*/"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: canvasValue, range: NSRange(canvasValue.startIndex..., in: canvasValue)),
              let range = Range(match.range(at: 1), in: canvasValue) else {
            return nil
        }
        return Int(canvasValue[range])
    }

    private func globalCanvasViewportPercentRange(_ app: XCUIApplication) -> ClosedRange<Int> {
        let canvasValue = globalCanvasDebugValue(app)
        let pattern = #"viewport\s+(\d+)-(\d+)\s+percent"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: canvasValue, range: NSRange(canvasValue.startIndex..., in: canvasValue)),
              let lowerRange = Range(match.range(at: 1), in: canvasValue),
              let upperRange = Range(match.range(at: 2), in: canvasValue),
              let lower = Int(canvasValue[lowerRange]),
              let upper = Int(canvasValue[upperRange]) else {
            XCTFail("Missing readable global-canvas viewport value: \(canvasValue) | \(keyboardNavigationDebugSummary(app))")
            return 0...0
        }
        return lower...upper
    }

    private func activeTimelineTextInputIndex(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> Int {
        let identifier = activeTimelineTextInputIdentifier(app, timeout: timeout)
        guard let index = Int(identifier.split(separator: ".").last ?? "") else {
            XCTFail("Missing readable timeline text input index for \(identifier): \(keyboardNavigationDebugSummary(app))")
            return -1
        }
        return index
    }

    private func nonEditingVisibleTimelineSegmentTile(
        _ app: XCUIApplication,
        excludingIndex editingIndex: Int,
        timeout: TimeInterval = 2
    ) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
        let firstTile = query.firstMatch
        XCTAssertTrue(
            firstTile.waitForExistence(timeout: timeout),
            "Missing timeline subtitle segment tiles: \(keyboardNavigationDebugSummary(app))"
        )
        let centerX = app.frame.midX
        let safeMinX = app.frame.minX + 150
        let safeMaxX = app.frame.maxX - 150
        let visibleTiles = query.allElementsBoundByIndex.filter { element in
            guard element.exists, element.frame.width > 0 else { return false }
            guard let index = Int(element.identifier.split(separator: ".").last ?? "") else { return false }
            return index != editingIndex
        }
        let preferredTiles = visibleTiles.filter { element in
            let midX = element.frame.midX
            return midX >= safeMinX
                && midX <= safeMaxX
                && abs(midX - centerX) >= 80
        }
        let candidatePool = preferredTiles.isEmpty ? visibleTiles : preferredTiles
        guard let tile = candidatePool.max(by: {
            abs($0.frame.midX - centerX) < abs($1.frame.midX - centerX)
        }) else {
            XCTFail("Missing non-editing visible subtitle segment tile: \(keyboardNavigationDebugSummary(app))")
            return firstTile
        }
        return tile
    }

    private func preferredVisibleElement(
        _ app: XCUIApplication,
        identifier: String,
        intersecting targetFrame: CGRect,
        timeout: TimeInterval = 2
    ) -> XCUIElement? {
        let query = app.descendants(matching: .any).matching(identifier: identifier)
        let firstElement = query.firstMatch
        XCTAssertTrue(
            firstElement.waitForExistence(timeout: timeout),
            "Missing element \(identifier): \(keyboardNavigationDebugSummary(app))"
        )

        let candidates = query.allElementsBoundByIndex.filter { element in
            guard element.exists else { return false }
            let frame = element.frame
            guard frame.width > 1, frame.height > 1 else { return false }
            return frame.intersects(targetFrame)
        }

        if let preferred = candidates.max(by: { lhs, rhs in
            (lhs.frame.width * lhs.frame.height) < (rhs.frame.width * rhs.frame.height)
        }) {
            return preferred
        }

        return query.allElementsBoundByIndex.first(where: { $0.exists })
    }

    private func assertFrameAlmostEqual(
        _ lhs: CGFloat,
        _ rhs: CGFloat,
        accuracy: CGFloat,
        _ message: @autoclosure () -> String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertLessThanOrEqual(abs(lhs - rhs), accuracy, message(), file: file, line: line)
    }

    private func assertHelpTextContains(_ app: XCUIApplication, _ text: String, timeout: TimeInterval = 5) {
        let predicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)
        let element = app.descendants(matching: .any).matching(predicate).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing Help text containing: \(text)")
    }

    @MainActor
    func testEditorAutomationIdentifiersExist() throws {
        let app = launchAppWithLocalFixture()
        print("DEBUG HIERARCHY FOR TEST: \n\(app.debugDescription)")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")

        XCTAssertTrue(app.buttons[openFileTitle].waitForExistence(timeout: 5), "Missing Open File button")
        XCTAssertTrue(app.buttons[videoTitle].waitForExistence(timeout: 5), "Missing Video button")
        XCTAssertTrue(app.buttons[settingsTitle].waitForExistence(timeout: 5), "Missing Settings button")
        XCTAssertTrue(app.buttons[saveTitle].waitForExistence(timeout: 5), "Missing Save button")
        XCTAssertTrue(app.buttons[captionTitle].waitForExistence(timeout: 5), "Missing Caption button")
        XCTAssertFalse(app.buttons["button.subtitle_undo"].exists, "Undo bottom-menu button should be removed")
        XCTAssertFalse(app.buttons["button.subtitle_redo"].exists, "Redo bottom-menu button should be removed")
        XCTAssertTrue(app.buttons[helpTitle].waitForExistence(timeout: 5), "Missing Help button")
        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button")

        XCTAssertTrue(app.buttons["button.video.playPause"].firstMatch.waitForExistence(timeout: 5), "Missing play button")
        XCTAssertTrue(app.buttons[seekZeroTitle].waitForExistence(timeout: 5), "Missing seek-zero button")
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename")
        XCTAssertTrue(app.descendants(matching: .any)["button.trackpad.zoom_in"].waitForExistence(timeout: 5), "Missing trackpad zoom-in button")
        XCTAssertTrue(app.descendants(matching: .any)["button.trackpad.special.playback"].waitForExistence(timeout: 5), "Missing trackpad special play/pause button")
        XCTAssertTrue(app.buttons["Del"].waitForExistence(timeout: 5), "Missing silence-row delete button")
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_add."))
                .firstMatch
                .exists,
            "Silence rows should not show the legacy plus icon button"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.subtitle_segment_delete."))
                .firstMatch
                .exists,
            "Subtitle editor rows should not show the legacy x delete icon"
        )

        let subtitleTextPredicate = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            firstSubtitleText,
            firstSubtitleText
        )
        let subtitleText = app.descendants(matching: .any).matching(subtitleTextPredicate).firstMatch
        XCTAssertTrue(subtitleText.waitForExistence(timeout: 5), "Loaded SRT text was not shown")
    }

    @MainActor
    func testSubtitleEditorRowsHideLegacyIconButtons() throws {
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        XCTAssertTrue(app.buttons["Del"].waitForExistence(timeout: 5), "Missing silence-row Del button")
        XCTAssertTrue(app.buttons[addRowTitle].waitForExistence(timeout: 5), "Missing silence-row Add button")
        XCTAssertTrue(app.buttons[addSubTitle].waitForExistence(timeout: 5), "Missing silence-row Sub button")

        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_add."))
                .firstMatch
                .exists,
            "Silence rows should not show the legacy plus icon button"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.subtitle_segment_delete."))
                .firstMatch
                .exists,
            "Subtitle editor rows should not show the legacy x delete icon"
        )
    }

    @MainActor
    func testTouchingTimelineSubtitleSegmentSelectsIt() throws {
        let app = launchAppWithLocalFixture()

        let secondSegmentTile = app.descendants(matching: .any)["tile.subtitle_segment.2"]
        XCTAssertTrue(secondSegmentTile.waitForExistence(timeout: 8), "Missing second timeline subtitle segment tile")
        XCTAssertTrue(
            (secondSegmentTile.value as? String)?.contains("selected no") == true,
            "Second timeline subtitle segment should start unselected in the preload fixture"
        )

        secondSegmentTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let selectedPredicate = NSPredicate(format: "value CONTAINS %@", "selected yes")
        expectation(for: selectedPredicate, evaluatedWith: secondSegmentTile)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testTouchingTimelineSilenceSegmentEdgeSelectsIt() throws {
        let app = launchAppWithLocalFixture()

        let silenceSegmentQuery = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.silence_segment."))
        XCTAssertTrue(silenceSegmentQuery.firstMatch.waitForExistence(timeout: 8), "Missing timeline silence segment tile")

        let preferredSilenceSegment = app.descendants(matching: .any)["tile.silence_segment.4"].firstMatch
        let silenceSegmentTile = preferredSilenceSegment.waitForExistence(timeout: 2)
            ? preferredSilenceSegment
            : silenceSegmentQuery.firstMatch
        XCTAssertTrue(silenceSegmentTile.exists, "Missing visible timeline silence segment tile")

        func selectedSubtitleChangeEntries() -> [[String: Any]] {
            ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? [])
                .filter {
                    ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "selected_subtitle_change"
                }
        }

        let initialSelectionChangeCount = selectedSubtitleChangeEntries().count
        let edgeTap = silenceSegmentTile
            .coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: 12, dy: 0))
        edgeTap.tap()

        let deadline = Date().addingTimeInterval(5)
        var selectionChangeEntries = selectedSubtitleChangeEntries()
        while Date() < deadline {
            selectionChangeEntries = selectedSubtitleChangeEntries()
            if selectionChangeEntries.count > initialSelectionChangeCount {
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertGreaterThan(
            selectionChangeEntries.count,
            initialSelectionChangeCount,
            "Silence timeline segment edge tap should select a silence segment; recent entries=\(inputDiagnosticsEntries(timeout: 1).suffix(12))"
        )
    }

    @MainActor
    func testTimelineInlineEditShowsSegmentTextInput() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let timelineTextInput = app.textViews
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
            .firstMatch
        XCTAssertTrue(
            timelineTextInput.waitForExistence(timeout: 8),
            "Timeline inline edit should show a timeline subtitle text input: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testNarrowVideoPlayerKeepsTruncatedFilenameVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON": "{\"subtitleWidthFraction\":0.78,\"topHeightFraction\":0.34}"
            ]
        )

        let truncatedFilename = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(truncatedFilename.waitForExistence(timeout: 12), "Missing video filename label in narrow player layout")
        XCTAssertEqual(truncatedFilename.label, "subtitle_be...mp4", "Narrow player should keep a prefix-preserving truncated filename visible")

        XCTAssertFalse(app.descendants(matching: .any)["label.video.info"].exists, "Narrow player should drop the metadata line before hiding the filename")
    }

    @MainActor
    func testGlobalCanvasAccessibilityReportsOverlapCountForCulpritRowsOnly() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_GLOBAL_CANVAS_OVERLAP": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")

        let overlapPredicate = NSPredicate(format: "identifier == %@ AND value CONTAINS %@", "screen.editor", "overlap 2")
        let overlapSummary = app.descendants(matching: .any).matching(overlapPredicate).firstMatch
        XCTAssertTrue(overlapSummary.waitForExistence(timeout: 5), "Forced overlap state should keep only the two culprit rows in the overlap summary")
    }

    @MainActor
    func testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "metal-default-fallback-diagnostic.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "12",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath,
                "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        let secondRow = app.otherElements["row.subtitle_segment.2"].firstMatch
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "Missing row.subtitle_segment.2")
        secondRow.tap()

        let sample = try waitForTimelineRenderBackendSample("metal")
        XCTAssertEqual(sample["render_backend"] as? String, "metal")
        XCTAssertNotNil(sample["visible_segment_count"], "Timeline render sample should include visible_segment_count")
        XCTAssertNotNil(sample["swiftui_node_count_estimate"], "Timeline render sample should include swiftui_node_count_estimate")
        XCTAssertEqual(sample["uikit_input_overlay_enabled"] as? Bool, false)
        XCTAssertEqual(sample["metal_boundary_handle_chrome_enabled"] as? Bool, false)
        XCTAssertEqual(sample["subtitle_track_2d_renderer_enabled"] as? Bool, true)
        XCTAssertEqual(sample["metal_subtitle_segment_primitives_enabled"] as? Bool, false)
        if let visibleSegmentCount = sample["visible_segment_count"] as? Int,
           let swiftUINodeCountEstimate = sample["swiftui_node_count_estimate"] as? Int {
            XCTAssertEqual(swiftUINodeCountEstimate, visibleSegmentCount * 3)
        }
        XCTAssertTrue(app.descendants(matching: .any)["handle.subtitle_arrow.start"].firstMatch.waitForExistence(timeout: 5), "Missing start segment arrow handle")
        XCTAssertTrue(app.descendants(matching: .any)["handle.subtitle_arrow.end"].firstMatch.waitForExistence(timeout: 5), "Missing end segment arrow handle")
        XCTAssertTrue(app.descendants(matching: .any)["handle.diamond.start"].firstMatch.waitForExistence(timeout: 5), "Missing start diamond handle")
        XCTAssertTrue(app.descendants(matching: .any)["handle.diamond.end"].firstMatch.waitForExistence(timeout: 5), "Missing end diamond handle")
    }

    @MainActor
    func testTimelineRenderBackendDiagnosticSwiftUI() throws {
        try assertTimelineRenderBackendDiagnostic("swiftui")
    }

    @MainActor
    func testTimelineRenderBackendDiagnosticLayer() throws {
        try assertTimelineRenderBackendDiagnostic("layer")
    }

    @MainActor
    func testTimelineRenderBackendDiagnosticMetal() throws {
        try assertTimelineRenderBackendDiagnostic("metal")
    }

    @MainActor
    func testTimelinePlaybackSixtySecondMetricsSwiftUI() throws {
        try assertTimelinePlaybackSixtySecondMetrics(backend: "swiftui")
    }

    @MainActor
    func testTimelinePlaybackSixtySecondMetricsLayer() throws {
        try assertTimelinePlaybackSixtySecondMetrics(backend: "layer")
    }

    @MainActor
    func testTimelinePlaybackSixtySecondMetricsMetal() throws {
        try assertTimelinePlaybackSixtySecondMetrics(backend: "metal")
    }

    @MainActor
    func testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate() throws {
        try assertTimelinePlaybackSixtySecondMetrics(
            backend: "metal",
            testName: "timeline_playback_60s_default_candidate",
            extraEnvironment: metalDefaultCandidatePlaybackMetricEnvironment()
        )
    }

    @MainActor
    func testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        let oneFrameScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        XCTAssertTrue(oneFrameScaleButton.waitForExistence(timeout: 8), "Missing trackpad one-frame-scale zoom button")
        oneFrameScaleButton.tap()

        let playButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 8), "Missing footer play button")
        playButton.tap()

        let samples = try waitForTimelineRenderPacketSamples(
            backend: "metal",
            minimumFrame: 150,
            timeout: 14
        )
        let firstSample = try XCTUnwrap(samples.first)
        let lastSample = try XCTUnwrap(samples.last)

        let viewportWidth = try XCTUnwrap(doubleValue(lastSample["viewport_width"]))
        let playheadViewportX = try XCTUnwrap(doubleValue(lastSample["playhead_viewport_x"]))
        let firstContentOffsetX = try XCTUnwrap(doubleValue(firstSample["content_offset_x"]))
        let lastContentOffsetX = try XCTUnwrap(doubleValue(lastSample["content_offset_x"]))
        let firstPlayheadContentX = try XCTUnwrap(doubleValue(firstSample["playhead_content_x"]))
        let lastPlayheadContentX = try XCTUnwrap(doubleValue(lastSample["playhead_content_x"]))
        let tailHeight = try XCTUnwrap(doubleValue(lastSample["playhead_tail_height"]))
        let tailMinY = try XCTUnwrap(doubleValue(lastSample["playhead_tail_min_y"]))
        let tailMaxY = try XCTUnwrap(doubleValue(lastSample["playhead_tail_max_y"]))

        XCTAssertEqual(
            playheadViewportX,
            viewportWidth / 2,
            accuracy: 3,
            "Zoomed playback should keep the playhead visually center-locked: \(lastSample)"
        )
        XCTAssertEqual(lastSample["playhead_visible"] as? Bool, true, "Playhead should remain visible during playback: \(lastSample)")
        XCTAssertGreaterThan(tailHeight, 1, "Playhead tail should have positive height during playback: \(lastSample)")
        XCTAssertGreaterThan(tailMaxY, tailMinY, "Playhead tail bounds should not collapse during playback: \(lastSample)")
        XCTAssertGreaterThan(
            abs(lastContentOffsetX - firstContentOffsetX),
            1,
            "Playback should move the shared timeline content offset while the playhead stays centered"
        )
        XCTAssertGreaterThan(
            lastPlayheadContentX,
            firstPlayheadContentX + 1,
            "Playback should advance the timeline content position"
        )
    }

    @MainActor
    private func assertTimelineRenderBackendDiagnostic(_ backend: String) throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_TIMELINE_RENDER_BACKEND": backend,
                "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        let sample = try waitForTimelineRenderBackendSample(backend)
        XCTAssertEqual(sample["render_backend"] as? String, backend)
        XCTAssertNotNil(sample["visible_segment_count"], "Timeline render sample should include visible_segment_count")
        XCTAssertNotNil(sample["swiftui_node_count_estimate"], "Timeline render sample should include swiftui_node_count_estimate")
    }

    @MainActor
    private func assertTimelinePlaybackSixtySecondMetrics(
        backend: String,
        testName: String = "timeline_playback_60s",
        extraEnvironment: [String: String] = [:]
    ) throws {
        var environment = [
            "AISS_TIMELINE_RENDER_BACKEND": backend,
            "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1",
            "AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "0",
            "AISS_FORCE_LAUNCH_AD_MODE": "0",
            "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
        ]
        environment.merge(extraEnvironment, uniquingKeysWith: { _, new in new })
        let app = launchAppWithLocalFixture(
            extraEnvironment: environment
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing loaded fixture filename")
        if environment["AISS_AUTOSTART_PLAYBACK_FOR_UI_TESTS"] == "1" {
            _ = waitForPlaybackToggle(
                after: -1,
                isPlaying: true,
                step: "timeline-playback-60s-\(backend)-autostart"
            )
        } else {
            startPlaybackFromFooterTransport(
                app: app,
                step: "timeline-playback-60s-\(backend)-start"
            )
        }

        let summary = try waitForTimelinePlaybackMetricSummary(
            backend: backend,
            minimumElapsedMilliseconds: 58_000,
            timeout: 68
        )

        XCTAssertGreaterThanOrEqual(summary.sampleCount, 20, "Expected enough interval samples for p95: \(summary)")
        XCTAssertGreaterThanOrEqual(summary.maxElapsedMilliseconds, 58_000, "Expected near-60s playback metric run: \(summary)")
        XCTAssertGreaterThan(summary.lastFrame, summary.firstFrame + 1_200, "Playback frame should advance materially during the metric run: \(summary)")
        XCTAssertGreaterThan(summary.totalFrames, 1_200, "Fixture should expose enough frames for a 60s metric run: \(summary)")
        XCTAssertGreaterThanOrEqual(summary.cpuP95, 0, "CPU p95 should be parsed: \(summary)")
        XCTAssertGreaterThanOrEqual(summary.rssP95, 0, "RSS p95 should be parsed: \(summary)")
        XCTAssertGreaterThanOrEqual(summary.frameDropP95Milliseconds, 0, "Frame-drop p95 should be parsed: \(summary)")
        try writeTimelinePlaybackMetricSummary(
            summary,
            testName: testName
        )
    }

    private func waitForTimelineRenderPacketSamples(
        backend expectedBackend: String,
        minimumFrame: Int,
        timeout: TimeInterval
    ) throws -> [[String: Any]] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastSamples: [[String: Any]] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            let samples = entries
                .filter {
                    ($0["event"] as? String) == "timeline_render_packet_sample"
                        && ($0["render_backend"] as? String) == expectedBackend
                }
                .sorted {
                    (intValue($0["current_frame"]) ?? 0) < (intValue($1["current_frame"]) ?? 0)
                }
            lastSamples = samples
            if let lastFrame = samples.compactMap({ intValue($0["current_frame"]) }).last,
               lastFrame >= minimumFrame,
               samples.count >= 2 {
                return samples
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        throw NSError(
            domain: "TaptionUITests.TimelineRenderPacket",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Missing timeline render packet samples backend=\(expectedBackend) minimumFrame=\(minimumFrame); samples=\(lastSamples)"
            ]
        )
    }

    private func intValue(_ value: Any?) -> Int? {
        if let value = value as? Int {
            return value
        }
        if let value = value as? Double {
            return Int(value)
        }
        if let value = value as? String {
            return Int(value)
        }
        return nil
    }

    private func doubleValue(_ value: Any?) -> Double? {
        if let value = value as? Double {
            return value
        }
        if let value = value as? Int {
            return Double(value)
        }
        if let value = value as? String {
            return Double(value)
        }
        return nil
    }

    @MainActor
    func testSettingsPanelShowsTrackpadThemeAndTextControls() throws {
        let app = launchAppWithLocalFixture()

        let settingsButton = app.buttons[settingsTitle]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        settingsButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 3), "Editor should remain visible after opening Settings")
        XCTAssertTrue(app.buttons[helpTitle].exists, "Footer should remain mounted after opening Settings")
        XCTAssertFalse(app.buttons["button.settings.done"].exists, "Settings popup should not show a visible Done button")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.10))
        outsideCoordinate.tap()

        XCTAssertFalse(app.buttons["button.settings.text_size.decrease"].waitForExistence(timeout: 2), "Settings popup should dismiss when tapping outside")
    }

    @MainActor
    func testSubtitleStylePopupKeepsStableFrameAcrossTabsAndDismissesOutsideTap() throws {
        let app = launchAppWithLocalFixture()

        let styleButton = app.buttons["Caption"]
        XCTAssertTrue(styleButton.waitForExistence(timeout: 8), "Missing caption button")
        styleButton.tap()

        let applyButton = app.buttons["button.subtitle_style.apply"]
        let resetButton = app.buttons["button.subtitle_style.reset"]
        XCTAssertTrue(applyButton.waitForExistence(timeout: 8), "Missing subtitle style Apply button")
        XCTAssertTrue(resetButton.exists, "Missing subtitle style Reset button")
        XCTAssertFalse(app.buttons["button.subtitle_style.cancel"].exists, "Subtitle style popup should not show a visible Cancel button")

        let textTab = app.buttons["button.subtitle_style.tab.text"]
        let effectTab = app.buttons["button.subtitle_style.tab.effect"]
        let backgroundTab = app.buttons["button.subtitle_style.tab.background"]
        XCTAssertTrue(textTab.exists, "Missing Text tab")
        XCTAssertTrue(effectTab.exists, "Missing Effect tab")
        XCTAssertTrue(backgroundTab.exists, "Missing Background tab")

        let applyFrame = applyButton.frame
        let resetFrame = resetButton.frame

        effectTab.tap()
        let effectApplyFrame = applyButton.frame
        let effectResetFrame = resetButton.frame
        XCTAssertEqual(effectApplyFrame.minY, applyFrame.minY, accuracy: 0.5, "Effect tab should keep the popup footer height stable")
        XCTAssertEqual(effectApplyFrame.width, applyFrame.width, accuracy: 0.5, "Effect tab should keep the Apply button width stable")
        XCTAssertEqual(effectResetFrame.minY, resetFrame.minY, accuracy: 0.5, "Effect tab should keep the Reset button height stable")

        backgroundTab.tap()
        let backgroundApplyFrame = applyButton.frame
        let backgroundResetFrame = resetButton.frame
        XCTAssertEqual(backgroundApplyFrame.minY, applyFrame.minY, accuracy: 0.5, "Background tab should keep the popup footer height stable")
        XCTAssertEqual(backgroundApplyFrame.width, applyFrame.width, accuracy: 0.5, "Background tab should keep the Apply button width stable")
        XCTAssertEqual(backgroundResetFrame.minY, resetFrame.minY, accuracy: 0.5, "Background tab should keep the Reset button height stable")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.10))
        outsideCoordinate.tap()

        XCTAssertFalse(applyButton.waitForExistence(timeout: 2), "Subtitle style popup should dismiss when tapping outside")
    }

    @MainActor
    func testFloatingKeyboardNavigationOverlayAppearsForSubtitleEditorEdit() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(nextButton.isEnabled, "Subtitle editor mode should enable the row-next button")
        XCTAssertTrue(cursorLeftButton.isEnabled, "Subtitle editor mode should enable the cursor-left button")
        XCTAssertTrue(cursorRightButton.isEnabled, "Subtitle editor mode should enable the cursor-right button")
    }

    @MainActor
    func testSubtitleEditorKeyboardNavigationKeepsKeyboardVisibleAcrossRows() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(cursorLeftButton.exists, "Missing edit-mode cursor-left button")
        XCTAssertTrue(cursorRightButton.exists, "Missing edit-mode cursor-right button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        let initialHideCount = keyboardHideCount(app)
        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Moving to the next subtitle row should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Moving to the next subtitle row must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Moving back to the previous subtitle row should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Moving back to the previous subtitle row must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Cursor-left special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Cursor-left special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        cursorRightButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Cursor-right special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Cursor-right special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "ipad-edit-interaction-smoke.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        let endDiamondHandle = app.descendants(matching: .any)
            .matching(identifier: "handle.diamond.end")
            .firstMatch
        let endArrowHandle = app.descendants(matching: .any)
            .matching(identifier: "handle.subtitle_arrow.end")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode next button")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode cursor-left button")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing edit-mode cursor-right button")
        let endBoundaryHandle: XCUIElement
        if endDiamondHandle.waitForExistence(timeout: 3) {
            endBoundaryHandle = endDiamondHandle
        } else {
            XCTAssertTrue(endArrowHandle.waitForExistence(timeout: 5), "Missing edit-mode end boundary handle")
            endBoundaryHandle = endArrowHandle
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for timeline edit")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)

        tapSpecialElement(cursorLeftButton, failureMessage: "Missing cursor-left special button")
        tapSpecialElement(cursorRightButton, failureMessage: "Missing cursor-right special button")
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-interaction-smoke-after-cursor"
        )

        let handleOffsetX: CGFloat = endBoundaryHandle.frame.midX < app.frame.midX ? 36 : -36
        let handleStart = endBoundaryHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handleStart.press(
            forDuration: 0.12,
            thenDragTo: handleStart.withOffset(CGVector(dx: handleOffsetX, dy: 0))
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-interaction-smoke-after-diamond-drag"
        )

        var visitedTextInputIDs: Set<String> = [initialTextInputID]
        var reachedTerminalNext = false
        for _ in 0..<16 {
            let beforeID = activeTimelineTextInputIdentifier(app, timeout: 2)
            let burstNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(burstNextButton.waitForExistence(timeout: 2), "Missing next button during rapid next smoke")
            if !burstNextButton.isEnabled {
                reachedTerminalNext = true
                break
            }

            tapSpecialElement(burstNextButton, failureMessage: "Missing rapid next button")
            RunLoop.current.run(until: Date().addingTimeInterval(0.12))

            XCTAssertTrue(
                app.keyboards.firstMatch.waitForExistence(timeout: 2),
                "Rapid next should keep keyboard visible: \(keyboardNavigationDebugSummary(app))"
            )
            XCTAssertEqual(
                keyboardHideCount(app),
                initialHideCount,
                "Rapid next must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
            )

            let afterID = activeTimelineTextInputIdentifier(app, timeout: 2)
            if afterID == beforeID {
                reachedTerminalNext = true
                break
            }
            visitedTextInputIDs.insert(afterID)
        }

        XCTAssertGreaterThanOrEqual(
            visitedTextInputIDs.count,
            4,
            "Rapid next should advance across multiple subtitle inputs: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertTrue(
            reachedTerminalNext || visitedTextInputIDs.count >= 6,
            "Rapid next should either reach the end guard or traverse most of the preloaded fixture: \(keyboardNavigationDebugSummary(app))"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-interaction-smoke-after-rapid-next"
        )
        assertRecentNextTouchUsesTouchDownOrdering(step: "timeline-interaction-smoke-after-rapid-next")
        attachKeyboardAuditSnapshot(app, name: "timeline-interaction-smoke-final")
    }

    @MainActor
    func testLandscapeEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing landscape edit-mode next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing landscape edit-mode previous button")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing landscape trackpad")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "landscape-edit-initial")

        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-next"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-previous"
        )

        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-trackpad-drag"
        )
    }

    @MainActor
    func testLandscapeEditModeKeyboardAuditKeepsKeyboardAfterRowNavigationThenGlobalCanvasScrub() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.next").waitForExistence(timeout: 8), "Missing landscape edit-mode next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "landscape-global-scrub-initial")

        for _ in 0..<6 {
            let nextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(nextButton.waitForExistence(timeout: 2), "Missing next button during next burst")
            nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-next-burst"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-global-canvas-scrub"
        )
    }

    @MainActor
    func testLandscapeEditModeKeyboardAuditRowTapKeepsKeyboardVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let secondRow = app.otherElements["row.subtitle_segment.2"]

        XCTAssertTrue(secondRow.waitForExistence(timeout: 8), "Missing second subtitle-editor row")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "landscape-row-tap-initial")

        secondRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-row-tap-after-second-row"
        )

        let updatedTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            updatedTextInputID,
            initialTextInputID,
            "Tapping a different subtitle-editor row during editing should move the active text input: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testSubtitleEditorKeyboardHideDismissesEditMode() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        let hideButton = app.keyboards.firstMatch.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", "hide", "hide"))
            .firstMatch
        XCTAssertTrue(hideButton.waitForExistence(timeout: 5), "Missing software keyboard hide button")

        hideButton.tap()

        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1.5), "Keyboard hide should dismiss the software keyboard")
        XCTAssertFalse(cursorLeftButton.waitForExistence(timeout: 1.5), "Keyboard hide should leave subtitle edit mode")
    }

    @MainActor
    func testSubtitleEditorReturnEndsTextInput() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        app.typeKey(.return, modifierFlags: [])

        XCTAssertFalse(cursorLeftButton.waitForExistence(timeout: 1.5), "Return should end subtitle text input")
    }

    @MainActor
    func testTimelineEditModeLandscapeKeyboardHideDismissesEditMode() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing landscape timeline special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for timeline edit")

        let hideButton = app.keyboards.firstMatch.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", "hide", "hide"))
            .firstMatch
        XCTAssertTrue(hideButton.waitForExistence(timeout: 5), "Missing software keyboard hide button in timeline edit")

        hideButton.tap()

        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1.5), "Timeline keyboard hide should dismiss the software keyboard")
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 0)
        waitForEditorDebugMetric(app, key: "route", equals: 0)
        XCTAssertTrue(previousButton.waitForExistence(timeout: 1.5), "Landscape special controls should still exist after leaving edit mode")
    }

    @MainActor
    func testFloatingKeyboardNavigationOverlayShowsControlsForTimelineEdit() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline"
            ]
        )

        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing timeline edit special widget")
        XCTAssertTrue(nextButton.isEnabled, "Timeline mode should keep the row-next button active")
        XCTAssertTrue(cursorLeftButton.isEnabled, "Timeline mode should keep the cursor-left button active")
        XCTAssertTrue(cursorRightButton.isEnabled, "Timeline mode should keep the cursor-right button active")
    }

    @MainActor
    func testTimelineEditModeLandscapeKeepsZoomWidgetBesideVideoRail() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )

        let activeTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let activeTextInput = app.textViews[activeTextInputID]
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        let videoPanel = app.descendants(matching: .any)["panel.video_player"]
        let playbackTransport = app.descendants(matching: .any)["group.video.transport"]
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let touchpadFrame = app.descendants(matching: .any)["frame.landscape.touchpad"].firstMatch
        let timelineFrame = app.descendants(matching: .any)["frame.landscape.timeline_stack"].firstMatch
        let subtitleEditorFrame = app.descendants(matching: .any)["frame.landscape.subtitle_editor"].firstMatch
        let mainPlaybackFrame = app.descendants(matching: .any)["frame.landscape.main_playback"].firstMatch
        let videoPlayerFrame = app.descendants(matching: .any)["frame.landscape.video_player"].firstMatch
        let specialButtonsFrame = app.descendants(matching: .any)["frame.landscape.special_buttons"].firstMatch
        let zoomWidgetFrame = app.descendants(matching: .any)["frame.landscape.zoom_widget"].firstMatch
        let resizeHandle = app.descendants(matching: .any)["handle.video.bottom_left_resize"].firstMatch
        let legacyEditingHandle = app.descendants(matching: .any)["handle.editor_layout.editing_bottom_left"].firstMatch
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(activeTextInput.waitForExistence(timeout: 2), "Missing active timeline text input")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing zoom-in button for timeline surface-pan viewport audit")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing special previous button for landscape video-rail audit")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing special next button for landscape video-rail audit")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing special cursor-left button for landscape video-rail audit")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing special cursor-right button for landscape video-rail audit")
        XCTAssertTrue(videoPanel.waitForExistence(timeout: 8), "Missing video panel for landscape video-rail audit")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing global canvas for landscape video-rail audit")
        XCTAssertTrue(playbackTransport.waitForExistence(timeout: 8), "Missing playback transport for keyboard-edge audit")
        XCTAssertTrue(touchpadFrame.waitForExistence(timeout: 8), "Missing landscape touchpad frame")
        XCTAssertTrue(timelineFrame.exists, "Missing landscape timeline stack frame")
        XCTAssertTrue(subtitleEditorFrame.exists, "Missing landscape subtitle editor frame")
        XCTAssertTrue(mainPlaybackFrame.exists, "Missing landscape main playback frame")
        XCTAssertTrue(videoPlayerFrame.exists, "Missing landscape video player frame")
        XCTAssertTrue(specialButtonsFrame.exists, "Missing landscape special buttons frame")
        XCTAssertTrue(zoomWidgetFrame.exists, "Missing landscape zoom widget frame")
        XCTAssertTrue(resizeHandle.waitForExistence(timeout: 8), "Missing landscape edit bottom-left handle")
        XCTAssertFalse(legacyEditingHandle.exists, "Landscape edit mode should not keep the legacy editing handle alive")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 8), "Missing timeline software keyboard")
        attachKeyboardAuditSnapshot(app, name: "landscape-video-rail")

        assertFrameAlmostEqual(timelineFrame.frame.maxX, specialButtonsFrame.frame.minX, accuracy: 2, "Timeline stack should expand to the fixed control rail")
        assertFrameAlmostEqual(touchpadFrame.frame.maxX, timelineFrame.frame.maxX, accuracy: 2, "Touchpad should follow the expanded timeline edge")
        assertFrameAlmostEqual(subtitleEditorFrame.frame.maxX, videoPlayerFrame.frame.minX, accuracy: 2, "Subtitle editor should extend to the video player edge")
        assertFrameAlmostEqual(videoPlayerFrame.frame.minX, specialButtonsFrame.frame.maxX, accuracy: 2, "Video player should start after the special frame")
        assertFrameAlmostEqual(videoPlayerFrame.frame.minX, zoomWidgetFrame.frame.maxX, accuracy: 2, "Video player should start after the zoom frame")
        assertFrameAlmostEqual(specialButtonsFrame.frame.width, zoomWidgetFrame.frame.width, accuracy: 2, "Zoom and special control rail width should stay fixed together")
        assertFrameAlmostEqual(subtitleEditorFrame.frame.maxY, timelineFrame.frame.minY, accuracy: 2, "Subtitle editor should sit above the timeline stack")
        assertFrameAlmostEqual(timelineFrame.frame.maxY, touchpadFrame.frame.minY, accuracy: 2, "Timeline stack should sit above the touchpad")
        assertFrameAlmostEqual(zoomWidgetFrame.frame.minY, subtitleEditorFrame.frame.maxY, accuracy: 2, "Zoom frame should sit directly under the subtitle editor lane")
        assertFrameAlmostEqual(zoomWidgetFrame.frame.maxY, specialButtonsFrame.frame.minY, accuracy: 2, "Zoom frame should sit above the special frame")
        assertFrameAlmostEqual(specialButtonsFrame.frame.maxY, keyboard.frame.minY, accuracy: 2, "Special frame should extend down to the keyboard origin")
        XCTAssertTrue(mainPlaybackFrame.frame.insetBy(dx: 1, dy: 1).intersects(touchpadFrame.frame.insetBy(dx: 1, dy: 1)), "Main playback may overlap the touchpad around the center origin")
        XCTAssertFalse(timelineFrame.frame.insetBy(dx: 1, dy: 1).intersects(videoPlayerFrame.frame.insetBy(dx: 1, dy: 1)), "Timeline and video frames must not overlap")
        XCTAssertFalse(specialButtonsFrame.frame.insetBy(dx: 1, dy: 1).intersects(videoPlayerFrame.frame.insetBy(dx: 1, dy: 1)), "Special and video frames must not overlap")
        XCTAssertFalse(mainPlaybackFrame.frame.insetBy(dx: 1, dy: 1).intersects(videoPlayerFrame.frame.insetBy(dx: 1, dy: 1)), "Main playback should not overlap the video frame")
        XCTAssertFalse(mainPlaybackFrame.frame.insetBy(dx: 1, dy: 1).intersects(specialButtonsFrame.frame.insetBy(dx: 1, dy: 1)), "Main playback should not overlap the special frame")
        XCTAssertFalse(zoomWidgetFrame.frame.insetBy(dx: 1, dy: 1).intersects(subtitleEditorFrame.frame.insetBy(dx: 1, dy: 1)), "Zoom and subtitle editor frames must touch but not overlap")
        XCTAssertTrue(zoomWidgetFrame.frame.contains(zoomInButton.frame), "Zoom button should stay inside the pink zoom frame: zoom=\(zoomInButton.frame) frame=\(zoomWidgetFrame.frame)")
        XCTAssertTrue(specialButtonsFrame.frame.contains(previousButton.frame), "Previous button should stay inside the special frame")
        XCTAssertTrue(specialButtonsFrame.frame.contains(nextButton.frame), "Next button should stay inside the special frame")
        XCTAssertTrue(specialButtonsFrame.frame.contains(cursorLeftButton.frame), "Cursor-left button should stay inside the special frame")
        XCTAssertTrue(specialButtonsFrame.frame.contains(cursorRightButton.frame), "Cursor-right button should stay inside the special frame")
        XCTAssertTrue(videoPlayerFrame.frame.contains(videoPanel.frame), "Video panel should stay inside the video player frame")
        XCTAssertLessThanOrEqual(
            videoPlayerFrame.frame.maxY,
            keyboard.frame.minY + 1,
            "Video player frame should stop at the keyboard edge without hiding behind it: videoFrame=\(videoPlayerFrame.frame) keyboardFrame=\(keyboard.frame)"
        )
        XCTAssertTrue(mainPlaybackFrame.frame.contains(playbackTransport.frame), "Playback transport should stay inside the main playback frame")
        XCTAssertLessThanOrEqual(
            abs(keyboard.frame.minY - playbackTransport.frame.maxY),
            14,
            "Landscape timeline editing should pin the main playback widget to the keyboard edge: transportFrame=\(playbackTransport.frame) keyboardFrame=\(keyboard.frame) | \(keyboardNavigationDebugSummary(app))"
        )

        let initialVideoMinX = videoPlayerFrame.frame.minX
        let initialVideoMinY = videoPlayerFrame.frame.minY
        let visibleVideoBottom = min(videoPanel.frame.maxY, keyboard.frame.minY)
        XCTAssertLessThanOrEqual(
            resizeHandle.frame.maxX,
            initialVideoMinX + 2,
            "Landscape edit resize handle should sit outside the video rail's lower-left corner: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPanel.frame) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertGreaterThanOrEqual(
            resizeHandle.frame.maxX,
            initialVideoMinX - 16,
            "Landscape edit resize handle should remain attached just outside the video rail's left edge: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPanel.frame) beforeY=\(initialVideoMinY) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertLessThanOrEqual(
            resizeHandle.frame.minY,
            visibleVideoBottom + 6,
            "Landscape edit resize handle should attach just below the video rail bottom edge: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPanel.frame) keyboardFrame=\(keyboard.frame) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertGreaterThanOrEqual(
            resizeHandle.frame.minY,
            visibleVideoBottom - 6,
            "Landscape edit resize handle should stay outside the video rail bottom edge instead of floating inside the player: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPanel.frame) keyboardFrame=\(keyboard.frame) beforeY=\(initialVideoMinY) | \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testLandscapeTimelineSpecialNextRecentersActiveInputInTimelineFrame() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let timelineFrame = app.descendants(matching: .any)["frame.landscape.timeline_stack"].firstMatch
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing landscape next button for recenter audit")
        XCTAssertTrue(timelineFrame.waitForExistence(timeout: 8), "Missing landscape timeline stack frame for recenter audit")

        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        var nextTextInputID = initialTextInputID
        for _ in 0..<3 {
            nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let deadline = Date().addingTimeInterval(1.2)
            while Date() < deadline {
                let candidate = activeTimelineTextInputIdentifier(app, timeout: 0.2)
                if candidate != initialTextInputID {
                    nextTextInputID = candidate
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            if nextTextInputID != initialTextInputID {
                break
            }
        }

        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Landscape special next should move editing to a different subtitle before recentering: \(keyboardNavigationDebugSummary(app))"
        )

        let nextTextInput = app.textViews[nextTextInputID]
        XCTAssertTrue(nextTextInput.waitForExistence(timeout: 2), "Missing recentered active timeline text input")
        let nextIndex = Int(nextTextInputID.split(separator: ".").last ?? "") ?? -1
        let nextSegmentTile = try XCTUnwrap(
            preferredVisibleElement(
                app,
                identifier: "tile.subtitle_segment.\(nextIndex)",
                intersecting: timelineFrame.frame
            ),
            "Missing active subtitle tile for recenter audit"
        )
        assertFrameAlmostEqual(
            nextSegmentTile.frame.midX,
            timelineFrame.frame.midX,
            accuracy: 110,
            "Landscape special next should keep the active subtitle near the timeline frame center: tileFrame=\(nextSegmentTile.frame) textFrame=\(nextTextInput.frame) timelineFrame=\(timelineFrame.frame) | \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPortraitTimelineEditModeMatchesNormalSpecialWidgetGeometryAndLogsLayout() throws {
        XCUIDevice.shared.orientation = .portrait
        let normalApp = launchAppWithLocalFixture(
            maxPreloadSegments: "20",
            extraEnvironment: [
                "AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION": "1"
            ]
        )

        let normalZoomIn = normalApp.descendants(matching: .any)["button.trackpad.zoom_in"]
        let normalPrevious = specialElement(normalApp, id: "button.trackpad.special.previous")
        let normalNext = specialElement(normalApp, id: "button.trackpad.special.next")

        XCTAssertTrue(normalZoomIn.waitForExistence(timeout: 8), "Missing normal portrait zoom-in button")
        XCTAssertTrue(normalPrevious.waitForExistence(timeout: 8), "Missing normal portrait previous button")
        XCTAssertTrue(normalNext.waitForExistence(timeout: 8), "Missing normal portrait next button")

        let normalZoomFrame = normalZoomIn.frame
        let normalPreviousFrame = normalPrevious.frame
        let normalNextFrame = normalNext.frame
        let normalSpecialGap = normalPreviousFrame.minY - normalZoomFrame.maxY

        normalApp.terminate()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))

        XCUIDevice.shared.orientation = .portrait
        let editingApp = launchAppWithLocalFixture(
            maxPreloadSegments: "20",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION": "1",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let editZoomIn = editingApp.descendants(matching: .any)["button.trackpad.zoom_in"]
        let editPrevious = specialElement(editingApp, id: "button.trackpad.special.previous")
        let editNext = specialElement(editingApp, id: "button.trackpad.special.next")

        XCTAssertTrue(editZoomIn.waitForExistence(timeout: 8), "Missing edit portrait zoom-in button")
        XCTAssertTrue(editPrevious.waitForExistence(timeout: 8), "Missing edit portrait previous button")
        XCTAssertTrue(editNext.waitForExistence(timeout: 8), "Missing edit portrait next button")
        XCTAssertTrue(editingApp.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait software keyboard")

        let editZoomFrame = editZoomIn.frame
        let editPreviousFrame = editPrevious.frame
        let editNextFrame = editNext.frame
        let editSpecialGap = editPreviousFrame.minY - editZoomFrame.maxY
        let geometryMessage = "normal zoom=\(normalZoomFrame) previous=\(normalPreviousFrame) next=\(normalNextFrame); edit zoom=\(editZoomFrame) previous=\(editPreviousFrame) next=\(editNextFrame) | \(keyboardNavigationDebugSummary(editingApp))"

        assertFrameAlmostEqual(editZoomFrame.midX, normalZoomFrame.midX, accuracy: 4, geometryMessage)
        assertFrameAlmostEqual(editPreviousFrame.minX, normalPreviousFrame.minX, accuracy: 4, geometryMessage)
        assertFrameAlmostEqual(editNextFrame.maxX, normalNextFrame.maxX, accuracy: 4, geometryMessage)
        assertFrameAlmostEqual(editPreviousFrame.width, normalPreviousFrame.width, accuracy: 3, geometryMessage)
        assertFrameAlmostEqual(editPreviousFrame.height, normalPreviousFrame.height, accuracy: 3, geometryMessage)
        assertFrameAlmostEqual(editNextFrame.width, normalNextFrame.width, accuracy: 3, geometryMessage)
        assertFrameAlmostEqual(editNextFrame.height, normalNextFrame.height, accuracy: 3, geometryMessage)
        assertFrameAlmostEqual(editSpecialGap, normalSpecialGap, accuracy: 4, geometryMessage)

        let layoutEntries = inputDiagnosticsEntries(timeout: 3).filter {
            ($0["event"] as? String) == "input_trackpad_control_layout"
                && ($0["layout_mode"] as? String) == "portrait_integrated"
        }
        guard let layoutEntry = layoutEntries.last else {
            XCTFail("Missing portrait integrated trackpad layout diagnostics: \(keyboardNavigationDebugSummary(editingApp))")
            return
        }
        XCTAssertEqual(layoutEntry["screen"] as? String, "editor")
        XCTAssertEqual(layoutEntry["screen_mode"] as? String, "editor_text_editing")
        XCTAssertEqual(layoutEntry["ui_mode"] as? String, "portrait_editing")
        XCTAssertEqual(layoutEntry["special_area_source"] as? String, "control_column")
        XCTAssertEqual(layoutEntry["uses_floating_text_navigation_widget"] as? Bool, false)
        XCTAssertEqual(layoutEntry["keeps_touch_widget_visible_during_editing"] as? Bool, true)
        XCTAssertEqual(layoutEntry["is_keyboard_visible_during_editing"] as? Bool, true)
        XCTAssertEqual(layoutEntry["input_kind"] as? String, "ui_layout")
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsKeyboardAfterNextBurstThenGlobalCanvasScrub() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "timeline-global-scrub-initial")

        for _ in 0..<8 {
            let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline next burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-after-next-burst"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-after-global-canvas-scrub"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsNavigationContextAfterGlobalCanvasScrubThenNext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-global-scrub-next-initial")

        for _ in 0..<5 {
            let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-next-after-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-next-after-burst"
        )
        assertRecentNextTouchUsesTouchDownOrdering(
            step: "timeline-global-scrub-next-after-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-global-scrub-next-after-burst"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-next-after-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-next-after-scrub"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-global-scrub-next-after-scrub"
        )
        assertCurrentRunDiagnosticsSuppressScrubTransfer(
            step: "timeline-global-scrub-next-after-scrub"
        )

        let delayedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(delayedNextButton.waitForExistence(timeout: 2), "Missing next button after global canvas scrub")
        delayedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-next-after-scrub-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-next-after-scrub-next"
        )
        assertRecentNextTouchUsesTouchDownOrdering(
            step: "timeline-global-scrub-next-after-scrub-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-global-scrub-next-after-scrub-next"
        )

        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            initialTextInputID,
            "Timeline next after global canvas scrub should resume inline text editing on a new segment: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineInputOverlayMetalGlobalCanvasScrubSmoke() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: metalDefaultCandidateEnvironment(
                extra: ["AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath]
            )
        )

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalDefaultCandidateRenderSample(renderSample)

        let initialHideCount = keyboardHideCount(app)
        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.86, dy: 0.50))
        let scrubCheckpoint = Date().addingTimeInterval(-0.05)
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-input-overlay-metal-global-canvas-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-input-overlay-metal-global-canvas-scrub"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-input-overlay-metal-global-canvas-scrub",
            since: scrubCheckpoint
        )

        let overlaySample = try waitForTimelineInputOverlaySample(
            targetKind: "global_canvas",
            phase: "ended"
        )
        XCTAssertEqual(overlaySample["capture_decision"] as? String, "capture")
        XCTAssertEqual(overlaySample["render_backend"] as? String, "metal")
        XCTAssertEqual(overlaySample["preview_target_kind"] as? String, "global_canvas")
        XCTAssertEqual(overlaySample["commit_location_source"] as? String, "actual")
    }

    @MainActor
    func testTimelineInputOverlayMetalGlobalCanvasRepeatedScrubTwentySmoke() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: metalDefaultCandidateEnvironment(
                extra: ["AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath]
            )
        )

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalDefaultCandidateRenderSample(renderSample)

        let initialHideCount = keyboardHideCount(app)
        let scrubCheckpoint = Date().addingTimeInterval(-0.05)
        for index in 0..<20 {
            let movesRight = index.isMultiple(of: 2)
            let startX: CGFloat = movesRight ? 0.24 : 0.86
            let endX: CGFloat = movesRight ? 0.86 : 0.24
            let y: CGFloat = 0.44 + CGFloat(index % 3) * 0.04
            let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: startX, dy: y))
            let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: endX, dy: y))
            scrubStart.press(forDuration: 0.03, thenDragTo: scrubEnd)
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-input-overlay-metal-global-canvas-repeated-scrub-20"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-input-overlay-metal-global-canvas-repeated-scrub-20"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-input-overlay-metal-global-canvas-repeated-scrub-20",
            since: scrubCheckpoint
        )

        let overlaySamples = timelineInputOverlaySamples(
            targetKind: "global_canvas",
            since: scrubCheckpoint
        )
        let terminalSamples = overlaySamples.filter { ($0["phase"] as? String) == "ended" }
        XCTAssertGreaterThanOrEqual(
            terminalSamples.count,
            20,
            "Repeated global canvas scrub should emit one ended overlay sample per drag; samples=\(overlaySamples)"
        )
        XCTAssertTrue(
            terminalSamples.allSatisfy {
                ($0["render_backend"] as? String) == "metal"
                    && ($0["preview_target_kind"] as? String) == "global_canvas"
                    && ($0["commit_location_source"] as? String) == "actual"
            },
            "Repeated global canvas scrub should stay on the Metal overlay route with actual commit locations: \(terminalSamples)"
        )
        XCTAssertGreaterThanOrEqual(
            overlaySamples.filter { ($0["touch_began_to_preview_ms"] as? Double) != nil }.count,
            20,
            "Repeated global canvas scrub should emit touch-began preview latency diagnostics: \(overlaySamples)"
        )
    }

    @MainActor
    func testTimelineMetalNormalModeRepeatedWaveformAndZoomSmoke() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: metalRenderOnlyCandidateNormalModeEnvironment(
                extra: ["AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath]
            )
        )

        let waveformPanel = app.descendants(matching: .any)
            .matching(identifier: "panel.waveform")
            .firstMatch
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        let zoomOutButton = app.descendants(matching: .any)["button.trackpad.zoom_out"]

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing trackpad zoom-in button")
        XCTAssertTrue(zoomOutButton.waitForExistence(timeout: 8), "Missing trackpad zoom-out button")
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Normal mode should not auto-open the software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalRenderOnlyCandidateRenderSample(renderSample)

        let checkpoint = Date().addingTimeInterval(-0.05)
        for index in 0..<20 {
            let movesRight = index.isMultiple(of: 2)
            let startX: CGFloat = movesRight ? 0.14 : 0.86
            let endX: CGFloat = movesRight ? 0.86 : 0.14
            let y: CGFloat = 0.58 + CGFloat(index % 3) * 0.04
            let scrubStart = waveformPanel.coordinate(withNormalizedOffset: CGVector(dx: startX, dy: y))
            let scrubEnd = waveformPanel.coordinate(withNormalizedOffset: CGVector(dx: endX, dy: y))
            scrubStart.press(forDuration: 0.03, thenDragTo: scrubEnd)
            let expectedScrubCount = index + 1
            let scrubDeadline = Date().addingTimeInterval(1)
            while Date() < scrubDeadline {
                let scrubCount = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
                    .filter { entry in
                        guard (entry["event"] as? String) == "timeline_waveform_scrubbed",
                              let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                            return false
                        }
                        return timestamp >= checkpoint
                    }
                    .count
                if scrubCount >= expectedScrubCount {
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }

        for index in 0..<20 {
            if index < 10 {
                zoomInButton.tap()
            } else {
                zoomOutButton.tap()
            }

            let expectedZoomCount = index + 1
            let zoomDeadline = Date().addingTimeInterval(1)
            while Date() < zoomDeadline {
                let zoomCount = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
                    .filter { entry in
                        guard (entry["event"] as? String) == "trackpad_zoom_tool_used",
                              let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                            return false
                        }
                        return timestamp >= checkpoint
                    }
                    .count
                if zoomCount >= expectedZoomCount {
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        XCTAssertFalse(app.keyboards.firstMatch.exists, "Normal mode repeated input should not create the software keyboard")
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-metal-normal-mode-repeated-waveform-and-zoom",
            since: checkpoint
        )

        let waveformScrubs = latestDiagnosticsEntries().filter { entry in
            guard (entry["event"] as? String) == "timeline_waveform_scrubbed",
                  let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                return false
            }
            return timestamp >= checkpoint
        }
        let scrubbedFrames = waveformScrubs.compactMap { $0["target_frame"] as? Int }
        XCTAssertGreaterThanOrEqual(
            waveformScrubs.count,
            20,
            "Normal-mode repeated waveform scrub should emit one waveform scrub log per drag: \(waveformScrubs)"
        )
        XCTAssertGreaterThan(
            Set(scrubbedFrames).count,
            1,
            "Normal-mode repeated waveform scrub should move across multiple target frames: \(waveformScrubs)"
        )

        let latestEntries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
        let zoomLogs = latestEntries.filter {
            guard ($0["event"] as? String) == "trackpad_zoom_tool_used",
                  let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                return false
            }
            return timestamp >= checkpoint
        }
        let zoomTools = Set(zoomLogs.compactMap { $0["tool"] as? String })
        let zoomScales = zoomLogs.compactMap { $0["scale"] as? Double }
        XCTAssertGreaterThanOrEqual(
            zoomLogs.count,
            20,
            "Normal-mode repeated zoom should emit one zoom log per button input: \(zoomLogs)"
        )
        XCTAssertTrue(zoomTools.contains("zoom_in"), "Normal-mode repeated zoom should include zoom_in: \(zoomLogs)")
        XCTAssertTrue(zoomTools.contains("zoom_out"), "Normal-mode repeated zoom should include zoom_out: \(zoomLogs)")
        XCTAssertGreaterThan(
            Set(zoomScales.map { String(format: "%.4f", $0) }).count,
            1,
            "Normal-mode repeated zoom should move through multiple scales without exact device-specific values: \(zoomLogs)"
        )

        let renderSamples = latestEntries.filter {
            guard ($0["event"] as? String) == "timeline_render_packet_sample",
                  ($0["render_backend"] as? String) == "metal",
                  let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                return false
            }
            return timestamp >= checkpoint
        }
        let maxVisibleSegmentCount = renderSamples
            .compactMap { $0["visible_segment_count"] as? Int }
            .max() ?? 0
        XCTAssertGreaterThanOrEqual(
            renderSamples.count,
            2,
            "Normal-mode repeated input should keep producing Metal render packet samples: \(renderSamples)"
        )
        XCTAssertGreaterThanOrEqual(
            maxVisibleSegmentCount,
            4,
            "Normal-mode repeated input should exercise a many-segment timeline window: \(renderSamples)"
        )
        if let lastRenderSample = renderSamples.last {
            assertMetalRenderOnlyCandidateRenderSample(lastRenderSample)
        } else {
            XCTFail("Normal-mode repeated input should include a final Metal render sample")
        }
    }

    @MainActor
    func testTimelineMetalBackgroundForegroundResumeKeepsRenderAndInputAlive() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: metalRenderOnlyCandidateNormalModeEnvironment(
                extra: ["AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath]
            )
        )

        let waveformPanel = app.descendants(matching: .any)
            .matching(identifier: "panel.waveform")
            .firstMatch
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        let playButton = app.buttons["button.video.playPause"].firstMatch

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing trackpad zoom-in button")
        XCTAssertTrue(playButton.waitForExistence(timeout: 8), "Missing footer play button")

        let initialRenderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalRenderOnlyCandidateRenderSample(initialRenderSample)

        let playbackToggleCount = playbackToggleEntries().count
        playButton.tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCount,
            isPlaying: true,
            step: "timeline-metal-background-foreground-start-playback"
        )

        let lifecycleCheckpoint = Date().addingTimeInterval(-0.05)
        for _ in 0..<2 {
            XCUIDevice.shared.press(.home)
            RunLoop.current.run(until: Date().addingTimeInterval(0.8))
            app.activate()
            XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Editor should return after foreground activation")
            XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Waveform panel should return after foreground activation")
            XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Zoom button should return after foreground activation")
        }

        let postResumeCheckpoint = Date().addingTimeInterval(-0.05)
        let scrubStart = waveformPanel.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.62))
        let scrubEnd = waveformPanel.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.62))
        scrubStart.press(forDuration: 0.03, thenDragTo: scrubEnd)
        zoomInButton.tap()

        let resumeDeadline = Date().addingTimeInterval(3)
        while Date() < resumeDeadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            let hasPostResumeRender = entries.contains { entry in
                guard (entry["event"] as? String) == "timeline_render_packet_sample",
                      (entry["render_backend"] as? String) == "metal",
                      let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= postResumeCheckpoint
            }
            let hasPostResumeWaveformScrub = entries.contains { entry in
                guard (entry["event"] as? String) == "timeline_waveform_scrubbed",
                      let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= postResumeCheckpoint
            }
            let hasPostResumeZoom = entries.contains { entry in
                guard (entry["event"] as? String) == "trackpad_zoom_tool_used",
                      let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= postResumeCheckpoint
            }
            if hasPostResumeRender && hasPostResumeWaveformScrub && hasPostResumeZoom {
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
        let relaunchesAfterBackground = entries.filter { entry in
            guard (entry["event"] as? String) == "app_launched",
                  let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                return false
            }
            return timestamp >= lifecycleCheckpoint
        }
        let energySavingPauses = entries.filter { entry in
            guard (entry["event"] as? String) == "video_playback_paused_for_energy_saving",
                  (entry["reason"] as? String) == "background",
                  let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                return false
            }
            return timestamp >= lifecycleCheckpoint
        }
        XCTAssertTrue(
            relaunchesAfterBackground.isEmpty,
            "Background/foreground smoke should resume the same app process instead of proving a relaunch: \(relaunchesAfterBackground)"
        )
        XCTAssertFalse(
            energySavingPauses.isEmpty,
            "Background/foreground smoke should pause active playback for background energy saving: \(entries.suffix(20))"
        )
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Normal-mode background/foreground smoke should not create the software keyboard")
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-metal-background-foreground-resume",
            since: lifecycleCheckpoint
        )

        let postResumeRenderSamples = entries.filter { entry in
            guard (entry["event"] as? String) == "timeline_render_packet_sample",
                  (entry["render_backend"] as? String) == "metal",
                  let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                return false
            }
            return timestamp >= postResumeCheckpoint
        }
        let postResumeWaveformScrubs = entries.filter { entry in
            guard (entry["event"] as? String) == "timeline_waveform_scrubbed",
                  let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                return false
            }
            return timestamp >= postResumeCheckpoint
        }
        let postResumeZoomLogs = entries.filter { entry in
            guard (entry["event"] as? String) == "trackpad_zoom_tool_used",
                  let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                return false
            }
            return timestamp >= postResumeCheckpoint
        }
        XCTAssertFalse(
            postResumeRenderSamples.isEmpty,
            "Background/foreground resume should keep Metal render packet diagnostics alive after input: \(entries.suffix(20))"
        )
        XCTAssertFalse(
            postResumeWaveformScrubs.isEmpty,
            "Background/foreground resume should keep waveform input alive after activation: \(entries.suffix(20))"
        )
        XCTAssertFalse(
            postResumeZoomLogs.isEmpty,
            "Background/foreground resume should keep zoom input alive after activation: \(entries.suffix(20))"
        )
        if let lastRenderSample = postResumeRenderSamples.last {
            assertMetalRenderOnlyCandidateRenderSample(lastRenderSample)
        } else {
            XCTFail("Background/foreground resume should include a final Metal render sample")
        }
    }

    @MainActor
    func testWaveformPanelMetalRepeatedScrubTwentySmoke() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: metalRenderOnlyCandidateEnvironment(
                extra: ["AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath]
            )
        )

        let waveformPanel = app.descendants(matching: .any)
            .matching(identifier: "panel.waveform")
            .firstMatch

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalRenderOnlyCandidateRenderSample(renderSample)

        let initialHideCount = keyboardHideCount(app)
        let scrubCheckpoint = Date().addingTimeInterval(-0.05)
        for index in 0..<20 {
            let movesRight = index.isMultiple(of: 2)
            let startX: CGFloat = movesRight ? 0.14 : 0.86
            let endX: CGFloat = movesRight ? 0.86 : 0.14
            let y: CGFloat = 0.58 + CGFloat(index % 3) * 0.04
            let scrubStart = waveformPanel.coordinate(withNormalizedOffset: CGVector(dx: startX, dy: y))
            let scrubEnd = waveformPanel.coordinate(withNormalizedOffset: CGVector(dx: endX, dy: y))
            scrubStart.press(forDuration: 0.03, thenDragTo: scrubEnd)
            let expectedScrubCount = index + 1
            let scrubDeadline = Date().addingTimeInterval(1)
            while Date() < scrubDeadline {
                let scrubCount = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
                    .filter { entry in
                        guard (entry["event"] as? String) == "timeline_waveform_scrubbed",
                              let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                            return false
                        }
                        return timestamp >= scrubCheckpoint
                    }
                    .count
                if scrubCount >= expectedScrubCount {
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "waveform-panel-metal-repeated-scrub-20"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "waveform-panel-metal-repeated-scrub-20"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "waveform-panel-metal-repeated-scrub-20",
            since: scrubCheckpoint
        )

        let waveformScrubs = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { entry in
                guard (entry["event"] as? String) == "timeline_waveform_scrubbed",
                      let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                    return false
                }
                return timestamp >= scrubCheckpoint
            }
        let scrubbedFrames = waveformScrubs.compactMap { $0["target_frame"] as? Int }
        XCTAssertGreaterThanOrEqual(
            waveformScrubs.count,
            20,
            "Repeated waveform scrub should emit one completed waveform scrub log per drag: \(waveformScrubs)"
        )
        XCTAssertGreaterThan(
            Set(scrubbedFrames).count,
            1,
            "Repeated waveform scrub should move across multiple target frames: \(waveformScrubs)"
        )
    }

    @MainActor
    func testTimelineMetalZoomInOutManySegmentsRepeatedSmoke() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: metalRenderOnlyCandidateEnvironment(
                extra: ["AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath]
            )
        )

        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        let zoomOutButton = app.descendants(matching: .any)["button.trackpad.zoom_out"]

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing trackpad zoom-in button")
        XCTAssertTrue(zoomOutButton.waitForExistence(timeout: 8), "Missing trackpad zoom-out button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialRenderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalRenderOnlyCandidateRenderSample(initialRenderSample)

        let initialHideCount = keyboardHideCount(app)
        let zoomCheckpoint = Date().addingTimeInterval(-0.05)
        for index in 0..<20 {
            if index < 10 {
                zoomInButton.tap()
            } else {
                zoomOutButton.tap()
            }

            let expectedZoomCount = index + 1
            let zoomDeadline = Date().addingTimeInterval(1)
            while Date() < zoomDeadline {
                let zoomCount = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
                    .filter { entry in
                        guard (entry["event"] as? String) == "trackpad_zoom_tool_used",
                              let timestamp = diagnosticsTimestamp(entry["timestamp"]) else {
                            return false
                        }
                        return timestamp >= zoomCheckpoint
                    }
                    .count
                if zoomCount >= expectedZoomCount {
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-metal-zoom-in-out-many-segments-repeated"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-metal-zoom-in-out-many-segments-repeated"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-metal-zoom-in-out-many-segments-repeated",
            since: zoomCheckpoint
        )

        let latestEntries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
        let zoomLogs = latestEntries.filter {
            guard ($0["event"] as? String) == "trackpad_zoom_tool_used",
                  let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                return false
            }
            return timestamp >= zoomCheckpoint
        }
        let zoomTools = Set(zoomLogs.compactMap { $0["tool"] as? String })
        let zoomScales = zoomLogs.compactMap { $0["scale"] as? Double }
        XCTAssertGreaterThanOrEqual(
            zoomLogs.count,
            20,
            "Repeated zoom in/out should emit one zoom tool log per tap: \(zoomLogs)"
        )
        XCTAssertTrue(zoomTools.contains("zoom_in"), "Repeated zoom proof should include zoom_in logs: \(zoomLogs)")
        XCTAssertTrue(zoomTools.contains("zoom_out"), "Repeated zoom proof should include zoom_out logs: \(zoomLogs)")
        XCTAssertGreaterThan(
            Set(zoomScales.map { String(format: "%.4f", $0) }).count,
            1,
            "Repeated zoom proof should move through more than one scale without asserting device-specific CGFloat values: \(zoomLogs)"
        )
        XCTAssertTrue(
            zoomLogs.contains { ($0["fit_to_view"] as? Bool) == false },
            "Repeated zoom proof should leave fit-to-view and exercise scaled timeline geometry: \(zoomLogs)"
        )

        let renderSamples = latestEntries.filter {
            guard ($0["event"] as? String) == "timeline_render_packet_sample",
                  ($0["render_backend"] as? String) == "metal",
                  let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                return false
            }
            return timestamp >= zoomCheckpoint
        }
        let maxVisibleSegmentCount = renderSamples
            .compactMap { $0["visible_segment_count"] as? Int }
            .max() ?? 0
        XCTAssertGreaterThanOrEqual(
            renderSamples.count,
            2,
            "Repeated zoom proof should keep producing Metal render packet samples after zoom changes: \(renderSamples)"
        )
        XCTAssertGreaterThanOrEqual(
            maxVisibleSegmentCount,
            4,
            "Repeated zoom proof should exercise a many-segment timeline window without asserting exact layout counts: \(renderSamples)"
        )
        if let lastRenderSample = renderSamples.last {
            assertMetalRenderOnlyCandidateRenderSample(lastRenderSample)
        } else {
            XCTFail("Repeated zoom proof should include a final Metal render sample")
        }
    }

    @MainActor
    func testTimelineMetalSubtitleChromeVisualFallbackSnapshot() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "metal-candidate-subtitle-chrome-visual.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "12",
            extraEnvironment: metalRenderOnlyCandidateEnvironment(
                extra: [
                    "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                    "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
                ]
            )
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let secondRow = app.otherElements["row.subtitle_segment.2"].firstMatch
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "Missing row.subtitle_segment.2")
        secondRow.tap()

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        XCTAssertEqual(renderSample["render_backend"] as? String, "metal")
        XCTAssertGreaterThanOrEqual(renderSample["display_hz"] as? Int ?? 0, 60)
        XCTAssertEqual(renderSample["uikit_input_overlay_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["on_demand_handles_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["on_demand_chrome_overlays_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["render_only_drag_preview_enabled"] as? Bool, false)

        let startArrow = app.descendants(matching: .any)["handle.subtitle_arrow.start"].firstMatch
        let endArrow = app.descendants(matching: .any)["handle.subtitle_arrow.end"].firstMatch
        let startDiamond = app.descendants(matching: .any)["handle.diamond.start"].firstMatch
        let endDiamond = app.descendants(matching: .any)["handle.diamond.end"].firstMatch

        XCTAssertTrue(startArrow.waitForExistence(timeout: 5), "Missing start segment arrow handle")
        XCTAssertTrue(endArrow.waitForExistence(timeout: 5), "Missing end segment arrow handle")
        XCTAssertTrue(startDiamond.waitForExistence(timeout: 5), "Missing start diamond handle")
        XCTAssertTrue(endDiamond.waitForExistence(timeout: 5), "Missing end diamond handle")

        let screenshot = XCUIScreen.main.screenshot()
        let snapshotPath = try writeVisualProofScreenshot(
            screenshot,
            baseName: "timeline_metal_subtitle_chrome_visual_fallback"
        )

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "timeline-metal-subtitle-chrome-visual-fallback"
        attachment.lifetime = .keepAlways
        add(attachment)

        let pathAttachment = XCTAttachment(string: snapshotPath)
        pathAttachment.name = "timeline-metal-subtitle-chrome-visual-fallback-path"
        pathAttachment.lifetime = .keepAlways
        add(pathAttachment)
    }

    @MainActor
    func testTimelineMetalNormalModeSubtitleChromeVisualFallbackSnapshot() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: metalRenderOnlyCandidateNormalModeEnvironment(
                extra: [
                    "AISS_PRELOAD_SRT_PATH": subtitleChromeGapRestoreSrtPath,
                    "AISS_FORCE_RESTORED_LAST_EDITED_SEGMENT_INDEX": "1"
                ]
            )
        )

        let waveformPanel = app.descendants(matching: .any)
            .matching(identifier: "panel.waveform")
            .firstMatch
        let secondRow = app.otherElements["row.subtitle_segment.2"].firstMatch

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "Missing row.subtitle_segment.2")
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Normal mode should not auto-open the software keyboard")

        secondRow.tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Selecting a row in normal mode should not open the software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        XCTAssertEqual(renderSample["render_backend"] as? String, "metal")
        XCTAssertGreaterThanOrEqual(renderSample["display_hz"] as? Int ?? 0, 60)
        XCTAssertEqual(renderSample["uikit_input_overlay_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["on_demand_handles_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["on_demand_chrome_overlays_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["render_only_drag_preview_enabled"] as? Bool, false)
        XCTAssertGreaterThanOrEqual(renderSample["visible_gap_segment_count"] as? Int ?? 0, 1)
        XCTAssertEqual(renderSample["restored_last_edited_visible"] as? Bool, true)

        let startArrow = app.descendants(matching: .any)["handle.subtitle_arrow.start"].firstMatch
        let endArrow = app.descendants(matching: .any)["handle.subtitle_arrow.end"].firstMatch

        XCTAssertTrue(startArrow.waitForExistence(timeout: 5), "Missing start segment arrow handle in normal mode")
        XCTAssertTrue(endArrow.waitForExistence(timeout: 5), "Missing end segment arrow handle in normal mode")

        let screenshot = XCUIScreen.main.screenshot()
        let snapshotPath = try writeVisualProofScreenshot(
            screenshot,
            baseName: "timeline_metal_normal_mode_subtitle_chrome_visual_fallback"
        )

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "timeline-metal-normal-mode-subtitle-chrome-visual-fallback"
        attachment.lifetime = .keepAlways
        add(attachment)

        let pathAttachment = XCTAttachment(string: snapshotPath)
        pathAttachment.name = "timeline-metal-normal-mode-subtitle-chrome-visual-fallback-path"
        pathAttachment.lifetime = .keepAlways
        add(pathAttachment)
    }

    @MainActor
    func testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: metalRenderOnlyCandidateNormalModeEnvironment(
                extra: [
                    "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
                ]
            )
        )

        let waveformPanel = app.descendants(matching: .any)
            .matching(identifier: "panel.waveform")
            .firstMatch
        let secondRow = app.otherElements["row.subtitle_segment.2"].firstMatch

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "Missing row.subtitle_segment.2")
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Normal mode should not auto-open the software keyboard")

        secondRow.tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Selecting a row in normal mode should not open the software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        XCTAssertEqual(renderSample["render_backend"] as? String, "metal")
        XCTAssertGreaterThanOrEqual(renderSample["display_hz"] as? Int ?? 0, 60)
        XCTAssertEqual(renderSample["uikit_input_overlay_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["on_demand_handles_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["on_demand_chrome_overlays_enabled"] as? Bool, false)
        XCTAssertEqual(renderSample["render_only_drag_preview_enabled"] as? Bool, false)

        let startArrow = app.descendants(matching: .any)["handle.subtitle_arrow.start"].firstMatch
        let endArrow = app.descendants(matching: .any)["handle.subtitle_arrow.end"].firstMatch
        let startDiamond = app.descendants(matching: .any)["handle.diamond.start"].firstMatch
        let endDiamond = app.descendants(matching: .any)["handle.diamond.end"].firstMatch

        XCTAssertTrue(startArrow.waitForExistence(timeout: 5), "Missing start segment arrow handle in normal mode")
        XCTAssertTrue(endArrow.waitForExistence(timeout: 5), "Missing end segment arrow handle in normal mode")
        XCTAssertTrue(startDiamond.waitForExistence(timeout: 5), "Missing start diamond handle in normal mode")
        XCTAssertTrue(endDiamond.waitForExistence(timeout: 5), "Missing end diamond handle in normal mode")

        let screenshot = XCUIScreen.main.screenshot()
        let snapshotPath = try writeVisualProofScreenshot(
            screenshot,
            baseName: "timeline_metal_normal_mode_diamond_chrome_visual_fallback"
        )

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "timeline-metal-normal-mode-diamond-chrome-visual-fallback"
        attachment.lifetime = .keepAlways
        add(attachment)

        let pathAttachment = XCTAttachment(string: snapshotPath)
        pathAttachment.name = "timeline-metal-normal-mode-diamond-chrome-visual-fallback-path"
        pathAttachment.lifetime = .keepAlways
        add(pathAttachment)
    }

    @MainActor
    func testTimelineMetalRecentProjectRestoreCompressedLayoutKeepsSubtitleChromeVisible() throws {
        let projectURL = try makeRecentProjectCompressedRestoreFixture()
        let app = launchAppFromHome(
            extraEnvironment: metalRenderOnlyCandidateNormalModeEnvironment(
                extra: [
                    "AISS_FORCE_RECENT_PROJECTS": "1",
                    "AISS_FORCE_RECENT_PROJECT_PATH": projectURL.path
                ]
            )
        )

        let recentProjectsPanel = app.otherElements["panel.recent_projects"].firstMatch
        let recentProjectButton = app.buttons["button.recent_project.0"].firstMatch
        XCTAssertTrue(recentProjectsPanel.waitForExistence(timeout: 8), "Missing recent projects panel on home screen")
        XCTAssertTrue(recentProjectButton.waitForExistence(timeout: 8), "Missing primary recent project button")

        let openCheckpoint = Date().addingTimeInterval(-0.05)
        recentProjectButton.tap()

        let projectOpened = try waitForAutomationEvent(
            "recent_project_opened",
            timeout: 8,
            since: openCheckpoint
        ) { entry in
            (entry["filename"] as? String) == "Recent Restore Fixture"
        }
        XCTAssertEqual(projectOpened["status"] as? String, "requested")

        let projectLoaded = try waitForAutomationEvent(
            "project_loaded",
            timeout: 8,
            since: openCheckpoint
        ) { entry in
            (entry["title"] as? String) == "Recent Restore Fixture"
        }
        XCTAssertEqual(projectLoaded["restored_last_edited_marker"] as? Bool, true)

        let compressedSample = try waitForTimelineRenderPacketSample(
            timeout: 12,
            since: openCheckpoint
        ) { sample in
            guard (sample["render_backend"] as? String) == "metal",
                  let visibleSegmentCount = sample["visible_segment_count"] as? Int,
                  let viewportWidth = sample["viewport_width"] as? Double,
                  let contentWidth = sample["content_width"] as? Double else {
                return false
            }
            return visibleSegmentCount > 80 && contentWidth <= viewportWidth + 2.5
        }
        XCTAssertGreaterThan((compressedSample["visible_segment_count"] as? Int) ?? 0, 80)

        let restoredVisibleSample = try waitForTimelineRenderPacketSample(
            timeout: 12,
            since: openCheckpoint
        ) { sample in
            (sample["render_backend"] as? String) == "metal"
                && (sample["restored_last_edited_visible"] as? Bool) == true
        }
        XCTAssertEqual(restoredVisibleSample["restored_last_edited_visible"] as? Bool, true)

        let secondRow = app.otherElements["row.subtitle_segment.2"].firstMatch
        XCTAssertTrue(secondRow.waitForExistence(timeout: 8), "Missing restored recent-project subtitle row")
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Recent-project restore should stay in normal mode")
        secondRow.tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Recent-project row tap in normal mode should not open the keyboard")
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

        let startArrowMatches = app.descendants(matching: .any).matching(identifier: "handle.subtitle_arrow.start")
        let endArrowMatches = app.descendants(matching: .any).matching(identifier: "handle.subtitle_arrow.end")
        let startDiamondMatches = app.descendants(matching: .any).matching(identifier: "handle.diamond.start")
        let endDiamondMatches = app.descendants(matching: .any).matching(identifier: "handle.diamond.end")
        let startArrow = startArrowMatches.firstMatch
        let endArrow = endArrowMatches.firstMatch
        let startDiamond = startDiamondMatches.firstMatch
        let endDiamond = endDiamondMatches.firstMatch

        XCTAssertTrue(startArrow.waitForExistence(timeout: 5), "Missing start segment arrow handle after recent-project restore")
        XCTAssertTrue(endArrow.waitForExistence(timeout: 5), "Missing end segment arrow handle after recent-project restore")
        XCTAssertTrue(startDiamond.waitForExistence(timeout: 5), "Missing start diamond handle after recent-project restore")
        XCTAssertTrue(endDiamond.waitForExistence(timeout: 5), "Missing end diamond handle after recent-project restore")
        XCTAssertLessThanOrEqual(
            startArrowMatches.count,
            4,
            "Compressed restore should not mount a dense column of start-arrow handles"
        )
        XCTAssertLessThanOrEqual(
            endArrowMatches.count,
            4,
            "Compressed restore should not mount a dense column of end-arrow handles"
        )
        XCTAssertLessThanOrEqual(
            startDiamondMatches.count,
            8,
            "Compressed restore should keep start-diamond mounts narrowly scoped"
        )
        XCTAssertLessThanOrEqual(
            endDiamondMatches.count,
            8,
            "Compressed restore should keep end-diamond mounts narrowly scoped"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let snapshotPath = try writeVisualProofScreenshot(
            screenshot,
            baseName: "timeline_recent_project_compressed_restore_chrome"
        )

        let screenshotAttachment = XCTAttachment(screenshot: screenshot)
        screenshotAttachment.name = "timeline-recent-project-compressed-restore-chrome"
        screenshotAttachment.lifetime = .keepAlways
        add(screenshotAttachment)

        let pathAttachment = XCTAttachment(string: snapshotPath)
        pathAttachment.name = "timeline-recent-project-compressed-restore-chrome-path"
        pathAttachment.lifetime = .keepAlways
        add(pathAttachment)

        let compressedSampleAttachment = XCTAttachment(string: String(describing: compressedSample))
        compressedSampleAttachment.name = "timeline-recent-project-compressed-sample"
        compressedSampleAttachment.lifetime = .keepAlways
        add(compressedSampleAttachment)

        let handleDensityAttachment = XCTAttachment(
            string: "start_arrows=\(startArrowMatches.count) end_arrows=\(endArrowMatches.count) start_diamonds=\(startDiamondMatches.count) end_diamonds=\(endDiamondMatches.count)"
        )
        handleDensityAttachment.name = "timeline-recent-project-compressed-handle-density"
        handleDensityAttachment.lifetime = .keepAlways
        add(handleDensityAttachment)
    }

    @MainActor
    func testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "metal-candidate-boundary-handle.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: metalDefaultCandidateEnvironment(
                extra: [
                    "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "1",
                    "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                    "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
                ]
            )
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let oneFrameScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode next button")
        XCTAssertTrue(oneFrameScaleButton.waitForExistence(timeout: 8), "Missing one-frame-scale zoom button for segment-move smoke")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")
        oneFrameScaleButton.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalDefaultCandidateRenderSample(
            renderSample,
            expectedUIKitInputOverlayEnabled: true,
            expectedSwiftUIOverlayNodesPerSegment: 3
        )

        let boundaryTargetSnapshot = try waitForTimelineInputOverlayBoundaryTargetSnapshot()
        let expectedBoundaryKind = boundaryTargetSnapshot["boundary_kind"] as? String ?? ""
        let boundaryPoint = try timelineBoundaryWindowPoint(from: boundaryTargetSnapshot)
        let boundaryWindowX = boundaryPoint.x
        let boundaryWindowY = boundaryPoint.y
        XCTAssertTrue(
            app.frame.insetBy(dx: -2, dy: -2).contains(boundaryPoint),
            "Boundary target should be inside the app frame: point=\(boundaryPoint) appFrame=\(app.frame) snapshot=\(boundaryTargetSnapshot)"
        )

        let initialHideCount = keyboardHideCount(app)
        let handleOffsetX: CGFloat = boundaryWindowX < app.frame.midX ? 36 : -36
        let handleStart = app.coordinate(
            withNormalizedOffset: CGVector(
                dx: (CGFloat(boundaryWindowX) - app.frame.minX) / max(app.frame.width, 1),
                dy: (CGFloat(boundaryWindowY) - app.frame.minY) / max(app.frame.height, 1)
            )
        )
        let dragCheckpoint = Date().addingTimeInterval(-0.05)
        handleStart.press(
            forDuration: 0.12,
            thenDragTo: handleStart.withOffset(CGVector(dx: handleOffsetX, dy: 0))
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-input-overlay-metal-boundary-handle-drag"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-input-overlay-metal-boundary-handle-drag",
            since: dragCheckpoint
        )

        let overlaySample: [String: Any]
        do {
            overlaySample = try waitForTimelineInputOverlaySample(
                targetKind: "boundary_handle",
                allowedPhases: ["ended", "cancelled"]
            )
        } catch {
            let pointInsideSamples = timelineInputOverlayPointInsideSamples(since: dragCheckpoint).suffix(12)
            XCTFail("Boundary overlay sample missing after dragging snapshot=\(boundaryTargetSnapshot); pointInside=\(pointInsideSamples); error=\(error)")
            return
        }
        XCTAssertEqual(overlaySample["capture_decision"] as? String, "capture")
        XCTAssertEqual(overlaySample["render_backend"] as? String, "metal")
        XCTAssertTrue(["ended", "cancelled"].contains(overlaySample["phase"] as? String ?? ""))
        XCTAssertTrue(
            ["diamond", "arrow"].contains(overlaySample["boundary_kind"] as? String ?? ""),
            "Boundary overlay sample should capture a concrete boundary handle kind; expected snapshot kind=\(expectedBoundaryKind) sample=\(overlaySample)"
        )
        XCTAssertTrue(
            ["start", "end"].contains(overlaySample["target_edge"] as? String ?? ""),
            "Boundary overlay sample should report a concrete edge; sample=\(overlaySample)"
        )
        XCTAssertEqual(overlaySample["commit_location_source"] as? String, "actual")

        let boundaryOverlaySamples = timelineInputOverlaySamples(
            targetKind: "boundary_handle",
            since: dragCheckpoint
        )
        XCTAssertFalse(boundaryOverlaySamples.isEmpty, "Boundary handle drag should emit overlay diagnostics")
        XCTAssertTrue(
            boundaryOverlaySamples.allSatisfy {
                ($0["target_kind"] as? String) == "boundary_handle"
                    && ($0["capture_decision"] as? String) == "capture"
            },
            "Boundary handle drag should keep overlay capture locked to boundary_handle: \(boundaryOverlaySamples)"
        )
        XCTAssertTrue(
            boundaryOverlaySamples.contains { ($0["phase"] as? String) == "moved" },
            "Boundary handle drag should emit moved overlay diagnostics: \(boundaryOverlaySamples)"
        )
    }

    @MainActor
    func testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "metal-candidate-boundary-handle-repeated.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: metalDefaultCandidateEnvironment(
                extra: [
                    "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "1",
                    "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                    "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
                ]
            )
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalDefaultCandidateRenderSample(
            renderSample,
            expectedUIKitInputOverlayEnabled: true,
            expectedSwiftUIOverlayNodesPerSegment: 3
        )

        let dragCheckpoint = Date().addingTimeInterval(-0.05)
        for index in 0..<20 {
            let boundaryTargetSnapshot = try waitForTimelineInputOverlayBoundaryTargetSnapshot()
            let boundaryPoint = try timelineBoundaryWindowPoint(from: boundaryTargetSnapshot)
            let boundaryWindowX = boundaryPoint.x
            let boundaryWindowY = boundaryPoint.y
            let handleStart = app.coordinate(
                withNormalizedOffset: CGVector(
                    dx: (CGFloat(boundaryWindowX) - app.frame.minX) / max(app.frame.width, 1),
                    dy: (CGFloat(boundaryWindowY) - app.frame.minY) / max(app.frame.height, 1)
                )
            )
            let baseDirection: CGFloat = boundaryWindowX < app.frame.midX ? 1 : -1
            let direction = index.isMultiple(of: 2) ? baseDirection : -baseDirection
            handleStart.press(
                forDuration: 0.12,
                thenDragTo: handleStart.withOffset(CGVector(dx: direction * 36, dy: 0))
            )
            let expectedTerminalCount = index + 1
            let terminalDeadline = Date().addingTimeInterval(1)
            while Date() < terminalDeadline {
                let terminalCount = timelineInputOverlaySamples(
                    targetKind: "boundary_handle",
                    since: dragCheckpoint
                )
                .filter { ["ended", "cancelled"].contains($0["phase"] as? String ?? "") }
                .count
                if terminalCount >= expectedTerminalCount {
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "timeline-input-overlay-metal-boundary-handle-repeated-drag-20 should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-input-overlay-metal-boundary-handle-repeated-drag-20"
        )
        assertCurrentRunDiagnosticsHaveNoBoundaryStressDropSignals(
            step: "timeline-input-overlay-metal-boundary-handle-repeated-drag-20",
            since: dragCheckpoint
        )
        attachKeyboardAuditSnapshot(
            app,
            name: "timeline-input-overlay-metal-boundary-handle-repeated-drag-20"
        )

        let boundaryOverlaySamples = timelineInputOverlaySamples(
            targetKind: "boundary_handle",
            since: dragCheckpoint
        )
        let terminalSamples = boundaryOverlaySamples.filter {
            ["ended", "cancelled"].contains($0["phase"] as? String ?? "")
        }
        XCTAssertGreaterThanOrEqual(
            terminalSamples.count,
            20,
            "Repeated boundary handle drag should emit one terminal overlay sample per drag: \(boundaryOverlaySamples)"
        )
        XCTAssertTrue(
            boundaryOverlaySamples.contains { ($0["phase"] as? String) == "moved" },
            "Repeated boundary handle drag should emit moved overlay diagnostics: \(boundaryOverlaySamples)"
        )
        XCTAssertTrue(
            terminalSamples.allSatisfy {
                ($0["render_backend"] as? String) == "metal"
                    && ["diamond", "arrow"].contains($0["boundary_kind"] as? String ?? "")
                    && ["start", "end"].contains($0["target_edge"] as? String ?? "")
                    && ($0["commit_location_source"] as? String) == "actual"
            },
            "Repeated boundary handle drag should stay on the Metal overlay route with actual commit locations: \(terminalSamples)"
        )
        XCTAssertGreaterThanOrEqual(
            boundaryOverlaySamples.filter { ($0["touch_began_to_preview_ms"] as? Double) != nil }.count,
            20,
            "Repeated boundary handle drag should emit touch-began preview latency diagnostics: \(boundaryOverlaySamples)"
        )
    }

    @MainActor
    func testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "metal-candidate-diamond-handle-repeated.mp4"
        )
        let runCheckpoint = Date().addingTimeInterval(-0.05)
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: metalDefaultCandidateEnvironment(
                extra: [
                    "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "1",
                    "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                    "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
                ]
            )
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalDefaultCandidateRenderSample(
            renderSample,
            expectedUIKitInputOverlayEnabled: true,
            expectedSwiftUIOverlayNodesPerSegment: 3
        )

        let dragCheckpoint = Date().addingTimeInterval(-0.05)
        for index in 0..<20 {
            let boundaryTargetSnapshot = try waitForTimelineInputOverlayBoundaryTargetSnapshot(
                boundaryKind: "diamond",
                since: runCheckpoint
            )
            let boundaryPoint = try timelineBoundaryWindowPoint(from: boundaryTargetSnapshot)
            let boundaryWindowX = boundaryPoint.x
            let boundaryWindowY = boundaryPoint.y
            let handleStart = app.coordinate(
                withNormalizedOffset: CGVector(
                    dx: (CGFloat(boundaryWindowX) - app.frame.minX) / max(app.frame.width, 1),
                    dy: (CGFloat(boundaryWindowY) - app.frame.minY) / max(app.frame.height, 1)
                )
            )
            let baseDirection: CGFloat = boundaryWindowX < app.frame.midX ? 1 : -1
            let direction = index.isMultiple(of: 2) ? baseDirection : -baseDirection
            handleStart.press(
                forDuration: 0.16,
                thenDragTo: handleStart.withOffset(CGVector(dx: direction * 24, dy: 0))
            )
            let expectedTerminalCount = index + 1
            let terminalDeadline = Date().addingTimeInterval(1)
            while Date() < terminalDeadline {
                let terminalCount = timelineInputOverlaySamples(
                    targetKind: "boundary_handle",
                    since: dragCheckpoint
                )
                .filter {
                    ["ended", "cancelled"].contains($0["phase"] as? String ?? "")
                        && ($0["boundary_kind"] as? String) == "diamond"
                }
                .count
                if terminalCount >= expectedTerminalCount {
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "timeline-input-overlay-metal-diamond-handle-repeated-drag-20 should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-input-overlay-metal-diamond-handle-repeated-drag-20"
        )
        assertCurrentRunDiagnosticsHaveNoBoundaryStressDropSignals(
            step: "timeline-input-overlay-metal-diamond-handle-repeated-drag-20",
            since: dragCheckpoint
        )
        attachKeyboardAuditSnapshot(
            app,
            name: "timeline-input-overlay-metal-diamond-handle-repeated-drag-20"
        )

        let boundaryOverlaySamples = timelineInputOverlaySamples(
            targetKind: "boundary_handle",
            since: dragCheckpoint
        )
        let diamondOverlaySamples = boundaryOverlaySamples.filter {
            ($0["boundary_kind"] as? String) == "diamond"
        }
        let terminalDiamondSamples = diamondOverlaySamples.filter {
            ["ended", "cancelled"].contains($0["phase"] as? String ?? "")
        }
        XCTAssertGreaterThanOrEqual(
            terminalDiamondSamples.count,
            20,
            "Repeated diamond drag should emit one terminal diamond overlay sample per drag: \(boundaryOverlaySamples)"
        )
        XCTAssertTrue(
            terminalDiamondSamples.allSatisfy {
                ($0["render_backend"] as? String) == "metal"
                    && ($0["boundary_kind"] as? String) == "diamond"
                    && ["start", "end"].contains($0["target_edge"] as? String ?? "")
                    && ($0["commit_location_source"] as? String) == "actual"
            },
            "Repeated diamond drag should stay on the Metal overlay route with actual commit locations: \(terminalDiamondSamples)"
        )
        XCTAssertGreaterThanOrEqual(
            diamondOverlaySamples.filter { ($0["touch_began_to_preview_ms"] as? Double) != nil }.count,
            20,
            "Repeated diamond drag should emit touch-began preview latency diagnostics: \(boundaryOverlaySamples)"
        )
    }

    @MainActor
    func testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "metal-candidate-segment-move-repeated.mp4"
        )
        let runCheckpoint = Date().addingTimeInterval(-0.05)
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: metalDefaultCandidateEnvironment(
                extra: [
                    "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "1",
                    "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                    "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
                ]
            )
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let renderSample = try waitForTimelineRenderBackendSample("metal")
        assertMetalDefaultCandidateRenderSample(
            renderSample,
            expectedUIKitInputOverlayEnabled: true,
            expectedSwiftUIOverlayNodesPerSegment: 3
        )

        let dragCheckpoint = Date().addingTimeInterval(-0.05)
        for index in 0..<20 {
            let boundaryTargetSnapshot = try waitForTimelineInputOverlayBoundaryTargetSnapshot(
                boundaryKind: "arrow",
                allowsMovingMode: true,
                snapshotRole: "moving_arrow",
                since: runCheckpoint
            )
            let boundaryPoint = try timelineBoundaryWindowPoint(from: boundaryTargetSnapshot)
            let boundaryWindowX = boundaryPoint.x
            let boundaryWindowY = boundaryPoint.y
            let handleStart = app.coordinate(
                withNormalizedOffset: CGVector(
                    dx: (CGFloat(boundaryWindowX) - app.frame.minX) / max(app.frame.width, 1),
                    dy: (CGFloat(boundaryWindowY) - app.frame.minY) / max(app.frame.height, 1)
                )
            )
            let baseDirection: CGFloat = boundaryWindowX < app.frame.midX ? 1 : -1
            let direction = index.isMultiple(of: 2) ? baseDirection : -baseDirection
            handleStart.press(
                forDuration: 0.46,
                thenDragTo: handleStart.withOffset(CGVector(dx: direction * 30, dy: 0))
            )
            let expectedTerminalCount = index + 1
            let terminalDeadline = Date().addingTimeInterval(1.5)
            while Date() < terminalDeadline {
                let terminalCount = timelineInputOverlaySamples(
                    targetKind: "boundary_handle",
                    since: dragCheckpoint
                )
                .filter {
                    ["ended", "cancelled"].contains($0["phase"] as? String ?? "")
                        && ($0["boundary_kind"] as? String) == "arrow"
                        && ($0["boundary_behavior_override"] as? String) == "singleEdgeMove"
                }
                .count
                if terminalCount >= expectedTerminalCount {
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "timeline-input-overlay-metal-segment-move-repeated-drag-20 should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-input-overlay-metal-segment-move-repeated-drag-20"
        )
        assertCurrentRunDiagnosticsHaveNoBoundaryStressDropSignals(
            step: "timeline-input-overlay-metal-segment-move-repeated-drag-20",
            since: dragCheckpoint
        )
        attachKeyboardAuditSnapshot(
            app,
            name: "timeline-input-overlay-metal-segment-move-repeated-drag-20"
        )

        let latestEntries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
        let moveModeActivations = latestEntries.filter {
            guard ($0["event"] as? String) == "timeline_input_overlay_boundary_move_mode_activated",
                  let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                return false
            }
            return timestamp >= dragCheckpoint
        }
        let singleEdgeMoveSessions = latestEntries.filter {
            guard ["subtitle_boundary_drag_started", "subtitle_boundary_drag_session_began"].contains($0["event"] as? String ?? ""),
                  ($0["behavior"] as? String) == "singleEdgeMove",
                  let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                return false
            }
            return timestamp >= dragCheckpoint
        }
        let boundaryOverlaySamples = timelineInputOverlaySamples(
            targetKind: "boundary_handle",
            since: dragCheckpoint
        )
        let singleEdgeMoveSamples = boundaryOverlaySamples.filter {
            ($0["boundary_kind"] as? String) == "arrow"
                && ($0["boundary_behavior_override"] as? String) == "singleEdgeMove"
        }
        let terminalSingleEdgeMoveSamples = singleEdgeMoveSamples.filter {
            ["ended", "cancelled"].contains($0["phase"] as? String ?? "")
        }
        XCTAssertGreaterThanOrEqual(
            moveModeActivations.count,
            20,
            "Repeated segment move should activate arrow long-press move mode once per drag: \(moveModeActivations)"
        )
        XCTAssertGreaterThanOrEqual(
            singleEdgeMoveSessions.count,
            20,
            "Repeated segment move should start singleEdgeMove boundary sessions: \(singleEdgeMoveSessions)"
        )
        XCTAssertGreaterThanOrEqual(
            terminalSingleEdgeMoveSamples.count,
            20,
            "Repeated segment move should emit one terminal singleEdgeMove overlay sample per drag: \(boundaryOverlaySamples)"
        )
        XCTAssertTrue(
            terminalSingleEdgeMoveSamples.allSatisfy {
                ($0["render_backend"] as? String) == "metal"
                    && ($0["boundary_kind"] as? String) == "arrow"
                    && ["start", "end"].contains($0["target_edge"] as? String ?? "")
                    && ($0["commit_location_source"] as? String) == "actual"
            },
            "Repeated segment move should stay on the Metal overlay route with actual commit locations: \(terminalSingleEdgeMoveSamples)"
        )
        XCTAssertGreaterThanOrEqual(
            singleEdgeMoveSamples.filter { ($0["touch_began_to_preview_ms"] as? Double) != nil }.count,
            20,
            "Repeated segment move should emit touch-began preview latency diagnostics: \(boundaryOverlaySamples)"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsNavigationContextAfterBurstPauseAndExtraNext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-burst-pause-initial")

        for _ in 0..<5 {
            let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-burst-pause-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-burst-pause-after-next-burst"
        )

        let burstTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            burstTextInputID,
            initialTextInputID,
            "Timeline next burst should advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )

        // Cover the keyboard-retention release window that showed up in stale iPad logs.
        Thread.sleep(forTimeInterval: 1.7)

        let delayedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(delayedNextButton.waitForExistence(timeout: 2), "Missing delayed next button")
        delayedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-burst-pause-after-delayed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-burst-pause-after-delayed-next"
        )

        let delayedTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            delayedTextInputID,
            burstTextInputID,
            "Timeline delayed next should preserve edit-navigation context and advance again: \(keyboardNavigationDebugSummary(app))"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-burst-pause-after-global-canvas-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-burst-pause-after-global-canvas-scrub"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterVolumeSliderOverlayKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-volume-overlay-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-volume-overlay-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-volume-overlay-after-slider-drag"
        )

        let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button after volume slider drag")
        refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-volume-overlay-after-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-volume-overlay-after-next"
        )

        let nextTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Timeline next after volume slider overlay should still advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditImmediatelyAfterVolumeSliderOverlayKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-volume-overlay-immediate-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 0.5), "Missing next button immediately after volume slider drag")
        refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-volume-overlay-immediate-after-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-volume-overlay-immediate-after-next"
        )

        let nextTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Timeline next immediately after volume slider overlay should still advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditRapidNextBurstOnIpadDerivedFixture() throws {
        XCUIDevice.shared.orientation = .portrait
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "ipad-keyboard-burst-bench.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "20",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                // Keep the iPad-derived subtitle timing, but avoid both the Finder container
                // source that stalls fixture preload and the bench clip's sibling SRT.
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
            ]
        )

        let initialNextButton = specialElement(app, id: "button.trackpad.special.next")
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        XCTAssertTrue(initialNextButton.waitForExistence(timeout: 8), "Missing next button on iPad-derived burst fixture")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing zoom-in button on iPad-derived burst fixture")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing keyboard on iPad-derived burst fixture")

        for _ in 0..<3 {
            zoomInButton.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-ipad-derived-burst-initial")

        // Walk into the same early-segment zone as the connected-iPad trace
        // before issuing the rapid next burst.
        for _ in 0..<3 {
            tapSpecialElement(
                specialElement(app, id: "button.trackpad.special.next"),
                failureMessage: "Missing staged next button before rapid burst"
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }

        let preBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            preBurstTextInputID,
            initialTextInputID,
            "Staged next taps should advance into the iPad-derived early segment range: \(keyboardNavigationDebugSummary(app))"
        )

        for _ in 0..<3 {
            let burstNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(burstNextButton.waitForExistence(timeout: 1.5), "Missing rapid-burst next button")
            burstNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-after-rapid-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-after-rapid-next-burst"
        )
        assertCurrentRunDiagnosticsRecentNextSyncsPlayback(
            step: "timeline-ipad-derived-after-rapid-next-burst"
        )

        let postBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            postBurstTextInputID,
            preBurstTextInputID,
            "Rapid next burst on the iPad-derived fixture should keep advancing the inline editor instead of dropping keyboard state: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditIpadDerivedBurstThenDelayedGlobalCanvasScrub() throws {
        XCUIDevice.shared.orientation = .portrait
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "ipad-keyboard-burst-bench-scrub.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "20",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                // Keep the connected-iPad timing shape while using the fast local
                // bench clip symlink to avoid Finder-container preload stalls.
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing next button on iPad-derived scrub fixture")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing zoom-in button on iPad-derived scrub fixture")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider on iPad-derived scrub fixture")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing global canvas on iPad-derived scrub fixture")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing keyboard on iPad-derived scrub fixture")

        for _ in 0..<3 {
            zoomInButton.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-ipad-derived-burst-scrub-initial")

        for _ in 0..<3 {
            tapSpecialElement(
                specialElement(app, id: "button.trackpad.special.next"),
                failureMessage: "Missing staged next button before iPad-derived scrub burst"
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }

        let preBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            preBurstTextInputID,
            initialTextInputID,
            "Staged next taps should advance into the iPad-derived early segment zone before scrub: \(keyboardNavigationDebugSummary(app))"
        )

        for _ in 0..<3 {
            let burstNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(burstNextButton.waitForExistence(timeout: 1.5), "Missing rapid-burst next button before iPad-derived scrub")
            burstNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-next-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-ipad-derived-burst-scrub-after-next-burst"
        )
        assertCurrentRunDiagnosticsRecentNextSyncsPlayback(
            step: "timeline-ipad-derived-burst-scrub-after-next-burst"
        )

        let postBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            postBurstTextInputID,
            preBurstTextInputID,
            "Rapid next burst should keep advancing the inline editor before the delayed scrub path: \(keyboardNavigationDebugSummary(app))"
        )

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-slider-drag"
        )

        let preScrubFrame = globalCanvasPlayheadFrame(app)
        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        let postScrubFrame = globalCanvasPlayheadFrame(app)
        XCTAssertNotEqual(
            postScrubFrame,
            preScrubFrame,
            "The iPad-derived delayed scrub path should move the global-canvas playhead: \(globalCanvasDebugValue(app)) | \(keyboardNavigationDebugSummary(app))"
        )

        RunLoop.current.run(until: Date().addingTimeInterval(1.8))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-delayed-scrub-settle"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-delayed-scrub-settle"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-ipad-derived-burst-scrub-after-delayed-scrub-settle"
        )
        assertCurrentRunDiagnosticsSuppressScrubTransfer(
            step: "timeline-ipad-derived-burst-scrub-after-delayed-scrub-settle"
        )

        let resumedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(resumedNextButton.waitForExistence(timeout: 2), "Missing next button after iPad-derived delayed scrub settle")
        resumedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-resumed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-resumed-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-ipad-derived-burst-scrub-after-resumed-next"
        )
        assertCurrentRunDiagnosticsResumeNextWithoutStaleTransfer(
            step: "timeline-ipad-derived-burst-scrub-after-resumed-next"
        )

        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            postBurstTextInputID,
            "The iPad-derived delayed scrub path should still resume inline text editing on a new segment after next: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterNextBurstVolumeOverlayAndDelayedGlobalCanvasScrub() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-next-volume-scrub-initial")

        for _ in 0..<3 {
            let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline next burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-next-burst"
        )
        assertRecentNextTouchUsesTouchDownOrdering(
            step: "timeline-next-volume-scrub-after-next-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-scrub-after-next-burst"
        )

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-slider-drag"
        )

        let preScrubFrame = globalCanvasPlayheadFrame(app)
        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        let postScrubFrame = globalCanvasPlayheadFrame(app)
        XCTAssertNotEqual(
            postScrubFrame,
            preScrubFrame,
            "Combined repro scrub should move the global-canvas playhead: \(globalCanvasDebugValue(app)) | \(keyboardNavigationDebugSummary(app))"
        )

        // The connected-iPad trace dropped out of edit mode about 1.4s after the
        // scrub, not immediately on touch end. Hold past that window before the
        // retention assertions so the simulator path exercises the same delay.
        RunLoop.current.run(until: Date().addingTimeInterval(1.8))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-delayed-scrub-settle"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-delayed-scrub-settle"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-scrub-after-delayed-scrub-settle"
        )
        assertCurrentRunDiagnosticsSuppressScrubTransfer(
            step: "timeline-next-volume-scrub-after-delayed-scrub-settle"
        )

        let resumedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(resumedNextButton.waitForExistence(timeout: 2), "Missing next button after delayed scrub settle")
        resumedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-resumed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-resumed-next"
        )
        assertRecentNextTouchUsesTouchDownOrdering(
            step: "timeline-next-volume-scrub-after-resumed-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-scrub-after-resumed-next"
        )
        assertCurrentRunDiagnosticsResumeNextWithoutStaleTransfer(
            step: "timeline-next-volume-scrub-after-resumed-next"
        )

        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            initialTextInputID,
            "Timeline next after the combined volume-overlay and delayed scrub path should still resume inline text editing on a new segment: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterNextBurstVolumeOverlayAndDelayedTrackpadScrub() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]
        let timeLabel = app.descendants(matching: .any)["label.video.time"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing timeline trackpad")
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 8), "Missing video time label during trackpad scrub repro")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-next-volume-trackpad-initial")

        for _ in 0..<3 {
            let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline next burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-next-burst"
        )
        assertRecentNextTouchUsesTouchDownOrdering(
            step: "timeline-next-volume-trackpad-after-next-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-trackpad-after-next-burst"
        )

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-slider-drag"
        )

        let startTimeValue = timeLabel.label
        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)

        let movedPredicate = NSPredicate(format: "label != %@", startTimeValue)
        expectation(for: movedPredicate, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)

        RunLoop.current.run(until: Date().addingTimeInterval(1.8))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-delayed-trackpad-settle"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-delayed-trackpad-settle"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-trackpad-after-delayed-trackpad-settle"
        )
        assertCurrentRunDiagnosticsSuppressScrubTransfer(
            step: "timeline-next-volume-trackpad-after-delayed-trackpad-settle"
        )

        let resumedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(resumedNextButton.waitForExistence(timeout: 2), "Missing next button after delayed trackpad settle")
        resumedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )
        assertRecentNextTouchUsesTouchDownOrdering(
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )
        assertCurrentRunDiagnosticsResumeNextWithoutStaleTransfer(
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )

        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            initialTextInputID,
            "Timeline next after the combined volume-overlay and delayed trackpad scrub path should still resume inline text editing on a new segment: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterAutosaveDebounceKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath,
                "AISS_FORCE_SUBTITLE_AUTOSAVE_DEBOUNCE_INTERVAL": "1.0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let activeTimelineTextInput = app.textViews[initialTextInputID]
        XCTAssertTrue(activeTimelineTextInput.waitForExistence(timeout: 2), "Missing active timeline text input")
        attachKeyboardAuditSnapshot(app, name: "timeline-autosave-debounce-initial")

        app.typeText(" a")
        RunLoop.current.run(until: Date().addingTimeInterval(1.4))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-autosave-debounce-after-typing"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-autosave-debounce-after-typing"
        )

        let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
        XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button after autosave debounce")
        refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-autosave-debounce-after-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-autosave-debounce-after-next"
        )

        let nextTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Timeline next after autosave debounce should still advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditTextTapKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let activeTimelineTextInput = app.textViews[initialTextInputID]
        XCTAssertTrue(activeTimelineTextInput.waitForExistence(timeout: 2), "Missing active timeline text input")
        let initialGlobalCanvasFrame = globalCanvasPlayheadFrame(app)
        XCTAssertNotNil(initialGlobalCanvasFrame, "Initial global-canvas frame should be readable")
        attachKeyboardAuditSnapshot(app, name: "timeline-text-tap-initial")

        activeTimelineTextInput.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-text-tap-after-tap"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-text-tap-after-tap"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-text-tap-after-tap"
        )
        XCTAssertEqual(
            globalCanvasPlayheadFrame(app),
            initialGlobalCanvasFrame,
            "Timeline text tap should not be rerouted into global-canvas scrub: \(globalCanvasDebugValue(app)) | \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsKeyboardAfterSliderTouchThenSameTimelineFieldTap() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(slider.waitForExistence(timeout: 8), "Missing video-panel volume slider")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let activeTimelineTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let sameSegmentTimelineTextInput = app.textViews[activeTimelineTextInputID]
        XCTAssertTrue(
            sameSegmentTimelineTextInput.waitForExistence(timeout: 4),
            "Missing same-segment timeline text input for \(activeTimelineTextInputID)"
        )
        attachKeyboardAuditSnapshot(app, name: "timeline-same-segment-preserve-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-same-segment-preserve-after-slider"
        )
        assertCurrentRunDiagnosticsRecordKeyboardPreservingTouch(
            step: "timeline-same-segment-preserve-after-slider"
        )

        sameSegmentTimelineTextInput.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-same-segment-preserve-after-same-timeline-field-tap"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-same-segment-preserve-after-same-timeline-field-tap"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditSyntheticSameSegmentBlurAfterSliderTouchPreservesRefocus() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_SYNTHETIC_TIMELINE_SAME_SEGMENT_BLUR": "1",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(slider.waitForExistence(timeout: 8), "Missing video-panel volume slider")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "timeline-synthetic-same-segment-blur-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
        assertCurrentRunDiagnosticsRecordKeyboardPreservingTouch(
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
        assertCurrentRunDiagnosticsPreserveSameSegmentBlur(
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
    }

    @MainActor
    func testPortraitEditorAutomationIdentifiersExist() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor in portrait")
        XCTAssertTrue(app.buttons[openFileTitle].waitForExistence(timeout: 5), "Missing Open File button in portrait")
        XCTAssertTrue(app.buttons[videoTitle].waitForExistence(timeout: 5), "Missing Video button in portrait")
        XCTAssertTrue(app.buttons[saveTitle].waitForExistence(timeout: 5), "Missing Save button in portrait")
        XCTAssertTrue(app.buttons[captionTitle].waitForExistence(timeout: 5), "Missing Caption button in portrait")
        XCTAssertTrue(app.buttons[settingsTitle].waitForExistence(timeout: 5), "Missing Settings button in portrait")
        XCTAssertTrue(app.buttons[helpTitle].waitForExistence(timeout: 5), "Missing Help button in portrait")
        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button in portrait")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.previous").waitForExistence(timeout: 5), "Missing portrait special previous button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.next").exists, "Missing portrait special next button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.playback").exists, "Missing portrait playback button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.repeat").exists, "Missing portrait repeat button")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal mode should not auto-open the keyboard")
    }

    @MainActor
    func testPortraitSubtitleEditorSpecialButtonsKeepKeyboardVisibleAcrossRows() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait edit-mode special widget")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing portrait cursor-left button")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing portrait cursor-right button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for portrait subtitle editor edit")

        let initialHideCount = keyboardHideCount(app)
        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait next-row navigation should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait next-row navigation must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait previous-row navigation should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait previous-row navigation must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait cursor-left special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait cursor-left special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        cursorRightButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait cursor-right special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait cursor-right special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPortraitEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait edit-mode next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing portrait edit-mode previous button")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing portrait trackpad")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "portrait-edit-initial")

        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-next"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-previous"
        )

        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-trackpad-drag"
        )
    }

    @MainActor
    func testPortraitTimelineEditModeSpecialNextAdvancesInlineEditorBeforeZoomOrScrub() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait timeline next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        waitForEditorDebugMetric(app, key: "activeReg", equals: 1)
        waitForEditorDebugMetric(app, key: "focusedReg", equals: 1)
        attachKeyboardAuditSnapshot(app, name: "portrait-timeline-next-initial")

        tapSpecialElement(
            nextButton,
            failureMessage: "Missing portrait timeline next button before zoom or scrub"
        )

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-after-single-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-after-single-next"
        )
        assertCurrentRunDiagnosticsRecentNextSyncsPlayback(
            step: "portrait-timeline-after-single-next"
        )

        let nextTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Portrait timeline next before zoom or scrub should advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPortraitTimelineEditModeKeyboardAuditKeepsNavigationContextAfterZoomAndScrub() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let oneFrameScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        let fitTimelineButton = app.descendants(matching: .any)["button.trackpad.fit_timeline"]
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait timeline next button")
        XCTAssertTrue(oneFrameScaleButton.waitForExistence(timeout: 8), "Missing portrait one-frame-scale button")
        XCTAssertTrue(fitTimelineButton.waitForExistence(timeout: 8), "Missing portrait fit-timeline button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing portrait timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "portrait-timeline-zoom-scrub-initial")

        fitTimelineButton.tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-after-fit"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-after-fit"
        )

        oneFrameScaleButton.tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-after-one-frame-scale"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-after-one-frame-scale"
        )

        for _ in 0..<5 {
            let refreshedNextButton = specialElement(app, id: "button.trackpad.special.next")
            tapSpecialElement(
                refreshedNextButton,
                failureMessage: "Missing portrait next button during zoomed burst"
            )
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-after-next-burst"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-after-global-canvas-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-after-global-canvas-scrub"
        )

        let resumedNextButton = specialElement(app, id: "button.trackpad.special.next")
        tapSpecialElement(
            resumedNextButton,
            failureMessage: "Missing portrait next button after global canvas scrub"
        )

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-after-scrub-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-after-scrub-next"
        )

        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            initialTextInputID,
            "Portrait timeline next after zoom and scrub should resume inline text editing on a new segment: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testVideoWidgetTapKeepsSubtitleEditorKeyboardVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle-editor edit")
        // Wait for AVPlayer to be ready before tapping; without this, togglePlayback() may
        // return early (player == nil) and waitForPlaybackToggle would time out (F4 risk).
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename - player not ready")
        let videoPanel = app.descendants(matching: .any)["panel.video_player"]
        XCTAssertTrue(videoPanel.waitForExistence(timeout: 8), "Missing video panel")
        let centerPlaybackButton = app.buttons["button.video.center_toggle"].firstMatch
        XCTAssertTrue(centerPlaybackButton.waitForExistence(timeout: 8), "Missing center video playback tap target")
        XCTAssertTrue(centerPlaybackButton.isHittable, "Center video playback tap target is not hittable: \(centerPlaybackButton.frame)")
        XCTAssertTrue(centerPlaybackButton.isEnabled, "Center video playback tap target is disabled")
        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 8), "Missing footer play button")
        let initialHideCount = keyboardHideCount(app)
        let initialPlaybackToggleCount = playbackToggleEntries().count

        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        let playbackToggleCountAfterPlayTap = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "landscape-after-video-widget-play-tap frame=\(centerPlaybackButton.frame)"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-video-widget-play-tap"
        )
        XCTAssertTrue(playPauseButton.exists, "The play button should remain available")

        let hideCountAfterPlayTap = keyboardHideCount(app)
        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlayTap,
            isPlaying: false,
            step: "landscape-after-video-widget-pause-tap"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: hideCountAfterPlayTap,
            step: "landscape-after-video-widget-pause-tap"
        )
    }

    /*
    @MainActor
    func testVoiceBoundaryPanelCreatesTemporarySegment() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_INPUT_PANEL": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        XCTAssertTrue(app.buttons[voiceMarkStartTitle].waitForExistence(timeout: 8), "Missing Mark Start button")
        XCTAssertTrue(app.descendants(matching: .any)["label.voice_input.current"].waitForExistence(timeout: 5), "Missing Voice current label")
    }
    */

    @MainActor
    func testVoiceSpeechPanelAppliesMockTranscriptToPlaceholder() throws {
        let transcript = "Mock voice line"
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VOICE_INPUT_PLACEHOLDER": "1",
                "AISS_FORCE_VOICE_SPEECH_PANEL": "1",
                "AISS_MOCK_VOICE_INPUT_TRANSCRIPT": transcript,
                "AISS_PRODUCT_SURFACE": "beta"
            ]
        )

        let recordButton = app.descendants(matching: .any)["button.trackpad.special.record"].firstMatch
        XCTAssertTrue(recordButton.waitForExistence(timeout: 8), "Missing Special Record button")
        recordButton.tap()

        XCTAssertTrue(recordButton.waitForExistence(timeout: 5), "Missing Special Record button to stop")
        recordButton.tap()

        let transcriptPredicate = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            transcript,
            transcript
        )
        let transcriptText = app.descendants(matching: .any).matching(transcriptPredicate).firstMatch
        XCTAssertTrue(transcriptText.waitForExistence(timeout: 5), "Mock transcript was not applied")
    }

    /*
    @MainActor
    func testVoiceLiveVADPanelAppliesMockDetectedSegments() throws {
        let firstLine = "First live voice line"
        let secondLine = "Second live voice line"
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_INPUT_PANEL": "1",
                "AISS_MOCK_VOICE_LIVE_VAD_SEGMENTS": "2.2-3.0:\(firstLine)|3.4-4.2:\(secondLine)",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let boundaryLiveVADButton = app.buttons[voiceLiveVADTitle]
        XCTAssertTrue(boundaryLiveVADButton.waitForExistence(timeout: 8), "Missing Live VAD button in Voice panel")
        boundaryLiveVADButton.tap()

        XCTAssertTrue(app.buttons["button.voice_input.start_live_vad"].waitForExistence(timeout: 5), "Missing live VAD start button")

        app.buttons["button.voice_input.start_live_vad"].tap()
        XCTAssertTrue(app.buttons["button.voice_input.stop_live_vad"].waitForExistence(timeout: 5), "Missing live VAD stop button")
        app.buttons["button.voice_input.stop_live_vad"].tap()

        let firstLinePredicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", firstLine, firstLine)
        let firstLineElement = app.descendants(matching: .any).matching(firstLinePredicate).firstMatch
        XCTAssertTrue(firstLineElement.waitForExistence(timeout: 5), "First mock live VAD subtitle was not applied")
        let secondLinePredicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", secondLine, secondLine)
        let secondLineElement = app.descendants(matching: .any).matching(secondLinePredicate).firstMatch
        XCTAssertTrue(secondLineElement.waitForExistence(timeout: 5), "Second mock live VAD subtitle was not applied")
    }

    @MainActor
    func testVoiceLiveVADPanelCancelsWhenTappingOutsidePanel() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_LIVE_VAD_PANEL": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let panel = app.descendants(matching: .any)["panel.voice_input_live_vad"]
        XCTAssertTrue(panel.waitForExistence(timeout: 8), "Missing live VAD panel")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.18))
        outsideCoordinate.tap()

        XCTAssertFalse(panel.waitForExistence(timeout: 2), "Live VAD panel should dismiss after tapping outside")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].exists, "Editor should remain visible after outside-tap dismiss")
    }
    */

    @MainActor
    func testTimelineRenderingBenchmarkVariants() throws {
        let variants: [(name: String, environment: [String: String])] = [
            (
                "baseline_group_margin060_columnsBaseline",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "1",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.60",
                    "AISS_WAVEFORM_COLUMNS_MODE": "baseline"
                ]
            ),
            (
                "noGroup_margin060_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.60",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            ),
            (
                "noGroup_margin045_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.45",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            ),
            (
                "noGroup_margin035_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.35",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            )
        ]
        var results: [(name: String, averageMS: Double)] = []

        for variant in variants {
            var samples: [Double] = []
            for sampleIndex in 0..<3 {
                let start = CFAbsoluteTimeGetCurrent()
                let app = launchAppWithLocalFixture(
                    maxPreloadSegments: "160",
                    extraEnvironment: variant.environment
                )
                XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor for \(variant.name)")
                XCTAssertTrue(app.staticTexts["subtitle_bench_60s_1080p.mp4"].waitForExistence(timeout: 8), "Missing fixture filename for \(variant.name)")
                let subtitleTextPredicate = NSPredicate(
                    format: "label CONTAINS %@ OR value CONTAINS %@",
                    firstSubtitleText,
                    firstSubtitleText
                )
                let subtitleText = app.descendants(matching: .any).matching(subtitleTextPredicate).firstMatch
                XCTAssertTrue(subtitleText.waitForExistence(timeout: 8), "Loaded SRT text was not shown for \(variant.name)")
                let elapsedMS = (CFAbsoluteTimeGetCurrent() - start) * 1_000
                samples.append(elapsedMS)
                print("BENCHMARK timeline_render variant=\(variant.name) sample=\(sampleIndex + 1) elapsed_ms=\(formattedBenchmark(elapsedMS))")
                app.terminate()
            }
            let average = samples.reduce(0, +) / Double(max(1, samples.count))
            results.append((variant.name, average))
            let sampleText = samples.map(formattedBenchmark).joined(separator: ",")
            print("BENCHMARK_RESULT timeline_render variant=\(variant.name) average_ms=\(formattedBenchmark(average)) samples=\(sampleText)")
        }

        guard let best = results.min(by: { $0.averageMS < $1.averageMS }) else {
            XCTFail("No benchmark result")
            return
        }
        print("BENCHMARK_BEST timeline_render variant=\(best.name) average_ms=\(formattedBenchmark(best.averageMS))")
        XCTAssertGreaterThan(best.averageMS, 0)
    }

    @MainActor
    func testKeyboardFocusedLayoutShowsWaveformEditBar() throws {
        let app = launchAppWithLocalFixture(forceKeyboardLayout: true)

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        XCTAssertTrue(app.staticTexts["Describe the edit..."].waitForExistence(timeout: 5), "Missing keyboard edit prompt")
        XCTAssertFalse(app.buttons[saveTitle].exists, "Bottom menu should be hidden in keyboard-focused layout")
        XCTAssertFalse(app.buttons[openFileTitle].exists, "Open File should be hidden in keyboard-focused layout")

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "keyboard-focused-layout"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSubtitleEditorSingleTapSelectsAndDoubleTapEdits() throws {
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")

        let textPredicate = NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@",
            "row.subtitle_segment.1",
            firstSubtitleText
        )
        let subtitleText = app.staticTexts.matching(textPredicate).firstMatch
        XCTAssertTrue(subtitleText.waitForExistence(timeout: 5), "Missing first subtitle text")

        let textView = app.textViews.firstMatch
        XCTAssertFalse(textView.exists, "Subtitle text view should not be editing before a tap")

        subtitleText.tap()
        XCTAssertFalse(textView.waitForExistence(timeout: 0.8), "Single tap should select only and must not open the keyboard text field")

        subtitleText.doubleTap()
        XCTAssertTrue(textView.waitForExistence(timeout: 2), "Double tap should open subtitle editor text mode")
        XCTAssertTrue(app.buttons[saveTitle].waitForExistence(timeout: 1), "Subtitle editor edit mode should keep the bottom menu visible")
        XCTAssertTrue(app.buttons[seekZeroTitle].waitForExistence(timeout: 1), "Subtitle editor edit mode should keep the video player controls visible")

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "subtitle-editor-double-tap-edit"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSubtitleEditorScrollbarDragRevealsLowerRows() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        let firstRow = app.otherElements["row.subtitle_segment.1"]
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5), "Missing first scrollbar fixture row")
        let lowerRow = app.otherElements["row.subtitle_segment.15"]
        XCTAssertTrue(lowerRow.waitForExistence(timeout: 5), "Missing lower scrollbar fixture row")
        XCTAssertFalse(lowerRow.isHittable, "Lower scrollbar fixture row should start offscreen")
        let initialLowerRowFrame = lowerRow.frame
        let scrollbar = app.descendants(matching: .any)["scrollbar.subtitle_editor"]
        XCTAssertTrue(scrollbar.waitForExistence(timeout: 5), "Missing subtitle editor scrollbar")
        let initialScrollbarValue = scrollbar.value as? String

        let start = scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24))
        let end = scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.94))
        start.press(forDuration: 0.05, thenDragTo: end)
        let draggedScrollbarValue = scrollbar.value as? String

        XCTAssertNotEqual(initialScrollbarValue, draggedScrollbarValue, "Scrollbar drag should change the scroll progress")

        XCTAssertTrue(lowerRow.waitForExistence(timeout: 2), "Lower scrollbar fixture row disappeared unexpectedly")
        let draggedLowerRowFrame = lowerRow.frame
        XCTAssertLessThan(
            draggedLowerRowFrame.minY,
            initialLowerRowFrame.minY - 40,
            "Scrollbar drag should move lower rows upward"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "subtitle-editor-scrollbar-drag"
        attachment.lifetime = .keepAlways
        add(attachment)

        let frameAttachment = XCTAttachment(
            string: "lower row frame before: \(initialLowerRowFrame) after: \(draggedLowerRowFrame)"
        )
        frameAttachment.name = "subtitle-editor-scrollbar-drag-frames"
        frameAttachment.lifetime = .keepAlways
        add(frameAttachment)
    }

    @MainActor
    func testExitButtonClosesLoadedSession() throws {
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button")
        app.buttons[exitTitle].tap()

        XCTAssertTrue(app.staticTexts["No subtitles loaded."].waitForExistence(timeout: 5), "Exit did not close subtitle session")
        XCTAssertFalse(app.staticTexts["subtitle_bench_60s_1080p.mp4"].exists, "Exit did not clear loaded video filename")
    }

    @MainActor
    func testHelpButtonOpensHelpScreen() throws {
        let app = launchAppWithLocalFixture()

        openHelpScreen(in: app)

        XCTAssertTrue(app.descendants(matching: .any)["panel.help.topic_list"].waitForExistence(timeout: 5), "Missing Help topic list")
        XCTAssertTrue(app.descendants(matching: .any)["panel.help.topic_detail"].waitForExistence(timeout: 5), "Missing Help topic detail")
        XCTAssertTrue(app.staticTexts["Feature guide for the mobile subtitle editor."].waitForExistence(timeout: 5), "Missing Help subtitle")
        XCTAssertTrue(app.staticTexts["1. Open Files"].waitForExistence(timeout: 5), "Missing Open Files help topic")
        XCTAssertTrue(app.descendants(matching: .any)["label.help.version"].waitForExistence(timeout: 5), "Missing Help version label")

        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "Missing Help close button")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Editor did not return after closing Help")
    }

    @MainActor
    func testHelpTopicSelectionChangesDetailContent() throws {
        let app = launchAppWithLocalFixture()

        openHelpScreen(in: app)

        let playheadTopic = app.buttons["button.help.topic.help-playhead"]
        XCTAssertTrue(playheadTopic.waitForExistence(timeout: 5), "Missing Playhead Help topic button")
        playheadTopic.tap()

        XCTAssertTrue(app.staticTexts["5. Playhead Features"].waitForExistence(timeout: 5), "Playhead Help topic did not become visible")
        assertHelpTextContains(app, "Drag the green vertical playhead")
        assertHelpTextContains(app, "Swipe the green playhead handle upward")
        assertHelpTextContains(app, "Swipe the green playhead handle downward")

        let touchTopic = app.buttons["button.help.topic.help-touch-widget"]
        XCTAssertTrue(touchTopic.waitForExistence(timeout: 5), "Missing Touch Widget Help topic button")
        touchTopic.tap()

        XCTAssertTrue(app.staticTexts["6. Touch Widget"].waitForExistence(timeout: 5), "Touch Widget Help topic did not become visible")
        assertHelpTextContains(app, "Pinch or spread two fingers")
        assertHelpTextContains(app, "Press and hold the touch widget")
    }

    @MainActor
    func testCompactHelpScreenUsesHorizontalTopicStrip() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            forceHelpScreen: true,
            extraEnvironment: ["AISS_FORCE_COMPACT_HELP": "1"]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5), "Missing compact Help screen")
        XCTAssertTrue(app.descendants(matching: .any)["panel.help.topic_list"].waitForExistence(timeout: 5), "Missing compact Help topic strip")
        XCTAssertTrue(app.buttons["button.help.topic.help-file-open"].waitForExistence(timeout: 5), "Missing compact Open Files topic")
        XCTAssertTrue(app.buttons["button.help.topic.help-video-player"].waitForExistence(timeout: 5), "Missing compact Video Player topic")
        XCTAssertFalse(app.staticTexts["Topics"].exists, "Compact Help should use a horizontal topic strip without the sidebar heading")

        let openFilesTopic = app.buttons["button.help.topic.help-file-open"]
        openFilesTopic.tap()
        if !app.staticTexts["1. Open Files"].waitForExistence(timeout: 1) {
            openFilesTopic.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.staticTexts["1. Open Files"].waitForExistence(timeout: 5), "Open Files Help topic did not become visible")
        assertHelpTextContains(app, "same-basename")
    }

    @MainActor
    func testHomeExitButtonTerminatesApp() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button on Home")
        app.buttons[exitTitle].tap()

        let terminated = NSPredicate(format: "state == %d", XCUIApplication.State.notRunning.rawValue)
        expectation(for: terminated, evaluatedWith: app)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testFreshLaunchShowsOpenFileInsteadOfFolderPrompt() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(app.buttons[openFileTitle].waitForExistence(timeout: 5), "Missing Open File button on fresh launch")
        XCTAssertFalse(app.staticTexts["Allow Folder Access"].exists, "Startup folder prompt should not appear on fresh launch")
    }

    @MainActor
    func testPlayButtonAdvancesVideoClock() throws {
        let app = launchAppWithLocalFixture()

        let timeLabel = app.descendants(matching: .any)["label.video.time"]
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 8), "Missing label.video.time")
        let startValue = timeLabel.label

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button")
        playButton.tap()

        let advanced = NSPredicate(format: "label != %@", startValue)
        expectation(for: advanced, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testTrackpadSpecialAreaWholeBoxTogglesPlaybackState() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )

        let playbackButton = specialElement(app, id: "button.trackpad.special.playback")
        XCTAssertTrue(playbackButton.waitForExistence(timeout: 5), "Missing special playback button")
        playbackButton.tap()

        let footerPlayButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(footerPlayButton.waitForExistence(timeout: 5), "Missing footer play button")
        XCTAssertEqual(footerPlayButton.label, "Pause", "Footer play button did not switch to pause after tapping the special playback button")
    }

    @MainActor
    func testTrackpadDragKeepsMovedFrameAfterRelease() throws {
        let app = launchAppWithLocalFixture()

        let oneFrameScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        XCTAssertTrue(oneFrameScaleButton.waitForExistence(timeout: 5), "Missing trackpad one-frame-scale zoom button")
        oneFrameScaleButton.tap()

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 5), "Missing trackpad.timeline")

        let timeLabel = app.descendants(matching: .any)["label.video.time"]
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 5), "Missing label.video.time")
        let startValue = timeLabel.label

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)

        let movedPredicate = NSPredicate(format: "label != %@", startValue)
        expectation(for: movedPredicate, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)

        let settledValue = timeLabel.label
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        XCTAssertEqual(
            timeLabel.label,
            settledValue,
            "Trackpad release should keep the dragged frame instead of snapping after lift"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "trackpad-edge-drag-settled-frame"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testVideoPanelVolumeSliderCanBeDragged() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )

        let filenameLabel = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(filenameLabel.waitForExistence(timeout: 12), "Missing filename label (video loaded check)")


        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider on loaded video player")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "video-player-volume-slider-drag"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testRealVideoWaveformLoads() throws {
        let app = launchAppWithLocalFixture()

        let editorScreen = app.otherElements["screen.editor"].firstMatch
        XCTAssertTrue(editorScreen.waitForExistence(timeout: 8), "Missing screen.editor")

        let waveformPanel = app.otherElements.matching(NSPredicate(format: "label == %@", "Waveform")).firstMatch
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertFalse(
            app.staticTexts["No waveform loaded."].exists,
            "Waveform panel should not fall back to the empty state for the local fixture"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "real-video-waveform-loaded"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func formattedBenchmark(_ value: Double) -> String {
        String(format: "%.3f", value)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
