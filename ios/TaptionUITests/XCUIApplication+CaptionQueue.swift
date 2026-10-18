import XCTest

extension XCUIApplication {
    /// UITSEAM019: keep the restored Caption Queue from previewing its first job into the empty
    /// editor at launch so the suite's preload/staged fixture is the medium that loads. The app
    /// honors the key only beside an XCTest configuration or a fixture flag
    /// (`ContentViewModel.shouldSkipQueuePreviewForUITests`). Call before `launch()`.
    func suppressRestoredCaptionQueuePreviewForUITests() {
        launchEnvironment["TAPTION_UI_TEST_SKIP_QUEUE_PREVIEW"] = "1"
    }

    /// Device runs relaunch with the owner's real caption queue restored and expanded; it keeps the
    /// app from going idle. Collapsing it (queue state is untouched) is a UI-only change.
    func collapseRestoredCaptionQueueIfExpanded(timeout: TimeInterval = 8) {
        let toggle = buttons["button.batch_caption_queue.toggle"].firstMatch
        guard toggle.waitForExistence(timeout: timeout) else { return }
        let value = (toggle.value as? String) ?? ""
        if value.isEmpty || !value.localizedCaseInsensitiveContains("collaps") && !value.contains("접") {
            toggle.tap()
        }
    }
}
