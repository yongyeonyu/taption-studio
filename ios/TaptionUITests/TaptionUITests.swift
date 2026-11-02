//
//  TaptionUITests.swift
//  TaptionUITests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import AVFoundation
import Foundation
import UIKit
import XCTest

final class TaptionUITests: XCTestCase {
    // Machine-local bench fixtures. Override per machine with
    // TAPTION_UI_TEST_BENCH_VIDEO / TAPTION_UI_TEST_BENCH_SRT when the default
    // host paths are absent — a missing file previously failed SILENTLY as a
    // downstream diagnostics timeout (DEX-113 trim XCUI repro).
    private var localVideoPath: String {
        if let override = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"] {
            return override
        }
        return repositoryFixturePath("Performance/taption-perf-30m.mp4")
    }
    private var localSrtPath: String {
        if let override = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"] {
            return override
        }
        return repositoryFixturePath("Performance/taption-perf-30m.srt")
    }

    private func repositoryFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    private func makeRepeatedReadOnlyZoomVideoFixture() throws -> String {
        let sourceURL = URL(fileURLWithPath: repositoryFixturePath("no_audio_fallback_8s.mp4"))
        let sourceAsset = AVURLAsset(url: sourceURL)
        let sourceDuration = sourceAsset.duration
        let sourceDurationSeconds = CMTimeGetSeconds(sourceDuration)
        guard sourceDurationSeconds.isFinite, sourceDurationSeconds > 0 else {
            throw NSError(
                domain: "TaptionUITests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Invalid source video duration at \(sourceURL.path)"]
            )
        }

        let composition = AVMutableComposition()
        var insertionTime = CMTime.zero
        let repeatCount = max(2, Int(ceil(16 / sourceDurationSeconds)))
        for _ in 0..<repeatCount {
            try composition.insertTimeRange(
                CMTimeRange(start: .zero, duration: sourceDuration),
                of: sourceAsset,
                at: insertionTime
            )
            insertionTime = CMTimeAdd(insertionTime, sourceDuration)
        }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("taption-read-only-selection-\(UUID().uuidString).mp4")
        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetPassthrough
        ) else {
            throw NSError(
                domain: "TaptionUITests",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Could not create repeated-video export session"]
            )
        }
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4

        let completion = DispatchSemaphore(value: 0)
        exportSession.exportAsynchronously {
            completion.signal()
        }
        guard completion.wait(timeout: .now() + 30) == .success,
              exportSession.status == .completed else {
            exportSession.cancelExport()
            throw exportSession.error ?? NSError(
                domain: "TaptionUITests",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Repeated-video fixture export failed"]
            )
        }
        return outputURL.path
    }
    private var longScrollbarSrtPath: String {
        repositoryFixturePath("subtitle_editor_scrollbar_long.srt")
    }
    private var ipadBurstReproBenchVideoPath: String {
        repositoryFixturePath("Performance/taption-perf-30m.mp4")
    }
    private var ipadBurstReproSrtPath: String {
        repositoryFixturePath("Performance/taption-perf-30m.srt")
    }
    private var longReproVideoPath: String {
        repositoryFixturePath("Performance/taption-perf-30m.mp4")
    }
    private var longReproSrtPath: String {
        repositoryFixturePath("Performance/taption-perf-30m.srt")
    }
    private let firstSubtitleText = "Taption performance subtitle 1"
    private let openFileTitle = "File"
    private let videoTitle = "Video"
    private let voiceLiveVADTitle = "Live VAD"
    private let voiceMarkStartTitle = "Mark Start"
    private let saveTitle = "Save"
    private let settingsTitle = "Settings"
    private let captionTitle = "Caption"
    private let helpTitle = "Help"
    private let seekZeroTitle = "Zero"
    private var currentDiagnosticsStartDate: Date?
    private var currentDiagnosticsRootURL: URL?

    private var usesPhysicalDeviceStagedFixture: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    /// Bundle id of the app that owns the staged-fixture seam.
    ///
    /// This bundle is attached to the shipping app through
    /// `TEST_TARGET_NAME = Taption`, but the seam (`BetaDeviceTestRunner`) is
    /// compiled only into `Taption Tests` (`#if TAPTION_TESTS_APP`,
    /// `ContentViewModel.swift:3055`). The device runner therefore exports
    /// `UI_TEST_HOST_BUNDLE_ID` (`TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID`) and the
    /// staged launchers target that app explicitly, so a run cannot silently
    /// drive an app that has no seam. Without the variable (simulator, manual
    /// Xcode runs) the bundle's default target application is used unchanged.
    private var stagedFixtureHostBundleID: String? {
        guard let raw = ProcessInfo.processInfo.environment["UI_TEST_HOST_BUNDLE_ID"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty else { return nil }
        return raw
    }

    private func stagedFixtureHostApplication() -> XCUIApplication {
        guard let bundleID = stagedFixtureHostBundleID else { return XCUIApplication() }
        return XCUIApplication(bundleIdentifier: bundleID)
    }

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        XCUIApplication().terminate()
        if let stagedFixtureHostBundleID {
            XCUIApplication(bundleIdentifier: stagedFixtureHostBundleID).terminate()
        }

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
        XCUIDevice.shared.orientation = name.contains("testPortrait") ? .portrait : .landscapeLeft
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    private func launchAppWithLocalFixture(
        forceKeyboardLayout: Bool = false,
        forceHelpScreen: Bool = false,
        maxPreloadSegments: String = "40",
        extraEnvironment: [String: String] = [:],
        language: String = "en",
        locale: String = "en_US"
    ) -> XCUIApplication {
        let resolvedLocalVideoPath =
            extraEnvironment["AISS_PRELOAD_VIDEO_PATH"] ?? localVideoPath
        let resolvedLocalSrtPath =
            extraEnvironment["AISS_PRELOAD_SRT_PATH"] ?? localSrtPath
        // Fail fast with the exact missing path instead of a downstream
        // 20s diagnostics timeout (DEX-113: fixture guard fails silently
        // when the host bench file is gone).
        if !usesPhysicalDeviceStagedFixture,
           !FileManager.default.fileExists(atPath: resolvedLocalVideoPath) {
            XCTFail(
                "Local fixture video missing at \(resolvedLocalVideoPath). Restore the bench file or set TAPTION_UI_TEST_BENCH_VIDEO (and TAPTION_UI_TEST_BENCH_SRT) to machine-local copies."
            )
        }
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        let diagnosticsRoot: URL?
        if usesPhysicalDeviceStagedFixture {
            // A physical-device XCTest process cannot read the app's host
            // filesystem. Leave this nil so diagnostic assertions take the
            // post-run app-container log-audit path instead of polling a
            // directory that only exists on the Mac.
            diagnosticsRoot = nil
        } else {
            let localRoot = uiTestDiagnosticsBaseRoot()
                .appendingPathComponent("tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest", isDirectory: true)
                .appendingPathComponent(sanitizedUITestName(), isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            currentDiagnosticsRootURL = localRoot
            try? FileManager.default.removeItem(at: localRoot)
            try? FileManager.default.createDirectory(
                at: localRoot,
                withIntermediateDirectories: true
            )
            diagnosticsRoot = localRoot
        }
        currentDiagnosticsRootURL = diagnosticsRoot
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = maxPreloadSegments
        if usesPhysicalDeviceStagedFixture {
            app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        } else {
            app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = resolvedLocalVideoPath
            app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = resolvedLocalSrtPath
        }
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        if let diagnosticsRoot {
            app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = diagnosticsRoot
                .appendingPathComponent("latest.jsonl", isDirectory: false)
                .path
            app.launchEnvironment["AISS_INTERACTION_LOG_PATH"] = diagnosticsRoot
                .appendingPathComponent("input.jsonl", isDirectory: false)
                .path
        }
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        if forceKeyboardLayout {
            app.launchEnvironment["AISS_FORCE_KEYBOARD_LAYOUT"] = "1"
        }
        if forceHelpScreen {
            app.launchEnvironment["AISS_FORCE_HELP_SCREEN"] = "1"
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(\(language))", "-AppleLocale", locale])
        currentDiagnosticsStartDate = Date().addingTimeInterval(-0.25)
        app.launch()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        return app
    }

    private func launchAppWithStagedBetaDeviceFixture(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = stagedFixtureHostApplication()
        app.suppressCoreTutorialForUITests()
        currentDiagnosticsRootURL = nil
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST"] = "1"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] = "stt_installed_small_prewarm"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME"] = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_MEDIA_FILENAME",
            defaultValue: "taption-heydealer-first180s.mp4"
        )
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME"] = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME",
            defaultValue: "taption-heydealer-first180s.srt"
        )
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_LOG_FILENAME"] = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_PROOF_LOG_FILENAME",
            defaultValue: "beta-device-test-stt_installed_small_prewarm.jsonl"
        )
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_TEST_DIRECTORY",
            defaultValue: "Documents/test"
        )
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS"] = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STT_PREWARM_DELAY_SECONDS",
            defaultValue: "10.0"
        )
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS"] = "0"
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        currentDiagnosticsStartDate = Date().addingTimeInterval(-0.25)
        app.launch()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        return app
    }

    private func launchAppWithStagedTouchKeyboardFixture(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = stagedFixtureHostApplication()
        app.suppressCoreTutorialForUITests()
        currentDiagnosticsRootURL = nil
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        let mediaFilename = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_MEDIA_FILENAME",
            defaultValue: "taption-heydealer-first180s.mp4"
        )
        let subtitleFilename = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME",
            defaultValue: "taption-heydealer-first180s.srt"
        )
        let proofLogFilename = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_PROOF_LOG_FILENAME",
            defaultValue: "beta-device-test-touch-keyboard-xcui.jsonl"
        )
        let testDirectory = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_TEST_DIRECTORY",
            defaultValue: "Documents/test"
        )
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["AISS_FORCE_TIMELINE_INLINE_EDIT"] = "1"
        app.launchEnvironment["AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE"] = "timeline"
        app.launchEnvironment["TAPTION_XCUI_STAGED_FIXTURE"] = "1"
        app.launchEnvironment["TAPTION_XCUI_TOUCH_KEYBOARD_PROOF"] = "1"
        app.launchEnvironment["TAPTION_XCUI_STAGED_MEDIA_FILENAME"] = mediaFilename
        app.launchEnvironment["TAPTION_XCUI_STAGED_SUBTITLE_FILENAME"] = subtitleFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST"] = "1"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] = "touch_keyboard_fixture"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME"] = mediaFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME"] = subtitleFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_LOG_FILENAME"] = proofLogFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] = testDirectory
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DURATION"] = stagedFixtureDurationSeconds(
            mediaFilename: mediaFilename
        )
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        currentDiagnosticsStartDate = Date().addingTimeInterval(-0.25)
        app.launch()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        return app
    }

    private func launchAppWithStagedTrackpadFixture(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = stagedFixtureHostApplication()
        app.suppressCoreTutorialForUITests()
        currentDiagnosticsRootURL = nil
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        let mediaFilename = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_MEDIA_FILENAME",
            defaultValue: "taption-heydealer-first180s.mp4"
        )
        let subtitleFilename = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME",
            defaultValue: "taption-heydealer-first180s.srt"
        )
        let proofLogFilename = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_PROOF_LOG_FILENAME",
            defaultValue: "beta-device-test-trackpad-xcui.jsonl"
        )
        let testDirectory = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STAGED_TEST_DIRECTORY",
            defaultValue: "Documents/test"
        )
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["TAPTION_XCUI_STAGED_FIXTURE"] = "1"
        app.launchEnvironment["TAPTION_XCUI_STAGED_MEDIA_FILENAME"] = mediaFilename
        app.launchEnvironment["TAPTION_XCUI_STAGED_SUBTITLE_FILENAME"] = subtitleFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST"] = "1"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] = "touch_keyboard_fixture"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME"] = mediaFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME"] = subtitleFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_LOG_FILENAME"] = proofLogFilename
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] = testDirectory
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DURATION"] = stagedFixtureDurationSeconds(
            mediaFilename: mediaFilename
        )
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        currentDiagnosticsStartDate = Date().addingTimeInterval(-0.25)
        app.launch()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        return app
    }

    private func launchAppForRealDocumentPicker(extraEnvironment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        currentDiagnosticsRootURL = nil
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        currentDiagnosticsStartDate = Date().addingTimeInterval(-0.25)
        app.launch()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        return app
    }

    private func physicalDeviceStagedEnvironmentValue(_ key: String, defaultValue: String) -> String {
        if let value = ProcessInfo.processInfo.environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty {
            return value
        }
        return defaultValue
    }

    @MainActor
    private func waitForBetaDeviceStatus(
        _ app: XCUIApplication,
        expected: String,
        timeout: TimeInterval
    ) -> XCUIElement? {
        let status = app.descendants(matching: .any)["status.beta_device_test"]
            .firstMatch
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if status.exists, status.value as? String == expected {
                return status
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return nil
    }

    /// Single source of truth for the STAGED fixture's declared duration.
    ///
    /// `BetaDeviceTestRunner.prepareBetaDeviceTestMedia` sets
    /// `videoState.duration` (and therefore `totalFrames`) straight from this
    /// override while loading the staged paired SRT unchanged. Declaring a
    /// 12-second timeline over 180-second staged media and a dense multi-minute
    /// subtitle file produced subtitles running far past the end of the media —
    /// 1000 staged subtitles plus their 999 gaps materialized 1999 rows — so the
    /// resulting vector-surface numbers described an impossible document rather
    /// than the product. Derive the declared duration from the staged media
    /// filename so media, subtitles and timeline agree; a lane may still override
    /// it deliberately with `TAPTION_XCUI_STAGED_DURATION_SECONDS`.
    private func stagedFixtureDurationSeconds(mediaFilename: String) -> String {
        if let explicit = ProcessInfo.processInfo
            .environment["TAPTION_XCUI_STAGED_DURATION_SECONDS"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !explicit.isEmpty {
            return explicit
        }
        // `taption-heydealer-first180s.mp4` -> 180
        if let match = mediaFilename.range(
            of: #"first([0-9]+)s"#,
            options: [.regularExpression, .caseInsensitive]
        ) {
            let digits = mediaFilename[match].filter(\.isNumber)
            if let seconds = Int(digits), seconds > 0 {
                return "\(seconds)"
            }
        }
        return "180"
    }

    private func uiTestDiagnosticsBaseRoot() -> URL {
        if let containerPath = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_LOG_ROOT"],
           !containerPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: containerPath, isDirectory: true)
        }

        let sourceURL = URL(fileURLWithPath: #filePath)
        let iosRoot = sourceURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return iosRoot
            .appendingPathComponent("Reports/Automation/UITests", isDirectory: true)
    }

    private func sanitizedUITestName() -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let sanitizedScalars = name.unicodeScalars.map { scalar -> Character in
            allowed.contains(scalar) ? Character(scalar) : "-"
        }
        let sanitized = String(sanitizedScalars)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-._"))
        return sanitized.isEmpty ? "unknown-test" : sanitized
    }

    private func diagnosticsLogURL(fileName: String) throws -> URL {
        guard let currentDiagnosticsRootURL else {
            throw NSError(
                domain: "TaptionUITests.Diagnostics",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "missing current diagnostics root"]
            )
        }
        return currentDiagnosticsRootURL
            .appendingPathComponent(fileName, isDirectory: false)
    }

    private func diagnosticsTimestamp(_ value: Any?) -> Date? {
        guard let timestamp = value as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: timestamp)
    }

    private func diagnosticsDouble(_ value: Any?) -> Double? {
        if let value = value as? Double {
            return value
        }
        if let value = value as? Int {
            return Double(value)
        }
        if let value = value as? NSNumber {
            return value.doubleValue
        }
        return nil
    }

    private func diagnosticsBool(_ value: Any?) -> Bool? {
        if let value = value as? Bool {
            return value
        }
        if let value = value as? NSNumber {
            return value.boolValue
        }
        if let value = value as? String {
            switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "1", "true", "yes", "y", "on":
                return true
            case "0", "false", "no", "n", "off":
                return false
            default:
                return nil
            }
        }
        return nil
    }

    private func currentDiagnosticsEntriesSnapshot(fileName: String) throws -> [[String: Any]] {
        let url = try diagnosticsLogURL(fileName: fileName)
        let contents = try String(contentsOf: url, encoding: .utf8)
        let lines = contents.split(whereSeparator: \.isNewline)
        let startDate = currentDiagnosticsStartDate ?? .distantPast
        return lines.compactMap { line -> [String: Any]? in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let dictionary = object as? [String: Any] else {
                return nil
            }
            guard let timestamp = diagnosticsTimestamp(dictionary["timestamp"]) else {
                return nil
            }
            return timestamp >= startDate ? dictionary : nil
        }
    }

    private func readDiagnosticsEntries(
        fileName: String,
        timeout: TimeInterval = 2
    ) -> [[String: Any]] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastErrorDescription = "missing \(fileName)"

        while Date() < deadline {
            do {
                let entries = try currentDiagnosticsEntriesSnapshot(fileName: fileName)
                if !entries.isEmpty {
                    return entries
                }
                lastErrorDescription = "no current-run entries in \(fileName)"
            } catch {
                lastErrorDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("Failed to load current-run diagnostics from \(fileName): \(lastErrorDescription)")
        return []
    }

    private func inputDiagnosticsEntries(timeout: TimeInterval = 2) -> [[String: Any]] {
        readDiagnosticsEntries(fileName: "input.jsonl", timeout: timeout)
    }

    private func latestDiagnosticsEntries(timeout: TimeInterval = 2) -> [[String: Any]] {
        readDiagnosticsEntries(fileName: "latest.jsonl", timeout: timeout)
    }

    private func waitForDiagnosticsEntry(
        fileName: String,
        event: String,
        timeout: TimeInterval = 5,
        matching predicate: @escaping ([String: Any]) -> Bool = { _ in true },
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var lastEntries: [[String: Any]] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: fileName)) ?? []
            lastEntries = entries.filter { ($0["event"] as? String) == event }
            if let match = lastEntries.last(where: predicate) {
                return match
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail(
            "Missing diagnostics event \(event) in \(fileName); recent=\(lastEntries.suffix(8))",
            file: file,
            line: line
        )
        return [:]
    }

    private func waitForElementLabel(
        _ element: XCUIElement,
        equals expectedLabel: String,
        timeout: TimeInterval = 3
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.label == expectedLabel {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return element.exists && element.label == expectedLabel
    }

    private func waitForAccessibilityValue(
        _ element: XCUIElement,
        containing tokens: [String],
        timeout: TimeInterval = 3,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> String {
        let deadline = Date().addingTimeInterval(timeout)
        var lastValue = ""
        while Date() < deadline {
            if element.exists {
                lastValue = String(describing: element.value ?? "")
                let normalizedValue = lastValue.lowercased()
                if tokens.allSatisfy({ normalizedValue.contains($0.lowercased()) }) {
                    return lastValue
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail(
            "Missing accessibility value tokens \(tokens) in \(element.identifier); lastValue=\(lastValue)",
            file: file,
            line: line
        )
        return lastValue
    }

    private func currentAutomationSessionID() throws -> String? {
        let latestEntries = try currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")
        return latestEntries.last(where: {
            let event = $0["event"] as? String
            return event == "app_launched" || event == "diagnostic_session_started"
        })?["automation_session_id"] as? String
    }

    private func diagnosticsEntry(_ entry: [String: Any], matches sessionID: String?) -> Bool {
        guard let sessionID, !sessionID.isEmpty else { return true }
        guard let value = entry["automation_session_id"] as? String,
              !value.isEmpty else {
            return true
        }
        return value == sessionID
    }

    private func sttPrewarmTouchOverlapMilliseconds() throws -> Double {
        let latestEntries = try currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")
        let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")
        let sessionID = try currentAutomationSessionID()
        var prewarmWindows: [(start: Date, end: Date)] = []
        var pendingPrewarmStart: Date?

        for entry in latestEntries where diagnosticsEntry(entry, matches: sessionID) {
            let event = entry["event"] as? String
            let timestamp = diagnosticsTimestamp(entry["timestamp"])
            switch event {
            case "whisper_menu_model_prewarm_started":
                pendingPrewarmStart = timestamp
            case "whisper_menu_model_prewarm_completed":
                if let start = pendingPrewarmStart,
                   let end = timestamp,
                   end >= start {
                    prewarmWindows.append((start, end))
                }
                pendingPrewarmStart = nil
            case "whisper_menu_model_prewarm_cancelled",
                 "whisper_menu_model_prewarm_failed":
                pendingPrewarmStart = nil
            case "whisper_menu_model_recognition_prepare_completed":
                guard (entry["recognition_prepare_source"] as? String) == "prewarm_task",
                      diagnosticsBool(entry["recognition_prepare_cache_hit"]) == true,
                      (entry["status"] as? String) == "ok",
                      let end = timestamp,
                      let waitElapsed = diagnosticsDouble(entry["recognition_prepare_wait_elapsed_sec"]),
                      waitElapsed >= 0 else {
                    continue
                }
                prewarmWindows.append((end.addingTimeInterval(-waitElapsed), end))
            default:
                continue
            }
        }

        let dragWindows: [(start: Date, end: Date)] = inputEntries.compactMap { entry in
            guard (entry["event"] as? String) == "input_touch_trackpad_drag_summary",
                  diagnosticsEntry(entry, matches: sessionID),
                  diagnosticsBool(entry["current_session_marker"]) == true
                    || diagnosticsBool(entry["has_current_session_marker"]) == true,
                  let inputKind = entry["input_kind"] as? String,
                  inputKind == "touch" || inputKind == "multi_touch",
                  let end = diagnosticsTimestamp(entry["timestamp"]),
                  let elapsedMs = diagnosticsDouble(entry["touch_down_elapsed_ms"]),
                  elapsedMs >= 0 else {
                return nil
            }
            return (end.addingTimeInterval(-elapsedMs / 1000.0), end)
        }

        var maxOverlap = 0.0
        for prewarmWindow in prewarmWindows {
            for dragWindow in dragWindows {
                let start = max(prewarmWindow.start, dragWindow.start)
                let end = min(prewarmWindow.end, dragWindow.end)
                if end > start {
                    maxOverlap = max(maxOverlap, end.timeIntervalSince(start) * 1000.0)
                }
            }
        }
        return maxOverlap
    }

    private func assertCurrentRunTrackpadLatencyDiagnostics(
        step: String,
        timeout: TimeInterval = 3,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        var lastLatencyEntries: [[String: Any]] = []
        var lastFailureDescription = "missing trackpad latency diagnostics"

        while Date() < deadline {
            let inputEntries = (try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? []
            lastLatencyEntries = inputEntries.filter {
                ($0["event"] as? String) == "input_touch_trackpad_latency"
            }
            let hasModeLock = lastLatencyEntries.contains {
                ($0["latency_kind"] as? String) == "first_mode_lock"
                    && diagnosticsDouble($0["touch_down_elapsed_ms"]) != nil
            }
            let hasFirstPreview = lastLatencyEntries.contains {
                (($0["latency_kind"] as? String) ?? "").hasPrefix("first_preview_")
                    && diagnosticsDouble($0["touch_down_elapsed_ms"]) != nil
            }
            if hasModeLock && hasFirstPreview {
                return
            }
            lastFailureDescription = "latency entries=\(lastLatencyEntries)"
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) should emit first mode-lock and first-preview trackpad latency diagnostics; \(lastFailureDescription)", file: file, line: line)
    }

    private func playbackToggleEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "video_playback_toggled" }
    }

    private func inputEditorTraceEntries(
        action: String,
        phase: String
    ) -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? [])
            .filter {
                ($0["event"] as? String) == "input_editor_trace"
                    && ($0["action"] as? String) == action
                    && ($0["phase"] as? String) == phase
            }
    }

    private func waitForInputEditorTrace(
        after initialCount: Int,
        action: String,
        phase: String,
        timeout: TimeInterval,
        step: String
    ) -> Int {
        guard currentDiagnosticsRootURL != nil else {
            RunLoop.current.run(until: Date().addingTimeInterval(timeout))
            let attachment = XCTAttachment(
                string: "\(step): host-side \(action)/\(phase) audit required"
            )
            attachment.name = "\(step)-physical-input-log-audit-deferred"
            attachment.lifetime = .keepAlways
            add(attachment)
            return initialCount
        }

        let deadline = Date().addingTimeInterval(timeout)
        var entries = inputEditorTraceEntries(action: action, phase: phase)
        while Date() < deadline {
            entries = inputEditorTraceEntries(action: action, phase: phase)
            if entries.count > initialCount {
                return entries.count
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail("\(step) missing \(action)/\(phase); entries=\(entries)")
        return entries.count
    }

    private func lHandleDragEntries() -> [[String: Any]] {
        ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? [])
            .filter { ($0["event"] as? String) == "editor_layout_l_handle_drag" }
    }

    private func waitForLHandleDragEntry(
        after initialCount: Int,
        mode: String,
        phase: String,
        hitTarget: String,
        timeout: TimeInterval = 3,
        debugContext: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var latestEntries = lHandleDragEntries()

        while Date() < deadline {
            latestEntries = lHandleDragEntries()
            let recentEntries = latestEntries.dropFirst(min(initialCount, latestEntries.count))
            if let matchingEntry = recentEntries.last(where: {
                ($0["mode"] as? String) == mode
                    && ($0["phase"] as? String) == phase
                    && ($0["touch_source"] as? String) == "l_handle"
                    && ($0["hit_target"] as? String) == hitTarget
            }) {
                return matchingEntry
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail(
            "Missing L-handle drag \(phase) log for mode=\(mode) hitTarget=\(hitTarget) after \(initialCount); \(debugContext); recent=\(latestEntries.suffix(6)); diagnosticsTail=\(latestDiagnosticsEntries(timeout: 0.2).suffix(8))",
            file: file,
            line: line
        )
        return [:]
    }

    private func performLHandleCoordinateDragProof(
        app: XCUIApplication,
        handle: XCUIElement,
        mode: String,
        hitTarget: String,
        localProbePoints: [(String, CGPoint)],
        dragOffset: CGVector,
        touchFrameOverride: CGRect? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertTrue(handle.exists, "Missing L-handle for \(mode)", file: file, line: line)

        for (probeKind, localPoint) in localProbePoints {
            let beforeCount = lHandleDragEntries().count
            let frame = touchFrameOverride ?? handle.frame
            XCTAssertGreaterThan(frame.width, 0, "Invalid L-handle width for \(mode)", file: file, line: line)
            XCTAssertGreaterThan(frame.height, 0, "Invalid L-handle height for \(mode)", file: file, line: line)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(
                CGVector(
                    dx: frame.minX + localPoint.x,
                    dy: frame.minY + localPoint.y
                )
            )
            let end = start.withOffset(dragOffset)
            start.press(forDuration: 0.18, thenDragTo: end)
            let debugContext = "probe=\(probeKind) appFrame=\(app.frame) handleFrame=\(handle.frame) touchFrame=\(frame) localPoint=\(localPoint) dragOffset=\(dragOffset) isHittable=\(handle.isHittable)"

            let began = waitForLHandleDragEntry(
                after: beforeCount,
                mode: mode,
                phase: "began",
                hitTarget: hitTarget,
                debugContext: debugContext,
                file: file,
                line: line
            )
            let ended = waitForLHandleDragEntry(
                after: beforeCount,
                mode: mode,
                phase: "ended",
                hitTarget: hitTarget,
                debugContext: debugContext,
                file: file,
                line: line
            )
            XCTAssertEqual(began["hit_test_priority"] as? String, "frontmost_l_handle", file: file, line: line)
            XCTAssertEqual(ended["hit_test_priority"] as? String, "frontmost_l_handle", file: file, line: line)
            XCTAssertEqual(diagnosticsDouble(began["topmost_z_index"]) ?? -1, 10_000, accuracy: 0.001, file: file, line: line)
            XCTAssertEqual(diagnosticsDouble(ended["topmost_z_index"]) ?? -1, 10_000, accuracy: 0.001, file: file, line: line)
            XCTAssertGreaterThan(
                abs(diagnosticsDouble(ended["translation_x"]) ?? 0)
                    + abs(diagnosticsDouble(ended["translation_y"]) ?? 0),
                0.001,
                "L-handle \(mode) \(probeKind) drag should produce owner translation",
                file: file,
                line: line
            )

            let attachment = XCTAttachment(
                string: "mode=\(mode) probe=\(probeKind) start=\(localPoint) handleFrame=\(frame) began=\(began) ended=\(ended)"
            )
            attachment.name = "l-handle-\(mode)-\(probeKind)-owner-log"
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        XCTAssertTrue(app.exists, "App should remain alive after L-handle drags", file: file, line: line)
    }

    private func assertLHandleNearbyNoSteal(
        app: XCUIApplication,
        handle: XCUIElement,
        touchFrameOverride: CGRect? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let beforeCount = lHandleDragEntries().count
        let frame = touchFrameOverride ?? handle.frame
        let outsideMargin: CGFloat = 28
        let appOrigin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let leading = appOrigin.withOffset(
            CGVector(dx: max(1, frame.minX - outsideMargin), dy: max(1, frame.midY))
        )
        let trailing = appOrigin.withOffset(
            CGVector(dx: min(app.frame.maxX - 1, frame.maxX + outsideMargin), dy: max(1, frame.midY))
        )

        leading.press(forDuration: 0.18, thenDragTo: leading.withOffset(CGVector(dx: -24, dy: 0)))
        trailing.press(forDuration: 0.18, thenDragTo: trailing.withOffset(CGVector(dx: 24, dy: 0)))
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))

        let afterCount = lHandleDragEntries().count
        XCTAssertEqual(
            afterCount,
            beforeCount,
            "Outside L-handle probes should not be stolen by the frontmost handle; before=\(beforeCount) after=\(afterCount)",
            file: file,
            line: line
        )
    }

    private func waitForPlaybackToggle(
        after initialCount: Int,
        isPlaying expectedIsPlaying: Bool,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Int {
        let deadline = Date().addingTimeInterval(5)
        var latestEntries = playbackToggleEntries()

        while Date() < deadline {
            latestEntries = playbackToggleEntries()
            if latestEntries.count > initialCount,
               let latest = latestEntries.last,
               (latest["is_playing"] as? Bool) == expectedIsPlaying {
                return latestEntries.count
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        let recentEntries = ((try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []).suffix(20)
        XCTFail(
            "\(step) missing video_playback_toggled is_playing=\(expectedIsPlaying); entries=\(latestEntries); recent=\(Array(recentEntries))",
            file: file,
            line: line
        )
        return latestEntries.count
    }

    private func assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(step: String) {
        // Physical-device staging cannot read the app sandbox directly from
        // the XCTest runner. The same current-session log is pulled and
        // audited from the host after the run; keep the on-device interaction
        // assertions active instead of failing early on a simulator-only
        // diagnostics path.
        guard currentDiagnosticsRootURL != nil else {
            let attachment = XCTAttachment(
                string: "\(step): host-side app-container/iCloud log audit required"
            )
            attachment.name = "\(step)-physical-log-audit-deferred"
            attachment.lifetime = .keepAlways
            add(attachment)
            return
        }
        let inputEntries = inputDiagnosticsEntries(timeout: 3)
        let latestEntries = latestDiagnosticsEntries(timeout: 3)

        let inputFailures = inputEntries.filter {
            ($0["event"] as? String) == "input_text_focus"
                && ($0["phase"] as? String) == "focus_retry_exhausted"
        }
        XCTAssertTrue(
            inputFailures.isEmpty,
            "\(step) should not emit focus_retry_exhausted in the current run"
        )

        let keyboardHideDismissals = inputEntries.filter {
            ($0["event"] as? String) == "input_editor_trace"
                && ($0["action"] as? String) == "keyboard_hide"
                && ($0["phase"] as? String) == "responder_requested_terminal_editing_exit"
        }
        XCTAssertTrue(
            keyboardHideDismissals.isEmpty,
            "\(step) should not emit keyboard-hide diagnostics in the current run"
        )

        let focusDropsToNormal = inputEntries.filter {
            ($0["event"] as? String) == "input_editor_trace"
                && ($0["action"] as? String) == "text_focus"
                && ($0["phase"] as? String) == "blur_dropped_to_normal"
        }
        XCTAssertTrue(
            focusDropsToNormal.isEmpty,
            "\(step) should not drop the inline editor to normal from a blur event in the current run"
        )

        let editorSessionExits = latestEntries.filter {
            ($0["event"] as? String) == "editor_session_exited"
        }
        XCTAssertTrue(
            editorSessionExits.isEmpty,
            "\(step) should not emit editor_session_exited in the current run"
        )
    }

    private func assertCurrentRunPublishedCaretFocus(
        after initialCount: Int,
        step: String
    ) {
        guard currentDiagnosticsRootURL != nil else {
            let attachment = XCTAttachment(
                string: "\(step): host-side canonical focus publication audit required"
            )
            attachment.name = "\(step)-physical-focus-log-audit-deferred"
            attachment.lifetime = .keepAlways
            add(attachment)
            return
        }
        let deadline = Date().addingTimeInterval(3)
        var matchingEntries: [[String: Any]] = []
        while Date() < deadline {
            let inputEntries =
                (try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? []
            matchingEntries = inputEntries.filter {
                ($0["event"] as? String) == "input_editor_trace"
                    && ($0["action"] as? String) == "text_focus"
                    && [
                        "focus_state_reconciled_from_live_responder",
                        "focused_committed"
                    ].contains($0["phase"] as? String)
            }
            if matchingEntries.count > initialCount {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail(
            "\(step) should publish the canonical focused state after caret restoration; entries=\(matchingEntries)"
        )
    }

    private func assertCurrentRunDiagnosticsSuppressScrubTransfer(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing scrub-transfer diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let suppressedEntry = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "selected_subtitle_change"
                        && ($0["phase"] as? String) == "applied_without_text_transfer"
                        && ($0["suppressed_text_transfer"] as? Bool) == true
                }) else {
                    lastFailureDescription = "missing scrub-driven selected_subtitle_change suppression diagnostics"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let suppressedDate = diagnosticsTimestamp(suppressedEntry["timestamp"]) else {
                    lastFailureDescription = "missing readable suppression timestamp"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                guard let scrubBeginEntry = inputEntries.last(where: {
                    guard ($0["event"] as? String) == "input_editor_trace",
                          ($0["action"] as? String) == "timeline_user_navigation",
                          ($0["phase"] as? String) == "began",
                          ($0["cancels_pending_text_editing_transfer"] as? Bool) == true,
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp <= suppressedDate
                }) else {
                    lastFailureDescription = "missing timeline scrub begin diagnostics with transfer cancellation before suppression"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                let scrubBeginDate = diagnosticsTimestamp(scrubBeginEntry["timestamp"]) ?? suppressedDate

                guard let cancelledEntry = inputEntries.last(where: {
                    guard ($0["event"] as? String) == "input_text_navigation_lifecycle",
                          ($0["phase"] as? String) == "focus_transfer_cancelled_preserved",
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= scrubBeginDate && timestamp <= suppressedDate
                }) else {
                    lastFailureDescription = "missing focus_transfer_cancelled_preserved between scrub begin and suppression"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    cancelledEntry["pending_transfer_id"] as? String ?? "",
                    "",
                    "\(step) should clear the pending transfer when scrub begins"
                )

                let suppressionSource = suppressedEntry["suppression_source"] as? String ?? ""
                XCTAssertTrue(
                    suppressionSource == "globalCanvas" || suppressionSource == "timelineTrackpad",
                    "\(step) should suppress transfer only for scrub-driven selection changes, got \(suppressionSource)"
                )
                XCTAssertEqual(
                    suppressedEntry["keyboard_pending_transfer_id"] as? String ?? "",
                    "",
                    "\(step) should not leave a pending transfer after scrub-driven selection change"
                )
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func assertCurrentRunDiagnosticsRecordKeyboardPreservingTouch(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing keyboard-preserving touch diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let beganEntry = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_text_navigation_lifecycle"
                        && ($0["phase"] as? String) == "keyboard_navigation_interaction_began"
                }) else {
                    lastFailureDescription = "missing keyboard_navigation_interaction_began"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                let beganDate = diagnosticsTimestamp(beganEntry["timestamp"]) ?? .distantPast
                guard let endedEntry = inputEntries.first(where: {
                    guard ($0["event"] as? String) == "input_text_navigation_lifecycle",
                          ($0["phase"] as? String) == "keyboard_navigation_interaction_ended_preserved",
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= beganDate
                }) else {
                    lastFailureDescription = "missing keyboard_navigation_interaction_ended_preserved"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    endedEntry["preserve_retention"] as? Bool ?? false,
                    true,
                    "\(step) should preserve keyboard retention when the recent touch ends"
                )
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func assertCurrentRunDiagnosticsPreserveSameSegmentBlur(step: String) {
        let deadline = Date().addingTimeInterval(3)
        var lastFailureDescription = "missing same-segment blur preservation diagnostics"

        while Date() < deadline {
            do {
                let inputEntries = try currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")

                guard let injectedEntry = inputEntries.last(where: {
                    ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "text_focus"
                        && ($0["phase"] as? String) == "synthetic_same_segment_blur_injected"
                }) else {
                    lastFailureDescription = "missing synthetic_same_segment_blur_injected"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                let injectedDate = diagnosticsTimestamp(injectedEntry["timestamp"]) ?? .distantPast
                guard let preservedEntry = inputEntries.first(where: {
                    guard ($0["event"] as? String) == "input_editor_trace",
                          ($0["action"] as? String) == "text_focus",
                          let phase = $0["phase"] as? String,
                          (
                              phase == "blur_preserved_same_segment_refocus"
                                  || phase == "blur_preserved_locked_editing"
                          ),
                          let timestamp = diagnosticsTimestamp($0["timestamp"]) else {
                        return false
                    }
                    return timestamp >= injectedDate
                }) else {
                    lastFailureDescription = "missing same-segment blur preservation after synthetic injection"
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    continue
                }

                XCTAssertEqual(
                    preservedEntry["target_segment_id"] as? String ?? "",
                    injectedEntry["target_segment_id"] as? String ?? "",
                    "\(step) should preserve a blur that lands on the still-selected segment"
                )
                if (preservedEntry["phase"] as? String) == "blur_preserved_same_segment_refocus" {
                    XCTAssertEqual(
                        preservedEntry["had_any_recent_keyboard_preserving_touch"] as? Bool ?? false,
                        true,
                        "\(step) should preserve the same-segment blur only when a recent keyboard-preserving touch is still active"
                    )
                }
                return
            } catch {
                lastFailureDescription = error.localizedDescription
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }

        XCTFail("\(step) \(lastFailureDescription)")
    }

    private func isolatedFixtureVideoPath(sourcePath: String, linkName: String) -> String {
        let fileManager = FileManager.default
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent("taption-uitest-fixtures", isDirectory: true)
        let linkURL = directoryURL.appendingPathComponent(linkName, isDirectory: false)
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try? fileManager.removeItem(at: linkURL)
        try? fileManager.createSymbolicLink(
            at: linkURL,
            withDestinationURL: URL(fileURLWithPath: sourcePath)
        )
        return linkURL.path
    }

    private func openHelpScreen(in app: XCUIApplication) {
        let directHelpButton = specialElement(app, id: "button.help")
        if directHelpButton.waitForExistence(timeout: 2) {
            directHelpButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            let phoneMoreButton = specialElement(app, id: "button.phone.tab.more")
            tapSpecialElement(phoneMoreButton, failureMessage: "Missing Help button and phone More tab")

            let phoneMorePopup = specialElement(app, id: "popup.phone_more_menu")
            XCTAssertTrue(phoneMorePopup.waitForExistence(timeout: 5), "Phone More menu did not open")
            let phoneHelpButton = specialElement(app, id: "button.phone_more_menu.help")
            XCTAssertTrue(
                phoneHelpButton.waitForExistence(timeout: 5),
                "Missing Help action in phone More menu"
            )
            let phoneMoreScrollView = phoneMorePopup.descendants(matching: .scrollView).firstMatch
            XCTAssertTrue(
                phoneMoreScrollView.waitForExistence(timeout: 2),
                "Missing scroll surface in phone More menu"
            )
            for _ in 0..<8 where !phoneHelpButton.isHittable {
                phoneMoreScrollView.swipeUp()
            }
            XCTAssertTrue(phoneHelpButton.isHittable, "Help action did not scroll into view")
            phoneHelpButton.tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5), "Missing Help screen")
    }

    private func keyboardNavigationDebugSummary(_ app: XCUIApplication) -> String {
        let textInputs = app.textViews.allElementsBoundByIndex.prefix(6).map { element in
            "\(element.identifier):exists=\(element.exists),hittable=\(element.isHittable)"
        }.joined(separator: ";")
        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let retiredPreviousButton = specialElement(app, id: "button.trackpad.special.previous")
        let retiredNextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        func elementSummary(_ element: XCUIElement) -> String {
            guard element.exists else {
                return "false/false/frame=nil"
            }
            return "true/\(element.isHittable)/frame=\(NSCoder.string(for: element.frame))"
        }
        let editorValue = editorDebugValue(app) ?? "nil"
        return [
            "keyboard=\(app.keyboards.firstMatch.exists)",
            "transportPrevious=\(elementSummary(previousButton))",
            "transportNext=\(elementSummary(nextButton))",
            "retiredSpecialPrevious=\(retiredPreviousButton.exists)",
            "retiredSpecialNext=\(retiredNextButton.exists)",
            "cursorLeft=\(elementSummary(cursorLeftButton))",
            "cursorRight=\(elementSummary(cursorRightButton))",
            "editorValue=\(editorValue)",
            "textInputs=[\(textInputs)]"
        ].joined(separator: " ")
    }

    private func specialElement(_ app: XCUIApplication, id: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: id)
            .firstMatch
    }

    private func tapSpecialElement(_ element: XCUIElement, failureMessage: String) {
        guard element.waitForExistence(timeout: 2) else {
            XCTFail(failureMessage)
            return
        }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func keyboardHideButton(_ app: XCUIApplication) -> XCUIElement {
        app.keyboards.firstMatch.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", "hide", "hide"))
            .firstMatch
    }

    /// Everything a reader needs to decide PRODUCT vs HARNESS when a software
    /// keyboard never appears: whether the edit chrome (pencil, focused text
    /// input, editor panel, routed special controls) came up at all.
    private func editChromeVisibilitySummary(_ app: XCUIApplication) -> String {
        let pencil = app.descendants(matching: .any)["button.video.editSubtitle"].firstMatch
        let editorPanel = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let anyTextInput = app.textViews
            .matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                    "field.subtitle_timeline_text.",
                    "field.subtitle_segment_text.",
                    "field.edit_mode_overlay_text."
                )
            )
            .firstMatch
        let focusedTextInput = app.textViews
            .matching(NSPredicate(format: "hasKeyboardFocus == true"))
            .firstMatch
        return [
            "keyboard_visible=\(app.keyboards.firstMatch.exists)",
            "keyboard_count=\(app.keyboards.count)",
            "pencil_exists=\(pencil.exists)",
            "pencil_hittable=\(pencil.exists ? String(pencil.isHittable) : "n/a")",
            "subtitle_editor_panel=\(editorPanel.exists)",
            "global_canvas=\(globalCanvas.exists)",
            "any_subtitle_text_input=\(anyTextInput.exists ? anyTextInput.identifier : "none")",
            "focused_text_input=\(focusedTextInput.exists ? focusedTextInput.identifier : "none")",
            "special_control_set=\(trackpadSpecialControlSet(in: app).rawValue)",
            "editor_metric_editingTimeline=\(editorDebugMetric(app, key: "editingTimeline").map(String.init) ?? "nil")",
            "editor_metric_route=\(editorDebugMetric(app, key: "route").map(String.init) ?? "nil")"
        ].joined(separator: " ")
    }

    /// TRUE only when a subtitle edit session actually owns the keyboard: the
    /// product publishes a subtitle text input (`field.subtitle_timeline_text.*`
    /// / `field.subtitle_segment_text.*`) or keyboard focus sits on a text
    /// view. A keyboard that merely EXISTS (e.g. transiently while a staged
    /// fixture restores) proves neither.
    private func subtitleEditingTextInputExists(_ app: XCUIApplication) -> Bool {
        let subtitleTextInput = app.textViews
            .matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                    "field.subtitle_timeline_text.",
                    "field.subtitle_segment_text."
                )
            )
            .firstMatch
        if subtitleTextInput.exists { return true }
        return app.textViews
            .matching(NSPredicate(format: "hasKeyboardFocus == true"))
            .firstMatch
            .exists
    }

    /// Establishes and PROVES a visible software keyboard before any test uses
    /// it as a precondition.
    ///
    /// The staged fixture plans (`touch_keyboard_fixture`) only stage media and
    /// subtitles — `BetaDeviceTestRunner.performTouchKeyboardFixtureBetaDeviceTest`
    /// never enters edit mode — so a bare `app.keyboards.waitForExistence`
    /// asserts a state nothing ever requested. This performs the explicit edit
    /// entry the product requires (pencil, then a subtitle row / text input),
    /// polls with a bounded budget, and on failure records BOTH the measured
    /// wait and the edit-chrome visibility so product-vs-harness is decidable
    /// straight from the log.
    @discardableResult
    private func establishSoftwareKeyboardForSubtitleEditing(
        _ app: XCUIApplication,
        step: String,
        timeout: TimeInterval = 20,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Bool {
        // The edit-chrome summary must survive EVERY exit of this function —
        // 660 failed with zero attachments because an early return skipped the
        // one attachment call that used to live at the very end.
        func attachSoftwareKeyboardEntrySummary(
            entryActions: [String],
            waitedSeconds: Double,
            keyboardVisible: Bool
        ) {
            let attachment = XCTAttachment(
                string: [
                    "step=\(step)",
                    "entry_actions=\(entryActions.joined(separator: ">"))",
                    "waited_seconds=" + String(format: "%.2f", waitedSeconds),
                    "keyboard_visible=\(keyboardVisible)",
                    editChromeVisibilitySummary(app)
                ].joined(separator: "\n")
            )
            attachment.name = "\(step)-software-keyboard-entry"
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        // 660 regression: a keyboard that existed TRANSIENTLY before the
        // pencil tap satisfied a bare `keyboard.exists` guard, so the entire
        // entry sequence was skipped (no pencil_tap in the activity trace) and
        // the later "keyboard stays up" assertions ran against a keyboard the
        // edit session never owned. Only an ESTABLISHED subtitle edit session
        // — keyboard plus a subtitle text input or focused text view — may
        // skip explicit entry.
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists, subtitleEditingTextInputExists(app) {
            attachSoftwareKeyboardEntrySummary(
                entryActions: ["already_established"],
                waitedSeconds: 0,
                keyboardVisible: true
            )
            return true
        }

        // The editor must exist before any edit-entry control can be tapped.
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let editorOutcome = waitForHarnessCondition(timeout: min(timeout, 20)) {
            editorReady.exists
                || app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch.exists
        }
        if !editorOutcome.satisfied {
            attachSoftwareKeyboardEntrySummary(
                entryActions: ["editor_unqueryable"],
                waitedSeconds: editorOutcome.waitedSeconds,
                keyboardVisible: app.keyboards.firstMatch.exists
            )
            XCTFail(
                "\(step): editor never became queryable after "
                    + String(format: "%.2f", editorOutcome.waitedSeconds)
                    + "s, so software-keyboard entry could not even be attempted; "
                    + editChromeVisibilitySummary(app),
                file: file,
                line: line
            )
            return false
        }

        var entryActions: [String] = []
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = Date().addingTimeInterval(timeout)

        func keyboardIsUp() -> Bool { app.keyboards.firstMatch.exists }

        // 1) The pencil is the product's explicit "enter subtitle editing"
        //    control and is the owner-documented terminal-exit toggle too.
        let pencil = app.descendants(matching: .any)["button.video.editSubtitle"].firstMatch
        if pencil.waitForExistence(timeout: 5) {
            entryActions.append("pencil_tap")
            if pencil.isHittable {
                pencil.tap()
            } else {
                pencil.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            _ = waitForHarnessCondition(timeout: 6) { keyboardIsUp() }
        }

        // 2) Fall back to tapping the subtitle text surface itself. A staged
        //    fixture that restores without a selected subtitle needs the row
        //    tap, not another pencil toggle.
        if !keyboardIsUp(), Date() < deadline {
            let textInput = app.textViews
                .matching(
                    NSPredicate(
                        format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                        "field.subtitle_timeline_text.",
                        "field.subtitle_segment_text."
                    )
                )
                .firstMatch
            if textInput.waitForExistence(timeout: 3) {
                entryActions.append("text_input_tap")
                textInput.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                _ = waitForHarnessCondition(timeout: 6) { keyboardIsUp() }
            }
        }

        if !keyboardIsUp(), Date() < deadline {
            let editorPanel = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
            let row = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "row.subtitle_segment."))
                .allElementsBoundByIndex
                .first { candidate in
                    candidate.exists
                        && candidate.frame.width > 1
                        && candidate.frame.height > 1
                        && (!editorPanel.exists || editorPanel.frame.intersects(candidate.frame))
                }
            if let row {
                entryActions.append("subtitle_row_tap")
                row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                _ = waitForHarnessCondition(timeout: 6) { keyboardIsUp() }
            }
        }

        let remaining = max(0, deadline.timeIntervalSinceNow)
        let outcome = waitForHarnessCondition(timeout: remaining) { keyboardIsUp() }
        let waited = ProcessInfo.processInfo.systemUptime - started

        attachSoftwareKeyboardEntrySummary(
            entryActions: entryActions,
            waitedSeconds: waited,
            keyboardVisible: outcome.satisfied
        )

        XCTAssertTrue(
            outcome.satisfied,
            "\(step): no software keyboard after explicit edit entry "
                + "[\(entryActions.joined(separator: ">"))] and "
                + String(format: "%.2f", waited)
                + "s. If the edit chrome below is present while the keyboard is "
                + "not, this is a PRODUCT defect, not a harness precondition: "
                + editChromeVisibilitySummary(app),
            file: file,
            line: line
        )
        return outcome.satisfied
    }

    private func keyboardHideCount(_ app: XCUIApplication) -> Int {
        let editorValue = editorDebugValue(app) ?? ""
        let pattern = #"keyboardHide\s+(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: editorValue, range: NSRange(editorValue.startIndex..., in: editorValue)),
              let range = Range(match.range(at: 1), in: editorValue),
              let count = Int(editorValue[range]) else {
            return 0
        }
        return count
    }

    private func editorDebugMetric(_ app: XCUIApplication, key: String) -> Int? {
        let editorValue = editorDebugValue(app) ?? ""
        let pattern = #"\#(key)\s+(-?\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: editorValue, range: NSRange(editorValue.startIndex..., in: editorValue)),
              let range = Range(match.range(at: 1), in: editorValue),
              let value = Int(editorValue[range]) else {
            return nil
        }
        return value
    }

    private func editorDebugValue(_ app: XCUIApplication) -> String? {
        let dedicatedMetrics =
            app.descendants(matching: .any)["debug.editor.metrics"].firstMatch
        if dedicatedMetrics.exists,
           let value = dedicatedMetrics.value as? String {
            return value
        }
        // `screen.editor` uses `.contain` and can disappear from the query tree
        // while its children remain fully accessible (notably with the software
        // keyboard visible on a physical iPad). Avoid asking XCUI for the value
        // of a missing match, which raises a test failure instead of returning nil.
        let editor = app.descendants(matching: .any)["screen.editor"].firstMatch
        guard editor.exists else { return nil }
        return editor.value as? String
    }

    private func waitForEditorDebugMetric(
        _ app: XCUIApplication,
        key: String,
        equals expectedValue: Int,
        timeout: TimeInterval = 4
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if editorDebugMetric(app, key: key) == expectedValue {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertEqual(
            editorDebugMetric(app, key: key),
            expectedValue,
            "Missing stable editor metric \(key)=\(expectedValue): \(keyboardNavigationDebugSummary(app))"
        )
    }

    private func assertTimelineNavigationContextRemainsRouted(
        _ app: XCUIApplication,
        step: String
    ) {
        if editorDebugMetric(app, key: "route") == nil {
            XCTAssertTrue(
                app.keyboards.firstMatch.exists
                    && subtitleEditingTextInputExists(app)
                    && trackpadSpecialControlSet(in: app) == .editing,
                "\(step) should expose the live text-editing route when physical-device XCUI omits the hidden diagnostics value: \(keyboardNavigationDebugSummary(app))"
            )
            return
        }
        XCTAssertEqual(
            editorDebugMetric(app, key: "route"),
            1,
            "\(step) should keep transport navigation routed to text editing: \(keyboardNavigationDebugSummary(app))"
        )
    }

    private func attachKeyboardAuditSnapshot(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let summary = XCTAttachment(string: keyboardNavigationDebugSummary(app))
        summary.name = "\(name)-debug"
        summary.lifetime = .keepAlways
        add(summary)
    }

    private func attachDeviceScreenshot(name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func setClipAnalysisPrecision(
        _ app: XCUIApplication,
        target: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let decrease = app.buttons["button.clip_analysis.precision.decrease"].firstMatch
        let increase = app.buttons["button.clip_analysis.precision.increase"].firstMatch
        XCTAssertTrue(decrease.waitForExistence(timeout: 5), "Missing precision decrease button", file: file, line: line)
        XCTAssertTrue(increase.waitForExistence(timeout: 5), "Missing precision increase button", file: file, line: line)

        for _ in 0..<22 where decrease.isEnabled {
            decrease.tap()
        }
        XCTAssertTrue(app.staticTexts["-10"].waitForExistence(timeout: 3), "Precision should clamp at -10", file: file, line: line)

        for _ in 0..<max(0, min(20, target + 10)) {
            XCTAssertTrue(increase.isEnabled, "Precision increase disabled before target \(target)", file: file, line: line)
            increase.tap()
        }
        let expected = target > 0 ? "+\(target)" : "\(target)"
        XCTAssertTrue(app.staticTexts[expected].waitForExistence(timeout: 3), "Missing precision value \(expected)", file: file, line: line)
    }

    private func waitForClipAnalysisToFinish(
        _ app: XCUIApplication,
        screenshotName: String,
        timeout: TimeInterval = 600,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let progress = app.descendants(matching: .any)["progress.stt_recognition"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 20), "Clip-analysis progress did not appear", file: file, line: line)
        attachDeviceScreenshot(name: screenshotName)

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, progress.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertFalse(progress.exists, "Clip analysis did not finish within \(timeout)s", file: file, line: line)
    }

    private func waitForWaveformVADToFinish(_ app: XCUIApplication, timeout: TimeInterval = 120) {
        let progress = app.descendants(matching: .any)["popup.waveform_vad_progress"].firstMatch
        _ = progress.waitForExistence(timeout: 10)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, progress.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertFalse(progress.exists, "Waveform VAD did not finish within \(timeout)s")
    }

    private func visibleNLEClipCount(_ app: XCUIApplication) -> Int {
        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        if strip.waitForExistence(timeout: 3) {
            let rawValue = String(describing: strip.value ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let totalCount = Int(rawValue) {
                return totalCount
            }
        }
        return app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.clip_")
        ).count
    }

    @discardableResult
    private func assertLandscapeEditLHandleAligned(
        _ app: XCUIApplication,
        step: String,
        accuracy: CGFloat = 3,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> CGPoint {
        let videoFrame = app.descendants(matching: .any)["frame.landscape.video_player"].firstMatch
        let handle = app.descendants(matching: .any)["handle.video.bottom_left_resize"].firstMatch
        let legacyEditingHandle = app.descendants(matching: .any)["handle.editor_layout.editing_bottom_left"].firstMatch
        let keyboard = app.keyboards.firstMatch

        XCTAssertTrue(videoFrame.waitForExistence(timeout: 8), "\(step) missing landscape video frame", file: file, line: line)
        XCTAssertTrue(handle.waitForExistence(timeout: 8), "\(step) missing landscape edit bottom-left L-handle", file: file, line: line)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 8), "\(step) missing software keyboard", file: file, line: line)
        XCTAssertFalse(legacyEditingHandle.exists, "\(step) should not keep the legacy bottom-left editing handle alive", file: file, line: line)

        let expectedVisibleCorner = CGPoint(
            x: videoFrame.frame.maxX,
            y: videoFrame.frame.maxY
        )
        let actualVisibleCorner = CGPoint(
            x: handle.frame.minX + 24,
            y: handle.frame.minY + 24
        )
        let debug = [
            "step=\(step)",
            "handleFrame=\(handle.frame)",
            "videoFrame=\(videoFrame.frame)",
            "keyboardFrame=\(keyboard.frame)",
            "expectedVisibleCorner=(\(expectedVisibleCorner.x), \(expectedVisibleCorner.y))",
            "actualVisibleCorner=(\(actualVisibleCorner.x), \(actualVisibleCorner.y))",
            "keyboardDebug=\(keyboardNavigationDebugSummary(app))"
        ].joined(separator: "\n")
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "\(step)-l-handle-screenshot"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let attachment = XCTAttachment(string: debug)
        attachment.name = "\(step)-l-handle-frame-proof"
        attachment.lifetime = .keepAlways
        add(attachment)

        XCTAssertEqual(handle.frame.width, 96, accuracy: 1, "\(step) L-handle touch width should stay 96pt", file: file, line: line)
        XCTAssertEqual(handle.frame.height, 96, accuracy: 1, "\(step) L-handle touch height should stay 96pt", file: file, line: line)
        XCTAssertTrue(
            handle.frame.contains(expectedVisibleCorner),
            "\(step) L-handle hitbox should contain the video lower-right safe corner: \(debug)",
            file: file,
            line: line
        )
        XCTAssertLessThanOrEqual(
            abs(actualVisibleCorner.x - expectedVisibleCorner.x),
            accuracy,
            "\(step) visible ㄴ-handle corner should align with the video right edge: \(debug)",
            file: file,
            line: line
        )
        XCTAssertLessThanOrEqual(
            abs(actualVisibleCorner.y - expectedVisibleCorner.y),
            accuracy,
            "\(step) visible ㄴ-handle corner should align with the video player bottom: \(debug)",
            file: file,
            line: line
        )
        return actualVisibleCorner
    }

    private func dragLandscapeEditLHandleOnPhysicalDevice(
        _ app: XCUIApplication,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let videoFrame = app.descendants(matching: .any)["frame.landscape.video_player"].firstMatch
        let startCorner = assertLandscapeEditLHandleAligned(
            app,
            step: "\(step)-before-drag",
            file: file,
            line: line
        )
        let beforeMaxX = videoFrame.frame.maxX
        let dragStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(
            CGVector(dx: startCorner.x, dy: startCorner.y)
        )
        let dragEnd = dragStart.withOffset(CGVector(dx: -42, dy: 0))
        dragStart.press(forDuration: 0.18, thenDragTo: dragEnd)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))

        let movedVideoFrame = app.descendants(matching: .any)["frame.landscape.video_player"].firstMatch
        let deltaX = movedVideoFrame.frame.maxX - beforeMaxX
        XCTAssertGreaterThan(
            abs(deltaX),
            2,
            "\(step) L-handle drag should move the video right edge on physical iPad: beforeMaxX=\(beforeMaxX) afterFrame=\(movedVideoFrame.frame)",
            file: file,
            line: line
        )
        assertLandscapeEditLHandleAligned(
            app,
            step: "\(step)-after-drag",
            file: file,
            line: line
        )
    }

    private func subtitleBoundaryEndHandle(_ app: XCUIApplication) -> XCUIElement {
        let endDiamondHandle = app.descendants(matching: .any)
            .matching(identifier: "handle.diamond.end")
            .firstMatch
        if endDiamondHandle.waitForExistence(timeout: 2) {
            return endDiamondHandle
        }
        return app.descendants(matching: .any)
            .matching(identifier: "handle.subtitle_arrow.end")
            .firstMatch
    }

    private func dragSubtitleBoundaryHandleOnPhysicalDevice(
        _ app: XCUIApplication,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let handle = subtitleBoundaryEndHandle(app)
        XCTAssertTrue(handle.waitForExistence(timeout: 5), "\(step) missing end subtitle boundary handle", file: file, line: line)
        let handleFrame = handle.frame
        let dragOffsetX: CGFloat = handleFrame.midX < app.frame.midX ? 48 : -48
        let dragStart = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        dragStart.press(
            forDuration: 0.14,
            thenDragTo: dragStart.withOffset(CGVector(dx: dragOffsetX, dy: 0))
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))

        let initialMidX = handleFrame.midX
        let deadline = Date().addingTimeInterval(2)
        var movedFrame = subtitleBoundaryEndHandle(app).frame
        while Date() < deadline {
            let refreshedHandle = subtitleBoundaryEndHandle(app)
            if refreshedHandle.exists {
                movedFrame = refreshedHandle.frame
                if abs(movedFrame.midX - initialMidX) > 2 {
                    break
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertGreaterThan(
            abs(movedFrame.midX - initialMidX),
            2,
            "\(step) should visibly move the end subtitle boundary handle on physical iPad: before=\(handleFrame) after=\(movedFrame)",
            file: file,
            line: line
        )

        let attachment = XCTAttachment(
            string: "step=\(step) beforeHandleFrame=\(handleFrame) afterHandleFrame=\(movedFrame) dragOffsetX=\(dragOffsetX)"
        )
        attachment.name = "\(step)-subtitle-boundary-handle-proof"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertKeyboardRemainsVisibleWithoutHideEvent(
        _ app: XCUIApplication,
        initialHideCount: Int,
        step: String
    ) {
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "\(step) should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "\(step) must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
        attachKeyboardAuditSnapshot(app, name: step)
    }

    private func activeTimelineTextInputIdentifier(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> String {
        // v360: `.firstMatch` returns the first timeline text view in TREE order,
        // not the actual first responder — with several rows legible inside the
        // focus/LOD window it kept reporting row 1 even after focus genuinely
        // moved (false FAIL on the row-transfer contract), and would equally
        // report a pass without focus ever moving (false PASS). Prefer the text
        // view that actually HAS keyboard focus; fall back to tree order only if
        // the focused query resolves nothing within the timeout.
        let timelineFieldPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
            "field.subtitle_timeline_text.",
            "field.subtitle_segment_text.",
            "field.edit_mode_overlay_text."
        )
        let focusedTimelineTextInput = app.textViews
            .matching(timelineFieldPredicate)
            .matching(NSPredicate(format: "hasKeyboardFocus == true"))
            .firstMatch
        if focusedTimelineTextInput.waitForExistence(timeout: timeout) {
            return focusedTimelineTextInput.identifier
        }
        let timelineTextInput = app.textViews
            .matching(timelineFieldPredicate)
            .firstMatch
        XCTAssertTrue(
            timelineTextInput.waitForExistence(timeout: timeout),
            "Missing active timeline text input: \(keyboardNavigationDebugSummary(app))"
        )
        return timelineTextInput.identifier
    }

    private func globalCanvasDebugValue(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> String {
        let elements = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        let firstElement = elements.firstMatch
        XCTAssertTrue(
            firstElement.waitForExistence(timeout: timeout),
            "Missing global canvas accessibility element: \(keyboardNavigationDebugSummary(app))"
        )
        let value = elements.allElementsBoundByIndex
            .compactMap { $0.value as? String }
            .first { $0.contains("frame ") }
        XCTAssertNotNil(
            value,
            "Missing readable global-canvas frame value: \(keyboardNavigationDebugSummary(app))"
        )
        return value ?? "nil"
    }

    private func globalCanvasPlayheadFrame(_ app: XCUIApplication) -> Int? {
        let canvasValue = globalCanvasDebugValue(app)
        let pattern = #"frame\s+(\d+)\s*/"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: canvasValue, range: NSRange(canvasValue.startIndex..., in: canvasValue)),
              let range = Range(match.range(at: 1), in: canvasValue) else {
            return nil
        }
        return Int(canvasValue[range])
    }

    private func globalCanvasTotalFrames(_ app: XCUIApplication) -> Int? {
        let canvasValue = globalCanvasDebugValue(app)
        let pattern = #"frame\s+\d+\s*/\s*(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: canvasValue, range: NSRange(canvasValue.startIndex..., in: canvasValue)),
              let range = Range(match.range(at: 1), in: canvasValue) else {
            return nil
        }
        return Int(canvasValue[range])
    }

    private func globalCanvasInteractionElement(_ app: XCUIApplication) -> XCUIElement {
        let elements = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        let candidates = elements.allElementsBoundByIndex.filter {
            $0.exists && $0.frame.width > 4 && $0.frame.height > 4
        }
        return candidates.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? elements.firstMatch
    }

    /// Moves the playhead off a terminal frame before any playback-advancement
    /// check. Uses the product's own global-canvas jump (the zero-distance
    /// `DragGesture(minimumDistance: 0)` tap route) so nothing test-only is
    /// introduced. Returns a one-line summary for the run attachment.
    @discardableResult
    private func rewindToNonterminalFrame(
        _ app: XCUIApplication,
        step: String,
        nonterminalFraction: CGFloat = 0.12
    ) -> String {
        guard let totalFrames = globalCanvasTotalFrames(app), totalFrames > 1 else {
            return "\(step): global-canvas total frames unavailable; rewind skipped"
        }
        let beforeFrame = globalCanvasPlayheadFrame(app) ?? 0
        // "Terminal" = inside the last 5% (or last 2 frames) of the timeline,
        // where the remaining runway cannot produce a visible advance.
        let terminalThreshold = max(totalFrames - 2, Int(Double(totalFrames) * 0.95))
        guard beforeFrame >= terminalThreshold else {
            return "\(step): already nonterminal before=\(beforeFrame) total=\(totalFrames)"
        }
        let canvas = globalCanvasInteractionElement(app)
        guard canvas.exists else {
            return "\(step): interactive global canvas missing; rewind skipped "
                + "before=\(beforeFrame) total=\(totalFrames)"
        }
        canvas.coordinate(
            withNormalizedOffset: CGVector(dx: nonterminalFraction, dy: 0.5)
        ).tap()
        let outcome = waitForHarnessCondition(timeout: 5) {
            (globalCanvasPlayheadFrame(app) ?? beforeFrame) < terminalThreshold
        }
        let afterFrame = globalCanvasPlayheadFrame(app) ?? beforeFrame
        XCTAssertTrue(
            outcome.satisfied,
            "\(step): could not leave the terminal frame after "
                + String(format: "%.2f", outcome.waitedSeconds)
                + "s; before=\(beforeFrame) after=\(afterFrame) total=\(totalFrames)"
        )
        return "\(step): rewound before=\(beforeFrame) after=\(afterFrame) total=\(totalFrames) "
            + "waited_seconds=" + String(format: "%.2f", outcome.waitedSeconds)
    }

    private func globalCanvasViewportPercentRange(_ app: XCUIApplication) -> ClosedRange<Int> {
        let canvasValue = globalCanvasDebugValue(app)
        let pattern = #"viewport\s+(\d+)-(\d+)\s+percent"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: canvasValue, range: NSRange(canvasValue.startIndex..., in: canvasValue)),
              let lowerRange = Range(match.range(at: 1), in: canvasValue),
              let upperRange = Range(match.range(at: 2), in: canvasValue),
              let lower = Int(canvasValue[lowerRange]),
              let upper = Int(canvasValue[upperRange]) else {
            XCTFail("Missing readable global-canvas viewport value: \(canvasValue) | \(keyboardNavigationDebugSummary(app))")
            return 0...0
        }
        return lower...upper
    }

    private func activeTimelineTextInputIndex(
        _ app: XCUIApplication,
        timeout: TimeInterval = 2
    ) -> Int {
        let identifier = activeTimelineTextInputIdentifier(app, timeout: timeout)
        guard let index = Int(identifier.split(separator: ".").last ?? "") else {
            XCTFail("Missing readable timeline text input index for \(identifier): \(keyboardNavigationDebugSummary(app))")
            return -1
        }
        return index
    }

    private func nonEditingVisibleTimelineSegmentTile(
        _ app: XCUIApplication,
        excludingIndex editingIndex: Int,
        timeout: TimeInterval = 2
    ) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
        let firstTile = query.firstMatch
        XCTAssertTrue(
            firstTile.waitForExistence(timeout: timeout),
            "Missing timeline subtitle segment tiles: \(keyboardNavigationDebugSummary(app))"
        )
        let centerX = app.frame.midX
        let safeMinX = app.frame.minX + 150
        let safeMaxX = app.frame.maxX - 150
        let visibleTiles = query.allElementsBoundByIndex.filter { element in
            guard element.exists, element.frame.width > 0 else { return false }
            guard let index = Int(element.identifier.split(separator: ".").last ?? "") else { return false }
            return index != editingIndex
        }
        let preferredTiles = visibleTiles.filter { element in
            let midX = element.frame.midX
            return midX >= safeMinX
                && midX <= safeMaxX
                && abs(midX - centerX) >= 80
        }
        let candidatePool = preferredTiles.isEmpty ? visibleTiles : preferredTiles
        guard let tile = candidatePool.max(by: {
            abs($0.frame.midX - centerX) < abs($1.frame.midX - centerX)
        }) else {
            XCTFail("Missing non-editing visible subtitle segment tile: \(keyboardNavigationDebugSummary(app))")
            return firstTile
        }
        return tile
    }

    private func preferredVisibleElement(
        _ app: XCUIApplication,
        identifier: String,
        intersecting targetFrame: CGRect,
        timeout: TimeInterval = 2
    ) -> XCUIElement? {
        let query = app.descendants(matching: .any).matching(identifier: identifier)
        let firstElement = query.firstMatch
        XCTAssertTrue(
            firstElement.waitForExistence(timeout: timeout),
            "Missing element \(identifier): \(keyboardNavigationDebugSummary(app))"
        )

        let candidates = query.allElementsBoundByIndex.filter { element in
            guard element.exists else { return false }
            let frame = element.frame
            guard frame.width > 1, frame.height > 1 else { return false }
            return frame.intersects(targetFrame)
        }

        if let preferred = candidates.max(by: { lhs, rhs in
            (lhs.frame.width * lhs.frame.height) < (rhs.frame.width * rhs.frame.height)
        }) {
            return preferred
        }

        return query.allElementsBoundByIndex.first(where: { $0.exists })
    }

    private func assertFrameAlmostEqual(
        _ lhs: CGFloat,
        _ rhs: CGFloat,
        accuracy: CGFloat,
        _ message: @autoclosure () -> String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertLessThanOrEqual(abs(lhs - rhs), accuracy, message(), file: file, line: line)
    }

    private func timelineProjectionValues(
        _ element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: Double] {
        XCTAssertTrue(
            element.waitForExistence(timeout: 8),
            "Missing timeline projection sentinel",
            file: file,
            line: line
        )
        let value = (element.value as? String) ?? ""
        let rawValue: String
        if value.contains("viewport=") {
            rawValue = value
        } else if let separator = element.label.range(of: " | ") {
            rawValue = String(element.label[separator.upperBound...])
        } else {
            rawValue = value
        }
        let values = rawValue
            .split(separator: ";")
            .reduce(into: [String: Double]()) { result, component in
                let pair = component.split(separator: "=", maxSplits: 1)
                guard pair.count == 2, let value = Double(pair[1]) else { return }
                result[String(pair[0])] = value
            }
        XCTAssertFalse(
            values.isEmpty,
            "Invalid timeline projection value: \(rawValue)",
            file: file,
            line: line
        )
        return values
    }

    private func timelineProjectionElement(
        _ app: XCUIApplication,
        identifier: String,
        timeout: TimeInterval = 8
    ) -> XCUIElement {
        let surfaceRole = identifier.split(separator: ".").last.map(String.init) ?? ""
        let expectedLabelPrefix = "\(surfaceRole) timeline projection"
        let query = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ AND label BEGINSWITH %@",
                identifier,
                expectedLabelPrefix
            )
        )
        let first = query.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: timeout), "Missing timeline projection sentinel \(identifier)")
        return query.allElementsBoundByIndex.first {
            (($0.value as? String) ?? "").contains("viewport=")
        } ?? first
    }

    private func assertHelpTextContains(_ app: XCUIApplication, _ text: String, timeout: TimeInterval = 5) {
        let predicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)
        let element = app.descendants(matching: .any).matching(predicate).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing Help text containing: \(text)")
    }

    @MainActor
    func testEditorAutomationIdentifiersExist() throws {
        let app = launchAppWithLocalFixture()
        print("DEBUG HIERARCHY FOR TEST: \n\(app.debugDescription)")
        XCTAssertTrue(specialElement(app, id: "panel.subtitle_editor").waitForExistence(timeout: 5), "Missing subtitle editor panel")

        XCTAssertTrue(app.descendants(matching: .any)["button.openFiles"].firstMatch.waitForExistence(timeout: 5), "Missing Open File button")
        XCTAssertTrue(app.descendants(matching: .any)["button.openVideo"].firstMatch.waitForExistence(timeout: 5), "Missing Video button")
        XCTAssertTrue(app.descendants(matching: .any)["button.settings"].firstMatch.waitForExistence(timeout: 5), "Missing Settings button")
        XCTAssertTrue(app.descendants(matching: .any)["button.save"].firstMatch.waitForExistence(timeout: 5), "Missing Save button")
        XCTAssertTrue(app.descendants(matching: .any)["button.style"].firstMatch.waitForExistence(timeout: 5), "Missing Caption button")
        XCTAssertFalse(app.buttons["button.subtitle_undo"].exists, "Undo bottom-menu button should be removed")
        XCTAssertFalse(app.buttons["button.subtitle_redo"].exists, "Redo bottom-menu button should be removed")
        XCTAssertTrue(app.descendants(matching: .any)["button.help"].firstMatch.waitForExistence(timeout: 5), "Missing Help button")
        XCTAssertTrue(app.descendants(matching: .any)["button.exit"].firstMatch.waitForExistence(timeout: 5), "Missing Home button")

        XCTAssertTrue(app.buttons["button.video.playPause"].firstMatch.waitForExistence(timeout: 5), "Missing play button")
        XCTAssertTrue(app.buttons[seekZeroTitle].waitForExistence(timeout: 5), "Missing seek-zero button")
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename")
        XCTAssertTrue(app.descendants(matching: .any)["button.trackpad.zoom_in"].waitForExistence(timeout: 5), "Missing trackpad zoom-in button")
        XCTAssertTrue(app.descendants(matching: .any)["button.trackpad.special.playback"].waitForExistence(timeout: 5), "Missing trackpad special play/pause button")
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_delete.")).firstMatch
                .waitForExistence(timeout: 5),
            "Missing silence-row delete button"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_add."))
                .firstMatch
                .exists,
            "Silence rows should not show the legacy plus icon button"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.subtitle_segment_delete."))
                .firstMatch
                .exists,
            "Subtitle editor rows should not show the legacy x delete icon"
        )

        if usesPhysicalDeviceStagedFixture {
            XCTAssertTrue(
                app.descendants(matching: .any)["row.subtitle_segment.1"].firstMatch
                    .waitForExistence(timeout: 5),
                "Bundled physical-device subtitle row was not shown"
            )
        } else {
            let subtitleTextPredicate = NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@",
                firstSubtitleText,
                firstSubtitleText
            )
            let subtitleText = app.descendants(matching: .any).matching(subtitleTextPredicate).firstMatch
            XCTAssertTrue(subtitleText.waitForExistence(timeout: 5), "Loaded SRT text was not shown")
        }
    }

    @MainActor
    func testSubtitleEditorRowsHideLegacyIconButtons() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VIDEO_PATH": repositoryFixturePath("no_audio_fallback_8s.mp4"),
                "AISS_PRELOAD_SRT_PATH": repositoryFixturePath("no_audio_fallback_8s.srt")
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_delete.")).firstMatch
                .waitForExistence(timeout: 5),
            "Missing silence-row Del button"
        )
        let circularAddButton = app.buttons["Add subtitle"].firstMatch
        XCTAssertTrue(
            circularAddButton.waitForExistence(timeout: 5),
            "Missing silence-row circular add button"
        )
        XCTAssertFalse(app.buttons["Row"].exists, "Legacy silence-row Row button should be removed")

        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_add."))
                .firstMatch
                .exists,
            "Silence rows should not show the legacy plus icon button"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.subtitle_segment_delete."))
                .firstMatch
                .exists,
            "Subtitle editor rows should not show the legacy x delete icon"
        )
    }

    @MainActor
    func testTouchingTimelineSubtitleSegmentSelectsIt() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VIDEO_PATH": repositoryFixturePath("no_audio_fallback_8s.mp4"),
                "AISS_PRELOAD_SRT_PATH": repositoryFixturePath("no_audio_fallback_8s.srt")
            ]
        )

        let secondSegmentTile = app.descendants(matching: .any)["tile.subtitle_segment.2"]
        XCTAssertTrue(secondSegmentTile.waitForExistence(timeout: 8), "Missing second timeline subtitle segment tile")
        XCTAssertTrue(
            (secondSegmentTile.value as? String)?.contains("selected no") == true,
            "Second timeline subtitle segment should start unselected in the preload fixture"
        )

        secondSegmentTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let selectedPredicate = NSPredicate(format: "value CONTAINS %@", "selected yes")
        expectation(for: selectedPredicate, evaluatedWith: secondSegmentTile)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testNLEClipControlsAndMergePopupForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_NLE_CLIP_MERGE_POPUP": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        let forcedFixture = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        let selectedClipID = try XCTUnwrap(
            forcedFixture["selected_clip_id"] as? String,
            "Missing forced fixture selected clip id"
        )
        let selectedClip = app.descendants(matching: .any)["button.nle_clip.\(selectedClipID)"].firstMatch
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 8), "Missing selected NLE clip")

        XCTAssertTrue(app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 8), "Missing NLE clip strip")
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 8), "Missing selected NLE clip button")

        let leadingHandle = app.descendants(matching: .any)["handle.nle_clip.\(selectedClipID).leading.trim"].firstMatch
        let trailingHandle = app.descendants(matching: .any)["handle.nle_clip.\(selectedClipID).trailing.trim"].firstMatch
        XCTAssertTrue(leadingHandle.waitForExistence(timeout: 8), "Missing leading trim handle")
        XCTAssertTrue(trailingHandle.waitForExistence(timeout: 8), "Missing trailing trim handle")
        XCTAssertTrue((leadingHandle.value as? String)?.contains("Inactive") == true, "Leading trim handle should start inactive")
        XCTAssertTrue((trailingHandle.value as? String)?.contains("Inactive") == true, "Trailing trim handle should start inactive")

        let mergeButton = app.buttons["button.nle_clip_merge.merge"].firstMatch
        let deleteButton = app.buttons["button.nle_clip_merge.delete"].firstMatch
        XCTAssertTrue(mergeButton.waitForExistence(timeout: 8), "Missing NLE clip merge button")
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5), "Missing NLE clip delete button")
        XCTAssertFalse(
            app.buttons["button.nle_clip_merge.overwrite"].exists,
            "Overwrite was removed from the merge popup (owner decision) and must stay absent"
        )
        let popupScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        popupScreenshot.name = "nle-clip-controls-and-merge-popup"
        popupScreenshot.lifetime = .keepAlways
        add(popupScreenshot)
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_merge_proposal_popup_presented",
            timeout: 5
        ) {
            ($0["allows_merge"] as? Bool) == true
                && ($0["target"] as? String) == "next"
        }

        mergeButton.tap()
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_merge_proposal_popup_confirmed",
            timeout: 5
        ) {
            ($0["action"] as? String) == "merge"
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_merge_proposal_merged",
            timeout: 5
        ) {
            ($0["status"] as? String) == "ok"
        }
    }

    @MainActor
    func testNLEClipMergePopupDeleteActionForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_NLE_CLIP_MERGE_POPUP": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        let forcedFixture = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        guard let selectedClipID = forcedFixture["selected_clip_id"] as? String,
              let coveredClipID = forcedFixture["right_clip_id"] as? String else {
            XCTFail("Missing forced fixture clip ids")
            return
        }

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_merge_proposal_popup_presented",
            timeout: 8
        ) {
            ($0["clip_id"] as? String) == selectedClipID
                && ($0["covered_clip_id"] as? String) == coveredClipID
        }

        let deleteButton = app.buttons["button.nle_clip_merge.delete"].firstMatch
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 8), "Missing NLE clip delete button")
        XCTAssertTrue(deleteButton.isEnabled, "NLE clip delete button should be enabled")
        deleteButton.tap()

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_merge_proposal_popup_confirmed",
            timeout: 5
        ) {
            ($0["action"] as? String) == "delete"
                && ($0["clip_id"] as? String) == selectedClipID
                && ($0["covered_clip_id"] as? String) == coveredClipID
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_merge_proposal_deleted",
            timeout: 8
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_id"] as? String) == selectedClipID
                && ($0["covered_clip_id"] as? String) == coveredClipID
                && ($0["deleted_clip_id"] as? String) == coveredClipID
                && ($0["selected_clip_id_after"] as? String) == selectedClipID
                && ($0["action"] as? String) == "delete"
                && ($0["clip_count_after"] as? Int) == 1
                && (($0["clip_merge_proposal_elapsed_ms"] as? Int) ?? -1) >= 0
        }
    }

    @MainActor
    func testNLEClipTrimHandleTapArmsStagedStateForcedFixture() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "touch_keyboard_fixture",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "12",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        // `screen.editor` intermittently drops from the physical-iPad XCUI
        // hierarchy while its NLE descendants remain queryable. Gate this
        // interaction on the strip that owns the trim handles instead.
        XCTAssertTrue(app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 20), "Missing NLE clip strip")
        let selectedClip = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
                "button.nle_clip.",
                "Selected clip"
            )
        ).firstMatch
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 8), "Missing selected NLE clip")
        let selectedClipID = selectedClip.identifier.replacingOccurrences(of: "button.nle_clip.", with: "")
        guard !selectedClipID.isEmpty else {
            XCTFail("Missing selected NLE clip id")
            return
        }

        let popupPanel = app.descendants(matching: .any)["panel.touch_widget_popup"].firstMatch
        XCTAssertFalse(popupPanel.exists, "NLE clip merge popup should not be forced before tapping lengthen")
        let trailingHandle = app.descendants(matching: .any)["handle.nle_clip.\(selectedClipID).trailing.trim"].firstMatch
        XCTAssertTrue(trailingHandle.waitForExistence(timeout: 8), "Missing trailing trim handle")
        XCTAssertTrue((trailingHandle.value as? String)?.contains("Inactive") == true, "Trailing trim handle should start inactive")
        trailingHandle.tap()

        let armedPredicate = NSPredicate(format: "value CONTAINS %@", "Armed")
        expectation(for: armedPredicate, evaluatedWith: trailingHandle)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(popupPanel.exists, "Tapping the staged trim handle should arm the edge without opening merge actions")
    }

    @MainActor
    func testAppliedTransitionBowtieReopensEditorForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "TAPTION_NLE_CLIP_TRIM_DIAGNOSTICS": "1"
            ]
        )
        let boundary = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "button.nle_clip.transition."
            )
        ).firstMatch
        XCTAssertTrue(boundary.waitForExistence(timeout: 15), "Missing hard-cut transition button")
        boundary.tap()

        let popup = app.descendants(matching: .any)["popup.clip_transition.editor"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 8), "Hard cut did not open transition editor")
        let apply = app.buttons["button.clip_transition.apply"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.tap()

        let bowtie = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "button.nle_clip.transition_applied."
            )
        ).firstMatch
        XCTAssertTrue(bowtie.waitForExistence(timeout: 8), "Applied bowtie disappeared")
        // The retained timeline layer can report its previous accessibility
        // frame while the viewport settles after Apply. Hit the visible
        // centered control in this fixed two-clip fixture.
        let visibleBowtie = app.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.495)
        )
        visibleBowtie.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 8), "Applied bowtie did not reopen editor")

        let push = app.buttons["tile.clip_transition.push"].firstMatch
        XCTAssertTrue(push.waitForExistence(timeout: 5))
        // In this fixed iPad fixture the card is the third-row left tile.
        // The animated LazyVGrid can publish a stale AX hit frame while the
        // visible tile is stable, so exercise the actual on-screen hit area.
        app.coordinate(
            withNormalizedOffset: CGVector(dx: 0.395, dy: 0.605)
        ).tap()
        XCTAssertTrue(push.isSelected, "Visible Push card did not select Push")
        apply.tap()
        visibleBowtie.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 8))
        XCTAssertTrue(push.isSelected, "Reopened editor did not keep the replacement effect")

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "transition-bowtie-reopened-with-push"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// Owner 2026-07-25 ("클립이 줄어들기는 되지만 늘어나지는 않음"): the mirror of
    /// the shorten drag below. A slow OUTWARD drag crosses the merge long-press
    /// timer before it travels far enough to cancel that recognizer, and the
    /// merge press used to swallow the whole gesture — the boundary never moved
    /// and no automation row was written at all. The lengthen must reach the
    /// commit and log `nle_clip_adjusted` with `direction=lengthen`.
    @MainActor
    func testNLEClipTrimSlowOutwardDragLengthensSelectedClipBoundary() throws {
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_NLE_MULTICLIP_SPLIT_AT_SUBTITLE_END": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "TAPTION_NLE_CLIP_TRIM_DIAGNOSTICS": "1",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "12",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 20), "Missing NLE clip strip")
        let selectedClip = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
                "button.nle_clip.",
                "Selected clip"
            )
        ).firstMatch
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 8), "Missing selected NLE clip")
        let leftClipID = selectedClip.identifier.replacingOccurrences(of: "button.nle_clip.", with: "")
        guard !leftClipID.isEmpty else {
            XCTFail("Missing selected NLE clip id")
            return
        }

        let trailingHandle = app.descendants(matching: .any)["handle.nle_clip.\(leftClipID).trailing.trim"].firstMatch
        XCTAssertTrue(trailingHandle.waitForExistence(timeout: 8), "Missing trailing clip-trim handle")
        RunLoop.current.run(until: Date().addingTimeInterval(0.75))

        // The drag owns the handle on its own — arming first is not a
        // precondition for the commit, so this test does not gate on the armed
        // phase (that separate staged-arm contract has its own test).
        //
        // The press is deliberately held past
        // `SubtitleSegmentLongPressMergeGesturePolicy.activationDuration` (0.4s)
        // before the finger travels: that is the owner's real timing, and it is
        // what fires the simultaneous merge long-press. A quick flick never
        // reproduces the bug, because the recognizer fails before it can claim
        // the edge.
        let start = trailingHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let destination = start.withOffset(CGVector(dx: 140, dy: 0))
        start.press(
            forDuration: 0.6,
            thenDragTo: destination,
            withVelocity: .slow,
            thenHoldForDuration: 0.8
        )
        attachDeviceScreenshot(name: "nle-clip-trim-lengthen-after-drag-release")

        let mergePopup = app.descendants(matching: .any)["panel.touch_widget_popup"].firstMatch
        XCTAssertFalse(mergePopup.exists, "An outward trim drag must not raise the clip merge popup")

        guard currentDiagnosticsRootURL != nil else {
            let diagnosticAttachment = XCTAttachment(
                string: "Physical-device app-container diagnostics must be exported after the run."
                    + "\nExpected: nle_clip_trim_commit_result(direction=lengthen)"
                    + " -> nle_clip_adjusted(direction=lengthen)"
                    + "\nclip_id=\(leftClipID)"
            )
            diagnosticAttachment.name = "nle-clip-trim-lengthen-device-log-export-contract"
            diagnosticAttachment.lifetime = .keepAlways
            add(diagnosticAttachment)
            return
        }

        let commitResult = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_trim_commit_result",
            timeout: 8
        ) {
            ($0["clip_id"] as? String) == leftClipID
                && ($0["edge"] as? String) == "trailing"
        }
        let adjusted = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_adjusted",
            timeout: 8
        ) {
            ($0["clip_id"] as? String) == leftClipID
                && ($0["direction"] as? String) == "lengthen"
        }
        let diagnosticAttachment = XCTAttachment(
            string: "commit=\(commitResult)\nadjusted=\(adjusted)"
        )
        diagnosticAttachment.name = "nle-clip-trim-lengthen-diagnostic-chain"
        diagnosticAttachment.lifetime = .keepAlways
        add(diagnosticAttachment)

        XCTAssertEqual(commitResult["direction"] as? String, "lengthen", "The outward drag should commit a lengthen")
        XCTAssertEqual(commitResult["model_applied"] as? Bool, true, "Lengthen release should apply the model mutation")
        XCTAssertGreaterThan(
            (commitResult["to_frame"] as? Int) ?? .min,
            (commitResult["from_frame"] as? Int) ?? .max,
            "Trailing lengthen commit should move the boundary right"
        )
        XCTAssertEqual(adjusted["status"] as? String, "ok", "The lengthen must reach nle_clip_adjusted")
        XCTAssertGreaterThan((adjusted["applied_frame_delta"] as? Int) ?? 0, 0, "The lengthen must apply frames")
    }

    @MainActor
    func testNLEClipTrimSelectedArrowDragMovesSelectedClipBoundary() throws {
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_NLE_MULTICLIP_SPLIT_AT_SUBTITLE_END": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "TAPTION_NLE_CLIP_TRIM_DIAGNOSTICS": "1",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "12",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 20), "Missing NLE clip strip")
        let selectedClip = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
                "button.nle_clip.",
                "Selected clip"
            )
        ).firstMatch
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 8), "Missing selected NLE clip")
        let leftClipID = selectedClip.identifier.replacingOccurrences(of: "button.nle_clip.", with: "")
        guard !leftClipID.isEmpty else {
            XCTFail("Missing selected NLE clip id")
            return
        }
        attachDeviceScreenshot(name: "nle-clip-trim-selected-before-arm")
        RunLoop.current.run(until: Date().addingTimeInterval(0.75))

        let trailingHandle = app.descendants(matching: .any)["handle.nle_clip.\(leftClipID).trailing.trim"].firstMatch
        XCTAssertTrue(trailingHandle.waitForExistence(timeout: 8), "Missing trailing clip-trim handle")
        trailingHandle.tap()
        let armedPredicate = NSPredicate(format: "value CONTAINS %@", "Armed")
        expectation(for: armedPredicate, evaluatedWith: trailingHandle)
        waitForExpectations(timeout: 5)
        attachDeviceScreenshot(name: "nle-clip-trim-handle-armed")
        RunLoop.current.run(until: Date().addingTimeInterval(0.75))

        // Arming changes the SwiftUI handle phase and may replace the backing
        // accessibility node. Re-query the armed handle before synthesizing the
        // real drag so XCTest does not send coordinates through a stale element.
        let armedTrailingHandle = app.descendants(matching: .any)[
            "handle.nle_clip.\(leftClipID).trailing.trim"
        ].firstMatch
        XCTAssertTrue(armedTrailingHandle.waitForExistence(timeout: 5), "Missing re-rendered armed trim handle")
        XCTAssertTrue(
            (armedTrailingHandle.value as? String)?.contains("Armed") == true,
            "Re-rendered trailing trim handle should remain armed"
        )
        let initialHandleX = armedTrailingHandle.frame.midX

        let start = armedTrailingHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let destination = start.withOffset(CGVector(dx: -140, dy: 0))
        let geometryAttachment = XCTAttachment(
            string: "clip_id=\(leftClipID) handle_frame=\(armedTrailingHandle.frame) "
                + "initial_handle_x=\(initialHandleX) drag_delta_x=-140"
        )
        geometryAttachment.name = "nle-clip-trim-drag-geometry"
        geometryAttachment.lifetime = .keepAlways
        add(geometryAttachment)
        start.press(
            forDuration: 0.08,
            thenDragTo: destination,
            withVelocity: .slow,
            thenHoldForDuration: 0.8
        )
        attachDeviceScreenshot(name: "nle-clip-trim-after-drag-release")

        let deadline = Date().addingTimeInterval(5)
        var finalHandleX = armedTrailingHandle.frame.midX
        while Date() < deadline {
            let committedHandle = app.descendants(matching: .any)[
                "handle.nle_clip.\(leftClipID).trailing.trim"
            ].firstMatch
            if committedHandle.exists {
                finalHandleX = committedHandle.frame.midX
            }
            if finalHandleX < initialHandleX - 2 { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertLessThan(finalHandleX, initialHandleX - 2, "The committed trim did not move the selected clip boundary")

        if currentDiagnosticsRootURL != nil {
            let touchReceived = waitForDiagnosticsEntry(
                fileName: "latest.jsonl",
                event: "nle_clip_trim_touch_received",
                timeout: 5
            ) {
                ($0["clip_id"] as? String) == leftClipID
                    && ($0["edge"] as? String) == "trailing"
            }
            let releaseReceived = waitForDiagnosticsEntry(
                fileName: "latest.jsonl",
                event: "nle_clip_trim_release_received",
                timeout: 5
            ) {
                ($0["clip_id"] as? String) == leftClipID
                    && ($0["edge"] as? String) == "trailing"
            }
            let commitResult = waitForDiagnosticsEntry(
                fileName: "latest.jsonl",
                event: "nle_clip_trim_commit_result",
                timeout: 5
            ) {
                ($0["clip_id"] as? String) == leftClipID
                    && ($0["edge"] as? String) == "trailing"
            }
            let gestureEnded = waitForDiagnosticsEntry(
                fileName: "latest.jsonl",
                event: "nle_clip_trim_gesture_ended",
                timeout: 5
            ) {
                ($0["clip_id"] as? String) == leftClipID
                    && ($0["edge"] as? String) == "trailing"
            }
            let diagnosticAttachment = XCTAttachment(
                string: "touch=\(touchReceived)\nrelease=\(releaseReceived)"
                    + "\ncommit=\(commitResult)\nended=\(gestureEnded)"
                    + "\ninitial_handle_x=\(initialHandleX) final_handle_x=\(finalHandleX)"
            )
            diagnosticAttachment.name = "nle-clip-trim-diagnostic-chain"
            diagnosticAttachment.lifetime = .keepAlways
            add(diagnosticAttachment)

            XCTAssertEqual(commitResult["model_applied"] as? Bool, true, "Trim release should apply the model mutation")
            XCTAssertEqual(commitResult["status"] as? String, "ok", "Trim commit diagnostics should finish ok")
            XCTAssertLessThan(
                (commitResult["to_frame"] as? Int) ?? .max,
                (commitResult["from_frame"] as? Int) ?? .min,
                "Trailing trim commit should move the boundary left"
            )
            XCTAssertEqual(gestureEnded["outcome"] as? String, "committed", "Trim gesture should end as committed")
        } else {
            let diagnosticAttachment = XCTAttachment(
                string: "Physical-device app-container diagnostics must be exported after the run."
                    + "\nExpected chain: nle_clip_trim_scrub_passthrough"
                    + " -> nle_clip_trim_touch_received -> nle_clip_trim_release_received"
                    + " -> nle_clip_trim_commit_result -> nle_clip_trim_gesture_ended"
                    + "\nclip_id=\(leftClipID)"
                    + "\ninitial_handle_x=\(initialHandleX) final_handle_x=\(finalHandleX)"
            )
            diagnosticAttachment.name = "nle-clip-trim-device-log-export-contract"
            diagnosticAttachment.lifetime = .keepAlways
            add(diagnosticAttachment)
        }
    }

    @MainActor
    func testNLECloseButtonDeletesSelectedClipOnlyForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        let forcedFixture = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        guard let expectedDeletedClipID = forcedFixture["selected_clip_id"] as? String else {
            XCTFail("Missing forced fixture selected clip id")
            return
        }

        let closeButton = app.buttons["button.video.close"].firstMatch
        XCTAssertTrue(closeButton.waitForExistence(timeout: 8), "Missing video close button")
        // FEAT-027: a hide is reversible, so the button acts immediately — there is
        // no confirmation alert to dismiss any more.
        closeButton.tap()

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_deleted",
            timeout: 8
        ) {
            ($0["source"] as? String) == "video_player_clip_delete_button"
                && ($0["status"] as? String) == "ok"
                && ($0["hidden_clip_id"] as? String) == expectedDeletedClipID
                && ($0["target_resolution"] as? String) == "selected_clip"
                && ($0["visible_clip_count_after"] as? Int) == 1
                && ($0["clip_count_after"] as? Int) == 2
        }
    }

    @MainActor
    func testNLETimelineDragLogsLatencyForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing trackpad.timeline")

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)

        assertCurrentRunTrackpadLatencyDiagnostics(
            step: "nle timeline drag forced fixture",
            timeout: 5
        )

        let dragSummary = waitForDiagnosticsEntry(
            fileName: "input.jsonl",
            event: "input_touch_trackpad_drag_summary",
            timeout: 8
        ) {
            let inputKind = $0["input_kind"] as? String
            let touchWindowKind = $0["touch_window_kind"] as? String
            return inputKind == "touch"
                && (touchWindowKind == "playhead_drag" || touchWindowKind == "trackpad_pan")
                && (self.diagnosticsBool($0["current_session_marker"]) == true
                    || self.diagnosticsBool($0["has_current_session_marker"]) == true)
                && (self.diagnosticsDouble($0["touch_down_to_first_preview_ms"]) ?? .infinity) <= 30
                && (self.diagnosticsDouble($0["touch_move_to_visual_ms"]) ?? .infinity) <= 16.7
                && (self.diagnosticsDouble($0["touch_move_to_visual_p95_ms"]) ?? .infinity) <= 8.3
                && (self.diagnosticsDouble($0["gesture_intent_lock_ms"]) ?? .infinity) <= 12
                && ((self.diagnosticsDouble($0["model_commit_count_per_drag"]) ?? 0) >= 1)
        }
        XCTAssertGreaterThan(
            diagnosticsDouble(dragSummary["visual_callback_count_per_drag"]) ?? 0,
            0,
            "Timeline drag should emit at least one visual callback"
        )
    }

    @MainActor
    func testNLEClipTapFocusLogsLatencyForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        let forcedFixture = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        guard let visibleClipID = forcedFixture["left_clip_id"] as? String else {
            XCTFail("Missing forced fixture left clip id")
            return
        }

        let visibleClipButton = app.descendants(matching: .any)["button.nle_clip.\(visibleClipID)"].firstMatch
        XCTAssertTrue(visibleClipButton.waitForExistence(timeout: 8), "Missing visible NLE clip button")
        XCTAssertTrue(visibleClipButton.isHittable, "Visible NLE clip button is not hittable")
        visibleClipButton.tap()

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_focus_changed",
            timeout: 8
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_id"] as? String) == visibleClipID
                && (($0["clip_focus_elapsed_ms"] as? Int) ?? -1) >= 0
        }
    }

    @MainActor
    func testNLEClipReorderArrowMovesSelectedThumbnailForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_PROOF_SESSION_LOG_RESET": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        let clipButtons = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.clip_")
        )
        XCTAssertEqual(clipButtons.count, 2, "Forced reorder fixture must contain two clips")
        let orderedButtons = clipButtons.allElementsBoundByIndex.sorted {
            $0.frame.midX < $1.frame.midX
        }
        guard let leftButton = orderedButtons.first,
              let rightButton = orderedButtons.last else {
            XCTFail("Missing forced reorder fixture clip buttons")
            return
        }
        let leftClipID = leftButton.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        let rightClipID = rightButton.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )

        let leftClipButton = app.descendants(matching: .any)["button.nle_clip.\(leftClipID)"].firstMatch
        XCTAssertTrue(leftClipButton.waitForExistence(timeout: 8), "Missing selected left NLE clip button")

        leftClipButton.tap()
        let beginReorderButton = app.buttons["button.trackpad.clip_reorder.begin"].firstMatch
        XCTAssertTrue(beginReorderButton.waitForExistence(timeout: 5), "Missing clip reorder entry button")
        beginReorderButton.tap()

        let reorderPanel = app.descendants(matching: .any)["widget.trackpad.clip_reorder"].firstMatch
        XCTAssertTrue(reorderPanel.waitForExistence(timeout: 8), "Missing clip reorder panel after explicit entry")
        let leftThumbnail = app.descendants(matching: .any)[
            "button.trackpad.clip_reorder.thumbnail.\(leftClipID)"
        ].firstMatch
        XCTAssertTrue(leftThumbnail.waitForExistence(timeout: 8), "Missing left clip reorder thumbnail")
        leftThumbnail.tap()
        let initialLeftClipMidX = leftThumbnail.frame.midX

        let moveRightButton = app.buttons["Move selected clip right"].firstMatch
        XCTAssertTrue(moveRightButton.waitForExistence(timeout: 5), "Missing clip reorder right-arrow button")
        XCTAssertTrue(moveRightButton.isEnabled, "Selected left clip must enable the right-arrow button")
        moveRightButton.tap()

        let deadline = Date().addingTimeInterval(8)
        var finalLeftClipMidX = initialLeftClipMidX
        while Date() < deadline {
            let movedThumbnail = app.descendants(matching: .any)[
                "button.trackpad.clip_reorder.thumbnail.\(leftClipID)"
            ].firstMatch
            if movedThumbnail.exists {
                finalLeftClipMidX = movedThumbnail.frame.midX
            }
            if finalLeftClipMidX > initialLeftClipMidX + 2 { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertGreaterThan(
            finalLeftClipMidX,
            initialLeftClipMidX + 2,
            "The selected clip thumbnail did not move right after tapping the arrow"
        )

        let confirmButton = app.buttons["OK"].firstMatch
        XCTAssertTrue(confirmButton.waitForExistence(timeout: 5), "Missing clip reorder confirm button")
        confirmButton.tap()
        XCTAssertTrue(reorderPanel.waitForNonExistence(timeout: 5), "Clip reorder panel did not close after confirm")
        XCTAssertTrue(
            app.descendants(matching: .any)["button.nle_clip.\(rightClipID)"].exists,
            "The displaced right clip must remain on the video track"
        )
    }

    @MainActor
    func testNLEClipDragDropMovesFirstClipAfterFollowingForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_PROOF_SESSION_LOG_RESET": "1"
            ]
        )

        let clipStrip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        XCTAssertTrue(clipStrip.waitForExistence(timeout: 12), "Missing NLE clip strip")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        let clipButtons = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.clip_")
        )
        XCTAssertEqual(clipButtons.count, 2, "Forced reorder fixture must contain two clips")
        let orderedButtons = clipButtons.allElementsBoundByIndex.sorted {
            $0.frame.midX < $1.frame.midX
        }
        guard let leftButton = orderedButtons.first,
              let rightButton = orderedButtons.last else {
            XCTFail("Missing forced reorder fixture clip buttons")
            return
        }
        let leftClipID = leftButton.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        let rightClipID = rightButton.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        let leftClipButton = app.descendants(matching: .any)["button.nle_clip.\(leftClipID)"].firstMatch
        XCTAssertTrue(leftClipButton.waitForExistence(timeout: 8), "Missing selected first clip")
        leftClipButton.tap()
        let beginReorderButton = app.buttons["button.trackpad.clip_reorder.begin"].firstMatch
        XCTAssertTrue(beginReorderButton.waitForExistence(timeout: 5), "Missing clip reorder entry button")
        beginReorderButton.tap()

        let reorderPanel = app.descendants(matching: .any)["widget.trackpad.clip_reorder"].firstMatch
        XCTAssertTrue(reorderPanel.waitForExistence(timeout: 8), "Missing clip reorder panel after explicit entry")
        let leftThumbnail = app.descendants(matching: .any)[
            "button.trackpad.clip_reorder.thumbnail.\(leftClipID)"
        ].firstMatch
        let rightThumbnail = app.descendants(matching: .any)[
            "button.trackpad.clip_reorder.thumbnail.\(rightClipID)"
        ].firstMatch
        XCTAssertTrue(leftThumbnail.waitForExistence(timeout: 8), "Missing first clip thumbnail")
        XCTAssertTrue(rightThumbnail.waitForExistence(timeout: 8), "Missing following clip thumbnail")
        let initialLeftClipMidX = leftThumbnail.frame.midX
        leftThumbnail.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50))
            .press(
                forDuration: 0.45,
                thenDragTo: rightThumbnail.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.80, dy: 0.50)
                )
            )

        let deadline = Date().addingTimeInterval(8)
        var finalLeftClipMidX = initialLeftClipMidX
        while Date() < deadline {
            let movedButton = app.descendants(matching: .any)[
                "button.trackpad.clip_reorder.thumbnail.\(leftClipID)"
            ].firstMatch
            if movedButton.exists {
                finalLeftClipMidX = movedButton.frame.midX
            }
            if finalLeftClipMidX > initialLeftClipMidX + 2 { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertGreaterThan(
            finalLeftClipMidX,
            initialLeftClipMidX + 2,
            "The first clip thumbnail did not move into the following reorder slot"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[
                "button.trackpad.clip_reorder.thumbnail.\(rightClipID)"
            ].exists,
            "The displaced following clip thumbnail must remain in the reorder panel"
        )
        attachDeviceScreenshot(name: "nle-clip-drag-reorder-after-release")

        let confirmButton = app.buttons["OK"].firstMatch
        XCTAssertTrue(confirmButton.waitForExistence(timeout: 5), "Missing clip reorder confirm button")
        confirmButton.tap()
        XCTAssertTrue(reorderPanel.waitForNonExistence(timeout: 5), "Clip reorder panel did not close after confirm")
    }

    @MainActor
    func testPhysicalDeviceClipTouchEditingWorksDuringSoftwareKeyboardEditing() throws {
        // No duration override: the staged fixture derives its declared
        // duration from the staged media so media, subtitles and timeline stay
        // internally consistent.
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 20),
            "Missing NLE clip strip"
        )
        let clipButtons = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.clip_")
        )
        let initialClipCount = clipButtons.count
        XCTAssertGreaterThanOrEqual(
            initialClipCount,
            2,
            "Forced clip shortcut fixture must contain multiple clips"
        )

        let selectedClip = clipButtons.matching(
            NSPredicate(format: "value CONTAINS %@", "Selected clip")
        ).firstMatch
        let targetClip = selectedClip.waitForExistence(timeout: 3)
            ? selectedClip
            : clipButtons.firstMatch
        XCTAssertTrue(targetClip.waitForExistence(timeout: 8), "Missing clip shortcut target")
        targetClip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        // Move the playhead away from the selected clip's leading boundary.
        // At frame zero the playhead knob intentionally overlaps that boundary
        // and owns the touch, which is unrelated to keyboard-mode clip editing.
        let nextCut = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(nextCut.waitForExistence(timeout: 8), "Missing next-cut transport control")
        nextCut.tap()

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 8), "Missing subtitle edit pencil")
        pencil.tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 20),
            "Missing software keyboard before clip shortcut proof"
        )
        attachDeviceScreenshot(name: "clip-soft-keyboard-before-touch")
        let hierarchyAttachment = XCTAttachment(string: app.debugDescription)
        hierarchyAttachment.name = "clip-soft-keyboard-accessibility-hierarchy"
        hierarchyAttachment.lifetime = .keepAlways
        add(hierarchyAttachment)

        // The selected clip's trailing edge is outside the reduced keyboard
        // viewport at the default zoom. Its leading handle remains visible, so
        // use that exact accessibility node to prove clip trim mode can still
        // be entered while subtitle text owns first responder.
        let activeClip = clipButtons.matching(
            NSPredicate(format: "value CONTAINS %@", "Selected clip")
        ).firstMatch
        XCTAssertTrue(activeClip.waitForExistence(timeout: 3), "Missing selected clip during software-keyboard editing")
        let activeClipID = activeClip.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        let leadingHandle = app.descendants(matching: .any)[
            "handle.nle_clip.\(activeClipID).leading.trim"
        ].firstMatch
        XCTAssertTrue(leadingHandle.waitForExistence(timeout: 8), "Missing clip trim handle during text editing")
        let visibleTrimHandles = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "handle.nle_clip.")
        )
        XCTAssertEqual(
            visibleTrimHandles.count,
            2,
            "Software-keyboard edit mode must show arrows only for the highlighted clip"
        )
        leadingHandle.tap()
        let armedPredicate = NSPredicate(format: "value CONTAINS %@", "Armed")
        expectation(for: armedPredicate, evaluatedWith: leadingHandle)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 3),
            "Clip trim touch must keep the software-keyboard editing session active"
        )

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "clip-trim-touch-during-software-keyboard-editing"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testPhysicalDevicePlaybackAndTrackpadMovePlayheadInRealTime() throws {
        // No duration override: a 12-second declared timeline over the staged
        // 180-second media put the restored playhead at/near a terminal frame
        // and made a correct player look frozen.
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        let positionLabel = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR identifier == %@",
                "widget.playhead.time_frame",
                "label.video.time"
            )
        ).firstMatch
        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        let trackpad = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "trackpad.timeline",
                "Timeline Trackpad"
            )
        ).firstMatch

        XCTAssertTrue(positionLabel.waitForExistence(timeout: 30), "Missing playhead time/frame label")
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 30), "Missing playback transport")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 30), "Missing timeline trackpad")

        // Playback advancement is only observable from a NONTERMINAL frame. A
        // fixture that restores at (or is scrubbed to) the last frame makes a
        // correct player look frozen, which is a harness fault, not a product
        // one. Rewind through the product's own global-canvas jump first.
        let rewindSummary = rewindToNonterminalFrame(
            app,
            step: "physical-playback-playhead-rewind"
        )
        let startPosition = positionLabel.label

        playPauseButton.tap()
        let playbackAdvanced = NSPredicate(format: "label != %@", startPosition)
        expectation(for: playbackAdvanced, evaluatedWith: positionLabel)
        waitForExpectations(timeout: 5)
        let playingPosition = positionLabel.label
        XCTAssertNotEqual(
            playingPosition,
            startPosition,
            "Playback must advance the visible playhead position"
        )

        playPauseButton.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let beforeDragPosition = positionLabel.label
        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.50))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.50))
        dragStart.press(
            forDuration: 0.05,
            thenDragTo: dragEnd,
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        let dragMoved = NSPredicate(format: "label != %@", beforeDragPosition)
        expectation(for: dragMoved, evaluatedWith: positionLabel)
        waitForExpectations(timeout: 5)
        let settledPosition = positionLabel.label
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(
            positionLabel.label,
            settledPosition,
            "Released trackpad drag must preserve the new playhead position"
        )

        let attachment = XCTAttachment(
            string: [
                rewindSummary,
                "start=\(startPosition)",
                "playing=\(playingPosition)",
                "beforeDrag=\(beforeDragPosition)",
                "settled=\(settledPosition)"
            ].joined(separator: "\n")
        )
        attachment.name = "physical-playback-playhead-trackpad-proof"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPhysicalDeviceTrackpadDragKeepsMovedFrameAfterRelease() throws {
        // No duration override: the staged fixture derives its declared
        // duration from the staged media so the drag range matches real frames.
        let app = launchAppWithStagedTrackpadFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        let positionLabel = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR identifier == %@",
                "widget.playhead.time_frame",
                "label.video.time"
            )
        ).firstMatch
        let trackpad = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "trackpad.timeline",
                "Timeline Trackpad"
            )
        ).firstMatch

        XCTAssertTrue(positionLabel.waitForExistence(timeout: 30), "Missing playhead time/frame label")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 30), "Missing timeline trackpad")
        let beforeDragPosition = positionLabel.label

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.50))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.50))
        dragStart.press(
            forDuration: 0.05,
            thenDragTo: dragEnd,
            withVelocity: .fast,
            thenHoldForDuration: 0
        )

        let dragMoved = NSPredicate(format: "label != %@", beforeDragPosition)
        expectation(for: dragMoved, evaluatedWith: positionLabel)
        waitForExpectations(timeout: 5)
        let settledPosition = positionLabel.label
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(
            positionLabel.label,
            settledPosition,
            "Released trackpad drag must preserve the new playhead position"
        )

        let attachment = XCTAttachment(
            string: [
                "beforeDrag=\(beforeDragPosition)",
                "settled=\(settledPosition)"
            ].joined(separator: "\n")
        )
        attachment.name = "physical-trackpad-drag-only-proof"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testNLEClipTrimAdjustLogsLatencyForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                // Deterministic model replay for latency measurement. Direct
                // touch delivery has its own interaction test; this case keeps
                // measuring the same staged model commit once the fixture lands.
                "AISS_FORCE_NLE_CLIP_TRIM_ADJUST": "trailing:shorten:24"
            ]
        )

        // screen.editor is the editor-root `.accessibilityElement(children: .contain)`
        // container that also carries an accessibilityValue; SwiftUI intermittently
        // drops it from the XCUI query tree on physical iPad while its children stay
        // fully accessible (same quirk documented at editorDebugValue and the
        // panel.subtitle_editor gates elsewhere in this file — Dex confirmed
        // screen.editor=0 while strip.nle_clips + clip buttons + trim handles all
        // resolved). Gate readiness on the stable NLE clip strip Dex verified present
        // in the failing hierarchy; every downstream clip/handle assert waits on its
        // own contract, so no coverage is lost.
        XCTAssertTrue(app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 12), "Missing NLE clip strip")
        let forcedFixture = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        guard let leftClipID = forcedFixture["left_clip_id"] as? String,
              let splitFrame = forcedFixture["split_frame"] as? Int,
              let timelineTotalFrames = forcedFixture["timeline_total_frames"] as? Int else {
            XCTFail("Missing forced fixture left clip id")
            return
        }

        let leftClipButton = app.descendants(matching: .any)["button.nle_clip.\(leftClipID)"].firstMatch
        let trailingHandle = app.descendants(matching: .any)["handle.nle_clip.\(leftClipID).trailing.trim"].firstMatch
        XCTAssertTrue(leftClipButton.waitForExistence(timeout: 8), "Missing selected left NLE clip button")
        XCTAssertTrue(trailingHandle.waitForExistence(timeout: 8), "Missing trailing trim handle")

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_adjusted",
            timeout: 8
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_id"] as? String) == leftClipID
                && ($0["edge"] as? String) == "trailing"
                && ($0["direction"] as? String) == "shorten"
                && (($0["applied_frame_delta"] as? Int) ?? 0) > 0
                && ($0["timeline_start_frame"] as? Int) == 0
                && (($0["timeline_end_frame"] as? Int) ?? splitFrame) < splitFrame
                && ($0["timeline_total_frames"] as? Int)
                    == timelineTotalFrames - (($0["applied_frame_delta"] as? Int) ?? 0)
                && (($0["selected_to_following_gap_frames"] as? Int) ?? -1) == 0
                && (($0["clip_trim_adjust_elapsed_ms"] as? Int) ?? -1) >= 0
        }
    }

    @MainActor
    func testNLEClipTrimForcedRippleKeepsFollowingClipTouchingOnPhysicalFixture() throws {
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_NLE_MULTICLIP_SPLIT_AT_SUBTITLE_END": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "AISS_FORCE_NLE_CLIP_TRIM_ADJUST": "trailing:shorten:24",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "12",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 20),
            "Missing NLE clip strip"
        )
        let selectedClip = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
                "button.nle_clip.",
                "Selected clip"
            )
        ).firstMatch
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 8), "Missing selected NLE clip")

        let clipButtons = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.")
        )
        XCTAssertEqual(clipButtons.count, 2, "Forced ripple fixture must contain exactly two clips")
        let followingClip = clipButtons.allElementsBoundByIndex.first {
            $0.identifier != selectedClip.identifier
        }
        guard let followingClip else {
            XCTFail("Missing following NLE clip")
            return
        }
        XCTAssertTrue(followingClip.waitForExistence(timeout: 8), "Missing following NLE clip")

        let settleDeadline = Date().addingTimeInterval(3)
        var gapPoints = followingClip.frame.minX - selectedClip.frame.maxX
        while Date() < settleDeadline, abs(gapPoints) > 2 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            gapPoints = followingClip.frame.minX - selectedClip.frame.maxX
        }
        attachDeviceScreenshot(name: "nle-clip-ripple-trim-gapless")
        let geometryAttachment = XCTAttachment(
            string: "selected_clip_id=\(selectedClip.identifier)"
                + "\nfollowing_clip_id=\(followingClip.identifier)"
                + "\nselected_frame=\(selectedClip.frame)"
                + "\nfollowing_frame=\(followingClip.frame)"
                + "\nvisual_gap_points=\(gapPoints)"
                + "\nRequired exported nle_clip_adjusted fields:"
                + " selected_to_following_gap_frames=0,"
                + " following_clip_shifted_frame_delta=24,"
                + " subtitle_boundary_sync_outcome=ripple"
        )
        geometryAttachment.name = "nle-clip-ripple-trim-gapless-contract"
        geometryAttachment.lifetime = .keepAlways
        add(geometryAttachment)

        XCTAssertLessThanOrEqual(
            abs(gapPoints),
            2,
            "Ripple trim left a visible gap between the selected and following clips"
        )
    }

    @MainActor
    func testNLEClipTrimForcedRippleDeletesContainedSubtitleFromFivePerClipFixture() throws {
        let subtitleFixtureFilename = "taption-ripple-trim-10-captions.srt"
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "AISS_FORCE_NLE_CLIP_TRIM_ADJUST": "trailing:shorten:21",
                "AISS_PROOF_SESSION_LOG_RESET": "1",
                "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME": subtitleFixtureFilename,
                "TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME": subtitleFixtureFilename,
                "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME": "ripple-trim-10-captions-proof.jsonl",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "12",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["strip.nle_clips"].waitForExistence(timeout: 20),
            "Missing NLE clip strip"
        )
        let clipButtons = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.")
        )
        XCTAssertEqual(clipButtons.count, 2, "Forced deletion fixture must contain exactly two clips")

        let subtitleList = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        XCTAssertTrue(subtitleList.waitForExistence(timeout: 8), "Missing subtitle editor list")
        let retainedCaptions = [
            "Clip 1 caption 1",
            "Clip 1 caption 2",
            "Clip 1 caption 3",
            "Clip 1 caption 4",
            "Clip 2 caption 1",
            "Clip 2 caption 2",
            "Clip 2 caption 3",
            "Clip 2 caption 4",
            "Clip 2 caption 5"
        ]
        for caption in retainedCaptions {
            XCTAssertTrue(
                app.staticTexts[caption].waitForExistence(timeout: 8),
                "Ripple trim must retain expected subtitle: \(caption)"
            )
        }
        XCTAssertFalse(
            app.staticTexts["Clip 1 caption 5 deleted by trim"].exists,
            "Ripple trim must delete the subtitle wholly contained in the removed range"
        )

        attachDeviceScreenshot(name: "nle-clip-ripple-trim-caption-deleted")
        let proofAttachment = XCTAttachment(
            string: "fixture=\(subtitleFixtureFilename)"
                + "\nclip_1_subtitle_count_before=5"
                + "\nclip_2_subtitle_count_before=5"
                + "\ntimeline_subtitle_count_after=9"
                + "\nRequired exported nle_subtitle_mutation fields:"
                + " subtitle_count_before=10, subtitle_count_after=9"
                + "\nRequired exported nle_clip_adjusted fields:"
                + " deleted_subtitle_count=1, shifted_subtitle_count=5,"
                + " selected_to_following_gap_frames=0,"
                + " following_clip_shifted_frame_delta=21,"
                + " subtitle_boundary_sync_outcome=ripple"
        )
        proofAttachment.name = "nle-clip-ripple-trim-caption-delete-contract"
        proofAttachment.lifetime = .keepAlways
        add(proofAttachment)
    }

    @MainActor
    func testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "touch_keyboard_fixture",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "60",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0",
                "TAPTION_XCUI_NLE_CLIP_EDGE_AUTO_SCROLL_PROBE": "1"
            ]
        )

        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 8), "Missing NLE clip strip")
        let clipButtons = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.")
        )
        XCTAssertGreaterThanOrEqual(clipButtons.count, 2, "Missing forced NLE clip buttons")
        let leftClip = clipButtons.element(boundBy: 0)
        let rightClip = clipButtons.element(boundBy: 1)
        XCTAssertTrue(leftClip.waitForExistence(timeout: 8), "Missing left NLE clip")
        XCTAssertTrue(rightClip.waitForExistence(timeout: 8), "Missing right NLE clip")

        let zoomIn = app.descendants(matching: .any)["button.trackpad.zoom_in"].firstMatch
        XCTAssertTrue(zoomIn.waitForExistence(timeout: 8), "Missing zoom-in button")
        zoomIn.tap()
        zoomIn.tap()

        // Re-arm clip transport after zoom: the zoom tool intentionally starts
        // ordinary timeline navigation, so `>>` otherwise remains a subtitle
        // boundary jump even though the fixture has a selected clip.
        leftClip.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()

        let nextCut = app.descendants(matching: .any)["button.video.nextCut"].firstMatch
        XCTAssertTrue(nextCut.waitForExistence(timeout: 8), "Missing next-clip transport")
        nextCut.tap()
        // The main `>>` transport is deliberately selection-independent for NLE
        // clips: jumpToNextBoundary → syncEditorSelectionAfterBoundaryJump only
        // syncs selectedSubtitleID (see ContentViewModel+Playback L592-594,
        // "the visible main `<<`/`>>` controls ... use the selection-independent
        // unified boundary policy"). It moves the playhead/viewport toward the
        // boundary but never sets selectedNLEClipID. Clip selection still comes
        // from the clip button's tap (onSelectClip → focusNLEClip), so tap the
        // now-visible right clip directly to arm it for the trim replay. The
        // right clip is not yet selected here, so no trim handle overlays the tap.
        rightClip.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        let selectedPredicate = NSPredicate(format: "value CONTAINS %@", "Selected clip")
        expectation(for: selectedPredicate, evaluatedWith: rightClip)
        let hittablePredicate = NSPredicate(format: "hittable == true")
        expectation(for: hittablePredicate, evaluatedWith: rightClip)
        waitForExpectations(timeout: 8)

        let replay = app.descendants(matching: .any)["button.nle_clip.edge_auto_scroll_replay"].firstMatch
        XCTAssertTrue(replay.waitForExistence(timeout: 8), "Missing clip edge auto-scroll replay")
        XCTAssertTrue(replay.isHittable, "Clip edge auto-scroll replay is not hittable")
        let widthBeforeDrag = rightClip.frame.width
        replay.tap()

        let clipWidthChanged = NSPredicate { _, _ in
            // Replay contributes 24 pt of raw drag; require consumed edge
            // movement beyond it from the immediate/display-link driver.
            rightClip.exists && rightClip.frame.width < widthBeforeDrag - 30
        }
        expectation(for: clipWidthChanged, evaluatedWith: rightClip)
        waitForExpectations(timeout: 8)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "nle-clip-leading-edge-auto-scroll-committed"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testNLEClipSplitLogsLatencyForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT": "1",
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "0",
                "TAPTION_XCUI_TRACKPAD_TWO_FINGER_SLICE_REPLAY": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        let forcedFixture = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        guard let leftClipID = forcedFixture["left_clip_id"] as? String,
              let splitFrame = forcedFixture["split_frame"] as? Int,
              let focusFrame = forcedFixture["focus_frame"] as? Int,
              let timelineTotalFrames = forcedFixture["timeline_total_frames"] as? Int else {
            XCTFail("Missing forced fixture split fields")
            return
        }
        XCTAssertGreaterThan(focusFrame, 0, "Forced split proof focus should be inside the selected clip")
        XCTAssertLessThan(focusFrame, splitFrame, "Forced split proof focus should stay before the fixture split boundary")

        let replayButton = app.buttons["button.trackpad.two_finger_slice_replay"].firstMatch
        XCTAssertTrue(replayButton.waitForExistence(timeout: 8), "Missing two-finger slice replay trigger")
        replayButton.tap()

        _ = waitForDiagnosticsEntry(
            fileName: "input.jsonl",
            event: "input_touch_trackpad_drag_summary",
            timeout: 8
        ) {
            ($0["touch_replay_source"] as? String) == "xcui_internal_two_finger_slice_replay"
                && ($0["mode"] as? String) == "two_finger_slice"
                && (($0["model_commit_count_per_drag"] as? Int) ?? 0) > 0
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_clip_split",
            timeout: 8
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_id"] as? String) == leftClipID
                && ($0["split_frame"] as? Int) == focusFrame
                && ($0["clip_count_after"] as? Int) == 3
                && ($0["timeline_total_frames"] as? Int) == timelineTotalFrames
                && (($0["clip_split_elapsed_ms"] as? Int) ?? -1) >= 0
        }
    }

    @MainActor
    func testNLEMultisourceWaveformLoadsForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multisource_composition_rebuild_completed",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["reason"] as? String) == "forced_multiclip_fixture"
                && ($0["is_player_ready"] as? Bool) == true
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multisource_waveform_reload_requested",
            timeout: 12
        ) {
            ($0["reason"] as? String) == "forced_multiclip_fixture"
                && ($0["source_id"] as? String) == "nle_multisource_composition"
                && ($0["load_mode"] as? String) == "waveform_only"
                && ($0["vad_enabled"] as? Bool) == false
                && ($0["status"] as? String) == "starting_on_composition"
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "waveform_loaded",
            timeout: 25
        ) {
            ($0["filename"] as? String) == "nle_multisource_composition"
                && ($0["status"] as? String) == "ok"
                && (($0["peak_count"] as? Int) ?? 0) > 0
                && (($0["elapsed_ms"] as? Int) ?? -1) >= 0
        }
    }

    @MainActor
    func testNLEMultisourceWaveformAppearsBeforeZoomForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        let timelinePanel = app.descendants(matching: .any)["panel.timeline"].firstMatch
        XCTAssertTrue(timelinePanel.waitForExistence(timeout: 8), "Missing timeline accessibility panel")

        let deadline = Date().addingTimeInterval(25)
        var completion: [String: Any] = [:]
        var recentWaveformEntries: [[String: Any]] = []
        while Date() < deadline {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            recentWaveformEntries = entries.filter {
                let event = $0["event"] as? String
                return event == "waveform_partial_loaded" || event == "waveform_loaded"
            }
            if let match = recentWaveformEntries.last(where: { entry in
                let event = entry["event"] as? String
                let peakCount = (entry["peak_count"] as? Int) ?? 0
                if event == "waveform_loaded" {
                    return (entry["filename"] as? String) == "nle_multisource_composition"
                        && (entry["status"] as? String) == "ok"
                        && peakCount > 0
                }
                return event == "waveform_partial_loaded"
                    && (entry["filename"] as? String) == "nle_multisource_composition"
                    && (entry["status"] as? String) == "partial"
                    && peakCount > 0
            }) {
                completion = match
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertFalse(
            completion.isEmpty,
            "Missing visible waveform cache before zoom; recent=\(recentWaveformEntries.suffix(8))"
        )
        let panelValue = waitForAccessibilityValue(
            timelinePanel,
            containing: ["peaks", "cache levels", "waveform"],
            timeout: 5
        )
        let zoomEvents = latestDiagnosticsEntries(timeout: 0.5).filter {
            ($0["event"] as? String) == "trackpad_zoom_tool_used"
        }
        XCTAssertTrue(
            zoomEvents.isEmpty,
            "Waveform should appear before any zoom tool event; zoomEvents=\(zoomEvents)"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let screenshotAttachment = XCTAttachment(screenshot: screenshot)
        screenshotAttachment.name = "nle-waveform-visible-before-zoom"
        screenshotAttachment.lifetime = .keepAlways
        add(screenshotAttachment)

        let summary = XCTAttachment(
            string: [
                "completion=\(completion)",
                "timelinePanelValue=\(panelValue)",
                "zoomEvents=\(zoomEvents)"
            ].joined(separator: "\n")
        )
        summary.name = "nle-waveform-visible-before-zoom-summary"
        summary.lifetime = .keepAlways
        add(summary)
    }

    @MainActor
    func testVideoCanvasMenuOpensForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"
            ]
        )

        let editorScreen = app.descendants(matching: .any)["screen.editor"].firstMatch
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editorScreen.waitForExistence(timeout: 8) || globalCanvas.waitForExistence(timeout: 2),
            "Missing editor surface"
        )
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multisource_composition_rebuild_completed",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["is_player_ready"] as? Bool) == true
        }
        let canvasButton = app.buttons["button.video.canvas_settings"].firstMatch
        XCTAssertTrue(canvasButton.waitForExistence(timeout: 8), "Missing video canvas settings button")
        canvasButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let canvasPanel = app.descendants(matching: .any)["panel.video.canvas_settings"].firstMatch
        XCTAssertTrue(canvasPanel.waitForExistence(timeout: 5), "Missing video canvas settings panel after tapping Canvas")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "video_canvas_settings_presented",
            timeout: 5
        ) {
            ($0["status"] as? String) == "opened"
        }
    }

    @MainActor
    func testPhoneMoreTabOpensPopupContainingHome() throws {
        try XCTSkipUnless(
            UIDevice.current.userInterfaceIdiom == .phone,
            "Phone-only editor contract"
        )
        // Phase 1 (owner batch 2026-08-04 #10): the video-overlay hamburger is
        // retired — the phone bottom bar is a tab bar and 더보기 opens the
        // in-canvas popup that absorbed Home and the other overflow actions.
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION": "1"
            ]
        )

        let editorScreen = app.descendants(matching: .any)["screen.editor"].firstMatch
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editorScreen.waitForExistence(timeout: 8) || globalCanvas.waitForExistence(timeout: 2),
            "Missing phone editor surface"
        )
        let moreTabButton = app.buttons["button.phone.tab.more"].firstMatch
        let canvasButton = app.buttons["button.video.canvas_settings"].firstMatch
        let closeButton = app.buttons["button.video.close"].firstMatch
        let subtitleEditor = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
        let playbackTransport = app.descendants(matching: .any)["group.video.transport"].firstMatch
        let trackpadToolbar = app.descendants(matching: .any)["toolbar.trackpad.zoom"].firstMatch
        XCTAssertTrue(moreTabButton.waitForExistence(timeout: 8), "Missing phone 더보기 tab")
        XCTAssertTrue(canvasButton.waitForExistence(timeout: 8), "Missing Canvas button")
        XCTAssertTrue(closeButton.waitForExistence(timeout: 8), "Missing video close button")
        XCTAssertTrue(subtitleEditor.waitForExistence(timeout: 8), "Missing phone subtitle editor")
        XCTAssertTrue(playbackTransport.waitForExistence(timeout: 8), "Missing main playback widget")
        XCTAssertTrue(trackpadToolbar.waitForExistence(timeout: 8), "Missing trackpad toolbar")
        XCTAssertLessThanOrEqual(
            subtitleEditor.frame.height,
            (32 * 3) + 1,
            "Phone subtitle editor must expose at most three standard rows"
        )
        XCTAssertLessThanOrEqual(
            playbackTransport.frame.maxY,
            trackpadToolbar.frame.minY,
            "Phone main playback widget must not overlap the trackpad toolbar"
        )
        XCTAssertGreaterThanOrEqual(
            playbackTransport.frame.minY,
            globalCanvas.frame.maxY,
            "Phone main playback widget must not overlap the global canvas"
        )

        moreTabButton.tap()
        let morePopup = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
        XCTAssertTrue(morePopup.waitForExistence(timeout: 5), "더보기 tap must open the more popup")
        XCTAssertTrue(
            app.buttons["button.exit"].firstMatch.waitForExistence(timeout: 5),
            "더보기 popup must include Home (button.exit)"
        )

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "phone-more-tab-popup"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testNLEPlaybackPublishLogsBudgetForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multiclip_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["clip_count"] as? Int) == 2
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multisource_composition_rebuild_completed",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["is_player_ready"] as? Bool) == true
        }

        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 8), "Missing footer play button")
        let initialPlaybackToggleCount = playbackToggleEntries().count
        playPauseButton.tap()
        _ = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "nle-playback-publish-budget-play"
        )

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "swiftui_playback_publish_budget",
            timeout: 10
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["is_playing"] as? Bool) == true
                && ($0["is_c109_playback_position_coalescing_active"] as? Bool) == true
                && ($0["is_c110_localized_boundary_visual_transaction_active"] as? Bool) == true
                && ($0["is_c111_root_active_subtitle_publish_suppression_active"] as? Bool) == true
                && ($0["is_c117_boundary_position_publish_reducer_active"] as? Bool) == true
                && ($0["is_c127_active_subtitle_sync_diagnostic_coalescing_active"] as? Bool) == true
                && ($0["is_c129_playback_deferral_active"] as? Bool) == true
                && (($0["swiftui_publish_event_count"] as? Int) ?? -1) == 0
                && (self.diagnosticsDouble($0["c109_playback_position_publish_interval_ms"]) ?? 0) > 0
                && (self.diagnosticsDouble($0["c109_playback_position_publish_interval_ms"]) ?? .infinity) <= 75
                && (self.diagnosticsDouble($0["c128_playback_boundary_snapshot_lookup_ms_max"]) ?? -1) >= 0
                && (self.diagnosticsDouble($0["c128_playback_boundary_snapshot_lookup_ms_max"]) ?? .infinity) <= 8
                && (($0["playback_position_publish_count"] as? Int) ?? -1) >= 0
                && (($0["playback_position_publish_count"] as? Int) ?? Int.max) <= 32
                && (($0["playback_position_publish_skip_count"] as? Int) ?? -1) >= 0
                && (($0["c117_playback_position_publish_count"] as? Int) ?? -1) >= 0
                && (($0["c117_playback_position_publish_count"] as? Int) ?? Int.max) <= 32
                && (($0["c117_boundary_position_publish_sent_count"] as? Int) ?? -1) >= 0
                && (($0["c117_boundary_position_publish_sent_count"] as? Int) ?? Int.max) <= 1
                && (($0["c111_budget_visual_transaction_bus_publish_count"] as? Int) ?? -1) >= 0
                && (($0["c111_budget_visual_transaction_bus_publish_count"] as? Int) ?? Int.max) <= 1
                && (($0["frame_sample_count"] as? Int) ?? -1) >= 1
                && (self.diagnosticsDouble($0["frame_time_p95_ms"]) ?? -1) >= 0
                && (self.diagnosticsDouble($0["frame_time_max_ms"]) ?? -1) >= 0
                && (($0["frame_time_source"] as? String) == "playback_time_observer_callback_interval")
                && (self.diagnosticsDouble($0["source_fps"]) ?? -1) > 0
                && (($0["observer_fps"] as? Int) ?? 0) >= Int((self.diagnosticsDouble($0["source_fps"]) ?? .infinity).rounded(.up))
                && (($0["display_fps"] as? Int) ?? 0) >= (($0["observer_fps"] as? Int) ?? Int.max)
                && (($0["dropped_video_frames"] as? Int) ?? -1) >= 0
                && (($0["frame_drop_counter_source"] as? String) != nil)
                && (($0["layout_count"] as? Int) ?? -1) >= 0
                && (($0["layout_count_source"] as? String) == "swiftui_publish_pass_proxy")
                && (($0["avplayer_item_rebuild_count"] as? Int) ?? -1) >= 0
                && (($0["avplayer_item_rebuild_count_source"] as? String) == "video_playback_ux_controller")
        }
    }

    @MainActor
    func testTouchingTimelineSilenceSegmentEdgeSelectsIt() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VIDEO_PATH": repositoryFixturePath("no_audio_fallback_8s.mp4"),
                "AISS_PRELOAD_SRT_PATH": repositoryFixturePath("no_audio_fallback_8s.srt")
            ]
        )

        let silenceSegmentQuery = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.silence_segment."))
        XCTAssertTrue(silenceSegmentQuery.firstMatch.waitForExistence(timeout: 8), "Missing timeline silence segment tile")

        let preferredSilenceSegment = app.descendants(matching: .any)["tile.silence_segment.4"].firstMatch
        let silenceSegmentTile = preferredSilenceSegment.waitForExistence(timeout: 2)
            ? preferredSilenceSegment
            : silenceSegmentQuery.firstMatch
        XCTAssertTrue(silenceSegmentTile.exists, "Missing visible timeline silence segment tile")

        func selectedSubtitleChangeEntries() -> [[String: Any]] {
            ((try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? [])
                .filter {
                    ($0["event"] as? String) == "input_editor_trace"
                        && ($0["action"] as? String) == "selected_subtitle_change"
                }
        }

        let initialSelectionChangeCount = selectedSubtitleChangeEntries().count
        let edgeTap = silenceSegmentTile
            .coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
        edgeTap.tap()

        let deadline = Date().addingTimeInterval(5)
        var selectionChangeEntries = selectedSubtitleChangeEntries()
        while Date() < deadline {
            selectionChangeEntries = selectedSubtitleChangeEntries()
            if selectionChangeEntries.count > initialSelectionChangeCount {
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertGreaterThan(
            selectionChangeEntries.count,
            initialSelectionChangeCount,
            "Silence timeline segment edge tap should select a silence segment; recent entries=\(inputDiagnosticsEntries(timeout: 1).suffix(12))"
        )
    }

    @MainActor
    func testTimelineInlineEditShowsSegmentTextInput() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let timelineTextInput = app.textViews
            .matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                    "field.subtitle_timeline_text.",
                    "field.edit_mode_overlay_text."
                )
            )
            .firstMatch
        XCTAssertTrue(
            timelineTextInput.waitForExistence(timeout: 8),
            "Timeline inline edit should show a timeline subtitle text input: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPhysicalHardwareKeyboardKeepsNormalEditorLayoutDuringInlineEditing() throws {
        try XCTSkipUnless(
            usesPhysicalDeviceStagedFixture,
            "Requires a physical device with an attached hardware keyboard"
        )
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "4"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VOICE_INPUT_PLACEHOLDER"] = "1"
        app.launchEnvironment["AISS_FORCE_TIMELINE_INLINE_EDIT"] = "1"
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        app.launchEnvironment["AISS_NLE_CLIP_TRIM_HANDLES"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["panel.global_canvas"].firstMatch.waitForExistence(timeout: 15),
            "Missing editor global canvas"
        )
        let timelineTextInput = app.textViews
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
            .firstMatch
        XCTAssertTrue(
            timelineTextInput.waitForExistence(timeout: 8),
            "External keyboard must retain inline text editing functionality"
        )

        let contract = app.descendants(matching: .any)["debug.external_keyboard_layout_contract"].firstMatch
        XCTAssertTrue(contract.waitForExistence(timeout: 5), "Missing external-keyboard layout contract seam")
        let contractValue = String(describing: contract.value ?? "")
        XCTAssertTrue(
            contractValue.contains("hardwareKeyboard 1"),
            "This physical-device gate requires an actually connected external keyboard: \(contractValue)"
        )
        XCTAssertTrue(
            contractValue.contains("layoutKeyboardHeight 0"),
            "External keyboard must never reserve software-keyboard layout height: \(contractValue)"
        )
        XCTAssertTrue(
            contractValue.contains("uiMode landscape_normal"),
            "External keyboard editing must preserve landscape normal mode: \(contractValue)"
        )
        XCTAssertTrue(
            contractValue.contains("textEntryMode hardware_keyboard_editing"),
            "External keyboard input must use the dedicated hardware mode: \(contractValue)"
        )
        XCTAssertTrue(
            contractValue.contains("editing 1"),
            "External keyboard must retain editing functionality: \(contractValue)"
        )

        XCTAssertFalse(
            app.descendants(matching: .any)["frame.landscape.video_player"].exists,
            "External keyboard must not switch the normal editor into the software-keyboard landscape layout"
        )

        let clipButtons = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.clip_")
        )
        XCTAssertGreaterThanOrEqual(clipButtons.count, 2, "External-keyboard proof needs multiple clips")
        let selectedClip = clipButtons.matching(
            NSPredicate(format: "value CONTAINS %@", "Selected clip")
        ).firstMatch
        let targetClip = selectedClip.waitForExistence(timeout: 3)
            ? selectedClip
            : clipButtons.firstMatch
        XCTAssertTrue(targetClip.waitForExistence(timeout: 8), "Missing external-keyboard clip target")
        targetClip.tap()

        let activeClip = clipButtons.matching(
            NSPredicate(format: "value CONTAINS %@", "Selected clip")
        ).firstMatch
        XCTAssertTrue(activeClip.waitForExistence(timeout: 3), "Missing selected external-keyboard clip")
        let activeClipID = activeClip.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        let visibleTrimHandles = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "handle.nle_clip.")
        )
        XCTAssertEqual(
            visibleTrimHandles.count,
            2,
            "External-keyboard edit mode must show arrows only for the highlighted clip"
        )
        let leadingHandle = app.descendants(matching: .any)[
            "handle.nle_clip.\(activeClipID).leading.trim"
        ].firstMatch
        XCTAssertTrue(leadingHandle.waitForExistence(timeout: 8), "Missing external-keyboard clip trim handle")
        leadingHandle.tap()
        expectation(
            for: NSPredicate(format: "value CONTAINS %@", "Armed"),
            evaluatedWith: leadingHandle
        )
        waitForExpectations(timeout: 5)
        XCTAssertTrue(
            timelineTextInput.exists,
            "Clip trim touch must keep external-keyboard subtitle editing active"
        )

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "hardware-keyboard-normal-layout-inline-edit-clip-trim"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testNarrowVideoPlayerKeepsFullFilenameVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON": "{\"subtitleWidthFraction\":0.78,\"topHeightFraction\":0.34}"
            ]
        )

        let filename = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(filename.waitForExistence(timeout: 12), "Missing video filename label in narrow player layout")
        XCTAssertEqual(filename.label, "taption-perf-30m.mp4", "Narrow player should keep the full filename visible")

        XCTAssertTrue(
            app.descendants(matching: .any)["label.video.info"].exists,
            "The iPad minimum video rail remains above the metadata-collapse threshold"
        )
    }

    @MainActor
    func testVideoInfoButtonTapOpensPopupWithLocalFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
                "AISS_FORCE_LAUNCH_AD_MODE": "0",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let filenameLabel = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(filenameLabel.waitForExistence(timeout: 15), "Missing video filename label")

        let infoContainer = app.descendants(matching: .any)["button.video.info"]
        XCTAssertTrue(infoContainer.waitForExistence(timeout: 10), "Missing video info button")
        let volumeSlider = app.descendants(matching: .any)["slider.video_panel.volume"]
        XCTAssertFalse(
            infoContainer.frame.intersects(volumeSlider.frame),
            "Video info button overlaps volume slider: info=\(infoContainer.frame) slider=\(volumeSlider.frame)"
        )
        XCTAssertLessThan(
            infoContainer.frame.minY,
            volumeSlider.frame.minY,
            "Video info button should stay in the upper-right player area: info=\(infoContainer.frame) slider=\(volumeSlider.frame)"
        )
        let infoButton = app.buttons
            .matching(NSPredicate(format: "identifier CONTAINS %@", "label.video.info"))
            .firstMatch
        XCTAssertTrue(infoButton.waitForExistence(timeout: 5), "Missing tappable video info control")
        let visibleInfoLabel = app.staticTexts["label.video.info"].firstMatch
        XCTAssertTrue(visibleInfoLabel.waitForExistence(timeout: 5), "Missing visible video metadata label")
        visibleInfoLabel.tap()

        let infoPopup = app.descendants(matching: .any)["popup.video.info"]
        XCTAssertTrue(
            infoPopup.waitForExistence(timeout: 5),
            "Video info popup did not open after tapping button.video.info: info=\(infoContainer.frame) slider=\(volumeSlider.frame)"
        )
    }

    @MainActor
    func testPhysicalDeviceVideoInfoButtonTapOpensPopup() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "nle_playback",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        let filenameLabel = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(filenameLabel.waitForExistence(timeout: 20), "Missing video filename label")

        let infoContainer = app.descendants(matching: .any)["button.video.info"]
        XCTAssertTrue(infoContainer.waitForExistence(timeout: 10), "Missing video info button")
        let infoButton = app.buttons
            .matching(NSPredicate(format: "identifier CONTAINS %@", "label.video.info"))
            .firstMatch
        XCTAssertTrue(infoButton.waitForExistence(timeout: 5), "Missing tappable video info control")
        let volumeSlider = app.descendants(matching: .any)["slider.video_panel.volume"]
        XCTAssertFalse(
            infoContainer.frame.intersects(volumeSlider.frame),
            "Video info button overlaps volume slider: info=\(infoContainer.frame) slider=\(volumeSlider.frame)"
        )
        XCTAssertLessThan(
            infoContainer.frame.minY,
            volumeSlider.frame.minY,
            "Video info button should stay in the upper-right player area: info=\(infoContainer.frame) slider=\(volumeSlider.frame)"
        )
        // UIUX022A01 S1: centre tap is the regression guard. The rail is 524 pt
        // wide and the label hugs its trailing edge, so this tap only lands on
        // the button when `VideoSourceStatusView` declares the full rail as its
        // content shape. Confirmed on iPad: centre failed before the fix,
        // right-edge (dx 0.95) passed — i.e. the centre used to be dead space.
        infoButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let infoPopup = app.descendants(matching: .any)["popup.video.info"]
        XCTAssertTrue(
            infoPopup.waitForExistence(timeout: 5),
            "Video info popup did not open after tapping button.video.info: info=\(infoContainer.frame) slider=\(volumeSlider.frame)"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "video-info-button-tap-popup"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testGlobalCanvasAccessibilityReportsOverlapCountForCulpritRowsOnly() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_GLOBAL_CANVAS_OVERLAP": "1",
                "AISS_PRELOAD_SRT_PATH": repositoryFixturePath(
                    "subtitle_playback_8s_four_rows.srt"
                )
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")

        let overlapPredicate = NSPredicate(format: "identifier == %@ AND value CONTAINS %@", "screen.editor", "overlap 2")
        let overlapSummary = app.descendants(matching: .any).matching(overlapPredicate).firstMatch
        XCTAssertTrue(overlapSummary.waitForExistence(timeout: 5), "Forced overlap state should keep only the two culprit rows in the overlap summary")
    }

    @MainActor
    func testSettingsPanelShowsTrackpadThemeAndTextControls() throws {
        let app = launchAppWithLocalFixture()

        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        settingsButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 3), "Editor should remain visible after opening Settings")
        XCTAssertTrue(
            app.descendants(matching: .any)["button.help"].firstMatch.exists,
            "Footer should remain mounted after opening Settings"
        )
        XCTAssertFalse(app.buttons["button.settings.done"].exists, "Settings popup should not show a visible Done button")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.10))
        outsideCoordinate.tap()

        XCTAssertFalse(app.buttons["button.settings.text_size.decrease"].waitForExistence(timeout: 2), "Settings popup should dismiss when tapping outside")
    }

    @MainActor
    func testSubtitleLearningReleaseSurfaceIsHiddenFromSettings() throws {
        let app = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedTrackpadFixture()
            : launchAppWithLocalFixture()

        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 12), "Missing Settings button")
        let settingsFrame = settingsButton.frame
        let appFrame = app.frame
        XCTAssertGreaterThan(settingsFrame.width, 0, "Invalid Settings button width")
        XCTAssertGreaterThan(settingsFrame.height, 0, "Invalid Settings button height")
        app.coordinate(
            withNormalizedOffset: CGVector(
                dx: settingsFrame.midX / appFrame.width,
                dy: settingsFrame.midY / appFrame.height
            )
        ).tap()

        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings popup did not open")
        let systemCategory = app.buttons["button.settings.category.system"].firstMatch
        XCTAssertTrue(systemCategory.waitForExistence(timeout: 3), "Missing System settings category")
        systemCategory.tap()

        let learningButton = app.buttons["button.settings.subtitle_learning"].firstMatch
        XCTAssertFalse(
            learningButton.waitForExistence(timeout: 2),
            "Subtitle Learning must remain hidden while the release feature gate is disabled"
        )
    }

    @MainActor
    func testSettingsPopupKeepsStableFrameAcrossCategories() throws {
        let app = launchAppWithLocalFixture()

        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        let settingsButtonFrame = settingsButton.frame
        let appFrame = app.frame
        guard settingsButtonFrame.width > 0,
              settingsButtonFrame.height > 0,
              appFrame.width > 0,
              appFrame.height > 0 else {
            XCTFail("Invalid Settings button or app frame")
            return
        }
        app.coordinate(
            withNormalizedOffset: CGVector(
                dx: settingsButtonFrame.midX / appFrame.width,
                dy: settingsButtonFrame.midY / appFrame.height
            )
        ).tap()

        let settingsPanel = app.descendants(matching: .any)["panel.settings"]
        let defaultsMenu = app.descendants(matching: .any)["menu.settings.my_defaults"]
        let saveButton = app.descendants(matching: .any)["button.settings.save"]
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 8), "Missing settings panel")
        XCTAssertTrue(defaultsMenu.waitForExistence(timeout: 3), "Missing settings My Defaults footer menu")
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3), "Missing settings Save footer button")

        let basePanelFrame = settingsPanel.frame
        let baseDefaultsFrame = defaultsMenu.frame
        let baseSaveFrame = saveButton.frame

        let categoryChecks: [(buttonID: String, representativeID: String)] = [
            ("button.settings.category.control", "slider.settings.zoom_window_duration"),
            ("button.settings.category.display", "picker.settings.accent_theme"),
            ("button.settings.category.speech", "slider.settings.waveform_floor"),
            ("button.settings.category.system", "picker.settings.voice_input_locale")
        ]

        for check in categoryChecks {
            let categoryButton = app.buttons[check.buttonID]
            if !categoryButton.exists {
                continue
            }
            categoryButton.tap()

            let representative = app.descendants(matching: .any)[check.representativeID]
            XCTAssertTrue(representative.waitForExistence(timeout: 2), "Missing representative control for \(check.buttonID)")

            assertStableFrame(settingsPanel.frame, basePanelFrame, label: "\(check.buttonID) panel")
            assertStableFrame(defaultsMenu.frame, baseDefaultsFrame, label: "\(check.buttonID) defaults footer")
            assertStableFrame(saveButton.frame, baseSaveFrame, label: "\(check.buttonID) save footer")
        }
    }

    @MainActor
    func testSettingsDisplayCategoryOpensWithoutCrash() throws {
        let app = launchAppWithLocalFixture()

        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        let settingsAction = settingsButton.buttons.firstMatch
        XCTAssertTrue(settingsAction.waitForExistence(timeout: 3), "Missing Settings action")
        settingsAction.tap()

        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings popup did not open")

        let displayCategory = app.buttons["button.settings.category.display"].firstMatch
        XCTAssertTrue(displayCategory.waitForExistence(timeout: 3), "Missing Display settings category")
        displayCategory.tap()

        let accentThemePicker = app.descendants(matching: .any)["picker.settings.accent_theme"].firstMatch
        XCTAssertTrue(
            accentThemePicker.waitForExistence(timeout: 5),
            "Display settings did not finish rendering the Accent Theme picker"
        )
        XCTAssertEqual(app.state, .runningForeground, "App terminated while opening Display settings")
    }

    /// 663 4-B: the white-mode gate stayed permanently unverifiable because no
    /// lane ever performed a REAL Settings→Theme switch. This lane drives the
    /// product's own accent-theme picker to a light-appearance theme
    /// (arctic-blue), returns to the editor, captures the `white-mode-*`
    /// stills the handoff protocol consumes, and restores the pre-test theme
    /// in a teardown block so later lanes never inherit white chrome — even
    /// when an assertion aborts this lane midway.
    @MainActor
    func testWhiteModeThemeSwitchCapturesEditorStills() throws {
        let app = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedTrackpadFixture()
            : launchAppWithLocalFixture()
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 20),
            "Missing screen.editor before the white-mode theme switch"
        )

        func openDisplaySettings() {
            let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 12), "Missing Settings button")
            settingsButton.tap()
            let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
            XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings popup did not open")
            let displayCategory = app.buttons["button.settings.category.display"].firstMatch
            XCTAssertTrue(displayCategory.waitForExistence(timeout: 3), "Missing Display settings category")
            displayCategory.tap()
            XCTAssertTrue(
                app.descendants(matching: .any)["picker.settings.accent_theme"].firstMatch
                    .waitForExistence(timeout: 5),
                "Missing accent theme picker in Display settings"
            )
        }

        func dismissSettings() {
            let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
            let saveButton = app.descendants(matching: .any)["button.settings.save"].firstMatch
            XCTAssertTrue(saveButton.waitForExistence(timeout: 3), "Missing Settings save action")
            saveButton.tap()
            let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.08))
            outside.tap()
            XCTAssertTrue(
                settingsPanel.waitForNonExistence(timeout: 3),
                "Settings popup did not dismiss"
            )
        }

        func attachWhiteModeStill(_ name: String) {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        func selectedThemeSwatchIdentifier() -> String? {
            app.buttons
                .matching(
                    NSPredicate(
                        format: "identifier BEGINSWITH %@",
                        "button.settings.accent_theme."
                    )
                )
                .allElementsBoundByIndex
                .first(where: { $0.exists && $0.isSelected })?
                .identifier
        }

        func selectTheme(identifier: String, step: String) {
            let swatch = app.buttons[identifier].firstMatch
            XCTAssertTrue(swatch.waitForExistence(timeout: 5), "\(step): missing theme swatch \(identifier)")
            swatch.tap()
            let outcome = waitForHarnessCondition(timeout: 5) {
                swatch.isSelected
            }
            XCTAssertTrue(outcome.satisfied, "\(step): \(identifier) did not become the selected theme")
        }

        openDisplaySettings()
        let originalThemeIdentifier = try XCTUnwrap(
            selectedThemeSwatchIdentifier(),
            "No accent theme swatch reports isSelected; cannot restore the owner's theme afterwards"
        )
        // Restore runs in teardown so continueAfterFailure=false aborts still
        // put the original theme back before the next lane launches.
        addTeardownBlock { @MainActor [self] in
            guard app.state == .runningForeground else { return }
            let alreadySelected = app.buttons[originalThemeIdentifier].firstMatch
            if alreadySelected.exists && alreadySelected.isSelected {
                return
            }
            if !app.descendants(matching: .any)["picker.settings.accent_theme"].firstMatch.exists {
                let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
                guard settingsButton.waitForExistence(timeout: 8) else { return }
                settingsButton.tap()
                let displayCategory = app.buttons["button.settings.category.display"].firstMatch
                guard displayCategory.waitForExistence(timeout: 5) else { return }
                displayCategory.tap()
            }
            let swatch = app.buttons[originalThemeIdentifier].firstMatch
            if swatch.waitForExistence(timeout: 5) {
                swatch.tap()
                _ = self.waitForHarnessCondition(timeout: 5) { swatch.isSelected }
            }
            let saveButton = app.descendants(matching: .any)["button.settings.save"].firstMatch
            if saveButton.waitForExistence(timeout: 3) {
                saveButton.tap()
            }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.08)).tap()
        }

        let whiteThemeIdentifier = "button.settings.accent_theme.arctic-blue"
        selectTheme(identifier: whiteThemeIdentifier, step: "white-mode-switch")
        attachWhiteModeStill("white-mode-accent-theme-picker")
        dismissSettings()

        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5),
            "Editor did not return to front after the white-mode switch"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attachWhiteModeStill("white-mode-normal-timeline")

        // Second still with the subtitle editor panel in frame (4-B wants the
        // white chrome judged on the editing surfaces, not just the timeline).
        if app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch.exists {
            attachWhiteModeStill("white-mode-subtitle-editor")
        }

        // Prove the switch is the live setting (not merely a still): reopen
        // Display settings and require the white swatch to stay selected.
        openDisplaySettings()
        let liveSelection = selectedThemeSwatchIdentifier()
        XCTAssertEqual(
            liveSelection,
            whiteThemeIdentifier,
            "White theme did not persist as the live selection after returning to the editor"
        )
        selectTheme(identifier: originalThemeIdentifier, step: "white-mode-restore")
        dismissSettings()
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5),
            "Editor did not return to front after restoring the original theme"
        )
    }

    /// DEX-104 / KPD-083 device proof: with the env-gated model-storage
    /// fixture the app fabricates two tiny installed models (Small selected,
    /// Large unused) without any network download, then this test drives the
    /// real settings "모델 저장 공간" delete-unused button and asserts the
    /// genuine deletion automation logs — unused model removed, active model
    /// intact.
    @MainActor
    func testModelStorageDeleteUnusedForcedFixture() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_MODEL_STORAGE_FIXTURE": "1",
                "AISS_FORCE_EDITOR_SETTINGS_POPUP": "1",
                "AISS_FORCE_EDITOR_SETTINGS_CATEGORY": "system"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "model_storage_forced_fixture",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["installed_model_count"] as? Int) == 2
                && ($0["unused_model_count"] as? Int) == 1
                && ($0["unused_model_ids"] as? String) == "large_multilingual"
                && ($0["selected_model_id"] as? String) == "small_multilingual"
        }

        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 8), "Forced System settings popup did not open")
        XCTAssertTrue(
            app.descendants(matching: .any)["picker.settings.voice_input_locale"].firstMatch
                .waitForExistence(timeout: 5),
            "System settings category did not activate"
        )

        for _ in 0..<8 {
            let candidate = app.buttons["button.settings.model_storage.delete_unused"].firstMatch
            if candidate.exists && candidate.isHittable { break }
            settingsPanel.swipeUp()
        }
        let deleteUnusedButton = app.buttons["button.settings.model_storage.delete_unused"].firstMatch
        XCTAssertTrue(deleteUnusedButton.waitForExistence(timeout: 5), "Missing model storage delete-unused button")
        XCTAssertTrue(deleteUnusedButton.isHittable, "Model storage delete-unused button remained outside the visible settings viewport")
        XCTAssertTrue(deleteUnusedButton.isEnabled, "Delete-unused should be enabled with one unused fixture model")
        deleteUnusedButton.tap()

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "whisper_menu_unused_models_delete_started",
            timeout: 8
        ) {
            ($0["status"] as? String) == "started"
                && ($0["unused_model_ids"] as? String) == "large_multilingual"
                && ($0["unused_model_count"] as? Int) == 1
                && ($0["selected_model_id"] as? String) == "small_multilingual"
        }
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "whisper_menu_model_delete_completed",
            timeout: 12
        ) {
            ($0["status"] as? String) == "ok"
                && ($0["model_id"] as? String) == "large_multilingual"
                && (($0["deleted_artifact_count"] as? Int) ?? 0) >= 1
        }

        // Active model must stay intact: no delete event for the selected
        // Small model anywhere in this run's diagnostics.
        let entries = latestDiagnosticsEntries(timeout: 2)
        let smallDeleteEvents = entries.filter {
            (($0["event"] as? String) == "whisper_menu_model_delete_completed"
                || ($0["event"] as? String) == "whisper_menu_model_delete_started")
                && ($0["model_id"] as? String) == "small_multilingual"
        }
        XCTAssertTrue(
            smallDeleteEvents.isEmpty,
            "Delete-unused must not touch the active Small model; saw \(smallDeleteEvents)"
        )
    }

    private func assertStableFrame(_ actual: CGRect, _ expected: CGRect, label: String) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 0.5, "\(label) minX changed")
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 0.5, "\(label) minY changed")
        XCTAssertEqual(actual.width, expected.width, accuracy: 0.5, "\(label) width changed")
        XCTAssertEqual(actual.height, expected.height, accuracy: 0.5, "\(label) height changed")
    }

    @MainActor
    func testVideoPlayerShowsConfiguredSubtitle() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )
        let activeSubtitle = app
            .descendants(matching: .any)["video_player.active_subtitle"]
            .firstMatch

        XCTAssertTrue(
            activeSubtitle.waitForExistence(timeout: 12),
            "Configured subtitle is missing from the video player"
        )
        XCTAssertFalse(
            activeSubtitle.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            "Video player subtitle accessibility text is empty"
        )

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "video-player-configured-subtitle-visible"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testSubtitleStylePopupKeepsStableFrameAcrossTabsAndDismissesOutsideTap() throws {
        let app = launchAppWithLocalFixture()

        let styleButton = app.descendants(matching: .any)["button.style"].firstMatch
        XCTAssertTrue(styleButton.waitForExistence(timeout: 8), "Missing caption button")
        styleButton.tap()

        let stylePanel = app.descendants(matching: .any)["panel.subtitle_style"].firstMatch
        let saveButton = app.buttons["button.subtitle_style.save"]
        let resetButton = app.buttons["button.subtitle_style.reset"]
        XCTAssertTrue(stylePanel.waitForExistence(timeout: 8), "Subtitle style panel did not open")
        XCTAssertTrue(saveButton.exists, "Missing subtitle style Save button")
        XCTAssertTrue(resetButton.exists, "Missing subtitle style Reset button")
        XCTAssertFalse(app.buttons["button.subtitle_style.cancel"].exists, "Subtitle style popup should not show a visible Cancel button")

        let textTab = app.buttons["button.subtitle_style.tab.text"]
        let borderTab = app.buttons["button.subtitle_style.effect_tab.border"]
        let backgroundTab = app.buttons["button.subtitle_style.tab.background"]
        XCTAssertTrue(textTab.exists, "Missing Text tab")
        XCTAssertTrue(borderTab.exists, "Missing Border subtab")
        XCTAssertTrue(backgroundTab.exists, "Missing Background tab")

        let saveFrame = saveButton.frame
        let resetFrame = resetButton.frame

        borderTab.tap()
        let effectSaveFrame = saveButton.frame
        let effectResetFrame = resetButton.frame
        XCTAssertEqual(effectSaveFrame.minY, saveFrame.minY, accuracy: 0.5, "Effect tab should keep the popup footer height stable")
        XCTAssertEqual(effectSaveFrame.width, saveFrame.width, accuracy: 0.5, "Effect tab should keep the Save button width stable")
        XCTAssertEqual(effectResetFrame.minY, resetFrame.minY, accuracy: 0.5, "Effect tab should keep the Reset button height stable")

        backgroundTab.tap()
        let backgroundSaveFrame = saveButton.frame
        let backgroundResetFrame = resetButton.frame
        XCTAssertEqual(backgroundSaveFrame.minY, saveFrame.minY, accuracy: 0.5, "Background tab should keep the popup footer height stable")
        XCTAssertEqual(backgroundSaveFrame.width, saveFrame.width, accuracy: 0.5, "Background tab should keep the Save button width stable")
        XCTAssertEqual(backgroundResetFrame.minY, resetFrame.minY, accuracy: 0.5, "Background tab should keep the Reset button height stable")

        let outsideCoordinate = stylePanel.coordinate(
            withNormalizedOffset: CGVector(dx: -0.04, dy: 0.75)
        )
        outsideCoordinate.tap()

        XCTAssertFalse(stylePanel.waitForExistence(timeout: 2), "Subtitle style popup should dismiss when tapping outside")
    }

    @MainActor
    func testSpeakerStylePopupCoversAllSlotsAndSaveCancelReopen() throws {
        let environment = [
            "AISS_FORCE_SUBTITLE_STYLE_POPUP": "1",
            "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "speaker",
            "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"
        ]
        let app = launchAppWithLocalFixture(extraEnvironment: environment)
        let panel = app.descendants(matching: .any)["panel.subtitle_style"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 30), "Missing forced speaker style panel")
        let speakerTab = app.buttons["button.subtitle_style.tab.speaker"]
        XCTAssertTrue(speakerTab.exists, "Missing Speaker tab")
        XCTAssertTrue(speakerTab.isSelected, "Forced Speaker tab was not selected")

        let speakerToggle = app.switches["toggle.subtitle_style.speaker"].firstMatch
        XCTAssertTrue(speakerToggle.waitForExistence(timeout: 5), "Missing speaker toggle")
        if speakerToggle.value as? String != "1" {
            speakerToggle.tap()
        }

        for id in ["00", "01", "02", "03"] {
            app.buttons["button.subtitle_style.speaker_slot.\(id)"].tap()
            XCTAssertTrue(app.otherElements["card.subtitle_style.speaker.\(id)"].waitForExistence(timeout: 3), "Missing speaker card \(id)")
            XCTAssertTrue(app.textFields["field.subtitle_style.speaker.prefix.\(id)"].exists, "Missing speaker prefix \(id)")
            let prefixStyleButton = app.buttons["button.subtitle_style.speaker.prefix_style.\(id)"]
            XCTAssertTrue(prefixStyleButton.exists, "Missing speaker prefix style \(id)")
            if id == "00" {
                prefixStyleButton.tap()
                let prefixStylePopup = app.descendants(matching: .any)[
                    "popup.subtitle_style.prefix_style"
                ].firstMatch
                XCTAssertTrue(
                    prefixStylePopup.waitForExistence(timeout: 3),
                    "Speaker prefix style popup did not open"
                )
                let prefixStyleSave = app.buttons["button.subtitle_style.prefix_style.save"].firstMatch
                XCTAssertTrue(
                    prefixStyleSave.waitForExistence(timeout: 2),
                    "Missing Speaker prefix style Save control"
                )
                prefixStyleSave.tap()
                XCTAssertFalse(
                    prefixStylePopup.waitForExistence(timeout: 2),
                    "Speaker prefix style popup did not close"
                )
            }
            XCTAssertTrue(
                app.descendants(matching: .any)["row.subtitle_style.speaker_color.\(id)"].firstMatch.exists,
                "Missing speaker color row \(id)"
            )
            app.buttons["button.subtitle_style.avatar_border_shape.circle"].tap()
            app.buttons["button.subtitle_style.avatar_border_style"].tap()
            let borderLine = app.buttons["button.subtitle_style.avatar_border_line.solid"].firstMatch
            XCTAssertTrue(borderLine.waitForExistence(timeout: 2), "Missing solid border control for \(id)")
            borderLine.tap()
            let borderDone = app.buttons["button.subtitle_style.avatar_border_style.done"].firstMatch
            XCTAssertTrue(borderDone.waitForExistence(timeout: 2), "Missing border Done control for \(id)")
            borderDone.tap()
            XCTAssertFalse(
                borderDone.waitForExistence(timeout: 2),
                "Border style popup did not close for \(id)"
            )
        }

        attachDeviceScreenshot(name: "speaker-style-all-slots-before-save")
        app.buttons["button.subtitle_style.save"].tap()
        XCTAssertFalse(panel.waitForExistence(timeout: 3), "Speaker style panel did not close after Save")

        app.terminate()
        app.launch()
        XCTAssertTrue(panel.waitForExistence(timeout: 8), "Speaker style panel did not reopen")
        attachDeviceScreenshot(name: "speaker-style-reopened-after-save")
    }

    @MainActor
    func testPhoneLandscapePopupBudgetsStayInsideViewport() throws {
        try XCTSkipUnless(
            UIDevice.current.userInterfaceIdiom == .phone,
            "Phone-only popup viewport contract"
        )
        XCUIDevice.shared.orientation = .landscapeLeft
        let styleEnvironment = ["AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"]
        let styleApp = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedTrackpadFixture(extraEnvironment: styleEnvironment)
            : launchAppWithLocalFixture(extraEnvironment: styleEnvironment)
        let stylePanel = styleApp.descendants(matching: .any)["panel.subtitle_style"].firstMatch
        let saveButton = styleApp.buttons["button.subtitle_style.save_user_default"].firstMatch
        XCTAssertTrue(stylePanel.waitForExistence(timeout: 8), "Missing forced landscape style panel")
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3), "Missing landscape style Save button")
        XCTAssertTrue(
            styleApp.frame.insetBy(dx: -1, dy: -1).contains(stylePanel.frame),
            "Landscape style panel escaped the phone viewport: panel=\(stylePanel.frame) viewport=\(styleApp.frame)"
        )
        XCTAssertTrue(
            styleApp.frame.insetBy(dx: -1, dy: -1).contains(saveButton.frame),
            "Style footer escaped the phone viewport: button=\(saveButton.frame) viewport=\(styleApp.frame)"
        )
        let styleScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        styleScreenshot.name = "phone-landscape-style-popup-budget"
        styleScreenshot.lifetime = .keepAlways
        add(styleScreenshot)

        styleApp.terminate()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))

        XCUIDevice.shared.orientation = .landscapeLeft
        let settingsEnvironment = ["AISS_FORCE_EDITOR_SETTINGS_POPUP": "1"]
        let settingsApp = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedTrackpadFixture(extraEnvironment: settingsEnvironment)
            : launchAppWithLocalFixture(extraEnvironment: settingsEnvironment)
        let settingsPanel = settingsApp.descendants(matching: .any)["panel.settings"].firstMatch
        let settingsSaveButton = settingsApp.buttons["button.settings.save"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 8), "Missing forced landscape settings panel")
        XCTAssertTrue(settingsSaveButton.waitForExistence(timeout: 3), "Missing landscape settings Save button")
        XCTAssertTrue(
            settingsApp.frame.insetBy(dx: -1, dy: -1).contains(settingsPanel.frame),
            "Landscape settings panel escaped the phone viewport: panel=\(settingsPanel.frame) viewport=\(settingsApp.frame)"
        )
        XCTAssertTrue(
            settingsApp.frame.insetBy(dx: -1, dy: -1).contains(settingsSaveButton.frame),
            "Settings footer escaped the phone viewport: button=\(settingsSaveButton.frame) viewport=\(settingsApp.frame)"
        )
        let settingsScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        settingsScreenshot.name = "phone-landscape-settings-popup-budget"
        settingsScreenshot.lifetime = .keepAlways
        add(settingsScreenshot)
    }

    @MainActor
    func testFloatingKeyboardNavigationOverlayAppearsForSubtitleEditorEdit() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let backspaceButton = specialElement(app, id: "button.trackpad.special.backspace")
        let spaceButton = specialElement(app, id: "button.trackpad.special.space")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing main-transport previous button")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing main-transport next button")
        XCTAssertTrue(backspaceButton.waitForExistence(timeout: 8), "Missing edit-mode backspace button")
        XCTAssertTrue(spaceButton.waitForExistence(timeout: 8), "Missing edit-mode space button")
        XCTAssertTrue(cursorLeftButton.isEnabled, "Subtitle editor mode should enable the cursor-left button")
        XCTAssertTrue(cursorRightButton.isEnabled, "Subtitle editor mode should enable the cursor-right button")
        XCTAssertFalse(specialElement(app, id: "button.trackpad.special.previous").exists)
        XCTAssertFalse(specialElement(app, id: "button.trackpad.special.next").exists)
    }

    @MainActor
    func testSubtitleEditorKeyboardNavigationKeepsKeyboardVisibleAcrossRows() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing main-transport next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing main-transport previous button")
        XCTAssertTrue(cursorLeftButton.exists, "Missing edit-mode cursor-left button")
        XCTAssertTrue(cursorRightButton.exists, "Missing edit-mode cursor-right button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        let initialHideCount = keyboardHideCount(app)
        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Moving to the next subtitle row should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Moving to the next subtitle row must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Moving back to the previous subtitle row should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Moving back to the previous subtitle row must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Cursor-left special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Cursor-left special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        cursorRightButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Cursor-right special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Cursor-right special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext() throws {
        // ui358→359: drive the repository-owned deterministic fixture pair
        // (`no_audio_fallback_8s.mp4` + `subtitle_editor_scrollbar_long.srt`)
        // instead of the machine-local AI Subtitle Studio bench and the missing
        // `ipad_keyboard_burst_repro.srt`. Those host paths are absent on a clean
        // checkout, which silently collapses the app to a synthetic one-row state
        // so rapid next can only ever visit a single input (false product FAIL).
        // The long SRT has 20 numbered segments; the first four fall inside the
        // 8s video duration, enough to satisfy the rapid-next traversal contract.
        let benchVideoPath = repositoryFixturePath("no_audio_fallback_8s.mp4")
        let benchSrtPath = repositoryFixturePath("subtitle_editor_scrollbar_long.srt")
        XCTAssertTrue(
            FileManager.default.isReadableFile(atPath: benchVideoPath),
            "Missing repository fixture video at \(benchVideoPath)"
        )
        XCTAssertTrue(
            FileManager.default.isReadableFile(atPath: benchSrtPath),
            "Missing repository fixture SRT at \(benchSrtPath)"
        )
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: benchVideoPath,
            linkName: "ipad-edit-interaction-smoke.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "1",
                // ui358: the simulator's coalesced GCKeyboard / UIPress fallback
                // would otherwise suppress the software keyboard this contract
                // drives (hardware keyboard preference OFF is not enough).
                "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1",
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": benchSrtPath
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        // ui357: navigation moved off the edit-mode special widget (which now
        // owns only backspace / space / cursor-left / cursor-right) onto the main
        // playback transport, so this smoke drives `>>` (button.video.nextCut)
        // for rapid next and asserts the retired special-next button is absent.
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        let nextCutButton = app.buttons["button.video.nextCut"].firstMatch
        let endDiamondHandle = app.descendants(matching: .any)
            .matching(identifier: "handle.diamond.end")
            .firstMatch
        let endArrowHandle = app.descendants(matching: .any)
            .matching(identifier: "handle.subtitle_arrow.end")
            .firstMatch

        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode cursor-left button")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing edit-mode cursor-right button")
        XCTAssertTrue(nextCutButton.waitForExistence(timeout: 8), "Missing main-transport next (>>) button")
        XCTAssertFalse(
            specialElement(app, id: "button.trackpad.special.next").exists,
            "Edit-mode special widget must not expose the retired next button (navigation lives on the main transport)"
        )
        let endBoundaryHandle: XCUIElement
        if endDiamondHandle.waitForExistence(timeout: 3) {
            endBoundaryHandle = endDiamondHandle
        } else {
            XCTAssertTrue(endArrowHandle.waitForExistence(timeout: 5), "Missing edit-mode end boundary handle")
            endBoundaryHandle = endArrowHandle
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for timeline edit")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)

        tapSpecialElement(cursorLeftButton, failureMessage: "Missing cursor-left special button")
        tapSpecialElement(cursorRightButton, failureMessage: "Missing cursor-right special button")
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-interaction-smoke-after-cursor"
        )

        let handleOffsetX: CGFloat = endBoundaryHandle.frame.midX < app.frame.midX ? 36 : -36
        let handleStart = endBoundaryHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handleStart.press(
            forDuration: 0.12,
            thenDragTo: handleStart.withOffset(CGVector(dx: handleOffsetX, dy: 0))
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-interaction-smoke-after-diamond-drag"
        )

        var visitedTextInputIDs: Set<String> = [initialTextInputID]
        var reachedTerminalNext = false
        for _ in 0..<12 {
            let beforeID = activeTimelineTextInputIdentifier(app, timeout: 2)
            XCTAssertTrue(nextCutButton.exists, "Missing main-transport next during rapid next smoke")
            if !nextCutButton.isEnabled {
                reachedTerminalNext = true
                break
            }

            nextCutButton.coordinate(
                withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
            ).tap()
            // Space taps beyond the 0.13s boundary-jump throttle so each press
            // advances the editing target instead of being thinned out.
            RunLoop.current.run(until: Date().addingTimeInterval(0.22))

            XCTAssertTrue(
                app.keyboards.firstMatch.waitForExistence(timeout: 2),
                "Rapid next should keep keyboard visible: \(keyboardNavigationDebugSummary(app))"
            )
            XCTAssertEqual(
                keyboardHideCount(app),
                initialHideCount,
                "Rapid next must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
            )

            let afterID = activeTimelineTextInputIdentifier(app, timeout: 2)
            if afterID == beforeID {
                reachedTerminalNext = true
                break
            }
            visitedTextInputIDs.insert(afterID)
        }

        XCTAssertGreaterThanOrEqual(
            visitedTextInputIDs.count,
            3,
            "Rapid next should advance across multiple subtitle inputs: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertTrue(
            reachedTerminalNext || visitedTextInputIDs.count >= 4,
            "Rapid next should either reach the end guard or traverse most of the preloaded fixture: \(keyboardNavigationDebugSummary(app))"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-interaction-smoke-after-rapid-next"
        )
        attachKeyboardAuditSnapshot(app, name: "timeline-interaction-smoke-final")
    }

    @MainActor
    func testLandscapeEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing landscape edit-mode next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing landscape edit-mode previous button")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing landscape trackpad")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "landscape-edit-initial")

        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-next"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-previous"
        )

        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-trackpad-drag"
        )
    }

    @MainActor
    func testLandscapeEditModeKeyboardAuditKeepsKeyboardAfterRowNavigationThenGlobalCanvasScrub() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let globalCanvas = globalCanvasInteractionElement(app)

        XCTAssertTrue(app.buttons["button.video.nextCut"].firstMatch.waitForExistence(timeout: 8), "Missing landscape main-transport next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "landscape-global-scrub-initial")

        for _ in 0..<6 {
            let nextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(nextButton.waitForExistence(timeout: 2), "Missing next button during next burst")
            nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-next-burst"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-global-canvas-scrub"
        )
    }

    @MainActor
    func testLandscapeEditModeKeyboardAuditRowTapKeepsKeyboardVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextRow = app.descendants(matching: .any)["overlay.edit_mode.subtitle_row.next"].firstMatch

        XCTAssertTrue(nextRow.waitForExistence(timeout: 8), "Missing next edit-mode overlay row")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "landscape-row-tap-initial")

        nextRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-row-tap-after-next-row"
        )

        let updatedTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            updatedTextInputID,
            initialTextInputID,
            "Tapping a different edit-mode overlay row should move the active text input: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testLandscapeEditModeOverlayVirtualizesFocusedRowThenTapTransfersKeepingKeyboard() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let overlay = app.descendants(matching: .any)["overlay.edit_mode.subtitles"].firstMatch
        XCTAssertTrue(overlay.waitForExistence(timeout: 8), "Missing edit-mode subtitle overlay")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "scroll-virtualize-initial")

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing main-transport next button")
        for _ in 0..<6 {
            nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "overlay-virtualize-after-next-burst"
        )
        XCTAssertTrue(
            cursorLeftButton.waitForExistence(timeout: 4),
            "Edit-mode special widget must remain after virtualizing the focused row: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertFalse(
            app.textViews[initialTextInputID].exists,
            "The old focused editor should leave the bounded overlay window"
        )

        let rowToTap = app.descendants(matching: .any)["overlay.edit_mode.subtitle_row.next"].firstMatch
        XCTAssertTrue(rowToTap.waitForExistence(timeout: 5), "Missing next overlay row after navigation")
        rowToTap.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "overlay-virtualize-after-row-tap"
        )
        let transferredTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            transferredTextInputID,
            initialTextInputID,
            "Tapping another visible overlay row should move the active text input: \(keyboardNavigationDebugSummary(app))"
        )
        attachKeyboardAuditSnapshot(app, name: "scroll-virtualize-final")
    }

    @MainActor
    func testLandscapeEditModePlaybackStopRestoresCaretAndTouchWidgetNavigationKeepsEditing() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        // v360 device contract (log 20260718-163012, session F305DEC4): while a
        // subtitle edit session is live —
        //  1. PLAY keeps the edit session and the software keyboard (no
        //     normal_fallback, no blur-drop, no keyboard hide).
        //  2. STOP restores the caret on the row under the COMMITTED playhead
        //     frame (playback crossed a 2s row boundary, so the focused input
        //     must move off the starting row — never
        //     restore_cancelled_no_live_editing_session).
        //  3. A transport << / >> boundary jump keeps edit mode + keyboard and
        //     moves the focused text input to the target row (the settle arms a
        //     real focus acquisition; the caret no longer stays on the old row).
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1",
                "AISS_PRELOAD_VIDEO_PATH": repositoryFixturePath("no_audio_fallback_8s.mp4"),
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        XCTAssertTrue(
            establishSoftwareKeyboardForSubtitleEditing(
                app,
                step: "playback-stop-restore-entry"
            ),
            "Could not enter subtitle editing before the playback-stop proof"
        )
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 8), "Missing playback button")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "playback-stop-restore-initial")

        let initialFocusPublicationCount: Int
        if currentDiagnosticsRootURL != nil {
            initialFocusPublicationCount = (
                (try? currentDiagnosticsEntriesSnapshot(fileName: "input.jsonl")) ?? []
            ).filter {
                ($0["event"] as? String) == "input_editor_trace"
                    && ($0["action"] as? String) == "text_focus"
                    && [
                        "focus_state_reconciled_from_live_responder",
                        "focused_committed"
                    ].contains($0["phase"] as? String)
            }.count
        } else {
            initialFocusPublicationCount = 0
        }

        // Same-row PLAY/STOP is the responder-state regression: UIKit can keep
        // the original text view as first responder while playback marks the
        // canonical session keyboard-retained. Stop must restore both truths.
        // The keyboard covers the button's center in this layout, while its
        // upper edge remains visible and is the same transport action.
        let initialPlaybackToggleCount = playbackToggleEntries().count
        playPauseButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        let sameRowPlaybackToggleCount = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "playback-stop-restore-same-row-play"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        playPauseButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        let stoppedPlaybackToggleCount = waitForPlaybackToggle(
            after: sameRowPlaybackToggleCount,
            isPlaying: false,
            step: "playback-stop-restore-same-row-stop"
        )
        assertCurrentRunPublishedCaretFocus(
            after: initialFocusPublicationCount,
            step: "playback-stop-restore-same-row"
        )
        let focusedSameRowTextInput = app.textViews
            .matching(
                NSPredicate(
                    format: "(identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@) AND hasKeyboardFocus == true",
                    "field.subtitle_timeline_text.",
                    "field.subtitle_segment_text.",
                    "field.edit_mode_overlay_text."
                )
            )
            .firstMatch
        XCTAssertTrue(
            focusedSameRowTextInput.waitForExistence(timeout: 8),
            "Same-row stop must restore an active subtitle caret: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            focusedSameRowTextInput.identifier,
            initialTextInputID,
            "Same-row stop must reactivate the current subtitle instead of retargeting it"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "playback-stop-restore-same-row"
        )

        // 1. PLAY — the edit session and keyboard survive playback start.
        playPauseButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        let crossedRowPlaybackToggleCount = waitForPlaybackToggle(
            after: stoppedPlaybackToggleCount,
            isPlaying: true,
            step: "playback-stop-restore-cross-row-play"
        )
        XCTAssertTrue(
            app.keyboards.firstMatch.exists,
            "Playback start must keep the software keyboard visible"
        )
        XCTAssertTrue(
            cursorLeftButton.exists,
            "Playback start must keep the live edit session: \(keyboardNavigationDebugSummary(app))"
        )

        // Let playback cross the 2s row boundary so the stop frame sits in a
        // DIFFERENT row than the one editing started on.
        RunLoop.current.run(until: Date().addingTimeInterval(2.2))

        // 2. STOP — caret restores on the row under the committed stop frame.
        playPauseButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        _ = waitForPlaybackToggle(
            after: crossedRowPlaybackToggleCount,
            isPlaying: false,
            step: "playback-stop-restore-cross-row-stop"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "playback-stop-restore-stopped"
        )
        XCTAssertTrue(
            cursorLeftButton.waitForExistence(timeout: 4),
            "Playback stop must keep the live edit session: \(keyboardNavigationDebugSummary(app))"
        )
        let restoredTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertNotEqual(
            restoredTextInputID,
            initialTextInputID,
            "Stop must restore the caret on the row under the committed playhead, not the row playback started from: \(keyboardNavigationDebugSummary(app))"
        )
        attachKeyboardAuditSnapshot(app, name: "playback-stop-restore-restored")

        // 3. Transport boundary jump (>>) — edit mode + keyboard survive and the
        // focused text input follows the jump target.
        let nextCutButtons = app.descendants(matching: .any)
            .matching(identifier: "button.video.nextCut")
        let nextCutButton = nextCutButtons.firstMatch
        XCTAssertTrue(nextCutButton.waitForExistence(timeout: 8), "Missing video next-cut button")
        nextCutButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.9))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "playback-stop-restore-next-cut"
        )
        XCTAssertTrue(
            cursorLeftButton.waitForExistence(timeout: 4),
            "A transport boundary jump must keep the live edit session: \(keyboardNavigationDebugSummary(app))"
        )
        let navigatedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertNotEqual(
            navigatedTextInputID,
            restoredTextInputID,
            ">> must move the focused text input to the jump-target row instead of leaving the caret on the previous row: \(keyboardNavigationDebugSummary(app))"
        )
        attachKeyboardAuditSnapshot(app, name: "playback-stop-restore-final")

        // 4. Natural media completion must run the same canonical stop restore
        // without a second transport tap.
        let naturalEndStopCount = inputEditorTraceEntries(
            action: "playback_text_focus",
            phase: "playback_stopped_observed"
        ).count
        let naturalEndRestoreCount = inputEditorTraceEntries(
            action: "playback_text_focus",
            phase: "caret_restore_requested_after_playback"
        ).count
        let naturalEndFocusPublicationCount = inputEditorTraceEntries(
            action: "text_focus",
            phase: "focused_committed"
        ).count + inputEditorTraceEntries(
            action: "text_focus",
            phase: "focus_state_reconciled_from_live_responder"
        ).count
        let naturalEndPlaybackToggleCount = playbackToggleEntries().count
        playPauseButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        _ = waitForPlaybackToggle(
            after: naturalEndPlaybackToggleCount,
            isPlaying: true,
            step: "playback-stop-restore-natural-end-play"
        )
        _ = waitForInputEditorTrace(
            after: naturalEndStopCount,
            action: "playback_text_focus",
            phase: "playback_stopped_observed",
            timeout: 8,
            step: "playback-stop-restore-natural-end-stop"
        )
        _ = waitForInputEditorTrace(
            after: naturalEndRestoreCount,
            action: "playback_text_focus",
            phase: "caret_restore_requested_after_playback",
            timeout: 3,
            step: "playback-stop-restore-natural-end-caret"
        )
        assertCurrentRunPublishedCaretFocus(
            after: naturalEndFocusPublicationCount,
            step: "playback-stop-restore-natural-end"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "playback-stop-restore-natural-end"
        )
        XCTAssertTrue(
            app.textViews
                .matching(
                    NSPredicate(
                        format: "(identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@) AND hasKeyboardFocus == true",
                        "field.subtitle_timeline_text.",
                        "field.subtitle_segment_text.",
                        "field.edit_mode_overlay_text."
                    )
                )
                .firstMatch
                .waitForExistence(timeout: 8),
            "Natural playback end must restore an active subtitle caret"
        )
        attachKeyboardAuditSnapshot(app, name: "playback-stop-restore-natural-end-final")
    }

    @MainActor
    func testSubtitleEditorKeyboardHideDismissesEditMode() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        let hideButton = keyboardHideButton(app)
        XCTAssertTrue(hideButton.waitForExistence(timeout: 5), "Missing software keyboard hide button")

        hideButton.tap()

        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1.5), "Keyboard hide should dismiss the software keyboard")
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 0)
        waitForEditorDebugMetric(app, key: "route", equals: 0)
    }

    @MainActor
    func testSubtitleEditorReturnEndsTextInput() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        app.typeKey(.return, modifierFlags: [])

        XCTAssertTrue(
            cursorLeftButton.waitForExistence(timeout: 1.5),
            "Return must keep the subtitle editing session active"
        )
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 1.5),
            "Return must keep the software keyboard visible"
        )
    }

    @MainActor
    func testTimelineEditModeLandscapeKeyboardHideDismissesEditMode() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing landscape timeline edit widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for timeline edit")

        let hideButton = app.keyboards.firstMatch.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", "hide", "hide"))
            .firstMatch
        XCTAssertTrue(hideButton.waitForExistence(timeout: 5), "Missing software keyboard hide button in timeline edit")

        hideButton.tap()

        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1.5), "Timeline keyboard hide should dismiss the software keyboard")
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 0)
        waitForEditorDebugMetric(app, key: "route", equals: 0)
        XCTAssertTrue(previousButton.waitForExistence(timeout: 1.5), "Main transport should remain available after leaving edit mode")
    }

    @MainActor
    func testFloatingKeyboardNavigationOverlayShowsControlsForTimelineEdit() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline"
            ]
        )

        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let backspaceButton = specialElement(app, id: "button.trackpad.special.backspace")
        let spaceButton = specialElement(app, id: "button.trackpad.special.space")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing main-transport previous button")
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing main-transport next button")
        XCTAssertTrue(backspaceButton.waitForExistence(timeout: 8), "Missing timeline edit backspace button")
        XCTAssertTrue(spaceButton.waitForExistence(timeout: 8), "Missing timeline edit space button")
        XCTAssertTrue(cursorLeftButton.isEnabled, "Timeline mode should keep the cursor-left button active")
        XCTAssertTrue(cursorRightButton.isEnabled, "Timeline mode should keep the cursor-right button active")
        XCTAssertFalse(specialElement(app, id: "button.trackpad.special.previous").exists)
        XCTAssertFalse(specialElement(app, id: "button.trackpad.special.next").exists)
    }

    @MainActor
    func testTimelineEditModeLandscapePlacesControlsBelowGlobalSegments() throws {
        let landscapeKeyboardAccessoryHeight: CGFloat = 80
        let environment = [
            "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
            "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
            "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
        ]
        let app = launchAppWithLocalFixture(
            forceKeyboardLayout: true,
            maxPreloadSegments: "120",
            extraEnvironment: environment
        )

        let activeTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let activeTextInput = app.textViews[activeTextInputID]
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        let playbackTransport = app.descendants(matching: .any)["group.video.transport"]
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let touchpadFrame = app.descendants(matching: .any)["frame.landscape.touchpad"].firstMatch
        let timelineFrame = app.descendants(matching: .any)["frame.landscape.timeline_stack"].firstMatch
        let subtitleOverlay = app.descendants(matching: .any)["overlay.edit_mode.subtitles"].firstMatch
        let mainPlaybackFrame = app.descendants(matching: .any)["frame.landscape.main_playback"].firstMatch
        let videoPlayerFrame = app.descendants(matching: .any)["frame.landscape.video_player"].firstMatch
        let specialButtonsFrame = app.descendants(matching: .any)["frame.landscape.special_buttons"].firstMatch
        let zoomWidgetFrame = app.descendants(matching: .any)["frame.landscape.zoom_widget"].firstMatch
        let waveformProjection = timelineProjectionElement(
            app,
            identifier: "diagnostic.timeline_projection.waveform_panel"
        )
        let subtitleProjection = timelineProjectionElement(
            app,
            identifier: "diagnostic.timeline_projection.subtitle_frame_track"
        )
        let resizeHandle = app.descendants(matching: .any)["handle.video.bottom_left_resize"].firstMatch
        let legacyEditingHandle = app.descendants(matching: .any)["handle.editor_layout.editing_bottom_left"].firstMatch
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(activeTextInput.waitForExistence(timeout: 2), "Missing active timeline text input")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing zoom-in button for timeline surface-pan viewport audit")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing special cursor-left button for landscape video-rail audit")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing special cursor-right button for landscape video-rail audit")
        XCTAssertTrue(videoPlayerFrame.waitForExistence(timeout: 8), "Missing video player frame for landscape video-rail audit")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing global canvas for landscape video-rail audit")
        XCTAssertTrue(playbackTransport.waitForExistence(timeout: 8), "Missing playback transport for keyboard-edge audit")
        XCTAssertTrue(touchpadFrame.waitForExistence(timeout: 8), "Missing landscape touchpad frame")
        XCTAssertTrue(timelineFrame.exists, "Missing landscape timeline stack frame")
        XCTAssertTrue(subtitleOverlay.exists, "Missing landscape edit-mode subtitle overlay")
        XCTAssertTrue(mainPlaybackFrame.exists, "Missing landscape main playback frame")
        XCTAssertTrue(videoPlayerFrame.exists, "Missing landscape video player frame")
        XCTAssertTrue(specialButtonsFrame.exists, "Missing landscape special buttons frame")
        XCTAssertTrue(zoomWidgetFrame.exists, "Missing landscape zoom widget frame")
        XCTAssertTrue(resizeHandle.waitForExistence(timeout: 8), "Missing landscape edit mirrored bottom-right handle")
        XCTAssertFalse(legacyEditingHandle.exists, "Landscape edit mode should not keep the legacy editing handle alive")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 8), "Missing timeline software keyboard")
        attachKeyboardAuditSnapshot(app, name: "landscape-video-rail")

        assertFrameAlmostEqual(videoPlayerFrame.frame.minX, app.frame.minX, accuracy: 2, "Video player should be flush with the left screen edge")
        assertFrameAlmostEqual(timelineFrame.frame.minX, videoPlayerFrame.frame.maxX, accuracy: 2, "Ruler and waveform host should snap directly to the left video rail")
        assertFrameAlmostEqual(timelineFrame.frame.maxX, app.frame.maxX, accuracy: 2, "Timeline lanes should be flush with the right screen edge")
        assertFrameAlmostEqual(globalCanvas.frame.minX, timelineFrame.frame.minX, accuracy: 1, "Global canvas must share the canonical timeline leading edge")
        assertFrameAlmostEqual(globalCanvas.frame.width, timelineFrame.frame.width, accuracy: 1, "Global canvas must share the canonical timeline physical width")
        let waveformProjectionValues = timelineProjectionValues(waveformProjection)
        let subtitleProjectionValues = timelineProjectionValues(subtitleProjection)
        for key in ["viewport", "content", "offset", "playhead", "frame0", "frameCurrent"] {
            guard let waveformValue = waveformProjectionValues[key],
                  let subtitleValue = subtitleProjectionValues[key] else {
                XCTFail(
                    "Missing \(key) in lane projection diagnostics: waveform=\(waveformProjectionValues) subtitle=\(subtitleProjectionValues)"
                )
                continue
            }
            XCTAssertLessThanOrEqual(
                abs(waveformValue - subtitleValue),
                0.5,
                "Timeline lanes must share one frame-to-x projection for \(key): waveform=\(waveformValue) subtitle=\(subtitleValue)"
            )
        }
        assertFrameAlmostEqual(touchpadFrame.frame.minX, app.frame.minX, accuracy: 2, "Touchpad should begin at the screen leading edge")
        assertFrameAlmostEqual(touchpadFrame.frame.maxX, app.frame.maxX, accuracy: 2, "Touchpad should span behind the overlaid special-control rail")
        assertFrameAlmostEqual(globalCanvas.frame.maxX, timelineFrame.frame.maxX, accuracy: 2, "Global canvas should reach the right screen edge")
        assertFrameAlmostEqual(specialButtonsFrame.frame.maxX, app.frame.maxX, accuracy: 2, "Special controls should be flush with the right screen edge")
        assertFrameAlmostEqual(zoomWidgetFrame.frame.maxX, app.frame.maxX, accuracy: 2, "Zoom controls should be flush with the right screen edge")
        assertFrameAlmostEqual(specialButtonsFrame.frame.width, zoomWidgetFrame.frame.width, accuracy: 2, "Zoom and special control rail width should stay fixed together")
        XCTAssertLessThanOrEqual(
            timelineFrame.frame.maxY,
            touchpadFrame.frame.minY,
            "Timeline stack should remain entirely above the touchpad"
        )
        assertFrameAlmostEqual(zoomWidgetFrame.frame.minY, timelineFrame.frame.maxY, accuracy: 2, "Zoom frame should begin below the complete global-segment strip")
        assertFrameAlmostEqual(zoomWidgetFrame.frame.maxY, specialButtonsFrame.frame.minY, accuracy: 2, "Zoom frame should sit above the special frame")
        let keyboardAccessoryGap = keyboard.frame.minY - specialButtonsFrame.frame.maxY
        XCTAssertGreaterThanOrEqual(
            keyboardAccessoryGap,
            -2,
            "Special frame must not render behind the software keyboard"
        )
        XCTAssertLessThanOrEqual(
            keyboardAccessoryGap,
            landscapeKeyboardAccessoryHeight + 2,
            "Only the system keyboard accessory bar may remain below the special frame"
        )
        XCTAssertTrue(mainPlaybackFrame.frame.insetBy(dx: 1, dy: 1).intersects(touchpadFrame.frame.insetBy(dx: 1, dy: 1)), "Main playback may overlap the touchpad around the center origin")
        assertFrameAlmostEqual(mainPlaybackFrame.frame.midX, app.frame.midX, accuracy: 2, "Main playback frame should stay at the screen center")
        XCTAssertFalse(timelineFrame.frame.insetBy(dx: 1, dy: 1).intersects(videoPlayerFrame.frame.insetBy(dx: 1, dy: 1)), "Timeline and video frames must not overlap")
        XCTAssertFalse(timelineFrame.frame.insetBy(dx: 1, dy: 1).intersects(specialButtonsFrame.frame.insetBy(dx: 1, dy: 1)), "Special controls should begin below the complete timeline host")
        XCTAssertFalse(specialButtonsFrame.frame.insetBy(dx: 1, dy: 1).intersects(videoPlayerFrame.frame.insetBy(dx: 1, dy: 1)), "Special and video frames must not overlap")
        XCTAssertFalse(playbackTransport.frame.insetBy(dx: 1, dy: 1).intersects(videoPlayerFrame.frame.insetBy(dx: 1, dy: 1)), "Centered playback controls should not overlap the video frame")
        XCTAssertFalse(playbackTransport.frame.insetBy(dx: 1, dy: 1).intersects(specialButtonsFrame.frame.insetBy(dx: 1, dy: 1)), "Centered playback controls should not overlap the special frame")
        XCTAssertFalse(zoomWidgetFrame.frame.insetBy(dx: 1, dy: 1).intersects(videoPlayerFrame.frame.insetBy(dx: 1, dy: 1)), "Zoom and video frames must not overlap")
        XCTAssertTrue(zoomWidgetFrame.frame.contains(zoomInButton.frame), "Zoom button should stay inside the pink zoom frame: zoom=\(zoomInButton.frame) frame=\(zoomWidgetFrame.frame)")
        XCTAssertTrue(specialButtonsFrame.frame.contains(cursorLeftButton.frame), "Cursor-left button should stay inside the special frame")
        XCTAssertTrue(specialButtonsFrame.frame.contains(cursorRightButton.frame), "Cursor-right button should stay inside the special frame")
        XCTAssertLessThanOrEqual(
            videoPlayerFrame.frame.maxY,
            keyboard.frame.minY + 1,
            "Video player frame should stop at the keyboard edge without hiding behind it: videoFrame=\(videoPlayerFrame.frame) keyboardFrame=\(keyboard.frame)"
        )
        XCTAssertTrue(
            mainPlaybackFrame.frame.insetBy(dx: -2, dy: -2).contains(playbackTransport.frame),
            "Playback transport should stay inside the main playback frame within accessibility pixel tolerance: transport=\(playbackTransport.frame) frame=\(mainPlaybackFrame.frame)"
        )
        let playbackKeyboardAccessoryGap = keyboard.frame.minY - playbackTransport.frame.maxY
        XCTAssertGreaterThanOrEqual(
            playbackKeyboardAccessoryGap,
            -2,
            "Landscape timeline editing should keep the main playback widget above the software keyboard: transportFrame=\(playbackTransport.frame) keyboardFrame=\(keyboard.frame) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertLessThanOrEqual(
            playbackKeyboardAccessoryGap,
            landscapeKeyboardAccessoryHeight + 16,
            "Landscape timeline editing should pin the main playback widget to the keyboard accessory edge: transportFrame=\(playbackTransport.frame) keyboardFrame=\(keyboard.frame) | \(keyboardNavigationDebugSummary(app))"
        )

        let initialVideoMaxX = videoPlayerFrame.frame.maxX
        let initialVideoMinY = videoPlayerFrame.frame.minY
        let visibleVideoBottom = min(videoPlayerFrame.frame.maxY, keyboard.frame.minY)
        let expectedHandleCornerY = visibleVideoBottom
        XCTAssertLessThanOrEqual(
            resizeHandle.frame.minX,
            initialVideoMaxX,
            "Landscape edit resize handle touch frame should begin at or left of the video rail's lower-right corner: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPlayerFrame.frame) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertGreaterThanOrEqual(
            resizeHandle.frame.maxX,
            initialVideoMaxX,
            "Landscape edit resize handle touch frame should contain the video rail's right edge: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPlayerFrame.frame) beforeY=\(initialVideoMinY) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertLessThanOrEqual(
            resizeHandle.frame.minY,
            expectedHandleCornerY,
            "Landscape edit resize handle touch frame should begin above the keyboard-safe lower-right corner: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPlayerFrame.frame) keyboardFrame=\(keyboard.frame) | \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertGreaterThanOrEqual(
            resizeHandle.frame.maxY,
            expectedHandleCornerY,
            "Landscape edit resize handle touch frame should contain the keyboard-safe lower-right corner instead of floating away: handleFrame=\(resizeHandle.frame) videoFrame=\(videoPlayerFrame.frame) keyboardFrame=\(keyboard.frame) beforeY=\(initialVideoMinY) | \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testLHandleNormalActualDragAndNoStealProof() throws {
        let normalApp = launchAppWithLocalFixture(
            maxPreloadSegments: "80",
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )
        let normalHandle = normalApp.descendants(matching: .any)["handle.editor_layout.corner"].firstMatch
        XCTAssertTrue(normalHandle.waitForExistence(timeout: 8), "Missing normal L-handle")
        let waveformProjection = timelineProjectionElement(
            normalApp,
            identifier: "diagnostic.timeline_projection.waveform_panel"
        )
        let subtitleProjection = timelineProjectionElement(
            normalApp,
            identifier: "diagnostic.timeline_projection.subtitle_frame_track"
        )
        let normalHandleVisibleCornerX = normalHandle.frame.minX + 6
        assertFrameAlmostEqual(
            normalHandleVisibleCornerX,
            normalApp.frame.midX,
            accuracy: 1,
            "Normal mode ㄴ corner must be locked to the exact screen 50% X"
        )
        let waveformProjectionValues = timelineProjectionValues(waveformProjection)
        let subtitleProjectionValues = timelineProjectionValues(subtitleProjection)
        for key in ["viewport", "content", "offset", "playhead", "frame0", "frameCurrent"] {
            guard let waveformValue = waveformProjectionValues[key],
                  let subtitleValue = subtitleProjectionValues[key] else {
                XCTFail("Missing normal lane projection \(key): waveform=\(waveformProjectionValues) subtitle=\(subtitleProjectionValues)")
                continue
            }
            XCTAssertLessThanOrEqual(
                abs(waveformValue - subtitleValue),
                0.5,
                "Normal mode lanes must share one frame-to-x projection for \(key)"
            )
        }
        if let playheadX = waveformProjectionValues["playhead"] {
            assertFrameAlmostEqual(
                playheadX,
                normalApp.frame.midX,
                accuracy: 1,
                "Normal mode fixed playhead tail must share the exact screen 50% X"
            )
        }
        if usesPhysicalDeviceStagedFixture {
            // App-container diagnostics cannot be read back through the Mac-side
            // path used by simulator tests. On a physical iPad, prove ownership
            // by observing the actual frontmost handle move after the same drag.
            let beforeFrame = normalHandle.frame
            let start = normalApp.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(
                CGVector(dx: beforeFrame.minX + 9, dy: beforeFrame.minY + 22)
            )
            start.press(forDuration: 0.18, thenDragTo: start.withOffset(CGVector(dx: 42, dy: 28)))
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline,
                  abs(normalHandle.frame.minX - beforeFrame.minX)
                    + abs(normalHandle.frame.minY - beforeFrame.minY) <= 1 {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            XCTAssertGreaterThan(
                abs(normalHandle.frame.minX - beforeFrame.minX)
                    + abs(normalHandle.frame.minY - beforeFrame.minY),
                1,
                "Physical iPad L-handle drag must move the shared layout split"
            )
            return
        }
        try performLHandleCoordinateDragProof(
            app: normalApp,
            handle: normalHandle,
            mode: "normal",
            hitTarget: "corner",
            localProbePoints: [
                ("vertical_stroke", CGPoint(x: 9, y: 14)),
                ("horizontal_stroke", CGPoint(x: 22, y: 22)),
                ("corner", CGPoint(x: 9, y: 22))
            ],
            dragOffset: CGVector(dx: 42, dy: 28)
        )
        try assertLHandleNearbyNoSteal(app: normalApp, handle: normalHandle)
    }

    @MainActor
    func testLHandleLandscapeEditingActualDragAndNoStealProof() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )
        let activeTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        XCTAssertTrue(app.textViews[activeTextInputID].waitForExistence(timeout: 2), "Missing active timeline text input")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let editHandle = app.descendants(matching: .any)["handle.video.bottom_left_resize"].firstMatch
        XCTAssertTrue(editHandle.waitForExistence(timeout: 8), "Missing landscape edit mirrored bottom-right L-handle")
        if usesPhysicalDeviceStagedFixture {
            let beforeFrame = editHandle.frame
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(
                CGVector(dx: beforeFrame.minX + 48, dy: beforeFrame.minY + 48)
            )
            start.press(
                forDuration: 0.18,
                thenDragTo: start.withOffset(CGVector(dx: 42, dy: 0))
            )
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline,
                  abs(editHandle.frame.minX - beforeFrame.minX)
                    + abs(editHandle.frame.minY - beforeFrame.minY) <= 1 {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            let movedDistance = abs(editHandle.frame.minX - beforeFrame.minX)
                + abs(editHandle.frame.minY - beforeFrame.minY)
            XCTAssertGreaterThan(
                movedDistance,
                1,
                "Physical iPad landscape L-handle drag must move the shared layout split"
            )
            XCTAssertTrue(
                app.keyboards.firstMatch.exists,
                "Landscape L-handle drag must keep the software keyboard visible"
            )
            let attachment = XCTAttachment(
                string: "before=\(beforeFrame) after=\(editHandle.frame) moved=\(movedDistance)"
            )
            attachment.name = "physical-landscape-l-handle-frame-movement"
            attachment.lifetime = .keepAlways
            add(attachment)
            return
        }
        try performLHandleCoordinateDragProof(
            app: app,
            handle: editHandle,
            mode: "landscape_editing",
            hitTarget: "video_bottom_left_resize",
            localProbePoints: [
                ("center_hitbox", CGPoint(x: 48, y: 48)),
                ("corner", CGPoint(x: 24, y: 24)),
                ("vertical_stroke", CGPoint(x: 24, y: 8)),
                ("horizontal_stroke", CGPoint(x: 8, y: 24))
            ],
            dragOffset: CGVector(dx: 42, dy: 0)
        )
        try assertLHandleNearbyNoSteal(app: app, handle: editHandle)
    }

    @MainActor
    func testLandscapeTimelineSpecialNextRecentersActiveInputInTimelineFrame() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let timelineFrame = app.descendants(matching: .any)["frame.landscape.timeline_stack"].firstMatch
        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing landscape next button for recenter audit")
        XCTAssertTrue(timelineFrame.waitForExistence(timeout: 8), "Missing landscape timeline stack frame for recenter audit")

        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        var nextTextInputID = initialTextInputID
        for _ in 0..<3 {
            nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let deadline = Date().addingTimeInterval(1.2)
            while Date() < deadline {
                let candidate = activeTimelineTextInputIdentifier(app, timeout: 0.2)
                if candidate != initialTextInputID {
                    nextTextInputID = candidate
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            if nextTextInputID != initialTextInputID {
                break
            }
        }

        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Landscape main-transport next should move editing to a different subtitle before recentering: \(keyboardNavigationDebugSummary(app))"
        )

        let nextTextInput = app.textViews[nextTextInputID]
        XCTAssertTrue(nextTextInput.waitForExistence(timeout: 2), "Missing recentered active timeline text input")
        let nextIndex = Int(nextTextInputID.split(separator: ".").last ?? "") ?? -1
        let nextSegmentTile = try XCTUnwrap(
            preferredVisibleElement(
                app,
                identifier: "tile.subtitle_segment.\(nextIndex)",
                intersecting: timelineFrame.frame
            ),
            "Missing active subtitle tile for recenter audit"
        )
        assertFrameAlmostEqual(
            nextSegmentTile.frame.midX,
            timelineFrame.frame.midX,
            accuracy: 110,
            "Landscape main-transport next should keep the active subtitle near the timeline frame center: tileFrame=\(nextSegmentTile.frame) textFrame=\(nextTextInput.frame) timelineFrame=\(timelineFrame.frame) | \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPortraitTimelineEditModeUsesCurrentSpecialWidgetGeometryAndLogsLayout() throws {
        XCUIDevice.shared.orientation = .portrait
        let editingApp = launchAppWithLocalFixture(
            maxPreloadSegments: "20",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION": "1",
                "AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let editZoomIn = editingApp.descendants(matching: .any)["button.trackpad.zoom_in"]
        let editPrevious = specialElement(editingApp, id: "button.trackpad.special.backspace")
        let editNext = specialElement(editingApp, id: "button.trackpad.special.space")

        XCTAssertTrue(editZoomIn.waitForExistence(timeout: 8), "Missing edit portrait zoom-in button")
        XCTAssertTrue(editPrevious.waitForExistence(timeout: 8), "Missing edit portrait backspace button")
        XCTAssertTrue(editNext.waitForExistence(timeout: 8), "Missing edit portrait space button")
        XCTAssertFalse(specialElement(editingApp, id: "button.trackpad.special.previous").exists)
        XCTAssertFalse(specialElement(editingApp, id: "button.trackpad.special.next").exists)
        XCTAssertTrue(editingApp.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait software keyboard")

        let editZoomFrame = editZoomIn.frame
        let editPreviousFrame = editPrevious.frame
        let editNextFrame = editNext.frame
        let geometryMessage = "edit zoom=\(editZoomFrame) backspace=\(editPreviousFrame) space=\(editNextFrame) | \(keyboardNavigationDebugSummary(editingApp))"

        assertFrameAlmostEqual(editPreviousFrame.width, editNextFrame.width, accuracy: 3, geometryMessage)
        assertFrameAlmostEqual(editPreviousFrame.height, editNextFrame.height, accuracy: 3, geometryMessage)
        assertFrameAlmostEqual(editPreviousFrame.midY, editNextFrame.midY, accuracy: 2, geometryMessage)
        XCTAssertLessThanOrEqual(editPreviousFrame.maxX, editNextFrame.minX, geometryMessage)
        XCTAssertTrue(editingApp.frame.contains(editZoomFrame), geometryMessage)
        XCTAssertTrue(editingApp.frame.contains(editPreviousFrame), geometryMessage)
        XCTAssertTrue(editingApp.frame.contains(editNextFrame), geometryMessage)

        let layoutEntries = inputDiagnosticsEntries(timeout: 3).filter {
            ($0["event"] as? String) == "input_trackpad_control_layout"
                && ($0["layout_mode"] as? String) == "portrait_integrated"
        }
        guard let layoutEntry = layoutEntries.last else {
            XCTFail("Missing portrait integrated trackpad layout diagnostics: \(keyboardNavigationDebugSummary(editingApp))")
            return
        }
        XCTAssertEqual(layoutEntry["screen"] as? String, "editor")
        XCTAssertEqual(layoutEntry["screen_mode"] as? String, "editor_text_editing")
        XCTAssertEqual(layoutEntry["ui_mode"] as? String, "portrait_editing")
        XCTAssertEqual(layoutEntry["special_area_source"] as? String, "control_column")
        XCTAssertEqual(layoutEntry["uses_floating_text_navigation_widget"] as? Bool, false)
        XCTAssertEqual(layoutEntry["keeps_touch_widget_visible_during_editing"] as? Bool, true)
        XCTAssertEqual(layoutEntry["is_keyboard_visible_during_editing"] as? Bool, true)
        XCTAssertEqual(layoutEntry["input_kind"] as? String, "ui_layout")
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsKeyboardAfterNextBurstThenGlobalCanvasScrub() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let globalCanvas = globalCanvasInteractionElement(app)

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "timeline-global-scrub-initial")

        for _ in 0..<8 {
            let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline next burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-after-next-burst"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-after-global-canvas-scrub"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsNavigationContextAfterGlobalCanvasScrubThenNext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let globalCanvas = globalCanvasInteractionElement(app)

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-global-scrub-next-initial")

        for _ in 0..<5 {
            let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-next-after-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-next-after-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-global-scrub-next-after-burst"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-next-after-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-next-after-scrub"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-global-scrub-next-after-scrub"
        )
        let delayedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(delayedNextButton.waitForExistence(timeout: 2), "Missing next button after global canvas scrub")
        delayedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-next-after-scrub-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-next-after-scrub-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-global-scrub-next-after-scrub-next"
        )

        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            initialTextInputID,
            "Timeline next after global canvas scrub should resume inline text editing on a new segment: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsNavigationContextAfterBurstPauseAndExtraNext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let globalCanvas = globalCanvasInteractionElement(app)

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-burst-pause-initial")

        for _ in 0..<5 {
            let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-burst-pause-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-burst-pause-after-next-burst"
        )

        let burstTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            burstTextInputID,
            initialTextInputID,
            "Timeline next burst should advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )

        // Cover the keyboard-retention release window that showed up in stale iPad logs.
        Thread.sleep(forTimeInterval: 1.7)

        let delayedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(delayedNextButton.waitForExistence(timeout: 2), "Missing delayed next button")
        delayedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-burst-pause-after-delayed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-burst-pause-after-delayed-next"
        )

        let delayedTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            delayedTextInputID,
            burstTextInputID,
            "Timeline delayed next should preserve edit-navigation context and advance again: \(keyboardNavigationDebugSummary(app))"
        )

        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-burst-pause-after-global-canvas-scrub"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-burst-pause-after-global-canvas-scrub"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterVolumeSliderOverlayKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-volume-overlay-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-volume-overlay-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-volume-overlay-after-slider-drag"
        )

        let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button after volume slider drag")
        refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-volume-overlay-after-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-volume-overlay-after-next"
        )

        let nextTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Timeline next after volume slider overlay should still advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditImmediatelyAfterVolumeSliderOverlayKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-volume-overlay-immediate-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 0.5), "Missing next button immediately after volume slider drag")
        refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-volume-overlay-immediate-after-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-volume-overlay-immediate-after-next"
        )

        let nextTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Timeline next immediately after volume slider overlay should still advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditRapidNextBurstOnIpadDerivedFixture() throws {
        XCUIDevice.shared.orientation = .portrait
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "ipad-keyboard-burst-bench.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "20",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                // Keep the iPad-derived subtitle timing, but avoid both the Finder container
                // source that stalls fixture preload and the bench clip's sibling SRT.
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
            ]
        )

        let initialNextButton = app.buttons["button.video.nextCut"].firstMatch
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        XCTAssertTrue(initialNextButton.waitForExistence(timeout: 8), "Missing next button on iPad-derived burst fixture")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing zoom-in button on iPad-derived burst fixture")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing keyboard on iPad-derived burst fixture")

        for _ in 0..<3 {
            zoomInButton.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-ipad-derived-burst-initial")

        // Walk into the same early-segment zone as the connected-iPad trace
        // before issuing the rapid next burst.
        for _ in 0..<3 {
            tapSpecialElement(
                app.buttons["button.video.nextCut"].firstMatch,
                failureMessage: "Missing staged next button before rapid burst"
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }

        let preBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            preBurstTextInputID,
            initialTextInputID,
            "Staged next taps should advance into the iPad-derived early segment range: \(keyboardNavigationDebugSummary(app))"
        )

        for _ in 0..<3 {
            let burstNextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(burstNextButton.waitForExistence(timeout: 1.5), "Missing rapid-burst next button")
            burstNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-after-rapid-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-after-rapid-next-burst"
        )
        let postBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            postBurstTextInputID,
            preBurstTextInputID,
            "Rapid next burst on the iPad-derived fixture should keep advancing the inline editor instead of dropping keyboard state: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditIpadDerivedBurstThenDelayedGlobalCanvasScrub() throws {
        XCUIDevice.shared.orientation = .portrait
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "ipad-keyboard-burst-bench-scrub.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "20",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                // Keep the connected-iPad timing shape while using the fast local
                // bench clip symlink to avoid Finder-container preload stalls.
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        let globalCanvas = globalCanvasInteractionElement(app)

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing next button on iPad-derived scrub fixture")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 8), "Missing zoom-in button on iPad-derived scrub fixture")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider on iPad-derived scrub fixture")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing global canvas on iPad-derived scrub fixture")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing keyboard on iPad-derived scrub fixture")

        for _ in 0..<3 {
            zoomInButton.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-ipad-derived-burst-scrub-initial")

        for _ in 0..<3 {
            tapSpecialElement(
                app.buttons["button.video.nextCut"].firstMatch,
                failureMessage: "Missing staged next button before iPad-derived scrub burst"
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }

        let preBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            preBurstTextInputID,
            initialTextInputID,
            "Staged next taps should advance into the iPad-derived early segment zone before scrub: \(keyboardNavigationDebugSummary(app))"
        )

        for _ in 0..<3 {
            let burstNextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(burstNextButton.waitForExistence(timeout: 1.5), "Missing rapid-burst next button before iPad-derived scrub")
            burstNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-next-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-ipad-derived-burst-scrub-after-next-burst"
        )
        let postBurstTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            postBurstTextInputID,
            preBurstTextInputID,
            "Rapid next burst should keep advancing the inline editor before the delayed scrub path: \(keyboardNavigationDebugSummary(app))"
        )

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-slider-drag"
        )

        let preScrubFrame = globalCanvasPlayheadFrame(app)
        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        let postScrubFrame = globalCanvasPlayheadFrame(app)
        XCTAssertNotEqual(
            postScrubFrame,
            preScrubFrame,
            "The iPad-derived delayed scrub path should move the global-canvas playhead: \(globalCanvasDebugValue(app)) | \(keyboardNavigationDebugSummary(app))"
        )

        RunLoop.current.run(until: Date().addingTimeInterval(1.8))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-delayed-scrub-settle"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-delayed-scrub-settle"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-ipad-derived-burst-scrub-after-delayed-scrub-settle"
        )
        let resumedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(resumedNextButton.waitForExistence(timeout: 2), "Missing next button after iPad-derived delayed scrub settle")
        resumedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-ipad-derived-burst-scrub-after-resumed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-ipad-derived-burst-scrub-after-resumed-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-ipad-derived-burst-scrub-after-resumed-next"
        )
        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            postBurstTextInputID,
            "The iPad-derived delayed scrub path should preserve the edit session and advance to a new segment after next: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterNextBurstVolumeOverlayAndDelayedGlobalCanvasScrub() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        let globalCanvas = globalCanvasInteractionElement(app)

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing timeline global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-next-volume-scrub-initial")

        for _ in 0..<3 {
            let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline next burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-next-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-scrub-after-next-burst"
        )

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-slider-drag"
        )

        let preScrubFrame = globalCanvasPlayheadFrame(app)
        let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.50))
        let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.50))
        scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)

        let postScrubFrame = globalCanvasPlayheadFrame(app)
        XCTAssertNotEqual(
            postScrubFrame,
            preScrubFrame,
            "Combined repro scrub should move the global-canvas playhead: \(globalCanvasDebugValue(app)) | \(keyboardNavigationDebugSummary(app))"
        )

        // Hold past the original connected-iPad regression window so retention
        // is verified after delayed settling as well as immediately on release.
        RunLoop.current.run(until: Date().addingTimeInterval(1.8))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-delayed-scrub-settle"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-delayed-scrub-settle"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-scrub-after-delayed-scrub-settle"
        )
        let resumedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(resumedNextButton.waitForExistence(timeout: 2), "Missing next button after delayed scrub settle")
        resumedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-scrub-after-resumed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-scrub-after-resumed-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-scrub-after-resumed-next"
        )
        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            initialTextInputID,
            "Timeline next after the combined volume-overlay and delayed scrub path should preserve the edit session and advance to a new segment: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterNextBurstVolumeOverlayAndDelayedTrackpadScrub() throws {
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "120",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "AISS_PRELOAD_VIDEO_PATH": longReproVideoPath,
                "AISS_PRELOAD_SRT_PATH": longReproSrtPath
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider during timeline edit")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing timeline trackpad")
        let timeLabel = waitForPlayheadTimeLabel(
            app,
            timeout: 8,
            step: "trackpad-scrub-repro"
        )
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        attachKeyboardAuditSnapshot(app, name: "timeline-next-volume-trackpad-initial")

        for _ in 0..<3 {
            let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
            XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button during timeline next burst")
            refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-next-burst"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-next-burst"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-trackpad-after-next-burst"
        )

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-slider-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-slider-drag"
        )

        let startTimeValue = timeLabel.label
        // In landscape editing, the leftmost 460 pt hosts the live subtitle
        // text rows and the far-right edge hosts the control column. Keep the
        // synthetic drag inside the uncovered trackpad lane so XCTest reaches
        // the UIKit touch surface instead of either overlay.
        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)

        let movedPredicate = NSPredicate(format: "label != %@", startTimeValue)
        expectation(for: movedPredicate, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)

        RunLoop.current.run(until: Date().addingTimeInterval(1.8))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-delayed-trackpad-settle"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-delayed-trackpad-settle"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-trackpad-after-delayed-trackpad-settle"
        )
        let resumedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(resumedNextButton.waitForExistence(timeout: 2), "Missing next button after delayed trackpad settle")
        resumedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-next-volume-trackpad-after-resumed-next"
        )
        let resumedTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            resumedTextInputID,
            initialTextInputID,
            "Timeline next after the combined volume-overlay and delayed trackpad scrub path should preserve the edit session and advance to a new segment: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditAfterAutosaveDebounceKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath,
                "AISS_FORCE_SUBTITLE_AUTOSAVE_DEBOUNCE_INTERVAL": "1.0"
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing timeline edit next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let activeTimelineTextInput = app.textViews[initialTextInputID]
        XCTAssertTrue(activeTimelineTextInput.waitForExistence(timeout: 2), "Missing active timeline text input")
        attachKeyboardAuditSnapshot(app, name: "timeline-autosave-debounce-initial")

        app.typeText(" a")
        RunLoop.current.run(until: Date().addingTimeInterval(1.4))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-autosave-debounce-after-typing"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-autosave-debounce-after-typing"
        )

        let refreshedNextButton = app.buttons["button.video.nextCut"].firstMatch
        XCTAssertTrue(refreshedNextButton.waitForExistence(timeout: 2), "Missing next button after autosave debounce")
        refreshedNextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-autosave-debounce-after-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-autosave-debounce-after-next"
        )

        let nextTextInputID = activeTimelineTextInputIdentifier(app)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Timeline next after autosave debounce should still advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditTextTapKeepsNavigationContext() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let activeTimelineTextInput = app.textViews[initialTextInputID]
        XCTAssertTrue(activeTimelineTextInput.waitForExistence(timeout: 2), "Missing active timeline text input")
        let initialGlobalCanvasFrame = globalCanvasPlayheadFrame(app)
        XCTAssertNotNil(initialGlobalCanvasFrame, "Initial global-canvas frame should be readable")
        attachKeyboardAuditSnapshot(app, name: "timeline-text-tap-initial")

        activeTimelineTextInput.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-text-tap-after-tap"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-text-tap-after-tap"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-text-tap-after-tap"
        )
        XCTAssertEqual(
            globalCanvasPlayheadFrame(app),
            initialGlobalCanvasFrame,
            "Timeline text tap should not be rerouted into global-canvas scrub: \(globalCanvasDebugValue(app)) | \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditKeepsKeyboardAfterSliderTouchThenSameTimelineFieldTap() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(slider.waitForExistence(timeout: 8), "Missing video-panel volume slider")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)

        let initialHideCount = keyboardHideCount(app)
        let activeTimelineTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        let sameSegmentTimelineTextInput = app.textViews[activeTimelineTextInputID]
        XCTAssertTrue(
            sameSegmentTimelineTextInput.waitForExistence(timeout: 4),
            "Missing same-segment timeline text input for \(activeTimelineTextInputID)"
        )
        attachKeyboardAuditSnapshot(app, name: "timeline-same-segment-preserve-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-same-segment-preserve-after-slider"
        )
        assertCurrentRunDiagnosticsRecordKeyboardPreservingTouch(
            step: "timeline-same-segment-preserve-after-slider"
        )

        sameSegmentTimelineTextInput.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-same-segment-preserve-after-same-timeline-field-tap"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-same-segment-preserve-after-same-timeline-field-tap"
        )
    }

    @MainActor
    func testTimelineEditModeKeyboardAuditSyntheticSameSegmentBlurAfterSliderTouchPreservesRefocus() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_SYNTHETIC_TIMELINE_SAME_SEGMENT_BLUR": "1",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]

        XCTAssertTrue(slider.waitForExistence(timeout: 8), "Missing video-panel volume slider")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "timeline-synthetic-same-segment-blur-initial")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
        assertCurrentRunDiagnosticsRecordKeyboardPreservingTouch(
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
        assertCurrentRunDiagnosticsPreserveSameSegmentBlur(
            step: "timeline-synthetic-same-segment-blur-after-slider"
        )
    }

    @MainActor
    func testPortraitEditorAutomationIdentifiersExist() throws {
        XCUIDevice.shared.orientation = .portrait
        let launchEnvironment = ["AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION": "1"]
        let app = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedTrackpadFixture(extraEnvironment: launchEnvironment)
            : launchAppWithLocalFixture(extraEnvironment: launchEnvironment)

        let editorScreen = app.descendants(matching: .any)["screen.editor"].firstMatch
        let globalCanvas = globalCanvasInteractionElement(app)
        XCTAssertTrue(
            editorScreen.waitForExistence(timeout: 8) || globalCanvas.waitForExistence(timeout: 2),
            "Missing portrait editor surface"
        )
        let fileButton = app.descendants(matching: .any)["button.openFiles"].firstMatch
        XCTAssertTrue(fileButton.waitForExistence(timeout: 5), "Missing Open File button in portrait")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.previous").waitForExistence(timeout: 5), "Missing portrait special previous button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.next").exists, "Missing portrait special next button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.playback").exists, "Missing portrait playback button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.repeat").exists, "Missing portrait repeat button")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal mode should not auto-open the keyboard")

        let openedPhoneFileMenu = !app.descendants(matching: .any)["button.openVideo"].firstMatch.exists
        if openedPhoneFileMenu {
            fileButton.press(forDuration: 1.0)
        }
        for (identifier, label) in [
            ("button.openVideo", "Video"),
            ("button.save", "Save"),
            ("button.style", "Caption"),
            ("button.settings", "Settings"),
            ("button.help", "Help"),
            ("button.exit", "Exit")
        ] {
            XCTAssertTrue(
                app.descendants(matching: .any)[identifier].firstMatch.waitForExistence(timeout: 5),
                "Missing \(label) button in portrait"
            )
        }
        let fileMenuScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        fileMenuScreenshot.name = "phone-file-menu-accessibility"
        fileMenuScreenshot.lifetime = .keepAlways
        add(fileMenuScreenshot)
    }

    @MainActor
    func testPortraitSubtitleEditorSpecialButtonsKeepKeyboardVisibleAcrossRows() throws {
        XCUIDevice.shared.orientation = .portrait
        let launchEnvironment = [
            "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
            "AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION": "1"
        ]
        let app = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedTouchKeyboardFixture(extraEnvironment: launchEnvironment)
            : launchAppWithLocalFixture(extraEnvironment: launchEnvironment)

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait main-transport next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing portrait main-transport previous button")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing portrait cursor-left button")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing portrait cursor-right button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for portrait subtitle editor edit")

        let initialHideCount = keyboardHideCount(app)
        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait next-row navigation should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait next-row navigation must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait previous-row navigation should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait previous-row navigation must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait cursor-left special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait cursor-left special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        cursorRightButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait cursor-right special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait cursor-right special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
        let keyboardSummary = XCTAttachment(
            string: [
                "initial_hide_count=\(initialHideCount)",
                "final_hide_count=\(keyboardHideCount(app))",
                "diagnostics=\(keyboardNavigationDebugSummary(app))"
            ].joined(separator: "\n")
        )
        keyboardSummary.name = "phone-cursor-keyboard-retention-summary"
        keyboardSummary.lifetime = .keepAlways
        add(keyboardSummary)
        let keyboardScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        keyboardScreenshot.name = "phone-cursor-keyboard-retention"
        keyboardScreenshot.lifetime = .keepAlways
        add(keyboardScreenshot)
    }

    @MainActor
    func testPortraitEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        let previousButton = app.buttons["button.video.prevCut"].firstMatch
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait edit-mode next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing portrait edit-mode previous button")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing portrait trackpad")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "portrait-edit-initial")

        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-next"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-previous"
        )

        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-trackpad-drag"
        )
    }

    @MainActor
    func testPortraitTimelineEditModeSpecialNextAdvancesInlineEditorAtTriangleScale() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let nextButton = app.buttons["button.video.nextCut"].firstMatch

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait timeline next button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")

        let initialHideCount = keyboardHideCount(app)
        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 8)
        waitForEditorDebugMetric(app, key: "activeReg", equals: 1)
        waitForEditorDebugMetric(app, key: "focusedReg", equals: 1)
        attachKeyboardAuditSnapshot(app, name: "portrait-timeline-next-initial")

        tapSpecialElement(
            nextButton,
                failureMessage: "Missing portrait timeline next button at triangle edit scale"
        )

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-timeline-after-single-next"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "portrait-timeline-after-single-next"
        )
        let nextTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            nextTextInputID,
            initialTextInputID,
            "Portrait timeline next at triangle edit scale should advance the active inline editor: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPadTopActionRailPlacesSubtitleAndVideoControlsAboveContent() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        addUIInterruptionMonitor(withDescription: "top-rail-photos-access") { element in
            for label in ["Allow Access to All Photos", "전체 접근 허용"] {
                let button = element.buttons[label]
                if button.exists && button.isHittable {
                    button.tap()
                    return true
                }
            }
            return false
        }
        let app = launchAppWithLocalFixture()
        // UI interruption monitors run on the next app interaction.
        app.tap()

        let speakerFilter = app.buttons["menu.subtitle_editor.speaker_filter"]
        let subtitleSearch = app.buttons["button.subtitle_editor.search"]
        let subtitleClose = app.buttons["button.subtitle_editor.close_subtitles"]
        let firstSubtitleRow = app.otherElements["row.subtitle_segment.1"].firstMatch
        let canvasSettings = app.buttons["button.video.canvas_settings"]
        let canvasAdjust = app.buttons["button.video.canvas_adjust"]
        let videoInfo = app.descendants(matching: .any)["button.video.info"]
        let videoClose = app.buttons["button.video.close"]

        XCTAssertTrue(speakerFilter.waitForExistence(timeout: 10), "Missing speaker filter action")
        XCTAssertTrue(subtitleSearch.waitForExistence(timeout: 10), "Missing subtitle search action")
        XCTAssertTrue(subtitleClose.waitForExistence(timeout: 10), "Missing subtitle close action")
        XCTAssertTrue(firstSubtitleRow.waitForExistence(timeout: 10), "Missing first subtitle row")
        XCTAssertTrue(canvasSettings.waitForExistence(timeout: 10), "Missing Canvas action")
        XCTAssertTrue(canvasAdjust.waitForExistence(timeout: 10), "Missing Adjust action")
        XCTAssertTrue(videoInfo.waitForExistence(timeout: 10), "Missing video source action")
        XCTAssertTrue(videoClose.waitForExistence(timeout: 10), "Missing video close action")

        XCTAssertTrue(subtitleSearch.isHittable, "Subtitle search must stay hittable in the top rail")
        XCTAssertTrue(subtitleClose.isHittable, "Subtitle close must stay hittable in the top rail")
        XCTAssertTrue(canvasSettings.isHittable, "Canvas menu must stay hittable in the top rail")
        XCTAssertTrue(canvasAdjust.isHittable, "Canvas Adjust must stay hittable in the top rail")
        XCTAssertTrue(videoInfo.isHittable, "Video source menu must stay hittable in the top rail")
        XCTAssertTrue(videoClose.isHittable, "Video close must stay hittable in the top rail")

        // The 28pt accessibility hit regions intentionally extend beyond the
        // 22pt visible chrome. Compare their centers with the content row so
        // this assertion measures rail placement instead of invisible padding.
        XCTAssertLessThan(
            subtitleSearch.frame.midY,
            firstSubtitleRow.frame.midY,
            "Subtitle search center must stay above the first subtitle row"
        )
        XCTAssertLessThan(
            subtitleClose.frame.midY,
            firstSubtitleRow.frame.midY,
            "Subtitle close center must stay above the first subtitle row"
        )
        XCTAssertLessThan(
            subtitleSearch.frame.maxX,
            subtitleClose.frame.minX,
            "Subtitle top rail order must be search then close"
        )
        let referenceMidY = speakerFilter.frame.midY
        for (name, element) in [
            ("subtitle search", subtitleSearch),
            ("subtitle close", subtitleClose),
            ("Canvas", canvasSettings),
            ("Adjust", canvasAdjust),
            ("video source", videoInfo),
            ("video close", videoClose)
        ] {
            XCTAssertLessThanOrEqual(
                abs(element.frame.midY - referenceMidY),
                1,
                "\(name) must share the speaker-filter pill's vertical center"
            )
        }
        XCTAssertLessThanOrEqual(
            abs(canvasSettings.frame.height - speakerFilter.frame.height),
            1,
            "Canvas and speaker-filter pills must share one visual height"
        )
        // Adjust keeps a 44pt expanded accessibility target; its 22pt visible
        // height is pinned by VideoPlayerPanelViewportPolicyTests.
    }

    @MainActor
    func testReadOnlySubtitleEditorRowSelectionKeepsPlaybackSynchronized() throws {
        XCUIDevice.shared.orientation = .portrait
        let readOnlyZoomVideoPath = try makeRepeatedReadOnlyZoomVideoFixture()
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": readOnlyZoomVideoPath,
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let fitTimelineButton = app.descendants(matching: .any)["button.trackpad.fit_timeline"]
        let subtitleEditorPanel = app.descendants(matching: .any)["panel.subtitle_editor"]
        let secondSubtitleEditorRow = app.otherElements["row.subtitle_segment.2"].firstMatch
        let videoTimeLabel = waitForPlayheadTimeLabel(
            app,
            timeout: 15,
            step: "read-only-subtitle-row-selection"
        )

        XCTAssertTrue(fitTimelineButton.waitForExistence(timeout: 8), "Missing portrait fit-timeline button")
        XCTAssertTrue(subtitleEditorPanel.waitForExistence(timeout: 8), "Missing subtitle-editor panel")
        XCTAssertTrue(secondSubtitleEditorRow.waitForExistence(timeout: 8), "Missing second subtitle-editor row")
        fitTimelineButton.tap()
        let readOnly = NSPredicate(format: "value CONTAINS %@", "Read only")
        expectation(for: readOnly, evaluatedWith: subtitleEditorPanel)
        waitForExpectations(timeout: 5)

        secondSubtitleEditorRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let selected = NSPredicate(format: "value CONTAINS %@", "active")
        expectation(for: selected, evaluatedWith: secondSubtitleEditorRow)
        let syncedFrame = NSPredicate(format: "label CONTAINS %@", "00:02")
        expectation(for: syncedFrame, evaluatedWith: videoTimeLabel)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(
            app.keyboards.firstMatch.exists,
            "Read-only subtitle selection must not enter text editing"
        )
    }

    @MainActor
    func testPortraitTimelineEditingPreservesActiveSessionBelowTriangleScale() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        let oneFrameScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        let fitTimelineButton = app.descendants(matching: .any)["button.trackpad.fit_timeline"]
        let subtitleTrack = app.descendants(matching: .any)["panel.subtitle_track"]

        XCTAssertTrue(oneFrameScaleButton.waitForExistence(timeout: 8), "Missing portrait one-frame-scale button")
        XCTAssertTrue(fitTimelineButton.waitForExistence(timeout: 8), "Missing portrait fit-timeline button")
        XCTAssertTrue(subtitleTrack.waitForExistence(timeout: 8), "Missing portrait subtitle track")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait timeline software keyboard")
        let readOnly = NSPredicate(format: "value CONTAINS %@", "Read only")
        expectation(for: readOnly, evaluatedWith: subtitleTrack)
        waitForExpectations(timeout: 5)

        oneFrameScaleButton.tap()
        let editable = NSPredicate(format: "value CONTAINS %@", "Editing enabled")
        expectation(for: editable, evaluatedWith: subtitleTrack)
        waitForExpectations(timeout: 5)

        fitTimelineButton.tap()
        expectation(for: readOnly, evaluatedWith: subtitleTrack)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Zoom changes must preserve the active text-editing session")
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)
    }

    @MainActor
    func testVideoWidgetTapKeepsSubtitleEditorKeyboardVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle-editor edit")
        // Wait for AVPlayer to be ready before tapping; without this, togglePlayback() may
        // return early (player == nil) and waitForPlaybackToggle would time out (F4 risk).
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "video_loaded",
            timeout: 15
        ) {
            ($0["is_player_ready"] as? Bool) == true
        }
        let videoPanelFrame = app.descendants(matching: .any)["frame.landscape.video_player"]
        XCTAssertTrue(videoPanelFrame.waitForExistence(timeout: 8), "Missing video player frame")
        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 8), "Missing footer play button")
        let initialHideCount = keyboardHideCount(app)
        let initialPlaybackToggleCount = playbackToggleEntries().count

        videoPanelFrame.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        let playbackToggleCountAfterPlayTap = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "landscape-after-video-widget-play-tap frame=\(videoPanelFrame.frame)"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-video-widget-play-tap"
        )
        XCTAssertTrue(playPauseButton.exists, "The play button should remain available")

        let hideCountAfterPlayTap = keyboardHideCount(app)
        videoPanelFrame.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlayTap,
            isPlaying: false,
            step: "landscape-after-video-widget-pause-tap"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: hideCountAfterPlayTap,
            step: "landscape-after-video-widget-pause-tap"
        )
    }

    @MainActor
    func testTimelineInlineEditPlaybackKeepsLiveTextInputOwnerStableAcrossBoundaries() throws {
        let isolatedVideoPath = isolatedFixtureVideoPath(
            sourcePath: ipadBurstReproBenchVideoPath,
            linkName: "ipad-edit-playback-focus-owner.mp4"
        )
        let app = launchAppWithLocalFixture(
            maxPreloadSegments: "8",
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": isolatedVideoPath,
                "AISS_PRELOAD_SRT_PATH": ipadBurstReproSrtPath
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing timeline software keyboard")
        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "nle_multisource_player_ready",
            timeout: 15
        ) {
            ($0["status"] as? String) == "ready"
                && ($0["is_player_ready"] as? Bool) == true
        }
        let videoPanelFrame = app.descendants(matching: .any)["frame.landscape.video_player"]
        XCTAssertTrue(videoPanelFrame.waitForExistence(timeout: 8), "Missing video player frame")
        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 8), "Missing footer play button")

        let initialHideCount = keyboardHideCount(app)
        _ = activeTimelineTextInputIdentifier(app, timeout: 8)
        let initialPlaybackToggleCount = playbackToggleEntries().count

        playPauseButton.tap()
        let playbackToggleCountAfterPlayTap = waitForPlaybackToggle(
            after: initialPlaybackToggleCount,
            isPlaying: true,
            step: "timeline-inline-playback-focus-owner-play"
        )

        RunLoop.current.run(until: Date().addingTimeInterval(4.2))

        // Playback deliberately hides the caret and hands first-responder
        // ownership to the retention field. The editing session and routing
        // remain live; the caret returns to the committed playhead row on stop.
        waitForEditorDebugMetric(app, key: "editingSession", equals: 1)
        waitForEditorDebugMetric(app, key: "editingTimeline", equals: 1)
        waitForEditorDebugMetric(app, key: "route", equals: 1)
        waitForEditorDebugMetric(app, key: "retain", equals: 1)
        waitForEditorDebugMetric(app, key: "retentionResponder", equals: 1)
        waitForEditorDebugMetric(app, key: "activeReg", equals: 0)
        waitForEditorDebugMetric(app, key: "textResponder", equals: 0)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-inline-playback-focus-owner-after-boundaries"
        )

        playPauseButton.tap()
        _ = waitForPlaybackToggle(
            after: playbackToggleCountAfterPlayTap,
            isPlaying: false,
            step: "timeline-inline-playback-focus-owner-pause"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-inline-playback-focus-owner-after-pause"
        )

        let postPauseTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        let nextButton = app.buttons["button.video.nextCut"].firstMatch
        tapSpecialElement(nextButton, failureMessage: "Missing next button after timeline playback focus-owner pause")
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-inline-playback-focus-owner-after-pause-next"
        )
        let afterNextTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        XCTAssertNotEqual(
            afterNextTextInputID,
            postPauseTextInputID,
            "After pausing playback, next-row navigation should retarget exactly once and move to the next live text input: \(keyboardNavigationDebugSummary(app))"
        )
    }

    /*
    @MainActor
    func testVoiceBoundaryPanelCreatesTemporarySegment() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_INPUT_PANEL": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        XCTAssertTrue(app.buttons[voiceMarkStartTitle].waitForExistence(timeout: 8), "Missing Mark Start button")
        XCTAssertTrue(app.descendants(matching: .any)["label.voice_input.current"].waitForExistence(timeout: 5), "Missing Voice current label")
    }
    */

    @MainActor
    func testVoiceSpeechPanelAppliesMockTranscriptToPlaceholder() throws {
        let transcript = "Mock voice line"
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VOICE_INPUT_PLACEHOLDER": "1",
                "AISS_FORCE_VOICE_SPEECH_PANEL": "1",
                "AISS_MOCK_VOICE_INPUT_TRANSCRIPT": transcript,
                "AISS_PRODUCT_SURFACE": "beta"
            ]
        )

        let recordButton = app.descendants(matching: .any)["button.trackpad.special.record"].firstMatch
        XCTAssertTrue(recordButton.waitForExistence(timeout: 8), "Missing Special Record button")
        recordButton.tap()

        let transcriptPredicate = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            transcript,
            transcript
        )
        let transcriptText = app.descendants(matching: .any).matching(transcriptPredicate).firstMatch
        XCTAssertTrue(transcriptText.waitForExistence(timeout: 5), "Mock transcript was not applied")
    }

    /*
    @MainActor
    func testVoiceLiveVADPanelAppliesMockDetectedSegments() throws {
        let firstLine = "First live voice line"
        let secondLine = "Second live voice line"
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_INPUT_PANEL": "1",
                "AISS_MOCK_VOICE_LIVE_VAD_SEGMENTS": "2.2-3.0:\(firstLine)|3.4-4.2:\(secondLine)",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let boundaryLiveVADButton = app.buttons[voiceLiveVADTitle]
        XCTAssertTrue(boundaryLiveVADButton.waitForExistence(timeout: 8), "Missing Live VAD button in Voice panel")
        boundaryLiveVADButton.tap()

        XCTAssertTrue(app.buttons["button.voice_input.start_live_vad"].waitForExistence(timeout: 5), "Missing live VAD start button")

        app.buttons["button.voice_input.start_live_vad"].tap()
        XCTAssertTrue(app.buttons["button.voice_input.stop_live_vad"].waitForExistence(timeout: 5), "Missing live VAD stop button")
        app.buttons["button.voice_input.stop_live_vad"].tap()

        let firstLinePredicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", firstLine, firstLine)
        let firstLineElement = app.descendants(matching: .any).matching(firstLinePredicate).firstMatch
        XCTAssertTrue(firstLineElement.waitForExistence(timeout: 5), "First mock live VAD subtitle was not applied")
        let secondLinePredicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", secondLine, secondLine)
        let secondLineElement = app.descendants(matching: .any).matching(secondLinePredicate).firstMatch
        XCTAssertTrue(secondLineElement.waitForExistence(timeout: 5), "Second mock live VAD subtitle was not applied")
    }

    @MainActor
    func testVoiceLiveVADPanelCancelsWhenTappingOutsidePanel() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_LIVE_VAD_PANEL": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let panel = app.descendants(matching: .any)["panel.voice_input_live_vad"]
        XCTAssertTrue(panel.waitForExistence(timeout: 8), "Missing live VAD panel")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.18))
        outsideCoordinate.tap()

        XCTAssertFalse(panel.waitForExistence(timeout: 2), "Live VAD panel should dismiss after tapping outside")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].exists, "Editor should remain visible after outside-tap dismiss")
    }
    */

    @MainActor
    func testTimelineRenderingBenchmarkVariants() throws {
        let variants: [(name: String, environment: [String: String])] = [
            (
                "baseline_group_margin060_columnsBaseline",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "1",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.60",
                    "AISS_WAVEFORM_COLUMNS_MODE": "baseline"
                ]
            ),
            (
                "noGroup_margin060_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.60",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            ),
            (
                "noGroup_margin045_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.45",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            ),
            (
                "noGroup_margin035_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.35",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            )
        ]
        var results: [(name: String, averageMS: Double)] = []

        for variant in variants {
            var samples: [Double] = []
            for sampleIndex in 0..<3 {
                let start = CFAbsoluteTimeGetCurrent()
                let app = launchAppWithLocalFixture(
                    maxPreloadSegments: "160",
                    extraEnvironment: variant.environment
                )
                XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor for \(variant.name)")
                XCTAssertTrue(app.staticTexts["taption-perf-30m.mp4"].waitForExistence(timeout: 8), "Missing fixture filename for \(variant.name)")
                let subtitleTextPredicate = NSPredicate(
                    format: "label CONTAINS %@ OR value CONTAINS %@",
                    firstSubtitleText,
                    firstSubtitleText
                )
                let subtitleText = app.descendants(matching: .any).matching(subtitleTextPredicate).firstMatch
                XCTAssertTrue(subtitleText.waitForExistence(timeout: 8), "Loaded SRT text was not shown for \(variant.name)")
                let elapsedMS = (CFAbsoluteTimeGetCurrent() - start) * 1_000
                samples.append(elapsedMS)
                print("BENCHMARK timeline_render variant=\(variant.name) sample=\(sampleIndex + 1) elapsed_ms=\(formattedBenchmark(elapsedMS))")
                app.terminate()
            }
            let average = samples.reduce(0, +) / Double(max(1, samples.count))
            results.append((variant.name, average))
            let sampleText = samples.map(formattedBenchmark).joined(separator: ",")
            print("BENCHMARK_RESULT timeline_render variant=\(variant.name) average_ms=\(formattedBenchmark(average)) samples=\(sampleText)")
        }

        guard let best = results.min(by: { $0.averageMS < $1.averageMS }) else {
            XCTFail("No benchmark result")
            return
        }
        print("BENCHMARK_BEST timeline_render variant=\(best.name) average_ms=\(formattedBenchmark(best.averageMS))")
        XCTAssertGreaterThan(best.averageMS, 0)
    }

    @MainActor
    func testKeyboardFocusedLayoutShowsWaveformEditBar() throws {
        try XCTSkipUnless(
            UIDevice.current.userInterfaceIdiom == .phone,
            "Phone-only keyboard-focused edit-bar contract"
        )
        let app = launchAppWithLocalFixture(forceKeyboardLayout: true)

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        XCTAssertTrue(app.staticTexts["label.keyboard_edit_prompt"].waitForExistence(timeout: 5), "Missing keyboard edit prompt")
        XCTAssertFalse(app.buttons[saveTitle].exists, "Bottom menu should be hidden in keyboard-focused layout")
        XCTAssertFalse(app.buttons[openFileTitle].exists, "Open File should be hidden in keyboard-focused layout")

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "keyboard-focused-layout"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSubtitleEditorTapsSelectOnlyAndPencilTogglesEditing() throws {
        // KEYBOARD_INPUT_SCENES.md (07-18): row taps and double taps select
        // only; editing enters via the pencil transport button (or F2) and a
        // pencil re-tap fully exits.
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1",
                "AISS_ENABLE_KEYBOARD_HIDE_DEBUG": "1"
            ]
        )

        // Gate on panel.subtitle_editor, not screen.editor: the outer
        // editor-root container carries an accessibilityValue on a
        // children:.contain element, which SwiftUI does not expose as a
        // queryable identifier in the AX tree (Dex confirmed screen.editor=0,
        // panel.subtitle_editor present). This is a long-standing harness
        // quirk, not a batch change — the modifier chain predates the batch.
        XCTAssertTrue(app.descendants(matching: .any)["panel.subtitle_editor"].waitForExistence(timeout: 8), "Missing subtitle editor panel")

        // The local fixture may intentionally fall back to the bundled
        // two-row benchmark when its optional SRT is unavailable. The
        // interaction contract belongs to the row, not to one localized text
        // literal, so select its stable accessibility button.
        let subtitleRow = app.staticTexts
            .matching(identifier: "row.subtitle_segment.1")
            .firstMatch
        XCTAssertTrue(subtitleRow.waitForExistence(timeout: 8), "Missing first subtitle row")

        let textView = app.textViews.firstMatch
        XCTAssertFalse(textView.exists, "Subtitle text view should not be editing before a tap")

        subtitleRow.tap()
        XCTAssertFalse(textView.waitForExistence(timeout: 0.8), "Single tap must select only")

        subtitleRow.doubleTap()
        XCTAssertFalse(textView.waitForExistence(timeout: 0.8), "Double tap without a session must select only — editing enters via the pencil button")

        let pencil = app.buttons["button.video.editSubtitle"]
        XCTAssertTrue(pencil.waitForExistence(timeout: 5), "Missing pencil transport button")
        pencil.tap()
        XCTAssertTrue(textView.waitForExistence(timeout: 5), "Pencil must begin editing the selected/playhead subtitle")
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 5),
            "Pencil entry must present the software keyboard"
        )
        XCTAssertTrue(
            app.buttons["button.video.playPause"].firstMatch.waitForExistence(timeout: 3),
            "Edit mode must keep its playback transport available"
        )

        // Refetch after the keyboard-driven landscape relayout. Reusing the
        // pre-keyboard XCUI element can retain a stale frame; XCTest then
        // reports a {-1,-1} hit point and never delivers the second tap.
        let exitPencil = app.descendants(matching: .any)
            .matching(identifier: "button.video.editSubtitle")
            .firstMatch
        XCTAssertTrue(
            exitPencil.waitForExistence(timeout: 3),
            "Missing pencil after software-keyboard relayout"
        )
        exitPencil.tap()
        let textViewInactive = expectation(
            for: NSPredicate(format: "exists == false OR hittable == false"),
            evaluatedWith: textView
        )
        wait(for: [textViewInactive], timeout: 2)
        let keyboardDismissed =
            app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
        XCTAssertTrue(
            keyboardDismissed,
            "Pencil re-tap must dismiss the software keyboard like its hide button: \(editorDebugValue(app) ?? "missing-debug-value")"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        XCTAssertFalse(
            app.keyboards.firstMatch.exists,
            "A stale text-input callback must not reopen the keyboard after pencil exit"
        )
        XCTAssertFalse(
            app.textViews
                .matching(
                    NSPredicate(
                        format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                        "field.subtitle_timeline_text.",
                        "field.subtitle_segment_text."
                    )
                )
                .firstMatch
                .exists,
            "Pencil exit must remove the active subtitle editing surface"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "subtitle-editor-pencil-toggle"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce() throws {
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON": #"{"invertsTrackpadDirection":false}"#
            ]
        )

        // The staged fixture only stages media/subtitles; it never enters edit
        // mode. Establish and prove the keyboard through the product's explicit
        // edit-entry route before testing the hide action.
        establishSoftwareKeyboardForSubtitleEditing(
            app,
            step: "physical-system-keyboard-hide-precondition"
        )
        let subtitleFieldQuery = app.textViews
            .matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                    "field.subtitle_timeline_text.",
                    "field.subtitle_segment_text."
                )
            )
        let focusedSubtitleField = subtitleFieldQuery
            .matching(NSPredicate(format: "hasKeyboardFocus == true"))
            .firstMatch
        let anySubtitleField = subtitleFieldQuery.firstMatch
        // 663 device adjudication (handoff 01.06.31-663): a live editing
        // session can report keyboard focus on the ROW wrapper
        // (row.subtitle_segment.N) while the field element
        // (field.subtitle_timeline_text.N) exists WITHOUT hasKeyboardFocus.
        // Accept either focus shape — but the visible keyboard plus an
        // existing subtitle field stay REQUIRED, so a torn-down session can
        // never false-pass this precondition.
        let anyKeyboardFocusedElement = app.descendants(matching: .any)
            .matching(NSPredicate(format: "hasKeyboardFocus == true"))
            .firstMatch
        let focusOutcome = waitForHarnessCondition(timeout: 20) {
            app.keyboards.firstMatch.exists
                && anySubtitleField.exists
                && (focusedSubtitleField.exists || anyKeyboardFocusedElement.exists)
        }
        let focusEvidence = [
            "keyboard_visible=\(app.keyboards.firstMatch.exists)",
            "focused_subtitle_field=\(focusedSubtitleField.exists)",
            "any_subtitle_field="
                + (anySubtitleField.exists ? anySubtitleField.identifier : "missing"),
            "keyboard_focused_element="
                + (anyKeyboardFocusedElement.exists ? anyKeyboardFocusedElement.identifier : "missing")
        ].joined(separator: " ")
        let focusAttachment = XCTAttachment(string: focusEvidence)
        focusAttachment.name = "physical-system-keyboard-hide-focus-shape"
        focusAttachment.lifetime = .keepAlways
        add(focusAttachment)
        XCTAssertTrue(
            focusOutcome.satisfied,
            "Missing focused subtitle text input before explicit system hide; \(focusEvidence)"
        )

        let hideButton = keyboardHideButton(app)
        XCTAssertTrue(
            hideButton.waitForExistence(timeout: 5),
            "Missing system software-keyboard hide button"
        )
        hideButton.tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForNonExistence(timeout: 3),
            "One system hide-button tap must dismiss the software keyboard"
        )
        XCTAssertTrue(
            anySubtitleField.waitForNonExistence(timeout: 3),
            "One system hide-button tap must exit the subtitle editing surface"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        XCTAssertFalse(
            app.keyboards.firstMatch.exists,
            "A stale focus callback must not reopen the keyboard after system hide"
        )
        XCTAssertFalse(
            app.textViews
                .matching(
                    NSPredicate(
                        format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                        "field.subtitle_timeline_text.",
                        "field.subtitle_segment_text."
                    )
                )
                .firstMatch
                .exists,
            "System hide must leave the editor in normal mode"
        )
    }

    @MainActor
    func testTimelineEditModeScrubCommitsAndKeepsEditing() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        let globalCanvas = globalCanvasInteractionElement(app)
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 5), "Missing global canvas")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Timeline editing must show the software keyboard")
        _ = activeTimelineTextInputIdentifier(app, timeout: 8)
        let initialHideCount = keyboardHideCount(app)
        let initialFrame = globalCanvasPlayheadFrame(app)

        let start = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        let end = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)

        XCTAssertNotEqual(
            globalCanvasPlayheadFrame(app),
            initialFrame,
            "A global-canvas scrub must move the playhead"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "timeline-global-scrub-keeps-editing"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "timeline-global-scrub-keeps-editing"
        )
    }

    @MainActor
    func testSubtitleEditorScrollbarDragRevealsLowerRows() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        let firstRow = app.otherElements["row.subtitle_segment.1"]
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5), "Missing first scrollbar fixture row")
        let lowerRows = app.otherElements.matching(identifier: "row.subtitle_segment.15")
        XCTAssertTrue(lowerRows.firstMatch.waitForExistence(timeout: 5), "Missing lower scrollbar fixture row")
        let initialLowerRow = try XCTUnwrap(
            lowerRows.allElementsBoundByIndex.max {
                ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
            },
            "Missing concrete lower scrollbar fixture row"
        )
        XCTAssertFalse(initialLowerRow.isHittable, "Lower scrollbar fixture row should start offscreen")
        let initialLowerRowFrame = initialLowerRow.frame
        let scrollbar = app.descendants(matching: .any)["scrollbar.subtitle_editor"]
        XCTAssertTrue(scrollbar.waitForExistence(timeout: 5), "Missing subtitle editor scrollbar")
        let initialScrollbarValue = scrollbar.value as? String

        let start = scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24))
        let end = scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.94))
        start.press(forDuration: 0.05, thenDragTo: end)
        let draggedScrollbarValue = scrollbar.value as? String

        XCTAssertNotEqual(initialScrollbarValue, draggedScrollbarValue, "Scrollbar drag should change the scroll progress")

        let draggedLowerRow = try XCTUnwrap(
            lowerRows.allElementsBoundByIndex.max {
                ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
            },
            "Lower scrollbar fixture row disappeared unexpectedly"
        )
        let draggedLowerRowFrame = draggedLowerRow.frame
        XCTAssertLessThan(
            draggedLowerRowFrame.minY,
            initialLowerRowFrame.minY - 40,
            "Scrollbar drag should move lower rows upward"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "subtitle-editor-scrollbar-drag"
        attachment.lifetime = .keepAlways
        add(attachment)

        let frameAttachment = XCTAttachment(
            string: "lower row frame before: \(initialLowerRowFrame) after: \(draggedLowerRowFrame)"
        )
        frameAttachment.name = "subtitle-editor-scrollbar-drag-frames"
        frameAttachment.lifetime = .keepAlways
        add(frameAttachment)
    }

    @MainActor
    func testExitButtonClosesLoadedSession() throws {
        let app = launchAppWithLocalFixture()

        let exitButton = app.descendants(matching: .any)["button.exit"]
        XCTAssertTrue(exitButton.waitForExistence(timeout: 5), "Missing editor Exit button")
        XCTAssertTrue(exitButton.isHittable, "Editor Exit button is covered by the transport lane")
        exitButton.tap()

        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertTrue(app.buttons["Project"].waitForExistence(timeout: 5), "Exit did not return the Phone editor to Home")
            XCTAssertFalse(app.descendants(matching: .any)["screen.editor"].exists, "Phone editor remained visible after Exit")
        } else {
            XCTAssertTrue(app.staticTexts["No Captions"].waitForExistence(timeout: 5), "Exit did not close subtitle session")
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "Exit must keep the hosting scene running")
    }

    @MainActor
    func testHelpButtonOpensTutorial() throws {
        let app = launchAppWithLocalFixture()

        let helpButton = app.descendants(matching: .any)["button.help"]
        XCTAssertTrue(helpButton.waitForExistence(timeout: 5), "Missing Help button")
        openHelpScreen(in: app)

        XCTAssertFalse(app.buttons["button.help.section.mainMenu"].exists,
                       "Main Help must use the ordered tutorial, not legacy guide tabs")
        XCTAssertTrue(
            app.descendants(matching: .any)["panel.help.tutorial_step_list"].waitForExistence(timeout: 5),
            "Missing Help tutorial step list"
        )
        XCTAssertTrue(
            app.buttons["button.help.tutorial_step.help-tutorial-01-welcome"].waitForExistence(timeout: 5),
            "Missing first Help tutorial step"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["panel.help.tutorial_step.help-tutorial-01-welcome"]
                .waitForExistence(timeout: 5),
            "Missing first Help tutorial page"
        )
        XCTAssertTrue(app.staticTexts["Feature guide for the mobile subtitle editor."].waitForExistence(timeout: 5), "Missing Help subtitle")
        XCTAssertTrue(app.staticTexts["1 / 28"].waitForExistence(timeout: 5), "Missing Help tutorial progress")
        let versionButton = app.buttons["label.help.version"]
        XCTAssertTrue(versionButton.waitForExistence(timeout: 5), "Missing Help version button")
        XCTAssertTrue(versionButton.isHittable, "Help version button is not reachable")
        versionButton.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["popup.help.version_details"].waitForExistence(timeout: 5),
            "Version Details did not open inside Help"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["row.help.version_details.dependency-taptioncoreengine"].exists,
            "Missing core engine version row"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["row.help.version_details.dependency-taption-waveform-runtime"].exists,
            "Missing waveform version row"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["row.help.version_details.lora"].exists,
            "Missing LoRA version row"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["row.help.version_details.dl"].exists,
            "Missing DL version row"
        )
        let underlyingPlayback = specialElement(app, id: "button.trackpad.special.playback")
        XCTAssertTrue(
            !underlyingPlayback.exists || !underlyingPlayback.isHittable,
            "Help must block the underlying playback control"
        )

        let versionDetailsPopup = app.descendants(matching: .any)["popup.help.version_details"]
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.1)).tap()
        XCTAssertTrue(
            versionDetailsPopup.waitForNonExistence(timeout: 5),
            "Version Details did not close from the dismiss scrim"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5),
            "Closing Version Details must keep Help open"
        )

        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "Missing Help close button")
        app.buttons["Done"].tap()
        XCTAssertFalse(
            app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 1),
            "Help remained visible after closing it"
        )
        XCTAssertTrue(
            underlyingPlayback.waitForExistence(timeout: 5) && underlyingPlayback.isHittable,
            "Underlying editor input did not return after closing Help"
        )
    }

    @MainActor
    func testHelpTutorialStepSelectionChangesContent() throws {
        let app = launchAppWithLocalFixture()

        openHelpScreen(in: app)

        let stepList = app.descendants(matching: .any)["panel.help.tutorial_step_list"].firstMatch
        XCTAssertTrue(stepList.waitForExistence(timeout: 5), "Missing Help tutorial step list")
        let subtitleStep = app.buttons["button.help.tutorial_step.help-tutorial-14-select-and-edit"]
        XCTAssertTrue(subtitleStep.waitForExistence(timeout: 5), "Missing subtitle editing tutorial step")
        for _ in 0..<12 where !subtitleStep.isHittable { stepList.swipeUp() }
        XCTAssertTrue(subtitleStep.isHittable, "Subtitle editing tutorial step did not scroll into view")
        subtitleStep.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["panel.help.tutorial_step.help-tutorial-14-select-and-edit"]
                .waitForExistence(timeout: 5),
            "Subtitle editing tutorial page did not become visible"
        )
        assertHelpTextContains(app, "Tap a segment to select it")
        assertHelpTextContains(app, "Double-tap the text")
        assertHelpTextContains(app, "silence row shows a red plus")

        let gestureStep = app.buttons["button.help.tutorial_step.help-tutorial-19-trackpad-gestures"]
        XCTAssertTrue(gestureStep.waitForExistence(timeout: 5), "Missing trackpad gesture tutorial step")
        for _ in 0..<12 where !gestureStep.isHittable { stepList.swipeUp() }
        XCTAssertTrue(gestureStep.isHittable, "Trackpad gesture tutorial step did not scroll into view")
        gestureStep.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["panel.help.tutorial_step.help-tutorial-19-trackpad-gestures"]
                .waitForExistence(timeout: 5),
            "Trackpad gesture tutorial page did not become visible"
        )
        assertHelpTextContains(app, "One finger dragged horizontally")
        assertHelpTextContains(app, "Two fingers pinched on the widget")
    }

    @MainActor
    func testCompactHelpScreenUsesTutorialStepStrip() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            forceHelpScreen: true,
            extraEnvironment: ["AISS_FORCE_COMPACT_HELP": "1"]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5), "Missing compact Help screen")
        XCTAssertTrue(
            app.descendants(matching: .any)["panel.help.tutorial_step_list"].waitForExistence(timeout: 5),
            "Missing compact Help tutorial strip"
        )
        XCTAssertTrue(
            app.buttons["button.help.tutorial_step.help-tutorial-01-welcome"].waitForExistence(timeout: 5),
            "Missing compact first tutorial step"
        )
        XCTAssertTrue(app.staticTexts["1 / 28"].waitForExistence(timeout: 5), "Missing compact tutorial progress")

        let next = app.buttons["button.help.tutorial.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5) && next.isHittable, "Missing compact tutorial Next button")
        next.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["panel.help.tutorial_step.help-tutorial-02-open-media"]
                .waitForExistence(timeout: 5),
            "Compact tutorial did not advance to the second step"
        )
        XCTAssertTrue(app.staticTexts["2 / 28"].waitForExistence(timeout: 5), "Compact tutorial progress did not advance")
    }

    @MainActor
    func testHomeExitButtonKeepsHostingSceneRunning() throws {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        let homeExitButton = specialElement(app, id: "button.exit")
        XCTAssertTrue(homeExitButton.waitForExistence(timeout: 5), "Missing Exit button on Home")
        homeExitButton.tap()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "Home Exit must retain the hosting scene")
        XCTAssertTrue(homeExitButton.waitForExistence(timeout: 5), "Home Exit must keep the app home available")

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "home-exit-hosting-scene-retained"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testHomeExitDestroysSecondarySceneAndRetainsHostingScene() throws {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_UI_TEST_SCENE_COUNT_PROBE"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        var sceneCountProbes = app.descendants(matching: .any)
            .matching(identifier: "label.debug.connectedSceneCount")
        XCTAssertTrue(sceneCountProbes.firstMatch.waitForExistence(timeout: 5), "Missing connected-scene probe")

        // A previous interrupted run can leave a hidden open session. Close it
        // through the real Exit path, reactivate the retained session, and only
        // then launch the isolated two-session scenario.
        let preflightExitButtons = app.descendants(matching: .any)
            .matching(identifier: "button.exit")
            .allElementsBoundByIndex
        if let preflightExitButton = preflightExitButtons.first(where: \.isHittable) {
            preflightExitButton.tap()
            Thread.sleep(forTimeInterval: 5)
            app.activate()
        }
        let cleanedSceneProbe = sceneCountProbes.matching(
            NSPredicate(format: "value MATCHES %@", "c1,o[01],.*")
        ).firstMatch
        XCTAssertTrue(cleanedSceneProbe.waitForExistence(timeout: 10), "Preflight did not leave one retained scene")

        app.terminate()
        app.launch()
        sceneCountProbes = app.descendants(matching: .any)
            .matching(identifier: "label.debug.connectedSceneCount")
        XCTAssertTrue(sceneCountProbes.firstMatch.waitForExistence(timeout: 5), "Missing relaunched scene probe")
        let openSecondarySceneButton = app.buttons["button.debug.openSecondaryScene"]
        XCTAssertTrue(openSecondarySceneButton.waitForExistence(timeout: 5), "Missing secondary-scene request button")
        openSecondarySceneButton.tap()
        Thread.sleep(forTimeInterval: 5)
        let springboardHierarchy = XCTAttachment(
            string: XCUIApplication(bundleIdentifier: "com.apple.springboard").debugDescription
        )
        springboardHierarchy.name = "springboard-multiscene-hierarchy"
        springboardHierarchy.lifetime = .keepAlways
        add(springboardHierarchy)
        let connectedSecondarySceneProbe = sceneCountProbes.matching(
            NSPredicate(format: "value MATCHES %@", "c2,o[012],.*")
        ).firstMatch
        XCTAssertTrue(
            connectedSecondarySceneProbe.waitForExistence(timeout: 20),
            "Secondary scene did not remain connected"
        )

        let exitButtons = app.descendants(matching: .any)
            .matching(identifier: "button.exit")
            .allElementsBoundByIndex
        guard let exitButton = exitButtons.first(where: \.isHittable) else {
            XCTFail("No hittable Exit button in the reactivated hosting scene")
            return
        }
        exitButton.tap()

        let successfulExitProbe = sceneCountProbes.matching(
            NSPredicate(
                format: "value MATCHES %@",
                "c1,o[01],b2,r1,e0"
            )
        ).firstMatch
        guard successfulExitProbe.waitForExistence(timeout: 12) else {
            let destructionError = app.descendants(matching: .any)["label.debug.sceneDestructionError"].firstMatch
            XCTFail(
                "Exit did not reduce two connected scenes to the retained hosting scene: \(destructionError.label)"
            )
            return
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "Exit must retain the hosting scene")
        XCTAssertTrue(
            app.descendants(matching: .any)["button.exit"].waitForExistence(timeout: 5),
            "Retained hosting scene did not remain on Home"
        )

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.suppressCoreTutorialForUITests()
        let hiddenWindowsPill = springboard.descendants(matching: .any)
            .matching(identifier: "hidden-windows-pill:com.taption.studio")
            .firstMatch
        let hiddenWindowsRemoved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: hiddenWindowsPill
        )
        XCTAssertEqual(XCTWaiter.wait(for: [hiddenWindowsRemoved], timeout: 8), .completed)
        let appSwitcherCards = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "card:com.taption.studio:sceneID:")
        )
        XCTAssertEqual(appSwitcherCards.count, 1, "App switcher must retain exactly one Taption card")

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "home-exit-secondary-scene-destroyed"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testFreshLaunchShowsOpenFileInsteadOfFolderPrompt() throws {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        let openFileButton = specialElement(app, id: "button.openFiles")
        XCTAssertTrue(openFileButton.waitForExistence(timeout: 5), "Missing Open File button on fresh launch")
        XCTAssertFalse(app.staticTexts["Allow Folder Access"].exists, "Startup folder prompt should not appear on fresh launch")
    }

    @MainActor
    func testPlayButtonAdvancesVideoClock() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )

        let timeLabel = waitForPlayheadTimeLabel(
            app,
            timeout: 8,
            step: "play-button-advances-clock"
        )
        let startValue = timeLabel.label

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button")
        playButton.tap()

        let advanced = NSPredicate(format: "label != %@", startValue)
        expectation(for: advanced, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testTrackpadSpecialAreaWholeBoxTogglesPlaybackState() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )

        let playbackButton = specialElement(app, id: "button.trackpad.special.playback")
        XCTAssertTrue(playbackButton.waitForExistence(timeout: 5), "Missing special playback button")
        playbackButton.tap()

        let footerPlayButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(footerPlayButton.waitForExistence(timeout: 5), "Missing footer play button")
        XCTAssertEqual(footerPlayButton.label, "Pause", "Footer play button did not switch to pause after tapping the special playback button")
    }

    @MainActor
    func testTrackpadDragKeepsMovedFrameAfterRelease() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1"]
        )

        let showFocusedScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        XCTAssertTrue(showFocusedScaleButton.waitForExistence(timeout: 5), "Missing trackpad focused-scale zoom button")
        showFocusedScaleButton.tap()

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 5), "Missing trackpad.timeline")

        let timeLabel = waitForPlayheadTimeLabel(
            app,
            timeout: 5,
            step: "trackpad-drag-keeps-moved-frame"
        )
        let startValue = timeLabel.label

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)
        assertCurrentRunTrackpadLatencyDiagnostics(step: "trackpad edge drag")

        let movedPredicate = NSPredicate(format: "label != %@", startValue)
        expectation(for: movedPredicate, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)

        let settledValue = timeLabel.label
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        XCTAssertEqual(
            timeLabel.label,
            settledValue,
            "Trackpad release should keep the dragged frame instead of snapping after lift"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "trackpad-edge-drag-settled-frame"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "TAPTION_BETA_DEVICE_TEST": "1",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "stt_installed_small_prewarm",
                "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME": "beta-device-test-stt_installed_small_prewarm.jsonl",
                "TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS": "2.0",
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        let showFocusedScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        XCTAssertTrue(showFocusedScaleButton.waitForExistence(timeout: 20), "Missing trackpad focused-scale zoom button")
        showFocusedScaleButton.tap()

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 20), "Missing trackpad.timeline")

        let readinessDeadline = Date().addingTimeInterval(180)
        var prewarmDelayStarted = false
        var honestSkipReason: String?
        while Date() < readinessDeadline, !prewarmDelayStarted, honestSkipReason == nil {
            let entries = (try? currentDiagnosticsEntriesSnapshot(fileName: "latest.jsonl")) ?? []
            prewarmDelayStarted = entries.contains {
                ($0["event"] as? String) == "stt_installed_small_prewarm_start_delay"
                    && ($0["workflow"] as? String) == "stt_installed_small_prewarm"
                    && ($0["status"] as? String) == "started"
            }
            honestSkipReason = entries.last(where: {
                ($0["event"] as? String) == "beta_device_test_completed"
                    && ($0["workflow"] as? String) == "stt_installed_small_prewarm"
                    && ($0["status"] as? String) == "skipped"
            })?["reason"] as? String
            if !prewarmDelayStarted, honestSkipReason == nil {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
        if let honestSkipReason {
            throw XCTSkip("Installed-model precondition unavailable: \(honestSkipReason)")
        }
        XCTAssertTrue(
            prewarmDelayStarted,
            "Missing STT prewarm start or an explicit honest-skip verdict"
        )
        guard prewarmDelayStarted else { return }

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        dragStart.press(forDuration: 2.25, thenDragTo: dragEnd)

        assertCurrentRunTrackpadLatencyDiagnostics(
            step: "stt prewarm overlap trackpad drag",
            timeout: 5
        )

        _ = waitForDiagnosticsEntry(
            fileName: "latest.jsonl",
            event: "whisper_menu_model_recognition_prepare_completed",
            timeout: 180
        ) {
            ($0["recognition_prepare_source"] as? String) == "prewarm_task"
                && self.diagnosticsBool($0["recognition_prepare_cache_hit"]) == true
                && ($0["status"] as? String) == "ok"
        }

        _ = waitForDiagnosticsEntry(
            fileName: "input.jsonl",
            event: "input_touch_trackpad_drag_summary",
            timeout: 5
        ) {
            let inputKind = $0["input_kind"] as? String
            return (inputKind == "touch" || inputKind == "multi_touch")
                && (self.diagnosticsBool($0["current_session_marker"]) == true
                    || self.diagnosticsBool($0["has_current_session_marker"]) == true)
                && self.diagnosticsDouble($0["touch_down_elapsed_ms"]) != nil
        }

        let overlapMs = try sttPrewarmTouchOverlapMilliseconds()
        XCTAssertGreaterThan(
            overlapMs,
            0,
            "STT prewarm and real trackpad drag windows should overlap in the same automation session"
        )

        let attachment = XCTAttachment(string: "stt_prewarm_touch_overlap_ms=\(overlapMs)")
        attachment.name = "stt-prewarm-touch-overlap-summary"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS": "10.0"
            ]
        )

        let showFocusedScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        XCTAssertTrue(
            showFocusedScaleButton.waitForExistence(timeout: 10),
            "Missing trackpad focused-scale zoom button for staged physical-device fixture"
        )
        showFocusedScaleButton.tap()

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 10),
            "Missing trackpad.timeline for staged physical-device fixture"
        )

        let settleSeconds = Double(physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STT_TOUCH_DRAG_SETTLE_SECONDS",
            defaultValue: "8.0"
        )) ?? 8.0
        let holdSeconds = Double(physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_STT_TOUCH_DRAG_HOLD_SECONDS",
            defaultValue: "5.0"
        )) ?? 5.0
        RunLoop.current.run(until: Date().addingTimeInterval(max(0, settleSeconds)))

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        dragStart.press(forDuration: max(0.1, holdSeconds), thenDragTo: dragEnd)

        XCTAssertTrue(app.exists, "App should remain alive after physical-device STT/touch overlap drag")
        let recognitionProgress = app.descendants(matching: .any)["progress.stt_recognition"].firstMatch
        XCTAssertTrue(
            recognitionProgress.waitForExistence(timeout: 90),
            "STT recognition progress did not appear after installed-model prewarm"
        )
        let completionDeadline = Date().addingTimeInterval(180)
        while Date() < completionDeadline, recognitionProgress.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertFalse(
            recognitionProgress.exists,
            "STT recognition did not finish before physical-device test teardown"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(1))

        let attachment = XCTAttachment(
            string: "physical_device_stt_touch_drag_hold_sec=\(holdSeconds), settle_sec=\(settleSeconds)"
        )
        attachment.name = "physical-device-stt-prewarm-touch-drag"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// KBD928V248: software keyboard only. Repeatedly enters subtitle edit
    /// mode from the transport pencil and leaves it with the keyboard's own
    /// hide key. Every cycle must show the keyboard with a subtitle text
    /// input, keep it up without a hide event while idle, and the hide key
    /// must leave edit mode without the keyboard coming back.
    @MainActor
    func testPhysicalDeviceEditModeEnterExitCyclesKeepSoftwareKeyboardContract() throws {
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "0",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": ""
            ]
        )
        let pencil = app.descendants(matching: .any)["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 40), "Missing transport pencil")
        let keyboard = app.keyboards.firstMatch
        var report: [String] = []
        for cycle in 1...10 {
            XCTAssertFalse(keyboard.exists, "cycle \(cycle): keyboard must be down before entry")
            XCTAssertTrue(pencil.waitForExistence(timeout: 5), "cycle \(cycle): pencil missing before entry")
            let entryStarted = Date()
            pencil.tap()
            let keyboardShown = keyboard.waitForExistence(timeout: 4)
            let entrySeconds = Date().timeIntervalSince(entryStarted)
            XCTAssertTrue(keyboardShown, "cycle \(cycle): software keyboard did not appear: \(editChromeVisibilitySummary(app))")
            XCTAssertTrue(
                subtitleEditingTextInputExists(app),
                "cycle \(cycle): no subtitle text input after entry: \(editChromeVisibilitySummary(app))"
            )
            let hideCountAfterEntry = keyboardHideCount(app)
            RunLoop.current.run(until: Date().addingTimeInterval(0.8))
            XCTAssertTrue(keyboard.exists, "cycle \(cycle): keyboard dropped while idle in edit mode")
            XCTAssertEqual(
                keyboardHideCount(app),
                hideCountAfterEntry,
                "cycle \(cycle): keyboard hide event while idle in edit mode"
            )

            let hideButton = keyboardHideButton(app)
            XCTAssertTrue(hideButton.waitForExistence(timeout: 3), "cycle \(cycle): missing keyboard hide key")
            let exitStarted = Date()
            hideButton.tap()
            let deadline = Date().addingTimeInterval(2)
            while keyboard.exists, Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            }
            let exitSeconds = Date().timeIntervalSince(exitStarted)
            XCTAssertFalse(keyboard.exists, "cycle \(cycle): hide key did not dismiss the keyboard")
            // Optimized device builds do not publish the editor debug metrics;
            // the pencil returning is the edit-mode exit contract there.
            if editorDebugValue(app) != nil {
                waitForEditorDebugMetric(app, key: "editingTimeline", equals: 0)
                waitForEditorDebugMetric(app, key: "route", equals: 0)
            }
            XCTAssertTrue(pencil.waitForExistence(timeout: 3), "cycle \(cycle): pencil did not return after exit")
            RunLoop.current.run(until: Date().addingTimeInterval(1.0))
            XCTAssertFalse(keyboard.exists, "cycle \(cycle): keyboard came back after the hide key")
            XCTAssertFalse(
                subtitleEditingTextInputExists(app) && keyboard.exists,
                "cycle \(cycle): edit mode survived the hide key"
            )
            report.append(String(
                format: "cycle=%d entry_to_keyboard_s=%.2f hide_to_gone_s=%.2f",
                cycle, entrySeconds, exitSeconds
            ))
        }
        let attachment = XCTAttachment(string: report.joined(separator: "\n"))
        attachment.name = "edit-mode-enter-exit-cycles"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPhysicalDeviceTimelineTouchKeyboardEditProof() throws {
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON": #"{"invertsTrackpadDirection":false}"#
            ]
        )

        func timelineTrackpad() -> XCUIElement {
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
                .firstMatch
        }
        let trackpad = timelineTrackpad()

        XCTAssertTrue(trackpad.waitForExistence(timeout: 30), "Missing timeline trackpad")
        // The special grid publishes DIFFERENT controls per mode, and this
        // fixture forces the timeline navigation overlay, so
        // `button.trackpad.special.next` is not guaranteed. Require whichever
        // control set is actually live.
        let launchControlSet = waitForTrackpadSpecialControlSet(
            in: app,
            timeout: 30,
            step: "physical-touch-keyboard-launch"
        )
        let timeLabel = waitForPlayheadTimeLabel(
            app,
            timeout: 30,
            step: "physical-touch-keyboard"
        )
        let frameLabel = app.staticTexts.matching(
            NSPredicate(
                format: "identifier == %@ OR label MATCHES %@",
                "label.video.frame",
                "F [0-9]+ / [0-9]+"
            )
        ).firstMatch
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 5), "Missing frame-exact playhead label")
        establishSoftwareKeyboardForSubtitleEditing(
            app,
            step: "physical-touch-keyboard-precondition"
        )

        let initialHideCount = keyboardHideCount(app)
        assertLandscapeEditLHandleAligned(app, step: "physical-touch-keyboard-l-handle-initial")
        dragLandscapeEditLHandleOnPhysicalDevice(app, step: "physical-touch-keyboard-l-handle")
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-touch-keyboard-after-l-handle-drag"
        )

        let initialTextInputID = activeTimelineTextInputIdentifier(app, timeout: 20)
        let initialTextInput = app.textViews[initialTextInputID]
        XCTAssertTrue(initialTextInput.waitForExistence(timeout: 3), "Missing active timeline text input")
        initialTextInput.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "Missing software keyboard before physical text edit")
        initialTextInput.typeText(" xcui proof")
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-touch-keyboard-after-type-edit"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "physical-touch-keyboard-after-type-edit"
        )

        let showFocusedScaleButton = app.descendants(matching: .any)["button.trackpad.one_frame_scale"]
        XCTAssertTrue(
            showFocusedScaleButton.waitForExistence(timeout: 5),
            "Missing trackpad focused-scale zoom button before retained-render touch proof"
        )
        showFocusedScaleButton.tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-touch-keyboard-after-focused-scale"
        )

        let startFrameValue = frameLabel.label
        let activeTrackpad = timelineTrackpad()
        XCTAssertTrue(activeTrackpad.waitForExistence(timeout: 3), "Missing timeline trackpad before keyboard-preserving drag")
        // Stay inside the uncovered lane between the editing rows and the
        // right-side control column so the trackpad owns the physical touch.
        let dragStart = activeTrackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5))
        let dragEnd = activeTrackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
        dragStart.press(forDuration: 0.35, thenDragTo: dragEnd)

        let movedPredicate = NSPredicate(format: "label != %@", startFrameValue)
        expectation(for: movedPredicate, evaluatedWith: frameLabel)
        waitForExpectations(timeout: 6)

        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-touch-keyboard-after-trackpad-drag"
        )
        assertTimelineNavigationContextRemainsRouted(
            app,
            step: "physical-touch-keyboard-after-trackpad-drag"
        )

        let beforeNextTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        // Branch on the LIVE control set. The normal grid owns >> (row
        // advance); the text-routed edit grid owns the cursor keys instead, so
        // requiring `.next` there fails a control that the product deliberately
        // does not publish.
        let advanceControlSet = waitForTrackpadSpecialControlSet(
            in: app,
            timeout: 8,
            step: "physical-touch-keyboard-advance"
        )
        let advanceControlID = advanceControlSet == .normal
            ? "button.trackpad.special.next"
            : "button.trackpad.special.cursor_right"
        tapSpecialElement(
            specialElement(app, id: advanceControlID),
            failureMessage: "Missing \(advanceControlID) for the live "
                + "\(advanceControlSet.rawValue) special control set after drag"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-touch-keyboard-after-next"
        )
        let afterNextTextInputID = activeTimelineTextInputIdentifier(app, timeout: 4)
        if advanceControlSet == .normal {
            XCTAssertNotEqual(
                afterNextTextInputID,
                beforeNextTextInputID,
                "Next should move the active inline editor after touch drag: \(keyboardNavigationDebugSummary(app))"
            )
        } else {
            // The edit grid has no row-advance control; the caret move must at
            // minimum keep the same inline editor owner alive.
            XCTAssertEqual(
                afterNextTextInputID,
                beforeNextTextInputID,
                "Cursor navigation in the edit control set must keep the same "
                    + "inline editor owner: \(keyboardNavigationDebugSummary(app))"
            )
            let note = XCTAttachment(
                string: "row-advance not exercisable: live special control set is "
                    + "\(advanceControlSet.rawValue) (backspace/space/cursor_left/cursor_right); "
                    + "launch set was \(launchControlSet.rawValue)"
            )
            note.name = "physical-touch-keyboard-advance-control-set"
            note.lifetime = .keepAlways
            add(note)
        }

        dragSubtitleBoundaryHandleOnPhysicalDevice(
            app,
            step: "physical-touch-keyboard-subtitle-boundary-handle"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-touch-keyboard-after-boundary-handle-drag"
        )

        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 5), "Missing footer play button before playback-state touch proof")
        let videoFrame = app.descendants(matching: .any)["frame.landscape.video_player"].firstMatch
        XCTAssertTrue(videoFrame.waitForExistence(timeout: 5), "Missing video frame before playback-state touch proof")
        videoFrame.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if !waitForElementLabel(playPauseButton, equals: "Pause", timeout: 3) {
            playPauseButton.tap()
        }
        XCTAssertTrue(
            waitForElementLabel(playPauseButton, equals: "Pause", timeout: 4),
            "Playback should enter playing state before playing touch proof; playPauseLabel=\(playPauseButton.label)"
        )
        let playingTrackpad = timelineTrackpad()
        XCTAssertTrue(playingTrackpad.waitForExistence(timeout: 3), "Missing timeline trackpad during playing touch proof")
        playingTrackpad.pinch(withScale: 1.18, velocity: 0.6)
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-touch-keyboard-after-playing-trackpad-pinch"
        )
        if playPauseButton.label == "Pause" {
            playPauseButton.tap()
            XCTAssertTrue(
                waitForElementLabel(playPauseButton, equals: "Play", timeout: 4),
                "Playback should pause after playing touch proof; playPauseLabel=\(playPauseButton.label)"
            )
        }

        let hideButton = keyboardHideButton(app)
        XCTAssertTrue(hideButton.waitForExistence(timeout: 5), "Missing software keyboard hide button")
        hideButton.tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2), "Keyboard hide should dismiss the software keyboard")
        if editorDebugMetric(app, key: "editingTimeline") != nil {
            waitForEditorDebugMetric(app, key: "editingTimeline", equals: 0)
            waitForEditorDebugMetric(app, key: "route", equals: 0)
        } else {
            let editInputDismissed = waitForHarnessCondition(timeout: 4) {
                !self.subtitleEditingTextInputExists(app)
            }
            XCTAssertTrue(
                editInputDismissed.satisfied,
                "Keyboard hide should end the live subtitle text-input session when physical-device XCUI omits hidden diagnostics: \(keyboardNavigationDebugSummary(app))"
            )
        }

        let attachment = XCTAttachment(
            string: [
                "initialTextInputID=\(initialTextInputID)",
                "beforeNextTextInputID=\(beforeNextTextInputID)",
                "afterNextTextInputID=\(afterNextTextInputID)",
                "startFrame=\(startFrameValue)",
                "settledFrame=\(frameLabel.label)",
                "settledTime=\(timeLabel.label)"
            ].joined(separator: "\n")
        )
        attachment.name = "physical-touch-keyboard-edit-proof-summary"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPhysicalDeviceSoftKeyboardPlaybackDragAndExplicitHideContract() throws {
        // KEYBOARD_INPUT_SCENES.md (07-18 owner contract):
        // trackpad drag and playback may suspend/move the caret without
        // dismissing the keyboard. A deliberate terminal exit (the system
        // keyboard hide key or a pencil re-tap) dismisses both the keyboard
        // and the whole edit session.
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON": #"{"invertsTrackpadDirection":false}"#
            ]
        )

        func timelineTrackpad() -> XCUIElement {
            app.descendants(matching: .any)
                .matching(
                    NSPredicate(
                        format: "identifier == %@ OR label == %@",
                        "trackpad.timeline",
                        "Timeline Trackpad"
                    )
                )
                .firstMatch
        }

        let trackpad = timelineTrackpad()
        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 30), "Missing timeline trackpad")
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 30), "Missing footer play button")
        let timeLabel = waitForPlayheadTimeLabel(
            app,
            timeout: 30,
            step: "physical-keyboard-contract"
        )
        establishSoftwareKeyboardForSubtitleEditing(
            app,
            step: "physical-keyboard-contract-precondition"
        )

        let initialTextInput = app.textViews
            .matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                    "field.subtitle_timeline_text.",
                    "field.subtitle_segment_text."
                )
            )
            .firstMatch
        XCTAssertTrue(
            initialTextInput.waitForExistence(timeout: 20),
            "Missing active subtitle text input for playback/drag contract"
        )
        let initialTextInputID = initialTextInput.identifier
        let initialHideCount = keyboardHideCount(app)

        // Fast bidirectional drag: this is the original user reproduction that
        // used to tear down/recreate the software keyboard.
        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        for pass in 0..<3 {
            let from = pass.isMultiple(of: 2) ? dragStart : dragEnd
            let to = pass.isMultiple(of: 2) ? dragEnd : dragStart
            from.press(
                forDuration: 0.05,
                thenDragTo: to,
                withVelocity: .fast,
                thenHoldForDuration: 0
            )
        }
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-keyboard-contract-after-rapid-trackpad-drags"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "physical-keyboard-contract-after-rapid-trackpad-drags"
        )

        // Slow bidirectional drag uses XCTest's explicit slow gesture velocity,
        // so this is not merely another fast swipe with a longer touch-down.
        for pass in 0..<2 {
            let from = pass.isMultiple(of: 2) ? dragStart : dragEnd
            let to = pass.isMultiple(of: 2) ? dragEnd : dragStart
            from.press(
                forDuration: 0.18,
                thenDragTo: to,
                withVelocity: .slow,
                thenHoldForDuration: 0.15
            )
        }
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-keyboard-contract-after-slow-trackpad-drags"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "physical-keyboard-contract-after-slow-trackpad-drags"
        )

        // Rapid main-transport >> / << jumps must move the editing target
        // without hiding/recreating the software keyboard. Refetch after every
        // tap because SwiftUI may replace the button during timeline relayout.
        func activeMainTransportButton(
            identifier: String,
            direction: String
        ) -> XCUIElement {
            let query = app.descendants(matching: .any)
                .matching(identifier: identifier)
            XCTAssertTrue(
                query.firstMatch.waitForExistence(timeout: 5),
                "Missing rapid \(direction) transport button"
            )
            return query.allElementsBoundByIndex.first(where: {
                $0.exists && $0.isEnabled && $0.frame.width > 1 && $0.frame.height > 1
            }) ?? query.firstMatch
        }

        var navigationTimeValues: Set<String> = [timeLabel.label]
        for (buttonID, direction) in [
            ("button.video.nextCut", "next"),
            ("button.video.nextCut", "next"),
            ("button.video.nextCut", "next"),
            ("button.video.prevCut", "previous"),
            ("button.video.prevCut", "previous"),
            ("button.video.prevCut", "previous")
        ] {
            let button = activeMainTransportButton(
                identifier: buttonID,
                direction: direction
            )
            XCTAssertTrue(
                button.isEnabled,
                "Rapid \(direction) transport must be enabled for the staged video fixture"
            )
            if button.isHittable {
                button.tap()
            } else {
                button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.22))
            _ = activeTimelineTextInputIdentifier(app, timeout: 5)
            navigationTimeValues.insert(timeLabel.label)
            assertKeyboardRemainsVisibleWithoutHideEvent(
                app,
                initialHideCount: initialHideCount,
                step: "physical-keyboard-contract-after-rapid-\(direction)"
            )
        }
        XCTAssertGreaterThanOrEqual(
            navigationTimeValues.count,
            2,
            "Rapid << / >> should move the playhead while retaining the caret and keyboard: \(keyboardNavigationDebugSummary(app))"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "physical-keyboard-contract-after-rapid-transport-navigation"
        )

        // Scroll the subtitle editor far enough to expose another row, then tap
        // that row. The focused row may be virtualized, but edit mode and the
        // software keyboard must remain continuous.
        let subtitleScrollbar = app.descendants(matching: .any)["scrollbar.subtitle_editor"].firstMatch
        XCTAssertTrue(subtitleScrollbar.waitForExistence(timeout: 8), "Missing subtitle-editor scrollbar")
        let beforeScrollTextInputID = activeTimelineTextInputIdentifier(app, timeout: 5)
        subtitleScrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).press(
            forDuration: 0.08,
            thenDragTo: subtitleScrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82)),
            withVelocity: .slow,
            thenHoldForDuration: 0.1
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-keyboard-contract-after-subtitle-editor-scroll"
        )

        // The staged physical fixture's row wrapper is sometimes flattened by
        // accessibility while its text remains visible. Scope candidate text
        // by the subtitle-editor panel frame so the identically worded video
        // subtitle overlay can never win `firstMatch`.
        //
        // 660: one scrollbar drag materialized only TWO "Beta" rows and both
        // were excluded (one WAS the editing text, one sat outside the panel
        // frame), and the bare XCTUnwrap said nothing about why. Search across
        // additional scroll passes in both directions and keep a per-candidate
        // exclusion audit so a repeat failure is decidable from the log.
        let subtitleEditorPanel = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
        XCTAssertTrue(subtitleEditorPanel.waitForExistence(timeout: 5), "Missing subtitle-editor panel")

        func visibleNonEditingSubtitleRow() -> (row: XCUIElement?, audit: String) {
            let editingField = app.textViews[beforeScrollTextInputID]
            let currentTextValue = editingField.exists
                ? ((editingField.value as? String) ?? "")
                : ""
            let panelFrame = subtitleEditorPanel.frame
            let candidates = app.staticTexts
                .matching(NSPredicate(format: "label CONTAINS[c] %@", "Beta"))
                .allElementsBoundByIndex
            // 663 device audit (handoff 01.06.31-663, xcui-keyboard): with the
            // software keyboard up the panel shrinks to ~two rows
            // (panel_frame={{0, 399}, {410, 96}}), the only staticText
            // candidates were the editing row's own text and the 62pt-wide
            // video-overlay text at y=546.75 — whose center IS outside the
            // panel, so the rect math held and the search still ended at zero.
            // The visible non-editing row exists, but accessibility flattens
            // its wrapper (row.subtitle_segment.N carries the text as its
            // label/value; no separate staticText). Scan the row wrappers as a
            // SECOND candidate source with the same panel/center gates, and
            // keep every coordinate in the audit so a repeat failure stays
            // decidable from the log.
            let rowCandidateQuery = app.otherElements
                .matching(
                    NSPredicate(
                        format: "identifier BEGINSWITH %@",
                        "row.subtitle_segment."
                    )
                )
            let rowCandidates = rowCandidateQuery.allElementsBoundByIndex
            // `hasKeyboardFocus` is an accessibility attribute reachable only
            // through a predicate, so resolve the focused row's identifier
            // once per scan instead of asking each element.
            let focusedRow = rowCandidateQuery
                .matching(NSPredicate(format: "hasKeyboardFocus == true"))
                .firstMatch
            let focusedRowIdentifier = focusedRow.exists ? focusedRow.identifier : ""
            var audit: [String] = [
                "editing_text=\"\(currentTextValue)\"",
                "candidate_count=\(candidates.count)",
                "row_candidate_count=\(rowCandidates.count)",
                "panel_frame=\(NSCoder.string(for: panelFrame))"
            ]
            for (index, candidate) in candidates.enumerated() {
                guard candidate.exists else {
                    audit.append("candidate[\(index)]: excluded=vanished")
                    continue
                }
                let frame = candidate.frame
                let label = candidate.label
                if frame.width <= 1 || frame.height <= 1 {
                    audit.append(
                        "candidate[\(index)] \"\(label)\": excluded=degenerate_frame "
                            + NSCoder.string(for: frame)
                    )
                    continue
                }
                if label.caseInsensitiveCompare(currentTextValue) == .orderedSame {
                    audit.append(
                        "candidate[\(index)] \"\(label)\": excluded=equals_editing_text"
                    )
                    continue
                }
                let center = CGPoint(x: frame.midX, y: frame.midY)
                guard panelFrame.contains(center) else {
                    audit.append(
                        "candidate[\(index)] \"\(label)\": excluded=center_outside_panel "
                            + "frame=" + NSCoder.string(for: frame)
                    )
                    continue
                }
                audit.append(
                    "candidate[\(index)] \"\(label)\": accepted frame="
                        + NSCoder.string(for: frame)
                )
                return (candidate, audit.joined(separator: "\n"))
            }
            for (index, row) in rowCandidates.enumerated() {
                guard row.exists else {
                    audit.append("row_candidate[\(index)]: excluded=vanished")
                    continue
                }
                let identifier = row.identifier
                let rowText = (row.value as? String) ?? row.label
                let frame = row.frame
                if frame.width <= 1 || frame.height <= 1 {
                    audit.append(
                        "row_candidate[\(index)] \(identifier): excluded=degenerate_frame "
                            + NSCoder.string(for: frame)
                    )
                    continue
                }
                guard rowText.range(of: "Beta", options: .caseInsensitive) != nil else {
                    audit.append(
                        "row_candidate[\(index)] \(identifier): excluded=non_fixture_text "
                            + "text=\"\(rowText)\""
                    )
                    continue
                }
                if !focusedRowIdentifier.isEmpty && identifier == focusedRowIdentifier {
                    audit.append(
                        "row_candidate[\(index)] \(identifier): excluded=owns_keyboard_focus"
                    )
                    continue
                }
                if rowText.caseInsensitiveCompare(currentTextValue) == .orderedSame {
                    audit.append(
                        "row_candidate[\(index)] \(identifier): excluded=equals_editing_text"
                    )
                    continue
                }
                let center = CGPoint(x: frame.midX, y: frame.midY)
                guard panelFrame.contains(center) else {
                    audit.append(
                        "row_candidate[\(index)] \(identifier): excluded=center_outside_panel "
                            + "frame=" + NSCoder.string(for: frame)
                            + " center=(\(Int(center.x)),\(Int(center.y)))"
                    )
                    continue
                }
                audit.append(
                    "row_candidate[\(index)] \(identifier) \"\(rowText)\": accepted frame="
                        + NSCoder.string(for: frame)
                        + " center=(\(Int(center.x)),\(Int(center.y)))"
                )
                return (row, audit.joined(separator: "\n"))
            }
            return (nil, audit.joined(separator: "\n"))
        }

        var rowSearch = visibleNonEditingSubtitleRow()
        var rowSearchAudits: [String] = ["pass=initial\n\(rowSearch.audit)"]
        // Longer drags in BOTH directions expose virtualized rows the first
        // pass never rendered.
        let extraScrollPasses: [(from: CGFloat, to: CGFloat)] = [
            (0.25, 0.95),
            (0.9, 0.08),
            (0.12, 0.99)
        ]
        for (passIndex, pass) in extraScrollPasses.enumerated() where rowSearch.row == nil {
            let scrollbar = app.descendants(matching: .any)["scrollbar.subtitle_editor"].firstMatch
            guard scrollbar.exists else {
                rowSearchAudits.append("pass=extra\(passIndex + 1) scrollbar_missing")
                break
            }
            scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: pass.from)).press(
                forDuration: 0.08,
                thenDragTo: scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: pass.to)),
                withVelocity: .slow,
                thenHoldForDuration: 0.1
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
            assertKeyboardRemainsVisibleWithoutHideEvent(
                app,
                initialHideCount: initialHideCount,
                step: "physical-keyboard-contract-after-subtitle-editor-scroll-pass-\(passIndex + 1)"
            )
            rowSearch = visibleNonEditingSubtitleRow()
            rowSearchAudits.append("pass=extra\(passIndex + 1)\n\(rowSearch.audit)")
        }

        let rowSearchAttachment = XCTAttachment(
            string: rowSearchAudits.joined(separator: "\n---\n")
        )
        rowSearchAttachment.name = "physical-keyboard-contract-non-editing-row-search"
        rowSearchAttachment.lifetime = .keepAlways
        add(rowSearchAttachment)

        let stagedFixtureRow = try XCTUnwrap(
            rowSearch.row,
            "Expected a visible non-editing subtitle-editor row after "
                + "\(rowSearchAudits.count) scroll passes; per-candidate exclusions: "
                + rowSearchAudits.joined(separator: " | ")
        )
        stagedFixtureRow.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        ).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-keyboard-contract-after-subtitle-row-tap"
        )
        let afterRowTapTextInputID = activeTimelineTextInputIdentifier(app, timeout: 5)
        XCTAssertNotEqual(
            afterRowTapTextInputID,
            beforeScrollTextInputID,
            "Tapping a newly visible subtitle row should move the editing target: \(keyboardNavigationDebugSummary(app))"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "physical-keyboard-contract-after-subtitle-scroll-and-row-tap"
        )

        // A zero-distance global-canvas drag is the product's tap route
        // (`DragGesture(minimumDistance: 0)`). Jump far from the current frame
        // and prove that the keyboard never disappears/reappears.
        let globalCanvas = globalCanvasInteractionElement(app)
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Missing interactive global canvas")
        let beforeGlobalTapFrame = try XCTUnwrap(
            globalCanvasPlayheadFrame(app),
            "Missing pre-tap global-canvas frame"
        )
        let totalGlobalFrames = try XCTUnwrap(
            globalCanvasTotalFrames(app),
            "Missing global-canvas total frame count"
        )
        let currentFraction = Double(beforeGlobalTapFrame) / Double(max(totalGlobalFrames, 1))
        let targetFraction: CGFloat = currentFraction < 0.5 ? 0.86 : 0.14
        let globalCanvasTarget = globalCanvas.coordinate(
            withNormalizedOffset: CGVector(dx: targetFraction, dy: 0.5)
        )
        globalCanvasTarget.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-keyboard-contract-after-global-canvas-tap"
        )
        let afterGlobalTapFrame = try XCTUnwrap(
            globalCanvasPlayheadFrame(app),
            "Missing post-tap global-canvas frame"
        )
        XCTAssertGreaterThan(
            abs(afterGlobalTapFrame - beforeGlobalTapFrame),
            max(1, totalGlobalFrames / 5),
            "Global-canvas tap should jump the playhead: before=\(beforeGlobalTapFrame) after=\(afterGlobalTapFrame) total=\(totalGlobalFrames)"
        )
        _ = activeTimelineTextInputIdentifier(app, timeout: 8)
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "physical-keyboard-contract-after-global-canvas-tap"
        )

        playPauseButton.tap()
        XCTAssertTrue(
            waitForElementLabel(playPauseButton, equals: "Pause", timeout: 5),
            "Playback must start while the software keyboard remains visible"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-keyboard-contract-during-playback"
        )

        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        playPauseButton.tap()
        XCTAssertTrue(
            waitForElementLabel(playPauseButton, equals: "Play", timeout: 5),
            "Playback must stop without dismissing the software keyboard"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-keyboard-contract-after-playback-stop"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "physical-keyboard-contract-after-playback-stop"
        )

        let restoredTextInput = app.textViews
            .matching(NSPredicate(format: "hasKeyboardFocus == true"))
            .firstMatch
        XCTAssertTrue(
            restoredTextInput.waitForExistence(timeout: 5),
            "Stopping playback over a subtitle must restore an editable caret target"
        )
        let restoredTextInputID = restoredTextInput.identifier
        restoredTextInput.typeText("Z")

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 5), "Missing pencil terminal-exit button")
        pencil.tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForNonExistence(timeout: 3),
            "Pencil re-tap should dismiss the software keyboard like its hide button"
        )
        let restoredTextInputInactive = expectation(
            for: NSPredicate(format: "exists == false OR hittable == false"),
            evaluatedWith: restoredTextInput
        )
        wait(for: [restoredTextInputInactive], timeout: 2)
        XCTAssertFalse(
            restoredTextInput.exists && restoredTextInput.isHittable,
            "Pencil terminal exit must finish the active editing session"
        )

        let attachment = XCTAttachment(
            string: [
                "initialTextInputID=\(initialTextInputID)",
                "navigationTimeValues=\(navigationTimeValues.sorted())",
                "beforeScrollTextInputID=\(beforeScrollTextInputID)",
                "afterRowTapTextInputID=\(afterRowTapTextInputID)",
                "beforeGlobalTapFrame=\(beforeGlobalTapFrame)",
                "afterGlobalTapFrame=\(afterGlobalTapFrame)",
                "totalGlobalFrames=\(totalGlobalFrames)",
                "restoredTextInputID=\(restoredTextInputID)",
                "initialKeyboardHideCount=\(initialHideCount)",
                "finalKeyboardVisible=\(app.keyboards.firstMatch.exists)"
            ].joined(separator: "\n")
        )
        attachment.name = "physical-soft-keyboard-playback-drag-hide-contract"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPhysicalDeviceSubtitleCaretRestoresAfterManualStopAndNaturalEnd() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON": #"{"invertsTrackpadDirection":false}"#,
                "TAPTION_XCUI_STAGED_MEDIA_FILENAME": "no_audio_fallback_8s.mp4",
                "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME": "subtitle_playback_8s_four_rows.srt",
                "TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME": "no_audio_fallback_8s.mp4",
                "TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME": "subtitle_playback_8s_four_rows.srt",
                "TAPTION_BETA_DEVICE_TEST_DIRECTORY": "Documents/playback-stop",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "8.0"
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        XCTAssertTrue(
            establishSoftwareKeyboardForSubtitleEditing(
                app,
                step: "physical-playback-stop-caret-entry"
            ),
            "Could not enter subtitle editing for the playback-stop caret proof"
        )

        func focusedSubtitleField(timeout: TimeInterval) -> XCUIElement {
            let field = app.textViews
                .matching(
                    NSPredicate(
                        format: "(identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@) AND hasKeyboardFocus == true",
                        "field.subtitle_timeline_text.",
                        "field.subtitle_segment_text.",
                        "field.edit_mode_overlay_text."
                    )
                )
                .firstMatch
            XCTAssertTrue(
                field.waitForExistence(timeout: timeout),
                "Missing focused subtitle field: \(keyboardNavigationDebugSummary(app))"
            )
            return field
        }

        let globalCanvas = globalCanvasInteractionElement(app)
        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 10), "Missing interactive global canvas")
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 10), "Missing footer play button")

        let initialFieldID = focusedSubtitleField(timeout: 10).identifier
        let initialHideCount = keyboardHideCount(app)

        globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        playPauseButton.tap()
        XCTAssertTrue(
            waitForElementLabel(playPauseButton, equals: "Pause", timeout: 3),
            "Playback must start for the manual-stop caret proof"
        )
        XCTAssertTrue(
            app.keyboards.firstMatch.exists,
            "Playback must retain the software keyboard before manual stop"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        playPauseButton.tap()
        XCTAssertTrue(
            waitForElementLabel(playPauseButton, equals: "Play", timeout: 3),
            "Playback must stop for the manual-stop caret proof"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-playback-stop-caret-after-manual-stop"
        )
        let manualStopFieldID = focusedSubtitleField(timeout: 5).identifier
        app.typeText("M")

        globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        playPauseButton.tap()
        XCTAssertTrue(
            waitForElementLabel(playPauseButton, equals: "Pause", timeout: 3),
            "Playback must start for the natural-end caret proof"
        )
        XCTAssertTrue(
            waitForElementLabel(playPauseButton, equals: "Play", timeout: 5),
            "The eight-second fixture must reach natural completion"
        )
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-playback-stop-caret-after-natural-end"
        )
        assertCurrentRunDiagnosticsHaveNoKeyboardDropSignals(
            step: "physical-playback-stop-caret-after-natural-end"
        )
        let naturalEndFieldID = focusedSubtitleField(timeout: 5).identifier
        app.typeText("N")

        let attachment = XCTAttachment(
            string: [
                "initialFieldID=\(initialFieldID)",
                "manualStopFieldID=\(manualStopFieldID)",
                "naturalEndFieldID=\(naturalEndFieldID)",
                "initialKeyboardHideCount=\(initialHideCount)",
                "finalKeyboardVisible=\(app.keyboards.firstMatch.exists)"
            ].joined(separator: "\n")
        )
        attachment.name = "physical-playback-stop-natural-end-caret-contract"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testPhysicalDeviceTouchWidgetShowsCompleteSubtitleAndLiveLineBreak() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "TAPTION_XCUI_STAGED_MEDIA_FILENAME": "no_audio_fallback_8s.mp4",
                "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME": "multiline_shift_enter_preview.srt",
                "TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME": "no_audio_fallback_8s.mp4",
                "TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME": "multiline_shift_enter_preview.srt",
                "TAPTION_BETA_DEVICE_TEST_DIRECTORY": "Documents/touch-widget-multiline",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "8.0"
            ]
        )
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        XCTAssertTrue(
            establishSoftwareKeyboardForSubtitleEditing(
                app,
                step: "physical-touch-widget-live-line-break-entry"
            ),
            "Could not enter subtitle editing for the touch-widget multiline proof"
        )

        let overlayFieldPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@ AND hasKeyboardFocus == true",
            "field.edit_mode_overlay_text."
        )
        let initialField = app.textViews.matching(overlayFieldPredicate).firstMatch
        XCTAssertTrue(
            initialField.waitForExistence(timeout: 10),
            "Missing focused touch-widget subtitle field: \(keyboardNavigationDebugSummary(app))"
        )

        let fieldIdentifier = initialField.identifier
        let initialValue = (initialField.value as? String) ?? ""
        let initialHeight = initialField.frame.height
        XCTAssertTrue(
            initialValue.contains("First subtitle line")
                && initialValue.contains("Second subtitle line")
                && initialValue.contains("\n"),
            "The touch widget must expose the complete authored two-line subtitle: \(initialValue)"
        )

        app.typeText("\nLive line break")

        let updatedField = app.textViews[fieldIdentifier]
        XCTAssertTrue(updatedField.waitForExistence(timeout: 3), "Touch-widget field disappeared after Return")
        let updatedValue = (updatedField.value as? String) ?? ""
        let updatedHeight = updatedField.frame.height
        XCTAssertTrue(
            updatedValue.contains("First subtitle line")
                && updatedValue.contains("Second subtitle line")
                && updatedValue.contains("Live line break")
                && updatedValue.components(separatedBy: "\n").count >= 3,
            "The live Return input did not publish the complete multiline draft: \(updatedValue)"
        )
        XCTAssertGreaterThan(
            updatedHeight,
            initialHeight,
            "The touch-widget subtitle row did not grow from the live line break: before=\(initialHeight) after=\(updatedHeight)"
        )
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The live line break must preserve the software keyboard")
        XCTAssertTrue(
            app.textViews.matching(overlayFieldPredicate).firstMatch.exists,
            "The live line break must preserve the focused edit session"
        )

        let summary = XCTAttachment(
            string: [
                "fieldIdentifier=\(fieldIdentifier)",
                "initialValue=\(initialValue)",
                "updatedValue=\(updatedValue)",
                "initialHeight=\(initialHeight)",
                "updatedHeight=\(updatedHeight)",
                "keyboardVisible=\(app.keyboards.firstMatch.exists)"
            ].joined(separator: "\n")
        )
        summary.name = "physical-touch-widget-complete-live-multiline-contract"
        summary.lifetime = .keepAlways
        add(summary)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "physical-touch-widget-complete-live-multiline"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testPhysicalDeviceTrackpadMultiTouchPinchProof() throws {
        let app = launchAppWithStagedTouchKeyboardFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "0"
            ]
        )

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]

        XCTAssertTrue(trackpad.waitForExistence(timeout: 30), "Missing timeline trackpad for physical multi-touch proof")
        XCTAssertTrue(zoomInButton.waitForExistence(timeout: 30), "Missing zoom widget for physical multi-touch proof")
        let timeLabel = waitForPlayheadTimeLabel(
            app,
            timeout: 30,
            step: "physical-multitouch-pinch"
        )
        establishSoftwareKeyboardForSubtitleEditing(
            app,
            step: "physical-multitouch-pinch-precondition"
        )

        let initialHideCount = keyboardHideCount(app)
        let beforeValue = globalCanvasDebugValue(app, timeout: 10)
        attachKeyboardAuditSnapshot(app, name: "physical-multitouch-pinch-before")

        trackpad.pinch(withScale: 1.8, velocity: 1.0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))
        trackpad.pinch(withScale: 0.72, velocity: -1.0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))

        XCTAssertTrue(app.exists, "App should remain alive after physical multi-touch pinch proof")
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "physical-multitouch-pinch-after"
        )
        let afterValue = globalCanvasDebugValue(app, timeout: 5)
        let summary = XCTAttachment(
            string: [
                "before_global_canvas=\(beforeValue)",
                "after_global_canvas=\(afterValue)",
                "trackpadFrame=\(trackpad.frame)",
                "timeLabel=\(timeLabel.label)",
                "keyboardDebug=\(keyboardNavigationDebugSummary(app))"
            ].joined(separator: "\n")
        )
        summary.name = "physical-multitouch-pinch-summary"
        summary.lifetime = .keepAlways
        add(summary)
    }

    @MainActor
    func testPhysicalDeviceTrackpadTwoFingerSliceReplayProof() throws {
        let app = launchAppWithStagedTrackpadFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "0",
                "TAPTION_XCUI_TRACKPAD_TWO_FINGER_SLICE_REPLAY": "1"
            ]
        )

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        let replayButton = app.buttons["button.trackpad.two_finger_slice_replay"].firstMatch

        XCTAssertTrue(
            app.descendants(matching: .any)["panel.global_canvas"].firstMatch.waitForExistence(timeout: 12),
            "Editor not ready: panel.global_canvas missing"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15),
            "Missing video filename before two-finger slice replay"
        )
        XCTAssertTrue(trackpad.waitForExistence(timeout: 30), "Missing timeline trackpad for physical two-finger slice replay proof")
        XCTAssertTrue(replayButton.waitForExistence(timeout: 10), "Missing two-finger slice replay trigger")

        let beforeValue = globalCanvasDebugValue(app, timeout: 10)
        replayButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))

        XCTAssertTrue(app.exists, "App should remain alive after physical two-finger slice replay proof")
        let afterValue = globalCanvasDebugValue(app, timeout: 5)
        let summary = XCTAttachment(
            string: [
                "before_global_canvas=\(beforeValue)",
                "after_global_canvas=\(afterValue)",
                "trackpadFrame=\(trackpad.frame)",
                "replayButtonFrame=\(replayButton.frame)",
                "keyboardDebug=\(keyboardNavigationDebugSummary(app))"
            ].joined(separator: "\n")
        )
        summary.name = "physical-two-finger-slice-replay-summary"
        summary.lifetime = .keepAlways
        add(summary)
    }

    @MainActor
    func testPhysicalDeviceThemeAIAndNoiseFilterSurfacesAreReachable() throws {
        let app = launchAppWithStagedTrackpadFixture(
            extraEnvironment: [
                "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
            ]
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 20),
            "Missing editor before the shared-theme surface audit"
        )
        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "Missing Settings button")
        settingsButton.tap()

        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 8), "Settings popup did not open")

        let displayCategory = app.buttons["button.settings.category.display"].firstMatch
        XCTAssertTrue(displayCategory.waitForExistence(timeout: 5), "Missing Display category")
        displayCategory.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["picker.settings.accent_theme"].waitForExistence(timeout: 5),
            "Missing theme gallery"
        )
        let customThemeButton = app.buttons["button.settings.accent_theme.custom.edit"].firstMatch
        XCTAssertTrue(customThemeButton.waitForExistence(timeout: 5), "Missing custom-theme editor action")
        customThemeButton.tap()

        let customThemePopup = app.descendants(matching: .any)["popup.settings.custom_theme"].firstMatch
        XCTAssertTrue(customThemePopup.waitForExistence(timeout: 5), "Custom-theme popup did not open")
        XCTAssertTrue(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "row.settings.custom_theme."))
                .firstMatch
                .waitForExistence(timeout: 5),
            "Custom-theme popup did not expose any color rows"
        )
        XCTAssertTrue(
            app.frame.insetBy(dx: -1, dy: -1).contains(customThemePopup.frame),
            "Custom-theme popup must remain inside the iPad viewport: popup=\(customThemePopup.frame) app=\(app.frame)"
        )
        attachDeviceScreenshot(name: "physical-shared-theme-custom-editor")
        app.buttons["button.settings.custom_theme.cancel"].firstMatch.tap()
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 3), "Settings disappeared after canceling theme edit")

        let aiCategory = app.buttons["button.settings.category.ai"].firstMatch
        XCTAssertTrue(aiCategory.waitForExistence(timeout: 5), "Missing AI category")
        aiCategory.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["section.settings.ai"].waitForExistence(timeout: 5),
            "Missing AI settings section"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["row.settings.ai.provider.apple-foundation-models"]
                .waitForExistence(timeout: 5),
            "Missing Apple provider row"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["row.settings.ai.provider.downloaded-local-llm"]
                .waitForExistence(timeout: 5),
            "Missing downloaded-model provider row"
        )
        attachDeviceScreenshot(name: "physical-shared-theme-ai-providers")

        for tab in ["subtitleLearning", "correctionNotes"] {
            let tabButton = app.buttons["button.settings.ai.tab.\(tab)"].firstMatch
            XCTAssertTrue(tabButton.waitForExistence(timeout: 5), "Missing AI tab \(tab)")
            tabButton.tap()
            XCTAssertTrue(
                app.descendants(matching: .any)["section.settings.ai.\(tab)"].waitForExistence(timeout: 5),
                "AI tab \(tab) did not publish its content section"
            )
            attachDeviceScreenshot(name: "physical-shared-theme-ai-\(tab)")
        }

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.08)).tap()
        XCTAssertTrue(settingsPanel.waitForNonExistence(timeout: 5), "Settings popup did not dismiss")

        let autoCaptionButton = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(autoCaptionButton.waitForExistence(timeout: 8), "Missing Auto Caption button")
        autoCaptionButton.tap()
        let autoCaptionPopup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertTrue(autoCaptionPopup.waitForExistence(timeout: 5), "Auto Caption popup did not open")
        let vadTab = app.buttons["button.video_analysis.tab.vad"].firstMatch
        XCTAssertTrue(vadTab.waitForExistence(timeout: 5), "Missing VAD tab")
        vadTab.tap()
        XCTAssertFalse(
            app.buttons["button.video_analysis.tab.noise_filter"].exists,
            "Noise Filter must not remain as a separate tab"
        )

        for identifier in [
            "group.audio_enhancement",
            "toggle.audio_enhancement.webrtc-audio-processing",
            "toggle.audio_enhancement.taption-clear-voice",
            "slider.audio_enhancement.webrtc-audio-processing.noise_reduction",
            "slider.audio_enhancement.webrtc-audio-processing.speech_enhancement",
            "slider.audio_enhancement.taption-clear-voice.noise_reduction",
            "slider.audio_enhancement.taption-clear-voice.speech_enhancement"
        ] {
            let control = app.descendants(matching: .any)[identifier].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 5), "Missing Noise Filter control \(identifier)")
            for _ in 0..<8 where !autoCaptionPopup.frame.intersects(control.frame) {
                autoCaptionPopup.swipeUp()
            }
            XCTAssertTrue(
                autoCaptionPopup.frame.intersects(control.frame),
                "Noise Filter control must stay within the scrollable popup surface: \(identifier)=\(control.frame) popup=\(autoCaptionPopup.frame)"
            )
        }
        attachDeviceScreenshot(name: "physical-shared-theme-noise-filter")
    }

    @MainActor
    func testNoiseFilterIndependentEngineControls() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launchAppForRealDocumentPicker()
        attachDeviceScreenshot(name: "NSF908C002-editor-before-menu")
        let menu = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true"), object: menu
        )], timeout: 10), .completed)
        menu.tap()
        let vad = app.buttons["button.video_analysis.tab.vad"].firstMatch
        XCTAssertTrue(vad.waitForExistence(timeout: 5))
        vad.tap()
        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 30))
        let scroll = popup.scrollViews.firstMatch
        XCTAssertTrue(scroll.exists)
        func scrollSettingsUp() {
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.85))
                .press(forDuration: 0.1, thenDragTo:
                    scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.2)))
        }
        attachDeviceScreenshot(name: "NSF908C002-vad-before-scroll")
        for engine in ["webrtc-audio-processing", "taption-clear-voice"] {
            let isWebRTC = engine == "webrtc-audio-processing"
            let toggle = app.descendants(matching: .any)["toggle.audio_enhancement.\(engine)"].firstMatch
            for _ in 0..<8 where !scroll.frame.contains(toggle.frame) { scrollSettingsUp() }
            attachDeviceScreenshot(name: "NSF908C002-\(engine)-scrolled")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "NSF908C002-\(engine)-accessibility"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            let toggleFrame = toggle.frame
            let appFrame = app.frame
            let toggleCenter = app.coordinate(withNormalizedOffset: CGVector(
                dx: toggleFrame.midX / appFrame.width,
                dy: toggleFrame.midY / appFrame.height
            ))
            if (toggle.value as? String)?.lowercased() == "on" { toggleCenter.tap() }
            let noise = app.sliders["slider.audio_enhancement.\(engine).noise_reduction"].firstMatch
            let speech = app.sliders["slider.audio_enhancement.\(engine).speech_enhancement"].firstMatch
            XCTAssertEqual(noise.isEnabled, isWebRTC)
            XCTAssertFalse(speech.isEnabled)
            if isWebRTC { XCTAssertEqual(noise.value as? String, "0") }
            toggleCenter.tap()
            XCTAssertEqual((toggle.value as? String)?.lowercased(), "on")
            XCTAssertTrue(noise.isEnabled)
            XCTAssertTrue(speech.isEnabled)
            for _ in 0..<8 where !scroll.frame.contains(speech.frame) { scrollSettingsUp() }
            XCTAssertTrue(scroll.frame.contains(noise.frame))
            XCTAssertTrue(scroll.frame.contains(speech.frame))
            noise.adjust(toNormalizedSliderPosition: 0)
            XCTAssertEqual(noise.value as? String, isWebRTC ? "0" : "1")
            if isWebRTC {
                XCTAssertEqual((toggle.value as? String)?.lowercased(), "off")
                XCTAssertFalse(speech.isEnabled)
                toggleCenter.tap()
                XCTAssertEqual((toggle.value as? String)?.lowercased(), "on")
                XCTAssertTrue(speech.isEnabled)
            }
            speech.adjust(toNormalizedSliderPosition: 1)
            XCTAssertEqual(speech.value as? String, "10")
            let stepCount = isWebRTC ? 5 : 4
            for step in 1...stepCount {
                let position = isWebRTC ? CGFloat(step) / 5 : CGFloat(step - 1) / 3
                noise.adjust(toNormalizedSliderPosition: position)
                XCTAssertEqual(noise.value as? String, String(step))
                XCTAssertEqual(speech.value as? String, "10", "Noise steps must not change speech enhancement")
            }
            attachDeviceScreenshot(name: "NSF908C002-\(engine)-controls")
        }
        XCTAssertEqual((app.descendants(matching: .any)["toggle.audio_enhancement.webrtc-audio-processing"].firstMatch.value as? String)?.lowercased(), "on")
        XCTAssertEqual((app.descendants(matching: .any)["toggle.audio_enhancement.taption-clear-voice"].firstMatch.value as? String)?.lowercased(), "on")
    }

    @MainActor
    func testPhysicalDeviceWebRTCAPMNoiseSuppressionVAD() throws {
        let app = launchAppWithStagedTrackpadFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "0"
            ]
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 30),
            "Video fixture did not load"
        )

        // Menu merge: 영상 분석 is a TAB of the 자동 자막 menu now, so the run
        // starts from the one merged entry point.
        let videoAnalysisButton = app.descendants(matching: .any)["button.stt_recognition"].firstMatch
        XCTAssertTrue(videoAnalysisButton.waitForExistence(timeout: 10), "Missing Auto Caption menu button")
        videoAnalysisButton.tap()
        app.buttons["button.video_analysis.tab.vad"].firstMatch.tap()

        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        let scroll = popup.scrollViews.firstMatch
        let noiseSuppressionToggle = app.descendants(matching: .any)[
            "toggle.audio_enhancement.webrtc-audio-processing"
        ].firstMatch
        let noiseReductionSlider = app.descendants(matching: .any)[
            "slider.audio_enhancement.webrtc-audio-processing.noise_reduction"
        ].firstMatch
        let startButton = app.descendants(matching: .any)["button.waveform_vad_run.start"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Missing VAD popup")
        for _ in 0..<12 where !noiseSuppressionToggle.isHittable { scroll.swipeUp() }
        XCTAssertTrue(noiseSuppressionToggle.waitForExistence(timeout: 5), "Missing WebRTC APM toggle")
        XCTAssertTrue(noiseReductionSlider.waitForExistence(timeout: 5), "Missing WebRTC noise reduction level")
        XCTAssertEqual(noiseSuppressionToggle.value as? String, "on", "WebRTC APM must default to level 5")

        noiseSuppressionToggle.tap()
        XCTAssertEqual(noiseSuppressionToggle.value as? String, "off", "WebRTC APM toggle did not turn off")
        XCTAssertEqual(noiseReductionSlider.value as? String, "0", "WebRTC APM off must set noise reduction to 0")
        noiseSuppressionToggle.tap()
        XCTAssertEqual(noiseSuppressionToggle.value as? String, "on", "WebRTC APM toggle did not restore a nonzero level")
        attachDeviceScreenshot(name: "webrtc-apm-vad-toggle-on")

        for _ in 0..<12 where !startButton.isHittable { scroll.swipeDown() }
        startButton.tap()
        XCTAssertFalse(popup.waitForExistence(timeout: 2), "Start should dismiss the VAD popup")
        waitForWaveformVADToFinish(app)
        XCTAssertTrue(app.exists, "App stopped during WebRTC APM VAD analysis")

        videoAnalysisButton.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Could not reopen VAD popup")
        XCTAssertEqual(
            noiseSuppressionToggle.value as? String,
            "on",
            "WebRTC APM selection did not persist after analysis"
        )
        let loadStateValue = popup.value as? String ?? ""
        XCTAssertTrue(loadStateValue.hasPrefix("loaded "), "APM VAD did not produce loaded speech ranges: \(loadStateValue)")
        XCTAssertTrue(loadStateValue.contains("APM Noise Suppression"), "APM detector provenance missing: \(loadStateValue)")
        attachDeviceScreenshot(name: "webrtc-apm-vad-completed")

        let summary = XCTAttachment(
            string: [
                "webrtc_noise_reduction=nonzero",
                "cut_analysis=separate_tab",
                "vad_completed=true",
                "load_state=\(loadStateValue)"
            ].joined(separator: "\n")
        )
        summary.name = "webrtc-apm-vad-summary"
        summary.lifetime = .keepAlways
        add(summary)
    }

    @MainActor
    func testPhysicalDeviceCutAnalysisContinuesAfterBackgrounding() throws {
        let precision = ProcessInfo.processInfo.environment[
            "TAPTION_XCUI_CUT_ANALYSIS_BACKGROUND_PRECISION"
        ] ?? "10"
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_CUT_ANALYSIS_BENCHMARK_PRECISION": precision,
                "TAPTION_BACKGROUND_ANALYSIS_PROOF": "1",
                "TAPTION_CUT_ANALYSIS_GROUND_TRUTH_VIDEO_ID":
                    "taption-controlled-4k-flow-ladder-v3.mp4",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "video_analysis",
                "TAPTION_BETA_DEVICE_TEST_DIRECTORY":
                    "Library/Caches/TaptionBetaDeviceTest/background-cut-v132",
                "TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME":
                    "taption-controlled-4k-flow-ladder-v3.mp4",
                "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME":
                    "beta-device-test-cut-analysis-background.jsonl"
            ]
        )

        let progress = app.descendants(matching: .any)["progress.stt_recognition"].firstMatch
        XCTAssertTrue(
            progress.waitForExistence(timeout: 30),
            "Cut analysis did not start before backgrounding"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: Date().addingTimeInterval(420))
        app.activate()

        XCTAssertFalse(
            progress.exists,
            "Cut analysis was still running when the app returned to foreground"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 15),
            "Editor did not return after backgrounding"
        )
        XCTAssertGreaterThan(
            visibleNLEClipCount(app),
            1,
            "Cut analysis failed instead of publishing cuts after backgrounding"
        )
    }

    @MainActor
    func testPhysicalDeviceSTTContinuesAfterBackgrounding() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "TAPTION_BACKGROUND_ANALYSIS_PROOF": "1",
                "TAPTION_BACKGROUND_ANALYSIS_COMPONENT": "stt",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "stt_whisper_recognition",
                "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME":
                    "beta-device-test-stt-background.jsonl"
            ]
        )
        XCTAssertNotNil(
            waitForBetaDeviceStatus(app, expected: "stt_background_started", timeout: 180),
            "STT did not enter its running state"
        )
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: Date().addingTimeInterval(420))
        app.activate()
        let status = app.descendants(matching: .any)["status.beta_device_test"].firstMatch
        XCTAssertEqual(
            status.value as? String,
            "stt_background_completed",
            "STT had not completed before foreground return"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 15)
        )
    }

    @MainActor
    func testPhysicalDeviceVADContinuesAfterBackgrounding() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "TAPTION_BACKGROUND_ANALYSIS_PROOF": "1",
                "TAPTION_BACKGROUND_ANALYSIS_COMPONENT": "vad",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "video_analysis",
                "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME":
                    "beta-device-test-vad-background.jsonl"
            ]
        )
        XCTAssertNotNil(
            waitForBetaDeviceStatus(app, expected: "vad_background_started", timeout: 60),
            "VAD did not enter its running state"
        )
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: Date().addingTimeInterval(240))
        app.activate()
        let status = app.descendants(matching: .any)["status.beta_device_test"].firstMatch
        XCTAssertEqual(
            status.value as? String,
            "vad_background_completed",
            "VAD had not completed before foreground return"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 15)
        )
    }

    @MainActor
    func testPhysicalDeviceSpeakerRecognitionContinuesAfterBackgrounding() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "TAPTION_BACKGROUND_ANALYSIS_PROOF": "1",
                "TAPTION_BACKGROUND_ANALYSIS_COMPONENT": "speaker",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "speaker_diarization",
                "TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE":
                    "on_device_acoustic_window_cluster_v2",
                "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME":
                    "beta-device-test-speaker-background.jsonl"
            ]
        )
        XCTAssertNotNil(
            waitForBetaDeviceStatus(app, expected: "speaker_background_started", timeout: 60),
            "Speaker recognition did not enter its running state"
        )
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: Date().addingTimeInterval(420))
        app.activate()
        let status = app.descendants(matching: .any)["status.beta_device_test"].firstMatch
        XCTAssertEqual(
            status.value as? String,
            "speaker_background_completed",
            "Speaker recognition had not completed before foreground return"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 15)
        )
    }

    @MainActor
    func testPhysicalDeviceAutoTranslationContinuesAfterBackgrounding() throws {
        let app = launchAppWithStagedBetaDeviceFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "TAPTION_BACKGROUND_ANALYSIS_PROOF": "1",
                "TAPTION_BACKGROUND_ANALYSIS_COMPONENT": "translation",
                "TAPTION_BETA_DEVICE_TEST_PLAN": "translation_background",
                "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME":
                    "beta-device-test-translation-background.jsonl"
            ]
        )
        XCTAssertNotNil(
            waitForBetaDeviceStatus(
                app,
                expected: "translation_background_started",
                timeout: 60
            ),
            "Auto Translation did not enter its running state"
        )
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: Date().addingTimeInterval(240))
        app.activate()
        let status = app.descendants(matching: .any)["status.beta_device_test"].firstMatch
        XCTAssertEqual(
            status.value as? String,
            "translation_background_completed",
            "Auto Translation had not completed before foreground return"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 15)
        )
    }

    @MainActor
    func testPhysicalDeviceVideoAnalysisMenuAndStorageAudit() throws {
        let app = launchAppWithStagedTrackpadFixture(
            extraEnvironment: [
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "0",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "TAPTION_XCUI_TRACKPAD_TWO_FINGER_SLICE_REPLAY": "1"
            ]
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 30),
            "Video fixture did not load"
        )

        // The forced English launch must expose the merged Auto Caption entry.
        let videoAnalysisButton = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(videoAnalysisButton.waitForExistence(timeout: 10), "Missing bottom Auto Caption button")
        XCTAssertEqual(videoAnalysisButton.label, "Auto Caption", "Bottom merged menu title was not renamed")
        videoAnalysisButton.tap()

        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        let vadTab = app.buttons["button.video_analysis.tab.vad"].firstMatch
        let cutTab = app.buttons["button.video_analysis.tab.cut"].firstMatch
        let saveButton = app.buttons["button.auto_caption_menu.save"].firstMatch
        let startButton = app.buttons["button.waveform_vad_run.start"].firstMatch

        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Missing merged Auto Caption menu")
        XCTAssertTrue(
            app.buttons["button.video_analysis.tab.auto_caption"].exists,
            "Missing merged Auto Caption tab"
        )
        XCTAssertTrue(vadTab.exists && cutTab.exists, "Missing VAD/Cut Analysis tabs")
        XCTAssertTrue(
            app.buttons["toggle.auto_caption_menu.auto_caption"].exists,
            "Missing Auto Caption feature gate"
        )
        vadTab.tap()
        XCTAssertTrue(saveButton.exists && startButton.exists, "Save and Start must be separate controls")
        XCTAssertTrue(
            app.buttons["toggle.auto_caption_menu.vad"].exists,
            "Missing VAD feature gate"
        )
        XCTAssertFalse(
            app.buttons["toggle.waveform_vad_run.auto_cut"].exists,
            "VAD must not duplicate the Cut Analysis control"
        )
        attachDeviceScreenshot(name: "kpd069-a1-a2-vad-tab")

        saveButton.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 2), "Save should persist settings without starting or dismissing")
        XCTAssertFalse(app.descendants(matching: .any)["popup.waveform_vad_progress"].exists, "Save unexpectedly started VAD")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.08)).tap()

        videoAnalysisButton.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Could not reopen video-analysis popup")
        vadTab.tap()
        let vadOnlyClipCountBefore = visibleNLEClipCount(app)
        startButton.tap()
        XCTAssertFalse(popup.waitForExistence(timeout: 2), "Start should dismiss the popup and run VAD")
        waitForWaveformVADToFinish(app)
        RunLoop.current.run(until: Date().addingTimeInterval(8))
        let vadOnlyClipCountAfter = visibleNLEClipCount(app)
        XCTAssertLessThanOrEqual(
            vadOnlyClipCountAfter,
            vadOnlyClipCountBefore,
            "VAD-only mode unexpectedly split clips"
        )

        videoAnalysisButton.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Could not reopen video-analysis popup for cut analysis")
        XCTAssertTrue(
            activateVideoAnalysisTab(
                "button.video_analysis.tab.cut",
                contentIdentifier: "toggle.auto_caption_menu.cut_analysis",
                in: app,
                timeout: 8
            ),
            "Missing Cut Analysis feature gate"
        )
        XCTAssertTrue(app.buttons["button.waveform_vad_run.clip_analysis"].waitForExistence(timeout: 5), "Cut-analysis tab did not activate")
        setClipAnalysisPrecision(app, target: 10)
        attachDeviceScreenshot(name: "kpd069-a4-cut-precision-plus10")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 30), "Fixture did not reload after persistence relaunch")
        let relaunchedVideoAnalysisButton = app.buttons["button.stt_recognition"].firstMatch
        let popupReopenDeadline = Date().addingTimeInterval(10)
        while Date() < popupReopenDeadline, !popup.exists {
            if relaunchedVideoAnalysisButton.exists, relaunchedVideoAnalysisButton.isHittable {
                relaunchedVideoAnalysisButton.tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        XCTAssertTrue(popup.exists, "Video-analysis popup did not reopen after relaunch")
        XCTAssertTrue(
            activateVideoAnalysisTab(
                "button.video_analysis.tab.cut",
                contentIdentifier: "button.waveform_vad_run.clip_analysis",
                in: app,
                timeout: 8
            ),
            "Could not reactivate the Cut Analysis tab after relaunch"
        )
        XCTAssertTrue(app.staticTexts["+10"].waitForExistence(timeout: 5), "Clip-analysis precision did not persist across relaunch")

        let analyzeButton = app.buttons["button.waveform_vad_run.clip_analysis"].firstMatch
        analyzeButton.tap()
        waitForClipAnalysisToFinish(app, screenshotName: "kpd069-a5-cut-progress-plus10")
        let highPrecisionClipCount = visibleNLEClipCount(app)

        app.terminate()
        app.launch()
        XCTAssertTrue(
            app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 30),
            "Fixture did not reload before -10 analysis"
        )
        let lowPrecisionPopupDeadline = Date().addingTimeInterval(10)
        while Date() < lowPrecisionPopupDeadline, !popup.exists {
            if videoAnalysisButton.exists, videoAnalysisButton.isHittable {
                videoAnalysisButton.tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Could not reopen video-analysis popup for -10 analysis")
        XCTAssertTrue(
            activateVideoAnalysisTab(
                "button.video_analysis.tab.cut",
                contentIdentifier: "button.waveform_vad_run.clip_analysis",
                in: app,
                timeout: 8
            ),
            "Could not reactivate the Cut Analysis tab for -10 analysis"
        )
        setClipAnalysisPrecision(app, target: -10)
        attachDeviceScreenshot(name: "kpd069-a4-cut-precision-minus10")
        app.buttons["button.waveform_vad_run.clip_analysis"].firstMatch.tap()
        waitForClipAnalysisToFinish(app, screenshotName: "kpd069-a5-cut-progress-minus10")
        let lowPrecisionClipCount = visibleNLEClipCount(app)
        XCTAssertGreaterThan(
            highPrecisionClipCount,
            lowPrecisionClipCount,
            "Higher precision should detect more cuts than lower precision"
        )

        videoAnalysisButton.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Could not reopen video-analysis popup for rerun")
        XCTAssertTrue(
            activateVideoAnalysisTab(
                "button.video_analysis.tab.cut",
                contentIdentifier: "button.waveform_vad_run.clip_analysis",
                in: app,
                timeout: 8
            ),
            "Could not reactivate the Cut Analysis tab for rerun"
        )
        app.buttons["button.waveform_vad_run.clip_analysis"].firstMatch.tap()
        waitForClipAnalysisToFinish(app, screenshotName: "kpd068-v3-cut-rerun-progress")
        let rerunClipCount = visibleNLEClipCount(app)
        XCTAssertGreaterThan(rerunClipCount, 1, "Cut-analysis rerun did not split the timeline")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.08)).tap()
        let replayButton = app.buttons["button.trackpad.two_finger_slice_replay"].firstMatch
        XCTAssertTrue(replayButton.waitForExistence(timeout: 8), "Missing two-finger slice replay control")
        replayButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        XCTAssertTrue(app.exists, "App stopped responding after two-finger slice replay")
        attachDeviceScreenshot(name: "kpd068-c1-slice-replay-result")

        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Missing Settings button for storage audit")
        settingsButton.tap()
        let systemTab = app.buttons["button.settings.category.system"].firstMatch
        XCTAssertTrue(systemTab.waitForExistence(timeout: 5), "Missing System settings tab")
        systemTab.tap()
        let sendLogsButton = app.buttons["button.settings.send_logs"].firstMatch
        XCTAssertTrue(sendLogsButton.waitForExistence(timeout: 5), "Missing Send Logs button")
        sendLogsButton.tap()
        let logReadyAlert = app.alerts["Log Queued"].firstMatch
        let logFailedAlert = app.alerts["Log Export Failed"].firstMatch
        let logExportDeadline = Date().addingTimeInterval(60)
        while Date() < logExportDeadline, !logReadyAlert.exists, !logFailedAlert.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        if logReadyAlert.exists {
            attachDeviceScreenshot(name: "kpd070-s1-storage-audit-log-ready")
            logReadyAlert.buttons["OK"].tap()
        } else {
            XCTAssertTrue(logFailedAlert.exists, "Diagnostics log package did not produce a terminal result")
            XCTAssertTrue(
                logFailedAlert.staticTexts.matching(
                    NSPredicate(format: "label CONTAINS %@", "iCloud Drive is unavailable")
                ).firstMatch.exists,
                "Diagnostics export failed for an unexpected reason"
            )
            attachDeviceScreenshot(name: "kpd070-s1-storage-audit-icloud-unavailable")
            logFailedAlert.buttons["OK"].tap()
        }

        let summary = XCTAttachment(
            string: [
                "vad_only_clip_count_before=\(vadOnlyClipCountBefore)",
                "vad_only_clip_count_after=\(vadOnlyClipCountAfter)",
                "high_precision_clip_count=\(highPrecisionClipCount)",
                "low_precision_clip_count=\(lowPrecisionClipCount)",
                "rerun_clip_count=\(rerunClipCount)"
            ].joined(separator: "\n")
        )
        summary.name = "kpd068-kpd069-kpd070-device-summary"
        summary.lifetime = .keepAlways
        add(summary)
    }

    @MainActor
    func testPadVideoSideWidgetsShareTrailingMarginCenterline() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_PRELOAD_VIDEO_PATH": repositoryFixturePath("no_audio_fallback_8s.mp4"),
                "AISS_PRELOAD_SRT_PATH": repositoryFixturePath("no_audio_fallback_8s.srt")
            ]
        )

        let controls = [
            app.buttons["button.video.close"].firstMatch,
            app.descendants(matching: .any)["button.video_panel.mute_toggle"].firstMatch,
            app.descendants(matching: .any)["slider.video_panel.volume"].firstMatch,
            app.buttons["button.video_panel.fullscreen"].firstMatch
        ]
        for control in controls {
            XCTAssertTrue(
                control.waitForExistence(timeout: 12),
                "Missing video side-rail control: \(control.identifier)"
            )
        }
        // Owner 2026-09-16: the video panel's `?` badge is deleted — its guide
        // lives in the main Help screen with every other feature.
        XCTAssertFalse(
            app.buttons["button.context_help.videoPlayer"].firstMatch.exists,
            "The video-player help badge was removed and must not come back"
        )

        let expectedCenterX = controls[3].frame.midX
        let frameSummary = controls
            .map { "\($0.identifier)=\($0.frame)" }
            .joined(separator: " | ")
        for control in controls {
            XCTAssertEqual(
                control.frame.midX,
                expectedCenterX,
                accuracy: 1,
                "Video side-rail controls must share the live black-margin midpoint: \(frameSummary)"
            )
        }

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "video-side-widget-shared-centerline"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testVideoPanelVolumeSliderCanBeDragged() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )

        let filenameLabel = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(filenameLabel.waitForExistence(timeout: 12), "Missing filename label (video loaded check)")


        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider on loaded video player")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "video-player-volume-slider-drag"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testRealVideoWaveformLoads() throws {
        let app = launchAppWithLocalFixture()

        let editorScreen = app.otherElements["screen.editor"].firstMatch
        XCTAssertTrue(editorScreen.waitForExistence(timeout: 8), "Missing screen.editor")

        let waveformPanel = app.otherElements.matching(NSPredicate(format: "label == %@", "Waveform")).firstMatch
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertFalse(
            app.staticTexts["No waveform loaded."].exists,
            "Waveform panel should not fall back to the empty state for the local fixture"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "real-video-waveform-loaded"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testInternalSTT2ModelSurfaceIsAvailableInAutoCaptionPopup() throws {
        // Admin mode was removed (owner 2026-07-29): the internal STT2
        // surface now follows the compile-time build channel, so this lane no
        // longer needs an in-memory override. Physical runs keep their staged
        // media contract; Simulator runs use the repository fixture.
        let environment = [
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
            "TAPTION_BETA_DEVICE_TEST_PLAN": "touch_keyboard_fixture",
            "TAPTION_BETA_DEVICE_TEST_DURATION": "60",
            "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
        ]
        let app = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedBetaDeviceFixture(extraEnvironment: environment)
            : launchAppWithLocalFixture(extraEnvironment: environment)

        let sttButton = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(sttButton.waitForExistence(timeout: 12), "Missing Auto Caption button")
        XCTAssertTrue(sttButton.isHittable, "Auto Caption button should be hittable")
        sttButton.tap()

        let popup = app.otherElements["popup.stt_recognition"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 3), "Auto Caption popup did not open")
        XCTAssertTrue(popup.buttons["Download"].exists, "Missing Download action")
        XCTAssertTrue(popup.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Small Multilingual")).firstMatch.exists)
        XCTAssertTrue(popup.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Medium Multilingual")).firstMatch.exists)
        XCTAssertTrue(popup.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Large Multilingual")).firstMatch.exists)
        // Owner 2026-07-29: one unified model list, slots decided by selection
        // order. The "Use STT2" switch and the separate "STT2 Turbo Whisper
        // Model" group are intentionally gone; full comparison stays.
        XCTAssertFalse(
            popup.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", "Use STT2"))
                .firstMatch.exists,
            "Use STT2 switch should be removed"
        )
        XCTAssertFalse(
            popup.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] %@", "STT2 Turbo Whisper"))
                .firstMatch.exists,
            "STT2 Turbo Whisper Model section should be removed"
        )
        // Owner 2026-08-04 item 3: same switch, renamed to "STT2 교차 검증".
        XCTAssertTrue(
            popup.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", "STT2 Cross-Validation"))
                .firstMatch.exists,
            "STT2 Cross-Validation must stay available"
        )
        XCTAssertTrue(
            popup.buttons["row.stt_model.large_v3_turbo_stt2"].exists,
            "Turbo model must appear in the single unified model list"
        )
        XCTAssertGreaterThanOrEqual(popup.buttons.matching(NSPredicate(format: "label == %@", "Download")).count, 4)
        XCTAssertGreaterThanOrEqual(popup.buttons.matching(NSPredicate(format: "label == %@", "Cancel")).count, 4)
        XCTAssertGreaterThanOrEqual(popup.buttons.matching(NSPredicate(format: "label == %@", "Delete")).count, 4)

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "whisper-menu-subtitle-track"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testBottomSTTRecognitionMenuOpensAsEditorPopup() throws {
        let environment = [
            "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
            "TAPTION_BETA_DEVICE_TEST_PLAN": "touch_keyboard_fixture",
            "TAPTION_BETA_DEVICE_TEST_DURATION": "60",
            "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0"
        ]
        let app = usesPhysicalDeviceStagedFixture
            ? launchAppWithStagedBetaDeviceFixture(extraEnvironment: environment)
            : launchAppWithLocalFixture(extraEnvironment: environment)

        let sttButton = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(sttButton.waitForExistence(timeout: 20), "Missing bottom STT button")
        let hittableDeadline = Date().addingTimeInterval(5)
        while Date() < hittableDeadline, !sttButton.isHittable {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertTrue(sttButton.isHittable, "Bottom STT button should be hittable")

        sttButton.tap()

        let popup = app.otherElements["popup.stt_recognition"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 3), "STT should open as editor popup")
        let appleSpeechModel = popup.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "Apple SpeechTranscriber"))
            .firstMatch
        XCTAssertTrue(
            appleSpeechModel.waitForExistence(timeout: 3),
            "Missing Apple SpeechTranscriber recognition model"
        )
        #if targetEnvironment(simulator)
        XCTAssertFalse(
            appleSpeechModel.isEnabled,
            "Apple SpeechTranscriber should remain unavailable in Simulator"
        )
        #else
        if #available(iOS 26.0, *) {
            XCTAssertTrue(
                appleSpeechModel.isEnabled,
                "Apple SpeechTranscriber should be enabled on iOS 26 or later"
            )
        } else {
            XCTAssertFalse(
                appleSpeechModel.isEnabled,
                "Apple SpeechTranscriber should be disabled before iOS 26"
            )
        }
        #endif
        XCTAssertTrue(popup.buttons["Download"].exists, "Missing Download action in STT popup")
        XCTAssertTrue(popup.buttons["Cancel"].exists, "Missing Cancel action in STT popup")
        XCTAssertTrue(popup.buttons["Delete"].exists, "Missing Delete action in STT popup")
        XCTAssertTrue(
            popup.buttons["button.stt_popup.start"].exists,
            "Missing Start action in STT popup"
        )
        XCTAssertTrue(
            app.buttons["button.auto_caption_menu.stop"].exists,
            "Missing Stop action in Auto Caption popup"
        )
        XCTAssertFalse(app.buttons["Download Model"].exists, "Bottom STT should not use the native menu item style")

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "bottom-stt-recognition-popup"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testAutoCaptionPreparationProgressCreepsAndCapturesFrames() throws {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_FORCE_MODEL_STORAGE_FIXTURE"] = "1"
        app.launchEnvironment["TAPTION_DISABLE_WHISPER_EDITOR_READY_PREWARM"] = "1"
        app.launchEnvironment["TAPTION_XCUI_WHISPER_PREPARATION_HOLD_SECONDS"] = "5.0"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["panel.global_canvas"].waitForExistence(timeout: 15),
            "Missing editor before Auto Caption progress proof"
        )
        let sttButton = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(sttButton.waitForExistence(timeout: 8), "Missing Auto Caption button")
        sttButton.tap()

        let popup = app.otherElements["popup.stt_recognition"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 3), "Auto Caption popup did not open")
        let startButton = popup.buttons["button.stt_popup.start"].firstMatch
        XCTAssertTrue(startButton.waitForExistence(timeout: 3), "Missing Auto Caption Start action")
        XCTAssertTrue(startButton.isEnabled, "Auto Caption Start action is disabled for the installed model fixture")
        startButton.tap()

        let progress = app.descendants(matching: .any)["progress.stt_recognition"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5), "Recognition progress did not become visible")

        var samples: [Double] = []
        for index in 0..<4 {
            if let fraction = accessibilityProgressFraction(progress) {
                samples.append(fraction)
            }
            let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screenshot.name = "auto-caption-preparation-progress-\(index)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        }

        XCTAssertGreaterThanOrEqual(samples.count, 3, "Missing readable progress samples: \(samples)")
        XCTAssertEqual(samples, samples.sorted(), "Preparation progress regressed: \(samples)")
        XCTAssertGreaterThan(
            Set(samples.map { Int(($0 * 1_000).rounded()) }).count,
            1,
            "Preparation progress remained visually fixed: \(samples)"
        )

        let payload: [String: Any] = [
            "event": "auto_caption_preparation_progress_series",
            "samples": samples,
            "monotonic": samples == samples.sorted(),
            "distinct_sample_count": Set(samples).count
        ]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
        let seriesAttachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        seriesAttachment.name = "auto-caption-preparation-progress-series"
        seriesAttachment.lifetime = .keepAlways
        add(seriesAttachment)

        let stopButton = app.buttons["button.auto_caption_menu.stop"].firstMatch
        if stopButton.isHittable {
            stopButton.tap()
        }
    }

    private func accessibilityProgressFraction(_ element: XCUIElement) -> Double? {
        let raw = String(describing: element.value ?? element.label)
        guard let number = raw.split(whereSeparator: { !$0.isNumber && $0 != "." })
            .compactMap({ Double($0) })
            .first else {
            return nil
        }
        return number > 1 ? number / 100 : number
    }

    @MainActor
    func testTemporaryStorageClearReclaimsManagedCaches() throws {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["TAPTION_DISABLE_WHISPER_EDITOR_READY_PREWARM"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["panel.global_canvas"].waitForExistence(timeout: 15),
            "Missing editor before storage cleanup proof"
        )
        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        settingsButton.tap()

        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings popup did not open")
        let systemCategory = app.buttons["button.settings.category.system"].firstMatch
        XCTAssertTrue(systemCategory.waitForExistence(timeout: 3), "Missing System settings category")
        systemCategory.tap()

        let refresh = app.buttons["button.settings.temporary_storage.refresh"].firstMatch
        for _ in 0..<6 where !refresh.exists {
            settingsPanel.swipeUp()
        }
        XCTAssertTrue(refresh.waitForExistence(timeout: 3), "Missing Temporary Storage refresh action")
        refresh.tap()

        let usage = app.staticTexts["label.settings.temporary_storage.usage"].firstMatch
        XCTAssertTrue(usage.waitForExistence(timeout: 5), "Missing Temporary Storage usage label")
        let before = usage.label
        let beforeScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        beforeScreenshot.name = "temporary-storage-before-clear"
        beforeScreenshot.lifetime = .keepAlways
        add(beforeScreenshot)

        let clear = app.buttons["button.settings.temporary_storage.clear"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 3), "Missing Temporary Storage clear action")
        clear.tap()

        let changed = NSPredicate(format: "label != %@", before)
        expectation(for: changed, evaluatedWith: usage)
        waitForExpectations(timeout: 45)
        let after = usage.label
        let afterScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        afterScreenshot.name = "temporary-storage-after-clear"
        afterScreenshot.lifetime = .keepAlways
        add(afterScreenshot)

        let payload = try JSONSerialization.data(
            withJSONObject: [
                "event": "temporary_storage_clear_visual_proof",
                "before": before,
                "after": after
            ],
            options: [.prettyPrinted, .sortedKeys]
        )
        let attachment = XCTAttachment(data: payload, uniformTypeIdentifier: "public.json")
        attachment.name = "temporary-storage-clear-series"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertNotEqual(before, after, "Temporary Storage usage did not change after Clear")
    }

    @MainActor
    func testDeleteUnusedWhisperModelsReclaimsStorage() throws {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["TAPTION_DISABLE_WHISPER_EDITOR_READY_PREWARM"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["panel.global_canvas"].waitForExistence(timeout: 15),
            "Missing editor before model storage cleanup proof"
        )
        let settingsButton = app.descendants(matching: .any)["button.settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        settingsButton.tap()
        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 5), "Settings popup did not open")
        let systemCategory = app.buttons["button.settings.category.system"].firstMatch
        XCTAssertTrue(systemCategory.waitForExistence(timeout: 3), "Missing System settings category")
        systemCategory.tap()

        let deleteUnused = app.buttons["button.settings.model_storage.delete_unused"].firstMatch
        for _ in 0..<6 where !deleteUnused.exists {
            settingsPanel.swipeUp()
        }
        XCTAssertTrue(deleteUnused.waitForExistence(timeout: 3), "Missing Delete Unused Models action")
        XCTAssertTrue(deleteUnused.isEnabled, "No unused installed model is available for cleanup proof")
        let usage = app.staticTexts["label.settings.model_storage.usage"].firstMatch
        XCTAssertTrue(usage.waitForExistence(timeout: 3), "Missing Model Storage usage label")
        let before = usage.label
        let beforeScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        beforeScreenshot.name = "model-storage-before-delete-unused"
        beforeScreenshot.lifetime = .keepAlways
        add(beforeScreenshot)

        deleteUnused.tap()
        expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: usage)
        waitForExpectations(timeout: 45)
        let after = usage.label
        let afterScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        afterScreenshot.name = "model-storage-after-delete-unused"
        afterScreenshot.lifetime = .keepAlways
        add(afterScreenshot)

        let payload = try JSONSerialization.data(
            withJSONObject: [
                "event": "unused_whisper_model_storage_clear_visual_proof",
                "before": before,
                "after": after
            ],
            options: [.prettyPrinted, .sortedKeys]
        )
        let attachment = XCTAttachment(data: payload, uniformTypeIdentifier: "public.json")
        attachment.name = "unused-whisper-model-storage-clear-series"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertNotEqual(before, after, "Model Storage usage did not change after deleting unused models")
    }

    @MainActor
    func testSelectIPadDownloadsVideoByPrefix() throws {
        let prefixes = downloadsVideoPrefixCandidates()
        XCTAssertFalse(prefixes.isEmpty, "TAPTION_XCUI_DOWNLOADS_VIDEO_PREFIXES resolved to an empty prefix list")
        let app = launchAppForRealDocumentPicker()

        let fileButton = app.descendants(matching: .any)["button.openFiles"].firstMatch
        let fallbackFileButton = app.buttons[openFileTitle].firstMatch
        if fileButton.waitForExistence(timeout: 5) {
            fileButton.tap()
        } else {
            XCTAssertTrue(fallbackFileButton.waitForExistence(timeout: 5), "Missing File button")
            fallbackFileButton.tap()
        }

        var pickerApps = waitForDocumentPicker(primary: app, timeout: 10)
        tapDocumentPickerDownloadsLocation(in: pickerApps)
        pickerApps = foregroundDocumentPickerApps(primary: app)

        let matchedPrefix = tapDownloadsVideoByPrefix(prefixes, in: pickerApps, timeout: 20)
            ?? searchAndTapDownloadsVideo(prefixes: prefixes, in: pickerApps, timeout: 20)
        XCTAssertNotNil(
            matchedPrefix,
            "Could not select an iPad Downloads video by prefixes: \(prefixes.joined(separator: " | "))"
        )

        _ = app.wait(for: .runningForeground, timeout: 20)
        let filenameLabel = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(
            waitForDownloadsFilename(prefixes: prefixes, in: app, timeout: 20),
            "Video was not loaded after selecting Downloads file; matchedPrefix=\(matchedPrefix ?? "nil")"
        )

        let proof = XCTAttachment(
            string: "prefixes=\(prefixes.joined(separator: " | "))\nmatched_prefix=\(matchedPrefix ?? "nil")\nfilename_label=\(filenameLabel.label)"
        )
        proof.name = "ipad-downloads-video-picker-proof"
        proof.lifetime = .keepAlways
        add(proof)

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "ipad-downloads-video-selected"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func downloadsVideoPrefixCandidates() -> [String] {
        let defaultPrefixes = "디자인_주행성능_안정성까지|디자인, 주행 성능, 안정성까지|디자인"
        let rawValue = physicalDeviceStagedEnvironmentValue(
            "TAPTION_XCUI_DOWNLOADS_VIDEO_PREFIXES",
            defaultValue: physicalDeviceStagedEnvironmentValue(
                "TAPTION_XCUI_DOWNLOADS_VIDEO_PREFIX",
                defaultValue: defaultPrefixes
            )
        )
        let rawCandidates = rawValue
            .split(separator: "|", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var candidates: [String] = []
        for candidate in rawCandidates {
            if !candidates.contains(candidate) {
                candidates.append(candidate)
            }
            let spacedCandidate = candidate.replacingOccurrences(of: "_", with: " ")
            if spacedCandidate != candidate, !candidates.contains(spacedCandidate) {
                candidates.append(spacedCandidate)
            }
        }
        return candidates
    }

    private func waitForDownloadsFilename(
        prefixes: [String],
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let filenameLabel = app.descendants(matching: .any)["label.video.filename"].firstMatch
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if filenameLabel.exists,
               prefixes.contains(where: { !$0.isEmpty && filenameLabel.label.contains($0) }) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return false
    }

    private func documentPickerCandidateApps(primary app: XCUIApplication) -> [XCUIApplication] {
        [
            app,
            XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp"),
            XCUIApplication(bundleIdentifier: "com.apple.DocumentManager")
        ]
    }

    private func foregroundDocumentPickerApps(primary app: XCUIApplication) -> [XCUIApplication] {
        documentPickerCandidateApps(primary: app).filter {
            $0 === app || $0.state == .runningForeground
        }
    }

    private func waitForDocumentPicker(primary app: XCUIApplication, timeout: TimeInterval = 8) -> [XCUIApplication] {
        let candidates = documentPickerCandidateApps(primary: app)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let foregroundApps = candidates.filter { $0 === app || $0.state == .runningForeground }
            if foregroundApps.contains(where: { pickerChromeExists(in: $0) }) {
                return foregroundApps
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return foregroundDocumentPickerApps(primary: app)
    }

    private func pickerChromeExists(in app: XCUIApplication) -> Bool {
        let chromeLabels = [
            "Browse",
            "Recents",
            "Downloads",
            "Search",
            "둘러보기",
            "최근 항목",
            "다운로드",
            "검색"
        ]
        return chromeLabels.contains { label in
            app.descendants(matching: .any)[label].firstMatch.exists
        } || app.searchFields.firstMatch.exists
    }

    private func tapDocumentPickerDownloadsLocation(in apps: [XCUIApplication]) {
        _ = tapFirstMatchingLabel(["Browse", "둘러보기"], in: apps, timeout: 1)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        _ = tapFirstMatchingLabel(["Downloads", "다운로드"], in: apps, timeout: 1.5)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    }

    private func tapFirstMatchingLabel(
        _ labels: [String],
        in apps: [XCUIApplication],
        timeout: TimeInterval
    ) -> Bool {
        for label in labels {
            let predicate = NSPredicate(format: "label == %@ OR identifier == %@ OR value == %@", label, label, label)
            for app in apps {
                let element = app.descendants(matching: .any).matching(predicate).firstMatch
                if tapElementIfAvailable(element, timeout: timeout) {
                    return true
                }
            }
        }
        return false
    }

    private func tapDownloadsVideoByPrefix(
        _ prefixes: [String],
        in apps: [XCUIApplication],
        timeout: TimeInterval
    ) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let matchedPrefix = tapVisibleDownloadsVideoByPrefix(prefixes, in: apps, perQueryTimeout: 0.6) {
                return matchedPrefix
            }
            if !swipeScrollableDocumentPickerContent(in: apps) {
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        return nil
    }

    private func tapVisibleDownloadsVideoByPrefix(
        _ prefixes: [String],
        in apps: [XCUIApplication],
        perQueryTimeout: TimeInterval
    ) -> String? {
        for prefix in prefixes {
            let predicate = NSPredicate(
                format: "label CONTAINS %@ OR identifier CONTAINS %@ OR value CONTAINS %@",
                prefix,
                prefix,
                prefix
            )
            for app in apps {
                let fileView = app.collectionViews["File View"].firstMatch
                guard fileView.exists else { continue }
                let element = fileView.descendants(matching: .cell).matching(predicate).firstMatch
                guard element.waitForExistence(timeout: perQueryTimeout),
                      element.isEnabled,
                      element.isHittable else {
                    continue
                }
                element.tap()
                return prefix
            }
        }
        return nil
    }

    private func searchAndTapDownloadsVideo(
        prefixes: [String],
        in apps: [XCUIApplication],
        timeout: TimeInterval
    ) -> String? {
        guard let searchText = prefixes.first else { return nil }
        for app in apps {
            let searchField = app.searchFields.firstMatch
            if tapElementIfAvailable(searchField, timeout: 1.5) {
                searchField.typeText(searchText)
                activateDocumentPickerSearchSuggestion(searchText, in: apps)
                return tapDownloadsVideoByPrefix(prefixes, in: apps, timeout: timeout)
            }
        }
        if tapFirstMatchingLabel(["Search", "검색"], in: apps, timeout: 1.5) {
            for app in apps {
                let searchField = app.searchFields.firstMatch
                if tapElementIfAvailable(searchField, timeout: 2) {
                    searchField.typeText(searchText)
                    activateDocumentPickerSearchSuggestion(searchText, in: apps)
                    return tapDownloadsVideoByPrefix(prefixes, in: apps, timeout: timeout)
                }
            }
        }
        return nil
    }

    private func activateDocumentPickerSearchSuggestion(
        _ searchText: String,
        in apps: [XCUIApplication]
    ) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        let predicate = NSPredicate(format: "label CONTAINS %@", searchText)
        for app in apps {
            let suggestion = app.buttons.matching(predicate).firstMatch
            guard suggestion.exists, suggestion.isHittable else { continue }
            suggestion.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.8))
            return
        }
    }

    private func swipeScrollableDocumentPickerContent(in apps: [XCUIApplication]) -> Bool {
        for app in apps {
            let fileView = app.collectionViews["File View"].firstMatch
            if fileView.exists && fileView.isHittable {
                fileView.swipeUp()
                return true
            }
            let scrollables = [
                app.tables.firstMatch,
                app.scrollViews.firstMatch
            ]
            for scrollable in scrollables where scrollable.exists && scrollable.isHittable {
                scrollable.swipeUp()
                return true
            }
        }
        return false
    }

    private func activateVideoAnalysisTab(
        _ identifier: String,
        contentIdentifier: String,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let content = app.descendants(matching: .any)[contentIdentifier].firstMatch
            if content.exists {
                return true
            }
            let tab = app.buttons[identifier].firstMatch
            if tab.exists {
                if tab.isHittable {
                    tab.tap()
                } else {
                    tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        }
        return app.descendants(matching: .any)[contentIdentifier].firstMatch.exists
    }

    private func tapElementIfAvailable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        guard element.waitForExistence(timeout: timeout) else { return false }
        if element.isHittable {
            element.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        return true
    }

    private func formattedBenchmark(_ value: Double) -> String {
        String(format: "%.3f", value)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
