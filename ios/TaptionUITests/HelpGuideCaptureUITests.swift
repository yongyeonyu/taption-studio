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
final class HelpGuideCaptureUITests: XCTestCase {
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
        guard let state = Self.environment["HELP_CAPTURE_PROBE_STATE"], !state.isEmpty else {
            throw XCTSkip("HELP_CAPTURE_PROBE_STATE not set")
        }
        let out = Self.outputDirectory.appendingPathComponent("probe-\(state)", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let app = HelpCaptureSession.launch(startState: state)
        let session = HelpCaptureSession(app: app, test: self)
        XCTAssertTrue(session.waitReady(timeout: 90), "start state \(state) never became ready")
        try session.dump(to: out.appendingPathComponent("00-ready.txt"))
        try session.save(session.screenshotPNG(), to: out.appendingPathComponent("00-ready.png"))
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

    init(app: XCUIApplication, test: XCTestCase) {
        self.app = app
        self.test = test
    }

    static func launch(startState: String) -> XCUIApplication {
        let app = XCUIApplication()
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
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "1"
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
            for part in value.components(separatedBy: ",") {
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
            let current = snapshot()
            if current.ready { settle(); return true }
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

    func screenshotPNG() -> Data { app.screenshot().pngRepresentation }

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
