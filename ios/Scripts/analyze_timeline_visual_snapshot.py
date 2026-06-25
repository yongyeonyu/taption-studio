#!/usr/bin/env python3
"""Lightweight visual sanity check for Taption timeline screenshots.

The analyzer intentionally uses only the Python standard library so it can run
on CI/macOS without additional packages. It is a coarse gate: it catches missing
or badly blurred timeline chrome, then writes measured values for manual review.
"""

from __future__ import annotations

import argparse
import json
import struct
import sys
import zlib
from dataclasses import dataclass
from pathlib import Path


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


@dataclass(frozen=True)
class Image:
    width: int
    height: int
    pixels: list[tuple[int, int, int, int]]


def parse_png(path: Path) -> Image:
    data = path.read_bytes()
    if not data.startswith(PNG_SIGNATURE):
        raise ValueError(f"{path} is not a PNG file")

    offset = len(PNG_SIGNATURE)
    width = height = color_type = bit_depth = None
    idat = bytearray()
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("truncated PNG chunk")
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        chunk_type = data[offset + 4:offset + 8]
        chunk_data = data[offset + 8:offset + 8 + length]
        offset += 12 + length
        if chunk_type == b"IHDR":
            width, height, bit_depth, color_type, compression, filter_method, interlace = struct.unpack(
                ">IIBBBBB", chunk_data
            )
            if bit_depth != 8:
                raise ValueError(f"unsupported PNG bit depth: {bit_depth}")
            if color_type not in (2, 6):
                raise ValueError(f"unsupported PNG color type: {color_type}")
            if compression != 0 or filter_method != 0 or interlace != 0:
                raise ValueError("unsupported PNG compression/filter/interlace")
        elif chunk_type == b"IDAT":
            idat.extend(chunk_data)
        elif chunk_type == b"IEND":
            break

    if width is None or height is None or color_type is None:
        raise ValueError("missing PNG IHDR")
    channels = 4 if color_type == 6 else 3
    row_bytes = width * channels
    raw = zlib.decompress(bytes(idat))
    stride = row_bytes + 1
    if len(raw) != stride * height:
        raise ValueError("unexpected PNG data length")

    rows: list[bytearray] = []
    previous = bytearray(row_bytes)
    for row_index in range(height):
        start = row_index * stride
        filter_type = raw[start]
        scanline = bytearray(raw[start + 1:start + stride])
        recon = unfilter_scanline(filter_type, scanline, previous, channels)
        rows.append(recon)
        previous = recon

    pixels: list[tuple[int, int, int, int]] = []
    for row in rows:
        for x in range(width):
            i = x * channels
            r, g, b = row[i], row[i + 1], row[i + 2]
            a = row[i + 3] if channels == 4 else 255
            pixels.append((r, g, b, a))
    return Image(width=width, height=height, pixels=pixels)


def unfilter_scanline(filter_type: int, scanline: bytearray, previous: bytearray, channels: int) -> bytearray:
    result = bytearray(len(scanline))
    for i, value in enumerate(scanline):
        left = result[i - channels] if i >= channels else 0
        up = previous[i]
        up_left = previous[i - channels] if i >= channels else 0
        if filter_type == 0:
            predictor = 0
        elif filter_type == 1:
            predictor = left
        elif filter_type == 2:
            predictor = up
        elif filter_type == 3:
            predictor = (left + up) // 2
        elif filter_type == 4:
            predictor = paeth(left, up, up_left)
        else:
            raise ValueError(f"unsupported PNG filter: {filter_type}")
        result[i] = (value + predictor) & 0xFF
    return result


def paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def crop_points(image: Image, roi: tuple[int, int, int, int] | None) -> list[tuple[int, int, tuple[int, int, int, int]]]:
    if roi is None:
        x0, y0, width, height = 0, 0, image.width, image.height
    else:
        x0, y0, width, height = roi
    x1 = min(image.width, max(0, x0 + width))
    y1 = min(image.height, max(0, y0 + height))
    x0 = min(image.width, max(0, x0))
    y0 = min(image.height, max(0, y0))
    points = []
    for y in range(y0, y1):
        row = y * image.width
        for x in range(x0, x1):
            points.append((x, y, image.pixels[row + x]))
    return points


def is_red(pixel: tuple[int, int, int, int]) -> bool:
    r, g, b, a = pixel
    return a > 120 and r > 180 and g < 100 and b < 130


def is_cyan(pixel: tuple[int, int, int, int]) -> bool:
    r, g, b, a = pixel
    return a > 120 and r < 80 and g > 120 and b > 140


def is_playhead(pixel: tuple[int, int, int, int]) -> bool:
    r, g, b, a = pixel
    return a > 120 and r < 120 and g > 170 and b < 150


def mask_runs(points: list[tuple[int, int, tuple[int, int, int, int]]], predicate) -> dict[str, float | int]:
    rows: dict[int, list[int]] = {}
    for x, y, pixel in points:
        if predicate(pixel):
            rows.setdefault(y, []).append(x)
    runs = []
    gaps = []
    for xs in rows.values():
        xs = sorted(set(xs))
        if not xs:
            continue
        run_start = xs[0]
        previous = xs[0]
        previous_end = None
        for x in xs[1:]:
            if x == previous + 1:
                previous = x
                continue
            runs.append(previous - run_start + 1)
            if previous_end is not None:
                gaps.append(run_start - previous_end - 1)
            previous_end = previous
            run_start = previous = x
        runs.append(previous - run_start + 1)
    return {
        "pixel_count": sum(len(set(xs)) for xs in rows.values()),
        "run_count": len(runs),
        "median_run": median(runs),
        "median_gap": median(gaps),
        "gap_variance": variance(gaps),
    }


def median(values: list[int]) -> float:
    if not values:
        return 0.0
    values = sorted(values)
    mid = len(values) // 2
    if len(values) % 2:
        return float(values[mid])
    return (values[mid - 1] + values[mid]) / 2


def variance(values: list[int]) -> float:
    if len(values) < 2:
        return 0.0
    mean = sum(values) / len(values)
    return sum((value - mean) ** 2 for value in values) / len(values)


def parse_roi(raw: str | None) -> tuple[int, int, int, int] | None:
    if raw is None:
        return None
    parts = [int(part) for part in raw.split(",")]
    if len(parts) != 4:
        raise ValueError("roi must be x,y,width,height")
    return tuple(parts)  # type: ignore[return-value]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("image", type=Path)
    parser.add_argument("--roi", help="Optional x,y,width,height crop")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()

    image = parse_png(args.image)
    roi = parse_roi(args.roi)
    points = crop_points(image, roi)
    red = mask_runs(points, is_red)
    cyan = mask_runs(points, is_cyan)
    playhead = mask_runs(points, is_playhead)

    gate_enabled = roi is not None
    passed = (
        cyan["pixel_count"] >= 20
        and playhead["pixel_count"] >= 5
        and (red["pixel_count"] == 0 or red["gap_variance"] <= 16)
    ) if gate_enabled else True
    result = {
        "image": str(args.image),
        "roi": roi,
        "gate_enabled": gate_enabled,
        "passed": passed,
        "checks": {
            "red_dash": red,
            "cyan_segment_chrome": cyan,
            "playhead": playhead,
        },
    }
    output = args.output or args.image.with_name(args.image.stem + "-visual-analysis.json")
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(output)
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
