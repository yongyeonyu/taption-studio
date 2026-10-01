import Foundation
import XCTest

/// Physical iPad exercise. Uses the real Files folder picker and the actual
/// Downloads contents; no queue state or processing result is injected.
final class BatchCaptionQueueUITests: XCTestCase {
    @MainActor
    func testQueueToolbarAndIndependentCardListLayoutOnSimulator() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned simulator only; no physical queue mutation.")
        #else
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        XCUIDevice.shared.orientation = .landscapeRight
        app.launch()
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 30), "Provisioned simulator queue required")
        let names = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "text.batch_caption_queue.filename."))
        XCTAssertFalse(names.allElementsBoundByIndex.isEmpty)
        XCTAssertTrue(names.allElementsBoundByIndex.allSatisfy { $0.label.hasPrefix("QUE261-") })
        let buttons = ["add", "start", "clear", "stop"].map { app.buttons["button.batch_caption_queue.\($0)"].firstMatch }
        for button in buttons { XCTAssertTrue(button.exists); XCTAssertGreaterThanOrEqual(button.frame.height, 43) }
        let y = buttons[0].frame.midY
        for button in buttons { XCTAssertLessThan(abs(button.frame.midY - y), 2) }
        XCTAssertGreaterThanOrEqual(panel.frame.width, 160)
        XCTAssertLessThanOrEqual(panel.frame.width, 481)
        let transport = app.descendants(matching: .any)["group.video.transport"].firstMatch
        XCTAssertTrue(transport.exists)
        XCTAssertFalse(panel.frame.intersects(transport.frame), "Queue must stay clear of transport controls")
        let count = app.staticTexts["text.batch_caption_queue.count"].firstMatch
        let title = app.staticTexts["text.batch_caption_queue.overall_progress"].firstMatch
        XCTAssertTrue(count.exists && title.exists)
        XCTAssertGreaterThan(count.frame.midX, title.frame.midX)
        let list = queueList(app)
        XCTAssertTrue(list.exists)
        let before = count.label
        let firstBefore = firstVisibleQueueFilename(app)
        attachSample(app, name: "que273-native-toolbar-before-scroll")
        dragQueue(app, upward: true)
        XCTAssertNotEqual(firstVisibleQueueFilename(app), firstBefore, "Actual queue rows must move")
        XCTAssertEqual(count.label, before, "Scrolling does not edit or start the queue")
        XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists)
        attachSample(app, name: "que273-native-toolbar-cards-progress")
        let expanded = panel.frame
        app.buttons["button.batch_caption_queue.toggle"].firstMatch.tap()
        XCTAssertLessThan(panel.frame.height, expanded.height)
        XCTAssertGreaterThanOrEqual(panel.frame.height, 43)
        XCTAssertFalse(panel.frame.intersects(transport.frame))
        app.buttons["button.batch_caption_queue.toggle"].firstMatch.tap()
        XCTAssertEqual(panel.frame.width, expanded.width, accuracy: 1)
        #endif
    }

    private let folderPickerBundleIDs = [
        "com.apple.DocumentManager.DockFolderViewService",
        "com.apple.DocumentsApp",
        "com.apple.DocumentManager"
    ]
    private let maxRuntime: TimeInterval = 4 * 60 * 60
    private var observedQueueItems = [String: (name: String, status: String)]()

    /// A dedicated simulator is provisioned with owned QUE261 files and an
    /// empty queue. Import through Files so test-runner reinstalls cannot leave
    /// seeded absolute URLs referring to the previous app container.
    @MainActor
    func testQueueCardsEditAndConfirmDuplicateFilesOnSimulator() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("This test requires the dedicated QUE261 simulator fixture.")
        #else
        executionTimeAllowance = 600
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        XCUIDevice.shared.orientation = .landscapeRight
        app.launch()
        let count = app.descendants(matching: .any)["text.batch_caption_queue.count"].firstMatch
        XCTAssertTrue(app.descendants(matching: .any)["button.openFiles"].firstMatch.waitForExistence(timeout: 30))
        if count.exists {
            XCTAssertTrue(count.label.contains("0"), "Missing dedicated empty fixture; no queue was changed")
        }
        let filenameQuery = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "text.batch_caption_queue.filename."))
        XCTAssertTrue(filenameQuery.allElementsBoundByIndex.allSatisfy { $0.label.hasPrefix("QUE261-") },
                      "Fixture ownership failed; no queue was changed")
        try importQueueFixtureFolder(app, initiallyEmpty: true)
        XCTAssertTrue(waitForQueueCount(4, in: app), "The real Files import should add four unique sources")
        let fourth = try queueFile("QUE261-D.mp4", in: app)
        let fourthID = String(fourth.identifier.dropFirst("text.batch_caption_queue.filename.".count))
        try tapQueueControl("button.batch_caption_queue.remove.\(fourthID)", in: app)
        XCTAssertTrue(count.label.contains("3"))
        attachSample(app, name: "que261-initial-three-cards")
        let first = try queueFile("QUE261-A.mp4", in: app)
        let itemID = String(first.identifier.dropFirst("text.batch_caption_queue.filename.".count))
        try tapQueueControl("button.batch_caption_queue.move_down.\(itemID)", in: app)
        scrollQueueToTop(app)
        XCTAssertEqual(firstVisibleQueueFilename(app), "QUE261-B.mp4")
        try tapQueueControl("button.batch_caption_queue.move_up.\(itemID)", in: app)
        scrollQueueToTop(app)
        XCTAssertEqual(firstVisibleQueueFilename(app), "QUE261-A.mp4")
        let last = try queueFile("QUE261-C.mp4", in: app)
        let lastID = String(last.identifier.dropFirst("text.batch_caption_queue.filename.".count))
        try tapQueueControl("button.batch_caption_queue.remove.\(lastID)", in: app)
        XCTAssertTrue(count.label.contains("2"))
        attachSample(app, name: "que261-card-order-and-remove")

        // Importing the owned folder offers A/B duplicates plus new C/D.
        try importQueueFixtureFolder(app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertTrue(alert.staticTexts.allElementsBoundByIndex.map(\.label).joined().contains("QUE261-A.mp4"))
        let cancel = app.buttons["button.batch_caption_queue.duplicates.cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5)); cancel.tap()
        XCTAssertTrue(count.label.contains("2"), "Cancel must not add even the new files")

        try importQueueFixtureFolder(app)
        let exclude = app.buttons["button.batch_caption_queue.duplicates.exclude"].firstMatch
        XCTAssertTrue(exclude.waitForExistence(timeout: 30)); exclude.tap()
        XCTAssertTrue(count.waitForExistence(timeout: 15))
        XCTAssertTrue(count.label.contains("4"), "Only the two new sources should be added")
        attachSample(app, name: "que261-duplicates-excluded")

        try importQueueFixtureFolder(app)
        let include = app.buttons["button.batch_caption_queue.duplicates.include"].firstMatch
        XCTAssertTrue(include.waitForExistence(timeout: 30)); include.tap()
        XCTAssertTrue(count.waitForExistence(timeout: 15))
        XCTAssertTrue(count.label.contains("8"), "Explicit approval adds four independent cards")
        XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists, "Editing must not start processing")
        attachSample(app, name: "que261-duplicates-approved")
        app.terminate(); app.launch()
        XCTAssertTrue(count.waitForExistence(timeout: 30))
        XCTAssertTrue(count.label.contains("8"), "Queue additions should survive reopening")
        attachSample(app, name: "que261-reopened-eight-cards")
        #endif
    }

    @MainActor
    private func waitForQueueCount(_ expected: Int, in app: XCUIApplication) -> Bool {
        let count = app.descendants(matching: .any)["text.batch_caption_queue.count"].firstMatch
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", String(expected)), object: count)
        return XCTWaiter.wait(for: [expectation], timeout: 15) == .completed
    }

    @MainActor
    private func queueList(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["list.batch_caption_queue.items"].firstMatch
    }

    @MainActor
    private func scrollQueueToTop(_ app: XCUIApplication) {
        for _ in 0..<8 { dragQueue(app, upward: false) }
    }

    /// XCTest's visible-frame calculation is empty for this clipped SwiftUI
    /// ScrollView despite a visible, nonempty viewport. Drive actual touches
    /// within its recorded window frame and verify the resulting row order.
    @MainActor
    private func dragQueue(_ app: XCUIApplication, upward: Bool) {
        let frame = queueList(app).frame
        XCTAssertGreaterThan(frame.height, 20)
        let top = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.minY + 10))
        let bottom = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.maxY - 10))
        (upward ? bottom : top).press(forDuration: 0.05, thenDragTo: upward ? top : bottom,
            withVelocity: .slow, thenHoldForDuration: 0.25)
    }

    @MainActor
    private func firstVisibleQueueFilename(_ app: XCUIApplication) -> String? {
        let viewport = queueList(app).frame
        return app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "text.batch_caption_queue.filename."))
            .allElementsBoundByIndex.filter { viewport.intersects($0.frame) }
            .sorted { $0.frame.minY < $1.frame.minY }.first?.label
    }

    @MainActor
    private func queueFile(_ name: String, in app: XCUIApplication) throws -> XCUIElement {
        scrollQueueToTop(app)
        for _ in 0..<12 {
            let match = app.staticTexts.matching(NSPredicate(format: "label == %@ AND identifier BEGINSWITH %@", name,
                "text.batch_caption_queue.filename.")).firstMatch
            if match.exists && queueList(app).frame.intersects(match.frame) { return match }
            dragQueue(app, upward: match.exists ? match.frame.midY > queueList(app).frame.midY : true)
        }
        throw NSError(domain: "QUE261.UI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Queue card not visible: \(name)"])
    }

    @MainActor
    private func tapQueueControl(_ identifier: String, in app: XCUIApplication) throws {
        scrollQueueToTop(app)
        for _ in 0..<14 {
            let control = app.buttons[identifier].firstMatch
            if control.exists && queueList(app).frame.contains(CGPoint(x: control.frame.midX, y: control.frame.midY)) {
                XCTAssertTrue(control.isEnabled)
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: control.frame.midX, dy: control.frame.midY)).tap()
                return
            }
            dragQueue(app, upward: control.exists ? control.frame.midY > queueList(app).frame.midY : true)
        }
        throw NSError(domain: "QUE261.UI", code: 2, userInfo: [NSLocalizedDescriptionKey: "Queue action not visible: \(identifier)"])
    }

    @MainActor
    private func importQueueFixtureFolder(_ app: XCUIApplication, initiallyEmpty: Bool = false) throws {
        let add = app.buttons["button.batch_caption_queue.add"].firstMatch
        if initiallyEmpty && !add.exists {
            app.descendants(matching: .any)["button.openFiles"].firstMatch.tap()
            let openQueue = app.buttons["button.batch_caption_queue.import.open_queue"].firstMatch
            XCTAssertTrue(openQueue.waitForExistence(timeout: 10)); openQueue.tap()
        } else {
            XCTAssertTrue(add.waitForExistence(timeout: 10)); add.tap()
        }
        let folder = app.buttons["button.batch_caption_queue.import.folder"].firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 10)); folder.tap()
        let apps = waitForFolderPicker(primary: app, timeout: 20)
        if !tapLabel(["queue-fixtures"], in: apps, timeout: 3) {
            _ = tapLabel(["Browse", "둘러보기"], in: apps, timeout: 3)
            XCTAssertTrue(tapLabel(["On My iPad", "나의 iPad", "On My iPhone", "나의 iPhone"], in: apps, timeout: 10))
            XCTAssertTrue(tapLabel(["Taption", "Taption Studio"], in: apps, timeout: 10))
            XCTAssertTrue(tapLabel(["queue-fixtures"], in: apps, timeout: 10))
        }
        XCTAssertTrue(tapLabel(["Open", "열기"], in: apps, timeout: 10))
    }

    @MainActor
    func testOsmoDownloadsTwentyVideoQueue() throws {
        try exerciseOsmoDownloadsQueue(resumingExistingDraft: false)
    }

    @MainActor
    func testResumeOsmoDownloadsTwentyVideoQueue() throws {
        try exerciseOsmoDownloadsQueue(resumingExistingDraft: true)
    }

    @MainActor
    private func exerciseOsmoDownloadsQueue(resumingExistingDraft: Bool) throws {
        executionTimeAllowance = 4 * 3600
        continueAfterFailure = false
        Self.disableQuiescenceWaits()

        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "Taption did not reach foreground")

        let existingPanel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        if resumingExistingDraft {
            XCTAssertTrue(existingPanel.waitForExistence(timeout: 30), "No retained Osmo draft to resume")
            attachSample(app, name: "osmo-queue-retained-draft-before-resume")
        } else {
            if existingPanel.waitForExistence(timeout: 8) {
                attachSample(app, name: "osmo-queue-existing-retained-job")
                XCTFail("A retained queue already exists. It was preserved; clear or resolve it manually, then rerun.")
                return
            }

            let openFiles = app.descendants(matching: .any)["button.openFiles"].firstMatch
            XCTAssertTrue(openFiles.waitForExistence(timeout: 30), "Missing home opener button.openFiles")
            if existingPanel.exists {
                attachSample(app, name: "osmo-queue-existing-retained-job-after-home-ready")
                XCTFail("A retained queue already exists. It was preserved; clear or resolve it manually, then rerun.")
                return
            }
            openFiles.tap()
            let openQueue = app.buttons["button.batch_caption_queue.import.open_queue"].firstMatch
            XCTAssertTrue(openQueue.waitForExistence(timeout: 10), "Open as Queue action did not appear")
            XCTAssertGreaterThanOrEqual(openQueue.frame.height, 44, "Queue menu row lost the shared finger target")
            attachSample(app, name: "osmo-themed-open-menu")
            openQueue.tap()
            let addFolder = app.buttons["button.batch_caption_queue.import.folder"].firstMatch
            XCTAssertTrue(addFolder.waitForExistence(timeout: 10), "Folder source action did not appear")
            XCTAssertGreaterThanOrEqual(addFolder.frame.height, 44, "Folder menu row lost the shared finger target")
            attachSample(app, name: "osmo-themed-source-menu")
            addFolder.tap()

            let pickerApps = waitForFolderPicker(primary: app, timeout: 30)
            guard !pickerApps.isEmpty else {
                attachSample(app, name: "osmo-folder-picker-unavailable")
                XCTFail("Files folder picker did not appear")
                return
            }
            // iPad's wide picker exposes its sidebar directly and can restore the
            // last Downloads directory; it need not contain a Browse tab at all.
            _ = tapLabel(["Browse", "둘러보기"], in: pickerApps, timeout: 1)
            guard tapLabel(["Downloads", "다운로드"], in: pickerApps, timeout: 8)
                    || tapLabel(["On My iPad", "나의 iPad"], in: pickerApps, timeout: 8)
                        && tapLabel(["Downloads", "다운로드"], in: pickerApps, timeout: 15) else {
                attachPickerEvidence(pickerApps, name: "osmo-downloads-unavailable")
                XCTFail("On My iPad/Downloads folder unavailable")
                return
            }
            attachPickerEvidence(pickerApps, name: "osmo-downloads-folder-selected")

            // Folder selection in UIDocumentPicker is confirmed with Open/열기.
            guard tapLabel(["Open", "열기"], in: pickerApps, timeout: 15) else {
                attachPickerEvidence(pickerApps, name: "osmo-downloads-open-confirm-unavailable")
                XCTFail("Downloads folder selection was not confirmable")
                return
            }
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "Taption left foreground after folder selection")
        }

        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        // Importing a folder previews its first video in the editor. Return to
        // Home through the actual Exit control so the queue's Home panel is visible.
        if !panel.waitForExistence(timeout: 5) {
            let preview = app.descendants(matching: .any)["label.video.filename"].firstMatch
            XCTAssertTrue(preview.waitForExistence(timeout: 60), "Folder import produced neither a queue panel nor its first-video preview")
            let exit = app.descendants(matching: .any)["button.exit"].firstMatch
            XCTAssertTrue(exit.waitForExistence(timeout: 15), "Missing real editor Exit control after folder preview")
            exit.tap()
        }
        XCTAssertTrue(panel.waitForExistence(timeout: 60), "Queue panel did not appear after folder import")
        let count = app.descendants(matching: .any)["text.batch_caption_queue.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 30), "Missing visible queue count")
        let displayedCount = count.label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init).first
        XCTAssertEqual(displayedCount, 20, "Expected twenty inputs; visible count=\(count.label)")
        let initialItems = collectVisibleQueueItems(in: app, expected: 20, timeout: 180)
        guard initialItems.count == 20 else {
            attachSample(app, name: "osmo-downloads-count-precondition-failed")
            XCTFail("Expected 20 real Downloads videos in the queue; observed \(initialItems.count). No queue was cleared.")
            return
        }
        let start = app.buttons["button.batch_caption_queue.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 20), "Queue did not remain in its manual-start state")
        XCTAssertEqual(initialItems.count, 20, "Could not inspect every queue row before start")
        XCTAssertTrue(initialItems.values.allSatisfy {
            $0.name.hasPrefix("DJI_") && $0.name.uppercased().hasSuffix(".LRF")
        }, "Retained inputs did not match the twenty observed Osmo proxy videos")
        XCTAssertTrue(initialItems.values.map { $0.status }.allSatisfy(isReady),
                      "Queue began processing before Start Queue was tapped: \(queueSnapshot(in: app))")
        attachSample(app, name: "osmo-queue-20-ready-before-start")

        start.tap()
        let pause = app.buttons["button.batch_caption_queue.pause"].firstMatch
        attachSample(app, name: "osmo-queue-started")

        let deadline = Date().addingTimeInterval(maxRuntime)
        var nextSample = Date().addingTimeInterval(60)
        var nextProgressCheck = Date()
        var didPauseResume = false
        var pauseControlUnavailable = false
        var previousCompletedCount = 0
        var observedItems = initialItems

        while Date() < deadline {
            guard app.state == .runningForeground else {
                attachSample(app, name: "osmo-queue-app-left-foreground")
                XCTFail("Taption left foreground during queue execution; state=\(app.state)")
                return
            }
            guard app.exists else {
                attachSample(app, name: "osmo-queue-app-crashed")
                XCTFail("Taption process exited during queue execution")
                return
            }

            if Date() >= nextProgressCheck {
                if app.descendants(matching: .any)["panel.batch_caption_queue"].exists {
                    observedItems.merge(collectVisibleQueueItems(in: app, expected: 20, timeout: 8)) { _, new in new }
                }
                nextProgressCheck = Date().addingTimeInterval(60)
            }
            let statuses = observedItems.values.map { $0.status }
            let visibleSuccessCount = statuses.filter(isSuccessful).count
            let progressCount = queueProgressCount(in: app) ?? 0
            let completedCount = max(visibleSuccessCount, progressCount)
            let failedCount = statuses.filter(isFailed).count

            if !didPauseResume, !pauseControlUnavailable,
               completedCount > previousCompletedCount, completedCount < 20 {
                guard pause.waitForExistence(timeout: 2) else {
                    pauseControlUnavailable = true
                    attachSample(app, name: "osmo-queue-pause-control-unavailable")
                    previousCompletedCount = completedCount
                    continue
                }
                guard pause.waitForExistence(timeout: 8) else {
                    attachSample(app, name: "osmo-queue-pause-action-missing")
                    XCTFail("Pause action missing during active processing")
                    return
                }
                pause.tap()
                let statusLabel = app.descendants(matching: .any)["text.batch_caption_queue.status"].firstMatch
                guard waitForStatus(statusLabel, matching: ["Paused", "일시 정지됨", "일시 정지"], timeout: 20) else {
                    attachSample(app, name: "osmo-queue-pause-not-observed")
                    XCTFail("Queue did not visibly pause")
                    return
                }
                attachSample(app, name: "osmo-queue-paused-once")
                let resume = app.buttons["button.batch_caption_queue.resume"].firstMatch
                guard resume.waitForExistence(timeout: 15) else {
                    attachSample(app, name: "osmo-queue-resume-action-missing")
                    XCTFail("Resume action missing after pause")
                    return
                }
                resume.tap()
                guard app.buttons["button.batch_caption_queue.pause"].waitForExistence(timeout: 20) else {
                    attachSample(app, name: "osmo-queue-resume-not-observed")
                    XCTFail("Queue did not visibly resume")
                    return
                }
                didPauseResume = true
                attachSample(app, name: "osmo-queue-resumed-once")
            }
            previousCompletedCount = completedCount

            if progressCount >= 20 || visibleSuccessCount + failedCount == 20 {
                break
            }
            if Date() >= nextSample {
                if app.descendants(matching: .any)["panel.batch_caption_queue"].exists {
                    observedItems.merge(collectVisibleQueueItems(in: app, expected: 20, timeout: 8)) { _, new in new }
                }
                attachSample(app, name: "osmo-queue-minute-\(Int(maxRuntime - deadline.timeIntervalSinceNow) / 60)")
                nextSample = Date().addingTimeInterval(60)
            }
            Thread.sleep(forTimeInterval: 1)
        }

        if !app.descendants(matching: .any)["panel.batch_caption_queue"].exists,
           queueProgressCount(in: app) == 20 {
            let exit = app.descendants(matching: .any)["button.exit"].firstMatch
            if exit.waitForExistence(timeout: 10), exit.isHittable {
                exit.tap()
                _ = app.descendants(matching: .any)["panel.batch_caption_queue"].waitForExistence(timeout: 20)
            }
        }
        let finalItems = collectVisibleQueueItems(in: app, expected: 20, timeout: 180)
        observedItems.merge(finalItems) { _, new in new }
        let finalStatuses = observedItems.values.map { $0.status }
        let successCount = finalStatuses.filter(isSuccessful).count
        let failureCount = finalStatuses.filter(isFailed).count
        attachSample(app, name: "osmo-queue-final")
        XCTAssertEqual(successCount + failureCount, 20,
                       "Queue did not finish within four hours; success=\(successCount), failed=\(failureCount)")
        XCTAssertEqual(failureCount, 0,
                       "Actual queue failures (including model/permission errors): \(queueSnapshot(in: app))")
        XCTAssertTrue(didPauseResume, "No mid-run completed item was available to prove pause/resume in the UI")

        guard let captionedItem = observedItems.first(where: { isCaptionComplete($0.value.status) }) else {
            attachSample(app, name: "osmo-queue-no-captioned-completion")
            XCTFail("No completed item with visible captions was available to open; No Speech is not subtitle proof.")
            return
        }
        let itemUUID = String(captionedItem.key.dropFirst("row.batch_caption_queue.".count))
        let openCompleted = app.buttons["button.batch_caption_queue.open.\(itemUUID)"].firstMatch
        XCTAssertTrue(openCompleted.waitForExistence(timeout: 15), "Completed queue item has no Open action")
        openCompleted.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "Taption left foreground opening completed item")
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(filename.waitForExistence(timeout: 30), "Completed queue item did not open in the editor")
        XCTAssertTrue(filename.label.localizedCaseInsensitiveContains(captionedItem.value.name),
                      "Opened filename did not match completed row: \(filename.label) / \(captionedItem.value.name)")
        let subtitleText = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "label.subtitle_segment_text.")
        ).firstMatch
        XCTAssertTrue(subtitleText.waitForExistence(timeout: 30), "Opened item did not expose subtitle text")
        XCTAssertFalse(subtitleText.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       "Opened item subtitle text was empty")
        attachSample(app, name: "osmo-queue-completed-item-opened")
    }

    @MainActor
    private static func disableQuiescenceWaits() {
        guard let processClass = NSClassFromString("XCUIApplicationProcess") else { return }
        var count: UInt32 = 0
        guard let methods = class_copyMethodList(processClass, &count) else { return }
        defer { free(methods) }
        let noop: @convention(block) (AnyObject) -> Void = { _ in }
        for index in 0..<Int(count) {
            let method = methods[index]
            guard NSStringFromSelector(method_getName(method)).hasPrefix("waitForQuiescence") else { continue }
            method_setImplementation(method, imp_implementationWithBlock(noop))
        }
    }

    @MainActor
    private func button(_ app: XCUIApplication, labels: [String]) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
    }

    @MainActor
    private func waitForFolderPicker(primary app: XCUIApplication, timeout: TimeInterval) -> [XCUIApplication] {
        let candidates = folderPickerBundleIDs.map { XCUIApplication(bundleIdentifier: $0) } + [app]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let foreground = candidates.filter { $0 === app || $0.state == .runningForeground }
            if foreground.contains(where: { pickerChromeExists(in: $0) }) { return foreground }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return candidates.filter { $0 === app || $0.state == .runningForeground }
    }

    @MainActor
    private func pickerChromeExists(in app: XCUIApplication) -> Bool {
        app.collectionViews["File View"].firstMatch.exists
            || app.descendants(matching: .any).matching(
                NSPredicate(format: "label IN %@", ["Browse", "Downloads", "둘러보기", "다운로드"])
            ).firstMatch.exists
    }

    @MainActor
    private func tapLabel(_ labels: [String], in apps: [XCUIApplication], timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        let predicate = NSPredicate(format: "label IN %@ OR identifier IN %@ OR value IN %@", labels, labels, labels)
        while Date() < deadline {
            for picker in apps {
                let element = picker.descendants(matching: .any).matching(predicate).firstMatch
                if element.exists, element.isEnabled, element.isHittable {
                    element.tap()
                    return true
                }
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }

    @MainActor
    private func visibleQueueItemSnapshot(in app: XCUIApplication) -> [String: (name: String, status: String)] {
        // Lazy rows can be recycled between individual XCTest queries. Read
        // identifiers and labels from one accessibility snapshot instead.
        let tree = app.debugDescription
        let expression = try! NSRegularExpression(
            pattern: #"identifier: 'text\.batch_caption_queue\.(filename|item_status)\.([0-9A-Fa-f-]+)', label: '([^']*)'"#
        )
        let range = NSRange(tree.startIndex..<tree.endIndex, in: tree)
        var names = [String: String]()
        var statuses = [String: String]()
        for match in expression.matches(in: tree, range: range) {
            guard let role = Range(match.range(at: 1), in: tree),
                  let identity = Range(match.range(at: 2), in: tree),
                  let label = Range(match.range(at: 3), in: tree) else { continue }
            let id = "row.batch_caption_queue." + tree[identity]
            if tree[role] == "filename" { names[id] = String(tree[label]) }
            else { statuses[id] = String(tree[label]) }
        }
        return names.reduce(into: [:]) { items, entry in
            if let status = statuses[entry.key], !status.isEmpty {
                items[entry.key] = (entry.value, status)
            }
        }
    }

    @MainActor
    private func collectVisibleQueueItems(
        in app: XCUIApplication,
        expected: Int,
        timeout: TimeInterval
    ) -> [String: (name: String, status: String)] {
        let list = app.scrollViews["list.batch_caption_queue.items"].firstMatch
        var found = [String: (name: String, status: String)]()
        var noGrowthPasses = 0
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, found.count < expected, noGrowthPasses < 3 {
            let before = found.count
            found.merge(visibleQueueItemSnapshot(in: app)) { _, latest in latest }
            observedQueueItems.merge(found) { _, new in new }
            noGrowthPasses = found.count == before ? noGrowthPasses + 1 : 0
            if found.count < expected, list.exists, list.isHittable {
                list.swipeUp()
                Thread.sleep(forTimeInterval: 0.35)
            } else if found.count == before {
                Thread.sleep(forTimeInterval: 0.3)
            }
        }
        // Return to the first row so later UI controls and item-open checks are stable.
        if list.exists, list.isHittable {
            for _ in 0..<6 { list.swipeDown(velocity: .fast) }
        }
        return found
    }

    private func isReady(_ value: String) -> Bool { ["Ready", "대기", "대기 중"].contains(value) }
    private func isSuccessful(_ value: String) -> Bool { ["Completed", "No Speech", "완료", "음성 없음"].contains(value) }
    private func isFailed(_ value: String) -> Bool { ["Failed", "실패"].contains(value) }
    private func isCaptionComplete(_ value: String) -> Bool { ["Completed", "완료"].contains(value) }

    @MainActor
    private func waitForStatus(_ element: XCUIElement, matching values: [String], timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists, values.contains(element.label) { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }

    @MainActor
    private func queueProgressCount(in app: XCUIApplication) -> Int? {
        let log = app.descendants(matching: .any)["label.status_log"].firstMatch
        guard log.exists else { return nil }
        let values = [log.label, (log.value as? String) ?? ""] + log.descendants(matching: .any).allElementsBoundByIndex.map {
            ($0.value as? String) ?? $0.label
        }
        let expression = try? NSRegularExpression(
            pattern: #"(?:Completed\s+|완료\s+)(\d+)(?:\s+of\s+\d+|/\d+개?)"#
        )
        for value in values.reversed() {
            let range = NSRange(value.startIndex..<value.endIndex, in: value)
            if let match = expression?.firstMatch(in: value, range: range),
               let countRange = Range(match.range(at: 1), in: value),
               let count = Int(value[countRange]) {
                return count
            }
        }
        return nil
    }

    @MainActor
    private func queueSnapshot(in app: XCUIApplication) -> String {
        let rows = visibleQueueItemSnapshot(in: app).values.map { "\($0.name): \($0.status)" }.sorted()
        let status = app.descendants(matching: .any)["text.batch_caption_queue.status"].firstMatch
        let log = app.descendants(matching: .any)["label.status_log"].firstMatch
        let logValues = log.exists
            ? log.descendants(matching: .any).allElementsBoundByIndex.map { ($0.value as? String) ?? $0.label }
            : []
        let inventory = observedQueueItems.values.map { "\($0.name): \($0.status)" }.sorted().joined(separator: "\n")
        return "appState=\(app.state) queueStatus=\(status.exists ? status.label : "<missing>")\n"
            + "statusLog=\(logValues.joined(separator: " | "))\n"
            + inventory + "\nvisibleRows:\n" + rows.joined(separator: "\n")
    }

    @MainActor
    private func attachSample(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "\(name)-screenshot"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let state = XCTAttachment(string: queueSnapshot(in: app) + "\n\n" + app.debugDescription)
        state.name = "\(name)-state-and-files"
        state.lifetime = .keepAlways
        add(state)
        let log = app.descendants(matching: .any)["label.status_log"].firstMatch
        let attachment = XCTAttachment(string: log.exists ? log.debugDescription : "Central log is not exposed on this screen.")
        attachment.name = "\(name)-central-log"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func attachPickerEvidence(_ apps: [XCUIApplication], name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "\(name)-screenshot"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let tree = XCTAttachment(string: apps.map(\.debugDescription).joined(separator: "\n--- picker app ---\n"))
        tree.name = "\(name)-picker-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
    }

}
