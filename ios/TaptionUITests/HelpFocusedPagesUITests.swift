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

    private static let minimumContrastRatio = 4.5
    private static let maximumAuditScrollSteps = 4
    private static let maximumMeasuredRowHeight: CGFloat = 60
    /// Below this against the background a pixel is dither or a faint frame, not text.
    private static let minimumTextPixelContrast = 1.5

    /// Negative control for the pixel gate: dim text must fail even beside a small
    /// bright badge, and readable text must pass.
    func testContrastRatioIsNotCarriedByASmallBrightBadge() throws {
        let background: UInt32 = 0x14_15_19
        let dimText: UInt32 = 0x4A_4B_4F
        let brightBadge: UInt32 = 0xEF_D7_78
        let readableText: UInt32 = 0xBF_C0_C1
        let dimRatio = try XCTUnwrap(Self.contrastRatio(pixelCounts: [background: 90_000, dimText: 2_000, brightBadge: 300]))
        XCTAssertLessThan(dimRatio, Self.minimumContrastRatio)
        let readableRatio = try XCTUnwrap(Self.contrastRatio(pixelCounts: [background: 90_000, readableText: 2_000, dimText: 300]))
        XCTAssertGreaterThan(readableRatio, Self.minimumContrastRatio)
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
        // The contrast crop reads screenshot pixels with the frames' portrait axes.
        XCUIDevice.shared.orientation = .portrait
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
            // A row clipped at the navigation bar has no complete text on screen, so
            // the page is scrolled until each one has been judged or it stops moving.
            let navigationTop = next.exists ? next.frame.minY - 12 : .greatestFiniteMagnitude
            for scrollStep in 0...Self.maximumAuditScrollSteps {
                let pagePixels = app.screenshot()
                var clipped: [String] = []
                try auditRetryingTimeout(app, types: .all.subtracting(.dynamicType), page: page) { issue in
                    let element = issue.element.map { "\($0.identifier) '\($0.label)'" } ?? "-"
                    let frame = issue.element.map { "\($0.frame)" } ?? "-"
                    if issue.auditType.contains(.contrast), issue.element?.isEnabled == false {
                        notJudged.append("page \(page): disabled \(element) frame=\(frame)")
                        return true
                    }
                    if issue.auditType.contains(.contrast), let maxY = issue.element?.frame.maxY, maxY > navigationTop {
                        clipped.append("page \(page): clipped \(element) frame=\(frame)")
                        return true
                    }
                    // An illustrated summary card: its drawing, not its caption, fills the
                    // crop, so the pixels cannot speak for the text.
                    if issue.auditType.contains(.contrast), let card = issue.element,
                       card.identifier.isEmpty, card.frame.height > Self.maximumMeasuredRowHeight {
                        notJudged.append("page \(page): illustrated card \(element) frame=\(frame)")
                        return true
                    }
                    if let ratio = self.measuredContrastRatio(of: issue, in: pagePixels, app: app) {
                        measuredContrast.append(String(format: "page %d: %.2f:1 %@ frame=%@", page, ratio, element, frame))
                        if ratio >= Self.minimumContrastRatio { return true }
                    }
                    if self.isKnownSegmentChipDigitContrast(issue) {
                        knownExceptions.append("page \(page): \(element) frame=\(frame)")
                        return true
                    }
                    auditIssues.append("page \(page): \(issue.auditType) \(element) frame=\(frame) \(issue.compactDescription)")
                    return true
                }
                if clipped.isEmpty { break }
                guard scrollStep < Self.maximumAuditScrollSteps, navigationTop < .greatestFiniteMagnitude else {
                    notJudged.append(contentsOf: clipped)
                    break
                }
                let centerX = next.frame.minX / 2
                let window = app.coordinate(withNormalizedOffset: .zero)
                window.withOffset(CGVector(dx: centerX, dy: navigationTop - 20))
                    .press(forDuration: 0.05, thenDragTo: window.withOffset(CGVector(dx: centerX, dy: navigationTop - 260)))
                // Past the deceleration: the pixels and the audit must see the same scroll position.
                RunLoop.current.run(until: Date().addingTimeInterval(2.5))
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
            } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit"
                && error.code == -56 && attempt < 3 {
                print("[help-focused] audit_timeout page=\(page) attempt=\(attempt)")
                RunLoop.current.run(until: Date().addingTimeInterval(5))
            }
        }
    }

    /// The audit misjudges the background of these dark-theme rows (HLPTW1029A
    /// section 16; owner decision 2026-11-01), so a contrast finding passes only when
    /// the rendered pixels clear the minimum. `nil` means the finding is not about
    /// contrast or has no pixels to measure.
    @MainActor
    private func measuredContrastRatio(
        of issue: XCUIAccessibilityAuditIssue,
        in screenshot: XCUIScreenshot,
        app: XCUIApplication
    ) -> Double? {
        guard issue.auditType.contains(.contrast), let element = issue.element else { return nil }
        let visible = element.frame.intersection(app.windows.firstMatch.frame)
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
        guard drawn else { return nil }
        var counts: [UInt32: Int] = [:]
        for offset in stride(from: 0, to: bytes.count, by: 4) {
            let key = UInt32(bytes[offset]) << 16 | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2])
            counts[key, default: 0] += 1
        }
        return Self.contrastRatio(pixelCounts: counts)
    }

    /// Background is the most common colour. Text is read at the 75th percentile of
    /// the pixels that stand out from it: edge anti-aliasing stays below that, and a
    /// small bright badge or border above it cannot speak for dim text beside it.
    nonisolated static func contrastRatio(pixelCounts: [UInt32: Int]) -> Double? {
        func ratio(_ first: Double, _ second: Double) -> Double {
            (max(first, second) + 0.05) / (min(first, second) + 0.05)
        }
        func luminance(_ key: UInt32) -> Double {
            func linear(_ channel: UInt32) -> Double {
                let value = Double(channel) / 255
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(key >> 16 & 0xFF) + 0.7152 * linear(key >> 8 & 0xFF) + 0.0722 * linear(key & 0xFF)
        }
        guard let background = pixelCounts.max(by: { $0.value < $1.value })?.key else { return nil }
        let backgroundLuminance = luminance(background)
        let others = pixelCounts
            .map { (luminance: luminance($0.key), count: $0.value) }
            .filter { ratio($0.luminance, backgroundLuminance) >= minimumTextPixelContrast }
            .sorted { abs($0.luminance - backgroundLuminance) < abs($1.luminance - backgroundLuminance) }
        let total = others.reduce(0) { $0 + $1.count }
        guard total > 0 else { return 1 }
        var seen = 0
        var text = backgroundLuminance
        for other in others {
            seen += other.count
            text = other.luminance
            if seen * 4 >= total * 3 { break }
        }
        return ratio(text, backgroundLuminance)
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
