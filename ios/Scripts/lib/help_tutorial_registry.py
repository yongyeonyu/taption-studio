#!/usr/bin/env python3
"""Device-free tutorial capture registry (Help tutorial campaign).

`Language/screens/help_tutorial.json` authors the tutorial COPY. This module
authors the capture PLAN: for every tutorial step it records the launch
environment that drives the real editor into that step's state, the crop region,
how many seconds of screen to record, and whether the state is reachable today.

It deliberately reuses only launch flags that already exist in
`help_screenshot_registry.py`. Inventing a new `AISS_FORCE_*` seam belongs in the
app, not in a capture host, so a step whose state cannot be forced yet is marked
follow-up and SKIPPED by `--all-immediate` — never placeholdered.

If a tutorial step is added, renamed or re-ordered, update this mirror in
lockstep; `HelpTutorialCatalog` in the app owns the runtime order.
"""
from __future__ import annotations

import argparse
import json
import shlex
import sys

LAUNCH_REPRODUCIBLE = "launch_reproducible"
PARTIAL = "partial_needs_follow_up_seam"
NEEDS = "needs_follow_up_seam"

_FIXTURE = {
    "AISS_PRELOAD_LOCAL_FIXTURE": "1",
    "AISS_FORCE_SEEK_TO_FIRST_SUBTITLE": "1",
}
_MULTICLIP = {
    "AISS_PRELOAD_LOCAL_FIXTURE": "1",
    "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
}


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


# Keys:
#   step_id         tutorial step id (== clip resource name == screenshot name)
#   launch          extra launch flags (besides TAPTION_HELP_SHOT)
#   crop_region     named crop region for the still
#   record_seconds  how much screen motion to record for the step clip
#   reachability    one of the three classes above
SCENARIOS: list[dict] = [
    # 1. Start a project
    {"step_id": "help-tutorial-01-welcome", "launch": {}, "crop_region": "homeMenu",
     "record_seconds": 5, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-02-open-media", "launch": {}, "crop_region": "homeMenu",
     "record_seconds": 30, "reachability": NEEDS},
    {"step_id": "help-tutorial-03-editor-tour", "launch": _editor(), "crop_region": "fullScreen",
     "record_seconds": 6, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-04-playback",
     "launch": _editor({"AISS_FORCE_VIDEO_PLAYBACK_TAP_OVERLAY": "1"}),
     "crop_region": "videoPreview", "record_seconds": 6, "reachability": LAUNCH_REPRODUCIBLE},

    # 2. Move around the timeline
    {"step_id": "help-tutorial-05-timeline-overview",
     "launch": _editor({"AISS_FORCE_GLOBAL_CANVAS_OVERLAP": "1"}),
     "crop_region": "topGlobalCanvas", "record_seconds": 6, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-06-zoom", "launch": _editor(), "crop_region": "timelineStrip",
     "record_seconds": 6, "reachability": LAUNCH_REPRODUCIBLE},
    # The scrub step carries the fine-scrub playhead seam: without it the forced
    # state is byte-identical to the zoom step (both are the plain editor with a
    # timelineStrip crop) and the capture host's duplicate-content guard rejects
    # the still. The seam already exists in the feature registry.
    {"step_id": "help-tutorial-07-scrub",
     "launch": _editor({"AISS_FORCE_FINE_SCRUB_PLAYHEAD": "1"}),
     "crop_region": "timelineStrip", "record_seconds": 7, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-08-precise-scrub", "launch": _editor(), "crop_region": "timelineStrip",
     "record_seconds": 7, "reachability": NEEDS},
    {"step_id": "help-tutorial-09-playback-nav", "launch": _editor(), "crop_region": "bottomEditMenu",
     "record_seconds": 6, "reachability": LAUNCH_REPRODUCIBLE},

    # 3. Create subtitles
    {"step_id": "help-tutorial-10-auto-caption",
     "launch": _editor({"AISS_FORCE_VOICE_SPEECH_PANEL": "1"}),
     "crop_region": "rightPanel", "record_seconds": 7, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-11-recognition-progress",
     "launch": _editor({"AISS_FORCE_VOICE_SPEECH_PANEL": "1"}),
     "crop_region": "bottomEditMenu", "record_seconds": 6, "reachability": NEEDS},
    {"step_id": "help-tutorial-12-video-analysis",
     "launch": _editor({"AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"}),
     "crop_region": "centerPopup", "record_seconds": 7, "reachability": PARTIAL},
    {"step_id": "help-tutorial-13-align-cuts",
     "launch": _editor({"AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"}),
     "crop_region": "centerPopup", "record_seconds": 6, "reachability": PARTIAL},

    # 4. Edit subtitles
    # Selection popup: without it this step is byte-identical to the playback-nav
    # step (both plain editor + bottomEditMenu) and the duplicate-content guard
    # rejects the still. AISS_FORCE_SEGMENT_SELECTION_POPUP already exists.
    {"step_id": "help-tutorial-14-select-and-edit",
     "launch": _editor({"AISS_FORCE_SEGMENT_SELECTION_POPUP": "1"}),
     "crop_region": "bottomEditMenu", "record_seconds": 7, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-15-resize-and-move", "launch": _editor(), "crop_region": "timelineStrip",
     "record_seconds": 7, "reachability": PARTIAL},
    {"step_id": "help-tutorial-16-split-and-merge",
     "launch": _editor({"AISS_FORCE_SUBTITLE_SPLIT_POPUP": "1"}),
     "crop_region": "centerPopup", "record_seconds": 7, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-17-keyboard-shortcuts",
     "launch": _editor({"AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "shortcuts"}),
     "crop_region": "fullScreen", "record_seconds": 6, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-18-text-input",
     "launch": _editor({"AISS_FORCE_KEYBOARD_LAYOUT": "1"}),
     "crop_region": "floatingKeyboard", "record_seconds": 6, "reachability": PARTIAL},

    # 5. Trackpad and clips
    # NOT launch-reproducible: with only the fixture preload this step renders
    # byte-identical to the zoom step, so the capture host's duplicate-content
    # guard rejects it. It needs a real active-gesture force state in the app
    # first. Kept as a follow-up rather than placeholdered with another step's
    # frame.
    {"step_id": "help-tutorial-19-trackpad-gestures", "launch": _editor(), "crop_region": "timelineStrip",
     "record_seconds": 8, "reachability": PARTIAL},
    {"step_id": "help-tutorial-20-special-buttons", "launch": _editor(), "crop_region": "bottomEditMenu",
     "record_seconds": 8, "reachability": PARTIAL},
    {"step_id": "help-tutorial-21-clips-and-cuts", "launch": _multiclip(), "crop_region": "timelineStrip",
     "record_seconds": 7, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-22-markers-and-chapters",
     "launch": _multiclip({"AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING": "1",
                           "AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS": "1"}),
     "crop_region": "timelineStrip", "record_seconds": 6, "reachability": PARTIAL},

    # 6. Style and export
    {"step_id": "help-tutorial-23-subtitle-style",
     "launch": _editor({"AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"}),
     "crop_region": "centerPopup", "record_seconds": 6, "reachability": LAUNCH_REPRODUCIBLE},
    {"step_id": "help-tutorial-24-save-subtitles", "launch": _editor(), "crop_region": "bottomEditMenu",
     "record_seconds": 6, "reachability": NEEDS},
    {"step_id": "help-tutorial-25-export-video",
     "launch": _editor({"AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"}),
     "crop_region": "centerPopup", "record_seconds": 6, "reachability": NEEDS},
    {"step_id": "help-tutorial-26-final-cut-project",
     "launch": _editor({"AISS_FORCE_FCPXML_EXPORT": "menu"}),
     "crop_region": "centerPopup", "record_seconds": 6, "reachability": PARTIAL},
    {"step_id": "help-tutorial-27-save-and-reopen", "launch": _editor(), "crop_region": "bottomEditMenu",
     "record_seconds": 6, "reachability": PARTIAL},
    # Multi-clip fixture: "the finished edit" is a completed project, and the
    # plain editor + fullScreen crop is byte-identical to the editor-tour step.
    {"step_id": "help-tutorial-28-finish", "launch": _multiclip(), "crop_region": "fullScreen",
     "record_seconds": 5, "reachability": LAUNCH_REPRODUCIBLE},
]

FIXTURE_PRELOAD_FLAG = "AISS_PRELOAD_LOCAL_FIXTURE"
MARKER_PREFIX = "help.shot.ready."


def scenario(step_id: str) -> dict | None:
    return {s["step_id"]: s for s in SCENARIOS}.get(step_id)


def step_ids() -> list[str]:
    return [s["step_id"] for s in SCENARIOS]


def immediate_step_ids() -> list[str]:
    return [s["step_id"] for s in SCENARIOS if s["reachability"] == LAUNCH_REPRODUCIBLE]


def record_seconds(step_id: str) -> int:
    s = scenario(step_id)
    return int(s["record_seconds"]) if s else 0


def resolved_launch_env(step_id: str, video_path: str = "", srt_path: str = "") -> dict:
    s = scenario(step_id)
    if s is None:
        raise KeyError(step_id)
    env: dict[str, str] = {
        "AISS_APP_CHANNEL": "internal",
        "AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT": "1",
    }
    env.update(s["launch"])
    env["TAPTION_HELP_SHOT"] = step_id
    if step_id == "help-tutorial-02-open-media":
        if video_path:
            env["HELP_TUTORIAL_FILES_VIDEO_PATH"] = video_path
        if srt_path:
            env["HELP_TUTORIAL_FILES_SRT_PATH"] = srt_path
    if FIXTURE_PRELOAD_FLAG in s["launch"]:
        if video_path:
            env["AISS_PRELOAD_VIDEO_PATH"] = video_path
        if srt_path:
            env["AISS_PRELOAD_SRT_PATH"] = srt_path
    return env


def _main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Help tutorial capture registry.")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list-immediate")
    sub.add_parser("list-all")
    sub.add_parser("json")
    p_env = sub.add_parser("env")
    p_env.add_argument("step_id")
    p_env.add_argument("--video-path", default="")
    p_env.add_argument("--srt-path", default="")
    p_env.add_argument("--format", choices=["json", "shell"], default="json")
    p_crop = sub.add_parser("crop-region")
    p_crop.add_argument("step_id")
    p_secs = sub.add_parser("record-seconds")
    p_secs.add_argument("step_id")

    args = parser.parse_args(argv)
    if args.cmd == "list-immediate":
        print("\n".join(immediate_step_ids()))
    elif args.cmd == "list-all":
        print("\n".join(step_ids()))
    elif args.cmd == "json":
        print(json.dumps({"scenarios": SCENARIOS}, indent=2, sort_keys=True))
    elif args.cmd == "env":
        try:
            env = resolved_launch_env(args.step_id, args.video_path, args.srt_path)
        except KeyError:
            print(f"unknown step_id: {args.step_id}", file=sys.stderr)
            return 2
        if args.format == "json":
            print(json.dumps(env, indent=2, sort_keys=True))
        else:
            for key in sorted(env):
                print(f"{shlex.quote(key)}={shlex.quote(env[key])}")
    elif args.cmd == "crop-region":
        s = scenario(args.step_id)
        print(s["crop_region"] if s else "")
    elif args.cmd == "record-seconds":
        print(record_seconds(args.step_id))
    return 0


if __name__ == "__main__":
    raise SystemExit(_main(sys.argv[1:]))
