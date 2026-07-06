#!/usr/bin/env python3
"""Pixel-diff two PNG screenshots for the NLE render-engine parity gate.

Slice-0 deliverable of `nle-render-engine-restructure-retained-surfaces`:
every visual surface migration must prove pixel parity against a baseline
screenshot before its legacy path is deleted. This tool is dependency-free
(stdlib zlib/struct only) so it runs on any Mac host and in CI.

Supported input: 8-bit non-interlaced PNG in grayscale, grayscale+alpha,
RGB, or RGBA color types (what `simctl io screenshot` and the snapshot
scripts emit).

Exit codes:
  0 -> images match within tolerance
  1 -> images differ beyond tolerance
  2 -> usage/decode error (size mismatch, unsupported format, missing file)
"""
from __future__ import annotations

import argparse
import json
import struct
import sys
import zlib
from pathlib import Path

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"

CHANNELS_BY_COLOR_TYPE = {0: 1, 2: 3, 4: 2, 6: 4}


class PNGDecodeError(Exception):
    pass


def read_png(path: Path) -> tuple[int, int, int, bytearray]:
    """Returns (width, height, channels, pixels) with 8-bit samples."""
    data = path.read_bytes()
    if data[:8] != PNG_SIGNATURE:
        raise PNGDecodeError(f"{path}: not a PNG file")

    width = height = None
    bit_depth = color_type = interlace = None
    idat = bytearray()
    offset = 8
    while offset + 8 <= len(data):
        (length,) = struct.unpack(">I", data[offset : offset + 4])
        chunk_type = data[offset + 4 : offset + 8]
        chunk = data[offset + 8 : offset + 8 + length]
        offset += 12 + length
        if chunk_type == b"IHDR":
            width, height, bit_depth, color_type, _comp, _filt, interlace = struct.unpack(
                ">IIBBBBB", chunk
            )
        elif chunk_type == b"IDAT":
            idat.extend(chunk)
        elif chunk_type == b"IEND":
            break

    if width is None or height is None:
        raise PNGDecodeError(f"{path}: missing IHDR")
    if bit_depth != 8:
        raise PNGDecodeError(f"{path}: unsupported bit depth {bit_depth} (only 8)")
    if color_type not in CHANNELS_BY_COLOR_TYPE:
        raise PNGDecodeError(f"{path}: unsupported color type {color_type}")
    if interlace != 0:
        raise PNGDecodeError(f"{path}: interlaced PNG is unsupported")

    channels = CHANNELS_BY_COLOR_TYPE[color_type]
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    expected = (stride + 1) * height
    if len(raw) != expected:
        raise PNGDecodeError(
            f"{path}: decompressed size {len(raw)} != expected {expected}"
        )

    pixels = bytearray(stride * height)
    previous_row_start = -1
    for row in range(height):
        row_offset = row * (stride + 1)
        filter_type = raw[row_offset]
        line = raw[row_offset + 1 : row_offset + 1 + stride]
        out_start = row * stride
        if filter_type == 0:  # None
            pixels[out_start : out_start + stride] = line
        elif filter_type == 1:  # Sub
            for i in range(stride):
                left = pixels[out_start + i - channels] if i >= channels else 0
                pixels[out_start + i] = (line[i] + left) & 0xFF
        elif filter_type == 2:  # Up
            for i in range(stride):
                up = pixels[previous_row_start + i] if previous_row_start >= 0 else 0
                pixels[out_start + i] = (line[i] + up) & 0xFF
        elif filter_type == 3:  # Average
            for i in range(stride):
                left = pixels[out_start + i - channels] if i >= channels else 0
                up = pixels[previous_row_start + i] if previous_row_start >= 0 else 0
                pixels[out_start + i] = (line[i] + ((left + up) >> 1)) & 0xFF
        elif filter_type == 4:  # Paeth
            for i in range(stride):
                left = pixels[out_start + i - channels] if i >= channels else 0
                up = pixels[previous_row_start + i] if previous_row_start >= 0 else 0
                up_left = (
                    pixels[previous_row_start + i - channels]
                    if previous_row_start >= 0 and i >= channels
                    else 0
                )
                p = left + up - up_left
                pa, pb, pc = abs(p - left), abs(p - up), abs(p - up_left)
                if pa <= pb and pa <= pc:
                    predictor = left
                elif pb <= pc:
                    predictor = up
                else:
                    predictor = up_left
                pixels[out_start + i] = (line[i] + predictor) & 0xFF
        else:
            raise PNGDecodeError(f"{path}: unknown filter type {filter_type}")
        previous_row_start = out_start

    return width, height, channels, pixels


def write_png(path: Path, width: int, height: int, channels: int, pixels: bytes) -> None:
    color_type = {1: 0, 2: 4, 3: 2, 4: 6}[channels]
    stride = width * channels
    raw = bytearray()
    for row in range(height):
        raw.append(0)
        raw.extend(pixels[row * stride : (row + 1) * stride])

    def chunk(chunk_type: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload))
            + chunk_type
            + payload
            + struct.pack(">I", zlib.crc32(chunk_type + payload) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    path.write_bytes(
        PNG_SIGNATURE
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
        + chunk(b"IEND", b"")
    )


def _expand_to_rgb(pixels: bytearray, channels: int, pixel_count: int) -> bytes:
    """Normalizes any supported channel layout to RGB for diff visualization."""
    out = bytearray(pixel_count * 3)
    if channels == 3:
        return bytes(pixels)
    for i in range(pixel_count):
        if channels == 1:
            g = pixels[i]
            out[i * 3 : i * 3 + 3] = bytes((g, g, g))
        elif channels == 2:
            g = pixels[i * 2]
            out[i * 3 : i * 3 + 3] = bytes((g, g, g))
        else:  # RGBA
            out[i * 3 : i * 3 + 3] = pixels[i * 4 : i * 4 + 3]
    return bytes(out)


def compare(
    baseline_path: Path,
    candidate_path: Path,
    tolerance: int,
    max_diff_ratio: float,
    diff_output: Path | None,
) -> dict:
    bw, bh, bc, base = read_png(baseline_path)
    cw, ch, cc, cand = read_png(candidate_path)

    result: dict = {
        "baseline": str(baseline_path),
        "candidate": str(candidate_path),
        "baseline_size": [bw, bh],
        "candidate_size": [cw, ch],
        "tolerance": tolerance,
        "max_diff_ratio": max_diff_ratio,
    }
    if (bw, bh) != (cw, ch):
        result["status"] = "error"
        result["reason"] = "size_mismatch"
        return result

    pixel_count = bw * bh
    base_rgb = _expand_to_rgb(base, bc, pixel_count)
    cand_rgb = _expand_to_rgb(cand, cc, pixel_count)

    diff_pixels = 0
    max_channel_delta = 0
    min_x, min_y, max_x, max_y = bw, bh, -1, -1
    diff_mask = bytearray(base_rgb) if diff_output else None

    for i in range(pixel_count):
        o = i * 3
        d0 = abs(base_rgb[o] - cand_rgb[o])
        d1 = abs(base_rgb[o + 1] - cand_rgb[o + 1])
        d2 = abs(base_rgb[o + 2] - cand_rgb[o + 2])
        delta = d0 if d0 > d1 else d1
        if d2 > delta:
            delta = d2
        if delta > max_channel_delta:
            max_channel_delta = delta
        if delta > tolerance:
            diff_pixels += 1
            x, y = i % bw, i // bw
            if x < min_x:
                min_x = x
            if x > max_x:
                max_x = x
            if y < min_y:
                min_y = y
            if y > max_y:
                max_y = y
            if diff_mask is not None:
                diff_mask[o : o + 3] = b"\xff\x00\x00"

    diff_ratio = diff_pixels / pixel_count if pixel_count else 0.0
    result.update(
        {
            "pixel_count": pixel_count,
            "diff_pixel_count": diff_pixels,
            "diff_ratio": round(diff_ratio, 8),
            "max_channel_delta": max_channel_delta,
            "diff_bounding_box": (
                [min_x, min_y, max_x, max_y] if diff_pixels else None
            ),
            "status": "pass" if diff_ratio <= max_diff_ratio else "fail",
        }
    )
    if diff_mask is not None and diff_pixels:
        diff_output.parent.mkdir(parents=True, exist_ok=True)
        write_png(diff_output, bw, bh, 3, bytes(diff_mask))
        result["diff_output"] = str(diff_output)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument(
        "--tolerance",
        type=int,
        default=0,
        help="per-channel delta allowed before a pixel counts as different (default 0)",
    )
    parser.add_argument(
        "--max-diff-ratio",
        type=float,
        default=0.0,
        help="fraction of pixels allowed to differ (default 0.0 = exact parity)",
    )
    parser.add_argument("--report", type=Path, help="write the JSON report here")
    parser.add_argument(
        "--diff-output",
        type=Path,
        help="write a diff-highlight PNG (differing pixels painted red)",
    )
    args = parser.parse_args()

    for path in (args.baseline, args.candidate):
        if not path.is_file():
            print(json.dumps({"status": "error", "reason": f"missing file: {path}"}))
            return 2

    try:
        result = compare(
            args.baseline,
            args.candidate,
            tolerance=max(0, args.tolerance),
            max_diff_ratio=max(0.0, args.max_diff_ratio),
            diff_output=args.diff_output,
        )
    except PNGDecodeError as error:
        print(json.dumps({"status": "error", "reason": str(error)}))
        return 2

    output = json.dumps(result, sort_keys=True)
    print(output)
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(output + "\n", encoding="utf-8")

    if result["status"] == "pass":
        return 0
    if result["status"] == "fail":
        return 1
    return 2


if __name__ == "__main__":
    sys.exit(main())
