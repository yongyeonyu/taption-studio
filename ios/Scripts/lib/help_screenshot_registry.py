#!/usr/bin/env python3
"""Device-free mirror of HelpScreenshotScenarioRegistry (DEX-176 capture host).

The Swift registry (`ios/Taption/test/HelpScreenshotScenarioRunner.swift`) is the
single source of truth for the 36 Help-screenshot scenarios. That registry only
exists inside the compiled app, so the Mac-side capture host cannot introspect it
at plan time (no Xcode, no running app). This module is a hand-maintained MIRROR
of the registry's inert data: per `imageName` it records the extra launch flags,
the crop region, and the reachability class. It exists so the thin driver
(`capture_help_screenshots.sh`) and its unittest can resolve the launch
environment and the 28-immediate / follow-up split WITHOUT a device.

If the Swift registry changes, update this mirror in lockstep. The Swift-side
`HelpScreenshotScenarioRegistryTests` guards the registry against Help-content
drift; a small `test_capture_help_screenshots.py` guards this mirror's shape.

Reachability classes (mirrors `HelpScreenshotReachability.automationStatus`):
  - "launch_reproducible"            fully reproducible at launch today.
  - "partial_needs_follow_up_seam"   base surface reachable now, one detail of
                                     the slide still needs an additive seam.
  - "needs_follow_up_seam"           genuinely cannot be forced without a new
                                     seam.

`--all-immediate` captures ONLY "launch_reproducible" scenarios. Both follow-up
classes are SKIPPED (logged as "follow-up seam pending"), never placeholdered.
When the missing seams are implemented, the same host captures them with no
new orchestration — flip the reachability here (and in the registry) to
"launch_reproducible".
"""
from __future__ import annotations

import argparse
import json
import shlex
import sys


# The two shared fixture bundles, mirroring the registry's editor()/multiclip().
_FIXTURE = {
    "AISS_PRELOAD_LOCAL_FIXTURE": "1",
    "AISS_FORCE_SEEK_TO_FIRST_SUBTITLE": "1",
}
_MULTICLIP = {
    "AISS_PRELOAD_LOCAL_FIXTURE": "1",
    "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
}

LAUNCH_REPRODUCIBLE = "launch_reproducible"
PARTIAL = "partial_needs_follow_up_seam"
NEEDS = "needs_follow_up_seam"


def _editor(extra: dict | None = None) -> dict:
    env = dict(_FIXTURE)
    if extra:
        env.update(extra)
    return env


def _multiclip(extra: dict | None = None) -> dict:
    env = dict(_MULTICLIP)
    if extra:
        env.update(extra)
    return env


# One dict per scenario, in Help topic order (mirrors registry `scenarios`).
#   image_name    stable Help slide name (identity; marker id derives from it)
#   launch        extra launch flags Dex must set (besides TAPTION_HELP_SHOT)
#   crop_region   named crop region (marker accessibility value)
#   reachability  one of the three classes above
SCENARIOS: list[dict] = [
    # Topic 1 — Get Started: Open and Play
    {"image_name": "help_getting_started_open_file", "launch": {}, "crop_region": "homeMenu", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_getting_started_open_sources", "launch": {}, "crop_region": "homeMenu", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_getting_started_waveform_loaded", "launch": _editor(), "crop_region": "timelineStrip", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_getting_started_video_playback", "launch": _editor({"AISS_FORCE_VIDEO_PLAYBACK_TAP_OVERLAY": "1"}), "crop_region": "videoPreview", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_getting_started_resize_handle", "launch": _editor(), "crop_region": "videoPreview", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_getting_started_media_info", "launch": _editor({"AISS_FORCE_VIDEO_INFO_POPUP": "1"}), "crop_region": "centerPopup", "reachability": LAUNCH_REPRODUCIBLE},
    # Topic 2 — Navigate and Zoom the Timeline
    {"image_name": "help_timeline_global_canvas", "launch": _editor({"AISS_FORCE_GLOBAL_CANVAS_OVERLAP": "1"}), "crop_region": "topGlobalCanvas", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_timeline_zoom_buttons", "launch": _editor(), "crop_region": "timelineStrip", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_timeline_fit_presets", "launch": _editor(), "crop_region": "timelineStrip", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_timeline_touch_zoom", "launch": _editor(), "crop_region": "timelineStrip", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_timeline_frame_scrub", "launch": _editor(), "crop_region": "timelineStrip", "reachability": NEEDS},
    {"image_name": "help_timeline_nav_loop_buttons", "launch": _editor(), "crop_region": "bottomEditMenu", "reachability": LAUNCH_REPRODUCIBLE},
    # Topic 3 — Edit Subtitles and Shortcuts
    {"image_name": "help_subtitle_state_colors", "launch": _editor(), "crop_region": "timelineStrip", "reachability": NEEDS},
    {"image_name": "help_subtitle_edit_buttons", "launch": _editor(), "crop_region": "bottomEditMenu", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_subtitle_resize_handles", "launch": _editor(), "crop_region": "timelineStrip", "reachability": PARTIAL},
    {"image_name": "help_subtitle_diamond_handle", "launch": _editor({"AISS_FORCE_SUBTITLE_MERGE_POPUP": "1"}), "crop_region": "timelineStrip", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_subtitle_playhead_split", "launch": _editor({"AISS_FORCE_SUBTITLE_SPLIT_POPUP": "1"}), "crop_region": "centerPopup", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_subtitle_floating_keyboard", "launch": _editor({"AISS_FORCE_KEYBOARD_LAYOUT": "1"}), "crop_region": "floatingKeyboard", "reachability": PARTIAL},
    {"image_name": "help_subtitle_keyboard_shortcuts", "launch": _editor({"AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "shortcuts"}), "crop_region": "fullScreen", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_subtitle_undo_redo", "launch": _editor(), "crop_region": "bottomEditMenu", "reachability": LAUNCH_REPRODUCIBLE},
    # Topic 4 — Edit Clips and Cuts (multi-clip fixture)
    {"image_name": "help_clip_select_box", "launch": _multiclip({"AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT": "1"}), "crop_region": "timelineStrip", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_clip_split_merge", "launch": _multiclip({"AISS_FORCE_NLE_CLIP_MERGE_POPUP": "1"}), "crop_region": "centerPopup", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_clip_delete_and_cut_analysis", "launch": _multiclip(), "crop_region": "videoPreview", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_clip_ruler_cut_pins", "launch": _multiclip({"AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING": "1", "AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS": "1"}), "crop_region": "timelineStrip", "reachability": PARTIAL},
    {"image_name": "help_clip_magnetic_snap", "launch": _multiclip({"AISS_FORCE_SUBTITLE_SNAP_FEEDBACK": "1", "AISS_FORCE_SUBTITLE_SNAP_FEEDBACK_KIND": "cut_boundary"}), "crop_region": "timelineStrip", "reachability": LAUNCH_REPRODUCIBLE},
    # Topic 5 — Speech Recognition and Video Analysis
    {"image_name": "help_speech_stt_start", "launch": _editor({"AISS_FORCE_VOICE_SPEECH_PANEL": "1"}), "crop_region": "rightPanel", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_speech_recognition_progress", "launch": _editor({"AISS_FORCE_VOICE_SPEECH_PANEL": "1"}), "crop_region": "bottomEditMenu", "reachability": NEEDS},
    {"image_name": "help_speech_model_storage", "launch": _editor({"AISS_FORCE_MODEL_STORAGE_FIXTURE": "1", "AISS_FORCE_EDITOR_SETTINGS_POPUP": "1"}), "crop_region": "settingsPanel", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_speech_video_analysis_tabs", "launch": _editor({"AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"}), "crop_region": "centerPopup", "reachability": PARTIAL},
    {"image_name": "help_speech_cut_precision", "launch": _editor({"AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"}), "crop_region": "centerPopup", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_speech_vad_options", "launch": _editor({"AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"}), "crop_region": "centerPopup", "reachability": LAUNCH_REPRODUCIBLE},
    # Topic 6 — Style and Export
    {"image_name": "help_style_text_tab", "launch": _editor({"AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"}), "crop_region": "centerPopup", "reachability": LAUNCH_REPRODUCIBLE},
    {"image_name": "help_style_background_effect_tabs", "launch": _editor({"AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"}), "crop_region": "centerPopup", "reachability": NEEDS},
    {"image_name": "help_style_save_srt", "launch": _editor(), "crop_region": "bottomEditMenu", "reachability": NEEDS},
    {"image_name": "help_style_export_video", "launch": _editor({"AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"}), "crop_region": "centerPopup", "reachability": NEEDS},
    {"image_name": "help_style_export_fcpxml", "launch": _editor({"AISS_FORCE_FCPXML_EXPORT": "menu"}), "crop_region": "centerPopup", "reachability": PARTIAL},
]

MARKER_PREFIX = "help.shot.ready."
# Flags that, when present in a scenario's launch env, require Dex to point the
# preload fixture at real, owner-free media (a 20-60s clip with audio + an SRT).
FIXTURE_PRELOAD_FLAG = "AISS_PRELOAD_LOCAL_FIXTURE"


def marker_id(image_name: str) -> str:
    return MARKER_PREFIX + image_name


_BY_NAME = {s["image_name"]: s for s in SCENARIOS}


def scenario(image_name: str) -> dict | None:
    return _BY_NAME.get(image_name)


def image_names() -> list[str]:
    return [s["image_name"] for s in SCENARIOS]


def immediate_image_names() -> list[str]:
    return [s["image_name"] for s in SCENARIOS if s["reachability"] == LAUNCH_REPRODUCIBLE]


def followup_image_names() -> list[str]:
    return [s["image_name"] for s in SCENARIOS if s["reachability"] != LAUNCH_REPRODUCIBLE]


def needs_fixture(image_name: str) -> bool:
    s = scenario(image_name)
    return bool(s) and FIXTURE_PRELOAD_FLAG in s["launch"]


def resolved_launch_env(image_name: str, video_path: str = "", srt_path: str = "") -> dict:
    """Full launch environment for one scenario: TAPTION_HELP_SHOT + the
    scenario's flags + internal-channel enablers + fixture media paths (only when
    the scenario preloads a fixture and the caller supplied them)."""
    s = scenario(image_name)
    if s is None:
        raise KeyError(image_name)
    env: dict[str, str] = {}
    # Internal-channel + deterministic-locale enablers (the runtime hook is
    # internal-channel + DEBUG gated; see runHelpScreenshotScenarioIfRequested).
    env["AISS_APP_CHANNEL"] = "internal"
    env["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
    env.update(s["launch"])
    env["TAPTION_HELP_SHOT"] = image_name
    if FIXTURE_PRELOAD_FLAG in s["launch"]:
        if video_path:
            env["AISS_PRELOAD_VIDEO_PATH"] = video_path
        if srt_path:
            env["AISS_PRELOAD_SRT_PATH"] = srt_path
    return env


def _main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Help-screenshot registry mirror.")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list-immediate")
    sub.add_parser("list-followup")
    sub.add_parser("list-all")
    sub.add_parser("json")
    p_env = sub.add_parser("env")
    p_env.add_argument("image_name")
    p_env.add_argument("--video-path", default="")
    p_env.add_argument("--srt-path", default="")
    p_env.add_argument("--format", choices=["json", "shell"], default="json")
    p_marker = sub.add_parser("marker")
    p_marker.add_argument("image_name")
    p_crop = sub.add_parser("crop-region")
    p_crop.add_argument("image_name")

    args = parser.parse_args(argv)
    if args.cmd == "list-immediate":
        print("\n".join(immediate_image_names()))
    elif args.cmd == "list-followup":
        print("\n".join(followup_image_names()))
    elif args.cmd == "list-all":
        print("\n".join(image_names()))
    elif args.cmd == "json":
        print(json.dumps({"scenarios": SCENARIOS, "marker_prefix": MARKER_PREFIX}, indent=2, sort_keys=True))
    elif args.cmd == "marker":
        s = scenario(args.image_name)
        if s is None:
            print(f"unknown image_name: {args.image_name}", file=sys.stderr)
            return 2
        print(marker_id(args.image_name))
    elif args.cmd == "crop-region":
        s = scenario(args.image_name)
        if s is None:
            print(f"unknown image_name: {args.image_name}", file=sys.stderr)
            return 2
        print(s["crop_region"])
    elif args.cmd == "env":
        try:
            env = resolved_launch_env(args.image_name, args.video_path, args.srt_path)
        except KeyError:
            print(f"unknown image_name: {args.image_name}", file=sys.stderr)
            return 2
        if args.format == "json":
            print(json.dumps(env, indent=2, sort_keys=True))
        else:
            for key in sorted(env):
                print(f"{shlex.quote(key)}={shlex.quote(env[key])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(_main(sys.argv[1:]))
