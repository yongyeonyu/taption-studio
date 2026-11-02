import XCTest

final class RandomizedInteractionSmokeUITests: XCTestCase {
    private struct SeededGenerator {
        private(set) var state: UInt64

        init(seed: UInt64) {
            state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
        }

        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }

        mutating func index(upperBound: Int) -> Int {
            guard upperBound > 0 else { return 0 }
            return Int(next() % UInt64(upperBound))
        }

        mutating func unit() -> CGFloat {
            CGFloat(next() % 10_000) / 10_000
        }
    }

    private struct TraceAction: Codable {
        let step: Int
        let kind: String
        let detail: String
    }

    private struct Trace: Codable {
        let schema: String
        let seed: UInt64
        let requestedSteps: Int
        let completedSteps: Int
        let finalState: String
        let failures: [String]
        let actions: [TraceAction]

        enum CodingKeys: String, CodingKey {
            case schema
            case seed
            case requestedSteps = "requested_steps"
            case completedSteps = "completed_steps"
            case finalState = "final_state"
            case failures
            case actions
        }
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testSeededPublicInteractionSmokeKeepsAppAlive() throws {
        let environment = ProcessInfo.processInfo.environment
        let seed = UInt64(environment["TAPTION_XCUI_RANDOM_SEED"] ?? "20260712") ?? 20_260_712
        let requestedSteps = min(
            max(Int(environment["TAPTION_XCUI_RANDOM_STEPS"] ?? "32") ?? 32, 12),
            200
        )
        var generator = SeededGenerator(seed: seed)
        var actions: [TraceAction] = []
        var failures: [String] = []

        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchArguments.append(
            contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        )
        app.launch()

        let editor = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 20), "Random smoke fixture did not reach editor")

        for step in 0..<requestedSteps {
            guard app.state == .runningForeground else {
                failures.append("app_left_foreground_at_step_\(step)")
                break
            }

            let action: TraceAction
            switch step % 4 {
            case 0:
                action = tapSafeVisibleButton(app: app, step: step, generator: &generator)
            case 1:
                action = tapCanvas(editor: editor, step: step, generator: &generator)
            case 2:
                action = swipeCanvas(editor: editor, step: step, generator: &generator)
            default:
                action = dismissOrNavigate(app: app, editor: editor, step: step, generator: &generator)
            }
            actions.append(action)

            if app.state != .runningForeground {
                failures.append("app_not_foreground_after_\(action.kind)_step_\(step)")
                break
            }
        }

        let trace = Trace(
            schema: "taption.randomized_ui_smoke.v1",
            seed: seed,
            requestedSteps: requestedSteps,
            completedSteps: actions.count,
            finalState: stateName(app.state),
            failures: failures,
            actions: actions
        )
        let traceData = try JSONEncoder.pretty.encode(trace)
        let traceAttachment = XCTAttachment(
            data: traceData,
            uniformTypeIdentifier: "public.json"
        )
        traceAttachment.name = "randomized-ui-smoke-trace"
        traceAttachment.lifetime = .keepAlways
        add(traceAttachment)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "randomized-ui-smoke-final"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        XCTAssertEqual(actions.count, requestedSteps, "Random smoke did not complete every step")
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: ","))
        XCTAssertEqual(app.state, .runningForeground, "Taption left the foreground")
    }

    @MainActor
    private func tapSafeVisibleButton(
        app: XCUIApplication,
        step: Int,
        generator: inout SeededGenerator
    ) -> TraceAction {
        let forbidden = [
            "Delete", "Remove", "Export", "Save", "Open", "Choose", "Photos", "File",
            "삭제", "제거", "내보내기", "저장", "열기", "선택", "사진", "파일"
        ]
        let candidates = app.buttons.allElementsBoundByIndex.filter { button in
            guard button.exists, button.isEnabled, button.isHittable else { return false }
            let label = button.label.trimmingCharacters(in: .whitespacesAndNewlines)
            return !label.isEmpty && !forbidden.contains { label.localizedCaseInsensitiveContains($0) }
        }
        guard !candidates.isEmpty else {
            return tapCanvas(editor: app, step: step, generator: &generator)
        }
        let button = candidates[generator.index(upperBound: min(candidates.count, 24))]
        let detail = button.identifier.isEmpty ? button.label : button.identifier
        button.tap()
        return TraceAction(step: step, kind: "button_tap", detail: detail)
    }

    @MainActor
    private func tapCanvas(
        editor: XCUIElement,
        step: Int,
        generator: inout SeededGenerator
    ) -> TraceAction {
        let x = 0.18 + generator.unit() * 0.64
        let y = 0.18 + generator.unit() * 0.64
        editor.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
        return TraceAction(
            step: step,
            kind: "canvas_tap",
            detail: String(format: "x=%.3f,y=%.3f", Double(x), Double(y))
        )
    }

    @MainActor
    private func swipeCanvas(
        editor: XCUIElement,
        step: Int,
        generator: inout SeededGenerator
    ) -> TraceAction {
        let direction = generator.index(upperBound: 4)
        switch direction {
        case 0:
            editor.swipeLeft(velocity: .fast)
        case 1:
            editor.swipeRight(velocity: .fast)
        case 2:
            editor.swipeUp(velocity: .fast)
        default:
            editor.swipeDown(velocity: .fast)
        }
        return TraceAction(
            step: step,
            kind: "canvas_swipe",
            detail: ["left", "right", "up", "down"][direction]
        )
    }

    @MainActor
    private func dismissOrNavigate(
        app: XCUIApplication,
        editor: XCUIElement,
        step: Int,
        generator: inout SeededGenerator
    ) -> TraceAction {
        for label in ["Cancel", "Close", "Done", "OK", "취소", "닫기", "완료", "확인"] {
            let button = app.buttons[label].firstMatch
            if button.exists, button.isHittable {
                button.tap()
                return TraceAction(step: step, kind: "dismiss_button", detail: label)
            }
        }
        return tapCanvas(editor: editor, step: step, generator: &generator)
    }

    private func stateName(_ state: XCUIApplication.State) -> String {
        switch state {
        case .notRunning:
            return "not_running"
        case .runningBackgroundSuspended:
            return "running_background_suspended"
        case .runningBackground:
            return "running_background"
        case .runningForeground:
            return "running_foreground"
        case .unknown:
            return "unknown"
        @unknown default:
            return "future_unknown"
        }
    }
}

private extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
