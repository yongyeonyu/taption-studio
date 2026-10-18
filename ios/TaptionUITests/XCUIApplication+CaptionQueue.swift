import XCTest

extension XCUIApplication {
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
