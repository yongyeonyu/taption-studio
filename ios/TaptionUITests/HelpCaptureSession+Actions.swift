import XCTest

// Helpers shared by every capture script. None of them fails the XCTest: a
// missing control sets `failure` and returns false, so one broken step never
// stops the rest of a batch.

/// A control a callout points at.
enum HelpCaptureTarget: CustomStringConvertible {
    /// Largest element with this identifier.
    case id(String)
    /// Element with this identifier and accessibility label.
    case idLabel(String, String)
    /// Index-th (0-based, by position top-left first) element with this identifier.
    case nth(String, Int)
    /// Element with this exact label (any type), first in reading order.
    case label(String)
    /// Element with this identifier whose label starts with `prefix`.
    case idLabelPrefix(String, String)
    /// First element whose identifier starts with `prefix`.
    case idPrefix(String)
    /// Element with this identifier whose horizontal center is within `tolerance` of `x`.
    case nearX(String, CGFloat, CGFloat)
    /// Rectangle computed from app-reported numbers (for example a timeline
    /// handle placed from the playhead frame) where the accessibility frame of
    /// a scrolled timeline item is stale.
    case computed(String, (HelpCaptureSession) -> CGRect?)
    /// Fixed window rectangle (points). Used only where no element exists.
    case rect(CGRect)

    var description: String {
        switch self {
        case .id(let id): return "accessibility:\(id)"
        case .idLabel(let id, let label): return "accessibility:\(id)[\(label)]"
        case .nth(let id, let index): return "accessibility:\(id)#\(index)"
        case .label(let text): return "accessibility-label:\(text)"
        case .idLabelPrefix(let id, let prefix): return "accessibility:\(id)[\(prefix)...]"
        case .idPrefix(let prefix): return "accessibility:\(prefix)*"
        case .nearX(let id, _, _): return "accessibility:\(id)[near x]"
        case .computed(let name, _): return "computed:\(name)"
        case .rect: return "manual-rect"
        }
    }
}

extension HelpCaptureSession {
    nonisolated(unsafe) private static var cachedWindowSize: CGSize?

    /// Window size in points; queried once (a window query fails while the app is
    /// busy) and cached for the whole run, with the iPad Pro 13 size as fallback.
    var windowSize: CGSize {
        if let cached = Self.cachedWindowSize { return cached }
        let size = app.windows.firstMatch.frame.size
        if size.width > 0, size.height > 0 { Self.cachedWindowSize = size; return size }
        return CGSize(width: 1376, height: 1032)
    }

    // MARK: System alerts

    /// Dismisses a system permission alert (Photos, notifications ...) with its
    /// privacy-preserving button, so it never sits on a captured screen.
    @discardableResult
    func dismissSystemAlerts() -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.exists else { return false }
        for label in ["Don\u{2019}t Allow", "Don't Allow", "허용 안 함", "Not Now", "Cancel", "OK"] {
            let button = alert.buttons[label]
            if button.exists { button.tap(); log.append("dismissed system alert: \(label)"); pause(0.8); return true }
        }
        let buttons = alert.buttons
        if buttons.count > 0 { buttons.element(boundBy: buttons.count - 1).tap(); pause(0.8); return true }
        return false
    }

    // MARK: Lookup

    func frames(_ identifier: String) -> [CGRect] {
        app.descendants(matching: .any).matching(identifier: identifier)
            .allElementsBoundByIndex.map(\.frame)
            .filter { $0.width > 0 && $0.height > 0 }
    }

    /// Scripts name controls by their English accessibility label. In a Korean
    /// capture run (`HELP_CAPTURE_LANGUAGE=ko`) the same control carries the
    /// Korean template from `ko.lproj`, so the few labels the scripts rely on are
    /// mapped here instead of duplicating every script.
    func localizedCaptureLabel(_ english: String) -> String {
        guard ProcessInfo.processInfo.environment["HELP_CAPTURE_LANGUAGE"] == "ko" else { return english }
        if english == "Open as Queue" { return "대기열로 열기" }
        if let number = Self.number(in: english, prefix: "Subtitle ", suffix: ",") { return "자막 \(number)번," }
        if let number = Self.number(in: english, prefix: "Delete subtitle ", suffix: "") { return "자막 \(number)번 삭제" }
        return english
    }

    private static func number(in text: String, prefix: String, suffix: String) -> String? {
        guard text.hasPrefix(prefix), text.hasSuffix(suffix) else { return nil }
        let middle = text.dropFirst(prefix.count).dropLast(suffix.count)
        return !middle.isEmpty && middle.allSatisfy(\.isNumber) ? String(middle) : nil
    }

    func resolve(_ target: HelpCaptureTarget) -> CGRect? {
        switch target {
        case .id(let id):
            return frames(id).max { $0.width * $0.height < $1.width * $1.height }
        case .idLabel(let id, let label):
            return app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == %@ AND label == %@", id, localizedCaptureLabel(label)))
                .allElementsBoundByIndex.map(\.frame).first { $0.width > 0 }
        case .idLabelPrefix(let id, let prefix):
            return app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", id, localizedCaptureLabel(prefix)))
                .allElementsBoundByIndex.map(\.frame).first { $0.width > 0 }
        case .idPrefix(let prefix):
            return app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
                .allElementsBoundByIndex.map(\.frame).first { $0.width > 0 && $0.height > 0 }
        case .nth(let id, let index):
            let sorted = frames(id).sorted { ($0.minX, $0.minY) < ($1.minX, $1.minY) }
            return sorted.indices.contains(index) ? sorted[index] : nil
        case .label(let text):
            return app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", localizedCaptureLabel(text)))
                .allElementsBoundByIndex.map(\.frame)
                .filter { $0.width > 0 && $0.height > 0 }
                .sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }.first
        case .nearX(let id, let x, let tolerance):
            return frames(id).filter { abs($0.midX - x) <= tolerance }
                .sorted { abs($0.midX - x) < abs($1.midX - x) }.first
        case .computed(_, let compute):
            return compute(self)
        case .rect(let rect):
            return rect
        }
    }

    /// Pinch on a control (scale > 1 spreads).
    @discardableResult
    func pinch(_ identifier: String, scale: CGFloat, velocity: CGFloat) -> Bool {
        let element = element(identifier)
        guard element.waitForExistence(timeout: 8) else { return fail("not found: \(identifier)") }
        element.pinch(withScale: scale, velocity: velocity)
        log.append("pinch \(identifier) \(scale)")
        pause(0.5)
        return true
    }

    /// The part of `frame` inside the app window.
    func visible(_ frame: CGRect) -> CGRect {
        frame.intersection(CGRect(origin: .zero, size: windowSize))
    }

    // MARK: Metrics

    /// App-reported metrics plus values only the UI can know (popup, keyboard,
    /// edit mode, preview height, zoom).
    func fullMetrics() -> [String: Any] {
        let current = snapshot()
        var metrics = current.metrics
        // The marker preview is an always-present inline overlay, not a popup.
        let popups = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'popup.' AND identifier != 'popup.subtitle_editor_marker_preview'")).count
        metrics["popupOpen"] = popups > 0 ? 1 : 0
        let keyboardHeight = current.editor["layoutKeyboardHeight"] ?? 0
        metrics["keyboardVisible"] = (keyboardHeight > 0 || app.keyboards.count > 0) ? 1 : 0
        metrics["editMode"] = (current.editor["editingSession"] ?? 0) == 1 ? "text" : "none"
        if let probe = resolve(.id("VideoSurfaceDragOwnershipProbe")) {
            metrics["previewHeight"] = Int(probe.height.rounded())
        }
        if let fit = app.descendants(matching: .any).matching(identifier: "button.trackpad.fit_timeline")
            .firstMatch.value as? String,
           let percent = Int(fit.replacingOccurrences(of: "%", with: "")) {
            metrics["zoomPercent"] = percent
        }
        // Settings popup: the selected category button; the cache size shown in
        // Settings > System ("Temporary Files" value).
        if exists("popup.settings") {
            let categories = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'button.settings.category.'"))
                .allElementsBoundByIndex
            let selected = categories.first { $0.isSelected }
            metrics["settingsCategory"] = selected.map { String($0.identifier.dropFirst("button.settings.category.".count)) } ?? ""
            metrics["cacheBytes"] = cacheBytesShown()
        } else {
            metrics["settingsCategory"] = ""
            metrics["cacheBytes"] = lastCacheBytes
        }
        // Caption queue panel: one row per video; finished rows say so in their status.
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'row.batch_caption_queue.'")).count
        metrics["queueItemCount"] = rows
        let statuses = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'text.batch_caption_queue.item_status.'"))
            .allElementsBoundByIndex
        metrics["queueCompletedCount"] = statuses.filter {
            let label = $0.label.lowercased()
            return label.contains("done") || label.contains("complete") || label.contains("finished")
        }.count
        return metrics
    }

    nonisolated(unsafe) private static var cachedCacheBytes = 0
    private var lastCacheBytes: Int { Self.cachedCacheBytes }

    /// Parses the first "N KB/MB/GB" text inside the Settings popup.
    private func cacheBytesShown() -> Int {
        let texts = app.descendants(matching: .staticText)
            .matching(NSPredicate(format: "label MATCHES '.*[0-9][0-9.,]* ?(KB|MB|GB|bytes).*'"))
            .allElementsBoundByIndex
        guard let first = texts.first else { return Self.cachedCacheBytes }
        let label = first.label
        let pattern = try? NSRegularExpression(pattern: "([0-9][0-9.,]*) ?(KB|MB|GB|bytes)")
        guard let match = pattern?.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)),
              let numberRange = Range(match.range(at: 1), in: label),
              let unitRange = Range(match.range(at: 2), in: label),
              let number = Double(label[numberRange].replacingOccurrences(of: ",", with: "")) else {
            return Self.cachedCacheBytes
        }
        let multiplier: Double
        switch label[unitRange] {
        case "KB": multiplier = 1_000
        case "MB": multiplier = 1_000_000
        case "GB": multiplier = 1_000_000_000
        default: multiplier = 1
        }
        Self.cachedCacheBytes = Int(number * multiplier)
        return Self.cachedCacheBytes
    }

    func metric(_ name: String) -> Int? {
        (fullMetrics()[name] as? Int)
    }

    /// Polls until `condition` holds or the timeout passes.
    @discardableResult
    func wait(timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condition()
    }

    // MARK: Actions

    private func fail(_ message: String) -> Bool {
        failure = failure ?? message
        log.append("FAIL: \(message)")
        return false
    }

    func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// Taps the visible center of a control.
    @discardableResult
    func tap(_ target: HelpCaptureTarget, timeout: TimeInterval = 8) -> Bool {
        var frame: CGRect?
        wait(timeout: timeout) {
            frame = resolve(target)
            guard let current = frame else { return false }
            let area = visible(current)
            return area.width > 1 && area.height > 1
        }
        guard let found = frame else { return fail("not found: \(target)") }
        let area = visible(found)
        guard area.width > 1, area.height > 1 else { return fail("off screen: \(target)") }
        coordinate(x: area.midX, y: area.midY).tap()
        log.append("tap \(target)")
        pause(0.5)
        return true
    }

    @discardableResult
    func tap(_ identifier: String) -> Bool { tap(.id(identifier)) }

    /// Taps `inset` points inside the right edge of a wide control.
    @discardableResult
    func tapRightEdge(_ target: HelpCaptureTarget, inset: CGFloat = 40) -> Bool {
        guard let frame = resolve(target) else { return fail("not found: \(target)") }
        let area = visible(frame)
        coordinate(x: area.maxX - inset, y: area.midY).tap()
        log.append("tapRightEdge \(target)")
        pause(0.5)
        return true
    }

    func coordinate(x: CGFloat, y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /// Holds a finger on a point, then drags by `delta` (points). `slow` moves at
    /// a finger-like speed so the app sees many intermediate touch events.
    @discardableResult
    func drag(from point: CGPoint, by delta: CGVector, hold: TimeInterval = 0.08, slow: Bool = false) -> Bool {
        let start = coordinate(x: point.x, y: point.y)
        let end = coordinate(x: point.x + delta.dx, y: point.y + delta.dy)
        if slow {
            start.press(forDuration: hold, thenDragTo: end, withVelocity: XCUIGestureVelocity(120), thenHoldForDuration: 0.3)
        } else {
            start.press(forDuration: hold, thenDragTo: end)
        }
        log.append("drag \(point) by \(delta) hold \(hold) slow \(slow)")
        pause(0.4)
        return true
    }

    /// Drags starting at the center of a control.
    @discardableResult
    func drag(_ target: HelpCaptureTarget, by delta: CGVector, hold: TimeInterval = 0.08, slow: Bool = false) -> Bool {
        pause(1.0) // the timeline finishes scrolling to the playhead first
        var found: CGRect?
        wait(timeout: 5) { found = resolve(target); return found != nil }
        guard let frame = found else { return fail("not found: \(target)") }
        let area = visible(frame)
        guard area.width > 1 else { return fail("off screen: \(target)") }
        return drag(from: CGPoint(x: area.midX, y: area.midY), by: delta, hold: hold, slow: slow)
    }

    /// Taps a control with several fingers at once (two-finger tap = undo on the
    /// touch widget, three-finger tap = redo).
    @discardableResult
    func multiTap(_ target: HelpCaptureTarget, touches: Int) -> Bool {
        guard let frame = resolve(target) else { return fail("not found: \(target)") }
        let area = visible(frame)
        guard area.width > 1 else { return fail("off screen: \(target)") }
        let query = app.descendants(matching: .any).matching(identifier: targetIdentifier(target) ?? "")
        let element = query.firstMatch
        if element.exists {
            element.tap(withNumberOfTaps: 1, numberOfTouches: touches)
        } else {
            return fail("multi-touch needs an element: \(target)")
        }
        log.append("multiTap \(target) touches \(touches)")
        pause(0.8)
        return true
    }

    private func targetIdentifier(_ target: HelpCaptureTarget) -> String? {
        switch target {
        case .id(let id), .idLabel(let id, _), .idLabelPrefix(let id, _), .nth(let id, _), .nearX(let id, _, _): return id
        case .idPrefix(let prefix):
            return app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch.identifier
        default: return nil
        }
    }

    @discardableResult
    func doubleTap(_ target: HelpCaptureTarget) -> Bool {
        guard let frame = resolve(target) else { return fail("not found: \(target)") }
        let area = visible(frame)
        guard area.width > 1 else { return fail("off screen: \(target)") }
        coordinate(x: area.midX, y: area.midY).doubleTap()
        log.append("doubleTap \(target)")
        pause(0.6)
        return true
    }

    /// Moves the first slider whose label contains `text` to `position` (0...1).
    @discardableResult
    func setSlider(labelContains text: String, to position: CGFloat) -> Bool {
        let slider = app.sliders.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        guard slider.waitForExistence(timeout: 5) else { return fail("slider not found: \(text)") }
        slider.adjust(toNormalizedSliderPosition: position)
        log.append("slider \(text) -> \(position)")
        pause(0.6)
        return true
    }

    /// Types into the first text field whose identifier starts with `prefix`.
    @discardableResult
    func type(_ text: String, intoFieldPrefix prefix: String) -> Bool {
        let field = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND (elementType == 49 OR elementType == 50)", prefix))
            .firstMatch
        guard field.waitForExistence(timeout: 5) else { return fail("field not found: \(prefix)") }
        field.tap()
        pause(0.4)
        field.typeText(text)
        log.append("type '\(text)' into \(prefix)")
        pause(0.4)
        return true
    }

    /// Swipes up inside `container` until an element with `prefix` is fully on screen.
    func scrollIntoView(prefix: String, container: String, maxSwipes: Int = 6) {
        let box = app.descendants(matching: .any).matching(identifier: container).firstMatch
        for _ in 0..<maxSwipes {
            if let frame = resolve(.idPrefix(prefix)), visible(frame).height >= frame.height - 1 { return }
            if box.exists { box.swipeUp() } else { app.swipeUp() }
            pause(0.6)
        }
    }

    /// Presses a hardware-keyboard key (the simulator routes it like an external
    /// keyboard). `key` is a character or an `XCUIKeyboardKey` raw value.
    func key(_ key: String, _ modifiers: XCUIElement.KeyModifierFlags = []) {
        app.typeKey(key, modifierFlags: modifiers)
        log.append("key \(key) modifiers \(modifiers.rawValue)")
        pause(0.6)
    }

    @discardableResult
    func longPress(_ target: HelpCaptureTarget, seconds: TimeInterval) -> Bool {
        guard let frame = resolve(target) else { return fail("not found: \(target)") }
        let area = visible(frame)
        guard area.width > 1 else { return fail("off screen: \(target)") }
        coordinate(x: area.midX, y: area.midY).press(forDuration: seconds)
        log.append("longPress \(target) \(seconds)s")
        pause(0.5)
        return true
    }

    /// Saves the hierarchy and a screenshot into the step folder (for scripts that
    /// need to learn the controls of a screen).
    func note(_ name: String) {
        guard let directory = outDirectory else { return }
        try? dump(to: directory.appendingPathComponent("\(name).txt"))
        try? save(screenshotPNG(), to: directory.appendingPathComponent("\(name).png"))
    }

    /// The status log line, for failure reasons.
    func statusLogText() -> String {
        let label = element("label.status_log").label
        return label.isEmpty ? "(empty)" : label
    }

    func exists(_ identifier: String) -> Bool {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch.exists
    }

    @discardableResult
    func waitFor(_ identifier: String, timeout: TimeInterval = 10) -> Bool {
        let found = wait(timeout: timeout) { exists(identifier) }
        return found ? true : fail("never appeared: \(identifier)")
    }

    /// Opens the bundled example video the way a reader does: Help, then the
    /// "Open the example video" button of the first guide step.
    @discardableResult
    func openExampleThroughHelp() -> Bool {
        guard tap("button.help") else { return false }
        guard waitFor("button.help.guide.open_sample", timeout: 15) else { return false }
        // The page can be taller than the screen (picture first): scroll to the button.
        for _ in 0..<6 {
            if let frame = resolve(.id("button.help.guide.open_sample")),
               visible(frame).height >= frame.height - 1 { break }
            app.swipeUp()
            pause(0.6)
        }
        guard tap("button.help.guide.open_sample") else { return false }
        let loaded = wait(timeout: 40) { (metric("clipCount") ?? 0) > 0 && (metric("playheadFrame") != nil) }
        pause(2.0)
        return loaded ? true : fail("example video never opened")
    }

    /// Presses a transport "next/previous" control `count` times.
    func press(_ identifier: String, times count: Int) {
        for _ in 0..<count { _ = tap(.id(identifier), timeout: 4) }
    }

    func saveDiagnosticScreens(to directory: URL) {
        let appShot = app.screenshot()
        let screenShot = XCUIScreen.main.screenshot()
        try? appShot.pngRepresentation.write(to: directory.appendingPathComponent("diag-app.png"))
        try? screenShot.pngRepresentation.write(to: directory.appendingPathComponent("diag-screen.png"))
        let info = "app \(appShot.image.size) scale \(appShot.image.scale) screen \(screenShot.image.size) "
            + "scale \(screenShot.image.scale) orientation \(XCUIDevice.shared.orientation.rawValue) "
            + "window \(windowSize)"
        try? info.write(to: directory.appendingPathComponent("diag.txt"), atomically: true, encoding: .utf8)
    }
}
