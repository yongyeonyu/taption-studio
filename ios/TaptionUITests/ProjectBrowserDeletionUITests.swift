import XCTest

/// Uses only a separately provisioned PRJ014Y466 simulator fixture. Never
/// selects arbitrary owner projects on a device or creates a launch fixture.
final class ProjectBrowserDeletionUITests: XCTestCase {
    @MainActor
    func testGroupDeletionCancelThenConfirmRetainsItsTarget() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Dedicated project deletion simulator fixture only")
        #else
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = "/tmp/taption-prj014y466-ui.jsonl"
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["sheet.project_browser"].firstMatch
            .waitForExistence(timeout: 30))
        let title = app.descendants(matching: .any)["button.project_browser.0"].firstMatch
        guard title.waitForExistence(timeout: 10), title.label.contains("PRJ014Y466 Group") else {
            throw XCTSkip("Preseed the dedicated PRJ014Y466 simulator group; owner projects are never selected")
        }

        func openConfirmation() {
            title.press(forDuration: 1.1)
            let remove = app.buttons["menu.project.delete"].firstMatch
            XCTAssertTrue(remove.waitForExistence(timeout: 5))
            remove.tap()
            XCTAssertTrue(app.buttons["button.project.delete_confirm"].firstMatch
                .waitForExistence(timeout: 5))
        }
        openConfirmation()
        let cancel = app.buttons["button.project_delete_confirmation.close"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(title.exists, "Close must retain the group")
        openConfirmation()
        app.buttons["button.project.delete_cancel"].firstMatch.tap()
        XCTAssertTrue(title.exists, "Cancel must retain the group")
        openConfirmation()
        let before = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        before.name = "group-delete-confirmation"
        before.lifetime = .keepAlways
        add(before)
        app.buttons["button.project.delete_confirm"].firstMatch.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed,
                       "Confirmed group must be removed from the catalog")
        let after = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        after.name = "group-deleted"
        after.lifetime = .keepAlways
        add(after)
        #endif
    }
}
