import Foundation

/// Identifies whether a capture starts on screen, enters the editor, or opens Help.
public enum HelpScreenshotTargetScreen: String, Equatable, Sendable {
    case homeMenu
    case editor
    case editorPopup
    case settings
    case helpScreen
}

/// A cropping hint for Dex. Exact pixel rects are device/scale dependent, so the
/// runner publishes a named region the crop tool maps to a rectangle. The region
/// is emitted in the automation row and as the marker's accessibility value.
public enum HelpScreenshotCropRegion: String, Equatable, Sendable {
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
public enum HelpScreenshotReachability: Equatable, Sendable {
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

    public var automationStatus: String {
        switch self {
        case .launchReproducible:
            return "launch_reproducible"
        case .partialNeedsFollowUpSeam:
            return "partial_needs_follow_up_seam"
        case .needsFollowUpSeam:
            return "needs_follow_up_seam"
        }
    }

    public var followUpNote: String? {
        switch self {
        case .launchReproducible:
            return nil
        case let .partialNeedsFollowUpSeam(note), let .needsFollowUpSeam(note):
            return note
        }
    }
}

/// One capture scenario, keyed by a Help slide `imageName`.
public struct HelpScreenshotScenario: Equatable, Sendable {
    /// Stable Help slide image name (matches `HelpContent.swift`). The single
    /// source of identity — the marker id and JSONL row derive from it.
    public let imageName: String
    /// The launch environment Dex must set (in addition to `TAPTION_HELP_SHOT`).
    /// These are all existing, additive `AISS_FORCE_*` / preload seams — the
    /// runner does not invent new injection paths.
    public let launchEnvironment: [String: String]
    public let targetScreen: HelpScreenshotTargetScreen
    public let cropRegion: HelpScreenshotCropRegion
    public let reachability: HelpScreenshotReachability
    /// Human-readable summary of what the shot must show (mirrors the spec's
    /// "must clearly show" column) — emitted in the JSONL row for auditability.
    public let mustShow: String

    /// Stable accessibility identifier Dex waits on before capturing.
    public var markerID: String {
        HelpScreenshotScenarioRegistry.markerID(for: imageName)
    }

    /// Deterministic, sorted string form of the launch environment for the row.
    public var launchEnvironmentSummary: String {
        launchEnvironment
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: " ")
    }
}

// MARK: - Registry (single source of truth, keyed by the 39 imageNames)

public enum HelpScreenshotScenarioRegistry {
    /// Marker ids are derived purely from the imageName so a new Help image
    /// cannot silently drift away from its marker.
    public static let markerPrefix = "help.shot.ready."

    public static func markerID(for imageName: String) -> String {
        markerPrefix + imageName
    }

    /// The environment key that requests a shot (value = an imageName or `all`).
    public static let requestEnvironmentKey = "TAPTION_HELP_SHOT"
    public static let requestAllValue = "all"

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

    /// The 39 feature-topic scenarios, in Help topic order.
    public static let scenarios: [HelpScreenshotScenario] = [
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
            launchEnvironment: editor(["AISS_FORCE_FINE_SCRUB_PLAYHEAD": "1"]),
            targetScreen: .editor,
            cropRegion: .timelineStrip,
            reachability: .launchReproducible,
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
            launchEnvironment: editor([
                "AISS_FORCE_SUBTITLE_STYLE_POPUP": "1",
                "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "background",
            ]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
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
            launchEnvironment: editor([
                "AISS_FORCE_SUBTITLE_STYLE_POPUP": "1",
                "AISS_FORCE_SUBTITLE_STYLE_FOOTER_EXPORT": "1",
            ]),
            targetScreen: .editorPopup,
            cropRegion: .centerPopup,
            reachability: .launchReproducible,
            mustShow: "The paired footer video export options (transparent MOV vs full video)."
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
        ),

        // Topic 9 — Subtitle Learning and AI Training
        HelpScreenshotScenario(
            imageName: "help_subtitle_learning_style_policy",
            launchEnvironment: editor([
                "AISS_FORCE_EDITOR_SETTINGS_POPUP": "1"
            ]),
            targetScreen: .settings,
            cropRegion: .settingsPanel,
            reachability: .needsFollowUpSeam(
                note: "Settings opens deterministically, but the Subtitle Learning "
                    + "policy section needs a DEBUG navigation seam that selects AI, "
                    + "Subtitle Learning, and its policy status."
            ),
            mustShow: "Subtitle Learning style policy and the separate boundary/timing proposal model."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_learning_mac_artifact",
            launchEnvironment: editor([
                "AISS_FORCE_EDITOR_SETTINGS_POPUP": "1"
            ]),
            targetScreen: .settings,
            cropRegion: .settingsPanel,
            reachability: .needsFollowUpSeam(
                note: "Settings opens deterministically, but a DEBUG navigation and "
                    + "fixture seam must select the Mac artifact panel and provide "
                    + "fixed signed artifact metadata."
            ),
            mustShow: "Mac trainer artifact import, held-out validation, base model, revision, license, and SHA-256."
        ),
        HelpScreenshotScenario(
            imageName: "help_subtitle_learning_dataset_sources",
            launchEnvironment: editor([
                "AISS_FORCE_EDITOR_SETTINGS_POPUP": "1"
            ]),
            targetScreen: .settings,
            cropRegion: .settingsPanel,
            reachability: .needsFollowUpSeam(
                note: "Settings opens deterministically, but a DEBUG navigation seam "
                    + "must select Subtitle Learning and expose the dataset-source "
                    + "chooser without invoking Photos or Files pickers."
            ),
            mustShow: "Current Project, Files, and Photos Album dataset sources with matching subtitle selection."
        )
    ]

    public static let scenariosByImageName: [String: HelpScreenshotScenario] = Dictionary(
        uniqueKeysWithValues: scenarios.map { ($0.imageName, $0) }
    )

    public static var imageNames: [String] {
        scenarios.map(\.imageName)
    }

    public static func scenario(for imageName: String) -> HelpScreenshotScenario? {
        scenariosByImageName[imageName]
    }
}
