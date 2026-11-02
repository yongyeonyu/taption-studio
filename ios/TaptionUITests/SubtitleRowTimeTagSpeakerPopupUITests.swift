//
//  SubtitleRowTimeTagSpeakerPopupUITests.swift
//  TaptionUITests
//
//  Owner 538 report: tapping a subtitle editor row's time tag must open the
//  time/frame adjust popup, and tapping the row's "S1" speaker badge must open
//  the speaker-selection popup. These tests pin both entry points end to end
//  on the simulator fixture project.
//

import Foundation
import XCTest

final class SubtitleRowTimeTagSpeakerPopupUITests: XCTestCase {
    private var diagnosticsRootURL: URL?
    private var diagnosticsStartDate: Date?

    private var benchVideoPath: String {
        if let override = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"] {
            return override
        }
        return repositoryFixturePath("Performance/taption-perf-30m.mp4")
    }

    private var benchSrtPath: String {
        if let override = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"] {
            return override
        }
        return repositoryFixturePath("Performance/taption-perf-30m.srt")
    }

    private func repositoryFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    private func launchAppWithLongSubtitleFixture() throws -> XCUIApplication {
        #if targetEnvironment(simulator)
        guard FileManager.default.fileExists(atPath: benchVideoPath),
              FileManager.default.fileExists(atPath: benchSrtPath) else {
            throw XCTSkip(
                "Bench fixture missing at \(benchVideoPath); restore it or set TAPTION_UI_TEST_BENCH_VIDEO / TAPTION_UI_TEST_BENCH_SRT."
            )
        }
        #endif
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        let diagnosticsRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest",
                isDirectory: true
            )
            .appendingPathComponent("SubtitleRowTimeTagSpeakerPopup", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        diagnosticsRootURL = diagnosticsRoot
        try? FileManager.default.removeItem(at: diagnosticsRoot)
        try? FileManager.default.createDirectory(
            at: diagnosticsRoot,
            withIntermediateDirectories: true
        )
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "1000"
        #if targetEnvironment(simulator)
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = benchVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = benchSrtPath
        #else
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        #endif
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = diagnosticsRoot
            .appendingPathComponent("latest.jsonl", isDirectory: false)
            .path
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.suppressRestoredCaptionQueuePreviewForUITests()
        diagnosticsStartDate = Date().addingTimeInterval(-0.25)
        app.launch()
        app.collapseRestoredCaptionQueueIfExpanded()
        return app
    }

    private func automationEventCount(_ event: String) -> Int {
        guard let diagnosticsRootURL else { return 0 }
        let url = diagnosticsRootURL.appendingPathComponent("latest.jsonl", isDirectory: false)
        guard let contents = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        let startDate = diagnosticsStartDate ?? .distantPast
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return contents.split(whereSeparator: \.isNewline).reduce(into: 0) { count, line in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let dictionary = object as? [String: Any],
                  dictionary["event"] as? String == event,
                  let timestampValue = dictionary["timestamp"] as? String,
                  let timestamp = formatter.date(from: timestampValue),
                  timestamp >= startDate else {
                return
            }
            count += 1
        }
    }

    private func waitForSubtitleList(in app: XCUIApplication) -> XCUIElement {
        let subtitleList = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        XCTAssertTrue(subtitleList.waitForExistence(timeout: 60), "Missing subtitle editor list")
        return subtitleList
    }

    private func editingGateDescription(in app: XCUIApplication) -> String {
        let panel = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
        guard panel.exists else { return "panel.subtitle_editor missing from AX tree" }
        return "panel value: \(panel.value.map(String.init(describing:)) ?? "nil")"
    }

    private func subtitleEditorIsEditable(in app: XCUIApplication) -> Bool {
        let panel = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
        guard panel.exists, let value = panel.value as? String else { return false }
        return value == "Editing enabled"
    }

    /// The direct-import lane opens at fit zoom, where the subtitle editor is
    /// a read-only overview by design. Reach the editable detail range (the
    /// state every owner project open seeds via the triangle preset). The
    /// simulator's AX frames for the zoom toolbar can sit one 34pt slot right
    /// of the on-screen buttons, so every strategy is verified against the
    /// panel's "Editing enabled" accessibility value instead of trusting the
    /// tap target.
    private func zoomToEditableTrianglePreset(in app: XCUIApplication) {
        let triangleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"].firstMatch
        XCTAssertTrue(
            triangleButton.waitForExistence(timeout: 10),
            "Missing triangle zoom preset button"
        )
        // Strategy 1: direct triangle tap (correct AX frames).
        triangleButton.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        if subtitleEditorIsEditable(in: app) {
            return
        }
        // Strategy 2: shifted AX frames — the on-screen triangle occupies the
        // zoom-out element's reported frame.
        let zoomOut = app.descendants(matching: .any)["button.trackpad.zoom_out"].firstMatch
        if zoomOut.exists {
            zoomOut.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.8))
            if subtitleEditorIsEditable(in: app) {
                return
            }
        }
        // Strategy 3: discrete zoom-in taps, tried at the reported frame and
        // one slot to its left, until the editing gate opens.
        let zoomIn = app.descendants(matching: .any)["button.trackpad.zoom_in"].firstMatch
        XCTAssertTrue(zoomIn.waitForExistence(timeout: 10), "Missing trackpad zoom-in button")
        for attempt in 0..<24 {
            if attempt % 2 == 0 {
                zoomIn.tap()
            } else {
                zoomIn.coordinate(withNormalizedOffset: CGVector(dx: -0.71, dy: 0.5)).tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            if subtitleEditorIsEditable(in: app) {
                return
            }
        }
        XCTFail("Could not reach the editable detail zoom range")
    }

    /// The subtitle editor rows expose only their container element
    /// (`row.subtitle_segment.N`) to the AX tree; the in-row controls (time
    /// tag button, speaker badges, Del) are reachable by screen position
    /// only. Returns the first on-screen row inside the panel.
    private func visibleSubtitleRows(in app: XCUIApplication, limit: Int) -> [XCUIElement] {
        let panel = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
        guard panel.exists else { return [] }
        let panelFrame = panel.frame
        let query = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.subtitle_segment.")
        )
        var rows: [XCUIElement] = []
        let count = min(query.count, 30)
        for index in 0..<count {
            let row = query.element(boundBy: index)
            guard row.exists else { continue }
            let frame = row.frame
            guard !frame.isEmpty, frame.height > 8, panelFrame.contains(frame.insetBy(dx: 0, dy: 2)) else {
                continue
            }
            rows.append(row)
            if rows.count >= limit { return rows }
        }
        return rows
    }

    /// Taps inside the row at `dx` points from its leading edge, vertically
    /// centered.
    private func tapRow(_ row: XCUIElement, dxFromLeading: CGFloat) {
        let frame = row.frame
        row.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: dxFromLeading, dy: frame.height / 2))
            .tap()
    }

    /// Owner 538 regression: tapping the row's start/end time tag must open
    /// the time/frame adjust popup (`popup.subtitle_time_edit`).
    @MainActor
    func testTimeTagTapOpensTimeEditPopup() throws {
        let app = try launchAppWithLongSubtitleFixture()
        _ = waitForSubtitleList(in: app)
        zoomToEditableTrianglePreset(in: app)

        let rows = visibleSubtitleRows(in: app, limit: 3)
        XCTAssertFalse(
            rows.isEmpty,
            "No visible subtitle rows. " + editingGateDescription(in: app)
        )

        let popup = app.descendants(matching: .any)["popup.subtitle_time_edit"].firstMatch
        // The time tag column starts at the row's leading edge (~150pt wide
        // at the default text size); probe a few offsets to stay robust
        // against text-size settings and AX frame offsets.
        for row in rows {
            for dx in [CGFloat(60), 85, 40, 110] {
                tapRow(row, dxFromLeading: dx)
                if popup.waitForExistence(timeout: 2) {
                    return
                }
            }
        }
        XCTFail(
            "Time tag taps did not open popup.subtitle_time_edit. "
                + editingGateDescription(in: app)
        )
    }

    /// Owner (build 38, device): "태그 눌러서 시간 조정하는 메뉴 사라짐".
    ///
    /// Measured from the owner's own session log (`TaptionLogs-20260805-185038`,
    /// project 101555 frames @ 60fps, `zoom_window_duration_seconds` 8, so the
    /// triangle threshold is 211.57): the owner committed two subtitle boundary
    /// drags at zoom scale 175.57, then tapped the row time tags nine times at
    /// that same scale. Every tap produced `subtitle_select_from_editor` and no
    /// popup, because 175.57 sits below the triangle gate and the time tag was
    /// hit-test-disabled with the rest of the row's editing controls.
    ///
    /// This test reproduces that state directly: reach the editable triangle
    /// preset, then step ONE zoom-out below it. Timeline retiming stays
    /// read-only there by design; the typed alternative must not disappear.
    @MainActor
    func testTimeTagTapOpensTimeEditPopupBelowTriangleZoom() throws {
        let app = try launchAppWithLongSubtitleFixture()
        _ = waitForSubtitleList(in: app)
        zoomToEditableTrianglePreset(in: app)
        try zoomOutOneStepBelowTrianglePreset(in: app)

        let rows = visibleSubtitleRows(in: app, limit: 3)
        XCTAssertFalse(
            rows.isEmpty,
            "No visible subtitle rows. " + editingGateDescription(in: app)
        )

        let popup = app.descendants(matching: .any)["popup.subtitle_time_edit"].firstMatch
        for row in rows {
            for dx in [CGFloat(60), 85, 40, 110] {
                tapRow(row, dxFromLeading: dx)
                if popup.waitForExistence(timeout: 2) {
                    attachScreenshot(named: "time-tag-popup-open-read-only-zoom")
                    return
                }
            }
        }
        attachScreenshot(named: "time-tag-popup-missing-read-only-zoom")
        XCTFail(
            "Time tag taps did not open popup.subtitle_time_edit at overview zoom. "
                + editingGateDescription(in: app)
        )
    }

    /// One discrete zoom-out step from the triangle preset. Verified against
    /// the panel's accessibility value, so the test can only continue once the
    /// subtitle editor really is in the owner's read-only overview state.
    private func zoomOutOneStepBelowTrianglePreset(in app: XCUIApplication) throws {
        let zoomOut = app.descendants(matching: .any)["button.trackpad.zoom_out"].firstMatch
        XCTAssertTrue(zoomOut.waitForExistence(timeout: 10), "Missing trackpad zoom-out button")
        for attempt in 0..<6 {
            if attempt % 2 == 0 {
                zoomOut.tap()
            } else {
                zoomOut.coordinate(withNormalizedOffset: CGVector(dx: -0.71, dy: 0.5)).tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            if !subtitleEditorIsEditable(in: app) {
                return
            }
        }
        XCTFail(
            "Could not step below the triangle preset. "
                + editingGateDescription(in: app)
        )
    }

    /// Screenshot into the xcresult AND onto the host report directory, so a
    /// verdict can cite a file path without unpacking the bundle.
    @MainActor
    private func attachScreenshot(named name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        let reportURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/20260804-owner-batch", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: reportURL,
            withIntermediateDirectories: true
        )
        try? screenshot.pngRepresentation.write(
            to: reportURL.appendingPathComponent("\(name).png", isDirectory: false)
        )
    }

    /// Owner request: tapping the row's "S1" speaker badge opens the speaker
    /// selection popup; picking a slot reassigns only that row's speaker.
    @MainActor
    func testSpeakerBadgeTapOpensSpeakerPickerAndAssigns() throws {
        let app = try launchAppWithLongSubtitleFixture()
        _ = waitForSubtitleList(in: app)
        zoomToEditableTrianglePreset(in: app)

        let rows = visibleSubtitleRows(in: app, limit: 3)
        XCTAssertFalse(
            rows.isEmpty,
            "No visible subtitle rows. " + editingGateDescription(in: app)
        )

        let picker = app.descendants(matching: .any)["popover.subtitle_row.speaker_picker"].firstMatch
        // The speaker badge lane sits right after the time tag column
        // (~150pt + 16pt spacing at the default text size); probe offsets to
        // stay robust against text-size settings and AX frame offsets.
        var pickerOpened = false
        badgeProbe: for row in rows {
            for dx in [CGFloat(185), 205, 165, 230, 150] {
                tapRow(row, dxFromLeading: dx)
                if picker.waitForExistence(timeout: 2) {
                    pickerOpened = true
                    break badgeProbe
                }
            }
        }
        XCTAssertTrue(
            pickerOpened,
            "Speaker badge taps did not open popover.subtitle_row.speaker_picker"
        )

        let option = app.descendants(matching: .any)["button.subtitle_row.speaker_option.01"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 3), "Missing Speaker 2 option in picker")
        option.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        XCTAssertFalse(
            picker.waitForExistence(timeout: 2),
            "Speaker picker should dismiss after selecting a speaker"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        XCTAssertGreaterThanOrEqual(
            automationEventCount("subtitle_speaker_assigned"),
            1,
            "Selecting a speaker in the picker must route through the speaker assignment path"
        )
    }
}
