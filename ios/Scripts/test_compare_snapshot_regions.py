#!/usr/bin/env python3
"""Tests for compare_snapshot_regions.py (KPD-144 objective pixel gate)."""

from __future__ import annotations

import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib


SCRIPT = Path(__file__).with_name("compare_snapshot_regions.py")
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def png_chunk(chunk_type: bytes, payload: bytes) -> bytes:
    return (
        struct.pack(">I", len(payload))
        + chunk_type
        + payload
        + struct.pack(">I", zlib.crc32(chunk_type + payload) & 0xFFFFFFFF)
    )


def write_png(
    path: Path,
    width: int,
    height: int,
    pixels: list[tuple[int, ...]],
    *,
    channels: int = 4,
) -> None:
    assert len(pixels) == width * height
    color_type = 6 if channels == 4 else 2
    raw_rows: list[bytes] = []
    for y in range(height):
        row = bytearray([0])
        for x in range(width):
            row.extend(pixels[y * width + x][:channels])
        raw_rows.append(bytes(row))
    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    path.write_bytes(
        PNG_SIGNATURE
        + png_chunk(b"IHDR", ihdr)
        + png_chunk(b"IDAT", zlib.compress(b"".join(raw_rows)))
        + png_chunk(b"IEND", b"")
    )


def flat_pixels(width: int, height: int, value: tuple[int, int, int, int]) -> list[tuple[int, ...]]:
    return [value for _ in range(width * height)]


def darken_rect(
    pixels: list[tuple[int, ...]],
    width: int,
    rect: tuple[int, int, int, int],
    value: tuple[int, int, int, int],
) -> list[tuple[int, ...]]:
    x, y, rect_width, rect_height = rect
    out = list(pixels)
    for row in range(y, y + rect_height):
        for column in range(x, x + rect_width):
            out[row * width + column] = value
    return out


def run_gate(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        check=False,
        text=True,
        capture_output=True,
    )


class CompareSnapshotRegionsTests(unittest.TestCase):
    def test_identical_images_pass_with_default_full_region(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            pixels = flat_pixels(8, 8, (128, 128, 128, 255))
            write_png(baseline, 8, 8, pixels)
            write_png(candidate, 8, 8, pixels)
            output = root / "report.json"
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
                "--output", str(output),
            )
            output_exists = output.exists()

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["schema"], "taption.snapshot_region_pixel_gate.v1")
        self.assertEqual(payload["status"], "pass")
        self.assertTrue(payload["candidate_baseline_identical_bytes"])
        self.assertTrue(output_exists)
        self.assertEqual(len(payload["regions"]), 1)
        region = payload["regions"][0]
        self.assertEqual(region["name"], "full")
        self.assertEqual(region["rect"], {"x": 0, "y": 0, "width": 8, "height": 8})
        self.assertEqual(region["mean_abs_channel_diff"], 0.0)
        self.assertEqual(region["candidate_mean_luminance"], 128.0)
        self.assertEqual(region["baseline_mean_luminance"], 128.0)

    def test_darkened_region_fails_and_untouched_region_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            base_pixels = flat_pixels(8, 8, (128, 128, 128, 255))
            cand_pixels = darken_rect(base_pixels, 8, (4, 4, 4, 4), (28, 28, 28, 255))
            write_png(baseline, 8, 8, base_pixels)
            write_png(candidate, 8, 8, cand_pixels)
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
                "--region", "dimmed:4,4,4,4",
                "--region", "untouched:0,0,4,4",
            )

        self.assertEqual(completed.returncode, 1, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertEqual(payload["failed_regions"], ["dimmed"])
        by_name = {region["name"]: region for region in payload["regions"]}
        self.assertEqual(by_name["dimmed"]["status"], "fail")
        self.assertIn("mean_abs_channel_diff_above_max", by_name["dimmed"]["failures"])
        self.assertEqual(by_name["dimmed"]["mean_abs_channel_diff"], 100.0)
        self.assertEqual(by_name["dimmed"]["max_channel_delta"], 100)
        self.assertAlmostEqual(by_name["dimmed"]["mean_luminance_delta"], -100.0, places=3)
        self.assertEqual(by_name["untouched"]["status"], "pass")
        self.assertEqual(by_name["untouched"]["mean_abs_channel_diff"], 0.0)

    def test_threshold_override_allows_larger_diff(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            base_pixels = flat_pixels(4, 4, (100, 100, 100, 255))
            write_png(baseline, 4, 4, base_pixels)
            write_png(candidate, 4, 4, flat_pixels(4, 4, (110, 110, 110, 255)))
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
                "--region", "full:0,0,4,4",
                "--max-mean-abs-diff", "50",
            )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["regions"][0]["mean_abs_channel_diff"], 10.0)

    def test_min_diff_gate_flags_pixel_equal_evidence(self) -> None:
        # KPD-144: a FAIL screenshot pixel-equal to the PASS baseline must not
        # pass a gate that expects a visible difference.
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            pixels = flat_pixels(4, 4, (90, 90, 90, 255))
            write_png(baseline, 4, 4, pixels)
            write_png(candidate, 4, 4, pixels)
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
                "--region", "overlay:0,0,4,4",
                "--min-mean-abs-diff", "5",
                "--max-mean-abs-diff", "255",
            )

        self.assertEqual(completed.returncode, 1, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertTrue(payload["candidate_baseline_identical_bytes"])
        self.assertIn(
            "mean_abs_channel_diff_below_min",
            payload["regions"][0]["failures"],
        )

    def test_rgb_color_type_is_supported(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            pixels = flat_pixels(4, 4, (10, 200, 30, 255))
            write_png(baseline, 4, 4, pixels, channels=3)
            write_png(candidate, 4, 4, pixels, channels=3)
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
            )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["regions"][0]["mean_abs_channel_diff"], 0.0)

    def test_missing_file_exits_2(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            write_png(baseline, 2, 2, flat_pixels(2, 2, (0, 0, 0, 255)))
            completed = run_gate(
                "--candidate", str(root / "does-not-exist.png"),
                "--baseline", str(baseline),
            )

        self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "error")
        self.assertIn("missing file", payload["reason"])

    def test_region_out_of_bounds_exits_2(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            pixels = flat_pixels(4, 4, (5, 5, 5, 255))
            write_png(baseline, 4, 4, pixels)
            write_png(candidate, 4, 4, pixels)
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
                "--region", "oob:2,2,4,4",
            )

        self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "error")
        self.assertIn("region_out_of_bounds", payload["reason"])

    def test_size_mismatch_exits_2(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            write_png(baseline, 4, 4, flat_pixels(4, 4, (5, 5, 5, 255)))
            write_png(candidate, 2, 2, flat_pixels(2, 2, (5, 5, 5, 255)))
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
            )

        self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "error")
        self.assertIn("size_mismatch", payload["reason"])

    def test_invalid_region_spec_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = root / "baseline.png"
            candidate = root / "candidate.png"
            pixels = flat_pixels(2, 2, (5, 5, 5, 255))
            write_png(baseline, 2, 2, pixels)
            write_png(candidate, 2, 2, pixels)
            completed = run_gate(
                "--candidate", str(candidate),
                "--baseline", str(baseline),
                "--region", "bad:1,1,0,0",
            )

        self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
        self.assertIn("region size must be positive", completed.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
