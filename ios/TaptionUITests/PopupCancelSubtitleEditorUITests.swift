//
//  PopupCancelSubtitleEditorUITests.swift
//  TaptionUITests
//
//  Owner 538 regression: cancelling a popup by tapping outside it blanked the
//  subtitle editor rows until the next drag. The settings outside-tap cancel
//  reverts EditorInterfaceSettings; keying the viewport index on settings
//  identity swapped the exact index for the approximate one, snapping the
//  scroll content height under a deep scroll offset — rows vanished. These
//  tests pin the common popup-cancel path: rows stay visible and the viewport
//  index is not rebuilt by the cancel.
//

import Foundation
import XCTest

final class PopupCancelSubtitleEditorUITests: XCTestCase {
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
            .appendingPathComponent("PopupCancelSubtitleEditor", isDirectory: true)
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

    private func firstMaterializedRow(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.subtitle_segment.")
        ).firstMatch
    }

    /// The materialized viewport window keeps its rows within roughly one
    /// viewport of the visible list. In the blank failure the window snaps to
    /// the document top while the scroll view keeps its deep offset, so the
    /// materialized rows sit thousands of points outside the list frame.
    private func subtitleRowIsNearViewport(in app: XCUIApplication) -> Bool {
        let list = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        guard list.exists else { return false }
        let listFrame = list.frame
        guard !listFrame.isEmpty else { return false }
        let row = firstMaterializedRow(in: app)
        guard row.exists else { return false }
        let rowFrame = row.frame
        guard !rowFrame.isEmpty else { return false }
        let nearBand = listFrame.insetBy(dx: 0, dy: -listFrame.height * 2)
        return rowFrame.intersects(nearBand)
    }

    private func waitForVisibleSubtitleRows(
        in app: XCUIApplication,
        timeout: TimeInterval,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if subtitleRowIsNearViewport(in: app) {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail(
            "No subtitle editor rows near the visible list (\(context))",
            file: file,
            line: line
        )
    }

    /// The exact owner repro: scroll the subtitle editor deep, open the
    /// settings popup, change one height-irrelevant setting, cancel by
    /// tapping outside the popup (and outside its save-confirmation). The
    /// subtitle rows must stay visible with no viewport index rebuild.
    @MainActor
    func testSettingsPopupOutsideCancelKeepsSubtitleEditorRows() throws {
        let app = try launchAppWithLongSubtitleFixture()

        // Gate on the subtitle list itself, not `screen.editor`: the container
        // identifier intermittently drops from the AX query tree while its
        // children remain (known physical-iPad behavior).
        let subtitleList = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        XCTAssertTrue(subtitleList.waitForExistence(timeout: 60), "Missing subtitle editor list")
        waitForVisibleSubtitleRows(in: app, timeout: 10, context: "before scrolling")

        // Deep scroll: the blank repro needs an offset far beyond the
        // approximate index's underestimated content height.
        for _ in 0..<8 {
            subtitleList.swipeUp(velocity: .fast)
        }
        waitForVisibleSubtitleRows(in: app, timeout: 5, context: "after deep scroll")
        // Let the exact background index land so the popup cycle starts from
        // the settled state the owner was in.
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))

        let startedBefore = automationEventCount("subtitle_editor_viewport_index_background_started")
        let firstRowBefore = firstMaterializedRow(in: app).identifier

        // DEVUI017: the bottom-menu item is icon-only (no caption text), so the
        // inner SwiftUI Button no longer derives the "Settings" label; the
        // label and identifier live on the `button.settings` element.
        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        settingsButton.tap()
        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings popup did not open")

        // Height-irrelevant settings change: applied live through onChange.
        let invertToggle = app.descendants(matching: .any)["toggle.settings.invert_trackpad_direction"].firstMatch
        XCTAssertTrue(invertToggle.waitForExistence(timeout: 3), "Missing invert-trackpad toggle")
        invertToggle.tap()

        // Outside tap: with a pending change this opens the save confirmation;
        // a second outside tap cancels, reverting the settings (the owner's
        // "설정창 바깥 눌러서 취소" path).
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.10))
        outside.tap()
        if settingsPanel.exists {
            outside.tap()
        }
        XCTAssertFalse(
            settingsPanel.waitForExistence(timeout: 2),
            "Settings popup should dismiss from the outside-tap cancel"
        )

        // Rows must remain materialized inside the panel with no drag.
        waitForVisibleSubtitleRows(in: app, timeout: 2, context: "immediately after popup cancel")

        // The materialized window itself must be untouched: the same first
        // row is still materialized (no snap to the document top).
        XCTAssertEqual(
            firstMaterializedRow(in: app).identifier,
            firstRowBefore,
            "Popup cancel must not move the materialized subtitle row window"
        )

        // And the cancel must not have invalidated the viewport index: the
        // background rebuild counter stays flat across the whole popup cycle.
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        let startedAfter = automationEventCount("subtitle_editor_viewport_index_background_started")
        XCTAssertEqual(
            startedAfter,
            startedBefore,
            "Popup cancel must not rebuild the subtitle editor viewport index"
        )

        // The rows stay put over the settle window too (no delayed blank).
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        waitForVisibleSubtitleRows(in: app, timeout: 2, context: "after popup cancel settle")
    }

    /// No-change popup cycle: open settings, tap outside immediately. This
    /// dismissal path must also leave the rows and the viewport index alone.
    @MainActor
    func testSettingsPopupPlainOutsideDismissKeepsSubtitleEditorRows() throws {
        let app = try launchAppWithLongSubtitleFixture()

        let subtitleList = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        XCTAssertTrue(subtitleList.waitForExistence(timeout: 60), "Missing subtitle editor list")
        for _ in 0..<8 {
            subtitleList.swipeUp(velocity: .fast)
        }
        waitForVisibleSubtitleRows(in: app, timeout: 5, context: "after deep scroll")
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))

        let startedBefore = automationEventCount("subtitle_editor_viewport_index_background_started")
        let firstRowBefore = firstMaterializedRow(in: app).identifier

        // DEVUI017: the bottom-menu item is icon-only (no caption text), so the
        // inner SwiftUI Button no longer derives the "Settings" label; the
        // label and identifier live on the `button.settings` element.
        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        settingsButton.tap()
        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings popup did not open")

        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.10))
        outside.tap()
        XCTAssertFalse(
            settingsPanel.waitForExistence(timeout: 2),
            "Settings popup should dismiss when tapping outside"
        )

        waitForVisibleSubtitleRows(in: app, timeout: 2, context: "immediately after plain dismiss")
        XCTAssertEqual(
            firstMaterializedRow(in: app).identifier,
            firstRowBefore,
            "Plain popup dismissal must not move the materialized subtitle row window"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        let startedAfter = automationEventCount("subtitle_editor_viewport_index_background_started")
        XCTAssertEqual(
            startedAfter,
            startedBefore,
            "Plain popup dismissal must not rebuild the subtitle editor viewport index"
        )
    }
}
