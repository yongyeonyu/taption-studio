import XCTest

/// DEX-177 — the hidden-clip restore chip has never been seen on a screen.
///
/// FEAT-027 made a delete hide: the clip keeps its frames and stops being drawn.
/// The strip can then no longer draw a block for it, so the only thing left that
/// points at the hidden footage is the join the hide collapsed to. That is what
/// `NLEClipStripView.hiddenClipMarkerButton` draws — and until now every proof of
/// it was an in-process model assertion (`nle_clip_editing_assertions`), which
/// says the marker list is right but cannot say whether a chip exists on glass,
/// whether it is where the join is, or whether a finger can reach it.
///
/// The chip's own comment records why the last question is the one that matters:
/// *"a marker sits on a join, and the two clips meeting there own that pixel. The
/// marker has to win the hit test or the only way back to a hidden clip is undo."*
/// A marker that is drawn but loses the hit test is worse than no marker: the
/// strip looks like it offers a way back and the tap lands on a clip instead.
///
/// Three hides, because a hide collapses to one of three places and the chip
/// clamps differently at each:
///
/// 1. **between two clips** — the hit-test case above, and the only one where the
///    chip has a clip on both sides competing for the pixel;
/// 2. **at the head** — half a chip would sit off the content, so it clamps to
///    the leading edge;
/// 3. **at the tail** — the same clamp at the trailing edge.
///
/// Every case ends by tapping the chip and requiring the clip back, because a
/// screenshot of a chip that does nothing is not a restore affordance.
///
/// **Where the tap starts.** DEX-177's measurement split this into two questions
/// that the first version of these tests ran together. The chip's pixels are at
/// x≈590 on an 1180-wide lane — the strip's own `convert(bounds, to: nil)`, the
/// layout's content origin and the screenshot all agree — while
/// `XCUIElement.frame` puts the same element 306 pt to the left, on blank
/// canvas. The hosted SwiftUI elements bake their accessibility rects when the
/// retained page is placed and nothing re-bakes them, so the rect goes stale the
/// moment the page moves.
///
/// A tap aimed with that rect therefore cannot say anything about the chip: it
/// misses whatever the chip does. So the functional taps here start at the
/// *drawn* centre, read from a probe mounted at the chip's own
/// `position(x:y:)` (`probe.nle_strip.marker.<frame>`), and the accessibility
/// rect is recorded next to it. The stale rect is a real defect — VoiceOver and
/// Switch Control aim at it too — but it is a defect in the accessibility tree,
/// not in the affordance, and asserting its absence here would turn fixing it
/// into a test edit.
final class HiddenClipMarkerRestoreUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - iPhone Project tool

    /// PHNCLS1108: the iPhone top bar replaced the panel's close button, so the
    /// Project category's tool hides the focused clip, then closes the last one.
    /// Top-bar undo takes each step back.
    @MainActor
    func testPhoneProjectToolHidesThenClosesAndUndoRestores() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone dock only")
        }
        XCUIDevice.shared.orientation = .portrait
        let app = launchThreeClipEditor()
        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        let tool = app.descendants(matching: .any)["button.phone.tool.close_video"].firstMatch
        let undo = app.descendants(matching: .any)["button.phone.top.undo"].firstMatch

        // The playback menu keeps every button and has no collapse control.
        XCTAssertTrue(transportControl(app, "button.video.erase").waitForExistence(timeout: 10), "The playback menu is collapsed")
        XCTAssertFalse(app.descendants(matching: .any)["button.video.phoneTools"].exists, "The collapse control is still there")

        app.descendants(matching: .any)["button.phone.dock.project"].firstMatch.tap()
        XCTAssertTrue(tool.waitForExistence(timeout: 10), "The Project row has no close tool")
        XCTAssertTrue(["Delete Clip", "클립 삭제"].contains(tool.label), "Hide label: \(tool.label)")
        // The tool sits late in a horizontally scrolling row.
        let windowWidth = app.windows.firstMatch.frame.maxX
        for _ in 0..<4 where tool.frame.maxX > windowWidth {
            app.descendants(matching: .any)["button.phone.tool.project_export"].firstMatch.swipeLeft()
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        }
        attach(XCUIScreen.main.screenshot(), named: "phone-close-tool-01-three-clips")

        tool.tap()
        XCTAssertTrue(waitFor(timeout: 15, { clipButtons(app).count == 2 }), "The tool did not hide the clip")
        attach(XCUIScreen.main.screenshot(), named: "phone-close-tool-02-hidden")

        undo.tap()
        XCTAssertTrue(waitFor(timeout: 15, { clipButtons(app).count == 3 }), "Undo did not restore the hidden clip")
        attach(XCUIScreen.main.screenshot(), named: "phone-close-tool-03-restored")

        tool.tap()
        XCTAssertTrue(waitFor(timeout: 15, { clipButtons(app).count == 2 }), "The second hide did not run")
        tool.tap()
        XCTAssertTrue(waitFor(timeout: 15, { clipButtons(app).count == 1 }), "The third hide did not run")
        XCTAssertTrue(waitFor(timeout: 10, { ["Close Video", "영상 닫기"].contains(tool.label) }), "Close label: \(tool.label)")
        attach(XCUIScreen.main.screenshot(), named: "phone-close-tool-03b-last-clip")
        tool.tap()
        XCTAssertTrue(waitFor(timeout: 15, { clipButtons(app).isEmpty }), "The tool did not close the video")
        attach(XCUIScreen.main.screenshot(), named: "phone-close-tool-04-closed")

        // Closing the last clip returns to Home, where the editor's top bar does not exist.
        XCTAssertTrue(waitFor(timeout: 15, { !strip.exists && !undo.exists }), "The editor stayed open after closing")
    }

    // MARK: - 1. The chip between two clips

    /// The DEX-177 case: hide a clip that has footage on both sides, then require
    /// the chip to exist, to sit on the join, to be hittable, and to restore.
    @MainActor
    func testTheChipSitsOnTheJoinBetweenTwoClipsAndRestoresTheHiddenOne() throws {
        let app = launchThreeClipEditor()
        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch

        guard let beforeHide = playheadFramePair(app) else {
            XCTFail("Harness precondition unmet — the editor publishes no playhead frame")
            return
        }
        let hideFrame = beforeHide.current
        let totalBefore = beforeHide.total
        XCTAssertGreaterThan(hideFrame, 0, "The forced fixture left the playhead at frame 0")
        XCTAssertLessThan(hideFrame, totalBefore, "The forced fixture left the playhead at the end")

        attach(XCUIScreen.main.screenshot(), named: "hidden-chip-01-three-clips-before-hide")

        XCTAssertTrue(
            hideClipAtPlayhead(app, expectingDrawnClips: 3),
            "The transport eraser did not hide the clip under the playhead"
        )

        let chip = app.descendants(matching: .any)[
            "button.nle_clip.hidden_restore.\(hideFrame)"
        ].firstMatch
        XCTAssertTrue(
            chip.waitForExistence(timeout: 15),
            "No hidden-clip chip at frame \(hideFrame) after hiding the clip under the playhead"
        )
        XCTAssertEqual(chip.value as? String, "1", "The chip does not report one hidden clip")

        guard let afterHide = playheadFramePair(app) else {
            XCTFail("The playhead frame disappeared after the hide")
            return
        }
        XCTAssertEqual(
            afterHide.current,
            hideFrame,
            "Hiding moved the playhead; the chip's frame and the playhead's frame are no longer the same number"
        )
        XCTAssertEqual(clipButtons(app).count, 2, "Hiding a clip out of three did not leave two drawn clips")
        XCTAssertLessThan(
            afterHide.total,
            totalBefore,
            "Hiding a clip did not shorten the drawn timeline"
        )

        // The geometric claim: the chip's centre is the join, and the two drawn
        // clips meet there. Measured rather than assumed, because "on the join"
        // is the whole reason the chip competes for the pixel.
        guard let chipFrame = measuredFrame(chip, in: strip) else {
            XCTFail("The hidden-clip chip published no measurable frame inside the strip")
            return
        }
        let leftClip = clipButtonEnding(nearestTo: chipFrame.midX, in: app, from: .left)
        let rightClip = clipButtonEnding(nearestTo: chipFrame.midX, in: app, from: .right)
        let joinGapLeft = leftClip.map { chipFrame.midX - $0.frame.maxX }
        let joinGapRight = rightClip.map { $0.frame.minX - chipFrame.midX }
        attachMeasurement(
            "hidden_chip_join",
            lines: [
                "hide_frame=\(hideFrame)",
                "chip_identifier=\(chip.identifier)",
                "chip_value=\(String(describing: chip.value))",
                "chip_hittable=\(chip.isHittable)",
                "chip_frame=\(rectDescription(chip.frame))",
                "chip_visible_frame=\(rectDescription(chipFrame))",
                "strip_frame=\(rectDescription(strip.frame))",
                "left_clip=\(leftClip.map { rectDescription($0.frame) } ?? "missing")",
                "right_clip=\(rightClip.map { rectDescription($0.frame) } ?? "missing")",
                "join_gap_left=\(joinGapLeft.map { String(format: "%.1f", $0) } ?? "missing")",
                "join_gap_right=\(joinGapRight.map { String(format: "%.1f", $0) } ?? "missing")",
                "strip_value=\(String(describing: strip.value))",
                "drawn_marker_probe=\(markerProbeValue(app, frame: hideFrame))",
                "editor_value=\(String(describing: app.descendants(matching: .any)["screen.editor"].firstMatch.value))",
                "clips=\(clipButtons(app).map { "\($0.identifier)@\(rectDescription($0.frame))" }.joined(separator: "; "))",
                "total_before=\(totalBefore)",
                "total_after=\(afterHide.total)"
            ]
        )
        attach(XCUIScreen.main.screenshot(), named: "hidden-chip-02-chip-on-the-join")

        if let gap = joinGapLeft {
            XCTAssertLessThanOrEqual(
                abs(gap),
                6,
                "The chip is \(gap)pt off the join on its left; a marker that is not on the join points at footage that is not hidden there"
            )
        }
        if let gap = joinGapRight {
            XCTAssertLessThanOrEqual(
                abs(gap),
                6,
                "The chip is \(gap)pt off the join on its right; the two clips no longer meet where the chip sits"
            )
        }

        // The functional proof: one tap brings the footage back. Delivered at the
        // drawn centre — where the chip's pixels are — so a stale accessibility
        // rect cannot make a working chip look broken.
        let joinDrawnPoint = drawnMarkerPoint(app, frame: hideFrame)
        XCTAssertTrue(
            tapChipAndRestore(
                chip,
                app: app,
                expectingDrawnClips: 3,
                at: joinDrawnPoint
            ),
            "Tapping the chip did not restore the hidden clip (drawn clips stayed at \(clipButtons(app).count), chip reported hittable=\(chip.isHittable), tap point=\(joinDrawnPoint.map { rectDescription(CGRect(origin: $0, size: .zero)) } ?? "accessibility rect"))"
        )
        XCTAssertTrue(
            waitFor(timeout: 5) { !chip.exists },
            "The chip is still on the strip after the clip it pointed at came back"
        )
        XCTAssertEqual(
            playheadFramePair(app)?.total,
            totalBefore,
            "Restoring the clip did not put the drawn timeline back to its original length"
        )
        attach(XCUIScreen.main.screenshot(), named: "hidden-chip-03-restored")
    }

    // MARK: - 2. The chip at the head

    /// A hide at the head collapses onto the leading edge, where half a chip
    /// would hang off the content. The chip has to clamp inside the strip, and a
    /// clamped chip still has to be the thing a finger reaches.
    @MainActor
    func testAChipForAHideAtTheHeadStaysOnTheStripAndRestores() throws {
        let app = launchThreeClipEditor()
        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        let totalBefore = playheadFramePair(app)?.total

        // The launch parks the playhead on the join that the middle clip starts
        // at, which is the join case. `<<` jumps back to the previous boundary —
        // frame 0 — so the hide lands on the first clip and the marker collapses
        // onto the leading edge.
        guard let join = playheadFramePair(app)?.current else {
            XCTFail("Harness precondition unmet — the editor publishes no playhead frame")
            return
        }
        let prevCut = transportControl(app, "button.video.prevCut")
        XCTAssertTrue(prevCut.waitForExistence(timeout: 15), "Missing the previous-cut transport control")
        prevCut.tap()
        XCTAssertTrue(
            waitFor(timeout: 8) { (playheadFramePair(app)?.current ?? join) < join },
            "The previous-cut control did not move the playhead into the first clip"
        )
        let headFrame = playheadFramePair(app)?.current
        XCTAssertEqual(headFrame, 0, "The previous-cut jump did not land on the head of the timeline")

        XCTAssertTrue(
            hideClipAtPlayhead(app, expectingDrawnClips: 3),
            "The transport eraser did not hide the first clip"
        )

        let chip = app.descendants(matching: .any)["button.nle_clip.hidden_restore.0"].firstMatch
        XCTAssertTrue(
            chip.waitForExistence(timeout: 15),
            "Hiding the first clip left no chip at the head of the strip"
        )
        XCTAssertEqual(clipButtons(app).count, 2, "Hiding the first clip did not leave two drawn clips")

        // When the accessibility rects part from the pixels: sampled as the chip
        // appears and after it settles, then once more right before the taps.
        // Recorded, never asserted (DEX-177).
        var axTimeline = [axTimelineSample("appeared", app: app, chip: chip, strip: strip, frame: 0)]
        Thread.sleep(forTimeInterval: 1)
        axTimeline.append(axTimelineSample("after_1s", app: app, chip: chip, strip: strip, frame: 0))
        Thread.sleep(forTimeInterval: 2)
        axTimeline.append(axTimelineSample("after_3s", app: app, chip: chip, strip: strip, frame: 0))

        // Measured before any geometry or reachability assertion, so a failure
        // here still carries the numbers it was judged on.
        guard let chipFrame = measuredFrame(chip, in: strip) else {
            attachHarnessDiagnostics(app, step: "head-chip-no-frame")
            XCTFail("The head chip published no measurable frame inside the strip")
            return
        }
        let playheadX = playheadFramePair(app)?.current
        // The rect the accessibility tree publishes, and the point an
        // assistive-technology activation would therefore land on.
        let axPoint = CGPoint(x: chipFrame.midX, y: chipFrame.midY)
        attachMeasurement(
            "hidden_chip_head",
            lines: [
                "chip_identifier=\(chip.identifier)",
                "chip_hittable=\(chip.isHittable)",
                "chip_frame=\(rectDescription(chip.frame))",
                "chip_visible_frame=\(rectDescription(chipFrame))",
                "strip_frame=\(rectDescription(strip.frame))",
                // The rail's own layout, published by the strip. The scrub
                // overlay's pass-through rects are computed from a layout too,
                // and when a tap on the rail does nothing these two numbers are
                // what says which of them moved: `offset` is the content origin
                // the strip was laid out with, so `strip.frame.minX + 11`
                // (the strip's leading overhang) should equal it.
                "strip_value=\(String(describing: strip.value))",
                // Where the strip's own view says it is, measured with
                // `convert(bounds, to: nil)`. `strip_frame` above is the
                // accessibility tree's answer for the same element; when the
                // two disagree, the pixels are one of them and the accessibility
                // tree is the other, and which is which decides the fix.
                "strip_screen_probe=\(stripScreenProbeValue(app))",
                // The same measurement one level down: the chip's own drawn
                // rect, from a probe mounted at the chip's `position(x:y:)`.
                "drawn_marker_probe=\(markerProbeValue(app, frame: 0))",
                "leading_overhang=\(String(format: "%.1f", strip.frame.minX - chipFrame.minX))",
                "playhead_frame_at_hide=\(String(describing: playheadX))"
            ]
        )
        attach(XCUIScreen.main.screenshot(), named: "hidden-chip-04-chip-at-the-head")

        XCTAssertGreaterThanOrEqual(
            chipFrame.minX,
            strip.frame.minX - 1,
            "Half the head chip hangs off the content: chip.minX=\(chipFrame.minX) strip.minX=\(strip.frame.minX)"
        )

        // The functional proof, in two taps.
        //
        // The accessibility rect is tried first and its outcome is recorded
        // rather than asserted: it is the coordinate an assistive-technology
        // activation lands on, it is known to be 306 pt off, and it is the
        // reason the old version of this test failed while the chip worked.
        // Then the drawn centre is tapped — the pixel a finger touches — and
        // that is the outcome the assertion is about.
        //
        // Dumped before any tap: a failed tap can scroll the strip, and the
        // frame the test taps has to be the frame the hierarchy reported.
        attachHarnessDiagnostics(app, step: "head-chip-at-rest")
        // Read before either tap: a successful restore removes the chip and with
        // it the probe, and the measurement has to describe the state the taps
        // were aimed at.
        let drawnProbe = markerProbeValue(app, frame: 0)
        let drawnPoint = drawnMarkerPoint(app, frame: 0)
        axTimeline.append(axTimelineSample("before_tap", app: app, chip: chip, strip: strip, frame: 0))
        attachMeasurement("hidden_chip_head_timeline", lines: axTimeline)
        let axRestored = tapChipAndRestore(chip, app: app, expectingDrawnClips: 3)
        var drawnRestored = false
        if !axRestored, let drawnPoint {
            drawnRestored = tapChipAndRestore(
                chip,
                app: app,
                expectingDrawnClips: 3,
                at: drawnPoint
            )
        }
        attachMeasurement(
            "hidden_chip_head_probe",
            lines: [
                "ax_restored=\(axRestored)",
                "drawn_restored=\(drawnRestored)",
                "ax_tap_point=\(rectDescription(CGRect(origin: axPoint, size: .zero)))",
                "drawn_tap_point=\(drawnPoint.map { rectDescription(CGRect(origin: $0, size: .zero)) } ?? "missing")",
                "drawn_marker_probe=\(drawnProbe)",
                // The number that names the accessibility defect: how far the
                // rect a VoiceOver user's activation follows sits from the pixel
                // the chip is drawn on. Recorded, not asserted.
                "ax_vs_drawn_delta_x=\(drawnPoint.map { String(format: "%.1f", axPoint.x - $0.x) } ?? "missing")",
                "chip_hittable_after=\(chip.isHittable)",
                "chip_frame=\(rectDescription(chipFrame))",
                "playhead_after_taps=\(String(describing: playheadFramePair(app)?.current))"
            ]
        )
        XCTAssertTrue(
            axRestored || drawnRestored,
            "No tap restored the head chip — neither the accessibility rect's centre (hittable=\(chip.isHittable)) nor the drawn centre (\(drawnPoint.map { rectDescription(CGRect(origin: $0, size: .zero)) } ?? "probe missing")); drawn probe=\(drawnProbe)"
        )
        XCTAssertEqual(playheadFramePair(app)?.total, totalBefore)
    }

    // MARK: - 3. The chip at the tail

    /// A hide at the tail collapses onto the trailing edge, the other clamp.
    @MainActor
    func testAChipForAHideAtTheTailStaysOnTheStripAndRestores() throws {
        let app = launchThreeClipEditor()
        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch

        guard let start = playheadFramePair(app) else {
            XCTFail("Harness precondition unmet — the editor publishes no playhead frame")
            return
        }
        let totalBefore = start.total

        // `>>` jumps to the next boundary, and a clip cut is a boundary, so this
        // lands on the first frame of the clip that starts at the cut.
        let nextCut = transportControl(app, "button.video.nextCut")
        XCTAssertTrue(nextCut.waitForExistence(timeout: 15), "Missing the next-cut transport control")
        nextCut.tap()
        let didAdvance = waitFor(timeout: 8) {
            (playheadFramePair(app)?.current ?? start.current) > start.current
        }
        XCTAssertTrue(didAdvance, "The next-cut control did not move the playhead off the first clip")
        guard let cutFrame = playheadFramePair(app)?.current else {
            XCTFail("The playhead frame disappeared after the next-cut jump")
            return
        }

        XCTAssertTrue(
            hideClipAtPlayhead(app, expectingDrawnClips: 3),
            "The transport eraser did not hide the clip the next-cut jump landed on"
        )

        let chip = app.descendants(matching: .any)[
            "button.nle_clip.hidden_restore.\(cutFrame)"
        ].firstMatch
        XCTAssertTrue(
            chip.waitForExistence(timeout: 15),
            "Hiding the tail clip left no chip at drawn frame \(cutFrame)"
        )
        XCTAssertEqual(clipButtons(app).count, 2, "Hiding the tail clip out of three did not leave two drawn clips")

        let drawnTotal = playheadFramePair(app)?.total
        XCTAssertEqual(
            drawnTotal,
            cutFrame,
            "The chip does not sit at the drawn end of the timeline: chip frame=\(cutFrame) drawn total=\(String(describing: drawnTotal))"
        )

        guard let chipFrame = measuredFrame(chip, in: strip) else {
            attachHarnessDiagnostics(app, step: "tail-chip-no-frame")
            XCTFail("The tail chip published no measurable frame inside the strip")
            return
        }
        attachMeasurement(
            "hidden_chip_tail",
            lines: [
                "cut_frame=\(cutFrame)",
                "chip_identifier=\(chip.identifier)",
                "chip_hittable=\(chip.isHittable)",
                "chip_frame=\(rectDescription(chip.frame))",
                "chip_visible_frame=\(rectDescription(chipFrame))",
                "strip_frame=\(rectDescription(strip.frame))",
                "drawn_marker_probe=\(markerProbeValue(app, frame: cutFrame))",
                "trailing_overhang=\(String(format: "%.1f", chipFrame.maxX - strip.frame.maxX))",
                "total_before=\(totalBefore)",
                "drawn_total_after=\(String(describing: drawnTotal))"
            ]
        )
        attach(XCUIScreen.main.screenshot(), named: "hidden-chip-05-chip-at-the-tail")

        XCTAssertLessThanOrEqual(
            chipFrame.maxX,
            strip.frame.maxX + 1,
            "Half the tail chip hangs off the content: chip.maxX=\(chipFrame.maxX) strip.maxX=\(strip.frame.maxX)"
        )

        let tailDrawnPoint = drawnMarkerPoint(app, frame: cutFrame)
        XCTAssertTrue(
            tapChipAndRestore(
                chip,
                app: app,
                expectingDrawnClips: 3,
                at: tailDrawnPoint
            ),
            "Tapping the tail chip did not restore the hidden clip (chip reported hittable=\(chip.isHittable), tap point=\(tailDrawnPoint.map { rectDescription(CGRect(origin: $0, size: .zero)) } ?? "accessibility rect"))"
        )
        XCTAssertEqual(
            playheadFramePair(app)?.total,
            totalBefore,
            "Restoring the tail clip did not put the drawn timeline back to its original length"
        )
    }

    // MARK: - Harness

    /// Launches with three clips and the playhead in the middle one.
    ///
    /// The bundled sample is used rather than a host path because a physical
    /// device cannot read `/Users/...` (KPD-219e). `AISS_FORCE_NLE_MULTICLIP_FIXTURE`
    /// splits the single preloaded clip at its midpoint and
    /// `..._FOCUS_SELECTED_MIDPOINT` parks the playhead inside the left half, so
    /// one scissors tap at that playhead cuts a middle clip out and leaves
    /// footage on both sides of it — the shape the chip's hit test is about.
    private func launchThreeClipEditor() -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT"] = "1"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        // Makes the editor publish the drawn clip frames and the strip publish
        // the block frames it laid out. Without it a screenshot can only show
        // that two boxes do not meet, which is not the same as knowing whose
        // frames are wrong.
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        // The scissors and the eraser both persist their target, and a previous
        // run on this device may have left either on `subtitle`. Pinning both to
        // `clip` makes the taps below mean what this test says they mean; the
        // hide helper still retries through the target toggle as a backstop.
        app.launchEnvironment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"] =
            #"{"playheadSliceAction":"clip","playheadEraserTarget":"clip"}"#
        // On a device with a persisted Caption Queue the restored queue previews
        // its first job into the editor right after the sample has split, so
        // the strip the test reads is the owner's clip, not the fixture
        // (DEX-177: three runs saw one DJI clip while the model held two).
        app.suppressRestoredCaptionQueuePreviewForUITests()
        app.launch()
        app.activate()
        _ = waitFor(timeout: 20) { app.state == .runningForeground }

        waitForEditorReady(app)
        if !waitFor(timeout: 45, { clipButtons(app).count == 2 }) {
            attachHarnessDiagnostics(app, step: "forced-two-clip-fixture")
            XCTFail(
                "The forced two-clip fixture did not produce two drawn clips (saw \(clipButtons(app).count))"
            )
        }
        splitMiddleClip(app)
        if !waitFor(timeout: 10, { clipButtons(app).count == 3 }) {
            attachHarnessDiagnostics(app, step: "scissors-middle-clip")
            XCTFail("The scissors did not cut a middle clip out of the forced fixture")
        }
        return app
    }

    /// Everything a reader needs to tell "no media", "media but one clip" and
    /// "clips but not addressable" apart, without another device run.
    private func attachHarnessDiagnostics(_ app: XCUIApplication, step: String) {
        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        let anyClipID = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.")
        )
        let buttonClipID = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.")
        )
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        attach(XCUIScreen.main.screenshot(), named: "harness-\(step)")
        attachMeasurement(
            "harness_\(step)",
            lines: [
                "step=\(step)",
                "clip_buttons=\(clipButtons(app).count)",
                "any_element_with_clip_prefix=\(anyClipID.count)",
                "button_element_with_clip_prefix=\(buttonClipID.count)",
                "strip_exists=\(strip.exists)",
                "strip_frame=\(strip.exists ? rectDescription(strip.frame) : "none")",
                "video_filename_exists=\(filename.exists)",
                "video_filename=\(filename.exists ? filename.label : "none")",
                "playhead_pair=\(String(describing: playheadFramePair(app)))",
                "canvas_exists=\(app.descendants(matching: .any)["panel.global_canvas"].firstMatch.exists)",
                "slice_element=\(describe(transportControl(app, "button.video.slice")))",
                "erase_element=\(describe(transportControl(app, "button.video.erase")))",
                "next_cut_element=\(describe(transportControl(app, "button.video.nextCut")))"
            ]
        )
        let hierarchy = app.debugDescription
        let attachment = XCTAttachment(
            string: String(hierarchy.prefix(60_000))
        )
        attachment.name = "hierarchy-\(step)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Cuts at the playhead, with one retry through the scissors' target toggle
    /// because a persisted project setting can override the launch pin.
    private func splitMiddleClip(_ app: XCUIApplication) {
        let slice = transportControl(app, "button.video.slice")
        guard slice.waitForExistence(timeout: 15) else {
            attachHarnessDiagnostics(app, step: "scissors-missing")
            XCTFail("Missing the transport scissors")
            return
        }
        slice.tap()
        if waitFor(timeout: 6, { clipButtons(app).count == 3 }) { return }
        guard clipButtons(app).count == 2 else { return }
        // Wrong target: flip it once and cut again.
        slice.press(forDuration: 0.8)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        slice.tap()
    }

    /// Taps the transport eraser once and requires the drawn clip count to drop.
    ///
    /// The retry is guarded on "nothing happened at all": if the first tap hid a
    /// clip, the count has already moved and a second tap would hide another one.
    /// Availability is judged by the outcome rather than by `isEnabled`, because
    /// the transport controls are custom-gesture containers whose element type
    /// does not always carry a meaningful enabled flag.
    private func hideClipAtPlayhead(_ app: XCUIApplication, expectingDrawnClips expected: Int) -> Bool {
        let erase = transportControl(app, "button.video.erase")
        guard erase.waitForExistence(timeout: 15) else {
            attachHarnessDiagnostics(app, step: "eraser-missing")
            XCTFail("Missing the transport eraser")
            return false
        }
        erase.tap()
        if waitFor(timeout: 10, { clipButtons(app).count == expected - 1 }) { return true }
        guard clipButtons(app).count == expected else { return false }
        // The target is persisted; a previous run may have left it on `subtitle`,
        // in which case that tap deleted a subtitle row instead of a clip.
        erase.press(forDuration: 0.9)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        erase.tap()
        let hid = waitFor(timeout: 10, { clipButtons(app).count == expected - 1 })
        if !hid { attachHarnessDiagnostics(app, step: "eraser-no-hide") }
        return hid
    }

    /// Taps the chip and requires the clip back.
    ///
    /// `point` is where the tap is delivered, and it is the whole DEX-177
    /// distinction: `nil` means the accessibility rect's centre, a coordinate
    /// means an absolute screen point (the drawn centre). Neither goes through
    /// `element.tap()`, which refuses an element that reports itself unhittable —
    /// and "unhittable" is one of the things under test. What a user needs to
    /// know is whether a finger at that pixel restores the clip; the
    /// accessibility layer's opinion is recorded alongside it, not instead of it.
    private func tapChipAndRestore(
        _ chip: XCUIElement,
        app: XCUIApplication,
        expectingDrawnClips expected: Int,
        at point: CGPoint? = nil
    ) -> Bool {
        if let point {
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: point.x, dy: point.y))
                .tap()
        } else {
            chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        return waitFor(timeout: 15) { clipButtons(app).count == expected }
    }

    /// A transport control, resolved the way every other device lane resolves
    /// one: the transport is a custom-gesture container, so its controls are not
    /// all published as `.button` and `app.buttons[...]` finds nothing.
    private func transportControl(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// The drawn clips, by identifier shape rather than by exclusion list.
    ///
    /// The strip carries four controls that share the `button.nle_clip.` prefix
    /// without being a clip — the seam ✕ (`delete_cut_boundary.<frame>`), the
    /// dissolve seam (`transition.<left>|<right>`), the restore chip
    /// (`hidden_restore.<frame>`) and the auto-scroll probe. Every one of them
    /// appends a dotted component, and a clip id is planner-generated
    /// (`clip_0_<name>[_cut_<frame>]`) and never carries a dot. Excluding them
    /// one name at a time is how the dissolve seam was miscounted as a clip.
    private func clipButtons(_ app: XCUIApplication) -> [XCUIElement] {
        let prefix = "button.nle_clip."
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .allElementsBoundByIndex
            .filter { element in
                let suffix = element.identifier.dropFirst(prefix.count)
                return !suffix.isEmpty && !suffix.contains(".")
            }
    }

    private enum Side { case left, right }

    /// The drawn clip whose edge nearest `x` sits on the given side of it.
    private func clipButtonEnding(
        nearestTo x: CGFloat,
        in app: XCUIApplication,
        from side: Side
    ) -> XCUIElement? {
        let candidates = clipButtons(app).filter { $0.exists && $0.frame.width > 1 }
        switch side {
        case .left:
            return candidates
                .filter { $0.frame.maxX <= x + 0.5 }
                .max { $0.frame.maxX < $1.frame.maxX }
        case .right:
            return candidates
                .filter { $0.frame.minX >= x - 0.5 }
                .min { $0.frame.minX < $1.frame.minX }
        }
    }

    /// The part of the chip that is actually on the strip.
    ///
    /// A clamped chip can overhang the viewport edge; the visible part is what a
    /// finger can reach, so that is the rect the edge assertions measure.
    private func measuredFrame(_ element: XCUIElement, in strip: XCUIElement) -> CGRect? {
        let frame = element.frame
        guard frame.width > 1, frame.height > 1 else { return nil }
        guard strip.exists, strip.frame.width > 1 else { return frame }
        let visible = frame.intersection(strip.frame)
        return visible.isNull || visible.width < 1 ? nil : visible
    }

    /// What the strip's own view reports for its screen rect.
    ///
    /// Deliberately a different element from `strip.nle_clips`: the whole point
    /// is to read a rect that was measured by the view itself rather than
    /// converted by the accessibility tree, so the two can be compared.
    private func stripScreenProbeValue(_ app: XCUIApplication) -> String {
        let probe = app.descendants(matching: .any)[
            "probe.nle_strip.screen_frame"
        ].firstMatch
        guard probe.exists else { return "missing" }
        return String(describing: probe.value)
    }

    /// The chip's drawn screen rect, as its own view reports it.
    private func markerProbeValue(_ app: XCUIApplication, frame: Int) -> String {
        let probe = app.descendants(matching: .any)[
            "probe.nle_strip.marker.\(frame)"
        ].firstMatch
        guard probe.exists else { return "missing" }
        return String(describing: probe.value)
    }

    /// One sample of where the accessibility tree and the views themselves put
    /// the strip, the chip and the two probes. A probe's AX frame and its own
    /// `convert(bounds, to: nil)` value describe the same view, so when they
    /// disagree the accessibility tree is the side that moved.
    private func axTimelineSample(
        _ label: String,
        app: XCUIApplication,
        chip: XCUIElement,
        strip: XCUIElement,
        frame: Int
    ) -> String {
        let markerProbe = app.descendants(matching: .any)["probe.nle_strip.marker.\(frame)"].firstMatch
        let screenProbe = app.descendants(matching: .any)["probe.nle_strip.screen_frame"].firstMatch
        return [
            "t=\(label)",
            "chip_ax=\(chip.exists ? rectDescription(chip.frame) : "missing")",
            "strip_ax=\(strip.exists ? rectDescription(strip.frame) : "missing")",
            "marker_probe_ax=\(markerProbe.exists ? rectDescription(markerProbe.frame) : "missing")",
            "marker_probe_drawn=\(markerProbeValue(app, frame: frame))",
            "strip_probe_ax=\(screenProbe.exists ? rectDescription(screenProbe.frame) : "missing")",
            "strip_probe_drawn=\(stripScreenProbeValue(app))",
            "strip_value=\(String(describing: strip.value))"
        ].joined(separator: " ")
    }

    /// Where the chip's pixels actually are — the centre a finger would touch.
    ///
    /// This is the coordinate the functional taps use, and it comes from the
    /// view that draws the chip rather than from the accessibility tree, because
    /// the accessibility rect is known to be stale by 306 pt on a page that has
    /// been re-placed. A tap aimed with it misses the chip whether the chip
    /// works or not, so it cannot answer DEX-177's question.
    ///
    /// Returns `nil` when the probe is absent (the debug flag is off), so the
    /// caller falls back to the accessibility rect and records which one it used
    /// rather than silently testing the wrong thing.
    private func drawnMarkerPoint(_ app: XCUIApplication, frame: Int) -> CGPoint? {
        parseProbePoint(markerProbeValue(app, frame: frame))
    }

    /// `minX=… midX=… midY=… width=… height=…` → the centre point.
    private func parseProbePoint(_ text: String) -> CGPoint? {
        func value(_ key: String) -> CGFloat? {
            guard let range = text.range(of: "\(key)=") else { return nil }
            let digits = text[range.upperBound...].prefix {
                $0.isNumber || $0 == "." || $0 == "-"
            }
            guard let parsed = Double(digits) else { return nil }
            return CGFloat(parsed)
        }
        guard let x = value("midX"), let y = value("midY") else { return nil }
        guard x.isFinite, y.isFinite, x != 0 || y != 0 else { return nil }
        return CGPoint(x: x, y: y)
    }

    private func playheadFramePair(_ app: XCUIApplication) -> (current: Int, total: Int)? {
        for identifier in ["label.video.frame", "widget.playhead.time_frame"] {
            let element = app.descendants(matching: .any)[identifier].firstMatch
            guard element.exists else { continue }
            if let pair = parseFramePair(element.label) { return pair }
            if let pair = parseFramePair(String(describing: element.value)) { return pair }
        }
        let texts = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", ".*F [0-9]+ / [0-9]+.*")
        )
        if texts.firstMatch.exists, let pair = parseFramePair(texts.firstMatch.label) {
            return pair
        }
        let track = app.descendants(matching: .any)["panel.subtitle_track"].firstMatch
        if track.exists, let pair = parseFramePair(String(describing: track.value)) {
            return pair
        }
        return nil
    }

    private func parseFramePair(_ text: String) -> (current: Int, total: Int)? {
        guard let range = text.range(
            of: #"F\s*([0-9]+)\s*/\s*([0-9]+)"#,
            options: .regularExpression
        ) else { return nil }
        let numbers = text[range]
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
        guard numbers.count == 2 else { return nil }
        return (current: numbers[0], total: numbers[1])
    }

    @discardableResult
    private func waitFor(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condition()
    }

    private func waitForEditorReady(_ app: XCUIApplication) {
        let canvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 60),
            "Harness precondition unmet — editor not ready (panel.global_canvas missing)"
        )
        let strip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        XCTAssertTrue(
            strip.waitForExistence(timeout: 20),
            "Harness precondition unmet — strip.nle_clips missing after the editor became ready"
        )
    }

    private func describe(_ element: XCUIElement) -> String {
        element.exists
            ? "\(element.elementType.rawValue) enabled=\(element.isEnabled) hittable=\(element.isHittable) frame=\(rectDescription(element.frame))"
            : "missing"
    }

    private func rectDescription(_ rect: CGRect) -> String {        String(
            format: "(%.1f, %.1f, %.1fx%.1f)",
            rect.minX,
            rect.minY,
            rect.width,
            rect.height
        )
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachMeasurement(_ name: String, lines: [String]) {
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "measurement-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
