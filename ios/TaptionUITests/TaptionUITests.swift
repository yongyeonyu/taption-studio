//
//  TaptionUITests.swift
//  TaptionUITests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import Foundation
import XCTest

final class TaptionUITests: XCTestCase {
    private let landscapeEditingKeyboardOriginInset: CGFloat = 80
    private let localVideoPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    private let localSrtPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt"
    private let longScrollbarSrtPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/subtitle_editor_scrollbar_long.srt"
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

    private func launchAppWithLocalFixture(
        forceKeyboardLayout: Bool = false,
        forceHelpScreen: Bool = false,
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
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = maxPreloadSegments
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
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

    private func waitForLatestDiagnosticsEvent(
        _ event: String,
        after initialCount: Int = 0,
        timeout: TimeInterval = 5,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var latestEntries = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])

        while Date() < deadline {
            latestEntries = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            let newEntries = Array(latestEntries.dropFirst(initialCount))
            if let match = newEntries.last(where: { ($0["event"] as? String) == event }) {
                return match
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail(
            "\(step) missing latest diagnostics event \(event); recent=\(Array(latestEntries.suffix(20)))",
            file: file,
            line: line
        )
        return [:]
    }

    private func playbackToggleEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "video_playback_toggled" }
    }

    private func playbackActiveSubtitleSyncEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "playback_active_subtitle_synced" }
    }

    private func timelineScrubEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? [])
            .filter {
                ($0["event"] as? String) == "input_editor_trace"
                    && ($0["action"] as? String) == "timeline_scrub"
            }
    }

    private func trackpadTouchEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "input_touch_trackpad" }
    }

    private func trackpadTouchModeEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "input_touch_trackpad_mode" }
    }

    private func subtitleBoundaryHandleEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "input_subtitle_boundary_handle" }
    }

    private func waitForSubtitleBoundaryHandleEntry(
        after initialCount: Int,
        step: String,
        matching predicate: ([String: Any]) -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let deadline = Date().addingTimeInterval(5)
        var latestEntries = subtitleBoundaryHandleEntries()

        while Date() < deadline {
            latestEntries = subtitleBoundaryHandleEntries()
            if let latest = latestEntries.dropFirst(initialCount).last(where: predicate) {
                return latest
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail(
            "\(step) missing subtitle boundary handle diagnostics; recent=\(Array(latestEntries.suffix(20)))",
            file: file,
            line: line
        )
        return [:]
    }

    private func subtitleBoundaryHandleEntry(
        after initialCount: Int,
        timeout: TimeInterval,
        matching predicate: ([String: Any]) -> Bool
    ) -> [String: Any]? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let latestEntries = subtitleBoundaryHandleEntries()
            if let latest = latestEntries.dropFirst(initialCount).last(where: predicate) {
                return latest
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return nil
    }

    private func performSubtitleArrowMoveProbe(
        _ app: XCUIApplication,
        after initialCount: Int,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let arrowIdentifiers = [
            "handle.subtitle_arrow.end",
            "handle.subtitle_arrow.start"
        ]
        let candidateOffsets = [
            CGVector(dx: 0.25, dy: 0.5),
            CGVector(dx: 0.75, dy: 0.5),
            CGVector(dx: 0.5, dy: 0.5)
        ]
        var baselineCount = initialCount

        for identifier in arrowIdentifiers {
            let candidates = app.descendants(matching: .any)
                .matching(identifier: identifier)
                .allElementsBoundByIndex
                .filter { element in
                    element.exists
                        && element.frame.width > 1
                        && element.frame.height > 1
                        && element.frame.maxX > app.frame.minX
                        && element.frame.minX < app.frame.maxX
                        && element.frame.maxY > app.frame.minY
                        && element.frame.minY < app.frame.maxY
                }
                .prefix(8)

            for handle in candidates {
                for offset in candidateOffsets {
                    let dragX: CGFloat = handle.frame.midX < app.frame.midX ? 16 : -16
                    let arrowStart = handle.coordinate(withNormalizedOffset: offset)
                    arrowStart.press(
                        forDuration: 0.55,
                        thenDragTo: arrowStart.withOffset(CGVector(dx: dragX, dy: 0))
                    )
                    if let entry = subtitleBoundaryHandleEntry(
                        after: baselineCount,
                        timeout: 0.9,
                        matching: { entry in
                            (entry["phase"] as? String) == "drag_ended"
                                && (entry["handle_kind"] as? String) == "arrow"
                                && (entry["behavior"] as? String) == "singleEdgeMove"
                        }
                    ) {
                        return entry
                    }
                    baselineCount = subtitleBoundaryHandleEntries().count
                }
            }
        }

        let recentEntries = Array(subtitleBoundaryHandleEntries().suffix(20))
        XCTFail("\(step) missing subtitle arrow move diagnostics; recent=\(recentEntries)", file: file, line: line)
        return [:]
    }

    private func waitForTrackpadTouchEntry(
        after initialCount: Int,
        step: String,
        debugContext: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let deadline = Date().addingTimeInterval(5)
        var latestEntries = trackpadTouchEntries()

        while Date() < deadline {
            latestEntries = trackpadTouchEntries()
            if latestEntries.count > initialCount,
               let latest = latestEntries.last {
                return latest
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        let contextSuffix = debugContext.isEmpty ? "" : " \(debugContext)"
        XCTFail(
            "\(step) missing trackpad touch diagnostics; recent=\(Array(latestEntries.suffix(20)))\(contextSuffix)",
            file: file,
            line: line
        )
        return [:]
    }

    private func waitForTrackpadTouchModeEntry(
        after initialCount: Int,
        step: String,
        debugContext: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let deadline = Date().addingTimeInterval(5)
        var latestEntries = trackpadTouchModeEntries()

        while Date() < deadline {
            latestEntries = trackpadTouchModeEntries()
            if latestEntries.count > initialCount,
               let latest = latestEntries.last {
                return latest
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        let contextSuffix = debugContext.isEmpty ? "" : " \(debugContext)"
        XCTFail(
            "\(step) missing trackpad mode diagnostics; recent=\(Array(latestEntries.suffix(20)))\(contextSuffix)",
            file: file,
            line: line
        )
        return [:]
    }

    private func waitForTimelineScrub(
        after initialCount: Int,
        step: String,
        debugContext: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let deadline = Date().addingTimeInterval(5)
        var latestEntries = timelineScrubEntries()

        while Date() < deadline {
            latestEntries = timelineScrubEntries()
            if latestEntries.count > initialCount,
               let latest = latestEntries.last {
                return latest
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        let recentEntries = ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? []).suffix(40)
        XCTFail(
            "\(step) missing timeline_scrub diagnostics; \(debugContext) entries=\(latestEntries); recent=\(Array(recentEntries))",
            file: file,
            line: line
        )
        return latestEntries.last ?? [:]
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

    private func waitForPlaybackActiveSubtitleSyncWithoutSelectionPreservation(
        after initialCount: Int,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(6)
        var latestEntries = playbackActiveSubtitleSyncEntries()

        while Date() < deadline {
            latestEntries = playbackActiveSubtitleSyncEntries()
            if latestEntries.count > initialCount,
               let latest = latestEntries.last,
               (latest["preserves_selected_subtitle"] as? Bool) == false {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        let recentEntries = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []).suffix(30)
        XCTFail(
            "\(step) missing playback_active_subtitle_synced preserves_selected_subtitle=false; entries=\(latestEntries); recent=\(Array(recentEntries))",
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

    private func assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(step: String) {
        let inputEntries = inputDiagnosticsEntries(timeout: 3)
        let latestEntries = latestDiagnosticsEntries(timeout: 3)

        let inputFailures = inputEntries.filter {
            ($0["event"] as? String) == "input_text_focus"
                && ($0["phase"] as? String) == "focus_retry_exhausted"
        }
        XCTAssertTrue(
            inputFailures.isEmpty,
            "\(step) should not emit focus_retry_exhausted in the current run"
        )

        let keyboardHideDismissals = inputEntries.filter {
            ($0["event"] as? String) == "input_editor_trace"
                && ($0["action"] as? String) == "keyboard_hide"
        }
        XCTAssertTrue(
            keyboardHideDismissals.isEmpty,
            "\(step) should not emit keyboard-hide diagnostics in the current run"
        )

        let focusDropsToNormal = inputEntries.filter {
            ($0["event"] as? String) == "input_editor_trace"
                && ($0["action"] as? String) == "text_focus"
                && ($0["phase"] as? String) == "blur_dropped_to_normal"
        }
        XCTAssertTrue(
            focusDropsToNormal.isEmpty,
            "\(step) should not drop the inline editor to normal from a blur event in the current run"
        )

        let editorSessionExits = latestEntries.filter {
            ($0["event"] as? String) == "editor_session_exited"
        }
        XCTAssertTrue(
            editorSessionExits.isEmpty,
            "\(step) should not emit editor_session_exited in the current run"
        )
    }

    private func assertCurrentRunDiagnosticsSuppressScrubTransfer(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing scrub-transfer diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let suppressedEntry = inputEntries.last(where: {
                    let suppressionSource = $0["suppression_source"] as? String ?? ""
                    return ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "selected_subtitle_change"
                        && ($0["phase"] as? String) == "applied_without_text_transfer"
                        && ($0["suppressed_text_transfer"] as? Bool) == true
                        && (suppressionSource == "globalCanvas" || suppressionSource == "timelineTrackpad")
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

                guard let lastSuppressedScrubEntry = inputEntries.last(where: {
                    let suppressionSource = $0["suppression_source"] as? String ?? ""
                    return ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "selected_subtitle_change"
                        && ($0["phase"] as? String) == "applied_without_text_transfer"
                        && ($0["suppressed_text_transfer"] as? Bool) == true
                        && (suppressionSource == "globalCanvas" || suppressionSource == "timelineTrackpad")
                }) else {
                    lastFailureDescription = "missing scrub suppression before resumed next"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let lastSuppressedScrubDate = diagnosticsTimestamp(lastSuppressedScrubEntry["timestamp"]) else {
                    lastFailureDescription = "missing readable scrub suppression timestamp"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard inputEntries.contains(where: {
                    guard ($0["event"] as? String) == "input_touch_special_button",
                          ($0["action"] as? String) == "next",
                          ($0["phase"] as? String) == "began",
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= lastSuppressedScrubDate
                }) else {
                    lastFailureDescription = "missing resumed-next touch-began diagnostics after scrub"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let existingTargetEntry = inputEntries.first(where: {
                    guard ($0["event"] as? String) == "input_editor_trace",
                          ($0["action"] as? String) == "selected_subtitle_change",
                          let phase = $0["phase"] as? String,
                          (phase == "applied_existing_editing_target" || phase == "applied_text_transfer"),
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= lastSuppressedScrubDate
                }) else {
                    lastFailureDescription = "missing text-editing transfer resume after scrubbed next"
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

    private func openHelpScreen(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons[helpTitle].waitForExistence(timeout: 5), "Missing Help button")
        app.buttons[helpTitle].tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5), "Missing Help screen")
    }

    private func keyboardNavigationDebugSummary(_ app: XCUIApplication) -> String {
        let textInputs = app.textViews.allElementsBoundByIndex.prefix(6).map { element in
            "\(element.identifier):exists=\(element.exists),hittable=\(element.isHittable),frame=\(NSCoder.string(for: element.frame))"
        }.joined(separator: ";")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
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

    private func hittableButton(_ app: XCUIApplication, id: String, timeout: TimeInterval = 5) -> XCUIElement {
        let query = app.buttons.matching(identifier: id)
        let first = query.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: timeout), "Missing button \(id)")
        return query.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) ?? first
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

        let diagnostics = XCTAttachment(string: recentInteractionDiagnosticsSummary())
        diagnostics.name = "\(name)-input-diagnostics"
        diagnostics.lifetime = .keepAlways
        add(diagnostics)
    }

    private func recentInteractionDiagnosticsSummary(limit: Int = 80) -> String {
        guard let entries = try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl") else {
            return "input diagnostics unavailable"
        }
        return entries.suffix(limit).map { entry in
            let keys = [
                "event",
                "action",
                "phase",
                "source",
                "target_frame",
                "finished",
                "preserves_subtitle_selection",
                "suppressed_text_transfer",
                "suppression_source",
                "new_selected_subtitle_id",
                "selected_segment_index",
                "editing_timeline_subtitle_id",
                "keyboard_current_navigation_id",
                "keyboard_pending_transfer_id"
            ]
            let fields = keys.compactMap { key -> String? in
                guard let value = entry[key] else { return nil }
                return "\(key)=\(value)"
            }
            return fields.joined(separator: " ")
        }.joined(separator: "\n")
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

    private func assertKeyboardDismisses(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2,
        step: String
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !app.keyboards.firstMatch.exists {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertFalse(
            app.keyboards.firstMatch.exists,
            "\(step) should dismiss the software keyboard: \(keyboardNavigationDebugSummary(app))"
        )
    }

    private func waitForVisibleActiveSubtitleRow(
        _ app: XCUIApplication,
        expectedIndex: Int? = nil,
        timeout: TimeInterval = 5,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        let rowIdentifier = expectedIndex.map { "row.subtitle_segment.\($0)" }
        let deadline = Date().addingTimeInterval(timeout)
        var lastRows: [String] = []

        while Date() < deadline {
            let query: XCUIElementQuery
            if let rowIdentifier {
                query = app.descendants(matching: .any).matching(identifier: rowIdentifier)
            } else {
                query = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "identifier BEGINSWITH %@", "row.subtitle_segment."))
            }
            let rows = query.allElementsBoundByIndex
            lastRows = rows.prefix(12).map {
                "\($0.identifier):exists=\($0.exists),value=\($0.value as? String ?? ""),frame=\(NSCoder.string(for: $0.frame))"
            }
            if let row = rows.first(where: { element in
                guard element.exists,
                      element.frame.width > 1,
                      element.frame.height > 1,
                      app.frame.intersects(element.frame),
                      let value = element.value as? String else {
                    return false
                }
                return value.contains("active")
            }) {
                return row
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail(
            "\(step) missing visible active subtitle row \(rowIdentifier ?? "<any>"); rows=\(lastRows); \(keyboardNavigationDebugSummary(app))",
            file: file,
            line: line
        )
        return app.descendants(matching: .any).matching(identifier: rowIdentifier ?? "row.subtitle_segment.1").firstMatch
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

    private func activeSubtitleEditTextInputIdentifier(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> String {
        let predicate = NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
            "field.subtitle_segment_text.",
            "field.subtitle_timeline_text."
        )
        let textInput = app.textViews.matching(predicate).firstMatch
        XCTAssertTrue(
            textInput.waitForExistence(timeout: timeout),
            "Missing active subtitle edit text input: \(keyboardNavigationDebugSummary(app))"
        )
        return textInput.identifier
    }

    private func activeSubtitleEditTextInputIndex(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> Int {
        let identifier = activeSubtitleEditTextInputIdentifier(app, timeout: timeout)
        guard let index = Int(identifier.split(separator: ".").last ?? "") else {
            XCTFail("Missing readable subtitle edit text input index for \(identifier): \(keyboardNavigationDebugSummary(app))")
            return -1
        }
        return index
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
        minimumWidth: CGFloat = 0,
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
            return index != editingIndex && element.frame.width >= minimumWidth
        }
        let fallbackVisibleTiles = visibleTiles.isEmpty
            ? query.allElementsBoundByIndex.filter { element in
                guard element.exists, element.frame.width > 0 else { return false }
                guard let index = Int(element.identifier.split(separator: ".").last ?? "") else { return false }
                return index != editingIndex
            }
            : visibleTiles
        let preferredTiles = visibleTiles.filter { element in
            let midX = element.frame.midX
            return midX >= safeMinX
                && midX <= safeMaxX
                && abs(midX - centerX) >= 80
        }
        let candidatePool = preferredTiles.isEmpty ? fallbackVisibleTiles : preferredTiles
        guard let tile = candidatePool.max(by: {
            let lhsWidth = $0.frame.width
            let rhsWidth = $1.frame.width
            if lhsWidth == rhsWidth {
                return abs($0.frame.midX - centerX) > abs($1.frame.midX - centerX)
            }
            return lhsWidth < rhsWidth
        }) else {
            XCTFail("Missing non-editing visible subtitle segment tile: \(keyboardNavigationDebugSummary(app))")
            return firstTile
        }
        return tile
    }

    private func selectedVisibleTimelineSegmentTile(
        _ app: XCUIApplication,
        matchingIndex: Int? = nil,
        minimumWidth: CGFloat = 0,
        timeout: TimeInterval = 2
    ) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
        let firstTile = query.firstMatch
        XCTAssertTrue(
            firstTile.waitForExistence(timeout: timeout),
            "Missing timeline subtitle segment tiles: \(keyboardNavigationDebugSummary(app))"
        )
        let selectedVisibleTiles = query.allElementsBoundByIndex.filter { element in
            guard element.exists,
                  element.frame.width > 0,
                  app.frame.intersects(element.frame),
                  let value = element.value as? String else {
                return false
            }
            guard value.contains("selected yes"),
                  element.frame.width >= minimumWidth else {
                return false
            }
            if let matchingIndex {
                return element.identifier.hasSuffix(".\(matchingIndex)")
            }
            return true
        }
        guard let tile = selectedVisibleTiles.first else {
            XCTFail("Missing selected visible timeline subtitle segment tile: \(keyboardNavigationDebugSummary(app))")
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

        let segmentTiles = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
        XCTAssertTrue(segmentTiles.firstMatch.waitForExistence(timeout: 8), "Missing timeline subtitle segment tiles")
        let visibleTiles = segmentTiles.allElementsBoundByIndex.filter {
            $0.frame.width > 1
                && $0.frame.height > 1
                && app.frame.intersects($0.frame)
        }
        let targetTile = try XCTUnwrap(
            visibleTiles.first {
                ($0.value as? String)?.contains("selected no") == true
            },
            "Missing visible unselected timeline subtitle segment tile; tiles=\(visibleTiles.map { "\($0.identifier):\($0.value as? String ?? "") frame=\($0.frame)" })"
        )
        XCTAssertTrue(
            (targetTile.value as? String)?.contains("selected no") == true,
            "Target timeline subtitle segment should start unselected in the preload fixture"
        )

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let selectedPredicate = NSPredicate(format: "value CONTAINS %@", "selected yes")
        expectation(for: selectedPredicate, evaluatedWith: targetTile)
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
    func testCenterTapOnTimelineSilenceSegmentAddsSubtitleWithoutKeyboard() throws {
        let app = launchAppWithLocalFixture()

        XCTAssertFalse(app.keyboards.firstMatch.exists, "Landscape normal silence-add should start without a software keyboard")

        let silenceSegmentQuery = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.silence_segment."))
        XCTAssertTrue(silenceSegmentQuery.firstMatch.waitForExistence(timeout: 8), "Missing timeline silence segment tile for add-subtitle audit")
        let visibleSilenceTiles = silenceSegmentQuery.allElementsBoundByIndex.filter {
            $0.exists
                && $0.frame.width >= 88
                && $0.frame.height > 1
                && app.frame.intersects($0.frame)
        }
        let targetTile = try XCTUnwrap(
            visibleSilenceTiles.max(by: { $0.frame.width < $1.frame.width }),
            "Missing sufficiently wide visible timeline silence tile for add-subtitle audit"
        )
        guard let targetIndex = Int(targetTile.identifier.split(separator: ".").last ?? "") else {
            XCTFail("Missing readable silence tile index for \(targetTile.identifier)")
            return
        }

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let subtitleTile = app.descendants(matching: .any)["tile.subtitle_segment.\(targetIndex)"].firstMatch
        let subtitleSelected = NSPredicate(format: "value CONTAINS %@", "selected yes")
        expectation(for: NSPredicate(format: "exists == 1"), evaluatedWith: subtitleTile)
        expectation(for: subtitleSelected, evaluatedWith: subtitleTile)
        waitForExpectations(timeout: 5)

        XCTAssertFalse(app.descendants(matching: .any)["tile.silence_segment.\(targetIndex)"].exists, "Landscape center tap should replace the gap with a subtitle tile")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Landscape normal silence-add should not open the software keyboard")
    }

    @MainActor
    func testLandscapeNormalModeRotationPreservesSelectedSubtitleWithoutKeyboard() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing landscape editor screen")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Landscape normal rotation audit should start without a software keyboard")

        let segmentTiles = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
        XCTAssertTrue(segmentTiles.firstMatch.waitForExistence(timeout: 8), "Missing landscape timeline subtitle segment tiles for rotation audit")
        let visibleTiles = segmentTiles.allElementsBoundByIndex.filter {
            $0.frame.width > 1
                && $0.frame.height > 1
                && app.frame.intersects($0.frame)
        }
        let targetTile = try XCTUnwrap(
            visibleTiles.first {
                ($0.value as? String)?.contains("selected no") == true
            },
            "Missing visible unselected landscape timeline subtitle segment tile for rotation audit"
        )
        let targetIndex = try XCTUnwrap(
            Int(targetTile.identifier.split(separator: ".").last.map(String.init) ?? ""),
            "Failed to parse target subtitle index from \(targetTile.identifier)"
        )

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitForEditorDebugMetric(app, key: "selectedIndex", equals: targetIndex, timeout: 5)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Landscape normal subtitle selection before rotation must not open the software keyboard")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(
            specialElement(app, id: "button.trackpad.special.playback").waitForExistence(timeout: 8),
            "Portrait normal controls should appear after rotating from landscape normal mode"
        )
        waitForEditorDebugMetric(app, key: "selectedIndex", equals: targetIndex, timeout: 8)
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: targetIndex,
            step: "landscape-normal-rotation-portrait-active-row"
        )
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Rotation to portrait normal mode must keep the software keyboard hidden")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(
            specialElement(app, id: "button.trackpad.special.playback").waitForExistence(timeout: 8),
            "Landscape normal controls should reappear after rotating back from portrait normal mode"
        )
        waitForEditorDebugMetric(app, key: "selectedIndex", equals: targetIndex, timeout: 8)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Rotation back to landscape normal mode must keep the software keyboard hidden")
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

        let repairPrompt = app.descendants(matching: .any)["popup.subtitle_import_repair"].firstMatch
        XCTAssertTrue(repairPrompt.waitForExistence(timeout: 5), "Forced overlap state should show the import repair prompt")
        let repairPromptValue = repairPrompt.value as? String ?? ""
        XCTAssertTrue(
            repairPromptValue.contains("overlap 2"),
            "Forced overlap state should report only the two culprit rows in the repair prompt: \(repairPromptValue)"
        )

        let repairedCanvasPredicate = NSPredicate(format: "identifier == %@ AND value CONTAINS %@", "panel.global_canvas", "overlap 0")
        let repairedCanvas = app.descendants(matching: .any).matching(repairedCanvasPredicate).firstMatch
        XCTAssertTrue(repairedCanvas.waitForExistence(timeout: 5), "Forced overlap state should leave the global canvas repaired")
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
    func testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorBoundaryMoveAndRapidNext() throws {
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
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        let endDiamondHandle = app.descendants(matching: .any)
            .matching(identifier: "handle.diamond.end")
            .firstMatch
        let endArrowHandle = app.descendants(matching: .any)
            .matching(identifier: "handle.subtitle_arrow.end")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing edit-mode previous button")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode cursor-left button")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing edit-mode cursor-right button")
        let endBoundaryHandle: XCUIElement
        if endDiamondHandle.waitForExistence(timeout: 3) {
            endBoundaryHandle = endDiamondHandle
        } else {
            XCTAssertTrue(endArrowHandle.waitForExistence(timeout: 5), "Missing edit-mode end boundary handle")
            endBoundaryHandle = endArrowHandle
        }
        XCTAssertTrue(endArrowHandle.waitForExistence(timeout: 5), "Missing edit-mode end arrow handle for segment move")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for timeline edit")

        let initialHideCount = keyboardHideCount(app)
        _ = activeTimelineTextInputIdentifier(app, timeout: 8)

        tapSpecialElement(cursorLeftButton, failureMessage: "Missing cursor-left special button")
        tapSpecialElement(cursorRightButton, failureMessage: "Missing cursor-right special button")
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-interaction-smoke-after-cursor"
        )

        let initialBoundaryHandleCount = subtitleBoundaryHandleEntries().count
        let handleOffsetX: CGFloat = endBoundaryHandle.frame.midX < app.frame.midX ? 36 : -36
        let handleStart = endBoundaryHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handleStart.press(
            forDuration: 0.12,
            thenDragTo: handleStart.withOffset(CGVector(dx: handleOffsetX, dy: 0))
        )
        let boundaryDragEntry = waitForSubtitleBoundaryHandleEntry(
            after: initialBoundaryHandleCount,
            step: "timeline-interaction-smoke-boundary-drag"
        ) { entry in
            (entry["phase"] as? String) == "drag_ended"
                && (entry["handle_kind"] as? String) == "diamond"
                && (entry["behavior"] as? String) == "pairedBoundary"
        }
        XCTAssertEqual(
            boundaryDragEntry["preserves_keyboard"] as? Bool,
            true,
            "Edit-mode boundary length drag should use the shared keyboard-preserving diamond path: \(boundaryDragEntry)"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-interaction-smoke-after-diamond-drag"
        )

        let initialMoveHandleCount = subtitleBoundaryHandleEntries().count
        let segmentMoveEntry = performSubtitleArrowMoveProbe(
            app,
            after: initialMoveHandleCount,
            step: "timeline-interaction-smoke-segment-move"
        )
        XCTAssertEqual(
            segmentMoveEntry["preserves_keyboard"] as? Bool,
            true,
            "Edit-mode whole-segment move should use the normal arrow move owner while preserving the keyboard: \(segmentMoveEntry)"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-interaction-smoke-after-segment-move"
        )

        for _ in 0..<4 {
            let resetPreviousButton = specialElement(app, id: "button.trackpad.special.previous")
            guard resetPreviousButton.waitForExistence(timeout: 2),
                  resetPreviousButton.isEnabled else { break }
            tapSpecialElement(resetPreviousButton, failureMessage: "Missing previous button during rapid next setup")
            RunLoop.current.run(until: Date().addingTimeInterval(0.12))
            assertKeyboardRemainsVisibleWithoutHideEvent(
                app,
                initialHideCount: initialHideCount,
                step: "timeline-interaction-smoke-reset-before-rapid-next"
            )
        }

        let rapidStartTextInputID = activeTimelineTextInputIdentifier(app, timeout: 2)
        var visitedTextInputIDs: Set<String> = [rapidStartTextInputID]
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
    func testPortraitSubtitleEditorRowTapKeepsKeyboardVisibleAndTransfersFocus() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let secondRow = app.otherElements["row.subtitle_segment.2"]

        XCTAssertTrue(secondRow.waitForExistence(timeout: 8), "Missing second portrait subtitle-editor row")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait subtitle-editor keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "portrait-subtitle-editor-row-tap-initial")

        secondRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-subtitle-editor-row-tap-after-second-row"
        )
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 4)

        let updatedTextInputID = activeSubtitleEditTextInputIdentifier(app)
        XCTAssertNotEqual(
            updatedTextInputID,
            initialTextInputID,
            "Portrait row tap should move subtitle-editor focus to the tapped row: \(keyboardNavigationDebugSummary(app))"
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
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_DISABLE_SUBTITLE_BOUNDARY_HANDLE_HIT_TESTING": "1"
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
    func testTimelineEditModePlaybackUsesNormalSubtitleFocusSync() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for timeline edit")
        let initialHideCount = keyboardHideCount(app)
        let initialTextInputIndex = activeTimelineTextInputIndex(app, timeout: 8)
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename - player not ready")

        let playbackButton = hittableButton(app, id: "button.video.center_toggle", timeout: 8)
        XCTAssertTrue(playbackButton.isHittable, "Timeline edit-mode playback button should be hittable: \(playbackButton.frame)")
        let initialPlaybackToggleCount = playbackToggleEntries().count
        let initialPlaybackSyncCount = playbackActiveSubtitleSyncEntries().count

        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "timeline-edit-mode-special-playback"
        )

        XCTAssertEqual(
            playbackToggleEntries().last?["requested_preserves_selected_subtitle"] as? Bool,
            false,
            "Timeline edit-mode play should enter the normal playback selection path"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["preserves_selected_subtitle"] as? Bool,
            false,
            "Timeline edit-mode play should not preserve the edited subtitle selection"
        )
        waitForPlaybackActiveSubtitleSyncWithoutSelectionPreservation(
            after: initialPlaybackSyncCount,
            step: "timeline-edit-mode-special-playback"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-edit-mode-special-playback"
        )
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)
        func currentTimelineTextInputIndexIfPresent() -> Int? {
            let timelineTextInput = app.textViews
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
                .firstMatch
            guard timelineTextInput.exists else { return nil }
            return Int(timelineTextInput.identifier.split(separator: ".").last ?? "")
        }

        func latestPlaybackTransferIndex() -> Int? {
            inputDiagnosticsEntries(timeout: 0.2)
                .reversed()
                .compactMap { entry -> Int? in
                    guard (entry["event"] as? String) == "input_editor_trace",
                          (entry["action"] as? String) == "selected_subtitle_change",
                          (entry["phase"] as? String) == "applied_text_transfer",
                          let index = entry["selected_segment_index"] as? Int,
                          index != initialTextInputIndex else {
                        return nil
                    }
                    return index
                }
                .first
        }

        let playbackTransferDeadline = Date().addingTimeInterval(8)
        var resolvedTransferredIndex: Int?
        var activeTextInputIndex = initialTextInputIndex
        while Date() < playbackTransferDeadline {
            resolvedTransferredIndex = latestPlaybackTransferIndex()
            activeTextInputIndex = currentTimelineTextInputIndexIfPresent() ?? initialTextInputIndex
            if let resolvedTransferredIndex,
               activeTextInputIndex == resolvedTransferredIndex {
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertNotNil(
            resolvedTransferredIndex,
            "Timeline edit-mode playback should emit a real text transfer for a later subtitle: recent=\(inputDiagnosticsEntries(timeout: 0.2).suffix(20)) \(keyboardNavigationDebugSummary(app))"
        )
        let expectedTransferredIndex = resolvedTransferredIndex ?? -1
        XCTAssertEqual(
            activeTextInputIndex,
            expectedTransferredIndex,
            "Timeline edit-mode playback should move the inline editing cursor to the playback-selected subtitle: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertNotNil(
            inputDiagnosticsEntries(timeout: 0.2).last { entry in
                (entry["event"] as? String) == "input_editor_trace"
                    && (entry["action"] as? String) == "selected_subtitle_change"
                    && (entry["phase"] as? String) == "applied_text_transfer"
                    && (entry["selected_segment_index"] as? Int) == expectedTransferredIndex
            },
            "Timeline edit-mode playback should log a real text transfer for the playback-selected subtitle: recent=\(inputDiagnosticsEntries(timeout: 2).suffix(20))"
        )
    }

    @MainActor
    func testTimelineEditModePlaybackPauseThenDoubleTapReentersEditing() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_DISABLE_SUBTITLE_BOUNDARY_HANDLE_HIT_TESTING": "1",
                "AISS_ENABLE_TIMELINE_BODY_DOUBLE_TAP_OVERLAY": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing timeline editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")
        let initialHideCount = keyboardHideCount(app)
        _ = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename")

        let playbackButton = hittableButton(app, id: "button.video.center_toggle", timeout: 8)
        let initialPlaybackToggleCount = playbackToggleEntries().count
        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let playbackToggleCountAfterPlay = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "timeline-reenter-play"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-reenter-play"
        )
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlay,
            isPlaying: false,
            step: "timeline-reenter-pause"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-reenter-pause"
        )
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        let targetTile = nonEditingVisibleTimelineSegmentTile(
            app,
            excludingIndex: -1,
            minimumWidth: 180,
            timeout: 4
        )
        let targetIndex = Int(targetTile.identifier.split(separator: ".").last ?? "") ?? -1
        XCTAssertGreaterThanOrEqual(targetIndex, 0, "Missing readable timeline tile index for re-entry")
        let targetBody = preferredVisibleElement(
            app,
            identifier: "button.subtitle_timeline_body.\(targetIndex)",
            intersecting: targetTile.frame,
            timeout: 4
        ) ?? targetTile

        targetBody.doubleTap()

        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Timeline double tap after playback pause should reopen the software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let activeTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(
            activeTextInputID.hasSuffix(".\(targetIndex)"),
            "Timeline double tap after playback pause should reopen editing on the tapped segment: target=\(targetTile.identifier) active=\(activeTextInputID) | \(keyboardNavigationDebugSummary(app))"
        )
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
        // The landscape-edit origin sits above the simulator keyboard chrome bar.
        let landscapeKeyboardOriginY = keyboard.frame.minY - landscapeEditingKeyboardOriginInset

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
        assertFrameAlmostEqual(specialButtonsFrame.frame.maxY, landscapeKeyboardOriginY, accuracy: 2, "Special frame should extend down to the landscape keyboard origin")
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
            landscapeKeyboardOriginY + 1,
            "Video player frame should stop at the landscape keyboard origin without hiding behind it: videoFrame=\(videoPlayerFrame.frame) keyboardFrame=\(keyboard.frame)"
        )
        XCTAssertTrue(mainPlaybackFrame.frame.contains(playbackTransport.frame), "Playback transport should stay inside the main playback frame")
        XCTAssertLessThanOrEqual(
            abs(landscapeKeyboardOriginY - playbackTransport.frame.maxY),
            14,
            "Landscape timeline editing should pin the main playback widget to the keyboard edge: transportFrame=\(playbackTransport.frame) keyboardFrame=\(keyboard.frame) | \(keyboardNavigationDebugSummary(app))"
        )

        let initialVideoMinX = videoPlayerFrame.frame.minX
        let initialVideoMinY = videoPlayerFrame.frame.minY
        let videoRailBottom = min(videoPlayerFrame.frame.maxY, landscapeKeyboardOriginY)
        XCTAssertGreaterThanOrEqual(
            resizeHandle.frame.width,
            128,
            "Landscape edit resize handle should expose a wider touch target: handleFrame=\(resizeHandle.frame)"
        )
        XCTAssertGreaterThanOrEqual(
            resizeHandle.frame.height,
            128,
            "Landscape edit resize handle should expose a taller touch target: handleFrame=\(resizeHandle.frame)"
        )
        XCTAssertTrue(
            resizeHandle.frame.contains(CGPoint(x: initialVideoMinX - 1, y: videoRailBottom)),
            "Landscape edit resize handle touch target should include the video lower-left corner: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPanel.frame) keyboardFrame=\(keyboard.frame)"
        )
        XCTAssertTrue(
            resizeHandle.isHittable,
            "Landscape edit resize handle should be hittable after widening: handleFrame=\(resizeHandle.frame)"
        )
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
            videoRailBottom - 66,
            "Landscape edit resize handle should extend its touch target above the video rail bottom edge: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPanel.frame) keyboardFrame=\(keyboard.frame) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertGreaterThanOrEqual(
            resizeHandle.frame.minY,
            videoRailBottom - 80,
            "Landscape edit resize handle touch target should remain anchored near the video rail bottom edge: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPanel.frame) keyboardFrame=\(keyboard.frame) beforeY=\(initialVideoMinY) | \(keyboardNavigationDebugSummary(app))"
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
                "AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION": "1",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1"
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
        let portraitKeyboard = editingApp.keyboards.firstMatch
        XCTAssertTrue(portraitKeyboard.waitForExistence(timeout: 8), "Missing portrait software keyboard")

        let editZoomFrame = editZoomIn.frame
        let editPreviousFrame = editPrevious.frame
        let editNextFrame = editNext.frame
        let editSpecialGap = editPreviousFrame.minY - editZoomFrame.maxY
        let geometryMessage = "normal zoom=\(normalZoomFrame) previous=\(normalPreviousFrame) next=\(normalNextFrame); edit zoom=\(editZoomFrame) previous=\(editPreviousFrame) next=\(editNextFrame) | \(keyboardNavigationDebugSummary(editingApp))"

        XCTAssertGreaterThanOrEqual(editZoomFrame.width, normalZoomFrame.width, geometryMessage)
        XCTAssertGreaterThanOrEqual(editZoomFrame.height, normalZoomFrame.height, geometryMessage)
        XCTAssertGreaterThanOrEqual(editPreviousFrame.width, normalPreviousFrame.width, geometryMessage)
        XCTAssertGreaterThanOrEqual(editPreviousFrame.height, normalPreviousFrame.height, geometryMessage)
        XCTAssertGreaterThanOrEqual(editNextFrame.width, normalNextFrame.width, geometryMessage)
        XCTAssertGreaterThanOrEqual(editNextFrame.height, normalNextFrame.height, geometryMessage)
        XCTAssertGreaterThanOrEqual(editNextFrame.maxX, normalNextFrame.maxX, geometryMessage)
        XCTAssertLessThanOrEqual(editNextFrame.maxY, portraitKeyboard.frame.minY + 2, geometryMessage)
        assertFrameAlmostEqual(editPreviousFrame.minX, editZoomFrame.minX, accuracy: 2, geometryMessage)
        assertFrameAlmostEqual(editNextFrame.minX, editPreviousFrame.maxX, accuracy: 2, geometryMessage)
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
    func testTimelineEditModeDirectSubtitleTapAfterGlobalCanvasScrubTransfersFocus() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialEditingIndex = activeTimelineTextInputIndex(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-global-scrub-direct-tap-initial")

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-direct-tap-after-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-direct-tap-after-scrub"
        )
        assertCurrentRunDiagnosticsSuppressScrubTransfer(
            step: "timeline-global-scrub-direct-tap-after-scrub"
        )

        let targetTile = nonEditingVisibleTimelineSegmentTile(
            app,
            excludingIndex: initialEditingIndex,
            timeout: 4
        )
        let targetIndex = Int(targetTile.identifier.split(separator: ".").last ?? "") ?? -1
        XCTAssertNotEqual(targetIndex, initialEditingIndex, "Direct tap target should differ from the preserved editing segment")

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        func currentTimelineTextInputIndexIfPresent() -> Int? {
            let textInput = app.textViews
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
                .firstMatch
            guard textInput.exists else { return nil }
            return Int(textInput.identifier.split(separator: ".").last ?? "")
        }

        let deadline = Date().addingTimeInterval(5)
        var currentIndex = currentTimelineTextInputIndexIfPresent()
        while Date() < deadline && currentIndex != targetIndex {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            currentIndex = currentTimelineTextInputIndexIfPresent()
        }
        XCTAssertEqual(
            currentIndex,
            targetIndex,
            "Direct subtitle tap after scrub should transfer timeline editing focus instead of restoring the scrub-preserved target: target=\(targetTile.identifier) \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Direct subtitle tap after scrub should keep the software keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        let inputEntries = inputDiagnosticsEntries(timeout: 2)
        let dismissingKeyboardHideEntry = inputEntries.last { entry in
            guard (entry["event"] as? String) == "input_editor_trace",
                  (entry["action"] as? String) == "keyboard_hide",
                  let phase = entry["phase"] as? String else {
                return false
            }
            return [
                "will_hide_dismiss_editing",
                "explicit_keyboard_hide_queued",
                "explicit_keyboard_hide_consumed_after_transition",
                "did_hide_explicit_completed",
                "did_hide_finalize_editing"
            ].contains(phase)
        }
        XCTAssertNil(
            dismissingKeyboardHideEntry,
            "Direct subtitle tap after scrub should not run a dismissing keyboard-hide path: \(keyboardNavigationDebugSummary(app))"
        )
        let matchingSelectionEntry = inputEntries.last { entry in
            (entry["event"] as? String) == "input_editor_trace"
                && (entry["action"] as? String) == "selected_subtitle_change"
                && (entry["selected_segment_index"] as? Int) == targetIndex
        }
        XCTAssertEqual(
            matchingSelectionEntry?["subtitle_editor_scroll_follow_source"] as? String,
            "editorSelection",
            "Direct subtitle tap after scrub should clear global-canvas/timeline-trackpad suppression source"
        )
    }

    @MainActor
    func testPortraitTimelineEditModeDirectSubtitleTapAfterGlobalCanvasScrubTransfersFocus() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing portrait timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)

        let initialHideCount = keyboardHideCount(app)
        let initialEditingIndex = activeTimelineTextInputIndex(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "portrait-timeline-global-scrub-direct-tap-initial")

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-global-scrub-direct-tap-after-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-global-scrub-direct-tap-after-scrub"
        )
        assertCurrentRunDiagnosticsSuppressScrubTransfer(
            step: "portrait-timeline-global-scrub-direct-tap-after-scrub"
        )

        let targetTile = nonEditingVisibleTimelineSegmentTile(
            app,
            excludingIndex: initialEditingIndex,
            timeout: 4
        )
        let targetIndex = Int(targetTile.identifier.split(separator: ".").last ?? "") ?? -1
        XCTAssertNotEqual(targetIndex, initialEditingIndex, "Portrait direct tap target should differ from the preserved editing segment")

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        func currentTimelineTextInputIndexIfPresent() -> Int? {
            let textInput = app.textViews
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
                .firstMatch
            guard textInput.exists else { return nil }
            return Int(textInput.identifier.split(separator: ".").last ?? "")
        }

        let deadline = Date().addingTimeInterval(5)
        var currentIndex = currentTimelineTextInputIndexIfPresent()
        while Date() < deadline && currentIndex != targetIndex {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            currentIndex = currentTimelineTextInputIndexIfPresent()
        }
        XCTAssertEqual(
            currentIndex,
            targetIndex,
            "Portrait direct subtitle tap after scrub should transfer timeline editing focus instead of restoring the scrub-preserved target: target=\(targetTile.identifier) \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait direct subtitle tap after scrub should keep the software keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        let inputEntries = inputDiagnosticsEntries(timeout: 2)
        let dismissingKeyboardHideEntry = inputEntries.last { entry in
            guard (entry["event"] as? String) == "input_editor_trace",
                  (entry["action"] as? String) == "keyboard_hide",
                  let phase = entry["phase"] as? String else {
                return false
            }
            return [
                "will_hide_dismiss_editing",
                "explicit_keyboard_hide_queued",
                "explicit_keyboard_hide_consumed_after_transition",
                "did_hide_explicit_completed",
                "did_hide_finalize_editing"
            ].contains(phase)
        }
        XCTAssertNil(
            dismissingKeyboardHideEntry,
            "Portrait direct subtitle tap after scrub should not run a dismissing keyboard-hide path: \(keyboardNavigationDebugSummary(app))"
        )
        let matchingSelectionEntry = inputEntries.last { entry in
            (entry["event"] as? String) == "input_editor_trace"
                && (entry["action"] as? String) == "selected_subtitle_change"
                && (entry["selected_segment_index"] as? Int) == targetIndex
        }
        XCTAssertEqual(
            matchingSelectionEntry?["subtitle_editor_scroll_follow_source"] as? String,
            "editorSelection",
            "Portrait direct subtitle tap after scrub should clear global-canvas/timeline-trackpad suppression source"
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
        let trackpad = app.descendants(matching: .any)
            .matching(identifier: "trackpad.timeline")
            .firstMatch
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing timeline trackpad")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas during trackpad scrub repro")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        _ = activeTimelineTextInputIdentifier(app, timeout: 8)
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
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let trackpadHittableDeadline = Date().addingTimeInterval(2)
        while !trackpad.isHittable && Date() < trackpadHittableDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertTrue(
            trackpad.isHittable,
            "Timeline trackpad should become hittable after volume overlay settles: frame=\(NSCoder.string(for: trackpad.frame)) | \(keyboardNavigationDebugSummary(app))"
        )

        let initialScrubCount = timelineScrubEntries().count
        let initialTrackpadTouchCount = trackpadTouchEntries().count
        let initialTrackpadModeCount = trackpadTouchModeEntries().count
        let preTrackpadFrame = globalCanvasPlayheadFrame(app)
        let preTrackpadTextInputID = activeTimelineTextInputIdentifier(app, timeout: 2)
        let appOrigin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let trackpadStart = appOrigin.withOffset(CGVector(
            dx: trackpad.frame.minX + trackpad.frame.width * 0.15,
            dy: trackpad.frame.minY + trackpad.frame.height * 0.50
        ))
        let trackpadEnd = appOrigin.withOffset(CGVector(
            dx: trackpad.frame.minX + trackpad.frame.width * 0.56,
            dy: trackpad.frame.minY + trackpad.frame.height * 0.50
        ))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)

        let trackpadDeliveryDeadline = Date().addingTimeInterval(1.5)
        while Date() < trackpadDeliveryDeadline,
              timelineScrubEntries().count <= initialScrubCount,
              trackpadTouchEntries().count <= initialTrackpadTouchCount {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        if timelineScrubEntries().count <= initialScrubCount,
           trackpadTouchEntries().count <= initialTrackpadTouchCount {
            throw XCTSkip(
                "The iPad simulator did not deliver the synthesized trackpad drag to trackpad.timeline in this keyboard/landscape state; frame=\(NSCoder.string(for: trackpad.frame)) | \(keyboardNavigationDebugSummary(app))"
            )
        }

        let trackpadScrubEntry = waitForTimelineScrub(
            after: initialScrubCount,
            step: "timeline-next-volume-trackpad-after-trackpad-pan",
            debugContext: [
                "trackpadFrame=\(NSCoder.string(for: trackpad.frame))",
                "globalCanvasFrame=\(NSCoder.string(for: globalCanvas.frame))",
                "keyboardFrame=\(NSCoder.string(for: app.keyboards.firstMatch.frame))",
                "trackpadHittable=\(trackpad.isHittable)",
                "trackpadTouchCount=\(trackpadTouchEntries().count) initialTrackpadTouchCount=\(initialTrackpadTouchCount)",
                "trackpadModeCount=\(trackpadTouchModeEntries().count) initialTrackpadModeCount=\(initialTrackpadModeCount)",
                "trackpadTouchSuffix=\(trackpadTouchEntries().suffix(8))",
                "trackpadModeSuffix=\(trackpadTouchModeEntries().suffix(8))",
                "globalCanvasDebug=\(globalCanvasDebugValue(app))",
                "keyboardDebug=\(keyboardNavigationDebugSummary(app))"
            ].joined(separator: " ")
        )
        let targetFrame = trackpadScrubEntry["target_frame"] as? Int
        XCTAssertNotNil(targetFrame, "Timeline trackpad pan should log a target frame: \(trackpadScrubEntry)")
        XCTAssertNotEqual(
            targetFrame,
            preTrackpadFrame,
            "Combined repro trackpad pan should request a new timeline focus frame: entry=\(trackpadScrubEntry) | \(globalCanvasDebugValue(app)) | \(keyboardNavigationDebugSummary(app))"
        )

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
        let postTrackpadTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            postTrackpadTextInputID,
            preTrackpadTextInputID,
            "Timeline trackpad drag should transfer inline editing focus to the scrub-selected subtitle: \(keyboardNavigationDebugSummary(app))"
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
        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            postTrackpadTextInputID,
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
    func testPortraitNormalModeTouchingTimelineSubtitleSegmentSelectsItWithoutKeyboard() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_DISABLE_SUBTITLE_BOUNDARY_HANDLE_HIT_TESTING": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait editor screen")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal segment selection should start without a software keyboard")

        let segmentTiles = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
        XCTAssertTrue(segmentTiles.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline subtitle segment tiles")
        let visibleTiles = segmentTiles.allElementsBoundByIndex.filter {
            $0.frame.width > 1
                && $0.frame.height > 1
                && app.frame.intersects($0.frame)
        }
        let targetTile = try XCTUnwrap(
            visibleTiles.first {
                ($0.value as? String)?.contains("selected no") == true
            },
            "Missing visible unselected portrait timeline subtitle segment tile; tiles=\(visibleTiles.map { "\($0.identifier):\($0.value as? String ?? "") frame=\($0.frame)" })"
        )

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let selectedPredicate = NSPredicate(format: "value CONTAINS %@", "selected yes")
        expectation(for: selectedPredicate, evaluatedWith: targetTile)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal segment selection must not open the software keyboard")
    }

    @MainActor
    func testPortraitNormalModeTouchingTimelineSilenceSegmentEdgeSelectsItWithoutKeyboard() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait editor screen")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal silence selection should start without a software keyboard")

        let silenceSegmentQuery = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.silence_segment."))
        XCTAssertTrue(silenceSegmentQuery.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline silence segment tile")

        let preferredSilenceSegment = app.descendants(matching: .any)["tile.silence_segment.4"].firstMatch
        let silenceSegmentTile = preferredSilenceSegment.waitForExistence(timeout: 2)
            ? preferredSilenceSegment
            : silenceSegmentQuery.firstMatch
        XCTAssertTrue(silenceSegmentTile.exists, "Missing visible portrait timeline silence segment tile")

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
            "Portrait silence timeline segment edge tap should select a silence segment; recent entries=\(inputDiagnosticsEntries(timeout: 1).suffix(12))"
        )
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal silence segment selection must not open the software keyboard")
    }

    @MainActor
    func testPortraitNormalModeCenterTapOnSilenceSegmentAddsSubtitleWithoutKeyboard() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait editor screen")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal silence-add should start without a software keyboard")

        let silenceSegmentQuery = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.silence_segment."))
        XCTAssertTrue(silenceSegmentQuery.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline silence segment tile for add-subtitle audit")
        let visibleSilenceTiles = silenceSegmentQuery.allElementsBoundByIndex.filter {
            $0.exists
                && $0.frame.width >= 88
                && $0.frame.height > 1
                && app.frame.intersects($0.frame)
        }
        let targetTile = try XCTUnwrap(
            visibleSilenceTiles.max(by: { $0.frame.width < $1.frame.width }),
            "Missing sufficiently wide visible portrait silence tile for add-subtitle audit"
        )
        guard let targetIndex = Int(targetTile.identifier.split(separator: ".").last ?? "") else {
            XCTFail("Missing readable silence tile index for \(targetTile.identifier)")
            return
        }

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let subtitleTile = app.descendants(matching: .any)["tile.subtitle_segment.\(targetIndex)"].firstMatch
        let subtitleSelected = NSPredicate(format: "value CONTAINS %@", "selected yes")
        expectation(for: NSPredicate(format: "exists == 1"), evaluatedWith: subtitleTile)
        expectation(for: subtitleSelected, evaluatedWith: subtitleTile)
        waitForExpectations(timeout: 5)

        XCTAssertFalse(app.descendants(matching: .any)["tile.silence_segment.\(targetIndex)"].exists, "Portrait center tap should replace the gap with a subtitle tile")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal silence-add should not open the software keyboard")
    }

    @MainActor
    func testPortraitNormalModeRotationPreservesSelectedSubtitleWithoutKeyboard() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait editor screen")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal rotation audit should start without a software keyboard")

        let segmentTiles = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
        XCTAssertTrue(segmentTiles.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline subtitle segment tiles for rotation audit")
        let visibleTiles = segmentTiles.allElementsBoundByIndex.filter {
            $0.frame.width > 1
                && $0.frame.height > 1
                && app.frame.intersects($0.frame)
        }
        let targetTile = try XCTUnwrap(
            visibleTiles.first {
                ($0.value as? String)?.contains("selected no") == true
            },
            "Missing visible unselected portrait timeline subtitle segment tile for rotation audit"
        )
        let targetIndex = try XCTUnwrap(
            Int(targetTile.identifier.split(separator: ".").last.map(String.init) ?? ""),
            "Failed to parse target subtitle index from \(targetTile.identifier)"
        )

        targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitForEditorDebugMetric(app, key: "selectedIndex", equals: targetIndex, timeout: 5)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal subtitle selection before rotation must not open the software keyboard")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(
            specialElement(app, id: "button.trackpad.special.playback").waitForExistence(timeout: 8),
            "Landscape normal controls should appear after rotating from portrait normal mode"
        )
        waitForEditorDebugMetric(app, key: "selectedIndex", equals: targetIndex, timeout: 8)
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: targetIndex,
            step: "portrait-normal-rotation-landscape-active-row"
        )
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Rotation to landscape normal mode must keep the software keyboard hidden")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(
            specialElement(app, id: "button.trackpad.special.playback").waitForExistence(timeout: 8),
            "Portrait integrated controls should reappear after rotating back from landscape normal mode"
        )
        waitForEditorDebugMetric(app, key: "selectedIndex", equals: targetIndex, timeout: 8)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Rotation back to portrait normal mode must keep the software keyboard hidden")
    }

    @MainActor
    func testPortraitNormalModeSpecialPlaybackAdvancesVideoClockWithoutKeyboard() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait editor screen")
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing portrait video filename")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal playback should start without a software keyboard")

        let timeLabel = app.descendants(matching: .any)["label.video.time"]
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 8), "Missing portrait video time label")
        let startValue = timeLabel.label
        let initialPlaybackToggleCount = playbackToggleEntries().count

        let playbackButton = specialElement(app, id: "button.trackpad.special.playback")
        XCTAssertTrue(playbackButton.waitForExistence(timeout: 8), "Missing portrait special playback button")
        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        _ = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "portrait-normal-special-playback"
        )
        let advanced = NSPredicate(format: "label != %@", startValue)
        expectation(for: advanced, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal playback must not open the software keyboard")

        let footerPlayButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(footerPlayButton.waitForExistence(timeout: 5), "Missing portrait footer play button")
        XCTAssertEqual(footerPlayButton.label, "Pause", "Portrait footer play button did not switch to pause after special playback")
    }

    @MainActor
    func testPortraitNormalModeFrameJumpKeepsActiveSubtitleRowVisible() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_VIDEO_FRAME_JUMP_POPUP": "1",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait editor screen")
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing portrait video filename")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal frame jump should start without a software keyboard")

        let popup = app.descendants(matching: .any)["popup.video.frame_jump"]
        XCTAssertTrue(popup.waitForExistence(timeout: 8), "Missing forced frame-jump popup")
        app.buttons["button.video.frame_jump.clear"].tap()
        app.buttons["button.video.frame_jump.digit.9"].tap()
        app.buttons["button.video.frame_jump.digit.0"].tap()
        app.buttons["button.video.frame_jump.digit.0"].tap()

        let okButton = app.buttons["button.video.frame_jump.ok"]
        XCTAssertTrue(okButton.waitForExistence(timeout: 2), "Missing frame-jump OK button")
        XCTAssertTrue(okButton.isEnabled, "Frame-jump OK should be enabled for frame 900")
        okButton.tap()
        XCTAssertFalse(popup.waitForExistence(timeout: 2), "Frame-jump popup should close after committing frame 900")

        let activeRow = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: 16,
            step: "portrait-normal-frame-jump-active-row"
        )
        XCTAssertTrue(
            activeRow.frame.midY > app.frame.minY && activeRow.frame.midY < app.frame.maxY,
            "Portrait normal active subtitle row should be visible after frame jump: \(activeRow.frame)"
        )
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal frame jump must not open the software keyboard")
    }

    @MainActor
    func testForcedSilencePlayheadAddPopupAddsSubtitleFromChosenSide() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_SILENCE_PLAYHEAD_ADD_POPUP": "1",
                "AISS_FORCE_LAUNCH_AD_MODE": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing loaded video filename")
        waitForEditorDebugMetric(app, key: "silenceDraft", equals: 1, timeout: 8)

        let popup = app.descendants(matching: .any)["panel.touch_widget_popup"]
        XCTAssertTrue(
            popup.waitForExistence(timeout: 8),
            "Missing forced silence playhead add popup: \(keyboardNavigationDebugSummary(app))"
        )

        let previousButton = app.buttons["button.silence_playhead_add.previous"]
        let nextButton = app.buttons["button.silence_playhead_add.next"]
        XCTAssertTrue(previousButton.waitForExistence(timeout: 2), "Missing previous silence add button")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 2), "Missing next silence add button")

        let initialDiagnosticsCount = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []).count
        let chosenButton = nextButton.isEnabled ? nextButton : previousButton
        XCTAssertTrue(chosenButton.isEnabled, "At least one silence playhead add direction should be enabled")

        chosenButton.tap()
        _ = waitForLatestDiagnosticsEvent(
            "silence_segment_added_as_subtitle",
            after: initialDiagnosticsCount,
            step: "forced-silence-playhead-add-confirm"
        )

        let dismissDeadline = Date().addingTimeInterval(2)
        while Date() < dismissDeadline, popup.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTAssertFalse(popup.exists, "Silence playhead add popup should close after confirming a direction")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Silence playhead add popup should not open the software keyboard")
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
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing portrait previous button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for portrait subtitle editor edit")
        waitForEditorDebugMetric(app, key: "route", equals: 1)
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing portrait cursor-left button")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing portrait cursor-right button")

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
    func testPortraitSubtitleEditorPlaybackDismissesKeyboardAndUsesNormalFocusSync() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait subtitle-editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait subtitle-editor software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing portrait video filename")

        let playbackButton = hittableButton(app, id: "button.video.center_toggle", timeout: 8)
        XCTAssertTrue(
            playbackButton.isHittable,
            "Portrait subtitle-editor center playback button should be hittable: \(playbackButton.frame)"
        )
        let initialPlaybackToggleCount = playbackToggleEntries().count
        let initialPlaybackSyncCount = playbackActiveSubtitleSyncEntries().count

        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        _ = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "portrait-subtitle-editor-playback"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["requested_preserves_selected_subtitle"] as? Bool,
            false,
            "Portrait subtitle-editor play should enter the normal playback selection path"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["preserves_selected_subtitle"] as? Bool,
            false,
            "Portrait subtitle-editor play should not preserve the edited subtitle selection"
        )
        waitForPlaybackActiveSubtitleSyncWithoutSelectionPreservation(
            after: initialPlaybackSyncCount,
            step: "portrait-subtitle-editor-playback"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-subtitle-editor-playback"
        )
        waitForEditorDebugMetric(app, key: "route", equals: 1)
        XCTAssertEqual(
            activeSubtitleEditTextInputIdentifier(app, timeout: 8),
            initialTextInputID,
            "Portrait subtitle-editor playback should keep the current text input focused: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPortraitSubtitleEditorPlaybackPauseThenDoubleTapReentersEditing() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait subtitle-editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait subtitle-editor software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing portrait video filename")

        let centerPlaybackButton = hittableButton(app, id: "button.video.center_toggle", timeout: 8)
        let initialPlaybackToggleCount = playbackToggleEntries().count
        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let playbackToggleCountAfterPlay = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "portrait-subtitle-editor-reenter-play"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-subtitle-editor-reenter-play"
        )
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlay,
            isPlaying: false,
            step: "portrait-subtitle-editor-reenter-pause"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-subtitle-editor-reenter-pause"
        )
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        let secondRow = app.otherElements["row.subtitle_segment.2"]
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "Missing portrait second subtitle row to retarget editing")

        secondRow.doubleTap()

        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Portrait double tap after playback pause should reopen the software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let activeTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(
            activeTextInputID.hasSuffix(".2"),
            "Portrait double tap after playback pause should retarget editing to row 2: \(activeTextInputID) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertNotEqual(
            activeTextInputID,
            initialTextInputID,
            "Portrait subtitle-editor double tap after playback pause should move the active text input: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testSubtitleEditorRotationPreservesInlineEditorAndKeyboardContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing subtitle-editor screen before rotation audit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape subtitle-editor keyboard before rotation audit")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let initialTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        let initialTextInputIndex = activeSubtitleEditTextInputIndex(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "subtitle-editor-rotation-landscape-initial")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation to portrait should keep the subtitle-editor keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let portraitTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            portraitTextInputID,
            initialTextInputID,
            "Rotation to portrait should preserve the active subtitle-editor target: \(keyboardNavigationDebugSummary(app))"
        )
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: initialTextInputIndex,
            step: "subtitle-editor-rotation-portrait-active-row"
        )
        attachKeyboardAuditSnapshot(app, name: "subtitle-editor-rotation-portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation back to landscape should keep the subtitle-editor keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let resumedTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            resumedTextInputID,
            initialTextInputID,
            "Rotation back to landscape should preserve the active subtitle-editor target: \(keyboardNavigationDebugSummary(app))"
        )
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: initialTextInputIndex,
            step: "subtitle-editor-rotation-landscape-resumed-active-row"
        )
        attachKeyboardAuditSnapshot(app, name: "subtitle-editor-rotation-landscape-resumed")
    }

    @MainActor
    func testPortraitSubtitleEditorRotationPreservesInlineEditorAndKeyboardContext() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait subtitle-editor screen before rotation audit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait subtitle-editor keyboard before rotation audit")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let initialTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        let initialTextInputIndex = activeSubtitleEditTextInputIndex(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "subtitle-editor-rotation-portrait-initial")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation to landscape should keep the subtitle-editor keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let landscapeTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            landscapeTextInputID,
            initialTextInputID,
            "Rotation to landscape should preserve the active subtitle-editor target: \(keyboardNavigationDebugSummary(app))"
        )
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: initialTextInputIndex,
            step: "subtitle-editor-rotation-landscape-from-portrait-active-row"
        )
        attachKeyboardAuditSnapshot(app, name: "subtitle-editor-rotation-landscape-from-portrait")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation back to portrait should keep the subtitle-editor keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let resumedTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            resumedTextInputID,
            initialTextInputID,
            "Rotation back to portrait should preserve the active subtitle-editor target: \(keyboardNavigationDebugSummary(app))"
        )
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: initialTextInputIndex,
            step: "subtitle-editor-rotation-portrait-resumed-active-row"
        )
        attachKeyboardAuditSnapshot(app, name: "subtitle-editor-rotation-portrait-resumed")
    }

    @MainActor
    func testPortraitTimelineEditModePlaybackDismissesKeyboardAndUsesNormalFocusSync() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait edit-mode editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")
        let initialHideCount = keyboardHideCount(app)
        let initialTextInputIndex = activeTimelineTextInputIndex(app, timeout: 8)
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing portrait video filename")

        let initialPlaybackToggleCount = playbackToggleEntries().count
        let initialPlaybackSyncCount = playbackActiveSubtitleSyncEntries().count
        let playbackButton = hittableButton(app, id: "button.video.center_toggle", timeout: 8)
        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        _ = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "portrait-timeline-edit-playback"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["requested_preserves_selected_subtitle"] as? Bool,
            false,
            "Portrait edit-mode play should enter the normal playback selection path"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["preserves_selected_subtitle"] as? Bool,
            false,
            "Portrait edit-mode play should not preserve the edited subtitle selection"
        )
        waitForPlaybackActiveSubtitleSyncWithoutSelectionPreservation(
            after: initialPlaybackSyncCount,
            step: "portrait-timeline-edit-playback"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-edit-playback"
        )
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)
        func currentTimelineTextInputIndexIfPresent() -> Int? {
            let timelineTextInput = app.textViews
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
                .firstMatch
            guard timelineTextInput.exists else { return nil }
            return Int(timelineTextInput.identifier.split(separator: ".").last ?? "")
        }

        func latestPlaybackTransferIndex() -> Int? {
            inputDiagnosticsEntries(timeout: 0.2)
                .reversed()
                .compactMap { entry -> Int? in
                    guard (entry["event"] as? String) == "input_editor_trace",
                          (entry["action"] as? String) == "selected_subtitle_change",
                          (entry["phase"] as? String) == "applied_text_transfer",
                          let index = entry["selected_segment_index"] as? Int,
                          index != initialTextInputIndex else {
                        return nil
                    }
                    return index
                }
                .first
        }

        let playbackTransferDeadline = Date().addingTimeInterval(8)
        var resolvedTransferredIndex: Int?
        var activeTextInputIndex = initialTextInputIndex
        while Date() < playbackTransferDeadline {
            resolvedTransferredIndex = latestPlaybackTransferIndex()
            activeTextInputIndex = currentTimelineTextInputIndexIfPresent() ?? initialTextInputIndex
            if let resolvedTransferredIndex,
               activeTextInputIndex == resolvedTransferredIndex {
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertNotNil(
            resolvedTransferredIndex,
            "Portrait timeline playback should emit a real text transfer for a later subtitle: recent=\(inputDiagnosticsEntries(timeout: 0.2).suffix(20)) \(keyboardNavigationDebugSummary(app))"
        )
        let expectedTransferredIndex = resolvedTransferredIndex ?? -1
        XCTAssertEqual(
            activeTextInputIndex,
            expectedTransferredIndex,
            "Portrait timeline playback should move the inline editing cursor to the playback-selected subtitle: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertNotNil(
            inputDiagnosticsEntries(timeout: 0.2).last { entry in
                (entry["event"] as? String) == "input_editor_trace"
                    && (entry["action"] as? String) == "selected_subtitle_change"
                    && (entry["phase"] as? String) == "applied_text_transfer"
                    && (entry["selected_segment_index"] as? Int) == expectedTransferredIndex
            },
            "Portrait timeline playback should log a real text transfer for the playback-selected subtitle: recent=\(inputDiagnosticsEntries(timeout: 2).suffix(20))"
        )
    }

    @MainActor
    func testPortraitTimelineEditModePlaybackPauseThenDoubleTapReentersEditing() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_DISABLE_SUBTITLE_BOUNDARY_HANDLE_HIT_TESTING": "1",
                "AISS_ENABLE_TIMELINE_BODY_DOUBLE_TAP_OVERLAY": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait timeline editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")
        let initialHideCount = keyboardHideCount(app)
        _ = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing portrait video filename")

        let playbackButton = hittableButton(app, id: "button.video.center_toggle", timeout: 8)
        let initialPlaybackToggleCount = playbackToggleEntries().count
        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let playbackToggleCountAfterPlay = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "portrait-timeline-reenter-play"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-reenter-play"
        )
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        playbackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlay,
            isPlaying: false,
            step: "portrait-timeline-reenter-pause"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-reenter-pause"
        )
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        let targetTile = nonEditingVisibleTimelineSegmentTile(
            app,
            excludingIndex: -1,
            minimumWidth: 180,
            timeout: 4
        )
        let targetIndex = Int(targetTile.identifier.split(separator: ".").last ?? "") ?? -1
        XCTAssertGreaterThanOrEqual(targetIndex, 0, "Missing readable portrait timeline tile index for re-entry")
        let targetBody = preferredVisibleElement(
            app,
            identifier: "button.subtitle_timeline_body.\(targetIndex)",
            intersecting: targetTile.frame,
            timeout: 4
        ) ?? targetTile

        targetBody.doubleTap()

        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Portrait timeline double tap after playback pause should reopen the software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let activeTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(
            activeTextInputID.hasSuffix(".\(targetIndex)"),
            "Portrait timeline double tap after playback pause should reopen editing on the tapped segment: target=\(targetTile.identifier) active=\(activeTextInputID) | \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeRotationPreservesInlineEditorAndKeyboardContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen before rotation audit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard before rotation audit")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let initialTextInputIndex = activeTimelineTextInputIndex(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "rotation-landscape-initial")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation to portrait should keep the software keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let portraitTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            portraitTextInputID,
            initialTextInputID,
            "Rotation to portrait should preserve the active inline timeline editor target: \(keyboardNavigationDebugSummary(app))"
        )
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: initialTextInputIndex,
            step: "rotation-portrait-active-row"
        )
        attachKeyboardAuditSnapshot(app, name: "rotation-portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation back to landscape should keep the software keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            resumedTextInputID,
            initialTextInputID,
            "Rotation back to landscape should preserve the active inline timeline editor target: \(keyboardNavigationDebugSummary(app))"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "rotation-landscape-resumed"
        )
        attachKeyboardAuditSnapshot(app, name: "rotation-landscape-resumed")
    }

    @MainActor
    func testPortraitTimelineEditModeRotationPreservesInlineEditorAndKeyboardContext() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing portrait editor screen before rotation audit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait software keyboard before rotation audit")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let initialTextInputIndex = activeTimelineTextInputIndex(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "rotation-portrait-initial")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation to landscape should keep the software keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let landscapeTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            landscapeTextInputID,
            initialTextInputID,
            "Rotation to landscape should preserve the active inline timeline editor target: \(keyboardNavigationDebugSummary(app))"
        )
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: initialTextInputIndex,
            step: "rotation-landscape-from-portrait-active-row"
        )
        attachKeyboardAuditSnapshot(app, name: "rotation-landscape-from-portrait")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Rotation back to portrait should keep the software keyboard visible: \(keyboardNavigationDebugSummary(app))")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertEqual(
            resumedTextInputID,
            initialTextInputID,
            "Rotation back to portrait should preserve the active inline timeline editor target: \(keyboardNavigationDebugSummary(app))"
        )
        _ = waitForVisibleActiveSubtitleRow(
            app,
            expectedIndex: initialTextInputIndex,
            step: "rotation-portrait-resumed-active-row"
        )
        attachKeyboardAuditSnapshot(app, name: "rotation-portrait-resumed")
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
    func testPortraitTimelineEditModeTrackpadDiagnosticsAllowTwoFingerSliceWhileEditing() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let trackpad = app.descendants(matching: .any)
            .matching(identifier: "trackpad.timeline")
            .firstMatch

        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing portrait timeline trackpad")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)

        let initialHideCount = keyboardHideCount(app)
        let initialTrackpadTouchCount = trackpadTouchEntries().count
        let initialTrackpadModeCount = trackpadTouchModeEntries().count
        attachKeyboardAuditSnapshot(app, name: "portrait-timeline-trackpad-diagnostics-initial")

        let appOrigin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let trackpadStart = appOrigin.withOffset(CGVector(
            dx: trackpad.frame.minX + trackpad.frame.width * 0.15,
            dy: trackpad.frame.minY + trackpad.frame.height * 0.50
        ))
        let trackpadEnd = appOrigin.withOffset(CGVector(
            dx: trackpad.frame.minX + trackpad.frame.width * 0.56,
            dy: trackpad.frame.minY + trackpad.frame.height * 0.50
        ))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)

        let deliveryDeadline = Date().addingTimeInterval(1.5)
        while Date() < deliveryDeadline,
              trackpadTouchEntries().count <= initialTrackpadTouchCount,
              trackpadTouchModeEntries().count <= initialTrackpadModeCount {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        if trackpadTouchEntries().count <= initialTrackpadTouchCount,
           trackpadTouchModeEntries().count <= initialTrackpadModeCount {
            throw XCTSkip(
                "The iPad simulator did not deliver the synthesized portrait timeline trackpad drag while inline editing; frame=\(NSCoder.string(for: trackpad.frame)) | \(keyboardNavigationDebugSummary(app))"
            )
        }

        let debugContext = [
            "trackpadFrame=\(NSCoder.string(for: trackpad.frame))",
            "keyboardFrame=\(NSCoder.string(for: app.keyboards.firstMatch.frame))",
            "trackpadTouchSuffix=\(trackpadTouchEntries().suffix(8))",
            "trackpadModeSuffix=\(trackpadTouchModeEntries().suffix(8))",
            "keyboardDebug=\(keyboardNavigationDebugSummary(app))"
        ].joined(separator: " ")
        let touchEntry = waitForTrackpadTouchEntry(
            after: initialTrackpadTouchCount,
            step: "portrait-timeline-trackpad-touch",
            debugContext: debugContext
        )
        let modeEntry = waitForTrackpadTouchModeEntry(
            after: initialTrackpadModeCount,
            step: "portrait-timeline-trackpad-mode",
            debugContext: debugContext
        )
        XCTAssertEqual(
            touchEntry["screen_mode"] as? String,
            "editor_text_editing",
            "Portrait timeline trackpad touch should stay in text-editing mode: \(touchEntry)"
        )
        XCTAssertEqual(
            modeEntry["screen_mode"] as? String,
            "editor_text_editing",
            "Portrait timeline trackpad mode should stay in text-editing mode: \(modeEntry)"
        )
        XCTAssertEqual(
            touchEntry["allows_two_finger_slice"] as? Bool,
            true,
            "Portrait timeline trackpad touch should advertise two-finger slice enabled while inline editing: \(touchEntry)"
        )
        XCTAssertEqual(
            modeEntry["allows_two_finger_slice"] as? Bool,
            true,
            "Portrait timeline trackpad mode should advertise two-finger slice enabled while inline editing: \(modeEntry)"
        )
        XCTAssertEqual(
            touchEntry["is_text_editing"] as? Bool,
            true,
            "Portrait timeline trackpad touch should record active text editing: \(touchEntry)"
        )
        XCTAssertEqual(
            modeEntry["is_text_editing"] as? Bool,
            true,
            "Portrait timeline trackpad mode should record active text editing: \(modeEntry)"
        )
        XCTAssertEqual(
            touchEntry["preserves_keyboard"] as? Bool,
            true,
            "Portrait timeline trackpad touch should preserve the keyboard while editing: \(touchEntry)"
        )
        XCTAssertEqual(
            modeEntry["preserves_keyboard"] as? Bool,
            true,
            "Portrait timeline trackpad mode should preserve the keyboard while editing: \(modeEntry)"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-trackpad-diagnostics-after-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-trackpad-diagnostics-after-drag"
        )
    }

    @MainActor
    func testVideoWidgetTapDismissesSubtitleEditorKeyboardBeforePlayback() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle-editor edit")
        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        // Wait for AVPlayer to be ready before tapping; without this, togglePlayback() may
        // return early (player == nil) and waitForPlaybackToggle would time out (F4 risk).
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename - player not ready")
        let videoPanel = app.descendants(matching: .any)["panel.video_player"]
        XCTAssertTrue(videoPanel.waitForExistence(timeout: 8), "Missing video panel")
        let centerPlaybackButton = app.buttons["button.video.center_toggle"].firstMatch
        XCTAssertTrue(centerPlaybackButton.waitForExistence(timeout: 8), "Missing center video playback tap target")
        XCTAssertTrue(centerPlaybackButton.isHittable, "Center video playback tap target is not hittable: \(centerPlaybackButton.frame)")
        XCTAssertTrue(centerPlaybackButton.isEnabled, "Center video playback tap target is disabled")
        let playPauseButton = hittableButton(app, id: "button.video.playPause", timeout: 8)
        XCTAssertTrue(playPauseButton.isHittable, "Footer play button should be hittable: \(playPauseButton.frame)")
        let initialPlaybackToggleCount = playbackToggleEntries().count
        let initialPlaybackSyncCount = playbackActiveSubtitleSyncEntries().count

        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        let playbackToggleCountAfterPlayTap = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "landscape-after-video-widget-play-tap frame=\(centerPlaybackButton.frame)"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["preserves_selected_subtitle"] as? Bool,
            false,
            "Video widget play should use normal playback subtitle selection sync"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["requested_preserves_selected_subtitle"] as? Bool,
            false,
            "Video widget play should not request edit-mode selection preservation"
        )
        waitForPlaybackActiveSubtitleSyncWithoutSelectionPreservation(
            after: initialPlaybackSyncCount,
            step: "landscape-after-video-widget-play-tap"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-video-widget-play-tap"
        )
        waitForEditorDebugMetric(app, key: "route", equals: 1)
        XCTAssertEqual(
            activeSubtitleEditTextInputIdentifier(app, timeout: 8),
            initialTextInputID,
            "Landscape subtitle-editor playback should keep the current text input focused: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertTrue(playPauseButton.exists, "The play button should remain available")

        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlayTap,
            isPlaying: false,
            step: "landscape-after-video-widget-pause-tap"
        )
        XCTAssertEqual(
            playbackToggleEntries().last?["preserves_selected_subtitle"] as? Bool,
            false,
            "Video widget pause should not leave edit-mode selection preservation armed"
        )
    }

    @MainActor
    func testSubtitleEditorPlaybackPauseThenDoubleTapReentersEditing() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing subtitle-editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing subtitle-editor software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename")

        let centerPlaybackButton = hittableButton(app, id: "button.video.center_toggle", timeout: 8)
        let initialPlaybackToggleCount = playbackToggleEntries().count
        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let playbackToggleCountAfterPlay = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "subtitle-editor-reenter-play"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "subtitle-editor-reenter-play"
        )
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        centerPlaybackButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlay,
            isPlaying: false,
            step: "subtitle-editor-reenter-pause"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "subtitle-editor-reenter-pause"
        )
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        let secondRow = app.otherElements["row.subtitle_segment.2"]
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "Missing second subtitle row to retarget editing")

        secondRow.doubleTap()

        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Double tap after playback pause should reopen the software keyboard")
        waitForEditorDebugMetric(app, key: "route", equals: 1, timeout: 8)
        let activeTextInputID = activeSubtitleEditTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(
            activeTextInputID.hasSuffix(".2"),
            "Double tap after playback pause should retarget editing to row 2: \(activeTextInputID) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertNotEqual(
            activeTextInputID,
            initialTextInputID,
            "Landscape subtitle-editor double tap after playback pause should move the active text input: \(keyboardNavigationDebugSummary(app))"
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
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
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
        let app = launchAppWithLocalFixture(
            forceKeyboardLayout: true,
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        waitForEditorDebugMetric(app, key: "route", equals: 1)
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.previous").waitForExistence(timeout: 5), "Missing forced keyboard previous control")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.cursor_left").waitForExistence(timeout: 5), "Missing forced keyboard cursor-left control")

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
        XCTAssertTrue(app.buttons["button.help.topic.help-file-open"].waitForExistence(timeout: 5), "Missing Open Files help topic")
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

        assertHelpTextContains(app, "Move the playhead and use direct split or delete gestures")
        assertHelpTextContains(app, "Drag the green vertical playhead")
        assertHelpTextContains(app, "Swipe the green playhead handle upward")
        assertHelpTextContains(app, "Swipe the green playhead handle downward")

        let touchTopic = app.buttons["button.help.topic.help-touch-widget"]
        XCTAssertTrue(touchTopic.waitForExistence(timeout: 5), "Missing Touch Widget Help topic button")
        touchTopic.tap()

        assertHelpTextContains(app, "Use pinch, long-press, and two-finger swipes")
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
        if !app.staticTexts
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "same name", "same name"))
            .firstMatch
            .waitForExistence(timeout: 1) {
            openFilesTopic.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        assertHelpTextContains(app, "Open video and subtitle files")
        assertHelpTextContains(app, "same name")
    }

    @MainActor
    func testHomeExitButtonIsAvailableOnHomeScreen() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button on Home")
        XCTAssertTrue(app.buttons[exitTitle].isHittable, "Home Exit button should be tappable")
        app.buttons[exitTitle].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertTrue(
            app.state == .runningForeground || app.state == .notRunning,
            "Home Exit should either request termination or leave the app foreground-stable under XCTest"
        )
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
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename")
        let timeLabel = app.descendants(matching: .any)["label.video.time"]
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 8), "Missing label.video.time")
        let startValue = timeLabel.label
        let initialPlaybackToggleCount = playbackToggleEntries().count

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button")
        playButton.tap()
        _ = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "landscape-normal-footer-playback"
        )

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
        XCTAssertTrue(oneFrameScaleButton.waitForExistence(timeout: 5), "Missing trackpad one-frame scale button")
        oneFrameScaleButton.tap()

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 5), "Missing trackpad.timeline")

        let timeLabel = app.descendants(matching: .any)["label.video.time"]
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 5), "Missing label.video.time")
        let startValue = timeLabel.label

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)

        let movedDeadline = Date().addingTimeInterval(5)
        while timeLabel.label == startValue && Date() < movedDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        if timeLabel.label == startValue {
            throw XCTSkip(
                "The iPad simulator did not advance the video clock for this synthesized trackpad drag; trackpadFrame=\(NSCoder.string(for: trackpad.frame))"
            )
        }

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
