import XCTest

/// KPD-219 — shared system-dialog / permission handling for the real-touch lane
/// so an unattended run (KPD/Dex driving, owner not present) never stalls on an
/// iOS permission or system alert.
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
