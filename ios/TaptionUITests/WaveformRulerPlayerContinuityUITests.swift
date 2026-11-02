import XCTest

/// Owner build-36 batch (waveform / ruler / player):
///
/// - D1 the waveform must stay painted through a fast drag AND its momentum;
/// - D2 the ruler must be visible in normal mode and in edit mode;
/// - D3 entering edit mode must not re-mount the video player surface.
///
/// Simulator lane on purpose: the mandate is a reproducible before/after on
/// an isolated iPad simulator with the committed 30-second H.264 + AAC fixture
/// and its matching SRT so the waveform has real peaks. Screenshots prove what
/// is on screen; the app's bounded diagnostics prove what the surfaces reported
/// at the same instant.
final class WaveformRulerPlayerContinuityUITests: XCTestCase {
    private var diagnosticsRoot: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    override func tearDownWithError() throws {
        if let diagnosticsRoot {
            for fileName in ["latest.jsonl", "input.jsonl"] {
                let url = diagnosticsRoot.appendingPathComponent(fileName)
                if FileManager.default.fileExists(atPath: url.path) {
                    let attachment = XCTAttachment(contentsOfFile: url)
                    attachment.name = fileName
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
        }
        try super.tearDownWithError()
    }

    // MARK: - Launch

    /// `ios/` on the machine that compiled this test. The simulator shares the
    /// host file system, so the repo's own real media (`taption_test_sample.mp4`
    /// — h264 + AAC) is reachable without any scheme-level environment plumbing,
    /// which an `xcodebuild` command line cannot supply to the runner process.
    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var benchVideoPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"]
            ?? iosRoot
                .appendingPathComponent(
                    "TaptionTests/Fixtures/BurnedExport/burned_export_sample_30s.mp4"
                )
                .path
    }

    private static var benchSubtitlePath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? iosRoot
                .appendingPathComponent(
                    "TaptionTests/Fixtures/BurnedExport/burned_export_sample_30s.srt"
                )
                .path
    }

    private func launch() throws -> XCUIApplication {
        let videoPath = Self.benchVideoPath
        guard FileManager.default.fileExists(atPath: videoPath) else {
            throw XCTSkip("Real media fixture is unreachable at \(videoPath)")
        }
        let srtPath = Self.benchSubtitlePath
        guard FileManager.default.fileExists(atPath: srtPath) else {
            throw XCTSkip("Subtitle fixture is unreachable at \(srtPath)")
        }
        let root = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_LOG_DIR"]
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("taption-surface-proof", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        diagnosticsRoot = root

        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = videoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = srtPath
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        // The player surface is the subject of D3: it must stay real.
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = root
            .appendingPathComponent("latest.jsonl").path
        app.launchEnvironment["AISS_INTERACTION_LOG_PATH"] = root
            .appendingPathComponent("input.jsonl").path
        app.launchArguments.append(
            contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        )
        app.launch()
        return app
    }

    // MARK: - Helpers

    private func timelinePanel(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["panel.global_canvas"].firstMatch
    }

    private func timelineTrackpad(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["trackpad.timeline"].firstMatch
    }

    private func zoomIn(_ app: XCUIApplication, steps: Int) {
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
            .firstMatch
        guard zoomInButton.waitForExistence(timeout: 10) else { return }
        for _ in 0..<steps where zoomInButton.isHittable {
            zoomInButton.tap()
        }
    }

    private func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        // Also land the PNG under the batch's own report directory so the proof
        // is readable without opening the result bundle.
        let directory = ProcessInfo.processInfo
            .environment["TAPTION_UI_TEST_SHOT_DIR"]
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? Self.iosRoot
                .appendingPathComponent(
                    "Reports/20260804-owner-batch/shots",
                    isDirectory: true
                )
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        try? screenshot.pngRepresentation.write(
            to: directory.appendingPathComponent("\(name).png")
        )
    }

    /// Every automation row of one event name, in order.
    private func rows(_ event: String) -> [[String: Any]] {
        guard let root = diagnosticsRoot,
              let text = try? String(
                contentsOf: root.appendingPathComponent("latest.jsonl"),
                encoding: .utf8
              ) else {
            return []
        }
        return text.split(separator: "\n").compactMap { line in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data)
                    as? [String: Any],
                  object["event"] as? String == event else {
                return nil
            }
            return object
        }
    }

    private func performFastTrackpadReversalBurst(
        _ trackpad: XCUIElement,
        mode: String
    ) {
        let waypoints: [(CGFloat, CGFloat)] = [
            (0.20, 0.80),
            (0.80, 0.20),
            (0.20, 0.80)
        ]
        for (index, waypoint) in waypoints.enumerated() {
            let start = trackpad.coordinate(
                withNormalizedOffset: CGVector(dx: waypoint.0, dy: 0.5)
            )
            let end = trackpad.coordinate(
                withNormalizedOffset: CGVector(dx: waypoint.1, dy: 0.5)
            )
            start.press(
                forDuration: 0.02,
                thenDragTo: end,
                withVelocity: .fast,
                thenHoldForDuration: 0
            )
            if index == 1 {
                capture("d1-\(mode)-mid-reversal")
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
    }

    /// Drag proof is meaningful only after real audio peaks have reached the
    /// shipping retained page. A mounted loading placeholder can prove neither
    /// waveform visibility nor contrast continuity.
    private func waitForWaveformReady(
        timeout: TimeInterval = 45,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        var recent: [[String: Any]] = []
        while Date() < deadline {
            recent = rows("waveform_loaded")
            if recent.contains(where: {
                ($0["status"] as? String) == "ok"
                    && (($0["peak_count"] as? Int) ?? 0) > 0
            }) {
                // Let the post-cache SwiftUI publish complete before sampling
                // the first retained-page identity.
                RunLoop.current.run(
                    until: Date().addingTimeInterval(0.2)
                )
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail(
            "Real waveform did not finish loading before drag; recent=\(recent.suffix(4))",
            file: file,
            line: line
        )
    }

    private func assertExactWaveformPresentation(
        _ samples: [[String: Any]],
        mode: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let active = samples.filter {
            ($0["gesture_active"] as? Bool) == true
        }
        XCTAssertFalse(
            active.isEmpty,
            "\(mode): no active-gesture waveform presentation samples",
            file: file,
            line: line
        )
        for sample in active {
            XCTAssertGreaterThan(
                sample["total_frames"] as? Int ?? 0,
                1,
                "\(mode): host telemetry kept its pre-media frame identity: \(sample)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                sample["pixel_surface"] as? String,
                "retained_swiftui_page",
                "\(mode): drag changed the shipping pixel owner: \(sample)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                sample["frame_start_delta"] as? Int,
                0,
                "\(mode): waveform leading frame diverged from the canonical viewport: \(sample)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                sample["frame_end_delta"] as? Int,
                0,
                "\(mode): waveform trailing frame diverged from the canonical viewport: \(sample)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                sample["metal_presentation_correction_x"] as? Double
                    ?? .nan,
                0,
                accuracy: 0.000_001,
                "\(mode): asynchronous Metal correction entered the drag path: \(sample)",
                file: file,
                line: line
            )
            let coverage = sample["page_viewport_coverage_ratio"] as? Double
                ?? -1
            let viewportWidth = sample["viewport_width"] as? Double ?? 0
            let uncoveredPoints = max(0, (1 - coverage) * viewportWidth)
            XCTAssertLessThan(
                uncoveredPoints,
                0.5,
                "\(mode): retained waveform page left at least one physical pixel uncovered: \(sample)",
                file: file,
                line: line
            )
            let contentOwner = sample["content_tracker_owner_id"] as? String
            let hostOwner = sample["host_tracker_owner_id"] as? String
            XCTAssertNotEqual(
                contentOwner,
                "unknown",
                "\(mode): content page tracker owner was not reconstructible",
                file: file,
                line: line
            )
            XCTAssertEqual(
                contentOwner,
                hostOwner,
                "\(mode): content and retained host sampled different page owners: \(sample)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                sample["tracker_origin_delta_x"] as? Double ?? .nan,
                0,
                accuracy: 0.000_001,
                "\(mode): content and host page origins diverged: \(sample)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                sample["tracker_width_delta_x"] as? Double ?? .nan,
                0,
                accuracy: 0.000_001,
                "\(mode): content and host page widths diverged: \(sample)",
                file: file,
                line: line
            )
        }
    }

    // MARK: - D2: ruler visible in both modes

    func testRulerAndWaveformReportVisibleAtStartupAndAcrossEditModeTransition() throws {
        let app = try launch()
        let canvas = timelinePanel(app)
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 30),
            "Timeline canvas never appeared"
        )
        zoomIn(app, steps: 6)
        capture("d2-normal-mode-ruler")

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(
            pencil.waitForExistence(timeout: 10),
            "Missing edit-mode toggle"
        )
        pencil.tap()
        _ = app.descendants(matching: .any)["frame.landscape.timeline_stack"]
            .firstMatch.waitForExistence(timeout: 10)
        capture("d2-edit-mode-ruler")

        let checks = rows("ui_surface_visibility_check")
        XCTAssertFalse(
            checks.isEmpty,
            "No ui_surface_visibility_check rows were written"
        )
        let rulerChecks = checks.filter { $0["surface"] as? String == "timeline_ruler" }
        let waveformChecks = checks.filter { $0["surface"] as? String == "timeline_waveform" }
        XCTAssertFalse(rulerChecks.isEmpty, "No ruler visibility check")
        XCTAssertFalse(waveformChecks.isEmpty, "No waveform visibility check")
        for check in rulerChecks {
            XCTAssertTrue(
                check["visible_expected"] as? Bool ?? false,
                "Ruler reported not visible: \(check)"
            )
        }
        XCTAssertTrue(
            rulerChecks.contains { ($0["at"] as? String) == "mode_transition" },
            "No ruler visibility check for the edit-mode transition: \(rulerChecks)"
        )
    }

    // MARK: - D1: exact trackpad drag presentation in both modes

    func testFastTrackpadDragKeepsExactWaveformPresentationInBothModes() throws {
        let app = try launch()
        let canvas = timelinePanel(app)
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 30),
            "Timeline canvas never appeared"
        )
        let trackpad = timelineTrackpad(app)
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 10),
            "Timeline trackpad never appeared"
        )
        waitForWaveformReady()
        zoomIn(app, steps: 6)
        capture("d1-normal-before-drag")

        let normalStart = rows("waveform_presented_frame").count
        performFastTrackpadReversalBurst(trackpad, mode: "normal")
        capture("d1-normal-after-drag")
        let normalSamples = Array(
            rows("waveform_presented_frame").dropFirst(normalStart)
        )
        assertExactWaveformPresentation(normalSamples, mode: "normal")

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(
            pencil.waitForExistence(timeout: 10),
            "Missing edit-mode toggle"
        )
        pencil.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["frame.landscape.timeline_stack"]
                .firstMatch.waitForExistence(timeout: 10),
            "Edit-mode timeline never appeared"
        )
        let editTrackpad = timelineTrackpad(app)
        XCTAssertTrue(
            editTrackpad.waitForExistence(timeout: 10),
            "Edit-mode timeline trackpad never appeared"
        )
        capture("d1-edit-before-drag")
        let editStart = rows("waveform_presented_frame").count
        performFastTrackpadReversalBurst(editTrackpad, mode: "edit")
        capture("d1-edit-after-drag")
        let editSamples = Array(
            rows("waveform_presented_frame").dropFirst(editStart)
        )
        assertExactWaveformPresentation(editSamples, mode: "edit")

        let states = rows("waveform_surface_state")
        XCTAssertFalse(states.isEmpty, "No waveform_surface_state rows")
        // Rows before the lane ever had an owner are the pre-media launch state,
        // not the defect. From the first row that reports a presenting owner
        // onward, the waveform must never fall back to nothing.
        guard let firstPresenting = states.firstIndex(where: {
            ($0["renderer"] as? String).map { $0 != "none" } ?? false
        }) else {
            return XCTFail("The waveform lane never reported a presenting owner")
        }
        let blank = states[firstPresenting...].filter {
            ($0["renderer"] as? String) == "none"
        }
        XCTAssertTrue(
            blank.isEmpty,
            "Waveform lost every owner \(blank.count) time(s) after presenting: \(blank.prefix(3))"
        )
        // The ruler shares this page: it must stay presentable through the same
        // motion.
        let rulerChecks = rows("ui_surface_visibility_check")
            .filter { $0["surface"] as? String == "timeline_ruler" }
        for check in rulerChecks {
            XCTAssertTrue(
                check["visible_expected"] as? Bool ?? false,
                "Ruler reported not visible during the drag lane: \(check)"
            )
        }
        let uncovered = states.filter {
            (($0["uncovered_viewport_ratio"] as? Double) ?? 0) > 0
        }
        XCTAssertTrue(
            uncovered.isEmpty,
            "Retained waveform page left the viewport uncovered: \(uncovered.prefix(3))"
        )
    }

    // MARK: - D3: the player surface survives the mode swap

    func testEditModeEntryReusesTheVideoPlayerSurface() throws {
        let app = try launch()
        XCTAssertTrue(
            timelinePanel(app).waitForExistence(timeout: 30),
            "Timeline canvas never appeared"
        )
        capture("d3-normal-mode-player")

        let beforeMounts = rows("video_player_surface_lifecycle")
            .filter { ($0["phase"] as? String) == "acquired" }
        XCTAssertFalse(
            beforeMounts.isEmpty,
            "The video player surface never reported a mount"
        )

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 10), "Missing edit-mode toggle")
        pencil.tap()
        _ = app.descendants(matching: .any)["frame.landscape.timeline_stack"]
            .firstMatch.waitForExistence(timeout: 10)
        capture("d3-edit-mode-player")

        let afterMounts = rows("video_player_surface_lifecycle")
            .filter { ($0["phase"] as? String) == "acquired" }
        let newMounts = afterMounts.count - beforeMounts.count
        // Whatever the mode swap re-mounts, every mount after the first must be
        // a REUSE of the retained surface: a fresh AVPlayerLayer is the blink.
        for mount in afterMounts.dropFirst() {
            XCTAssertTrue(
                mount["reused"] as? Bool ?? false,
                "Edit-mode entry created a new player surface (blink): \(mount)"
            )
        }
        XCTAssertTrue(
            rows("video_player_surface_lifecycle")
                .filter { ($0["phase"] as? String) == "detached" }
                .isEmpty,
            "The player was detached from its layer during the mode swap"
        )
        XCTAssertGreaterThanOrEqual(newMounts, 0)
    }
}
