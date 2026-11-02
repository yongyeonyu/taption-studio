//
//  BatchCaptionQueuePhysicalDeviceUITests.swift
//  TaptionUITests
//
//  Q12 = A: the only physical-device exercise of the batch caption queue.
//
//  Every queue test in `BatchCaptionQueueUITests` skips on a device, because it
//  seeds the queue from `#filePath` — a Mac path that does not exist on the
//  iPad — or from an owner-owned `QUE261-*` queue inside the shipping app's
//  container. That left the queue panel with no device gate, so the
//  `itemRow(_:isFirst:isLast:)` refactor in `BatchCaptionQueuePanelView` could
//  only be verified on the simulator.
//
//  This test seeds through the `Taption Tests` host instead: the runner stages
//  fixture files into the container (`Scripts/run_queue_device_test.sh`) and the
//  host adds them to the real queue (`TAPTION_QUEUE_SEED_STAGED_FILES`, see
//  `ContentView.seedBatchCaptionQueueFromStagedFixturesIfRequested`). The
//  assertions target exactly what that refactor changed: which row is first and
//  which is last, and therefore which move controls are disabled.
//

import XCTest

final class BatchCaptionQueuePhysicalDeviceUITests: XCTestCase {

    private static let hostBundleIdentifier = "com.taption.studio.tests"
    private static let filenameIdentifierPrefix = "text.batch_caption_queue.filename."

    private static let defaultSeedNames = [
        "queue-seed-1.mp4",
        "queue-seed-2.mp4",
        "queue-seed-3.mp4",
    ]

    @MainActor
    func testStagedQueueRowsKeepFirstAndLastBoundariesOnDevice() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Physical device only: the queue is seeded from the staged container fixture.")
        #else
        continueAfterFailure = false
        executionTimeAllowance = 600
        XCUIDevice.shared.orientation = .landscapeRight

        let seedNames = Self.seedNames()
        XCTAssertGreaterThanOrEqual(
            seedNames.count,
            3,
            "The boundary assertions need a first, a middle and a last row."
        )

        let app = launchStagedQueueHost(seedNames: seedNames)

        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        XCTAssertTrue(
            panel.waitForExistence(timeout: 60),
            "The queue panel never appeared; the seed seam or the launch failed."
        )
        ensureQueueRowsVisible(app)
        let filenames = filenameElements(in: app)
        XCTAssertTrue(
            filenames.firstMatch.waitForExistence(timeout: 60),
            "No queue rows: the staged seed did not reach the queue. "
                + "Check that run_queue_device_test.sh staged \(seedNames.joined(separator: ", "))."
        )
        XCTAssertEqual(
            filenames.count,
            seedNames.count,
            "Seeded \(seedNames.count) files but the queue shows \(filenames.count) rows."
        )

        let identifiers = filenames.allElementsBoundByIndex.map(\.identifier)
        let itemIDs = identifiers.map { String($0.dropFirst(Self.filenameIdentifierPrefix.count)) }
        XCTAssertEqual(Set(itemIDs).count, itemIDs.count, "Duplicate row identifiers: \(identifiers)")

        // Every row renders a staged filename, so a row that failed to import
        // cannot masquerade as a rendered one. Compared as a set: this test
        // cares about the first/last *position*, not the import order.
        let labels = filenames.allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(
            Set(labels),
            Set(seedNames),
            "Rendered rows do not match the staged files."
        )

        let firstID = itemIDs[0]
        let middleID = itemIDs[1]
        let lastID = itemIDs[itemIDs.count - 1]

        // The refactor replaced `index == 0` / `index == count - 1` with
        // `isFirst` / `isLast`. These four assertions are the device-side proof
        // that the boundaries still land on the right rows.
        XCTAssertFalse(
            moveUpButton(firstID, in: app).isEnabled,
            "The first row must not move up."
        )
        XCTAssertTrue(
            moveDownButton(firstID, in: app).isEnabled,
            "The first row must be able to move down."
        )
        XCTAssertTrue(
            moveUpButton(middleID, in: app).isEnabled,
            "A middle row must move in both directions."
        )
        XCTAssertTrue(
            moveDownButton(middleID, in: app).isEnabled,
            "A middle row must move in both directions."
        )
        XCTAssertTrue(
            moveUpButton(lastID, in: app).isEnabled,
            "The last row must be able to move up."
        )
        XCTAssertFalse(
            moveDownButton(lastID, in: app).isEnabled,
            "The last row must not move down."
        )

        let count = app.staticTexts["text.batch_caption_queue.count"].firstMatch
        if count.exists {
            XCTAssertTrue(
                count.label.contains("\(seedNames.count)"),
                "Queue count label \(count.label) does not report \(seedNames.count)."
            )
        }

        // Processing must not have started: seeding a fixture is not a run.
        XCTAssertFalse(
            app.buttons["button.batch_caption_queue.pause"].exists,
            "Seeding the queue started processing."
        )

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "batch_caption_queue_device_rows"
        attachment.lifetime = .keepAlways
        add(attachment)
        #endif
    }

    // MARK: - Launch

    @MainActor
    private func launchStagedQueueHost(seedNames: [String]) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: Self.hostBundleIdentifier)
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST"] = "1"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] = stagedEnvironmentValue(
            "TAPTION_QUEUE_SEED_DIRECTORY",
            defaultValue: "Documents/test"
        )
        app.launchEnvironment["TAPTION_QUEUE_SEED_STAGED_FILES"] = seedNames.joined(separator: ",")
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()
        return app
    }

    // MARK: - Environment

    private func stagedEnvironmentValue(_ key: String, defaultValue: String) -> String {
        // The runner forwards host values with the TEST_RUNNER_ prefix stripped.
        let value = ProcessInfo.processInfo.environment[key]
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return defaultValue
        }
        return value
    }

    private static func seedNames() -> [String] {
        let raw = ProcessInfo.processInfo.environment["TAPTION_QUEUE_SEED_FILES"]
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return defaultSeedNames
        }
        let names = raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return names.isEmpty ? defaultSeedNames : names
    }

    // MARK: - Elements

    @MainActor
    private func filenameElements(in app: XCUIApplication) -> XCUIElementQuery {
        app.staticTexts.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                Self.filenameIdentifierPrefix
            )
        )
    }

    @MainActor
    private func moveUpButton(_ itemID: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["button.batch_caption_queue.move_up.\(itemID)"].firstMatch
    }

    @MainActor
    private func moveDownButton(_ itemID: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["button.batch_caption_queue.move_down.\(itemID)"].firstMatch
    }

    /// The restored queue can launch collapsed, and its toggle reports state in
    /// a localized string. Rather than parse that string, drive the toggle and
    /// check the outcome: the rows are what this test needs.
    @MainActor
    private func ensureQueueRowsVisible(_ app: XCUIApplication) {
        let filenames = filenameElements(in: app)
        if filenames.firstMatch.waitForExistence(timeout: 20) { return }
        let toggle = app.buttons["button.batch_caption_queue.toggle"].firstMatch
        guard toggle.waitForExistence(timeout: 15) else { return }
        toggle.tap()
        _ = filenames.firstMatch.waitForExistence(timeout: 25)
    }
}
