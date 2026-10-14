import CryptoKit
import XCTest

// Mac-side Help-screenshot CAPTURE HOST (DEX-176), XCUITest half.
//
// The app-side runner (KPD-179, HelpScreenshotScenarioRunner.swift) drives the
// real editor into a Help slide's exact state when launched with
// `TAPTION_HELP_SHOT=<imageName>`, then stamps the root view's ACCESSIBILITY
// IDENTIFIER `help.shot.ready.<imageName>` (crop region in the accessibility
// VALUE). This test waits on that real marker (never a fixed sleep), reads the
// crop region, crops the screenshot to it, and writes `<imageName>.png` into a
// STAGING dir plus a ready-to-move `<imageName>.imageset`.
//
// It FAILS CLOSED — never emits a PNG under a real imageName — on: marker
// timeout, a blank / near-uniform frame, a zero-area or out-of-bounds crop, or a
// duplicate-content capture (md5 collision with an already-staged shot).
//
// Driven by `Scripts/capture_help_screenshots.sh`, which sets one scenario per
// process. `xcodebuild test` only forwards env vars carrying the `TEST_RUNNER_`
// prefix into this runner process, so the driver exports each key as
// `TEST_RUNNER_HELP_SHOT_*` and xcodebuild strips the prefix; the test reads the
// unprefixed names below. A bare `export` never reaches this process.
//   HELP_SHOT_REQUESTED         sentinel: capture was explicitly requested, so a
//                               missing HELP_SHOT_IMAGE is a hard failure, not a
//                               skip (guards against the contract not arriving)
//   HELP_SHOT_IMAGE             the imageName to capture (marker suffix)
//   HELP_SHOT_MARKER_ID         `help.shot.ready.<imageName>` (optional; derived)
//   HELP_SHOT_LAUNCH_ENV_JSON   JSON dict of launch env to apply to the app
//   HELP_SHOT_OUTPUT_DIR        staging dir for the PNG + imageset
//   HELP_SHOT_MARKER_TIMEOUT    marker waitForExistence timeout seconds
final class HelpScreenshotCaptureUITests: XCTestCase {
    private let markerPrefix = "help.shot.ready."

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testCaptureRequestedHelpScreenshot() throws {
        let env = ProcessInfo.processInfo.environment

        // The driver (capture_help_screenshots.sh) always forwards
        // HELP_SHOT_REQUESTED=1 (via TEST_RUNNER_HELP_SHOT_REQUESTED) when it
        // invokes this test as part of a capture run. Its presence means "you
        // MUST capture" — so a missing/blank HELP_SHOT_IMAGE is a hard failure,
        // never a silent skip that xcodebuild would report as SUCCEEDED. Its
        // absence means an ordinary full-suite run picked this test up
        // incidentally; there is nothing to capture, so we skip (a legitimate
        // no-op) rather than fail the suite.
        let requested = (env["HELP_SHOT_REQUESTED"] ?? "").isEmpty == false
        let imageNameRaw = env["HELP_SHOT_IMAGE"] ?? ""
        guard !imageNameRaw.isEmpty else {
            if requested {
                XCTFail("Capture was requested (HELP_SHOT_REQUESTED set) but HELP_SHOT_IMAGE is missing/blank — the driver contract did not reach the test runner. Fail closed; no PNG written.")
                return
            }
            throw XCTSkip("HELP_SHOT_IMAGE not set and capture not requested; this test is driven by capture_help_screenshots.sh")
        }
        let imageName = imageNameRaw
        let markerID = env["HELP_SHOT_MARKER_ID"] ?? (markerPrefix + imageName)
        let outputDir = env["HELP_SHOT_OUTPUT_DIR"]
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("HelpScreenshots/staging").path
        let markerTimeout = TimeInterval(env["HELP_SHOT_MARKER_TIMEOUT"] ?? "30") ?? 30

        let app = launchApp(imageName: imageName, launchEnvJSON: env["HELP_SHOT_LAUNCH_ENV_JSON"])

        // 1. Wait on the REAL accessibility marker (not a sleep). The runner
        // stamps `help.shot.ready.<imageName>` once the exact scene is staged.
        let marker = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@", markerID))
            .firstMatch
        XCTAssertTrue(
            marker.waitForExistence(timeout: markerTimeout),
            "Marker \(markerID) never appeared within \(markerTimeout)s — the runner did not stage \(imageName). Fail closed; no PNG written."
        )

        // 2. Read + validate the crop region from the marker's accessibility value.
        let cropRegionRaw = (marker.value as? String) ?? ""
        XCTAssertFalse(
            cropRegionRaw.isEmpty,
            "Marker \(markerID) exposed an empty crop region value. Fail closed."
        )
        guard let region = HelpCropRegion(rawValue: cropRegionRaw) else {
            XCTFail("Unknown crop region \(cropRegionRaw) for \(imageName). Fail closed.")
            return
        }

        // 3. Capture the full screen and crop to the region.
        let screenshot = XCUIScreen.main.screenshot()
        guard let fullImage = screenshot.image.cgImage else {
            XCTFail("Screenshot produced no cgImage for \(imageName). Fail closed.")
            return
        }
        let fullWidth = fullImage.width
        let fullHeight = fullImage.height
        XCTAssertTrue(fullWidth > 0 && fullHeight > 0, "Zero-size screenshot for \(imageName). Fail closed.")

        // 3a. Blank / near-uniform frame guard on the FULL frame (a solid launch
        // screen or an all-black capture must never be emitted).
        XCTAssertFalse(
            imageIsNearUniform(fullImage),
            "Captured frame for \(imageName) is blank / near-uniform. Fail closed."
        )

        // 3b. Zero-area / out-of-bounds crop guard.
        let cropRect = region.pixelRect(imageWidth: fullWidth, imageHeight: fullHeight)
        XCTAssertTrue(
            cropRect.width >= 1 && cropRect.height >= 1,
            "Crop region \(cropRegionRaw) resolved to a zero-area rect for \(imageName). Fail closed."
        )
        let bounds = CGRect(x: 0, y: 0, width: fullWidth, height: fullHeight)
        XCTAssertTrue(
            bounds.contains(cropRect),
            "Crop region \(cropRegionRaw) (\(cropRect)) is out of screen bounds \(bounds) for \(imageName). Fail closed."
        )
        guard let cropped = fullImage.cropping(to: cropRect) else {
            XCTFail("Cropping failed for \(imageName) region \(cropRegionRaw). Fail closed.")
            return
        }
        XCTAssertFalse(
            imageIsNearUniform(cropped),
            "Cropped region \(cropRegionRaw) for \(imageName) is blank / near-uniform. Fail closed."
        )

        // 4. Encode PNG.
        guard let pngData = pngData(from: cropped) else {
            XCTFail("PNG encoding failed for \(imageName). Fail closed.")
            return
        }

        // 4a. Duplicate-content guard: an identical md5 to an already-staged shot
        // means two scenarios captured the same pixels — a wrong-screen capture.
        let digest = Insecure.MD5.hash(data: pngData).map { String(format: "%02x", $0) }.joined()
        if let clash = existingStagedShotWithDigest(digest, in: outputDir, excluding: imageName) {
            XCTFail("Capture for \(imageName) is byte-identical (md5 \(digest)) to already-staged \(clash) — wrong-screen / stale capture. Fail closed.")
            return
        }

        // 5. Write the staged PNG + a ready-to-move imageset.
        try writeStagedOutputs(imageName: imageName, pngData: pngData, outputDir: outputDir)

        let attachment = XCTAttachment(data: pngData, uniformTypeIdentifier: "public.png")
        attachment.name = "help-screenshot-\(imageName)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Records only a marker-ready in-app state. The shell host and this test
    /// use three files as a handshake so `simctl recordVideo` never captures
    /// SpringBoard or the launch screen:
    ///
    /// 1. test launches the app, waits for the real scenario marker, writes ready;
    /// 2. shell starts recording, writes recording;
    /// 3. test drives a visible app interaction, writes done.
    @MainActor
    func testRecordRequestedHelpTutorialClip() throws {
        let env = ProcessInfo.processInfo.environment
        guard (env["HELP_CLIP_REQUESTED"] ?? "").isEmpty == false else {
            throw XCTSkip("HELP_CLIP_REQUESTED not set; this test is driven by capture_help_tutorial.sh")
        }
        let imageName = try XCTUnwrap(env["HELP_SHOT_IMAGE"], "HELP_SHOT_IMAGE is required")
        let markerID = env["HELP_SHOT_MARKER_ID"] ?? (markerPrefix + imageName)
        let markerTimeout = TimeInterval(env["HELP_SHOT_MARKER_TIMEOUT"] ?? "30") ?? 30
        let recordSeconds = max(2, TimeInterval(env["HELP_CLIP_RECORD_SECONDS"] ?? "6") ?? 6)
        let signalDirectory: URL
        if let folder = env["HELP_CLIP_SIGNAL_RELATIVE_DIR"] {
            let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
            guard !folder.isEmpty,
                  folder.rangeOfCharacter(from: allowed.inverted) == nil else {
                XCTFail("HELP_CLIP_SIGNAL_RELATIVE_DIR must be a single cache folder name")
                return
            }
            // Xcode may reinstall the runner into a different container. Resolve
            // the current sandbox here instead of retaining a host-probed UUID.
            let caches = try XCTUnwrap(FileManager.default.urls(
                for: .cachesDirectory, in: .userDomainMask
            ).first)
            signalDirectory = caches.appendingPathComponent(folder, isDirectory: true)
        } else {
            let signalPath = try XCTUnwrap(env["HELP_CLIP_SIGNAL_DIR"], "HELP_CLIP_SIGNAL_DIR is required")
            signalDirectory = URL(fileURLWithPath: signalPath, isDirectory: true)
        }
        let readyURL = signalDirectory.appendingPathComponent("ready")
        let recordingURL = signalDirectory.appendingPathComponent("recording")
        let doneURL = signalDirectory.appendingPathComponent("done")
        try FileManager.default.createDirectory(at: signalDirectory, withIntermediateDirectories: true)

        let app = launchApp(imageName: imageName, launchEnvJSON: env["HELP_SHOT_LAUNCH_ENV_JSON"])
        let marker = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@", markerID))
            .firstMatch
        XCTAssertTrue(
            marker.waitForExistence(timeout: markerTimeout),
            "Marker \(markerID) never appeared; clip capture refuses launch or stale UI"
        )
        XCTAssertEqual(app.state, .runningForeground, "Target app is not foreground at clip-ready time")

        let before = try validatedFullScreenPNG(named: "\(imageName)-clip-before")
        try Data().write(to: readyURL, options: .atomic)
        defer { try? Data().write(to: doneURL, options: .atomic) }

        XCTAssertTrue(
            waitForFile(recordingURL, timeout: markerTimeout),
            "Recorder acknowledgement never arrived for \(imageName)"
        )
        let deadline = Date().addingTimeInterval(max(1.5, recordSeconds - 0.5))
        try driveTutorialInteraction(imageName: imageName, marker: marker, in: app, until: deadline)
        let after = try validatedFullScreenPNG(named: "\(imageName)-clip-after")
        XCTAssertNotEqual(
            Insecure.MD5.hash(data: before),
            Insecure.MD5.hash(data: after),
            "The requested marker-ready interaction stayed pixel-identical; the clip is invalid"
        )

        let beforeAttachment = XCTAttachment(data: before, uniformTypeIdentifier: "public.png")
        beforeAttachment.name = "help-clip-before-\(imageName)"
        beforeAttachment.lifetime = .keepAlways
        add(beforeAttachment)
        let afterAttachment = XCTAttachment(data: after, uniformTypeIdentifier: "public.png")
        afterAttachment.name = "help-clip-after-\(imageName)"
        afterAttachment.lifetime = .keepAlways
        add(afterAttachment)
    }

    @MainActor
    private func driveTutorialInteraction(
        imageName: String,
        marker: XCUIElement,
        in app: XCUIApplication,
        until deadline: Date
    ) throws {
        if imageName == "help-tutorial-02-open-media" {
            try completeHelpTutorialFilesImport(in: app)
            return
        }
        if imageName == "help-tutorial-01-welcome" {
            let open = app.descendants(matching: .any)["button.openVideo"].firstMatch
            if open.waitForExistence(timeout: 2), open.isHittable {
                open.tap()
            }
            RunLoop.current.run(until: deadline)
            return
        } else {
            let play = app.descendants(matching: .any)["button.video.playPause"].firstMatch
            if play.exists, play.isHittable { play.tap() }
        }

        var directionIsForward = true
        while Date() < deadline {
            let startX: CGFloat = directionIsForward ? 0.72 : 0.28
            let endX: CGFloat = directionIsForward ? 0.28 : 0.72
            marker.coordinate(withNormalizedOffset: CGVector(dx: startX, dy: 0.72))
                .press(
                    forDuration: 0.15,
                    thenDragTo: marker.coordinate(withNormalizedOffset: CGVector(dx: endX, dy: 0.72)),
                    withVelocity: .slow,
                    thenHoldForDuration: 0.05
                )
            directionIsForward.toggle()
            RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(0.2)))
        }
    }

    @MainActor
    private func completeHelpTutorialFilesImport(in app: XCUIApplication) throws {
        let openFiles = app.descendants(matching: .any)["button.openFiles"].firstMatch
        guard openFiles.waitForExistence(timeout: 10), openFiles.isHittable else {
            XCTFail("Step 2 Files action is unavailable; no Photos substitute is accepted")
            throw NSError(domain: "HelpTutorialFilesImport", code: 0,
                          userInfo: [NSLocalizedDescriptionKey: "Home Files action is missing"])
        }
        openFiles.tap()

        let importFiles = app.descendants(matching: .any)[
            "button.batch_caption_queue.import.open_files"
        ].firstMatch
        guard importFiles.waitForExistence(timeout: 10), importFiles.isHittable else {
            XCTFail("Step 2 Files import row did not appear")
            throw NSError(domain: "HelpTutorialFilesImport", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Files import row is missing"])
        }
        importFiles.tap()

        let pickerApps = waitForHelpDocumentPicker(primary: app, timeout: 15)
        guard !pickerApps.isEmpty else {
            XCTFail("Step 2 system Files picker did not appear")
            throw NSError(domain: "HelpTutorialFilesImport", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Files picker is missing"])
        }

        guard tapHelpFilesPickerItem(named: ["Browse", "둘러보기"], in: pickerApps, timeout: 10),
              tapHelpFilesPickerItem(
                named: ["On My iPad", "On My iPhone", "나의 iPad", "나의 iPhone"],
                in: pickerApps,
                timeout: 10
              ),
              tapHelpFilesPickerItem(named: ["Taption Tests"], in: pickerApps, timeout: 10),
              tapHelpFilesPickerItem(named: ["Help28OpenMedia"], in: pickerApps, timeout: 10) else {
            XCTFail("Step 2 could not navigate Files to the staged Taption Tests fixture folder")
            throw NSError(domain: "HelpTutorialFilesImport", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "Staged fixture folder is unavailable in Files"])
        }

        guard tapHelpFilesPickerItem(
            named: ["no_audio_fallback_8s.mp4", "no_audio_fallback_8s"],
            in: pickerApps,
            timeout: 20
        ) else {
            XCTFail("Step 2 video was not selected from the Files picker")
            throw NSError(domain: "HelpTutorialFilesImport", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "Files video item is unavailable"])
        }

        let open = firstHelpPickerElement(
            labels: ["Open", "열기"],
            in: pickerApps,
            matching: .button
        )
        guard let open, open.waitForExistence(timeout: 10), open.isEnabled, open.isHittable else {
            XCTFail("Step 2 Files picker did not offer an enabled Open action")
            throw NSError(domain: "HelpTutorialFilesImport", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: "Files Open action is unavailable"])
        }
        open.tap()

        let expectedVideo = "no_audio_fallback_8s.mp4"
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        guard filename.waitForExistence(timeout: 30) else {
            XCTFail("Step 2 Files import did not load the selected video")
            throw NSError(domain: "HelpTutorialFilesImport", code: 6,
                          userInfo: [NSLocalizedDescriptionKey: "Imported video filename is missing"])
        }
        XCTAssertTrue(
            filesPickerValue(filename.label, matches: expectedVideo),
            "Step 2 Files source mismatch: expected=\(expectedVideo), actual=\(filename.label)"
        )

        for cue in ["Fallback subtitle", "Edit without waveform"] {
            let cueText = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS[c] %@", cue)
            ).firstMatch
            XCTAssertTrue(
                cueText.waitForExistence(timeout: 20),
                "Step 2 same-stem SRT sidecar cue was not imported: \(cue)"
            )
        }
    }

    private func waitForHelpDocumentPicker(
        primary app: XCUIApplication,
        timeout: TimeInterval
    ) -> [XCUIApplication] {
        let candidates = [
            XCUIApplication(bundleIdentifier: "com.apple.DocumentManager.DockFolderViewService"),
            XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp"),
            XCUIApplication(bundleIdentifier: "com.apple.DocumentManager"),
            app
        ]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if candidates.contains(where: { helpDocumentPickerChromeExists(in: $0) }) {
                return candidates
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return []
    }

    private func helpDocumentPickerChromeExists(in app: XCUIApplication) -> Bool {
        if app.collectionViews["File View"].firstMatch.exists { return true }
        let cancel = app.buttons.matching(
            NSPredicate(format: "label IN %@", ["Cancel", "취소"])
        ).firstMatch
        let browse = app.descendants(matching: .any).matching(
            NSPredicate(format: "label IN %@", ["Browse", "Recents", "둘러보기", "최근 항목"])
        ).firstMatch
        return cancel.exists && (browse.exists || app.searchFields.firstMatch.exists)
    }

    private func tapHelpFilesPickerItem(
        named labels: [String],
        in apps: [XCUIApplication],
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for picker in apps where helpDocumentPickerChromeExists(in: picker) {
                let item = firstHelpPickerElement(labels: labels, in: [picker], matching: .any)
                if let item, item.exists, item.isEnabled, item.isHittable {
                    item.tap()
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        return false
    }

    private func firstHelpPickerElement(
        labels: [String],
        in apps: [XCUIApplication],
        matching type: XCUIElement.ElementType
    ) -> XCUIElement? {
        for picker in apps {
            let query = type == .any ? picker.descendants(matching: .any) : picker.descendants(matching: type)
            let exact = query.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
            if exact.exists { return exact }
            if let stem = labels.last, stem.contains("no_audio") {
                let contains = picker.descendants(matching: .cell).matching(
                    NSPredicate(format: "label CONTAINS[c] %@", stem)
                ).firstMatch
                if contains.exists { return contains }
            }
        }
        return nil
    }

    private func filesPickerValue(_ actual: String, matches expected: String) -> Bool {
        let normalized = actual
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let expected = expected.lowercased()
        let stem = URL(fileURLWithPath: expected).deletingPathExtension().lastPathComponent
        return normalized == expected || normalized == stem || normalized.hasSuffix("/" + expected)
    }

    private func waitForFile(_ url: URL, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: url.path) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return false
    }

    private func validatedFullScreenPNG(named name: String) throws -> Data {
        let screenshot = XCUIScreen.main.screenshot()
        let image = try XCTUnwrap(screenshot.image.cgImage, "Screenshot produced no cgImage for \(name)")
        XCTAssertFalse(imageIsNearUniform(image), "Screenshot for \(name) is blank or near-uniform")
        return try XCTUnwrap(pngData(from: image), "PNG encoding failed for \(name)")
    }

    // MARK: - App launch

    @MainActor
    private func launchApp(imageName: String, launchEnvJSON: String?) -> XCUIApplication {
        // HLP916T001: the Help-screenshot force-state seams
        // (`TAPTION_HELP_SHOT` -> `runHelpScreenshotScenarioIfRequested`, and the
        // `help.shot.ready.*` accessibility marker) live in
        // `Taption/test/HelpScreenshotScenarioRunner.swift`, which is a
        // membership EXCEPTION on the plain `Taption` app target
        // (`project.pbxproj`, "Exceptions for \"Taption\" folder in \"Taption\"
        // target"). `TaptionUITests` depends on and therefore defaults to
        // `Taption.app`, so `XCUIApplication()` launches an app that cannot
        // publish the marker — every capture then fails closed with "marker not
        // reached". The seams are compiled into `Taption Tests`, which renders
        // the same chrome-free `ContentView()` when
        // `TAPTION_XCUI_EDITOR_HOST=1` (see `TaptionTestsApp.swift`).
        //
        // The host is therefore chosen explicitly and can be overridden.
        let hostBundleID = ProcessInfo.processInfo.environment["HELP_SHOT_HOST_BUNDLE_ID"]
            ?? "com.taption.studio.tests"
        let app = XCUIApplication(bundleIdentifier: hostBundleID)
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        // Deterministic internal-channel launch; the runtime hook is
        // internal-channel + DEBUG gated (runHelpScreenshotScenarioIfRequested).
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        if let json = launchEnvJSON,
           let data = json.data(using: .utf8),
           let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: String] {
            for (key, value) in dict {
                app.launchEnvironment[key] = value
            }
        }
        // Always request the shot, even if the JSON already carries it.
        app.launchEnvironment["TAPTION_HELP_SHOT"] = imageName
        let language = ProcessInfo.processInfo.environment["HELP_SHOT_LANGUAGE"] ?? "en"
        let locale = language == "ko" ? "ko_KR" : "en_US"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(\(language))", "-AppleLocale", locale])
        app.launch()
        return app
    }

    // MARK: - Staging output

    private func writeStagedOutputs(imageName: String, pngData: Data, outputDir: String) throws {
        let fm = FileManager.default
        let stagingURL = URL(fileURLWithPath: outputDir, isDirectory: true)
        try fm.createDirectory(at: stagingURL, withIntermediateDirectories: true)

        // Stable flat PNG (what the driver checks for and Dex inspects).
        let flatPNG = stagingURL.appendingPathComponent("\(imageName).png")
        try pngData.write(to: flatPNG, options: .atomic)

        // Ready-to-move imageset so Dex just copies the folder into
        // Assets.xcassets after visual inspection.
        let imagesetURL = stagingURL.appendingPathComponent("\(imageName).imageset", isDirectory: true)
        try fm.createDirectory(at: imagesetURL, withIntermediateDirectories: true)
        let scaledPNG = imagesetURL.appendingPathComponent("\(imageName)@2x.png")
        try pngData.write(to: scaledPNG, options: .atomic)
        let contents = """
        {
          "images" : [
            { "idiom" : "universal", "scale" : "1x" },
            { "idiom" : "universal", "filename" : "\(imageName)@2x.png", "scale" : "2x" },
            { "idiom" : "universal", "scale" : "3x" }
          ],
          "info" : { "author" : "xcode", "version" : 1 }
        }
        """
        try contents.write(
            to: imagesetURL.appendingPathComponent("Contents.json"),
            atomically: true,
            encoding: .utf8
        )
    }

    private func existingStagedShotWithDigest(_ digest: String, in outputDir: String, excluding imageName: String) -> String? {
        let fm = FileManager.default
        let stagingURL = URL(fileURLWithPath: outputDir, isDirectory: true)
        guard let entries = try? fm.contentsOfDirectory(at: stagingURL, includingPropertiesForKeys: nil) else {
            return nil
        }
        for entry in entries where entry.pathExtension == "png" {
            let other = entry.deletingPathExtension().lastPathComponent
            if other == imageName { continue }
            guard let data = try? Data(contentsOf: entry) else { continue }
            let otherDigest = Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
            if otherDigest == digest { return other }
        }
        return nil
    }

    // MARK: - Pixel helpers

    private func pngData(from cgImage: CGImage) -> Data? {
        let uiImage = UIImage(cgImage: cgImage)
        return uiImage.pngData()
    }

    /// True when almost every sampled pixel matches the top-left pixel — a blank
    /// / solid / near-uniform frame that must never be emitted.
    private func imageIsNearUniform(_ cgImage: CGImage) -> Bool {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return true }

        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return false
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        func sample(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) {
            let offset = y * bytesPerRow + x * bytesPerPixel
            return (pixels[offset], pixels[offset + 1], pixels[offset + 2])
        }

        let base = sample(0, 0)
        let gridX = 32
        let gridY = 32
        var samples = 0
        var differing = 0
        let tolerance: Int = 12
        for gy in 0..<gridY {
            for gx in 0..<gridX {
                let x = min(width - 1, gx * width / gridX)
                let y = min(height - 1, gy * height / gridY)
                let (r, g, b) = sample(x, y)
                samples += 1
                if abs(Int(r) - Int(base.0)) > tolerance
                    || abs(Int(g) - Int(base.1)) > tolerance
                    || abs(Int(b) - Int(base.2)) > tolerance {
                    differing += 1
                }
            }
        }
        guard samples > 0 else { return true }
        let differingFraction = Double(differing) / Double(samples)
        // Fewer than 1% of samples differing from the corner → treat as uniform.
        return differingFraction < 0.01
    }
}

// MARK: - Crop regions

/// Mirrors `HelpScreenshotCropRegion` (the runner publishes the rawValue as the
/// marker's accessibility value). Each region maps to a normalized rect of the
/// iPad-landscape editor; Dex visually inspects and re-crops as needed, so these
/// are legibility hints, not pixel-exact contracts. Origin is top-left.
private enum HelpCropRegion: String {
    case fullScreen
    case homeMenu
    case topGlobalCanvas
    case timelineStrip
    case bottomEditMenu
    case videoPreview
    case centerPopup
    case leftPanel
    case rightPanel
    case settingsPanel
    case floatingKeyboard

    /// Normalized rect (x, y, w, h) in 0...1, top-left origin.
    private var normalized: (CGFloat, CGFloat, CGFloat, CGFloat) {
        switch self {
        case .fullScreen: return (0.0, 0.0, 1.0, 1.0)
        case .homeMenu: return (0.0, 0.0, 1.0, 1.0)
        case .topGlobalCanvas: return (0.0, 0.06, 1.0, 0.16)
        case .timelineStrip: return (0.0, 0.60, 1.0, 0.32)
        case .bottomEditMenu: return (0.0, 0.86, 1.0, 0.14)
        case .videoPreview: return (0.0, 0.10, 0.62, 0.52)
        case .centerPopup: return (0.18, 0.16, 0.64, 0.68)
        case .leftPanel: return (0.0, 0.08, 0.32, 0.84)
        case .rightPanel: return (0.68, 0.08, 0.32, 0.84)
        case .settingsPanel: return (0.16, 0.08, 0.68, 0.84)
        case .floatingKeyboard: return (0.14, 0.50, 0.72, 0.46)
        }
    }

    func pixelRect(imageWidth: Int, imageHeight: Int) -> CGRect {
        let (nx, ny, nw, nh) = normalized
        let w = CGFloat(imageWidth)
        let h = CGFloat(imageHeight)
        let x = (nx * w).rounded(.down)
        let y = (ny * h).rounded(.down)
        let width = min((nw * w).rounded(.down), w - x)
        let height = min((nh * h).rounded(.down), h - y)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
