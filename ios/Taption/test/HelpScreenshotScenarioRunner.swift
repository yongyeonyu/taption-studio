import Foundation
import SwiftUI

// DEX-171: Deterministic, owner-free Help-screenshot scenario runner.
//
// KPD-173 assigned 36 stable `imageName`s to the feature-topic Help slides in
// `HelpContent.swift`. Each name must be illustrated by a real screenshot of the
// production editor in an exact UI state. Most of those states are only ever
// reached through a live gesture (mid-pinch, long-press, two-finger split, live
// STT progress, …), which is not something Dex can reproduce deterministically
// by hand.
//
// This runner catalogs, per `imageName`, exactly which launch environment Dex
// must set (fixtures + the already-existing `AISS_FORCE_*` force-state seams) to
// drive the *real* production views into the target state, plus a stable
// accessibility-ready marker id and a crop region hint. At launch, when
// `TAPTION_HELP_SHOT=<imageName>` (or `=all`) is present on an internal DEBUG
// build, the runner publishes the marker and emits one automation JSONL row
// (`help_screenshot_scenario_ready`) so Dex can: launch -> wait on the marker ->
// capture -> crop -> name the PNG automatically.
//
// The registry (`HelpScreenshotScenarioRegistry`) is pure inert data and is
// compiled in every configuration so it can be unit-tested without a device.
// Only the runtime driver (`ContentViewModel` extension below) is `#if DEBUG`
// and internal-channel gated, so release builds never expose any force-state.

// MARK: - Scenario model (pure, testable, uncompiled force-state — data only)

/// Where the target UI lives. Determines whether the runner keeps the home menu
/// on screen, drives into the editor, or forces the Help screen itself.
nonisolated enum HelpScreenshotTargetScreen: String, Equatable, Sendable {
    case homeMenu
    case editor
    case editorPopup
    case settings
    case helpScreen
}

/// A cropping hint for Dex. Exact pixel rects are device/scale dependent, so the
/// runner publishes a named region the crop tool maps to a rectangle. The region
/// is emitted in the automation row and as the marker's accessibility value.
nonisolated enum HelpScreenshotCropRegion: String, Equatable, Sendable {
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
}

/// Whether the scenario is fully reachable at launch today (owner-free,
/// deterministic) or still needs a follow-up force-state seam before an
/// automated capture is faithful to the slide.
nonisolated enum HelpScreenshotReachability: Equatable, Sendable {
    /// Fully reproducible now: the listed launch environment drives the real
    /// production view into the exact state the slide describes.
    case launchReproducible
    /// The base surface is reachable now, but one detail of the slide (a
    /// long-press highlight, a live result overlay, a sub-tab selection) still
    /// needs a small additive force-state seam. `note` names the missing seam.
    case partialNeedsFollowUpSeam(note: String)
    /// The state genuinely cannot be forced yet without a new seam. `note` names
    /// the seam a follow-up should add. The runner still publishes a marker so
    /// Dex can capture manually, but the row is flagged `needs_follow_up_seam`.
    case needsFollowUpSeam(note: String)

    var automationStatus: String {
        switch self {
        case .launchReproducible:
            return "launch_reproducible"
        case .partialNeedsFollowUpSeam:
            return "partial_needs_follow_up_seam"
        case .needsFollowUpSeam:
            return "needs_follow_up_seam"
        }
    }

    var followUpNote: String? {
        switch self {
        case .launchReproducible:
            return nil
        case let .partialNeedsFollowUpSeam(note), let .needsFollowUpSeam(note):
            return note
        }
    }
}

/// One capture scenario, keyed by a Help slide `imageName`.
nonisolated struct HelpScreenshotScenario: Equatable, Sendable {
    /// Stable Help slide image name (matches `HelpContent.swift`). The single
    /// source of identity — the marker id and JSONL row derive from it.
    let imageName: String
    /// The launch environment Dex must set (in addition to `TAPTION_HELP_SHOT`).
    /// These are all existing, additive `AISS_FORCE_*` / preload seams — the
    /// runner does not invent new injection paths.
    let launchEnvironment: [String: String]
    let targetScreen: HelpScreenshotTargetScreen
    let cropRegion: HelpScreenshotCropRegion
    let reachability: HelpScreenshotReachability
    /// Human-readable summary of what the shot must show (mirrors the spec's
    /// "must clearly show" column) — emitted in the JSONL row for auditability.
    let mustShow: String

    /// Stable accessibility identifier Dex waits on before capturing.
    var markerID: String {
        HelpScreenshotScenarioRegistry.markerID(for: imageName)
    }

    /// Deterministic, sorted string form of the launch environment for the row.
    var launchEnvironmentSummary: String {
        launchEnvironment
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: " ")
    }
}

// MARK: - Registry (single source of truth, keyed by the 36 imageNames)

nonisolated enum HelpScreenshotScenarioRegistry {
    /// Marker ids are derived purely from the imageName so a new Help image
    /// cannot silently drift away from its marker.
    static let markerPrefix = "help.shot.ready."

    static func markerID(for imageName: String) -> String {
        markerPrefix + imageName
    }

    /// The environment key that requests a shot (value = an imageName or `all`).
    static let requestEnvironmentKey = "TAPTION_HELP_SHOT"
    static let requestAllValue = "all"

    /// A representative fixtured editor with a video + a handful of subtitles.
    /// Reuses the existing local-fixture preload seam so the runner never
    /// reinvents media/subtitle injection.
    private static let editorMediaFixture: [String: String] = [
        "AISS_PRELOAD_LOCAL_FIXTURE": "1",
        "AISS_FORCE_SEEK_TO_FIRST_SUBTITLE": "1"
    ]

    private static let multiclipFixture: [String: String] = [
        "AISS_PRELOAD_LOCAL_FIXTURE": "1",
        "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"
    ]

    private static func editor(_ extra: [String: String] = [:]) -> [String: String] {
        editorMediaFixture.merging(extra) { _, new in new }
    }

    private static func multiclip(_ extra: [String: String] = [:]) -> [String: String] {
        multiclipFixture.merging(extra) { _, new in new }
    }

    /// The 36 feature-topic scenarios, in Help topic order.
    static let scenarios: [HelpScreenshotScenario] = [
        // Topic 1 — Get Started: Open and Play
        HelpScreenshotScenario(
            imageName: "help_getting_started_open_file",
            launchEnvironment: [:],
            targetScreen: .homeMenu,
            cropRegion: .homeMenu,
            reachability: .launchReproducible,
            mustShow: "The File open button and same-name video+subtitle auto-pairing."
        ),
        HelpScreenshotScenario(
            imageName: "help_getting_started_open_sources",
            launchEnvironment: [:],
            targetScreen: .homeMenu,
            cropRegion: .homeMenu,
            reachability: .launchReproducible,
            mustShow: "Video (Photos) + Project entries + subtitle-only open option."
        ),
        HelpScreenshotScenario(
            imageName: "help_getting_started_waveform_loaded",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
            mustShow: "The auto-drawn waveform + ruler + subtitle segments."
        ),
        HelpScreenshotScenario(
            imageName: "help_getting_started_video_playback",
            launchEnvironment: editor(["AISS_FORCE_VIDEO_PLAYBACK_TAP_OVERLAY": "1"]),
            targetScreen: .editor,
            cropRegion: .videoPreview,
            reachability: .launchReproducible,
            mustShow: "The video preview and its tap-to-play/pause affordance."
        ),
        HelpScreenshotScenario(
            imageName: "help_getting_started_resize_handle",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .videoPreview,
            reachability: .launchReproducible,
            mustShow: "The L-shaped resize handle in the bottom-left of the preview."
        ),
        HelpScreenshotScenario(
            imageName: "help_getting_started_media_info",
            launchEnvironment: editor(["AISS_FORCE_VIDEO_INFO_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
            mustShow: "Detailed media info (resolution, format)."
        ),

        // Topic 2 — Navigate and Zoom the Timeline
        HelpScreenshotScenario(
            imageName: "help_timeline_global_canvas",
            launchEnvironment: editor(["AISS_FORCE_GLOBAL_CANVAS_OVERLAP": "1"]),
            targetScreen: .editor,
            cropRegion: .topGlobalCanvas,
            reachability: .launchReproducible,
            mustShow: "Purple (empty) vs blue (subtitle) regions across the clip."
        ),
        HelpScreenshotScenario(
            imageName: "help_timeline_zoom_buttons",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
            mustShow: "The plus/minus waveform zoom buttons."
        ),
        HelpScreenshotScenario(
            imageName: "help_timeline_fit_presets",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
            mustShow: "Both fit-preset icons (triangle 8s / square fit-all)."
        ),
        HelpScreenshotScenario(
            imageName: "help_timeline_touch_zoom",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
            mustShow: "The touch widget over the waveform (pinch-to-zoom surface)."
        ),
        HelpScreenshotScenario(
            imageName: "help_timeline_frame_scrub",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .needsFollowUpSeam(
                note: "Purple fine-scrub playhead is only rendered mid long-press. "
                    + "Needs a DEBUG flag (e.g. AISS_FORCE_FINE_SCRUB_PLAYHEAD) that "
                    + "renders the playhead in its purple frame-precise appearance "
                    + "in the playhead color resolver."
            ),
            mustShow: "The purple playhead in frame-precise scrub mode."
        ),
        HelpScreenshotScenario(
            imageName: "help_timeline_nav_loop_buttons",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .bottomEditMenu,
            reachability: .launchReproducible,
            mustShow: "Prev/next subtitle buttons + the loop control."
        ),

        // Topic 3 — Edit Subtitles and Shortcuts
        HelpScreenshotScenario(
            imageName: "help_subtitle_state_colors",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .needsFollowUpSeam(
                note: "The three simultaneous state colors (selected=blue, "
                    + "timing-adjusted=red, text-edited=yellow) require pre-seeded "
                    + "per-segment edit states. Needs a DEBUG flag (e.g. "
                    + "AISS_FORCE_SUBTITLE_STATE_COLOR_FIXTURE) that marks one "
                    + "fixture cue timing-dirty and one text-dirty while a third is "
                    + "selected."
            ),
            mustShow: "The three state colors side by side."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_edit_buttons",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .bottomEditMenu,
            reachability: .launchReproducible,
            mustShow: "Cap/Row/Del buttons and the timestamp + text edit entry points."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_resize_handles",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .partialNeedsFollowUpSeam(
                note: "Left/right arrow handles show on the selected segment now. "
                    + "The neon-yellow long-pressed move state needs a DEBUG flag "
                    + "(e.g. AISS_FORCE_SUBTITLE_HANDLE_MOVE_HIGHLIGHT) that renders "
                    + "the handle in its long-pressed neon appearance."
            ),
            mustShow: "Left/right arrow resize handles (+ neon move state if possible)."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_diamond_handle",
            launchEnvironment: editor(["AISS_FORCE_SUBTITLE_MERGE_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
            mustShow: "The shared-boundary diamond handle between two cues (merge popup)."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_playhead_split",
            launchEnvironment: editor(["AISS_FORCE_SUBTITLE_SPLIT_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
            mustShow: "The green playhead and the split-at-playhead affordance."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_floating_keyboard",
            launchEnvironment: editor(["AISS_FORCE_KEYBOARD_LAYOUT": "1"]),
            targetScreen: .editor,
            cropRegion: .floatingKeyboard,
            reachability: .partialNeedsFollowUpSeam(
                note: "The floating keyboard + center move button show now. The "
                    + "white long-pressed active move-button state needs a DEBUG "
                    + "flag (e.g. AISS_FORCE_KEYBOARD_MOVE_BUTTON_ACTIVE)."
            ),
            mustShow: "The floating keyboard + the white move/reposition button."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_keyboard_shortcuts",
            launchEnvironment: editor(["AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "shortcuts"]),
            targetScreen: .editor,
            cropRegion: .fullScreen,
            reachability: .launchReproducible,
            mustShow: "The keyboard shortcut set (Space, F2, arrows, Control/Shift, Option/Alt, Tab)."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_undo_redo",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .bottomEditMenu,
            reachability: .launchReproducible,
            mustShow: "The touch widget as the undo/redo surface."
        ),

        // Topic 4 — Edit Clips and Cuts (multi-clip fixture)
        HelpScreenshotScenario(
            imageName: "help_clip_select_box",
            launchEnvironment: multiclip(["AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT": "1"]),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
            mustShow: "Yellow-bordered selected clip + yellow first/last-frame jump buttons."
        ),
        HelpScreenshotScenario(
            imageName: "help_clip_split_merge",
            launchEnvironment: multiclip(["AISS_FORCE_NLE_CLIP_MERGE_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
            mustShow: "Split-at-playhead / merge affordance on clips."
        ),
        HelpScreenshotScenario(
            imageName: "help_clip_delete_and_cut_analysis",
            launchEnvironment: multiclip(),
            targetScreen: .editor,
            cropRegion: .videoPreview,
            reachability: .launchReproducible,
            mustShow: "The X clip-delete button (and auto-split boundaries if shown)."
        ),
        HelpScreenshotScenario(
            imageName: "help_clip_ruler_cut_pins",
            launchEnvironment: multiclip([
                "AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING": "1",
                "AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS": "1"
            ]),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .partialNeedsFollowUpSeam(
                note: "Triangle cut pins render once cut boundaries exist; the "
                    + "multi-clip fixture provides boundaries at clip joins. The "
                    + "mid-drag highlighted pin state still needs a DEBUG flag "
                    + "(e.g. AISS_FORCE_CUT_PIN_DRAG_HIGHLIGHT)."
            ),
            mustShow: "Triangle pins on the ruler marking cut boundaries."
        ),
        HelpScreenshotScenario(
            imageName: "help_clip_magnetic_snap",
            launchEnvironment: multiclip([
                "AISS_FORCE_SUBTITLE_SNAP_FEEDBACK": "1",
                "AISS_FORCE_SUBTITLE_SNAP_FEEDBACK_KIND": "cut_boundary"
            ]),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
            mustShow: "The magnetic snap to cut boundaries / the auto-snap feedback."
        ),

        // Topic 5 — Speech Recognition and Video Analysis
        HelpScreenshotScenario(
            imageName: "help_speech_stt_start",
            launchEnvironment: editor(["AISS_FORCE_VOICE_SPEECH_PANEL": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .rightPanel,
            reachability: .launchReproducible,
            mustShow: "Model selection, download, and the Start button."
        ),
        HelpScreenshotScenario(
            imageName: "help_speech_recognition_progress",
            launchEnvironment: editor(["AISS_FORCE_VOICE_SPEECH_PANEL": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .bottomEditMenu,
            reachability: .needsFollowUpSeam(
                note: "The blue in-progress menu button + progress readout require a "
                    + "live recognition task. Needs a DEBUG flag (e.g. "
                    + "AISS_FORCE_STT_PROGRESS_STATE) that pins the menu into a "
                    + "recognizing phase with a fixed progress fraction, without "
                    + "running a real model."
            ),
            mustShow: "The blue in-progress menu button + progress readout."
        ),
        HelpScreenshotScenario(
            imageName: "help_speech_model_storage",
            launchEnvironment: editor([
                "AISS_FORCE_MODEL_STORAGE_FIXTURE": "1",
                "AISS_FORCE_EDITOR_SETTINGS_POPUP": "1"
            ]),
            targetScreen: .settings,
            cropRegion: .settingsPanel,
            reachability: .launchReproducible,
            mustShow: "Per-model storage usage + delete-to-free-space control."
        ),
        HelpScreenshotScenario(
            imageName: "help_speech_video_analysis_tabs",
            launchEnvironment: editor(["AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .partialNeedsFollowUpSeam(
                note: "Both VAD and Cut Analysis tabs show now. The completed red "
                    + "VAD speech bands on the waveform need a DEBUG flag (e.g. "
                    + "AISS_FORCE_VAD_RESULT_BANDS_FIXTURE) that seeds completed "
                    + "speech regions."
            ),
            mustShow: "Both tabs + red VAD speech bands."
        ),
        HelpScreenshotScenario(
            imageName: "help_speech_cut_precision",
            launchEnvironment: editor(["AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
            mustShow: "The Cut Analysis precision control (-10 ... +10)."
        ),
        HelpScreenshotScenario(
            imageName: "help_speech_vad_options",
            launchEnvironment: editor(["AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
            mustShow: "Both VAD toggles (Auto Cut Boundaries, Subtitle Auto Snap)."
        ),

        // Topic 6 — Style and Export
        HelpScreenshotScenario(
            imageName: "help_style_text_tab",
            launchEnvironment: editor(["AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
            mustShow: "Font/size + alignment/spacing/weight/color controls."
        ),
        HelpScreenshotScenario(
            imageName: "help_style_background_effect_tabs",
            launchEnvironment: editor(["AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .needsFollowUpSeam(
                note: "The style popup opens on the Text tab. The Background and "
                    + "Effect tabs need a DEBUG flag (e.g. "
                    + "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=background|effect) that "
                    + "pins the selected tab."
            ),
            mustShow: "Background box + effect (border/shadow) controls."
        ),
        HelpScreenshotScenario(
            imageName: "help_style_save_srt",
            launchEnvironment: editor(),
            targetScreen: .editor,
            cropRegion: .bottomEditMenu,
            reachability: .needsFollowUpSeam(
                note: "The Save/SRT menu is a user-invoked menu with no launch "
                    + "forcer. Needs a DEBUG flag (e.g. AISS_FORCE_SAVE_MENU) that "
                    + "presents the save/share menu at launch."
            ),
            mustShow: "The SRT save/share entry point."
        ),
        HelpScreenshotScenario(
            imageName: "help_style_export_video",
            launchEnvironment: editor(["AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .needsFollowUpSeam(
                note: "The Export tab lives inside the caption panel. Needs the same "
                    + "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=export tab-pin seam as "
                    + "the background/effect shot."
            ),
            mustShow: "The video export options (subtitles-only vs burn-in)."
        ),
        HelpScreenshotScenario(
            imageName: "help_style_export_fcpxml",
            launchEnvironment: editor(["AISS_FORCE_FCPXML_EXPORT": "menu"]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .partialNeedsFollowUpSeam(
                note: "AISS_FORCE_FCPXML_EXPORT drives the FCPXML export flow. Verify "
                    + "the `menu` mode surfaces the For iPad / For Mac + exclude-video "
                    + "options rather than immediately exporting; if it exports, a "
                    + "menu-only mode is the follow-up seam."
            ),
            mustShow: "The Final Cut export options (For iPad / For Mac + exclude-video)."
        )
    ]

    static let scenariosByImageName: [String: HelpScreenshotScenario] = Dictionary(
        uniqueKeysWithValues: scenarios.map { ($0.imageName, $0) }
    )

    static var imageNames: [String] {
        scenarios.map(\.imageName)
    }

    static func scenario(for imageName: String) -> HelpScreenshotScenario? {
        scenariosByImageName[imageName]
    }
}

extension Notification.Name {
    /// Posted by the runner when a Help-screenshot scenario is staged. `userInfo`
    /// carries `imageName`, `markerID`, and `cropRegion` so a view can surface the
    /// accessibility-ready marker Dex waits on.
    static let helpScreenshotScenarioReady = Notification.Name("HelpScreenshotScenarioReady")
}

nonisolated enum HelpScreenshotScenarioNotificationKey {
    static let imageName = "imageName"
    static let markerID = "markerID"
    static let cropRegion = "cropRegion"
}

#if DEBUG
extension ContentViewModel {
    private static var didStartHelpScreenshotScenario = false

    /// Launch hook, mirroring `runBetaDeviceTestIfRequested`. Internal-channel +
    /// DEBUG gated: release builds never see any force-state. Reads
    /// `TAPTION_HELP_SHOT` (an imageName or `all`), publishes the
    /// accessibility-ready marker, and emits one `help_screenshot_scenario_ready`
    /// automation row per staged shot so Dex can launch -> wait -> capture -> crop
    /// -> name each PNG automatically.
    func runHelpScreenshotScenarioIfRequested(environment: [String: String]) {
        guard let requested = environment[HelpScreenshotScenarioRegistry.requestEnvironmentKey],
              !requested.isEmpty else {
            return
        }
        guard appEnvironment.channel == .internalBuild else {
            logAutomation(
                "help_screenshot_scenario_rejected",
                fields: [
                    "reason": .string("not_internal_channel"),
                    "app_channel": .string(appEnvironment.channel.rawValue),
                    "requested": .string(requested),
                    "status": .string("rejected")
                ]
            )
            return
        }
        guard !Self.didStartHelpScreenshotScenario else {
            logAutomation(
                "help_screenshot_scenario_ignored",
                fields: ["reason": .string("already_started")]
            )
            return
        }
        Self.didStartHelpScreenshotScenario = true

        if requested == HelpScreenshotScenarioRegistry.requestAllValue {
            emitHelpScreenshotScenarioCatalog(environment: environment)
            return
        }

        guard let scenario = HelpScreenshotScenarioRegistry.scenario(for: requested) else {
            logAutomation(
                "help_screenshot_scenario_rejected",
                fields: [
                    "reason": .string("unknown_image_name"),
                    "requested": .string(requested),
                    "known_image_name_count": .int(HelpScreenshotScenarioRegistry.imageNames.count),
                    "status": .string("rejected")
                ]
            )
            return
        }

        stageHelpScreenshotScenario(scenario, environment: environment, publishesMarker: true)
    }

    private func emitHelpScreenshotScenarioCatalog(environment: [String: String]) {
        logAutomation(
            "help_screenshot_scenario_catalog",
            fields: [
                "scenario_count": .int(HelpScreenshotScenarioRegistry.scenarios.count),
                "status": .string("ok")
            ]
        )
        for scenario in HelpScreenshotScenarioRegistry.scenarios {
            stageHelpScreenshotScenario(scenario, environment: environment, publishesMarker: false)
        }
    }

    private func stageHelpScreenshotScenario(
        _ scenario: HelpScreenshotScenario,
        environment: [String: String],
        publishesMarker: Bool
    ) {
        let missingFlags = scenario.launchEnvironment
            .filter { environment[$0.key] != $0.value }
            .keys
            .sorted()
        let launchSatisfied = missingFlags.isEmpty

        var fields: [String: AutomationLogValue] = [
            "image_name": .string(scenario.imageName),
            "marker_id": .string(scenario.markerID),
            "target_screen": .string(scenario.targetScreen.rawValue),
            "crop_region": .string(scenario.cropRegion.rawValue),
            "reachability": .string(scenario.reachability.automationStatus),
            "launch_environment": .string(scenario.launchEnvironmentSummary),
            "launch_environment_satisfied": .bool(launchSatisfied),
            "missing_launch_flags": .string(missingFlags.joined(separator: ",")),
            "must_show": .string(scenario.mustShow),
            "published_marker": .bool(publishesMarker)
        ]
        if let followUpNote = scenario.reachability.followUpNote {
            fields["follow_up_seam"] = .string(followUpNote)
        }
        fields["status"] = .string(launchSatisfied ? "ok" : "missing_launch_flags")
        logAutomation("help_screenshot_scenario_ready", fields: fields)

        guard publishesMarker else { return }
        NotificationCenter.default.post(
            name: .helpScreenshotScenarioReady,
            object: nil,
            userInfo: [
                HelpScreenshotScenarioNotificationKey.imageName: scenario.imageName,
                HelpScreenshotScenarioNotificationKey.markerID: scenario.markerID,
                HelpScreenshotScenarioNotificationKey.cropRegion: scenario.cropRegion.rawValue
            ]
        )
    }
}
#endif

/// Applies the accessibility-ready marker Dex waits on. On an internal DEBUG
/// build it listens for `helpScreenshotScenarioReady` and stamps the staged
/// scenario's marker id (`help.shot.ready.<imageName>`) as the root view's
/// accessibility identifier, with the crop region as its accessibility value.
/// In release builds it is an inert passthrough — no marker is ever exposed.
struct HelpScreenshotScenarioMarkerModifier: ViewModifier {
    #if DEBUG
    @State private var markerID: String?
    @State private var cropRegion: String?

    func body(content: Content) -> some View {
        content
            .accessibilityIdentifier(markerID ?? "")
            .accessibilityValue(cropRegion ?? "")
            .onReceive(NotificationCenter.default.publisher(for: .helpScreenshotScenarioReady)) { note in
                markerID = note.userInfo?[HelpScreenshotScenarioNotificationKey.markerID] as? String
                cropRegion = note.userInfo?[HelpScreenshotScenarioNotificationKey.cropRegion] as? String
            }
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}
