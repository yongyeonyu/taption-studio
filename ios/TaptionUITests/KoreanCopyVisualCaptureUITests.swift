import XCTest

/// RB-004: the Korean copy changed under `Language/screens/` (Split → `분할`,
/// `자막영상` → `자막 영상`) can only be judged for truncation and line breaks on
/// glass. This launches the shipping app in Korean — launch arguments only, the
/// device language is untouched — and screenshots every surface that shows a
/// changed short label, for the owner's review.
///
/// It asserts only that each surface was reached. Whether the text fits is the
/// reviewer's call: an `XCUIElement.label` carries the full string even when the
/// glyphs are truncated, so nothing here can judge it.
///
/// Not covered: `변경 사항이 없습니다.` (`autoCaptionSettingsNoChangesMessage`). It
/// only appears after Save in the Auto Caption menu, and Save rewrites the
/// settings and makes a visible Caption Queue adopt them, which on a device with
/// the owner's queue is a change to the owner's data.
final class KoreanCopyVisualCaptureUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testSubtitleVideoExportMenuTitleInKorean() throws {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        applyKoreanDefaults(app)
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.suppressRestoredCaptionQueuePreviewForUITests()
        app.launch()
        app.collapseRestoredCaptionQueueIfExpanded()

        // Opening the menu exports nothing; the test never taps an option.
        let export = app.descendants(matching: .any)["button.subtitleExport"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 60), "The subtitle export action is missing")
        export.tap()
        let menu = app.descendants(matching: .any)["menu.subtitle_style.footer_export"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "The subtitle export menu did not open")
        let option = app.buttons["button.subtitle_style.footer_export.transparentMOV"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), "The Subtitle Video Export option is missing")
        attachScreenshot(named: "ko-export-menu")
        attachLines(
            named: "ko-export-menu",
            [
                "label=\(option.exists ? option.label : "missing")",
                "option_frame=\(option.exists ? String(describing: option.frame) : "missing")",
                "menu_frame=\(menu.exists ? String(describing: menu.frame) : "missing")"
            ]
        )
        app.terminate()
    }

    // MARK: - Helpers

    private func applyKoreanDefaults(_ app: XCUIApplication) {
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"])
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachLines(named name: String, _ lines: [String]) {
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
