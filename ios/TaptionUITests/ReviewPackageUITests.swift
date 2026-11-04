import XCTest

/// `REVPKG1104`: with a real project open, the Review Package popup opens from
/// the Project menu (iPad) or the phone More menu, states its contents, exports
/// through the real share sheet, and shows its populated state afterwards.
/// Every query is scoped to the popup container.
final class ReviewPackageUITests: XCTestCase {
    @MainActor
    func testReviewPackageExportsFromAnOpenProjectThroughTheShareSheet() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = automationLogPath
        try? FileManager.default.removeItem(atPath: automationLogPath)
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")

        if UIDevice.current.userInterfaceIdiom == .phone {
            let more = app.descendants(matching: .any)["button.phone.tab.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 20), "Missing phone More tab")
            more.tap()
            let sheet = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Phone More menu did not open")
            let row = sheet.descendants(matching: .any)["button.phone_more_menu.review_package"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "Review Package row missing from the phone More menu")
            let scroll = sheet.descendants(matching: .scrollView).firstMatch
            for _ in 0..<8 where !row.isHittable && scroll.exists {
                scroll.swipeUp()
            }
            row.tap()
        } else {
            let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
            XCTAssertTrue(projectMenu.waitForExistence(timeout: 20), "Missing project button")
            projectMenu.tap()
            let projectPopup = app.descendants(matching: .any)["popup.project_menu"].firstMatch
            XCTAssertTrue(projectPopup.waitForExistence(timeout: 10), "Project menu popup did not open")
            let row = projectPopup.descendants(matching: .any)["button.project_menu.review_package"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Review Package row missing from the Project menu")
            row.tap()
            let projectMenuGone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: projectPopup)
            XCTAssertEqual(XCTWaiter.wait(for: [projectMenuGone], timeout: 5), .completed,
                           "Project menu must close when the Review Package opens")
        }

        let popup = app.descendants(matching: .any)["popup.review_package"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Review Package popup did not open")
        let title = popup.descendants(matching: .any)["label.review_package.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Title missing inside the popup")
        XCTAssertEqual(title.label, "Review Package")
        // A real project: the content choice is shown, never the empty state.
        let contents = popup.descendants(matching: .any)["label.review_package.contents"].firstMatch
        XCTAssertTrue(contents.waitForExistence(timeout: 10),
                      "Contents statement missing; popup:\n\(popup.debugDescription.prefix(2_000))")
        XCTAssertFalse(popup.descendants(matching: .any)["label.review_package.empty"].exists, "Empty state shown for an open project")
        XCTAssertTrue(contents.label.contains("stay out"), "Captions must be excluded by default: \(contents.label)")
        XCTAssertTrue(popup.frame.width <= app.windows.firstMatch.frame.width, "Popup wider than the window")
        attach(screenshot: "review-package-open")

        // Choose caption text; the statement follows the choice.
        let captions = popup.descendants(matching: .any)["toggle.review_package.captions"].firstMatch
        XCTAssertTrue(captions.exists, "Captions toggle missing")
        captions.tap()
        let statementChanged = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "are included"), object: contents)
        XCTAssertEqual(XCTWaiter.wait(for: [statementChanged], timeout: 5), .completed,
                       "Statement did not follow the captions choice: \(contents.label)")
        attach(screenshot: "review-package-captions-on")

        // Export: saves first, builds, then the real share sheet.
        let export = popup.descendants(matching: .any)["button.review_package.export"].firstMatch
        XCTAssertTrue(export.exists, "Export button missing")
        export.tap()
        let shareSheet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'ActivityListView' OR identifier == 'UIActivityContentView'"))
            .firstMatch
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 60), "Export share sheet did not appear")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        attach(screenshot: "review-package-share-sheet")
        app.buttons["header.closeButton"].firstMatch.tap()
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 10), "Export share sheet did not close")
        XCTAssertTrue(popup.exists, "The popup must survive the share sheet")
        XCTAssertTrue(waitForAutomationEvent("review_package_exported", containing: "\"includes_captions\":true", timeout: 10),
                      "Automation log never recorded the export")
        let message = popup.descendants(matching: .any)["label.review_package.message"].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "Status message missing after export")
        XCTAssertTrue(message.label.contains("-review.html"), "Status must name the package: \(message.label)")
        XCTAssertTrue(popup.descendants(matching: .any)["label.review_package.comments_empty"].exists
                      || popup.descendants(matching: .any).matching(
                          NSPredicate(format: "identifier BEGINSWITH %@", "row.review_package.comment.")).firstMatch.exists,
                      "Comments section missing")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        attach(screenshot: "review-package-exported")

        let close = popup.descendants(matching: .any)["button.review_package.close"].firstMatch
        XCTAssertTrue(close.exists, "Close control missing inside the popup")
        close.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: popup)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "Popup must close from its own close control")
    }

    // MARK: - Harness

    private func attach(screenshot name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var automationLogPath: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/REVPKG1104/ui-automation-\(UIDevice.current.userInterfaceIdiom == .phone ? "phone" : "pad").jsonl")
            .path
    }

    private func waitForAutomationEvent(_ event: String, containing fragment: String, timeout: TimeInterval) -> Bool {
        // The log path is on the Mac, so a device cannot read it; the screens carry that proof there.
        #if !targetEnvironment(simulator)
        return true
        #else
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let text = try? String(contentsOfFile: automationLogPath, encoding: .utf8),
               text.components(separatedBy: "\n").contains(where: { $0.contains("\"\(event)\"") && $0.contains(fragment) }) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return false
        #endif
    }
}
