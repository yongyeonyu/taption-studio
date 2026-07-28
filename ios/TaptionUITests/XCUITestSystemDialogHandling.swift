import XCTest

/// Shared system-dialog / permission handling for the real-touch lane so an
/// unattended host-driven run never stalls on an iOS permission or system
/// alert.
///
/// Coverage is honest and layered:
///   * The app's own first-launch "Allow Folder Access" prompt is suppressed by
///     the `AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT` launch env (set by
///     `applyTaptionTestDefaults()` and by `run_all_taption_tests.sh`).
///   * Host-side Automation Mode (the gate that blocks XCUITest touch injection
///     on a physical device) is enabled out-of-band by
///     `Scripts/enable_xcui_host_automation.sh` and verified by the run script's
///     preflight — it is a Mac/device setup step, not something a test can do.
///   * Any *system* alert that still appears mid-run (a Files/Photos picker
///     permission, "Allow", "OK", "Select") is dismissed by the interruption
///     monitor below. UI interruption monitors only fire on the NEXT
///     interaction with the app, so callers must perform a benign tap after
///     arming it (the lane's first real gesture already does this).
extension XCTestCase {
    /// Common affirmative button labels on iOS system alerts / pickers.
    private static let systemDialogAllowLabels = [
        "Allow", "Allow Access to All Photos", "OK", "Select", "Continue",
        "허용", "확인", "선택",
    ]

    /// Arm a monitor that taps through any system permission/alert that appears
    /// during the test. Returns the registration token (kept alive by XCTest).
    @discardableResult
    func installSystemDialogAllowMonitor() -> NSObjectProtocol {
        return addUIInterruptionMonitor(withDescription: "system-dialog-allow") { element in
            for label in Self.systemDialogAllowLabels {
                let button = element.buttons[label]
                if button.exists && button.isHittable {
                    button.tap()
                    return true
                }
            }
            return false
        }
    }
}

extension XCUIApplication {
    /// Centralizes the launch flags every real-touch test needs to run
    /// unattended and deterministically (internal channel + suppressed
    /// folder prompt + fixed en-US locale). Opt-in — existing tests that set
    /// these inline keep working; new tests call this first.
    func applyTaptionTestDefaults() {
        launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
    }
}

// MARK: - Live playhead time/frame seam

/// The product renders ONE time/frame widget, and its location is a user
/// setting (`EditorInterfaceSettings.timeFrameWidgetLocation`). The current
/// default is `.playhead`, which publishes `widget.playhead.time_frame`
/// (`TimelinePlayheadView.PlayheadTimeFrameWidget`); the video-panel badge
/// `label.video.time` (`VideoPlayerPanelOverlays.PlaybackPositionBadgeView`)
/// only exists while the setting is `.videoWidget`.
///
/// A harness that hard-codes `label.video.time` therefore reports "Missing
/// video time label" on a default-configured device even though the product is
/// correct. Every lane must resolve whichever seam the live configuration
/// publishes.
enum TaptionPlayheadTimeSeam {
    static let playheadWidgetIdentifier = "widget.playhead.time_frame"
    static let videoBadgeIdentifier = "label.video.time"

    static func element(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR identifier == %@",
                playheadWidgetIdentifier,
                videoBadgeIdentifier
            )
        ).firstMatch
    }

    /// Which seam actually resolved, for failure text and attachments.
    static func resolvedSeamDescription(in app: XCUIApplication) -> String {
        let playhead = app.descendants(matching: .any)[playheadWidgetIdentifier].firstMatch
        let badge = app.descendants(matching: .any)[videoBadgeIdentifier].firstMatch
        return "playhead_widget=\(playhead.exists) video_badge=\(badge.exists)"
    }
}

extension XCTestCase {
    /// Bounded wait that reports the MEASURED wait back to the caller so a
    /// failure message can separate "never happened" from "happened later than
    /// the harness budget". Never unwraps optimistically.
    @discardableResult
    func waitForHarnessCondition(
        timeout: TimeInterval,
        pollInterval: TimeInterval = 0.05,
        _ condition: () -> Bool
    ) -> (satisfied: Bool, waitedSeconds: Double) {
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() {
                return (true, ProcessInfo.processInfo.systemUptime - started)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(pollInterval))
        }
        let satisfied = condition()
        return (satisfied, ProcessInfo.processInfo.systemUptime - started)
    }

    /// Waits for the live playhead time/frame seam and fails as a HARNESS
    /// precondition (naming both candidate identifiers) instead of asserting a
    /// stale one.
    @discardableResult
    func waitForPlayheadTimeLabel(
        _ app: XCUIApplication,
        timeout: TimeInterval = 30,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        let element = TaptionPlayheadTimeSeam.element(in: app)
        let outcome = waitForHarnessCondition(timeout: timeout) { element.exists }
        XCTAssertTrue(
            outcome.satisfied,
            "\(step): missing live playhead time seam after "
                + String(format: "%.2f", outcome.waitedSeconds)
                + "s; expected \(TaptionPlayheadTimeSeam.playheadWidgetIdentifier) "
                + "(default) or \(TaptionPlayheadTimeSeam.videoBadgeIdentifier) "
                + "(videoWidget setting); \(TaptionPlayheadTimeSeam.resolvedSeamDescription(in: app))",
            file: file,
            line: line
        )
        return element
    }
}

// MARK: - Trackpad special control set

/// The trackpad special grid publishes DIFFERENT controls per mode
/// (`TrackpadSpecialTouchAreaView.scriptKeyRows`):
///   * normal            -> previous / next / playback / repeat
///   * text-routed edit  -> backspace / space / cursor_left / cursor_right
///
/// Requiring `button.trackpad.special.next` unconditionally therefore fails the
/// moment a lane forces the timeline navigation overlay or enters editing.
enum TaptionTrackpadSpecialControlSet: String {
    case normal
    case editing
    case missing
}

extension XCTestCase {
    func trackpadSpecialControlSet(
        in app: XCUIApplication
    ) -> TaptionTrackpadSpecialControlSet {
        let next = app.descendants(matching: .any)["button.trackpad.special.next"].firstMatch
        if next.exists { return .normal }
        let cursorRight = app.descendants(matching: .any)["button.trackpad.special.cursor_right"].firstMatch
        if cursorRight.exists { return .editing }
        return .missing
    }

    /// Waits until EITHER control set is live and returns which one. Fails as a
    /// harness precondition naming both sets when neither appears.
    @discardableResult
    func waitForTrackpadSpecialControlSet(
        in app: XCUIApplication,
        timeout: TimeInterval = 30,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> TaptionTrackpadSpecialControlSet {
        var resolved: TaptionTrackpadSpecialControlSet = .missing
        let outcome = waitForHarnessCondition(timeout: timeout) {
            resolved = trackpadSpecialControlSet(in: app)
            return resolved != .missing
        }
        XCTAssertTrue(
            outcome.satisfied,
            "\(step): no trackpad special control set became live after "
                + String(format: "%.2f", outcome.waitedSeconds)
                + "s; expected normal (button.trackpad.special.next) or "
                + "edit (button.trackpad.special.cursor_right)",
            file: file,
            line: line
        )
        return resolved
    }
}

// MARK: - Gesture preconditions

/// Result of validating that an element can actually receive a drag. XCTest
/// resolves a stale/offscreen element to a `{-1, -1}` hit point and silently
/// sends the gesture nowhere, which then reads as a product failure.
struct TaptionGesturePrecondition {
    let isDraggable: Bool
    let summary: String
}

extension XCTestCase {
    /// TRUE when the element publishes a finite, non-degenerate frame whose
    /// center — XCTest's activation-point candidate — lies inside the app
    /// viewport with a small margin, i.e. a drag can actually start on it.
    /// Never touches `isHittable`, so it is safe to poll on elements that are
    /// currently off screen.
    func elementCenterIsInsideViewport(
        _ element: XCUIElement,
        app: XCUIApplication
    ) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        guard frame.origin.x.isFinite, frame.origin.y.isFinite,
              frame.width > 1, frame.height > 1 else { return false }
        return app.frame.insetBy(dx: 8, dy: 8).contains(
            CGPoint(x: frame.midX, y: frame.midY)
        )
    }

    func validateDragPrecondition(
        _ element: XCUIElement,
        in app: XCUIApplication,
        step: String
    ) -> TaptionGesturePrecondition {
        let orientation = XCUIDevice.shared.orientation.rawValue
        guard element.exists else {
            return TaptionGesturePrecondition(
                isDraggable: false,
                summary: "\(step): element does not exist; orientation=\(orientation)"
            )
        }
        let frame = element.frame
        let appFrame = app.frame
        let window = app.windows.firstMatch
        let windowFrame = window.exists ? window.frame : appFrame
        let hasFiniteFrame = frame.origin.x.isFinite
            && frame.origin.y.isFinite
            && frame.size.width.isFinite
            && frame.size.height.isFinite
        let hasArea = frame.width > 1 && frame.height > 1
        let isOnScreen = hasFiniteFrame && appFrame.intersects(frame)
        // XCTest derives the hit point from the activation point (normally the
        // frame center). Asking `isHittable` while that point cannot resolve
        // records the opaque runtime error "Failed to determine hittability:
        // ... Activation point invalid and no suggested hit points based on
        // element frame" (660) instead of the geometry the reader needs. Only
        // query hittability when a valid on-screen hit point can exist; the
        // summary below carries the element frame and the app/window rects so
        // a PRODUCT accessibility-placement defect stays decidable.
        let activationCandidate = CGPoint(x: frame.midX, y: frame.midY)
        let activationPointOnScreen = hasFiniteFrame && hasArea
            && appFrame.contains(activationCandidate)
        let isHittable = activationPointOnScreen ? element.isHittable : false
        let summary = [
            "\(step): identifier=\(element.identifier)",
            "orientation=\(orientation)",
            "frame=\(NSCoder.string(for: frame))",
            "appFrame=\(NSCoder.string(for: appFrame))",
            "windowFrame=\(NSCoder.string(for: windowFrame))",
            "finite=\(hasFiniteFrame)",
            "hasArea=\(hasArea)",
            "onScreen=\(isOnScreen)",
            "activationPoint=(\(Int(activationCandidate.x)),\(Int(activationCandidate.y)))",
            "activationPointOnScreen=\(activationPointOnScreen)",
            "hittable=\(activationPointOnScreen ? String(isHittable) : "skipped_invalid_activation_point")"
        ].joined(separator: " ")
        return TaptionGesturePrecondition(
            isDraggable: hasFiniteFrame && hasArea && isOnScreen
                && activationPointOnScreen && isHittable,
            summary: summary
        )
    }

    /// Fails the run as a HARNESS precondition rather than dragging from an
    /// invalid hit point.
    func assertDragPrecondition(
        _ element: XCUIElement,
        in app: XCUIApplication,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let precondition = validateDragPrecondition(element, in: app, step: step)
        let attachment = XCTAttachment(string: precondition.summary)
        attachment.name = "\(step)-drag-precondition"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(
            precondition.isDraggable,
            "Harness precondition unmet before drag — \(precondition.summary)",
            file: file,
            line: line
        )
    }
}
