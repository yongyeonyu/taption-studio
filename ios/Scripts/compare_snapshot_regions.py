#!/usr/bin/env python3
"""Objective per-region pixel gate for snapshot judgments (KPD-144).

The beta device snapshot pipeline produced judgment errors where a FAIL
screenshot was pixel-equal to PASS baselines. This gate removes the
subjective step: given a candidate PNG and a baseline PNG plus one or more
named rects (x,y,w,h), it computes per-region mean luminance (Rec.601) for
both images and the mean absolute RGB channel difference, then exits nonzero
when any region's difference exceeds --max-mean-abs-diff. When the run is
supposed to LOOK DIFFERENT from the baseline (e.g. proving a dimmed overlay
rendered), pass --min-mean-abs-diff to fail regions that are too similar —
this catches "FAIL evidence byte-identical to the PASS baseline".

Dependency-free: reuses the stdlib-only PNG decoder from
screenshot_diff_harness.py (8-bit non-interlaced RGB/RGBA, what the
snapshot scripts emit). A JSON summary is always printed to stdout.

Usage:
  compare_snapshot_regions.py --candidate run/shot.png --baseline base.png \
      --region close_indicator:812,40,48,48 --region timeline:0,900,1170,300 \
      [--max-mean-abs-diff 6.0] [--min-mean-abs-diff 0.0] [--output report.json]

If no --region is given the whole image is compared as region "full".

Exit codes:
  0 -> every region within the gate
  1 -> at least one region fails the gate
  2 -> usage/decode error (missing file, bad region spec, size mismatch, ...)
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))

from screenshot_diff_harness import read_png_rgba  # noqa: E402


SCHEMA = "taption.snapshot_region_pixel_gate.v1"
DEFAULT_MAX_MEAN_ABS_DIFF = 6.0


def parse_region(value: str) -> tuple[str, int, int, int, int]:
    name, separator, rect_text = value.partition(":")
    if not separator or not name:
        raise argparse.ArgumentTypeError(
            f"region must be name:x,y,w,h (got {value!r})"
        )
    parts = rect_text.split(",")
    if len(parts) != 4:
        raise argparse.ArgumentTypeError(
            f"region rect must have four comma-separated integers (got {value!r})"
        )
    try:
        x, y, width, height = [int(part) for part in parts]
    except ValueError as error:
        raise argparse.ArgumentTypeError(
            f"region rect values must be integers (got {value!r})"
        ) from error
    if x < 0 or y < 0:
        raise argparse.ArgumentTypeError(f"region origin must be non-negative (got {value!r})")
    if width <= 0 or height <= 0:
        raise argparse.ArgumentTypeError(f"region size must be positive (got {value!r})")
    return name, x, y, width, height


def luminance(red: int, green: int, blue: int) -> float:
    return 0.299 * red + 0.587 * green + 0.114 * blue


def region_report(
    *,
    name: str,
    x: int,
    y: int,
    width: int,
    height: int,
    image_width: int,
    candidate_pixels: list[tuple[int, int, int, int]],
    baseline_pixels: list[tuple[int, int, int, int]],
    max_mean_abs_diff: float,
    min_mean_abs_diff: float,
) -> dict:
    total_abs_diff = 0
    max_channel_delta = 0
    candidate_luminance_total = 0.0
    baseline_luminance_total = 0.0
    pixel_count = width * height
    for row in range(y, y + height):
        row_offset = row * image_width
        for column in range(x, x + width):
            cand_r, cand_g, cand_b, _ = candidate_pixels[row_offset + column]
            base_r, base_g, base_b, _ = baseline_pixels[row_offset + column]
            delta_r = abs(cand_r - base_r)
            delta_g = abs(cand_g - base_g)
            delta_b = abs(cand_b - base_b)
            total_abs_diff += delta_r + delta_g + delta_b
            pixel_max = max(delta_r, delta_g, delta_b)
            if pixel_max > max_channel_delta:
                max_channel_delta = pixel_max
            candidate_luminance_total += luminance(cand_r, cand_g, cand_b)
            baseline_luminance_total += luminance(base_r, base_g, base_b)

    mean_abs_channel_diff = total_abs_diff / (pixel_count * 3)
    candidate_mean_luminance = candidate_luminance_total / pixel_count
    baseline_mean_luminance = baseline_luminance_total / pixel_count

    failures: list[str] = []
    if mean_abs_channel_diff > max_mean_abs_diff:
        failures.append("mean_abs_channel_diff_above_max")
    if min_mean_abs_diff > 0 and mean_abs_channel_diff < min_mean_abs_diff:
        failures.append("mean_abs_channel_diff_below_min")

    return {
        "name": name,
        "rect": {"x": x, "y": y, "width": width, "height": height},
        "pixel_count": pixel_count,
        "candidate_mean_luminance": round(candidate_mean_luminance, 4),
        "baseline_mean_luminance": round(baseline_mean_luminance, 4),
        "mean_luminance_delta": round(
            candidate_mean_luminance - baseline_mean_luminance, 4
        ),
        "mean_abs_channel_diff": round(mean_abs_channel_diff, 4),
        "max_channel_delta": max_channel_delta,
        "failures": failures,
        "status": "pass" if not failures else "fail",
    }


def file_summary(path: Path, width: int, height: int) -> dict:
    return {
        "path": str(path),
        "md5": hashlib.md5(path.read_bytes()).hexdigest(),
        "width": width,
        "height": height,
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--candidate", required=True, type=Path, help="candidate snapshot PNG")
    parser.add_argument("--baseline", required=True, type=Path, help="baseline PNG")
    parser.add_argument(
        "--region",
        action="append",
        type=parse_region,
        default=[],
        metavar="NAME:X,Y,W,H",
        help="named region to gate; may repeat (default: full image as 'full')",
    )
    parser.add_argument(
        "--max-mean-abs-diff",
        type=float,
        default=DEFAULT_MAX_MEAN_ABS_DIFF,
        help=(
            "fail a region whose mean absolute RGB channel diff exceeds this "
            f"(default {DEFAULT_MAX_MEAN_ABS_DIFF})"
        ),
    )
    parser.add_argument(
        "--min-mean-abs-diff",
        type=float,
        default=0.0,
        help=(
            "fail a region whose mean absolute RGB channel diff is BELOW this "
            "(default 0.0 = disabled); use when the candidate must visibly "
            "differ from the baseline"
        ),
    )
    parser.add_argument("--output", type=Path, help="also write the JSON summary here")
    return parser.parse_args(argv)


def emit(result: dict, output: Path | None) -> None:
    text = json.dumps(result, indent=2, sort_keys=True) + "\n"
    print(text, end="")
    if output:
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(text, encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)

    def error(reason: str) -> int:
        emit({"schema": SCHEMA, "status": "error", "reason": reason}, args.output)
        return 2

    for path in (args.candidate, args.baseline):
        if not path.is_file():
            return error(f"missing file: {path}")

    try:
        candidate_width, candidate_height, candidate_pixels = read_png_rgba(args.candidate)
        baseline_width, baseline_height, baseline_pixels = read_png_rgba(args.baseline)
    except (OSError, ValueError) as decode_error:
        return error(f"png_decode_failed: {decode_error}")

    if (candidate_width, candidate_height) != (baseline_width, baseline_height):
        return error(
            "size_mismatch: candidate="
            f"{candidate_width}x{candidate_height} baseline={baseline_width}x{baseline_height}"
        )

    regions = list(args.region) or [("full", 0, 0, candidate_width, candidate_height)]
    for name, x, y, width, height in regions:
        if x + width > candidate_width or y + height > candidate_height:
            return error(
                f"region_out_of_bounds: {name}:{x},{y},{width},{height} "
                f"image={candidate_width}x{candidate_height}"
            )

    region_reports = [
        region_report(
            name=name,
            x=x,
            y=y,
            width=width,
            height=height,
            image_width=candidate_width,
            candidate_pixels=candidate_pixels,
            baseline_pixels=baseline_pixels,
            max_mean_abs_diff=args.max_mean_abs_diff,
            min_mean_abs_diff=args.min_mean_abs_diff,
        )
        for name, x, y, width, height in regions
    ]

    candidate_summary = file_summary(args.candidate, candidate_width, candidate_height)
    baseline_summary = file_summary(args.baseline, baseline_width, baseline_height)
    failed_regions = [report["name"] for report in region_reports if report["status"] != "pass"]
    result = {
        "schema": SCHEMA,
        "candidate": candidate_summary,
        "baseline": baseline_summary,
        # Byte-identical evidence is the KPD-144 duplicated-evidence signal;
        # surfaced here so wrappers can assert on it directly.
        "candidate_baseline_identical_bytes": (
            candidate_summary["md5"] == baseline_summary["md5"]
        ),
        "max_mean_abs_diff": args.max_mean_abs_diff,
        "min_mean_abs_diff": args.min_mean_abs_diff,
        "regions": region_reports,
        "failed_regions": failed_regions,
        "status": "pass" if not failed_regions else "fail",
    }
    emit(result, args.output)
    return 0 if not failed_regions else 1


if __name__ == "__main__":
    sys.exit(main())
