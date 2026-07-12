#!/usr/bin/env python3
"""Subtitle-video export output gate (fix #1 / VFR sparse-append verification).

Runs host-side against the exported file recovered via AISS_FORCE_EXPORT_COPY_PATH
and fails closed unless the output is correct:

  1. duration_matches_source   output length == source length within a frame
                               tolerance (VFR final-frame lock did not truncate).
  2. has_frames                the file actually contains video frames.
  3. vfr_frame_collapse        (subtitle_only) counted frames <= the CFR frame
                               count, i.e. the sparse-append collapsed frames
                               instead of encoding one per source frame. The
                               collapse ratio is reported; a stricter cap is
                               available via --max-collapse-ratio.
  4. cue_timing_matches        (--srt, subtitle_only) every unique cue start/end
                               has an output frame PTS within one source frame.

The ffprobe calls are isolated in ffprobe_media(); the verdict logic in
evaluate_export() is pure and unit-tested (test_analyze_export_output.py) so the
gate is validated without a media file.

Usage:
  analyze_export_output.py --output OUT.mp4 --source SRC.mp4 --fps 29.97 \
      --mode subtitle_only
  # or provide the source length directly:
  analyze_export_output.py --output OUT.mp4 --source-duration 180.0 --fps 30

Exit codes: 0 = all checks pass; 5 = a check failed or inputs were unusable.
"""

import argparse
import json
import re
import subprocess
import sys


def evaluate_export(
    *,
    mode,
    output_duration,
    output_frame_count,
    source_duration,
    fps,
    duration_tolerance_frames=1,
    max_frame_count=None,
    max_collapse_ratio=None,
):
    """Pure verdict for an export output. Returns a dict with `passed` + `checks`."""
    checks = []
    passed = True

    frame_seconds = (1.0 / fps) if fps and fps > 0 else 0.0
    # Enforce the requested source-frame budget. The 1ms epsilon is only for
    # container decimal rounding; it must not silently grant multiple frames.
    duration_tolerance = duration_tolerance_frames * frame_seconds + 0.001
    duration_delta = abs(output_duration - source_duration)
    duration_ok = duration_delta <= duration_tolerance
    checks.append({
        "check": "duration_matches_source",
        "passed": duration_ok,
        "output_duration": round(output_duration, 4),
        "source_duration": round(source_duration, 4),
        "delta": round(duration_delta, 4),
        "tolerance": round(duration_tolerance, 4),
    })
    passed = passed and duration_ok

    frames_ok = output_frame_count >= 1
    checks.append({
        "check": "has_frames",
        "passed": frames_ok,
        "frame_count": output_frame_count,
    })
    passed = passed and frames_ok

    if mode == "subtitle_only":
        cfr_frame_count = source_duration * fps if fps and fps > 0 else 0.0
        # VFR must never encode more frames than CFR would; a collapse ratio well
        # below 1.0 confirms the sparse-append worked.
        collapse_ratio = (
            output_frame_count / cfr_frame_count if cfr_frame_count > 0 else None
        )
        if max_collapse_ratio is not None and collapse_ratio is not None:
            vfr_ok = collapse_ratio <= max_collapse_ratio
        elif cfr_frame_count > 0:
            vfr_ok = output_frame_count <= cfr_frame_count
        else:
            vfr_ok = True
        checks.append({
            "check": "vfr_frame_collapse",
            "passed": vfr_ok,
            "frame_count": output_frame_count,
            "cfr_frame_count": round(cfr_frame_count),
            "collapse_ratio": round(collapse_ratio, 4) if collapse_ratio is not None else None,
            "max_collapse_ratio": max_collapse_ratio,
        })
        passed = passed and vfr_ok

    if max_frame_count is not None:
        cap_ok = output_frame_count <= max_frame_count
        checks.append({
            "check": "frame_count_within_cap",
            "passed": cap_ok,
            "frame_count": output_frame_count,
            "max_frame_count": max_frame_count,
        })
        passed = passed and cap_ok

    return {"passed": passed, "mode": mode, "checks": checks}


def evaluate_cue_timing(*, frame_pts, cue_boundaries, fps, tolerance_frames=1):
    """Pure cue-boundary verdict for sparse subtitle-only frame timestamps."""
    tolerance = (tolerance_frames / fps) + 0.001 if fps and fps > 0 else 0.001
    unique_boundaries = sorted(set(round(float(value), 6) for value in cue_boundaries))
    observed_pts = sorted(float(value) for value in frame_pts)
    matches = []
    for boundary in unique_boundaries:
        nearest = min(observed_pts, key=lambda value: abs(value - boundary)) if observed_pts else None
        error = abs(nearest - boundary) if nearest is not None else None
        matches.append({
            "cue_boundary": boundary,
            "nearest_frame_pts": round(nearest, 6) if nearest is not None else None,
            "error_seconds": round(error, 6) if error is not None else None,
            "passed": error is not None and error <= tolerance,
        })
    passed = bool(unique_boundaries) and all(match["passed"] for match in matches)
    return {
        "check": "cue_timing_matches",
        "passed": passed,
        "cue_boundary_count": len(unique_boundaries),
        "tolerance_seconds": round(tolerance, 6),
        "matches": matches,
    }


def _srt_timestamp_seconds(value):
    match = re.fullmatch(r"(\d+):(\d{2}):(\d{2})[,.](\d{3})", value.strip())
    if not match:
        raise ValueError(f"invalid SRT timestamp: {value}")
    hours, minutes, seconds, milliseconds = (int(part) for part in match.groups())
    return hours * 3600 + minutes * 60 + seconds + milliseconds / 1000.0


def srt_cue_boundaries(path):
    """Return every cue start/end timestamp in an SRT file."""
    boundaries = []
    with open(path, "r", encoding="utf-8-sig") as handle:
        for line in handle:
            if "-->" not in line:
                continue
            start, end = (part.strip() for part in line.split("-->", 1))
            boundaries.extend([_srt_timestamp_seconds(start), _srt_timestamp_seconds(end)])
    return boundaries


def _ffprobe_json(args):
    completed = subprocess.run(
        ["ffprobe", "-v", "error", "-of", "json"] + args,
        capture_output=True,
        text=True,
    )
    if completed.returncode != 0:
        raise RuntimeError(completed.stderr.strip() or "ffprobe failed")
    return json.loads(completed.stdout or "{}")


def ffprobe_media(path):
    """Probe a media file for duration + counted video frames + frame rates."""
    fmt = _ffprobe_json(["-show_entries", "format=duration", path]).get("format", {})
    duration = float(fmt.get("duration") or 0.0)
    streams = _ffprobe_json([
        "-select_streams", "v:0", "-count_frames",
        "-show_entries", "stream=nb_read_frames,avg_frame_rate,r_frame_rate",
        path,
    ]).get("streams", [])
    stream = streams[0] if streams else {}

    def _to_int(value):
        try:
            return int(value)
        except (TypeError, ValueError):
            return 0

    return {
        "duration": duration,
        "frame_count": _to_int(stream.get("nb_read_frames")),
        "avg_frame_rate": stream.get("avg_frame_rate", ""),
        "r_frame_rate": stream.get("r_frame_rate", ""),
    }


def ffprobe_frame_pts(path):
    """Return best-effort presentation timestamps for the first video stream."""
    frames = _ffprobe_json([
        "-select_streams", "v:0",
        "-show_entries", "frame=best_effort_timestamp_time",
        path,
    ]).get("frames", [])
    return [
        float(frame["best_effort_timestamp_time"])
        for frame in frames
        if frame.get("best_effort_timestamp_time") not in (None, "")
    ]


def main(argv=None):
    parser = argparse.ArgumentParser(description="Subtitle-video export output gate.")
    parser.add_argument("--output", required=True, help="Exported mp4/mov to check.")
    parser.add_argument("--source", help="Source video (for duration comparison).")
    parser.add_argument("--source-duration", type=float, help="Source length in seconds.")
    parser.add_argument("--fps", type=float, required=True, help="Sequence fps.")
    parser.add_argument("--mode", choices=["subtitle_only", "burned"], default="subtitle_only")
    parser.add_argument("--duration-tolerance-frames", type=int, default=1)
    parser.add_argument("--max-frame-count", type=int, default=None)
    parser.add_argument("--max-collapse-ratio", type=float, default=None,
                        help="subtitle_only: fail if counted/CFR frames exceed this.")
    parser.add_argument("--srt", help="subtitle_only: verify cue start/end frame PTS.")
    parser.add_argument("--cue-tolerance-frames", type=int, default=1)
    args = parser.parse_args(argv)

    try:
        output_probe = ffprobe_media(args.output)
        if args.source_duration is not None:
            source_duration = args.source_duration
        elif args.source:
            source_duration = ffprobe_media(args.source)["duration"]
        else:
            print(json.dumps({
                "passed": False,
                "error": "provide --source or --source-duration",
            }, indent=2))
            return 5
        cue_check = None
        if args.srt:
            if args.mode != "subtitle_only":
                raise ValueError("--srt cue timing is supported only for subtitle_only mode")
            cue_check = evaluate_cue_timing(
                frame_pts=ffprobe_frame_pts(args.output),
                cue_boundaries=srt_cue_boundaries(args.srt),
                fps=args.fps,
                tolerance_frames=args.cue_tolerance_frames,
            )
    except (RuntimeError, OSError, ValueError) as error:
        print(json.dumps({"passed": False, "error": str(error)}, indent=2))
        return 5

    result = evaluate_export(
        mode=args.mode,
        output_duration=output_probe["duration"],
        output_frame_count=output_probe["frame_count"],
        source_duration=source_duration,
        fps=args.fps,
        duration_tolerance_frames=args.duration_tolerance_frames,
        max_frame_count=args.max_frame_count,
        max_collapse_ratio=args.max_collapse_ratio,
    )
    result["output_probe"] = output_probe
    if cue_check is not None:
        result["checks"].append(cue_check)
        result["passed"] = result["passed"] and cue_check["passed"]
    print(json.dumps(result, indent=2))
    return 0 if result["passed"] else 5


if __name__ == "__main__":
    sys.exit(main())
