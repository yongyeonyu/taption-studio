import XCTest

/// The problem report stays behind its consent box, can be read first, and its
/// file route reaches the system share sheet.
final class BugReportConsentUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testReportCanBeReviewedAndIsGatedByConsent() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone, "Settings opens through the iPad toolbar here")
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launch()
        defer { app.terminate() }

        let settings = element("button.settings", in: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 45), "Settings button not found")
        settings.tap()
        let system = element("button.settings.category.system", in: app)
        XCTAssertTrue(system.waitForExistence(timeout: 10), "System category not found")
        system.tap()

        let report = element("button.settings.report_problem", in: app)
        XCTAssertTrue(report.waitForExistence(timeout: 5), "Report row not found")
        let scroll = element("panel.settings", in: app).descendants(matching: .scrollView).firstMatch
        for _ in 0..<10 where !report.isHittable && scroll.exists {
            scroll.swipeUp()
        }
        report.tap()

        let consent = element("toggle.settings.report_problem.consent", in: app)
        XCTAssertTrue(consent.waitForExistence(timeout: 5), "Consent popup did not open")
        let shareFile = element("button.settings.report_problem.share_file", in: app)
        let send = element("button.settings.report_problem.send", in: app)
        XCTAssertFalse(shareFile.isEnabled, "Share File must wait for consent")
        XCTAssertFalse(send.isEnabled, "Send must wait for consent")
        XCTAssertFalse(element("button.settings.send_logs", in: app).exists, "Upload stays hidden")
        attach("consent", app)

        element("button.settings.report_problem.review", in: app).tap()
        let review = element("text.settings.report_problem.review", in: app)
        XCTAssertTrue(review.waitForExistence(timeout: 10), "Review text did not appear")
        let reviewText = review.value as? String ?? ""
        XCTAssertTrue(reviewText.contains("taption.external-support.v2"), "Review shows the report itself")
        XCTAssertFalse(shareFile.isEnabled, "Reading the report is not consent")
        attach("review", app)

        consent.tap()
        XCTAssertTrue(shareFile.isEnabled, "Consent enables Share File")
        XCTAssertTrue(send.isEnabled, "Consent enables Send")
        shareFile.tap()

        // The sheet alone proves this: Settings keeps its own Close button behind it.
        let sheet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'ActivityListView' OR identifier == 'UIActivityContentView'"))
            .firstMatch
        let appeared = sheet.waitForExistence(timeout: 20)
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        attach(appeared ? "share-sheet" : "share-sheet-missing", app)
        XCTAssertTrue(appeared, "Share sheet did not appear:\n\(app.debugDescription.prefix(4_000))")
        XCTAssertFalse(sheet.frame.isEmpty, "Share sheet has no on-screen frame")
        XCTAssertTrue(sheet.isHittable, "Share sheet is not on top:\n\(sheet.debugDescription.prefix(1_000))")

        app.buttons["header.closeButton"].firstMatch.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Share sheet did not close")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
