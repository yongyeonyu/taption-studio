import XCTest

// One script per guide step. A script names the chapter start state, the
// setup that is NOT shown (reaching the "before" state the way a reader would),
// the controls the callouts point at and the action between the two images.
// Chapters 1-4 first; later chapters are added as they are captured.

struct HelpCaptureScript {
    let id: String
    let startState: String
    var needsDevice: String?
    var setup: (HelpCaptureSession) -> Void
    var callouts: [HelpCaptureTarget]
    var settleSeconds: TimeInterval
    /// Metrics at least one of which must differ between before and after;
    /// otherwise the action did nothing observable and the step is not captured.
    var expectChange: [String]
    var action: (HelpCaptureSession) -> Bool

    init(
        _ id: String,
        start: String,
        needsDevice: String? = nil,
        setup: @escaping (HelpCaptureSession) -> Void = { _ in },
        callouts: [HelpCaptureTarget] = [],
        settle: TimeInterval = 0.8,
        expect: [String] = [],
        action: @escaping (HelpCaptureSession) -> Bool = { _ in true }
    ) {
        self.id = id
        self.startState = start
        self.needsDevice = needsDevice
        self.setup = setup
        self.callouts = callouts
        self.settleSeconds = settle
        self.expectChange = expect
        self.action = action
    }
}

enum HelpCaptureScripts {
    static let all: [String: HelpCaptureScript] = {
        var table: [String: HelpCaptureScript] = [:]
        for script in chapter1 + chapter2 + chapter3 + chapter4 + chapter5 + chapter6 + chapter7 + chapter8
            + chapter9 + chapter10 + chapter11 + chapter12 { table[script.id] = script }
        return table
    }()

    /// `all`, `chapter:N`, a comma list of ids, or id prefixes.
    static func resolve(_ request: String) -> [String] {
        let keys = all.keys.sorted()
        if request == "all" { return keys }
        var result: [String] = []
        for part in request.split(separator: ",").map({ String($0).trimmingCharacters(in: .whitespaces) }) {
            if part.hasPrefix("chapter:"), let number = Int(part.dropFirst(8)) {
                result += keys.filter { $0.hasPrefix(String(format: "guide-%02d-", number)) }
            } else if all[part] != nil {
                result.append(part)
            } else {
                result += keys.filter { $0.hasPrefix(part) }
            }
        }
        var seen = Set<String>()
        return result.filter { seen.insert($0).inserted }
    }

    // MARK: Shared pieces

    /// Select the n-th displayed row (silence rows count) through its time button.
    static func selectRow(_ number: Int) -> (HelpCaptureSession) -> Void {
        { s in
            _ = s.tap(.idLabelPrefix("row.subtitle_segment.\(number)", "Subtitle \(number),"))
            s.pause(0.6)
        }
    }

    /// Jumps the playhead to the next boundary `count` times.
    static func jumpNext(_ count: Int) -> (HelpCaptureSession) -> Void {
        { s in
            for _ in 0..<count { _ = s.tap("button.trackpad.special.next"); s.pause(0.3) }
        }
    }

    /// Taps "next boundary" until the playhead reaches `frame` (boundaries of the
    /// example project: 15, 195, 216, 314, 321 (cut), 335 ...).
    static func jumpUntil(_ frame: Int) -> (HelpCaptureSession) -> Void {
        { s in
            for _ in 0..<14 {
                if let current = s.metric("playheadFrame"), current >= frame { break }
                _ = s.tap(.id("button.trackpad.special.next"), timeout: 4)
                s.pause(0.4)
            }
        }
    }

    /// Puts the playhead exactly on `frame`: boundary jumps while far away, single
    /// frame steps near it, always checked against the app's own frame counter.
    static func seek(_ frame: Int) -> (HelpCaptureSession) -> Void {
        { s in
            for _ in 0..<70 {
                guard let current = s.metric("playheadFrame") else { return }
                if current == frame { break }
                let distance = frame - current
                let id: String
                if abs(distance) > 40 {
                    id = distance > 0 ? "button.trackpad.special.next" : "button.trackpad.special.previous"
                } else {
                    id = distance > 0 ? "button.video.nextFrame" : "button.video.prevFrame"
                }
                _ = s.tap(.id(id), timeout: 4)
                s.pause(0.3)
            }
            s.log.append("seek \(frame) -> \(s.metric("playheadFrame") ?? -1)")
        }
    }

    /// Steps the playhead by single frames.
    static func frames(_ count: Int, forward: Bool = true) -> (HelpCaptureSession) -> Void {
        { s in s.press(forward ? "button.video.nextFrame" : "button.video.prevFrame", times: count) }
    }

    /// Runs the closures in order.
    static func chain(_ steps: ((HelpCaptureSession) -> Void)...) -> (HelpCaptureSession) -> Void {
        { s in for step in steps { step(s) } }
    }

    static let cutAnalysisDeviceReason = "Cut Analysis found no cuts in the simulator (two runs: progress stayed 0, status empty); the scene detector needs the device's hardware decoder."
    static let speechModelDeviceReason = "Needs an installed speech model. The app reports modelInstalled=0 on the simulator and models download only on request, so Auto Caption cannot run here."

    /// Switches the scissors/eraser target (hold the scissors 0.5 s) until the app reports `target`.
    static func ensureToolTarget(_ s: HelpCaptureSession, _ target: String) -> Bool {
        if s.fullMetrics()["toolTarget"] as? String == target { return true }
        _ = s.longPress(.id("button.video.slice"), seconds: 0.8)
        s.pause(0.6)
        if s.fullMetrics()["toolTarget"] as? String != target {
            // Selecting a clip or a subtitle also sets the target (what a reader does).
            let frame = s.metric("playheadFrame") ?? 0
            if target == "clip" {
                s.coordinate(x: editorCenterX + 120, y: clipBandY).tap()
            } else {
                s.coordinate(x: editorCenterX + 120, y: 593).tap()
            }
            s.log.append("tap canvas to set target \(target)")
            s.pause(0.6)
            seek(frame)(s)
        }
        if s.fullMetrics()["toolTarget"] as? String == target { return true }
        s.failure = "tool target did not become \(target)"
        return false
    }

    /// Deletes the subtitle under the playhead with the eraser. The eraser has its
    /// own target (hold toggles subtitle/clip), so a no-op tap flips it and retries.
    static func eraseSubtitleAtPlayhead(_ s: HelpCaptureSession) -> Bool {
        let before = s.metric("subtitleCount") ?? 0
        for _ in 0..<2 {
            _ = s.tap("button.video.erase")
            if s.wait(timeout: 4, { (s.metric("subtitleCount") ?? before) < before }) { return true }
            _ = s.longPress(.id("button.video.erase"), seconds: 0.9)
            s.pause(0.5)
        }
        s.failure = "the eraser did not delete the subtitle under the playhead"
        return false
    }

    static func openStylePanel(_ s: HelpCaptureSession) -> Bool {
        guard s.tap("button.style") else { return false }
        return s.waitFor("popup.subtitle_style", timeout: 8)
    }

    static func openSettings(_ s: HelpCaptureSession, category: String? = nil) -> Bool {
        guard s.tap("button.settings"), s.waitFor("popup.settings", timeout: 8) else { return false }
        if let category { return s.tap("button.settings.category.\(category)") }
        return true
    }

    static func openAutoCaptionTab(_ s: HelpCaptureSession, _ tab: String) -> Bool {
        guard openAutoCaption(s) else { return false }
        return s.tap("button.video_analysis.tab.\(tab)")
    }

    static func openProjectExport(_ s: HelpCaptureSession) -> Bool {
        guard s.tap("button.project_menu"), s.waitFor("popup.project_menu", timeout: 8) else { return false }
        guard s.tap("button.project_menu.export") else { return false }
        return s.waitFor("popup.project_export", timeout: 8)
    }

    static func splitClip(at frame: Int) -> (HelpCaptureSession) -> Void {
        { s in
            seek(frame)(s)
            s.key("b", .command)
            _ = s.wait(timeout: 6) { (s.metric("clipCount") ?? 0) >= 2 }
        }
    }

    static func addMarker(at frame: Int, chapter: String? = nil) -> (HelpCaptureSession) -> Void {
        { s in
            seek(frame)(s)
            s.key("m")
            guard s.waitFor("popup.timeline_marker.memo", timeout: 6) else { return }
            if let chapter { _ = s.type(chapter, intoFieldPrefix: "field.timeline_marker.chapter") }
            _ = s.tap("button.timeline_marker.memo.save")
            s.pause(0.5)
        }
    }

    private static func exportStep(_ id: String, kind: String, expectKind: String) -> HelpCaptureScript {
        HelpCaptureScript(id, start: "start-ch10",
            callouts: [.id("button.subtitleExport"), .id("button.subtitle_style.footer_export.\(kind)")],
            settle: 2.5,
            expect: ["exportedFileKind", "popupOpen"],
            action: { s in
                guard s.tap("button.subtitleExport") else { return false }
                guard s.tap("button.subtitle_style.footer_export.\(kind)") else { return false }
                let changed = s.wait(timeout: 25) {
                    s.fullMetrics()["exportedFileKind"] as? String == expectKind
                        || (s.metric("popupOpen") ?? 0) == 1 || s.app.alerts.count > 0 || s.app.sheets.count > 0
                }
                s.note("export-result")
                if !changed { s.failure = "export did not start (kind \(s.fullMetrics()["exportedFileKind"] ?? "-"))" }
                return changed
            })
    }

    private static func keyStep(
        _ id: String, setup: @escaping (HelpCaptureSession) -> Void = { _ in }, callouts: [HelpCaptureTarget] = [],
        expect: [String], key: String, _ modifiers: XCUIElement.KeyModifierFlags = [],
        verify: ((HelpCaptureSession) -> String?)? = nil
    ) -> HelpCaptureScript {
        HelpCaptureScript(id, start: "start-ch6", setup: setup, callouts: callouts, expect: expect,
            action: { s in
                s.key(key, modifiers)
                s.pause(0.8)
                if let problem = verify?(s) { s.failure = problem; return false }
                return true
            })
    }

    private static let editorCenterX: CGFloat = 688

    // MARK: Chapter 1

    private static func openExample(_ s: HelpCaptureSession) { _ = s.openExampleThroughHelp() }

    static let chapter1: [HelpCaptureScript] = [
        HelpCaptureScript("guide-01-01-sample", start: "start-ch1",
            callouts: [.id("button.help")],
            expect: ["clipCount"],
            action: { $0.openExampleThroughHelp() }),
        HelpCaptureScript("guide-01-02-open-own", start: "start-ch1",
            callouts: [.id("button.openFiles"), .id("button.openVideo"), .id("button.project_menu")],
            settle: 1.2,
            expect: ["popupOpen"],
            // File and Video open system pickers outside the app, which a screenshot
            // of the app cannot show; the after image is the in-app Project menu.
            action: { s in s.tap("button.project_menu") && s.waitFor("popup.project_menu", timeout: 6) }),
        HelpCaptureScript("guide-01-03-editor-tour", start: "start-ch1",
            setup: openExample,
            callouts: [
                .id("VideoSurfaceDragOwnershipProbe"), .id("panel.subtitle_editor"),
                .id("timeline.surface.waveform_panel"), .id("trackpad.timeline"), .id("button.stt_recognition")
            ]),
        HelpCaptureScript("guide-01-04-play-pause", start: "start-ch1",
            setup: openExample,
            callouts: [.id("button.video.playPause"), .id("widget.playhead.time_frame")],
            expect: ["isPlaying"],
            action: { s in
                guard s.tap("button.video.playPause") else { return false }
                s.pause(1.2)
                return true
            }),
        HelpCaptureScript("guide-01-05-preview-size-info", start: "start-ch1",
            setup: openExample,
            callouts: [.id("handle.editor_layout.corner"), .id("button.video.info")],
            expect: ["popupOpen", "previewHeight"],
            action: { s in
                guard s.drag(.id("handle.editor_layout.corner"), by: CGVector(dx: 0, dy: 80), hold: 0.2) else { return false }
                // Q14 = A (2026-10-24): this used to be `tapRightEdge`, a
                // workaround for the info rail ignoring a center tap. The cause
                // was the rail's hit region, not the tap coordinate: the button
                // now spans its full 44 pt target (`VideoSourceStatusView`,
                // Q1 = B), so a center tap lands. Keeping the edge tap would
                // have hidden a regression of exactly that fix.
                guard s.tap(.id("button.video.info")) else { return false }
                return s.waitFor("popup.video.info", timeout: 6)
            })
    ]

    // MARK: Chapter 2

    private static func trackpad(_ s: HelpCaptureSession) -> CGRect? { s.resolve(.id("trackpad.timeline")) }

    static let chapter2: [HelpCaptureScript] = [
        HelpCaptureScript("guide-02-01-zoom-buttons", start: "start-ch2",
            callouts: [
                .id("button.trackpad.zoom_in"), .id("button.trackpad.zoom_out"),
                .id("button.trackpad.one_frame_scale"), .id("button.trackpad.fit_timeline")
            ],
            expect: ["zoomPercent"],
            action: { s in s.tap("button.trackpad.zoom_in") && s.tap("button.trackpad.zoom_in") }),
        HelpCaptureScript("guide-02-02-pinch-zoom", start: "start-ch2",
            callouts: [.id("trackpad.timeline")],
            expect: ["zoomPercent"],
            action: { $0.pinch("trackpad.timeline", scale: 2.5, velocity: 1.5) }),
        HelpCaptureScript("guide-02-03-one-finger-scrub", start: "start-ch2",
            callouts: [.id("trackpad.timeline")],
            expect: ["playheadFrame"],
            action: { s in
                guard let pad = trackpad(s) else { return false }
                return s.drag(from: CGPoint(x: pad.minX + pad.width * 0.55, y: pad.minY + pad.height * 0.3),
                              by: CGVector(dx: -260, dy: 0), hold: 0.05)
            }),
        HelpCaptureScript("guide-02-04-precise-scrub", start: "start-ch2",
            needsDevice: "Touch-and-hold then drag is read as many small finger moves; XCUITest's synthesized hold-drag (two simulator runs, normal and slow velocity) left the playhead on frame 0, so the one-frame-per-stretch behavior needs a real finger on the device.",
            callouts: [.id("trackpad.timeline")]),
        HelpCaptureScript("guide-02-05-fast-scrub", start: "start-ch2",
            needsDevice: "Double-tap, keep the second touch down and drag cannot be synthesized by XCUITest (tap then press-drag left the playhead unmoved in the simulator run); it needs a real finger on the device.",
            callouts: [.id("trackpad.timeline")]),
        HelpCaptureScript("guide-02-06-jump-subtitles", start: "start-ch2",
            callouts: [.id("button.trackpad.special.previous"), .id("button.trackpad.special.next")],
            expect: ["playheadFrame"],
            action: { s in
                s.tap("button.trackpad.special.next") && s.tap("button.trackpad.special.next")
            }),
        HelpCaptureScript("guide-02-07-global-canvas", start: "start-ch2",
            callouts: [.id("panel.global_canvas")],
            expect: ["playheadFrame"],
            action: { s in
                guard let canvas = s.resolve(.id("panel.global_canvas")) else { return false }
                s.coordinate(x: canvas.minX + canvas.width * 0.6, y: canvas.midY).tap()
                s.pause(0.8)
                return true
            })
    ]

    // MARK: Chapter 3

    private static func openAutoCaption(_ s: HelpCaptureSession) -> Bool {
        s.tap("button.stt_recognition") && s.waitFor("popup.stt_recognition", timeout: 8)
    }

    /// An analysis window closes itself when its run finishes; the after image
    /// shows it again on the tab that was used.
    private static func reopen(_ s: HelpCaptureSession, tab: String) -> Bool {
        if !s.exists("popup.stt_recognition"), !openAutoCaption(s) { return false }
        return s.tap(tab)
    }

    private static let noModel =
        "Needs an installed speech model. The app reports modelInstalled=0 on the simulator and models download only on request, so Auto Caption cannot run here."

    static let chapter3: [HelpCaptureScript] = [
        HelpCaptureScript("guide-03-01-open-menu", start: "start-ch3",
            callouts: [.id("button.stt_recognition"), .id("row.stt_model.small_multilingual"), .label("Download")],
            expect: ["popupOpen"],
            action: { openAutoCaption($0) }),
        HelpCaptureScript("guide-03-02-run-progress", start: "start-ch3", needsDevice: noModel),
        HelpCaptureScript("guide-03-03-edit-while-running", start: "start-ch3", needsDevice: noModel),
        HelpCaptureScript("guide-03-04-vad", start: "start-ch3",
            callouts: [.id("button.video_analysis.tab.vad"), .id("button.waveform_vad_run.preset.increase"),
                       .id("button.waveform_vad_run.start")],
            settle: 1.5,
            expect: ["speechRegionCount"],
            action: { s in
                guard openAutoCaption(s), s.tap("button.video_analysis.tab.vad"),
                      s.tap("button.waveform_vad_run.start") else { return false }
                guard s.wait(timeout: 120, { (s.metric("speechRegionCount") ?? 0) > 0 }) else {
                    s.failure = "VAD produced no speech regions"; return false
                }
                s.pause(1.0)
                return reopen(s, tab: "button.video_analysis.tab.vad")
            }),
        HelpCaptureScript("guide-03-05-cut-analysis", start: "start-ch3",
            needsDevice: cutAnalysisDeviceReason,
            callouts: [.id("button.video_analysis.tab.cut"), .id("button.waveform_vad_run.clip_analysis")]),
        HelpCaptureScript("guide-03-06-speaker-recognition", start: "start-ch3",
            callouts: [.id("button.video_analysis.tab.speaker"), .id("toggle.auto_caption_menu.speaker_recognition"),
                       .id("button.video_analysis.speaker_recognition")],
            settle: 1.5,
            expect: ["speakerCount"],
            action: { s in
                guard openAutoCaption(s), s.tap("button.video_analysis.tab.speaker"),
                      s.tap("toggle.auto_caption_menu.speaker_recognition"),
                      s.tap("button.video_analysis.speaker_recognition") else { return false }
                guard s.wait(timeout: 240, { (s.metric("speakerCount") ?? 0) > 0 }) else {
                    s.failure = "Speaker Recognition assigned no speakers"; return false
                }
                s.pause(1.0)
                return reopen(s, tab: "button.video_analysis.tab.speaker")
            })
    ]

    // MARK: Chapter 4
    //
    // The app selects the subtitle under the playhead, so every script puts the
    // playhead inside the subtitle it works on (cues: 15-195, 216-314, 335-518).

    /// Points per frame of the editor's default timeline zoom (content 9700.8 pt
    /// for 1692 frames) and the handle row.
    private static let pointsPerFrame: CGFloat = 9700.8 / 1692

    /// The end-arrow handle of the subtitle ending at `frame`, placed from the
    /// app-reported playhead frame (the scrolled timeline's accessibility frames
    /// can lag behind the picture).
    private static func endHandle(_ frame: Int) -> HelpCaptureTarget {
        .computed("end handle at frame \(frame)") { s in
            guard let playhead = s.metric("playheadFrame") else { return nil }
            let x = editorCenterX + CGFloat(frame - playhead) * pointsPerFrame
            return CGRect(x: x - 36, y: 567.5, width: 72, height: 52)
        }
    }

    static let chapter4: [HelpCaptureScript] = [
        HelpCaptureScript("guide-04-01-select", start: "start-ch4",
            callouts: [.idLabelPrefix("row.subtitle_segment.6", "Subtitle 6,")],
            expect: ["selectedSubtitleIndex"],
            action: { s in s.tap(.idLabelPrefix("row.subtitle_segment.6", "Subtitle 6,")) }),
        HelpCaptureScript("guide-04-02-edit-text", start: "start-ch4",
            setup: seek(18),
            callouts: [.id("button.video.editSubtitle"), .id("row.subtitle_segment.2")],
            expect: ["editMode"],
            action: { s in
                guard s.tap("button.video.editSubtitle") else { return false }
                guard s.wait(timeout: 6, { s.fullMetrics()["editMode"] as? String == "text" }) else {
                    s.failure = "edit mode did not start"; return false
                }
                s.app.typeText(" Try it.")
                s.pause(0.8)
                return true
            }),
        HelpCaptureScript("guide-04-03-edit-time", start: "start-ch4",
            setup: seek(338),
            callouts: [.idLabel("row.subtitle_segment.6", "Edit time")],
            action: { s in
                guard let row = s.resolve(.idLabel("row.subtitle_segment.6", "Edit time")) else {
                    s.failure = "time button of row 6 not found"; return false
                }
                s.coordinate(x: row.minX + 30, y: row.midY).tap()
                return s.waitFor("popup.subtitle_time_edit", timeout: 6)
            }),
        HelpCaptureScript("guide-04-04-resize", start: "start-ch4",
            setup: seek(194),
            callouts: [endHandle(195)],
            expect: ["subtitleEndFrame"],
            action: { s in s.note("before-drag"); return s.drag(endHandle(195), by: CGVector(dx: 120, dy: 0), hold: 0.25, slow: true) }),
        HelpCaptureScript("guide-04-05-move-reorder", start: "start-ch4",
            setup: seek(221),
            callouts: [.computed("subtitle block 2") { s in
                guard let playhead = s.metric("playheadFrame") else { return nil }
                let center = editorCenterX + (265 - CGFloat(playhead)) * pointsPerFrame
                return CGRect(x: center - 100, y: 561.5, width: 200, height: 64)
            }],
            expect: ["subtitleStartFrame"],
            action: { s in
                s.drag(from: CGPoint(x: editorCenterX + 60, y: 593), by: CGVector(dx: 170, dy: 0), hold: 0.7, slow: true)
            }),
        HelpCaptureScript("guide-04-06-split", start: "start-ch4",
            setup: seek(231),
            callouts: [.id("button.video.slice")],
            expect: ["subtitleCount"],
            action: { s in
                guard ensureToolTarget(s, "subtitle") else { return false }
                guard s.tap("button.video.slice") else { return false }
                guard s.waitFor("popup.subtitle_split", timeout: 8) else { return false }
                guard s.tap("button.subtitle_split.confirm") else { return false }
                return s.wait(timeout: 6) { s.metric("subtitleCount") == 11 }
                    || { s.failure = "split did not add a subtitle"; return false }()
            }),
        HelpCaptureScript("guide-04-07-delete", start: "start-ch4",
            setup: seek(218),
            callouts: [.idLabel("row.subtitle_segment.4", "Delete subtitle 4")],
            expect: ["subtitleCount"],
            action: { s in
                guard s.tap(.idLabel("row.subtitle_segment.4", "Delete subtitle 4")) else { return false }
                return s.wait(timeout: 6) { s.metric("subtitleCount") == 9 }
                    || { s.failure = "subtitle was not deleted"; return false }()
            }),
        HelpCaptureScript("guide-04-08-silence-row", start: "start-ch4",
            callouts: [.idLabel("row.subtitle_segment.3", "Add subtitle")],
            expect: ["subtitleCount"],
            action: { s in
                guard s.tap(.idLabel("row.subtitle_segment.3", "Add subtitle")) else { return false }
                return s.wait(timeout: 6) { s.metric("subtitleCount") == 11 }
                    || { s.failure = "silence row did not become a subtitle"; return false }()
            }),
        HelpCaptureScript("guide-04-09-merge-overwrite", start: "start-ch4",
            setup: seek(313),
            callouts: [endHandle(314)],
            expect: ["popupOpen"],
            action: { s in
                guard s.drag(endHandle(314), by: CGVector(dx: 650, dy: 0), hold: 0.15, slow: true) else { return false }
                return s.wait(timeout: 6) {
                    s.exists("popup.subtitle_merge") || s.exists("popup.subtitle_overwrite_sweep")
                } || { s.failure = "merge/overwrite popup did not open"; return false }()
            }),
        HelpCaptureScript("guide-04-10-align-boundary", start: "start-ch4",
            setup: seek(20),
            callouts: [.id("button.video.tabTiming")],
            expect: ["subtitleStartFrame"],
            action: { s in s.tap("button.video.tabTiming") })
    ]

    // MARK: Chapter 5 — touch widget and special buttons (playhead 400, subtitle 3 selected)

    static let chapter5: [HelpCaptureScript] = [
        HelpCaptureScript("guide-05-01-playback-menu", start: "start-ch5",
            callouts: [.id("button.trackpad.special.playback"), .id("trackpad.timeline")],
            settle: 1.2,
            expect: ["isPlaying"],
            action: { s in s.tap("button.trackpad.special.playback") }),
        HelpCaptureScript("guide-05-02-search-mode", start: "start-ch5",
            callouts: [.id("trackpad.timeline"), .id("button.trackpad.special.playback")],
            expect: ["searchMode"],
            action: { s in s.longPress(.id("trackpad.timeline"), seconds: 1.2) }),
        HelpCaptureScript("guide-05-03-scissors-eraser-target", start: "start-ch5",
            callouts: [.id("button.video.slice"), .id("button.video.erase")],
            expect: ["toolTarget"],
            action: { s in s.longPress(.id("button.video.slice"), seconds: 0.8) }),
        HelpCaptureScript("guide-05-05-undo", start: "start-ch5",
            setup: { s in _ = eraseSubtitleAtPlayhead(s) },
            callouts: [.id("trackpad.timeline")],
            expect: ["undoDepth", "subtitleCount"],
            action: { s in s.multiTap(.id("trackpad.timeline"), touches: 2) }),
        HelpCaptureScript("guide-05-06-redo", start: "start-ch5",
            setup: { s in
                _ = eraseSubtitleAtPlayhead(s)
                _ = s.tap("button.trackpad.history.undo")
                _ = s.wait(timeout: 6) { (s.metric("redoDepth") ?? 0) >= 1 }
            },
            callouts: [.id("trackpad.timeline")],
            expect: ["redoDepth", "subtitleCount"],
            action: { s in s.multiTap(.id("trackpad.timeline"), touches: 3) }),
        HelpCaptureScript("guide-05-07-skip-step", start: "start-ch5",
            callouts: [.id("button.trackpad.special.previous"), .id("button.trackpad.special.next")],
            expect: ["playheadFrame"],
            action: { s in s.tap("button.trackpad.special.next") }),
        HelpCaptureScript("guide-05-08-play-loop", start: "start-ch5",
            callouts: [.id("button.trackpad.special.repeat")],
            settle: 1.2,
            expect: ["loopActive"],
            action: { s in s.tap("button.trackpad.special.repeat") }),
        HelpCaptureScript("guide-05-09-align-cut", start: "start-ch5",
            setup: seek(338),
            callouts: [.id("button.video.tabTiming"), .id("button.video.slice")],
            expect: ["subtitleStartFrame"],
            action: { s in s.tap("button.video.tabTiming") }),
        HelpCaptureScript("guide-05-10-erase-lasso", start: "start-ch5",
            callouts: [.id("button.video.erase")],
            expect: ["subtitleCount"],
            action: { s in eraseSubtitleAtPlayhead(s) }),
        HelpCaptureScript("guide-05-11-spell-translate", start: "start-ch5",
            callouts: [.id("button.settings"), .id("button.stt_recognition")],
            expect: ["popupOpen"],
            action: { s in
                guard openSettings(s, category: "ai") else { return false }
                s.note("settings-ai")
                _ = s.tap(.label("Correction Notes"), timeout: 4)
                return true
            }),
        HelpCaptureScript("guide-05-12-edit-save-mic", start: "start-ch5",
            callouts: [.id("button.video.editSubtitle"), .id("button.save"), .id("button.voice")],
            expect: ["editMode"],
            action: { s in
                guard s.tap("button.video.editSubtitle") else { return false }
                return s.wait(timeout: 6) { s.fullMetrics()["editMode"] as? String == "text" }
                    || { s.failure = "edit mode did not start"; return false }()
            })
    ]

    // MARK: Chapter 6 — hardware keyboard (simulator keyboard events)

    static let selectFirstSubtitle = chain(selectRow(2), seek(100))

    static let chapter6: [HelpCaptureScript] = [
        HelpCaptureScript("guide-06-01-keyboard-sheet", start: "start-ch6",
            callouts: [.id("button.help")],
            expect: ["popupOpen"],
            action: { s in
                guard s.tap("button.help"), s.waitFor("screen.help", timeout: 10) else { return false }
                guard s.tap(.id("button.help.keyboard_shortcuts"), timeout: 10) else { return false }
                return s.waitFor("popup.keyboard_shortcuts", timeout: 8)
            }),
        keyStep("guide-06-02-play-stop", callouts: [.id("button.video.playPause")],
            expect: ["isPlaying"], key: XCUIKeyboardKey.space.rawValue),
        keyStep("guide-06-03-step-frame", callouts: [.id("button.video.nextFrame")],
            expect: ["playheadFrame"], key: XCUIKeyboardKey.rightArrow.rawValue),
        HelpCaptureScript("guide-06-04-jump-boundary", start: "start-ch6",
            needsDevice: "Esc+arrow is a held chord (Esc stays down while the arrow is pressed); synthesized key events press and release each key, so the playhead stepped one frame instead of jumping (simulator run).",
            callouts: [.id("button.trackpad.special.next")]),
        keyStep("guide-06-05-subtitle-start-end", setup: selectFirstSubtitle, callouts: [.idLabelPrefix("row.subtitle_segment.2", "Subtitle 2,")],
            expect: ["playheadFrame"], key: XCUIKeyboardKey.upArrow.rawValue,
            verify: { s in s.metric("playheadFrame") == 15 ? nil : "↑ did not move the playhead to the subtitle start (frame \(s.metric("playheadFrame") ?? -1))" }),
        keyStep("guide-06-06-tab-snap", setup: chain(selectRow(2), seek(20)), callouts: [.id("button.video.tabTiming")],
            expect: ["subtitleStartFrame", "subtitleEndFrame"], key: XCUIKeyboardKey.tab.rawValue),
        keyStep("guide-06-07-f2-edit", setup: selectFirstSubtitle, callouts: [.id("button.video.editSubtitle")],
            expect: ["editMode"], key: XCUIKeyboardKey.F2.rawValue),
        keyStep("guide-06-08-line-break-select",
            setup: { s in
                selectFirstSubtitle(s); s.key(XCUIKeyboardKey.F2.rawValue)
                _ = s.wait(timeout: 6) { s.fullMetrics()["editMode"] as? String == "text" }
            },
            callouts: [.id("row.subtitle_segment.2")],
            expect: ["subtitleText"], key: XCUIKeyboardKey.return.rawValue, .shift),
        keyStep("guide-06-09-delete", setup: selectFirstSubtitle, callouts: [.idLabel("row.subtitle_segment.2", "Delete subtitle 2")],
            expect: ["subtitleCount"], key: XCUIKeyboardKey.delete.rawValue),
        HelpCaptureScript("guide-06-10-shift-split", start: "start-ch6",
            needsDevice: "The split is a Shift-only press (modifier down and up with no other key); XCUITest can only type a key with modifiers, so this needs the device keyboard.",
            callouts: [.id("button.video.slice")]),
        keyStep("guide-06-11-merge-overwrite-keys", setup: selectFirstSubtitle, callouts: [.idLabelPrefix("row.subtitle_segment.2", "Subtitle 2,")],
            expect: ["popupOpen"], key: XCUIKeyboardKey.rightArrow.rawValue, .shift,
            verify: { s in s.exists("popup.subtitle_merge") ? nil : "⇧+→ did not open the merge/overwrite popup" }),
        keyStep("guide-06-12-adjust-boundaries", setup: selectFirstSubtitle, callouts: [.idLabelPrefix("row.subtitle_segment.2", "Subtitle 2,")],
            expect: ["subtitleStartFrame", "subtitleEndFrame"], key: XCUIKeyboardKey.rightArrow.rawValue, .control),
        keyStep("guide-06-13-undo-redo",
            setup: { s in
                selectFirstSubtitle(s); s.key(XCUIKeyboardKey.delete.rawValue)
                _ = s.wait(timeout: 6) { (s.metric("undoDepth") ?? 0) >= 1 }
            },
            callouts: [.id("button.trackpad.history.undo")],
            expect: ["undoDepth", "subtitleCount"], key: "z", .command),
        HelpCaptureScript("guide-06-14-remap", start: "start-ch6",
            setup: { s in
                guard s.tap("button.help"), s.waitFor("screen.help", timeout: 10) else { return }
                _ = s.tap(.id("button.help.keyboard_shortcuts"), timeout: 10)
                _ = s.waitFor("popup.keyboard_shortcuts", timeout: 8)
                s.scrollIntoView(prefix: "button.keyboard_shortcuts.change.", container: "popup.keyboard_shortcuts")
            },
            callouts: [.idPrefix("button.keyboard_shortcuts.change.")],
            action: { s in
                s.scrollIntoView(prefix: "button.keyboard_shortcuts.change.", container: "popup.keyboard_shortcuts")
                guard s.tap(.idPrefix("button.keyboard_shortcuts.change.")) else { return false }
                s.note("remap")
                return true
            })
    ]

    // MARK: Chapter 7 — clips and cuts (one clip, four detected cuts)

    static let clipBandY: CGFloat = 514
    static let selectClip: (HelpCaptureSession) -> Void = { s in
        _ = s.tap(.idPrefix("button.nle_clip."))
        s.pause(0.5)
    }

    static let chapter7: [HelpCaptureScript] = [
        HelpCaptureScript("guide-07-01-select-clip", start: "start-ch7",
            callouts: [.idPrefix("button.nle_clip.")],
            expect: ["selectedClipIndex", "playheadFrame"],
            action: { s in
                s.coordinate(x: editorCenterX + 240, y: clipBandY).tap()
                s.log.append("tap clip canvas")
                s.pause(0.6)
                return true
            }),
        HelpCaptureScript("guide-07-02-split-clip", start: "start-ch7",
            setup: { s in seek(400)(s); _ = ensureToolTarget(s, "clip") },
            callouts: [.id("trackpad.timeline"), .id("button.video.slice")],
            expect: ["clipCount"],
            action: { s in
                guard s.tap("button.video.slice") else { return false }
                return s.wait(timeout: 6) { (s.metric("clipCount") ?? 0) >= 2 }
                    || { s.failure = "the clip scissors did not split the clip"; return false }()
            }),
        HelpCaptureScript("guide-07-03-merge-clips", start: "start-ch7",
            setup: { s in
                seek(400)(s); _ = ensureToolTarget(s, "clip"); _ = s.tap("button.video.slice")
                _ = s.wait(timeout: 6) { (s.metric("clipCount") ?? 0) >= 2 }
                seek(400)(s); _ = ensureToolTarget(s, "clip"); s.note("at-cut")
            },
            callouts: [.id("trackpad.timeline"), .id("button.video.slice")],
            expect: ["clipCount"],
            action: { s in
                guard s.tap("button.video.slice") else { return false }
                if s.waitFor("popup.nle_clip_merge", timeout: 6) {
                    guard s.tap("button.nle_clip_merge.merge") else { return false }
                }
                return s.wait(timeout: 6) { s.metric("clipCount") == 1 }
                    || { s.failure = "clips were not merged"; return false }()
            }),
        HelpCaptureScript("guide-07-04-trim-clip", start: "start-ch7",
            setup: { s in seek(1660)(s); s.coordinate(x: editorCenterX - 120, y: clipBandY).tap(); s.pause(0.8); s.note("clip-end") },
            callouts: [.id("handle.nle_clip.help-example-clip.trailing.trim")],
            expect: ["clipDurationFrames"],
            action: { s in
                s.drag(.id("handle.nle_clip.help-example-clip.trailing.trim"), by: CGVector(dx: -260, dy: 0), hold: 0.3, slow: true)
            }),
        HelpCaptureScript("guide-07-05-reorder", start: "start-ch7",
            setup: { s in
                seek(400)(s); _ = ensureToolTarget(s, "clip"); _ = s.tap("button.video.slice")
                _ = s.wait(timeout: 6) { (s.metric("clipCount") ?? 0) >= 2 }
                _ = s.tap(.id("button.trackpad.clip_reorder.begin"), timeout: 6)
                s.pause(1.0); s.note("clip-edit")
            },
            callouts: [.id("button.trackpad.clip_reorder.begin"), .idPrefix("button.trackpad.clip_reorder.thumbnail.")],
            expect: ["clipOrder"],
            action: { s in
                guard let first = s.resolve(.idPrefix("button.trackpad.clip_reorder.thumbnail.")) else {
                    s.failure = "no clip thumbnail in the touch widget"; return false
                }
                s.drag(from: CGPoint(x: first.midX, y: first.midY), by: CGVector(dx: first.width * 1.3, dy: 0), hold: 0.9, slow: true)
                s.pause(1.0)
                return true
            }),
        HelpCaptureScript("guide-07-06-dissolve", start: "start-ch7",
            setup: { s in splitClip(at: 400)(s); seek(400)(s); s.pause(1.0) },
            callouts: [.idPrefix("button.nle_clip.transition.")],
            expect: ["transitionCount"],
            action: { s in
                guard s.tap(.idPrefix("button.nle_clip.transition.")) else { return false }
                guard s.waitFor("popup.clip_transition.editor", timeout: 8) else { return false }
                s.note("transition-editor")
                guard s.tap("button.clip_transition.apply") else { return false }
                return s.wait(timeout: 6) { (s.metric("transitionCount") ?? 0) >= 1 }
                    || { s.failure = "transition was not applied"; return false }()
            }),
        HelpCaptureScript("guide-07-07-align-cuts", start: "start-ch7",
            needsDevice: cutAnalysisDeviceReason,
            callouts: [.id("button.video_analysis.tab.cut"), .id("toggle.clip_analysis.subtitle_auto_snap")]),
        HelpCaptureScript("guide-07-08-silence-cuts", start: "start-ch7",
            setup: { s in
                guard openAutoCaptionTab(s, "cut") else { return }
                _ = s.tap("toggle.auto_caption_menu.silence_cut_split")
                s.note("silence-split")
            },
            callouts: [.id("toggle.auto_caption_menu.silence_cut_split"), .id("slider.auto_caption_menu.silence_minimum")],
            settle: 2.0,
            expect: ["cutCount", "clipCount"],
            action: { s in
                guard s.tap("button.video_analysis.tab.vad"), s.tap("button.waveform_vad_run.start") else { return false }
                return s.wait(timeout: 90) { (s.metric("cutCount") ?? 0) > 4 || (s.metric("clipCount") ?? 1) > 1 }
                    || { s.failure = "VAD with Split Silence did not add cuts; status: \(s.statusLogText())"; return false }()
            })
    ]

    // MARK: Chapter 8 — markers and chapters

    static let chapter8: [HelpCaptureScript] = [
        HelpCaptureScript("guide-08-01-add-marker", start: "start-ch8",
            setup: seek(100),
            callouts: [.id("timeline.surface.waveform_panel")],
            expect: ["markerCount"],
            action: { s in
                s.key("m")
                guard s.waitFor("popup.timeline_marker.memo", timeout: 6) else { return false }
                s.note("marker-memo")
                return s.tap("button.timeline_marker.memo.save")
            }),
        HelpCaptureScript("guide-08-02-jump-markers", start: "start-ch8",
            setup: chain(addMarker(at: 100), addMarker(at: 300), seek(0)),
            callouts: [.id("button.trackpad.special.next")],
            expect: ["playheadFrame"],
            action: { s in
                s.key("]")
                return s.metric("playheadFrame") == 100
                    || { s.failure = "] did not jump to the marker (frame \(s.metric("playheadFrame") ?? -1))"; return false }()
            }),
        HelpCaptureScript("guide-08-03-chapters", start: "start-ch8",
            setup: chain(addMarker(at: 100, chapter: "Intro"), addMarker(at: 700, chapter: "Demo"), seek(0)),
            callouts: [.id("button.youtube_chapters")],
            action: { s in
                guard s.tap("button.youtube_chapters") else { return false }
                return s.waitFor("list.chapters", timeout: 8)
            })
    ]

    // MARK: Chapter 9 — style (narrators assigned, default style)

    static let chapter9: [HelpCaptureScript] = [
        HelpCaptureScript("guide-09-01-text-style", start: "start-ch9",
            setup: { s in _ = openStylePanel(s) },
            callouts: [.id("button.subtitle_style.tab.text"), .id("button.subtitle_style.font_menu")],
            expect: ["styleFontName"],
            action: { s in
                guard s.tap("button.subtitle_style.font_menu") else { return false }
                guard s.waitFor("popup.subtitle_style.font_list", timeout: 8) else { return false }
                s.note("font-list")
                for name in ["Georgia", "Helvetica Neue", "Courier New", "Avenir Next", "Menlo"] where s.tap(.label(name), timeout: 2) {
                    return true
                }
                s.failure = "no font row could be tapped"; return false
            }),
        HelpCaptureScript("guide-09-02-border-shadow", start: "start-ch9",
            setup: { s in _ = openStylePanel(s); _ = s.tap(.label("Border"), timeout: 4); s.note("border-tab") },
            callouts: [.id("button.subtitle_style.tab.text"), .label("Border")],
            expect: ["styleBorderOn"],
            action: { s in s.setSlider(labelContains: "Border Width", to: 0.5) }),
        HelpCaptureScript("guide-09-03-background", start: "start-ch9",
            setup: { s in _ = openStylePanel(s); _ = s.tap("button.subtitle_style.tab.background") },
            callouts: [.id("button.subtitle_style.tab.background"), .id("toggle.subtitle_style.background")],
            expect: ["styleBackgroundOn"],
            action: { s in s.tap("toggle.subtitle_style.background") }),
        HelpCaptureScript("guide-09-04-speaker-style", start: "start-ch9",
            setup: { s in
                _ = openStylePanel(s); _ = s.tap("button.subtitle_style.tab.speaker")
                if s.element("toggle.subtitle_style.speaker").value as? String != "1" { _ = s.tap("toggle.subtitle_style.speaker") }
                s.note("speaker-tab")
            },
            callouts: [.id("button.subtitle_style.tab.speaker"), .id("toggle.subtitle_style.speaker"), .idPrefix("field.subtitle_style.speaker.prefix.")],
            expect: ["speakerStyleCount"],
            action: { s in
                guard s.type("Jessica", intoFieldPrefix: "field.subtitle_style.speaker.prefix.") else { return false }
                s.app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
                s.pause(0.8)
                return true
            }),
        HelpCaptureScript("guide-09-05-avatars", start: "start-ch9",
            setup: { s in
                _ = openStylePanel(s); _ = s.tap("button.subtitle_style.tab.speaker")
                if s.element("toggle.subtitle_style.speaker").value as? String != "1" { _ = s.tap("toggle.subtitle_style.speaker") }
                s.note("avatar-row")
            },
            callouts: [.id("button.subtitle_style.tab.speaker")],
            expect: ["avatarCount"],
            action: { s in
                for target in [HelpCaptureTarget.idPrefix("button.subtitle_style.avatar."), .idPrefix("button.speaker_avatar.option."), .label("More Avatars")]
                where s.tap(target, timeout: 2) {
                    s.note("avatar-picked")
                    _ = s.tap(.idPrefix("button.speaker_avatar.option."), timeout: 3)
                    return true
                }
                s.failure = "no avatar control found"; return false
            })
    ]

    // MARK: Chapter 10 — save and export

    static let chapter10: [HelpCaptureScript] = [
        exportStep("guide-10-01-save-srt", kind: "srt", expectKind: "srt"),
        exportStep("guide-10-02-webvtt", kind: "webvtt", expectKind: "vtt"),
        exportStep("guide-10-03-transparent-mov", kind: "transparentMOV", expectKind: "mov"),
        exportStep("guide-10-04-full-video", kind: "videoWithSubtitles", expectKind: "mov"),
        exportStep("guide-10-05-speed-cut", kind: "smartCutVideo", expectKind: "mov"),
        HelpCaptureScript("guide-10-06-fcpxml", start: "start-ch10",
            setup: { s in _ = openProjectExport(s) },
            callouts: [.id("button.project_export.final_cut"), .id("button.project_export.target.ipad"), .id("toggle.project_export.include_video")],
            settle: 2.5,
            expect: ["exportedFileKind", "exportedFileCount"],
            action: { s in
                guard s.tap("button.project_export.final_cut") else { return false }
                return s.wait(timeout: 30) { s.fullMetrics()["exportedFileKind"] as? String == "fcpxml" }
                    || { s.failure = "Final Cut export did not start"; return false }()
            }),
        HelpCaptureScript("guide-10-07-luma", start: "start-ch10",
            setup: { s in _ = openProjectExport(s) },
            callouts: [.id("button.project_export.luma")],
            settle: 2.5,
            expect: ["exportedFileKind", "popupOpen"],
            action: { s in
                guard s.tap("button.project_export.luma") else { return false }
                s.pause(1.5); s.note("luma-prompt")
                _ = s.tap(.label("Export"), timeout: 3)
                return s.wait(timeout: 30) { s.fullMetrics()["exportedFileKind"] as? String == "luma" }
                    || { s.failure = "LumaFusion export did not start"; return false }()
            }),
        HelpCaptureScript("guide-10-08-save-reopen", start: "start-ch10",
            setup: { s in
                seek(100)(s); _ = eraseSubtitleAtPlayhead(s)
                _ = s.wait(timeout: 6) { s.metric("projectSaved") == 0 }
            },
            callouts: [.id("button.save"), .id("button.project_menu")],
            settle: 2.0,
            expect: ["projectSaved"],
            action: { s in
                guard s.tap("button.save") else { return false }
                return s.wait(timeout: 20) { s.metric("projectSaved") == 1 }
                    || { s.failure = "project did not report saved"; return false }()
            }),
        HelpCaptureScript("guide-10-09-project-transfer", start: "start-ch10",
            setup: { s in _ = openProjectExport(s) },
            callouts: [.id("button.project_export.taption")],
            settle: 2.5,
            expect: ["exportedFileKind"],
            action: { s in
                guard s.tap("button.project_export.taption") else { return false }
                return s.wait(timeout: 30) { s.fullMetrics()["exportedFileKind"] as? String == "finalier" }
                    || { s.failure = "project export did not start"; return false }()
            })
    ]

    // MARK: Chapter 11 — advanced

    static let chapter11: [HelpCaptureScript] = [
        HelpCaptureScript("guide-11-01-queue-add", start: "start-ch11",
            callouts: [.id("button.openFiles")],
            expect: ["popupOpen"],
            action: { s in
                guard s.tap("button.openFiles") else { return false }
                s.pause(0.8); s.note("file-menu")
                guard s.tap(.label("Open as Queue"), timeout: 5) else { return false }
                return s.waitFor("popup.batch_caption_queue.import", timeout: 8)
            }),
        HelpCaptureScript("guide-11-02-queue-run", start: "start-ch11",
            needsDevice: "The Caption Queue takes videos from the Files or Photos picker (system UI) and the simulator has none; running it also needs the installed speech model.",
            callouts: [.id("button.openFiles")]),
        HelpCaptureScript("guide-11-03-translation", start: "start-ch11",
            setup: { s in _ = openAutoCaptionTab(s, "translation"); s.note("translation-tab") },
            callouts: [.id("button.video_analysis.tab.translation"), .id("toggle.auto_caption_menu.translation")],
            action: { s in
                let before = s.element("toggle.auto_caption_menu.translation").value as? String
                guard s.tap("toggle.auto_caption_menu.translation") else { return false }
                let after = s.element("toggle.auto_caption_menu.translation").value as? String
                guard before != after else { s.failure = "translation switch did not change"; return false }
                return true
            }),
        HelpCaptureScript("guide-11-04-correction-notes", start: "start-ch11",
            setup: { s in
                _ = openSettings(s, category: "ai"); _ = s.tap(.label("Correction Notes"), timeout: 4); s.note("correction-notes")
            },
            callouts: [.id("field.word_correction.from"), .id("field.word_correction.to"), .id("button.word_correction.add")],
            expect: ["correctionRuleCount"],
            action: { s in
                guard s.type("teh", intoFieldPrefix: "field.word_correction.from"),
                      s.type("the", intoFieldPrefix: "field.word_correction.to"),
                      s.tap("button.word_correction.add") else { return false }
                return s.wait(timeout: 6) { (s.metric("correctionRuleCount") ?? 0) >= 1 }
                    || { s.failure = "rule was not added"; return false }()
            }),
        HelpCaptureScript("guide-11-05-proofreading", start: "start-ch11",
            callouts: [.idLabelPrefix("row.subtitle_segment.2", "Subtitle 2,")],
            expect: ["popupOpen"],
            action: { s in
                guard s.doubleTap(.idLabelPrefix("row.subtitle_segment.2", "Subtitle 2,")) else { return false }
                return s.waitFor("popup.subtitle_proofreading", timeout: 8)
            }),
        HelpCaptureScript("guide-11-06-voice-input", start: "start-ch11",
            needsDevice: "Voice input listens through the microphone with on-device speech recognition; the simulator has no microphone capture or SFSpeechRecognizer support, so the panel never produces text.",
            callouts: [.id("button.voice")]),
        HelpCaptureScript("guide-11-08-script-record", start: "start-ch11",
            needsDevice: "Needs a .txt script chosen in the Files picker (system UI) and microphone recording; neither is available in the simulator.",
            callouts: [.id("button.openFiles"), .id("button.voice")]),
        HelpCaptureScript("guide-11-09-voice-script-nav", start: "start-ch11",
            needsDevice: "Follows the voice recording of 11-08, which needs the device microphone.",
            callouts: [.id("button.trackpad.special.previous"), .id("button.trackpad.special.next")]),
        HelpCaptureScript("guide-11-10-noise-filter", start: "start-ch11",
            setup: { s in _ = openAutoCaptionTab(s, "vad"); s.note("vad-tab") },
            callouts: [.id("button.video_analysis.tab.vad"), .id("toggle.audio_enhancement.apply_filter")],
            expect: ["noiseFilterOn"],
            action: { s in s.tap("toggle.audio_enhancement.apply_filter") })
    ]

    // MARK: Chapter 12 — settings, troubleshooting, legal

    static let chapter12: [HelpCaptureScript] = [
        HelpCaptureScript("guide-12-01-settings", start: "start-ch12",
            setup: { s in _ = openSettings(s) },
            callouts: [.id("button.settings.category.control"), .id("button.settings.category.display"), .id("button.settings.category.system")],
            expect: ["settingsCategory"],
            action: { s in s.tap("button.settings.category.display") }),
        HelpCaptureScript("guide-12-02-troubleshoot", start: "start-ch12",
            setup: { s in _ = openSettings(s, category: "system"); s.pause(1.5); s.note("system-tab") },
            callouts: [.id("button.settings.temporary_storage.clear")],
            settle: 2.0,
            action: { s in s.tap("button.settings.temporary_storage.clear") }),
        HelpCaptureScript("guide-12-03-legal", start: "start-ch12",
            setup: { s in _ = s.tap("button.help"); _ = s.waitFor("screen.help", timeout: 10) },
            callouts: [.idPrefix("button.help.legal.")],
            action: { s in
                guard s.tap(.idPrefix("button.help.legal.")) else { return false }
                return s.wait(timeout: 8) { s.exists("text.help.privacy_policy") || s.app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'tab.help.open_source.'")).count > 0 }
                    || { s.failure = "legal document did not open"; return false }()
            })
    ]
}
