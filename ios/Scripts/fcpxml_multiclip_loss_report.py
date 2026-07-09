#!/usr/bin/env python3
"""Device-free FCPXML multiclip round-trip loss report.

Parses the multiclip `spine` that `FinalCutProjectExport.makeXML(clips:)`
emits (asset-clip / gap with rational `offset`/`start`/`duration`, editable
`title` captions) and scores it against the clip list that was exported. This
is the local gate for Phase 1 of `nle-project-compatibility-and-multiclip-editing`
/ the native-FCPXML "open" path: it confirms clip count, order, in/out and
timeline offsets survive serialization before any real Final Cut / LumaFusion
open.

Pure functions (`parse_spine`, `evaluate_round_trip`) so the logic is unit
tested without a device. `ffprobe`/Xcode are not required.
"""

from __future__ import annotations

import argparse
import json
import sys
import xml.etree.ElementTree as ET
from typing import Any


def parse_rational_seconds(value: str | None) -> float:
    """FCPXML rational time: "1001/30000s", "2s", "0s" -> seconds."""
    if value is None:
        return 0.0
    text = value.strip()
    if text.endswith("s"):
        text = text[:-1]
    if text == "":
        return 0.0
    if "/" in text:
        num, _, den = text.partition("/")
        denominator = float(den) if den else 1.0
        return float(num) / denominator if denominator != 0 else 0.0
    return float(text)


def parse_spine(xml_text: str) -> dict[str, Any]:
    """Extract frame duration, ordered spine clips, and caption titles."""
    root = ET.fromstring(xml_text)

    frame_duration = 0.0
    for fmt in root.iter("format"):
        frame_duration = parse_rational_seconds(fmt.get("frameDuration"))
        break

    spine = None
    for candidate in root.iter("spine"):
        spine = candidate
        break

    clips: list[dict[str, Any]] = []
    captions: list[dict[str, Any]] = []
    if spine is None:
        return {"frame_duration": frame_duration, "clips": clips, "captions": captions}

    for element in list(spine):
        tag = element.tag
        if tag not in ("asset-clip", "gap"):
            continue
        clips.append(
            {
                "kind": "gap" if tag == "gap" else "clip",
                "name": element.get("name", ""),
                "ref": element.get("ref"),
                "offset": parse_rational_seconds(element.get("offset")),
                "start": parse_rational_seconds(element.get("start")),
                "duration": parse_rational_seconds(element.get("duration")),
            }
        )
        for title in element.iter("title"):
            captions.append(
                {
                    "text": title.get("name", ""),
                    "lane": title.get("lane"),
                    "offset": parse_rational_seconds(title.get("offset")),
                    "duration": parse_rational_seconds(title.get("duration")),
                }
            )

    return {"frame_duration": frame_duration, "clips": clips, "captions": captions}


def _approx(a: float, b: float, tolerance: float) -> bool:
    return abs(a - b) <= tolerance


def evaluate_round_trip(
    xml_text: str,
    expected_clips: list[dict[str, Any]],
    expected_caption_count: int | None = None,
    frame_tolerance: float = 1.0,
) -> dict[str, Any]:
    """Score parsed spine against the exported clip list.

    `expected_clips`: list of {name, offset, start, duration} in export order
    (offset = timeline start, start = source in-point, duration = length, all
    in seconds). Gaps in the spine are ignored for clip matching.
    """
    parsed = parse_spine(xml_text)
    # A frame of slack derived from the format frame duration (falls back to a
    # 30fps frame when the format is missing).
    frame = parsed["frame_duration"] if parsed["frame_duration"] > 0 else (1.0 / 30.0)
    tolerance = frame * frame_tolerance

    real_clips = [clip for clip in parsed["clips"] if clip["kind"] == "clip"]

    checks: list[dict[str, Any]] = []
    loss_count = 0

    count_ok = len(real_clips) == len(expected_clips)
    checks.append(
        {"check": "clip_count", "passed": count_ok,
         "parsed": len(real_clips), "expected": len(expected_clips)}
    )
    if not count_ok:
        loss_count += abs(len(real_clips) - len(expected_clips))

    parsed_names = [clip["name"] for clip in real_clips]
    expected_names = [clip["name"] for clip in expected_clips]
    order_ok = parsed_names == expected_names
    clip_order_status = "ok" if order_ok else "mismatch"
    if not order_ok:
        loss_count += 1

    boundary_ok = True
    for parsed_clip, expected in zip(real_clips, expected_clips):
        for field in ("offset", "start", "duration"):
            if not _approx(parsed_clip[field], float(expected[field]), tolerance):
                boundary_ok = False
                loss_count += 1
    clip_boundary_status = "ok" if (count_ok and boundary_ok) else "mismatch"

    checks.append({"check": "clip_order", "passed": order_ok, "status": clip_order_status})
    checks.append(
        {"check": "clip_boundary", "passed": count_ok and boundary_ok,
         "status": clip_boundary_status, "tolerance_sec": tolerance}
    )

    if expected_caption_count is None:
        caption_timing_status = "skipped"
        caption_ok = True
    else:
        caption_ok = len(parsed["captions"]) == expected_caption_count
        caption_timing_status = "ok" if caption_ok else "mismatch"
        checks.append(
            {"check": "caption_count", "passed": caption_ok,
             "parsed": len(parsed["captions"]), "expected": expected_caption_count}
        )
        if not caption_ok:
            loss_count += abs(len(parsed["captions"]) - expected_caption_count)

    passed = count_ok and order_ok and boundary_ok and caption_ok
    return {
        "passed": passed,
        "clip_order_status": clip_order_status,
        "clip_boundary_status": clip_boundary_status,
        "caption_timing_status": caption_timing_status,
        "round_trip_loss_count": loss_count,
        "parsed_clip_count": len(real_clips),
        "checks": checks,
    }


def _load_expected(path: str) -> dict[str, Any]:
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="FCPXML multiclip round-trip loss report")
    parser.add_argument("--fcpxml", required=True, help="Path to the exported .fcpxml")
    parser.add_argument(
        "--expected", required=True,
        help="JSON file: {\"clips\": [{name, offset, start, duration}...], "
             "\"caption_count\": N (optional)}"
    )
    parser.add_argument("--json-out", help="Optional path to write the JSON report")
    args = parser.parse_args(argv)

    with open(args.fcpxml, "r", encoding="utf-8") as handle:
        xml_text = handle.read()
    expected = _load_expected(args.expected)

    report = evaluate_round_trip(
        xml_text,
        expected_clips=expected.get("clips", []),
        expected_caption_count=expected.get("caption_count"),
    )
    output = json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True)
    if args.json_out:
        with open(args.json_out, "w", encoding="utf-8") as handle:
            handle.write(output + "\n")
    print(output)
    return 0 if report["passed"] else 5


if __name__ == "__main__":
    sys.exit(main())
