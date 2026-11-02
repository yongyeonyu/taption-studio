import XCTest

// HLP015G503 Phase 2: Help guide capture driver (iPad simulator).
//
// For each requested guide step the driver launches the real app on the
// step's chapter start state (`AISS_HELP_START_STATE`, a `.finalier` package
// the app builds itself), waits until the app reports ready, reads the app's
// own state metrics, takes the "before" screenshot, performs the scripted
// action, takes the "after" screenshot, reads the metrics again and writes
// `<out>/<stepID>/{before.png,after.png,capture.json}`. Callout positions are
// the accessibility frames of the real controls. Nothing is typed by hand:
// a step whose action cannot be driven writes `capture.json` with
// `"status": "needs-device"` or `"blocked"` and a reason, and no images.
//
// Driven by `ios/Reports/HLP015G503/run-capture.zsh`; `xcodebuild` forwards
// only `TEST_RUNNER_`-prefixed variables, the test reads the unprefixed names:
//   HELP_CAPTURE_OUT          output directory (host path)
//   HELP_CAPTURE_STEPS        comma list of step ids, or `chapter:N`, or `all`
//   HELP_CAPTURE_PROBE_STATE  probe mode: start-state id to dump
//   HELP_CAPTURE_PROBE_TAPS   probe mode: comma list of identifiers to tap, in order
class HelpGuideCaptureUITests: XCTestCase {
    static let statePrefix = "help_capture_state:"

    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: Environment

    static var environment: [String: String] { ProcessInfo.processInfo.environment }

    static var outputDirectory: URL {
        URL(fileURLWithPath: environment["HELP_CAPTURE_OUT"]
            ?? NSTemporaryDirectory() + "help-capture", isDirectory: true)
    }

    // MARK: Probe

    @MainActor
    func testProbeStartState() throws {
        guard let states = Self.environment["HELP_CAPTURE_PROBE_STATE"], !states.isEmpty else {
            throw XCTSkip("HELP_CAPTURE_PROBE_STATE not set")
        }
        for state in states.split(separator: ",").map(String.init) {
            try probe(state: state)
        }
    }

    @MainActor
    private func probe(state: String) throws {
        let out = Self.outputDirectory.appendingPathComponent("probe-\(state)", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let app = HelpCaptureSession.launch(startState: state)
        let session = HelpCaptureSession(app: app, test: self)
        XCTAssertTrue(session.waitReady(timeout: 90), "start state \(state) never became ready")
        try session.dump(to: out.appendingPathComponent("00-ready.txt"))
        try session.save(session.screenshotPNG(), to: out.appendingPathComponent("00-ready.png"))
        try? JSONSerialization.data(
            withJSONObject: ["metrics": session.snapshot().metrics, "editor": session.snapshot().editor],
            options: [.prettyPrinted, .sortedKeys]
        ).write(to: out.appendingPathComponent("00-metrics.json"))
        let taps = (Self.environment["HELP_CAPTURE_PROBE_TAPS"] ?? "")
            .split(separator: ",").map(String.init).filter { !$0.isEmpty }
        for (offset, identifier) in taps.enumerated() {
            let label = String(format: "%02d", offset + 1)
            let element = session.element(identifier)
            if element.waitForExistence(timeout: 8) {
                element.tap()
                session.settle()
            } else {
                try? "missing: \(identifier)".write(
                    to: out.appendingPathComponent("\(label)-missing.txt"), atomically: true, encoding: .utf8
                )
            }
            try session.dump(to: out.appendingPathComponent("\(label)-\(identifier).txt"))
            try session.save(session.screenshotPNG(), to: out.appendingPathComponent("\(label)-\(identifier).png"))
        }
        app.terminate()
    }
}

extension HelpGuideCaptureUITests {
    /// Captures one step when it is part of `HELP_CAPTURE_STEPS`; skips otherwise.
    /// The generated per-step test methods (`HelpGuideStepCaptureUITests`) call this,
    /// so a crash or failure in one step never stops the others.
    @MainActor
    func captureStep(_ id: String) throws {
        guard let request = Self.environment["HELP_CAPTURE_STEPS"], !request.isEmpty else {
            throw XCTSkip("HELP_CAPTURE_STEPS not set")
        }
        guard HelpCaptureScripts.resolve(request).contains(id) else {
            throw XCTSkip("\(id) not requested")
        }
        guard let script = HelpCaptureScripts.all[id] else {
            try HelpCaptureRecorder.writeUnscripted(stepID: id)
            return
        }
        run(script, isFirst: Self.environment["HELP_CAPTURE_DIAG"] == "1")
    }

    @MainActor
    private func run(_ script: HelpCaptureScript, isFirst: Bool) {
        let out = Self.outputDirectory.appendingPathComponent(script.id, isDirectory: true)
        try? FileManager.default.removeItem(at: out)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var record = HelpCaptureRecord(stepID: script.id, startState: script.startState)
        // Written first: if the app or the query layer dies mid-step, the folder
        // still says so instead of looking untouched.
        record.status = "interrupted"
        record.reason = "the app or the UI-test connection ended before the step finished"
        record.write(to: out)
        if let reason = script.needsDevice {
            record.status = "needs-device"
            record.reason = reason
            record.write(to: out)
            return
        }
        var launched: HelpCaptureSession?
        var attempts: [String] = []
        for attempt in 1...3 {
            if attempt > 1 { RunLoop.current.run(until: Date().addingTimeInterval(4)) }
            let app = HelpCaptureSession.launch(startState: script.startState)
            let candidate = HelpCaptureSession(app: app, test: self)
            if candidate.waitReady(timeout: 75) { launched = candidate; break }
            let state = candidate.snapshot()
            attempts.append("attempt \(attempt): ready=\(state.ready) error='\(state.error)' metrics=\(state.metrics.count)")
            try? candidate.save(candidate.screenshotPNG(), to: out.appendingPathComponent("notready-\(attempt).png"))
            try? candidate.dump(to: out.appendingPathComponent("notready-\(attempt).txt"))
            app.terminate()
        }
        guard let session = launched else {
            record.status = "blocked"
            record.reason = "start state \(script.startState) never became ready"
            record.log = attempts
            record.write(to: out)
            return
        }
        let app = session.app
        defer { app.terminate() }
        session.outDirectory = out
        do {
            script.setup(session)
            session.settle()
            if let reason = session.failure {
                record.status = "blocked"
                record.reason = "setup failed: \(reason)"
                record.log = session.log
                try? session.save(session.screenshotPNG(), to: out.appendingPathComponent("failure.png"))
                record.write(to: out)
                return
            }
            record.window = session.windowSize
            record.cropTop = HelpCaptureSession.cropTop
            if isFirst { session.saveDiagnosticScreens(to: out) }

            record.before = session.fullMetrics()
            let beforeTargets = script.callouts.map { session.resolve($0) }
            try session.save(session.screenshotPNG(), to: out.appendingPathComponent("before.png"))
            try? session.dump(to: out.appendingPathComponent("before.txt"))

            let ok = script.action(session)
            session.settle(seconds: script.settleSeconds)
            record.log = session.log
            if !ok {
                record.status = "blocked"
                record.reason = session.failure ?? "action did not complete"
                try? session.save(session.screenshotPNG(), to: out.appendingPathComponent("failure.png"))
                try? session.dump(to: out.appendingPathComponent("failure.txt"))
                record.after = session.fullMetrics()
                record.write(to: out)
                return
            }
            record.after = session.fullMetrics()
            if !script.expectChange.isEmpty {
                let changed = script.expectChange.contains { name in
                    "\(record.before[name] ?? "nil")" != "\(record.after[name] ?? "nil")"
                }
                if !changed {
                    record.status = "blocked"
                    record.reason = "action had no observable effect on \(script.expectChange)"
                    try? session.save(session.screenshotPNG(), to: out.appendingPathComponent("failure.png"))
                    try? session.dump(to: out.appendingPathComponent("failure.txt"))
                    record.write(to: out)
                    return
                }
            }
            // A callout missing before the action is looked up after it.
            let afterTargets = script.callouts.map { session.resolve($0) }
            record.callouts = zip(beforeTargets, afterTargets).enumerated().compactMap { offset, pair in
                guard pair.0 != nil || pair.1 != nil else { return nil }
                return HelpCaptureRecord.Callout(
                    number: offset + 1, before: pair.0, after: pair.1, source: script.callouts[offset].description
                )
            }
            if record.callouts.count != script.callouts.count {
                record.warnings.append("callout target not found: \(script.callouts.count - record.callouts.count)")
            }
            try session.save(session.screenshotPNG(), to: out.appendingPathComponent("after.png"))
            try? session.dump(to: out.appendingPathComponent("after.txt"))
            record.status = "captured"
            record.reason = ""
        } catch {
            record.status = "blocked"
            record.reason = "driver error: \(error)"
        }
        record.write(to: out)
    }
}

struct HelpCaptureRecord {
    struct Callout { let number: Int; let before: CGRect?; let after: CGRect?; let source: String }
    let stepID: String
    let startState: String
    var status = "pending"
    var reason = ""
    var window = CGSize.zero
    var cropTop: CGFloat = 0
    var before: [String: Any] = [:]
    var after: [String: Any] = [:]
    var callouts: [Callout] = []
    var warnings: [String] = []
    var log: [String] = []

    init(stepID: String, startState: String) {
        self.stepID = stepID
        self.startState = startState
    }

    func write(to directory: URL) {
        let object: [String: Any] = [
            "stepID": stepID, "startState": startState, "status": status, "reason": reason,
            "window": ["width": window.width, "height": window.height],
            "cropTop": cropTop,
            "before": before, "after": after,
            "callouts": callouts.map { callout -> [String: Any] in
                func box(_ rect: CGRect?) -> Any {
                    guard let rect else { return NSNull() }
                    return ["x": rect.minX, "y": rect.minY, "w": rect.width, "h": rect.height]
                }
                return ["number": callout.number, "source": callout.source,
                        "before": box(callout.before), "after": box(callout.after)]
            },
            "warnings": warnings, "log": log
        ]
        if let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: directory.appendingPathComponent("capture.json"), options: .atomic)
        }
    }
}

enum HelpCaptureRecorder {
    static func writeUnscripted(stepID: String) throws {
        let out = HelpGuideCaptureUITests.outputDirectory.appendingPathComponent(stepID, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var record = HelpCaptureRecord(stepID: stepID, startState: "")
        record.status = "unscripted"
        record.reason = "no capture script yet"
        record.write(to: out)
    }
}

// MARK: - Session

struct HelpCaptureMetricsSnapshot {
    var ready = false
    var error = ""
    var metrics: [String: Any] = [:]
    /// Extra values parsed from the editor's own diagnostics value.
    var editor: [String: Int] = [:]
}

final class HelpCaptureSession {
    let app: XCUIApplication
    unowned let test: XCTestCase
    /// Status-bar strip above the app content (points); cropped from every image.
    static let cropTop: CGFloat = 32
    var log: [String] = []
    var failure: String?
    var outDirectory: URL?

    init(app: XCUIApplication, test: XCTestCase) {
        self.app = app
        self.test = test
    }

    static func launch(startState: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        let env = ProcessInfo.processInfo.environment
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = env["HELP_CAPTURE_SURFACE"] ?? "release"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        // Skips the launch splash so the first frame is the real screen.
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = startState
        // Packages are built once per directory and reused; rebuilding on every
        // launch pushed the slow simulator past the app's ready deadline.
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = env["HELP_CAPTURE_REBUILD"] == "1" ? "1" : "0"
        if let directory = env["HELP_CAPTURE_START_DIR"], !directory.isEmpty {
            app.launchEnvironment["AISS_HELP_START_STATE_DIR"] = directory
        }
        for (key, value) in env where key.hasPrefix("HELP_CAPTURE_APP_ENV_") {
            app.launchEnvironment[String(key.dropFirst("HELP_CAPTURE_APP_ENV_".count))] = value
        }
        let language = env["HELP_CAPTURE_LANGUAGE"] ?? "en"
        app.launchArguments.append(contentsOf: [
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "ko" ? "ko_KR" : "en_US"
        ])
        app.launch()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        return app
    }

    // MARK: Lookup

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    // MARK: State

    func snapshot() -> HelpCaptureMetricsSnapshot {
        var result = HelpCaptureMetricsSnapshot()
        let status = element("status.beta_device_test")
        if status.exists, let value = status.value as? String, value.hasPrefix(HelpGuideCaptureUITests.statePrefix) {
            let json = String(value.dropFirst(HelpGuideCaptureUITests.statePrefix.count))
            if let data = json.data(using: .utf8),
               let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                result.ready = object["ready"] as? Bool ?? false
                result.error = object["error"] as? String ?? ""
                result.metrics = object["metrics"] as? [String: Any] ?? [:]
            }
        }
        let editor = element("screen.editor")
        if editor.exists, let value = editor.value as? String {
            for part in value.components(separatedBy: "|") {
                let pieces = part.trimmingCharacters(in: .whitespaces).split(separator: " ")
                if pieces.count == 2, let number = Int(pieces[1]) {
                    result.editor[String(pieces[0])] = number
                }
            }
        }
        return result
    }

    func waitReady(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            dismissSystemAlerts()
            let current = snapshot()
            if current.ready { dismissSystemAlerts(); settle(); return true }
            if !current.error.isEmpty { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        return false
    }

    /// Lets animations finish and waits until the reported state stops changing.
    func settle(seconds: TimeInterval = 0.8) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
        var previous = NSDictionary(dictionary: snapshot().metrics)
        for _ in 0..<6 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            let current = NSDictionary(dictionary: snapshot().metrics)
            if current == previous { return }
            previous = current
        }
    }

    // MARK: Output

    /// Upright landscape PNG of the whole screen. The simulator framebuffer is
    /// portrait with the landscape UI rotated inside it, so the pixels are
    /// turned by the device orientation; the result matches the window frame
    /// (points x scale) that callout coordinates use.
    func screenshotPNG() -> Data {
        dismissSystemAlerts()
        let shot = XCUIScreen.main.screenshot()
        guard let cg = shot.image.cgImage else { return shot.pngRepresentation }
        let landscapeWindow = windowSize.width > windowSize.height
        var orientation: UIImage.Orientation = .up
        if landscapeWindow && cg.height > cg.width {
            orientation = XCUIDevice.shared.orientation == .landscapeRight ? .right : .left
        }
        let oriented = UIImage(cgImage: cg, scale: 1, orientation: orientation)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: oriented.size, format: format)
        return renderer.pngData { _ in oriented.draw(at: .zero) }
    }

    func save(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }

    func dump(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try app.debugDescription.write(to: url, atomically: true, encoding: .utf8)
    }
}
