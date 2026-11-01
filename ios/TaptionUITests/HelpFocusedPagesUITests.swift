import XCTest

/// HLPTW1029A: walks every page of the two focused Help chapters with Next,
/// attaches a screenshot of each page and runs the XCTest accessibility audit
/// on it. Audit issues are attached and counted, not hidden: the test fails
/// when any page reports one. Opens Help only; it never opens or edits a project.
///
/// `HELP_FOCUSED_LANGUAGE` (`TEST_RUNNER_` prefixed through xcodebuild) picks
/// `en` (default) or `ko`.
final class HelpFocusedPagesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testTouchWidgetChapterPages() throws {
        try walkChapter(firstPageID: "touch-widget-map", name: "touch-widget")
    }

    @MainActor
    func testSegmentEditingChapterPages() throws {
        try walkChapter(firstPageID: "guide-04-01-select", name: "segment-editing")
    }

    @MainActor
    private func walkChapter(firstPageID: String, name: String) throws {
        let language = ProcessInfo.processInfo.environment["HELP_FOCUSED_LANGUAGE"] ?? "en"
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchArguments.append(contentsOf: [
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "ko" ? "ko_KR" : "en_US"
        ])
        app.launchEnvironment["AISS_FORCE_HELP_SCREEN"] = "1"
        app.launchEnvironment["AISS_HELP_FOCUSED_PAGE"] = firstPageID
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.suppressRestoredCaptionQueuePreviewForUITests()
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "screen.help.focused").firstMatch.waitForExistence(timeout: 30),
            "focused Help did not open"
        )
        let next = app.descendants(matching: .any).matching(identifier: "button.help.guide.next").firstMatch
        var auditIssues: [String] = []
        var dynamicTypeIssues: [String] = []
        var knownExceptions: [String] = []
        var page = 0
        while true {
            page += 1
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = String(format: "%@-%@-%02d", name, language, page)
            shot.lifetime = .keepAlways
            add(shot)
            try app.performAccessibilityAudit(for: .all.subtracting(.dynamicType)) { issue in
                let element = issue.element.map { "\($0.identifier) '\($0.label)'" } ?? "-"
                let frame = issue.element.map { "\($0.frame)" } ?? "-"
                if self.isKnownSegmentChipDigitContrast(issue) {
                    knownExceptions.append("page \(page): \(element) frame=\(frame)")
                    return true
                }
                auditIssues.append("page \(page): \(issue.auditType) \(element) frame=\(frame) \(issue.compactDescription)")
                return true
            }
            if page == 1 {
                // The whole Help screen (header, sidebar, version line) uses fixed
                // font sizes, so Dynamic Type findings are app-wide and recorded
                // for ACTION_ITEMS rather than asserted per page.
                try app.performAccessibilityAudit(for: .dynamicType) { issue in
                    let element = issue.element.map { "\($0.identifier) '\($0.label)'" } ?? "-"
                    dynamicTypeIssues.append("\(element) \(issue.compactDescription)")
                    return true
                }
            }
            guard next.waitForExistence(timeout: 3), page < 60 else {
                print("[help-focused] next missing on page \(page)")
                let tree = XCTAttachment(string: app.debugDescription)
                tree.name = "\(name)-\(language)-tree-page-\(page)"
                tree.lifetime = .keepAlways
                add(tree)
                break
            }
            guard next.isEnabled else {
                print("[help-focused] next disabled on page \(page) (last page)")
                break
            }
            next.tap()
        }
        let summary = XCTAttachment(string: auditIssues.isEmpty ? "no audit issues" : auditIssues.joined(separator: "\n"))
        summary.name = "\(name)-\(language)-audit"
        summary.lifetime = .keepAlways
        add(summary)
        let dynamic = XCTAttachment(string: dynamicTypeIssues.joined(separator: "\n"))
        dynamic.name = "\(name)-\(language)-dynamic-type"
        dynamic.lifetime = .keepAlways
        add(dynamic)
        let known = XCTAttachment(string: knownExceptions.isEmpty ? "none" : knownExceptions.joined(separator: "\n"))
        known.name = "\(name)-\(language)-known-contrast-exceptions"
        known.lifetime = .keepAlways
        add(known)
        print("[help-focused] known_segment_chip_digit_contrast=\(knownExceptions.count)")
        print("[help-focused] dynamic_type_issues=\(dynamicTypeIssues.count)")
        print("[help-focused] chapter=\(name) language=\(language) pages=\(page) audit_issues=\(auditIssues.count)")
        XCTAssertTrue(auditIssues.isEmpty, "\(auditIssues.count) accessibility audit issue(s); see the \(name)-\(language)-audit attachment")
    }

    /// Known audit limit (HLPTW1029A section 14, decision b): the audit reads the
    /// background behind the moving segment-chip number as a false background and
    /// reports contrast on it, while the rendered pixels measure about 14.7:1. Only
    /// a one-or-two-digit contrast finding that is 14 pt or less tall is excused;
    /// every other finding still fails the page.
    @MainActor
    private func isKnownSegmentChipDigitContrast(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        guard issue.auditType.contains(.contrast), let element = issue.element else { return false }
        let label = element.label
        return label.count <= 2 && Int(label) != nil && element.frame.height <= 14
    }
}
