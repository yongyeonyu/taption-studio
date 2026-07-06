#!/usr/bin/env python3
"""Compare simulator screenshot PNGs for render-engine visual parity gates."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys
from typing import Any
import zlib


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
SCHEMA = "taption.simulator_screenshot_diff.v1"


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def parse_ignore_rect(value: str) -> tuple[int, int, int, int]:
    parts = value.split(",")
    if len(parts) != 4:
        raise argparse.ArgumentTypeError("ignore rect must be x,y,width,height")
    try:
        x, y, width, height = [int(part) for part in parts]
    except ValueError as error:
        raise argparse.ArgumentTypeError("ignore rect values must be integers") from error
    if x < 0 or y < 0 or width < 0 or height < 0:
        raise argparse.ArgumentTypeError("ignore rect values must be non-negative")
    return x, y, width, height


def paeth_predictor(left: int, up: int, upper_left: int) -> int:
    prediction = left + up - upper_left
    left_distance = abs(prediction - left)
    up_distance = abs(prediction - up)
    upper_left_distance = abs(prediction - upper_left)
    if left_distance <= up_distance and left_distance <= upper_left_distance:
        return left
    if up_distance <= upper_left_distance:
        return up
    return upper_left


def unfilter_scanlines(
    raw: bytes,
    *,
    width: int,
    height: int,
    bytes_per_pixel: int,
) -> list[bytes]:
    row_length = width * bytes_per_pixel
    expected_length = height * (row_length + 1)
    if len(raw) != expected_length:
        raise ValueError(
            f"unexpected PNG payload length: actual={len(raw)} expected={expected_length}"
        )

    rows: list[bytes] = []
    offset = 0
    previous = bytearray(row_length)
    for _ in range(height):
        filter_type = raw[offset]
        offset += 1
        scanline = bytearray(raw[offset:offset + row_length])
        offset += row_length

        for index, value in enumerate(scanline):
            left = scanline[index - bytes_per_pixel] if index >= bytes_per_pixel else 0
            up = previous[index]
            upper_left = previous[index - bytes_per_pixel] if index >= bytes_per_pixel else 0
            if filter_type == 0:
                reconstructed = value
            elif filter_type == 1:
                reconstructed = value + left
            elif filter_type == 2:
                reconstructed = value + up
            elif filter_type == 3:
                reconstructed = value + ((left + up) // 2)
            elif filter_type == 4:
                reconstructed = value + paeth_predictor(left, up, upper_left)
            else:
                raise ValueError(f"unsupported PNG filter type: {filter_type}")
            scanline[index] = reconstructed & 0xFF

        rows.append(bytes(scanline))
        previous = scanline
    return rows


def read_png_rgba(path: Path) -> tuple[int, int, list[tuple[int, int, int, int]]]:
    data = path.read_bytes()
    if not data.startswith(PNG_SIGNATURE):
        raise ValueError(f"not a PNG image: {path}")

    offset = len(PNG_SIGNATURE)
    width = 0
    height = 0
    bit_depth = 0
    color_type = 0
    interlace = 0
    idat_chunks: list[bytes] = []
    while offset + 8 <= len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        chunk_type = data[offset + 4:offset + 8]
        chunk_data = data[offset + 8:offset + 8 + length]
        offset += 12 + length
        if chunk_type == b"IHDR":
            (
                width,
                height,
                bit_depth,
                color_type,
                _compression,
                _filter_method,
                interlace,
            ) = struct.unpack(">IIBBBBB", chunk_data)
        elif chunk_type == b"IDAT":
            idat_chunks.append(chunk_data)
        elif chunk_type == b"IEND":
            break

    if width <= 0 or height <= 0 or not idat_chunks:
        raise ValueError(f"missing PNG IHDR/IDAT data: {path}")
    if bit_depth != 8:
        raise ValueError(f"unsupported PNG bit depth {bit_depth}: {path}")
    if color_type not in {2, 6}:
        raise ValueError(f"unsupported PNG color type {color_type}: {path}")
    if interlace != 0:
        raise ValueError(f"unsupported interlaced PNG: {path}")

    channels = 3 if color_type == 2 else 4
    raw = zlib.decompress(b"".join(idat_chunks))
    rows = unfilter_scanlines(
        raw,
        width=width,
        height=height,
        bytes_per_pixel=channels,
    )
    pixels: list[tuple[int, int, int, int]] = []
    for row in rows:
        for x in range(width):
            start = x * channels
            if channels == 3:
                red, green, blue = row[start:start + 3]
                alpha = 255
            else:
                red, green, blue, alpha = row[start:start + 4]
            pixels.append((red, green, blue, alpha))
    return width, height, pixels


def rect_contains(rect: tuple[int, int, int, int], x: int, y: int) -> bool:
    rect_x, rect_y, rect_width, rect_height = rect
    return rect_x <= x < rect_x + rect_width and rect_y <= y < rect_y + rect_height


def compare_screenshots(
    baseline_path: Path,
    candidate_path: Path,
    *,
    channel_tolerance: int,
    max_different_pixel_ratio: float,
    max_channel_delta_allowed: int,
    ignore_rects: list[tuple[int, int, int, int]],
) -> dict[str, Any]:
    failures: list[str] = []
    baseline_width, baseline_height, baseline_pixels = read_png_rgba(baseline_path)
    candidate_width, candidate_height, candidate_pixels = read_png_rgba(candidate_path)

    baseline = {
        "path": str(baseline_path),
        "sha256": sha256_file(baseline_path),
        "width": baseline_width,
        "height": baseline_height,
    }
    candidate = {
        "path": str(candidate_path),
        "sha256": sha256_file(candidate_path),
        "width": candidate_width,
        "height": candidate_height,
    }
    if baseline_width != candidate_width or baseline_height != candidate_height:
        failures.append("png_dimensions_mismatch")
        return {
            "schema": SCHEMA,
            "status": "fail",
            "baseline": baseline,
            "candidate": candidate,
            "channel_tolerance": channel_tolerance,
            "max_different_pixel_ratio": max_different_pixel_ratio,
            "max_channel_delta_allowed": max_channel_delta_allowed,
            "ignore_rects": [
                {"x": x, "y": y, "width": width, "height": height}
                for x, y, width, height in ignore_rects
            ],
            "compared_pixel_count": 0,
            "ignored_pixel_count": 0,
            "different_pixel_count": 0,
            "different_pixel_ratio": 0.0,
            "max_channel_delta": 0,
            "mean_absolute_channel_delta": 0.0,
            "failures": failures,
        }

    compared_pixel_count = 0
    ignored_pixel_count = 0
    different_pixel_count = 0
    max_channel_delta = 0
    total_channel_delta = 0
    compared_channel_count = 0
    for index, (baseline_pixel, candidate_pixel) in enumerate(zip(baseline_pixels, candidate_pixels)):
        x = index % baseline_width
        y = index // baseline_width
        if any(rect_contains(rect, x, y) for rect in ignore_rects):
            ignored_pixel_count += 1
            continue
        compared_pixel_count += 1
        pixel_deltas = [abs(lhs - rhs) for lhs, rhs in zip(baseline_pixel, candidate_pixel)]
        pixel_max_delta = max(pixel_deltas)
        max_channel_delta = max(max_channel_delta, pixel_max_delta)
        total_channel_delta += sum(pixel_deltas)
        compared_channel_count += len(pixel_deltas)
        if pixel_max_delta > channel_tolerance:
            different_pixel_count += 1

    different_pixel_ratio = (
        different_pixel_count / compared_pixel_count
        if compared_pixel_count > 0 else 0.0
    )
    mean_absolute_channel_delta = (
        total_channel_delta / compared_channel_count
        if compared_channel_count > 0 else 0.0
    )
    if compared_pixel_count == 0:
        failures.append("no_pixels_compared")
    if different_pixel_ratio > max_different_pixel_ratio:
        failures.append("different_pixel_ratio_too_high")
    if max_channel_delta > max_channel_delta_allowed:
        failures.append("max_channel_delta_too_high")

    return {
        "schema": SCHEMA,
        "status": "pass" if not failures else "fail",
        "baseline": baseline,
        "candidate": candidate,
        "channel_tolerance": channel_tolerance,
        "max_different_pixel_ratio": max_different_pixel_ratio,
        "max_channel_delta_allowed": max_channel_delta_allowed,
        "ignore_rects": [
            {"x": x, "y": y, "width": width, "height": height}
            for x, y, width, height in ignore_rects
        ],
        "compared_pixel_count": compared_pixel_count,
        "ignored_pixel_count": ignored_pixel_count,
        "different_pixel_count": different_pixel_count,
        "different_pixel_ratio": different_pixel_ratio,
        "max_channel_delta": max_channel_delta,
        "mean_absolute_channel_delta": mean_absolute_channel_delta,
        "failures": failures,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", required=True, help="Baseline simulator screenshot PNG")
    parser.add_argument("--candidate", required=True, help="Candidate simulator screenshot PNG")
    parser.add_argument("--output", help="Optional JSON output path")
    parser.add_argument(
        "--channel-tolerance",
        type=int,
        default=0,
        help="Per-channel delta tolerated before a pixel is counted as different",
    )
    parser.add_argument(
        "--max-different-pixel-ratio",
        type=float,
        default=0.0,
        help="Maximum allowed ratio of compared pixels whose channel delta exceeds tolerance",
    )
    parser.add_argument(
        "--max-channel-delta",
        type=int,
        default=255,
        help="Maximum allowed channel delta across compared pixels",
    )
    parser.add_argument(
        "--ignore-rect",
        action="append",
        default=[],
        type=parse_ignore_rect,
        help="Ignore a dynamic rectangle in x,y,width,height pixels; may repeat",
    )
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Exit non-zero unless the screenshot comparison passes",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        result = compare_screenshots(
            Path(args.baseline),
            Path(args.candidate),
            channel_tolerance=args.channel_tolerance,
            max_different_pixel_ratio=args.max_different_pixel_ratio,
            max_channel_delta_allowed=args.max_channel_delta,
            ignore_rects=args.ignore_rect,
        )
    except (OSError, ValueError, zlib.error) as error:
        result = {
            "schema": SCHEMA,
            "status": "fail",
            "failures": ["screenshot_diff_error"],
            "error": str(error),
        }

    output = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if args.output:
        output_path = Path(args.output)
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(output, encoding="utf-8")
    print(output, end="")
    if args.require_pass and result.get("status") != "pass":
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
