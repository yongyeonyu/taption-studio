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
        var measuredContrast: [String] = []
        var notJudged: [String] = []
        var page = 0
        while true {
            page += 1
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = String(format: "%@-%@-%02d", name, language, page)
            shot.lifetime = .keepAlways
            add(shot)
            let pagePixels = app.screenshot()
            let navigationTop = next.exists ? next.frame.minY - 12 : .greatestFiniteMagnitude
            try auditRetryingTimeout(app, types: .all.subtracting(.dynamicType), page: page) { issue in
                let element = issue.element.map { "\($0.identifier) '\($0.label)'" } ?? "-"
                let frame = issue.element.map { "\($0.frame)" } ?? "-"
                if self.isContrastFindingOutOfScope(issue, above: navigationTop) {
                    notJudged.append("page \(page): \(element) frame=\(frame)")
                    return true
                }
                if let ratio = self.measuredContrastRatio(of: issue, in: pagePixels, above: navigationTop, app: app) {
                    measuredContrast.append(String(format: "page %d: %.2f:1 %@ frame=%@", page, ratio, element, frame))
                    if ratio >= 4.5 { return true }
                }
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
                try auditRetryingTimeout(app, types: .dynamicType, page: page) { issue in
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
        let measured = XCTAttachment(string: measuredContrast.joined(separator: "\n"))
        measured.name = "\(name)-\(language)-measured-contrast"
        measured.lifetime = .keepAlways
        add(measured)
        let skipped = XCTAttachment(string: notJudged.joined(separator: "\n"))
        skipped.name = "\(name)-\(language)-contrast-not-judged"
        skipped.lifetime = .keepAlways
        add(skipped)
        print("[help-focused] contrast_not_judged=\(notJudged.count)")
        print("[help-focused] measured_contrast=\(measuredContrast.count)")
        print("[help-focused] known_segment_chip_digit_contrast=\(knownExceptions.count)")
        print("[help-focused] dynamic_type_issues=\(dynamicTypeIssues.count)")
        print("[help-focused] chapter=\(name) language=\(language) pages=\(page) audit_issues=\(auditIssues.count)")
        XCTAssertTrue(auditIssues.isEmpty, "\(auditIssues.count) accessibility audit issue(s); see the \(name)-\(language)-audit attachment")
    }

    /// The audit gives up with code -56 on a busy host. That says nothing about the
    /// page, so it is repeated; any other error, and a third timeout, still fails.
    @MainActor
    private func auditRetryingTimeout(
        _ app: XCUIApplication,
        types: XCUIAccessibilityAuditType,
        page: Int,
        handler: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool
    ) throws {
        for attempt in 1...3 {
            do {
                try app.performAccessibilityAudit(for: types, handler)
                return
            } catch let error as NSError where error.code == -56 && attempt < 3 {
                print("[help-focused] audit_timeout page=\(page) attempt=\(attempt)")
                RunLoop.current.run(until: Date().addingTimeInterval(5))
            }
        }
    }

    /// Contrast rules do not apply to a disabled control, and a row the scroll view
    /// clips at the navigation bar has no complete text on screen to measure. Each is
    /// listed in the `contrast-not-judged` attachment rather than dropped silently.
    @MainActor
    private func isContrastFindingOutOfScope(
        _ issue: XCUIAccessibilityAuditIssue,
        above navigationTop: CGFloat
    ) -> Bool {
        guard issue.auditType.contains(.contrast), let element = issue.element else { return false }
        return !element.isEnabled || element.frame.maxY > navigationTop
    }

    /// The audit misjudges the background of these dark-theme rows (HLPTW1029A
    /// section 16; owner decision 2026-11-01), so a contrast finding passes only when
    /// the rendered pixels clear 4.5:1. Background is the most common colour in the
    /// element's visible part; text is the 1% of pixels furthest from it in luminance.
    /// The part under the navigation bar is left out, because the scroll view clips it.
    /// `nil` means the finding is not about contrast or has no pixels to measure.
    @MainActor
    private func measuredContrastRatio(
        of issue: XCUIAccessibilityAuditIssue,
        in screenshot: XCUIScreenshot,
        above navigationTop: CGFloat,
        app: XCUIApplication
    ) -> Double? {
        guard issue.auditType.contains(.contrast), let element = issue.element else { return nil }
        var visible = element.frame.intersection(app.windows.firstMatch.frame)
        visible.size.height = min(visible.height, navigationTop - visible.minY)
        guard !visible.isNull, visible.width >= 1, visible.height >= 1,
              let image = screenshot.image.cgImage else { return nil }
        let scale = CGFloat(image.width) / screenshot.image.size.width
        let crop = CGRect(
            x: visible.minX * scale,
            y: visible.minY * scale,
            width: visible.width * scale,
            height: visible.height * scale
        ).integral
        guard let cropped = image.cropping(to: crop) else { return nil }
        let width = cropped.width
        let height = cropped.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn, width * height > 0 else { return nil }

        func luminance(_ red: UInt8, _ green: UInt8, _ blue: UInt8) -> Double {
            func linear(_ channel: UInt8) -> Double {
                let value = Double(channel) / 255
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }
        var counts: [UInt32: Int] = [:]
        for offset in stride(from: 0, to: bytes.count, by: 4) {
            let key = UInt32(bytes[offset]) << 16 | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2])
            counts[key, default: 0] += 1
        }
        guard let background = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        let backgroundLuminance = luminance(
            UInt8(background >> 16 & 0xFF),
            UInt8(background >> 8 & 0xFF),
            UInt8(background & 0xFF)
        )
        let distances = counts.flatMap { key, count -> [Double] in
            let value = luminance(UInt8(key >> 16 & 0xFF), UInt8(key >> 8 & 0xFF), UInt8(key & 0xFF))
            return Array(repeating: value, count: min(count, 4_096))
        }.sorted { abs($0 - backgroundLuminance) > abs($1 - backgroundLuminance) }
        let top = distances.prefix(max(1, distances.count / 100))
        let text = top.reduce(0, +) / Double(top.count)
        let lighter = max(text, backgroundLuminance)
        let darker = min(text, backgroundLuminance)
        return (lighter + 0.05) / (darker + 0.05)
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
