import XCTest

final class AutoCaptionSettingsUITests: XCTestCase {
    @MainActor
    func testSaveRestoresAfterReopenAndRelaunchAndReportsChanges() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned settings simulator only")
        #else
        let app = launchFixture()
        openMenu(app)
        let save = app.buttons["button.auto_caption_menu.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        tap(save, in: app) // Establish an older saved file: live-only apply cannot pass relaunch.
        let caption = app.buttons["toggle.auto_caption_menu.auto_caption"].firstMatch
        let oldCaption = try XCTUnwrap(caption.value as? String)
        tap(caption, in: app)
        let selectedCaption = try XCTUnwrap(caption.value as? String)
        XCTAssertNotEqual(oldCaption, selectedCaption)
        tap(app.buttons["button.video_analysis.tab.vad"], in: app)
        let vad = app.buttons["toggle.auto_caption_menu.vad"].firstMatch
        let increase = app.buttons["button.waveform_vad_run.preset.increase"].firstMatch
        let decrease = app.buttons["button.waveform_vad_run.preset.decrease"].firstMatch
        if !increase.isEnabled && !decrease.isEnabled { tap(vad, in: app) }
        let preset = app.staticTexts["value.waveform_vad_run.preset"].firstMatch
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        let oldPreset = try XCTUnwrap(Int(preset.label))
        let step = increase.isEnabled ? increase : decrease
        XCTAssertTrue(step.isEnabled)
        tap(step, in: app)
        let selectedPreset = preset.label
        XCTAssertNotEqual(Int(selectedPreset), oldPreset)
        tap(app.buttons["button.video_analysis.tab.cut"], in: app)
        let cut = app.buttons["toggle.auto_caption_menu.cut_analysis"].firstMatch
        let oldCut = try XCTUnwrap(cut.value as? String)
        tap(cut, in: app)
        let selectedCut = try XCTUnwrap(cut.value as? String)
        XCTAssertNotEqual(selectedCut, oldCut)
        tap(save, in: app)
        let changed = app.staticTexts.matching(NSPredicate(format:
            "label CONTAINS %@ OR label CONTAINS %@", "Auto Caption settings saved:", "자동 자막 설정 저장:")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 5), "Changed settings must reach the visible log")
        attach(app, "settings-changed")
        tap(save, in: app)
        let unchanged = app.staticTexts.matching(NSPredicate(format:
            "label CONTAINS %@ OR label CONTAINS %@", "No changes.", "변경 사항이 없습니다.")).firstMatch
        XCTAssertTrue(unchanged.waitForExistence(timeout: 5))
        attach(app, "settings-unchanged")
        dismissMenu(app)
        openMenu(app)
        verifySaved(app, caption: selectedCaption, preset: selectedPreset, cut: selectedCut)
        app.terminate()
        app.suppressCoreTutorialForUITests()
        app.launch()
        openMenu(app)
        verifySaved(app, caption: selectedCaption, preset: selectedPreset, cut: selectedCut)
        attach(app, "settings-after-relaunch")
        dismissMenu(app)
        #endif
    }

    /// STTUNI1213: the model list shows its two groups. Attaches screenshots
    /// of the list's top and of the Cloud group.
    @MainActor
    func testModelListShowsOnDeviceAndCloudGroups() throws {
        let app = launchFixture()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        openMenu(app)
        tap(app.buttons["button.video_analysis.tab.auto_caption"], in: app)
        let onDevice = app.descendants(matching: .any)["header.stt_model_group.on_device"].firstMatch
        XCTAssertTrue(onDevice.waitForExistence(timeout: 5))
        attach(app, "model-list-on-device")
        let cloud = app.descendants(matching: .any)["header.stt_model_group.cloud"].firstMatch
        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        var swipes = 0
        while !(cloud.exists && cloud.isHittable), swipes < 6 {
            popup.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(cloud.exists, "The Cloud group must be in the model list")
        attach(app, "model-list-cloud")
        dismissMenu(app)
    }

    @MainActor
    func testSystemLoudnessUsesCommonControls() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned settings simulator only")
        #else
        let app = launchFixture()
        tap(app.descendants(matching: .any)["button.settings"].firstMatch, in: app)
        let system = app.buttons["button.settings.category.system"].firstMatch
        XCTAssertTrue(system.waitForExistence(timeout: 5))
        tap(system, in: app)
        let normalization = app.descendants(matching: .any)["toggle.settings.video_export_loudness_normalization"].firstMatch
        let panel = app.descendants(matching: .any)["panel.settings"].firstMatch
        let save = app.buttons["button.settings.save"].firstMatch
        func isVisible(_ element: XCUIElement) -> Bool {
            element.exists && !element.frame.isEmpty
                && element.frame.minY > system.frame.maxY
                && element.frame.maxY < save.frame.minY
        }
        for _ in 0..<6 {
            if isVisible(normalization) { break }
            panel.swipeUp()
        }
        attach(app, "system-loudness-toggle")
        XCTAssertTrue(isVisible(normalization))
        let target = app.sliders["slider.settings.video_export_loudness_target_lufs"].firstMatch
        if !target.exists { tap(normalization, in: app) }
        for _ in 0..<3 {
            if isVisible(target) { break }
            panel.swipeUp()
        }
        XCTAssertTrue(isVisible(target))
        attach(app, "system-loudness-common-controls")
        #endif
    }

    @MainActor private func launchFixture() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.suppressCoreTutorialForUITests()
        let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Reports/Fixtures")
        app.launchEnvironment = [
            "AISS_AUTOMATION_LOG_PATH": fixtures.deletingLastPathComponent()
                .appendingPathComponent("SET014A468/ui-settings.jsonl").path,
            "AISS_PRELOAD_LOCAL_FIXTURE": "1", "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "1",
            "AISS_PRELOAD_VIDEO_PATH": fixtures.appendingPathComponent("no_audio_fallback_8s.mp4").path,
            "AISS_PRELOAD_SRT_PATH": fixtures.appendingPathComponent("no_audio_fallback_8s.srt").path,
            "AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT": "1", "AISS_APP_CHANNEL": "internal",
            "AISS_MAX_PRELOAD_SEGMENTS": "40", "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
            "AISS_FORCE_LAUNCH_AD_MODE": "0", "AISS_PRODUCT_SURFACE": "beta"
        ]
        #if !targetEnvironment(simulator)
        app.launchEnvironment.removeValue(forKey: "AISS_AUTOMATION_LOG_PATH")
        app.launchEnvironment.removeValue(forKey: "AISS_PRELOAD_VIDEO_PATH")
        app.launchEnvironment.removeValue(forKey: "AISS_PRELOAD_SRT_PATH")
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        #endif
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        XCUIDevice.shared.orientation = .landscapeRight
        app.launch()
        let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "닫기"])).firstMatch
        if close.waitForExistence(timeout: 3), close.isHittable { close.tap() }
        return app
    }

    @MainActor private func tap(_ control: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        if !control.isEnabled {
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "enabled == true"), object: control)], timeout: 10), .completed)
        }
        XCTAssertTrue(control.isEnabled)
        if control.isHittable { control.tap(); return }
        let frame = control.frame
        XCTAssertFalse(frame.isEmpty)
        XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(frame))
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
    }

    @MainActor private func openMenu(_ app: XCUIApplication) {
        let menu = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 30))
        tap(menu, in: app)
        XCTAssertTrue(app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor private func dismissMenu(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.1)).tap()
        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: popup)], timeout: 5), .completed)
    }

    @MainActor private func verifySaved(_ app: XCUIApplication, caption: String, preset: String, cut: String) {
        tap(app.buttons["button.video_analysis.tab.auto_caption"], in: app)
        XCTAssertEqual(app.buttons["toggle.auto_caption_menu.auto_caption"].firstMatch.value as? String, caption)
        tap(app.buttons["button.video_analysis.tab.vad"], in: app)
        XCTAssertEqual(app.staticTexts["value.waveform_vad_run.preset"].firstMatch.label, preset)
        tap(app.buttons["button.video_analysis.tab.cut"], in: app)
        XCTAssertEqual(app.buttons["toggle.auto_caption_menu.cut_analysis"].firstMatch.value as? String, cut)
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name; screenshot.lifetime = .keepAlways; add(screenshot)
        let state = XCTAttachment(string: app.debugDescription)
        state.name = name + "-state"; state.lifetime = .keepAlways; add(state)
    }
}
