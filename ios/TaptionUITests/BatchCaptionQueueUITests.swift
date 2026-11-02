import Foundation
import XCTest

/// Physical iPad exercise. Uses the real Files folder picker and the actual
/// Downloads contents; no queue state or processing result is injected.
final class BatchCaptionQueueUITests: XCTestCase {
    @MainActor
    func testExistingCaptionsOfferReuseRegenerateAndCancelBeforeDestinations() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned queue simulator fixture only")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture()
        let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "닫기"])).firstMatch
        if close.waitForExistence(timeout: 3), close.isHittable { close.tap() }
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        for suffix in ["output.subtitle_video", "output.burned_video"] {
            let button = app.buttons["button.batch_caption_queue.\(suffix)"].firstMatch
            bringMenuControlIntoView(button, panel: panel, in: app)
            tapMenuControl(button, in: app)
            XCTAssertTrue(button.isSelected)
        }
        let start = app.buttons["button.batch_caption_queue.start"].firstMatch
        for choice in ["cancel", "reuse", "regenerate"] {
            bringMenuControlIntoView(start, panel: panel, in: app)
            tapMenuControl(start, in: app)
            let reuse = app.buttons["button.caption_output.reuse"].firstMatch
            XCTAssertTrue(reuse.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["button.caption_output.regenerate"].firstMatch.isHittable)
            XCTAssertFalse(app.buttons["button.batch_caption_queue.output.folder"].exists)
            attachSample(app, name: "QUE014R476-caption-choice-\(choice)")
            app.buttons["button.caption_output.\(choice)"].firstMatch.tap()
            if choice != "cancel" {
                let folder = app.buttons["button.batch_caption_queue.output.folder"].firstMatch
                XCTAssertTrue(folder.waitForExistence(timeout: 5))
                XCTAssertFalse(app.buttons["button.caption_output.reuse"].exists)
                app.buttons["button.batch_caption_queue.output.close"].firstMatch.tap()
            }
            XCTAssertTrue(start.waitForExistence(timeout: 5))
            XCTAssertTrue(start.isEnabled)
            XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists)
            XCTAssertTrue(app.staticTexts["text.batch_caption_queue.count"].firstMatch.label.contains("3"))
        }
        #endif
    }

    @MainActor
    func testQueueMultiSelectStartsWithSRTFolderAndCancelsBeforeProcessing() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned queue simulator fixture only")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture()
        let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "닫기"])).firstMatch
        if close.waitForExistence(timeout: 3), close.isHittable { close.tap() }
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        XCTAssertFalse(app.buttons["button.batch_caption_queue.output_scope"].exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.output.srt"].exists)
        let ids = ["output.subtitle_video", "output.burned_video", "cut_export"]
        for id in ids {
            let button = app.buttons["button.batch_caption_queue.\(id)"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            bringMenuControlIntoView(button, panel: panel, in: app)
            XCTAssertFalse(button.isSelected)
            tapMenuControl(button, in: app)
            XCTAssertTrue(button.isSelected)
            XCTAssertFalse(app.descendants(matching: .any)["popup.batch_caption_queue.output"].firstMatch.exists)
        }
        XCTAssertTrue(ids.allSatisfy { app.buttons["button.batch_caption_queue.\($0)"].firstMatch.isSelected })
        attachSample(app, name: "QFL014T461-three-selected")
        for id in ids {
            let button = app.buttons["button.batch_caption_queue.\(id)"].firstMatch
            bringMenuControlIntoView(button, panel: panel, in: app)
            tapMenuControl(button, in: app)
            XCTAssertFalse(button.isSelected)
        }
        attachSample(app, name: "QFL014T461-srt-only")
        let start = app.buttons["button.batch_caption_queue.start"].firstMatch
        bringMenuControlIntoView(start, panel: panel, in: app)
        XCTAssertTrue(start.isEnabled)
        tapMenuControl(start, in: app)
        let card = app.descendants(matching: .any)["popup.batch_caption_queue.output"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["button.batch_caption_queue.output.photos"].exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.output.format.srt"].exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.output.format.vtt"].exists)
        attachSample(app, name: "QFL014T461-srt-preflight")
        app.buttons["button.batch_caption_queue.output.close"].firstMatch.tap()
        XCTAssertTrue(start.isEnabled)
        tapMenuControl(start, in: app)
        let folder = app.buttons["button.batch_caption_queue.output.folder"].firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        folder.tap()
        let picker = app.descendants(matching: .any)["picker.batch_caption_queue.output_folder"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let cancel = app.navigationBars.firstMatch.descendants(matching: .button)
            .matching(NSPredicate(format: "label IN %@", ["Cancel", "취소"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: picker)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
        XCTAssertTrue(start.isEnabled)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists)
        XCTAssertTrue(ids.allSatisfy { app.buttons["button.batch_caption_queue.\($0)"].firstMatch.isEnabled })
        #endif
    }

    @MainActor
    func testQueueCardConfirmationCancelsAndRemovesOnlyCompletedFixtureItems() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned MNU014S460 simulator menu fixture only")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture()
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        let filenames = app.staticTexts.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "text.batch_caption_queue.filename."
        ))
        let originalNames = filenames.allElementsBoundByIndex.map(\.label).sorted()
        let count = app.staticTexts["text.batch_caption_queue.count"].firstMatch
        XCTAssertTrue(count.label.contains("3"), "The fixture has three items even when LazyVStack mounts fewer rows")
        let clear = app.buttons["button.batch_caption_queue.clear"].firstMatch
        bringMenuControlIntoView(clear, panel: panel, in: app)
        XCTAssertTrue(clear.isEnabled)
        tapMenuControl(clear, in: app)
        let card = app.descendants(matching: .any)["popup.command_menu"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let cancel = app.buttons["button.batch_caption_queue.removal.cancel"].firstMatch
        XCTAssertTrue(cancel.exists && cancel.isHittable)
        attachSample(app, name: "MNU014S460-confirmation-card")
        cancel.tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
        XCTAssertEqual(filenames.allElementsBoundByIndex.map(\.label).sorted(), originalNames)
        bringMenuControlIntoView(clear, panel: panel, in: app)
        tapMenuControl(clear, in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let confirm = app.buttons["button.batch_caption_queue.removal.confirm"].firstMatch
        XCTAssertTrue(confirm.isHittable)
        confirm.tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "2"), object: count)
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
        XCTAssertFalse(card.exists)
        XCTAssertFalse(filenames.allElementsBoundByIndex.map(\.label).contains("QUE261-A.mp4"))
        attachSample(app, name: "MNU014S460-confirmation-result")
        #endif
    }

    @MainActor
    func testHomeContextCardPreservesShortTapAndRemovesOnlyChosenFixtureEntry() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned MNU014S460 simulator fixture only")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture()
        let exit = app.descendants(matching: .any)["button.exit"].firstMatch
        XCTAssertTrue(exit.waitForExistence(timeout: 10))
        tapMenuControl(exit, in: app)
        let recent = app.buttons["button.recent_project.0"].firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 10))
        let originalLabel = recent.label
        recent.tap()
        let video = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(video.waitForExistence(timeout: 15), "A short tap still opens the recent fixture")
        XCTAssertTrue(exit.waitForExistence(timeout: 10))
        tapMenuControl(exit, in: app)
        XCTAssertTrue(recent.waitForExistence(timeout: 10))
        XCTAssertEqual(recent.label, originalLabel)
        recent.press(forDuration: 0.7)
        let card = app.descendants(matching: .any)["popup.command_menu"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let remove = app.buttons["menu.recent_project.remove"].firstMatch
        XCTAssertTrue(remove.exists && remove.isHittable)
        attachSample(app, name: "MNU014S460-home-context-card")
        app.buttons["button.command_menu.close"].tap()
        XCTAssertFalse(card.exists)
        XCTAssertEqual(recent.label, originalLabel, "Closing the card must not remove or open the entry")
        let entries = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.recent_project."))
        let before = entries.count
        recent.press(forDuration: 0.7)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        remove.tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before - 1), object: entries)
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
        XCTAssertFalse(card.exists)
        attachSample(app, name: "MNU014S460-home-context-result")
        #endif
    }

    @MainActor
    private func bringMenuControlIntoView(_ control: XCUIElement, panel: XCUIElement, in app: XCUIApplication) {
        if control.exists, !control.frame.isEmpty, app.frame.contains(control.frame) { return }
        bringQueueControlIntoView(control, panel: panel, in: app)
    }

    @MainActor
    private func tapMenuControl(_ control: XCUIElement, in app: XCUIApplication) {
        if control.isHittable {
            control.tap()
        } else {
            let frame = control.frame
            XCTAssertFalse(frame.isEmpty)
            XCTAssertTrue(app.frame.contains(frame), "The menu control must be visibly inside the app")
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: frame.midX - app.frame.minX, dy: frame.midY - app.frame.minY
            )).tap()
        }
    }

    @MainActor
    func testQueueLightThemeLargeTextAndLeftToolsOnSimulator() throws {
        try verifyQueueThemeControlsOnSimulator(
            name: "light-left-bottom",
            settings: #"{"accentTheme":"rose-paper","whiteModeEnabled":true,"trackpadToolColumnSide":"left","playbackWidgetPosition":"bottomOfTouchpad","textSizeStep":4}"#
        )
    }

    @MainActor
    func testQueueDarkThemeLargeTextAndRightToolsOnSimulator() throws {
        try verifyQueueThemeControlsOnSimulator(
            name: "dark-right-top",
            settings: #"{"accentTheme":"blue","whiteModeEnabled":false,"trackpadToolColumnSide":"right","playbackWidgetPosition":"topOfTouchpad","textSizeStep":4}"#
        )
    }

    @MainActor
    private func verifyQueueThemeControlsOnSimulator(name: String, settings: String) throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned simulator fixture only; physical theme gates stay open.")
        #else
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("iPhone checks deferred by owner.")
        }
        continueAfterFailure = false
        let requested = XCTAttachment(string: settings)
        requested.name = "queue-theme-\(name)-requested-settings"
        requested.lifetime = .keepAlways
        add(requested)
        let app = try launchQueueScreenFixture(interfaceSettings: settings)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        // A transient system Translation sheet can hide the app's AX window
        // during startup. Do not measure orientation against its empty frame.
        let sceneReady = NSPredicate { _, _ in
            !app.frame.isEmpty && app.descendants(matching: .any)["screen.editor"].firstMatch.exists
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: sceneReady, object: app)],
                                     timeout: 45), .completed, "Editor scene did not become measurable")
        // Establish an actual post-launch transition before measuring it.
        XCUIDevice.shared.orientation = .portrait
        waitForOrientation(.portrait, in: app)
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        let count = app.staticTexts["text.batch_caption_queue.count"].firstMatch
        let originalCount = count.label
        let transport = app.descendants(matching: .any)["group.video.transport"].firstMatch
        for (orientationName, orientation) in [("landscape", UIDeviceOrientation.landscapeRight),
                                                ("portrait", UIDeviceOrientation.portrait)] {
            XCUIDevice.shared.orientation = orientation
            waitForOrientation(orientation, in: app)
            XCTAssertTrue(transport.waitForExistence(timeout: 15))
            waitForStableFrame(panel)
            let expanded = panel.frame
            assertVisibleQueueFrame(expanded, in: app.frame, avoiding: transport.frame)
            var heights: [CGFloat] = []
            for id in ["add", "start", "clear", "stop"] {
                let control = app.buttons["button.batch_caption_queue.\(id)"].firstMatch
                bringQueueControlIntoView(control, panel: panel, in: app)
                XCTAssertTrue(control.exists && control.isHittable, "Unreachable themed action: \(id)")
                XCTAssertTrue(panel.frame.insetBy(dx: -1, dy: -1).contains(control.frame),
                              "Themed action clipped: \(id)")
                XCTAssertGreaterThanOrEqual(control.frame.height, 43)
                heights.append(control.frame.height)
                attachSample(app, name: "queue-theme-\(name)-\(orientationName)-\(id)")
            }
            XCTAssertLessThanOrEqual((heights.max() ?? 0) - (heights.min() ?? 0), 1)
            let toggle = app.buttons["button.batch_caption_queue.toggle"].firstMatch
            bringQueueControlIntoView(toggle, panel: panel, in: app)
            toggle.tap()
            waitForQueueHeight(panel, relativeTo: expanded.height, expanding: false)
            assertVisibleQueueFrame(panel.frame, in: app.frame, avoiding: transport.frame)
            XCTAssertGreaterThanOrEqual(panel.frame.height, 43)
            XCTAssertLessThanOrEqual(panel.frame.height, transport.frame.height + 1)
            attachSample(app, name: "queue-theme-\(name)-\(orientationName)-collapsed")
            app.buttons["button.batch_caption_queue.toggle"].firstMatch.tap()
            waitForQueueHeight(panel, relativeTo: 44, expanding: true)
            XCTAssertEqual(panel.frame.height, expanded.height, accuracy: 1)
            XCTAssertEqual(count.label, originalCount)
            XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists,
                           "Theme/layout changes must not start processing")
        }
        #endif
    }

    @MainActor
    func testQueueLayoutSurvivesRotationAndRepeatedCollapseOnSimulator() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned simulator fixture only; physical gates stay open.")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture()
        // The simulator may present an unsupported Translation sheet over the
        // editor even though the queue fixture is ready. Close it before
        // checking hit targets; it is unrelated to queue geometry.
        let translationClose = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Close", "닫기"]
        )).firstMatch
        if translationClose.waitForExistence(timeout: 3), translationClose.isHittable {
            translationClose.tap()
        }
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        let count = app.staticTexts["text.batch_caption_queue.count"].firstMatch
        let transport = app.descendants(matching: .any)["group.video.transport"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 30))
        let originalCount = count.label
        for (name, orientation) in [("landscape", UIDeviceOrientation.landscapeRight),
                                    ("portrait", UIDeviceOrientation.portrait),
                                    (UIDevice.current.userInterfaceIdiom == .pad ? "landscape-return" : "portrait-return",
                                     UIDevice.current.userInterfaceIdiom == .pad ? .landscapeRight : .portrait)] {
            XCUIDevice.shared.orientation = orientation
            waitForOrientation(orientation, in: app)
            XCTAssertTrue(transport.waitForExistence(timeout: 15))
            waitForStableFrame(panel)
            let file = app.descendants(matching: .any).matching(NSPredicate(
                format: "identifier IN %@", ["button.openFiles", "File"]
            )).firstMatch
            var firstCollapsedHeight: CGFloat?
            for cycle in 0..<2 {
                let expanded = panel.frame
                assertVisibleQueueFrame(expanded, in: app.frame, avoiding: transport.frame)
                if name == "portrait", UIDevice.current.userInterfaceIdiom == .pad, cycle == 0 {
                    let listFrame = queueList(app).frame
                    let rowGroups = app.descendants(matching: .any).matching(NSPredicate(
                        format: "identifier BEGINSWITH %@", "row.batch_caption_queue."
                    )).allElementsBoundByIndex
                    let visibleRowIDs = Set(rowGroups.compactMap { row -> String? in
                        let frame = row.frame
                        guard !frame.isEmpty, frame.height >= 43,
                              listFrame.insetBy(dx: -0.5, dy: -0.5).contains(frame) else {
                            return nil
                        }
                        return row.identifier
                    })
                    XCTAssertGreaterThanOrEqual(visibleRowIDs.count, 3,
                        "Three complete queue row groups must fit inside the portrait list viewport")
                    attachSample(app, name: "seq278-ipad-portrait-three-row-containment")
                }
                if file.exists {
                    if translationClose.exists, translationClose.isHittable {
                        translationClose.tap()
                    }
                    // The 1pt popup stroke contributes 0.5pt outside its
                    // layout bounds to the AX rectangle. Only that bottom
                    // edge may meet the footer; any body overlap still fails.
                    let overlap = expanded.intersection(file.frame)
                    XCTAssertTrue(overlap.isNull || (overlap.height <= 0.5
                        && file.frame.minY >= expanded.maxY - 0.5),
                        "Queue body must not cover file navigation: \(expanded), file=\(file.frame)")
                    XCTAssertTrue(file.isHittable)
                    if cycle == 0 {
                        tapVisibleFileButton(file, in: app)
                        let popup = app.descendants(matching: .any)["popup.batch_caption_queue.import"].firstMatch
                        XCTAssertTrue(popup.waitForExistence(timeout: 10))
                        let cancel = app.buttons["button.batch_caption_queue.import.cancel"].firstMatch
                        bringImportControlIntoView(cancel, in: app)
                        cancel.tap()
                        XCTAssertFalse(popup.exists)
                    }
                }
                for id in ["add", "start", "clear", "stop"] {
                    let button = app.buttons["button.batch_caption_queue.\(id)"].firstMatch
                    bringQueueControlIntoView(button, panel: panel, in: app)
                    XCTAssertTrue(button.exists && button.isHittable, "Unreachable queue action: \(id)")
                    XCTAssertTrue(expanded.insetBy(dx: -1, dy: -1).contains(button.frame),
                                  "Queue action clipped: \(id), frame=\(button.frame), panel=\(expanded)")
                }
                let toggle = app.buttons["button.batch_caption_queue.toggle"].firstMatch
                bringQueueControlIntoView(toggle, panel: panel, in: app)
                XCTAssertTrue(panel.frame.insetBy(dx: -1, dy: -1).contains(toggle.frame))
                toggle.tap()
                waitForQueueHeight(panel, relativeTo: expanded.height, expanding: false)
                assertVisibleQueueFrame(panel.frame, in: app.frame, avoiding: transport.frame)
                // The group includes reposition padding and descendant hit
                // targets. Visual chrome height needs separate image readback.
                XCTAssertGreaterThanOrEqual(panel.frame.height, 43)
                XCTAssertLessThanOrEqual(panel.frame.height, transport.frame.height + 1)
                if let firstCollapsedHeight {
                    XCTAssertEqual(panel.frame.height, firstCollapsedHeight, accuracy: 1)
                } else { firstCollapsedHeight = panel.frame.height }
                XCTAssertEqual(count.label, originalCount)
                attachSample(app, name: "seq278-\(name)-collapsed-\(cycle)")
                app.buttons["button.batch_caption_queue.toggle"].firstMatch.tap()
                waitForQueueHeight(panel, relativeTo: firstCollapsedHeight ?? 44, expanding: true)
                XCTAssertEqual(panel.frame.minX, expanded.minX, accuracy: 1)
                XCTAssertEqual(panel.frame.minY, expanded.minY, accuracy: 1)
                XCTAssertEqual(panel.frame.width, expanded.width, accuracy: 1)
                XCTAssertEqual(panel.frame.height, expanded.height, accuracy: 1,
                               "Reopening must not accumulate position changes")
            }
            attachSample(app, name: "seq278-\(name)-expanded")
        }
        XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists)
        #endif
    }

    @MainActor
    func testFileAndQueueImportMenusStayBottomLeadingAndCancelOnSimulator() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned simulator fixture only; no physical picker mutation.")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture()
        let popup = app.descendants(matching: .any)["popup.batch_caption_queue.import"].firstMatch
        let count = app.staticTexts["text.batch_caption_queue.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 30))
        let originalCount = count.label
        let orientations: [(String, UIDeviceOrientation)] = UIDevice.current.userInterfaceIdiom == .pad
            ? [("landscape", .landscapeRight)]
            : [("landscape", .landscapeRight), ("portrait", .portrait)]
        for (name, orientation) in orientations {
            XCUIDevice.shared.orientation = orientation
            waitForOrientation(orientation, in: app)
            let open = app.descendants(matching: .any).matching(NSPredicate(
                format: "identifier IN %@", ["button.openFiles", "File"]
            )).firstMatch
            XCTAssertTrue(open.waitForExistence(timeout: 15))
            waitForStableFrame(open)
            tapVisibleFileButton(open, in: app)
            assertBottomLeadingImportPopup(popup, in: app)
            XCTAssertTrue(app.descendants(matching: .any)["button.batch_caption_queue.import.open_files"].exists)
            attachSample(app, name: "seq278-\(name)-file-open")
            app.descendants(matching: .any)["button.batch_caption_queue.import.open_queue"].firstMatch.tap()
            assertBottomLeadingImportPopup(popup, in: app)
            for source in ["photos", "files", "folder"] {
                let row = app.descendants(matching: .any)["button.batch_caption_queue.import.\(source)"].firstMatch
                bringImportControlIntoView(row, in: app)
                XCTAssertTrue(row.exists && row.isHittable, "Source menu clipped: \(source)")
                XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(row.frame))
            }
            attachSample(app, name: "seq278-\(name)-queue-sources")
            bringImportControlIntoView(app.buttons["button.batch_caption_queue.import.cancel"].firstMatch, in: app)
            app.buttons["button.batch_caption_queue.import.cancel"].firstMatch.tap()
            XCTAssertFalse(popup.exists)
            tapVisibleFileButton(open, in: app)
            assertBottomLeadingImportPopup(popup, in: app)
            let outside = UIDevice.current.userInterfaceIdiom == .pad
                ? CGVector(dx: 0.55, dy: 0.5) : CGVector(dx: 0.85, dy: 0.2)
            app.coordinate(withNormalizedOffset: outside).tap()
            let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: popup)
            XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed,
                           "Outside tap must dismiss without changing the queue")
            XCTAssertEqual(count.label, originalCount)
        }
        XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists)
        #endif
    }

    @MainActor
    func testImportMenuOutsideTapOwnsVideoSubtitleAndTimelineOnSimulator() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned simulator fixture only; no physical picker mutation.")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture(capturesInputState: true)
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("iPad landscape input routing regression.")
        }
        let popup = app.descendants(matching: .any)["popup.batch_caption_queue.import"].firstMatch
        let open = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN %@", ["button.openFiles", "File"]
        )).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        XCTAssertTrue(open.isHittable)
        let count = app.staticTexts["text.batch_caption_queue.count"].firstMatch
        let originalCount = count.label
        let play = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(play.exists)
        let originalPlaybackLabel = play.label
        let editor = app.descendants(matching: .any)["screen.editor"].firstMatch
        let selectedIndex = { () -> String? in
            (editor.value as? String)?.components(separatedBy: " | ")
                .first { $0.hasPrefix("selectedIndex ") }
        }
        let originalSelection = try XCTUnwrap(selectedIndex())
        let subtitle = app.staticTexts["row.subtitle_segment.2"].firstMatch
        XCTAssertTrue(subtitle.exists)
        let subtitleFrame = subtitle.frame
        let screen = app.frame
        XCTAssertTrue(screen.contains(subtitleFrame))
        let videoPoint = CGVector(dx: 0.85, dy: 0.2)
        let stage = app.descendants(matching: .any)["VideoSurfaceDragOwnershipProbe"].firstMatch
        XCTAssertTrue(stage.exists)
        XCTAssertTrue(stage.frame.contains(CGPoint(x: screen.minX + screen.width * videoPoint.dx,
                                                  y: screen.minY + screen.height * videoPoint.dy)))
        let regions: [(String, CGVector)] = [
            ("video", videoPoint),
            ("subtitle", CGVector(dx: (subtitleFrame.midX - screen.minX) / screen.width,
                                  dy: (subtitleFrame.midY - screen.minY) / screen.height)),
            ("timeline", CGVector(dx: 0.55, dy: 0.5))
        ]
        for mode in ["open", "source"] {
            for (region, point) in regions {
                tapVisibleFileButton(open, in: app)
                XCTAssertTrue(popup.waitForExistence(timeout: 10))
                if mode == "source" {
                    app.descendants(matching: .any)["button.batch_caption_queue.import.open_queue"].firstMatch.tap()
                    XCTAssertTrue(app.descendants(matching: .any)["button.batch_caption_queue.import.photos"].waitForExistence(timeout: 10))
                }
                attachSample(app, name: "uix280-\(mode)-\(region)-before")
                app.coordinate(withNormalizedOffset: point).tap()
                let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: popup)
                let result = XCTWaiter.wait(for: [dismissed], timeout: 5)
                attachSample(app, name: "uix280-\(mode)-\(region)-after")
                XCTAssertEqual(result, .completed, "\(mode) menu must own the outside \(region) tap")
                XCTAssertEqual(count.label, originalCount)
                XCTAssertEqual(play.label, originalPlaybackLabel)
                XCTAssertEqual(selectedIndex(), originalSelection)
                XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists)
            }
        }
        // The gate must be released after dismissing: a real player tap must
        // change playback, whereas the same tap under either menu must not.
        app.coordinate(withNormalizedOffset: videoPoint).tap()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", originalPlaybackLabel), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 5), .completed)
        attachSample(app, name: "uix280-normal-video-playback")
        play.tap()
        XCTAssertEqual(play.label, originalPlaybackLabel)
        #endif
    }

    @MainActor
    private func launchQueueScreenFixture(capturesInputState: Bool = false, interfaceSettings: String? = nil) throws -> XCUIApplication {
        let fixtureRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Reports/Fixtures")
        let video = fixtureRoot.appendingPathComponent("no_audio_fallback_8s.mp4")
        let subtitles = fixtureRoot.appendingPathComponent("no_audio_fallback_8s.srt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: video.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: subtitles.path))
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.suppressCoreTutorialForUITests()
        if capturesInputState {
            app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        }
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        if let interfaceSettings {
            app.launchEnvironment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"] = interfaceSettings
        } else if UIDevice.current.userInterfaceIdiom == .phone {
            app.launchEnvironment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"] =
                #"{"accentTheme":"rose-paper","trackpadToolColumnSide":"left","playbackWidgetPosition":"bottomOfTouchpad","textSizeStep":4}"#
        }
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = video.path
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = subtitles.path
        if !capturesInputState {
            app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        }
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        XCUIDevice.shared.orientation = .landscapeRight
        app.launch()
        let names = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "text.batch_caption_queue.filename."))
        guard names.firstMatch.waitForExistence(timeout: 30) else {
            attachSample(app, name: "seq278-missing-owned-queue")
            XCTFail("Owned QUE261 queue required")
            throw NSError(domain: "SEQ001V278.UIFixture", code: 1)
        }
        XCTAssertTrue(names.allElementsBoundByIndex.allSatisfy { $0.label.hasPrefix("QUE261-") })
        return app
    }

    private func assertVisibleQueueFrame(_ frame: CGRect, in screen: CGRect, avoiding transport: CGRect) {
        XCTAssertFalse(frame.isEmpty)
        XCTAssertTrue(screen.insetBy(dx: -1, dy: -1).contains(frame), "Queue outside screen: \(frame), screen=\(screen)")
        XCTAssertFalse(frame.intersects(transport), "Queue overlaps transport: \(frame), transport=\(transport)")
    }

    @MainActor
    private func bringQueueControlIntoView(_ control: XCUIElement, panel: XCUIElement, in app: XCUIApplication) {
        guard control.exists else { return }
        for attempt in 0..<4 {
            let viewport = panel.frame
            if viewport.insetBy(dx: -1, dy: -1).contains(control.frame), control.isHittable { return }
            // Narrow queues have an outer content scroller and a horizontal
            // action bar. Alternate actual drags inside those two viewports;
            // never tap a clipped control or change a scroll offset directly.
            let header = app.buttons["button.batch_caption_queue.toggle"].firstMatch
            let y = attempt.isMultiple(of: 2) ? control.frame.midY : header.frame.midY
            let localY = min(max(20, y - viewport.minY), viewport.height - 20)
            let movesLeft = control.frame.maxX > viewport.maxX
            let startX = movesLeft ? viewport.width - 20 : 20
            let endX = movesLeft ? 20 : viewport.width - 20
            let start = panel.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: startX, dy: localY))
            let end = panel.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: endX, dy: localY))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
    }

    @MainActor
    private func assertBottomLeadingImportPopup(_ popup: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(popup.waitForExistence(timeout: 10))
        let cancel = app.buttons["button.batch_caption_queue.import.cancel"].firstMatch
        bringImportControlIntoView(cancel, in: app)
        XCTAssertTrue(cancel.exists && cancel.isHittable)
        // isModal expands the accessibility container to the screen. Measure
        // its actual controls instead; cancel is 16pt inside the 300pt card.
        let rows = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier != %@",
            "button.batch_caption_queue.import.", "button.batch_caption_queue.import.cancel"
        )).allElementsBoundByIndex
        XCTAssertFalse(rows.isEmpty)
        let leading = cancel.frame.maxX + 16 - 300 - app.frame.minX
        // The phone's landscape notch adds a leading safe-area inset.
        XCTAssertGreaterThanOrEqual(leading, 15)
        XCTAssertLessThanOrEqual(leading, UIDevice.current.userInterfaceIdiom == .phone ? 100 : 18)
        XCTAssertGreaterThan(cancel.frame.maxY, app.frame.midY, "Import card must stay in the lower screen region")
        for control in rows + [cancel] {
            bringImportControlIntoView(control, in: app)
            XCTAssertTrue(control.isHittable)
            XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(control.frame), "Menu control outside screen: \(control.identifier)")
            XCTAssertGreaterThanOrEqual(control.frame.minX, app.frame.minX + 16)
            XCTAssertLessThanOrEqual(control.frame.maxX, app.frame.minX + leading + 300)
        }
    }

    @MainActor
    private func bringImportControlIntoView(_ control: XCUIElement, in app: XCUIApplication) {
        guard control.exists, !control.isHittable else { return }
        let scroll = app.scrollViews["scroll.batch_caption_queue.import"].firstMatch
        guard scroll.exists else { return }
        for _ in 0..<2 {
            scroll.swipeDown()
            if control.isHittable { return }
        }
        for _ in 0..<3 {
            scroll.swipeUp()
            if control.isHittable { return }
        }
    }

    @MainActor
    private func tapVisibleFileButton(_ control: XCUIElement, in app: XCUIApplication) {
        if UIDevice.current.userInterfaceIdiom == .phone, app.frame.height > app.frame.width {
            // The legacy footer's AX rectangle extends into the home-indicator
            // area. Probe its visible upper part before diagnosing queue input.
            control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        } else { control.tap() }
    }

    @MainActor
    private func waitForOrientation(_ orientation: UIDeviceOrientation, in app: XCUIApplication) {
        let predicate = NSPredicate { _, _ in
            orientation.isPortrait ? app.frame.height > app.frame.width : app.frame.width > app.frame.height
        }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: app)], timeout: 15)
        if result != .completed {
            let orientationState = XCTAttachment(string:
                "requested=\(orientation.rawValue) device=\(XCUIDevice.shared.orientation.rawValue) appFrame=\(app.frame)")
            orientationState.name = "queue-orientation-device-and-window"
            orientationState.lifetime = .keepAlways
            add(orientationState)
            attachSample(app, name: "queue-orientation-unready-\(orientation.rawValue)")
        }
        XCTAssertEqual(result, .completed, "Requested orientation did not appear on screen")
    }

    @MainActor
    private func waitForQueueHeight(_ panel: XCUIElement, relativeTo height: CGFloat, expanding: Bool) {
        let predicate = NSPredicate { _, _ in
            expanding ? panel.frame.height > height + 2 : panel.frame.height < height - 2
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: panel)], timeout: 8), .completed)
        waitForStableFrame(panel)
    }

    @MainActor
    private func waitForStableFrame(_ element: XCUIElement) {
        var previous = CGRect.null
        var stableSamples = 0
        let predicate = NSPredicate { _, _ in
            let frame = element.frame
            stableSamples = frame == previous && !frame.isEmpty ? stableSamples + 1 : 0
            previous = frame
            return stableSamples >= 2
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 8), .completed)
    }

    @MainActor
    func testQueueToolbarAndIndependentCardListLayoutOnSimulator() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned simulator only; no physical queue mutation.")
        #else
        continueAfterFailure = false
        let app = try launchQueueScreenFixture()
        XCUIDevice.shared.orientation = .landscapeRight
        let screen = app.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: screen.width * (UIDevice.current.userInterfaceIdiom == .phone ? 0.93 : 0.69),
                                 dy: screen.height * (UIDevice.current.userInterfaceIdiom == .phone ? 0.11 : 0.21))).tap()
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
        let footer = app.buttons["button.batch_caption_queue.output.subtitle_video"].firstMatch
        XCTAssertTrue(footer.exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.output_scope"].exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.output.srt"].exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.folder"].exists)
        let footerY = footer.frame.midY
        let translationClose = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Close", "닫기"]
        )).firstMatch
        if translationClose.waitForExistence(timeout: 3), translationClose.isHittable {
            translationClose.tap()
        }
        let outputIDs = ["output.subtitle_video", "output.burned_video", "cut_export"]
        let outputs = outputIDs.map { app.buttons["button.batch_caption_queue.\($0)"].firstMatch }
        for (id, button) in zip(outputIDs, outputs) {
            XCTAssertTrue(button.exists, "Missing footer output: \(id)")
            if UIDevice.current.userInterfaceIdiom == .pad {
                XCTAssertTrue(panel.frame.insetBy(dx: -1, dy: -1).contains(button.frame),
                              "Footer output clipped on iPad: \(id)")
            }
        }
        XCTAssertEqual(outputs.map { $0.frame.minX }, outputs.map { $0.frame.minX }.sorted())
        XCTAssertFalse(app.buttons["button.batch_caption_queue.collection_folder"].exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.photos_output_folder"].exists)
        XCTAssertFalse(app.buttons["button.batch_caption_queue.grant_folder"].exists)
        let before = count.label
        let firstBefore = firstVisibleQueueFilename(app)
        attachSample(app, name: "que273-native-toolbar-before-scroll")
        for _ in 0..<(UIDevice.current.userInterfaceIdiom == .phone ? 6 : 1) {
            dragQueue(app, upward: true)
            if firstVisibleQueueFilename(app) != firstBefore { break }
        }
        XCTAssertNotEqual(firstVisibleQueueFilename(app), firstBefore, "Actual queue rows must move")
        XCTAssertEqual(footer.frame.midY, footerY, accuracy: 2, "Queue footer must stay fixed while cards scroll")
        XCTAssertEqual(count.label, before, "Scrolling does not edit or start the queue")
        XCTAssertFalse(app.buttons["button.batch_caption_queue.pause"].exists)
        attachSample(app, name: "que273-native-toolbar-cards-progress")
        if UIDevice.current.userInterfaceIdiom == .phone { return }
        let expanded = panel.frame
        app.buttons["button.batch_caption_queue.toggle"].firstMatch.tap()
        XCTAssertLessThan(panel.frame.height, expanded.height)
        XCTAssertGreaterThanOrEqual(panel.frame.height, 43)
        XCTAssertFalse(panel.frame.intersects(transport.frame))
        attachSample(app, name: "que273-native-toolbar-collapsed")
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
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        XCUIDevice.shared.orientation = .landscapeRight
        app.launch()
        let count = app.descendants(matching: .any)["text.batch_caption_queue.count"].firstMatch
        let fileOpener = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label IN %@", "button.openFiles", ["File", "파일"]
        )).firstMatch
        XCTAssertTrue(fileOpener.waitForExistence(timeout: 30))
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
            // iOS Simulator can present its unsupported Translation sheet over
            // the editor at launch; dismiss its close control before opening Files.
            let translationClose = app.buttons.matching(NSPredicate(
                format: "label IN %@", ["Close", "닫기"]
            )).firstMatch
            if translationClose.waitForExistence(timeout: 10) { translationClose.tap() }
            let openFiles = app.buttons.matching(NSPredicate(
                format: "identifier == %@ OR label IN %@", "button.openFiles", ["File", "파일"]
            )).firstMatch
            XCTAssertTrue(openFiles.waitForExistence(timeout: 10))
            let frame = openFiles.frame
            XCTAssertFalse(frame.isEmpty)
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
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
            XCTAssertTrue(tapLabel(["FINALiER"], in: apps, timeout: 10))
            XCTAssertTrue(tapLabel(["queue-fixtures"], in: apps, timeout: 10))
        }
        XCTAssertTrue(tapLabel(["Open", "열기"], in: apps, timeout: 10))
    }

    @MainActor
    func testI7FolderImportPreservesSelectedAutoCaptionSettings() throws {
        executionTimeAllowance = 600
        continueAfterFailure = false
        Self.disableQuiescenceWaits()
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.suppressCoreTutorialForUITests()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCUIDevice.shared.orientation = .landscapeRight
        waitForOrientation(.landscapeRight, in: app)
        let existing = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        if existing.exists {
            let rows = visibleQueueItemSnapshot(in: app)
            if !rows.isEmpty {
                attachSample(app, name: "IPQ013H454-retained-queue-preserved")
                XCTFail("An existing nonempty queue was preserved; import cannot replace it.")
                return
            }
        }
        let home = app.descendants(matching: .any)["button.exit"].firstMatch
        if home.exists, home.isHittable { home.tap() }
        let openFiles = app.descendants(matching: .any)["button.openFiles"].firstMatch
        XCTAssertTrue(openFiles.waitForExistence(timeout: 30))
        waitForStableFrame(openFiles)
        attachSample(app, name: "IPQ013H454-stable-home-before-folder-import")
        let fileButton = openFiles.buttons.firstMatch
        if fileButton.exists { fileButton.tap() } else { openFiles.tap() }
        let openQueue = app.buttons["button.batch_caption_queue.import.open_queue"].firstMatch
        XCTAssertTrue(openQueue.waitForExistence(timeout: 10)); openQueue.tap()
        let addFolder = app.buttons["button.batch_caption_queue.import.folder"].firstMatch
        XCTAssertTrue(addFolder.waitForExistence(timeout: 10)); addFolder.tap()
        let pickers = waitForFolderPicker(primary: app, timeout: 30)
        XCTAssertFalse(pickers.isEmpty)
        attachPickerEvidence(pickers, name: "IPQ013H454-picker-initial")
        let insideI7 = pickers.contains { $0.navigationBars.matching(NSPredicate(
            format: "label IN %@", ["i7", "I7"])).firstMatch.exists }
        if !insideI7 && !tapLabel(["i7", "I7"], in: pickers, timeout: 5) {
            _ = tapLabel(["Downloads", "다운로드"], in: pickers, timeout: 8)
            if !tapLabel(["i7", "I7"], in: pickers, timeout: 8) {
                _ = tapLabel(["Browse", "둘러보기"], in: pickers, timeout: 2)
                _ = tapLabel(["On My iPad", "나의 iPad"], in: pickers, timeout: 8)
                _ = tapLabel(["Downloads", "다운로드"], in: pickers, timeout: 8)
                XCTAssertTrue(tapLabel(["i7", "I7"], in: pickers, timeout: 10), "Actual i7 folder was not found")
            }
        }
        attachPickerEvidence(pickers, name: "IPQ013H454-i7-folder-before-open")
        XCTAssertTrue(tapLabel(["Open", "열기"], in: pickers, timeout: 15))
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let extensionDialog = app.descendants(matching: .any)["dialog.batch_caption_queue.extensions"].firstMatch
        if extensionDialog.waitForExistence(timeout: 20) {
            let originals = app.buttons["button.batch_caption_queue.extensions.all.mp4"].firstMatch
            XCTAssertTrue(originals.waitForExistence(timeout: 10)); originals.tap()
            attachSample(app, name: "IPQ013H454-original-mp4-selection")
            let confirm = app.buttons["button.batch_caption_queue.extensions.confirm"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 10)); confirm.tap()
        }
        verifyI7ImportedCurrentSettings(in: app)
    }

    @MainActor
    func testI7ImportedQueuePreservesCurrentSettingsBeforeBenchmark() throws {
        executionTimeAllowance = 600
        continueAfterFailure = false
        Self.disableQuiescenceWaits()
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.suppressCoreTutorialForUITests()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCUIDevice.shared.orientation = .landscapeRight
        waitForOrientation(.landscapeRight, in: app)
        verifyI7ImportedCurrentSettings(in: app)
    }

    @MainActor
    private func verifyI7ImportedCurrentSettings(in app: XCUIApplication) {
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(filename.waitForExistence(timeout: 180), "Imported first video was not previewed")
        let opener = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(opener.waitForExistence(timeout: 30)); opener.tap()
        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10))
        waitForStableFrame(popup)
        let captionTab = app.buttons["button.video_analysis.tab.auto_caption"].firstMatch
        XCTAssertTrue(captionTab.waitForExistence(timeout: 5)); captionTab.tap()
        let caption = app.buttons["toggle.auto_caption_menu.auto_caption"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 10))
        XCTAssertTrue(["on", "켬"].contains(caption.value as? String ?? ""))
        attachSample(app, name: "IPQ013H454-selected-auto-caption-on")
        let vadTab = app.buttons["button.video_analysis.tab.vad"].firstMatch
        XCTAssertTrue(vadTab.waitForExistence(timeout: 5)); vadTab.tap()
        let vad = app.buttons["toggle.auto_caption_menu.vad"].firstMatch
        XCTAssertTrue(vad.waitForExistence(timeout: 5))
        XCTAssertTrue(["on", "켬"].contains(vad.value as? String ?? ""))
        attachSample(app, name: "IPQ013H454-selected-vad-on")
        let cutTab = app.buttons["button.video_analysis.tab.cut"].firstMatch
        XCTAssertTrue(cutTab.waitForExistence(timeout: 5)); cutTab.tap()
        let cut = app.buttons["toggle.auto_caption_menu.cut_analysis"].firstMatch
        XCTAssertTrue(cut.waitForExistence(timeout: 5))
        XCTAssertTrue(["off", "끔"].contains(cut.value as? String ?? ""))
        attachSample(app, name: "IPQ013H454-selected-cut-off-after-real-folder-import")
        // The popup has a full-screen tap-dismiss scrim and no close button.
        // The physical iPad's centered panel leaves this edge inside the scrim.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).tap()
        XCTAssertFalse(popup.waitForExistence(timeout: 3))
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        if !panel.waitForExistence(timeout: 5) {
            let exit = app.descendants(matching: .any)["button.exit"].firstMatch
            XCTAssertTrue(exit.waitForExistence(timeout: 15)); exit.tap()
        }
        XCTAssertTrue(panel.waitForExistence(timeout: 30))
        let items = collectVisibleQueueItems(in: app, expected: 20, timeout: 180)
        XCTAssertEqual(items.count, 20, "Real i7 MP4 count differs; preserved imported queue for inspection")
        XCTAssertTrue(items.values.allSatisfy { $0.name.hasPrefix("DJI_") && $0.name.uppercased().hasSuffix(".MP4") })
        XCTAssertTrue(items.values.allSatisfy { isReady($0.status) })
        attachSample(app, name: "IPQ013H454-all-i7-inputs-ready")
    }

    @MainActor
    func testI7QueueBenchmarksAllCurrentSettingsWithoutChangingTheSelection() throws {
        try exerciseI7QueueBenchmark(resumingExisting: false)
    }

    @MainActor
    func testI7QueueResumesExistingBenchmarkAndReopensGeneratedSubtitles() throws {
        try exerciseI7QueueBenchmark(resumingExisting: true)
    }

    @MainActor
    private func exerciseI7QueueBenchmark(resumingExisting: Bool) throws {
        executionTimeAllowance = 4 * 3600
        continueAfterFailure = false
        Self.disableQuiescenceWaits()
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.suppressCoreTutorialForUITests()
        if resumingExisting { app.activate() }
        else if app.state == .runningBackground || app.state == .runningForeground { app.activate() }
        else { app.launch() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let panel = app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 30))
        if resumingExisting {
            attachSample(app, name: "IPQ013H454-retained-benchmark-before-resume")
            let resume = app.buttons["button.batch_caption_queue.resume"].firstMatch
            if resume.waitForExistence(timeout: 5) {
                let ready = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: resume)
                XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed)
                resume.tap()
            } else {
                XCTAssertTrue(app.buttons["button.batch_caption_queue.pause"].firstMatch.exists
                              || (queueProgressCount(in: app) ?? 0) >= 20,
                              "Retained queue must be running or complete; never reset its completed items")
            }
        } else {
            let initial = collectVisibleQueueItems(in: app, expected: 20, timeout: 180)
            XCTAssertEqual(initial.count, 20)
            XCTAssertTrue(initial.values.allSatisfy { isReady($0.status) })
            let start = app.buttons["button.batch_caption_queue.start"].firstMatch
            XCTAssertTrue(start.waitForExistence(timeout: 15)); XCTAssertTrue(start.isEnabled); start.tap()
        }
        attachSample(app, name: "IPQ013H454-current-settings-queue-started")
        let begun = Date(), deadline = begun.addingTimeInterval(4 * 3600)
        var nextSample = Date().addingTimeInterval(60)
        var reachedTerminal = false
        while Date() < deadline {
            XCTAssertEqual(app.state, .runningForeground, "Main app left foreground during the physical benchmark")
            let status = app.descendants(matching: .any)["text.batch_caption_queue.status"].firstMatch
            if (queueProgressCount(in: app) ?? 0) >= 20
                || (status.exists && ["Completed", "완료"].contains(status.label)) {
                reachedTerminal = true; break
            }
            let resume = app.buttons["button.batch_caption_queue.resume"].firstMatch
            if resume.exists {
                attachSample(app, name: "IPQ013H454-unexpected-pause-preserved")
                XCTFail("Actual queue paused; retained state and logs must identify its cause")
                return
            }
            if Date() >= nextSample {
                attachSample(app, name: "IPQ013H454-progress-\(Int(Date().timeIntervalSince(begun)))s")
                nextSample = Date().addingTimeInterval(60)
            }
            Thread.sleep(forTimeInterval: 2)
        }
        XCTAssertTrue(reachedTerminal, "i7 queue did not complete within its bounded four-hour benchmark")
        if !panel.exists {
            let exit = app.descendants(matching: .any)["button.exit"].firstMatch
            XCTAssertTrue(exit.waitForExistence(timeout: 15)); exit.tap()
            XCTAssertTrue(panel.waitForExistence(timeout: 30))
        }
        let final = collectVisibleQueueItems(in: app, expected: 20, timeout: 180)
        XCTAssertEqual(final.count, 20)
        XCTAssertTrue(final.values.allSatisfy { isSuccessful($0.status) }, queueSnapshot(in: app))
        attachSample(app, name: "IPQ013H454-all-i7-terminal")
        print("IPQ013H454_NATIVE_UI elapsed_sec=\(Date().timeIntervalSince(begun)) count=\(final.count)")
        guard let captioned = final.sorted(by: { $0.value.name < $1.value.name })
            .first(where: { isCaptionComplete($0.value.status) }) else {
            XCTFail("No completed caption-bearing source to reopen; No Speech alone is not recognition proof")
            return
        }
        let itemID = String(captioned.key.dropFirst("row.batch_caption_queue.".count))
        let open = app.buttons["button.batch_caption_queue.open.\(itemID)"].firstMatch
        let list = app.scrollViews["list.batch_caption_queue.items"].firstMatch
        for _ in 0..<20 {
            if open.exists, open.isHittable { break }
            if list.exists, list.isHittable { list.swipeUp() }
        }
        XCTAssertTrue(open.waitForExistence(timeout: 15)); open.tap()
        let subtitle = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "label.subtitle_segment_text.")).firstMatch
        XCTAssertTrue(subtitle.waitForExistence(timeout: 60))
        XCTAssertFalse(subtitle.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        attachSample(app, name: "IPQ013H454-real-generated-subtitles-reopened")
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
        app.suppressCoreTutorialForUITests()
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
        if list.exists, list.isHittable {
            for _ in 0..<6 { list.swipeDown(velocity: .fast) }
        }
        while Date() < deadline, found.count < expected, noGrowthPasses < 6 {
            let before = found.count
            found.merge(visibleQueueItemSnapshot(in: app)) { _, latest in latest }
            observedQueueItems.merge(found) { _, new in new }
            noGrowthPasses = found.count == before ? noGrowthPasses + 1 : 0
            if found.count < expected, list.exists, list.isHittable {
                // A fling crosses several lazy rows in the compact iPad card.
                // Move less than half a viewport and stop before the next AX
                // snapshot so every original input is actually observed.
                let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
                let to = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.37))
                from.press(forDuration: 0.05, thenDragTo: to,
                           withVelocity: .slow, thenHoldForDuration: 0.15)
                Thread.sleep(forTimeInterval: 0.35)
            } else if found.count == before {
                Thread.sleep(forTimeInterval: 0.3)
            }
        }
        // Return to the first row so later UI controls and item-open checks are stable.
        if list.exists, list.isHittable {
            for _ in 0..<6 { list.swipeDown(velocity: .fast) }
        }
        if found.count < expected {
            attachSample(app, name: "queue-visible-item-count-\(found.count)-of-\(expected)")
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
        // Entries are replaced while recognition progresses. Query one tree;
        // resolving a previously captured child index races with that update.
        let values = app.debugDescription.components(separatedBy: .newlines)
            .filter { $0.contains("label.status_log") }
        let expression = try? NSRegularExpression(
            pattern: #"(?:Completed\s+|완료\s+)(\d+)(?:\s+of\s+\d+|/\d+개?)"#
        )
        for value in values {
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
        let logValues = app.debugDescription.components(separatedBy: .newlines)
            .filter { $0.contains("label.status_log") }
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
