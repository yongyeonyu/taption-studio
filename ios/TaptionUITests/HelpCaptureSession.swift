import XCTest

// Shared XCUITest launch helper for the chapter start states
// (`AISS_HELP_START_STATE`, a `.finalier` package the app builds itself):
// launches the app on a start state, waits until the app reports ready and
// reads the app's own state metrics. Used by the Help and settings UI tests.
//
// `xcodebuild` forwards only `TEST_RUNNER_`-prefixed variables, the helper
// reads the unprefixed names (`HELP_CAPTURE_SURFACE`, `HELP_CAPTURE_LANGUAGE`,
// `HELP_CAPTURE_REBUILD`, `HELP_CAPTURE_START_DIR`, `HELP_CAPTURE_APP_ENV_*`).

struct HelpCaptureMetricsSnapshot {
    var ready = false
    var error = ""
    var metrics: [String: Any] = [:]
    /// Extra values parsed from the editor's own diagnostics value.
    var editor: [String: Int] = [:]
}

final class HelpCaptureSession {
    static let statePrefix = "help_capture_state:"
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
        if status.exists, let value = status.value as? String, value.hasPrefix(Self.statePrefix) {
            let json = String(value.dropFirst(Self.statePrefix.count))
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
