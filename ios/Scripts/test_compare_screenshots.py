#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
from compare_screenshots import read_png, write_png  # noqa: E402

SCRIPT = Path(__file__).with_name("compare_screenshots.py")


def make_solid(width: int, height: int, channels: int, color: tuple[int, ...]) -> bytes:
    assert len(color) == channels
    return bytes(color) * (width * height)


class CompareScreenshotsTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def png(self, name: str, width: int, height: int, channels: int, pixels: bytes) -> Path:
        path = self.tmp / name
        write_png(path, width, height, channels, pixels)
        return path

    def run_compare(self, *args: str) -> tuple[int, dict]:
        proc = subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            check=False,
            text=True,
            capture_output=True,
        )
        payload = json.loads(proc.stdout.strip().splitlines()[-1])
        return proc.returncode, payload

    def test_png_round_trip_preserves_pixels(self) -> None:
        pixels = bytes(range(4 * 3 * 3)) * 1  # 4x3 RGB gradient-ish
        path = self.png("rt.png", 4, 3, 3, pixels)
        width, height, channels, decoded = read_png(path)
        self.assertEqual((width, height, channels), (4, 3, 3))
        self.assertEqual(bytes(decoded), pixels)

    def test_identical_images_pass_with_zero_ratio(self) -> None:
        pixels = make_solid(8, 8, 4, (10, 20, 30, 255))
        a = self.png("a.png", 8, 8, 4, pixels)
        b = self.png("b.png", 8, 8, 4, pixels)
        code, report = self.run_compare(str(a), str(b))
        self.assertEqual(code, 0)
        self.assertEqual(report["status"], "pass")
        self.assertEqual(report["diff_pixel_count"], 0)
        self.assertEqual(report["diff_ratio"], 0.0)

    def test_single_pixel_diff_fails_and_reports_bounding_box(self) -> None:
        base = bytearray(make_solid(10, 10, 3, (0, 0, 0)))
        cand = bytearray(base)
        # pixel (3, 2)
        offset = (2 * 10 + 3) * 3
        cand[offset : offset + 3] = b"\xff\xff\xff"
        a = self.png("a.png", 10, 10, 3, bytes(base))
        b = self.png("b.png", 10, 10, 3, bytes(cand))
        diff_path = self.tmp / "diff.png"
        code, report = self.run_compare(
            str(a), str(b), "--diff-output", str(diff_path)
        )
        self.assertEqual(code, 1)
        self.assertEqual(report["status"], "fail")
        self.assertEqual(report["diff_pixel_count"], 1)
        self.assertEqual(report["diff_bounding_box"], [3, 2, 3, 2])
        self.assertEqual(report["max_channel_delta"], 255)
        self.assertTrue(diff_path.is_file())
        _, _, _, mask = read_png(diff_path)
        self.assertEqual(bytes(mask[offset : offset + 3]), b"\xff\x00\x00")

    def test_tolerance_and_ratio_gates_allow_small_noise(self) -> None:
        base = bytearray(make_solid(10, 10, 3, (100, 100, 100)))
        cand = bytearray(base)
        cand[0] = 103  # +3 on one channel of pixel 0
        a = self.png("a.png", 10, 10, 3, bytes(base))
        b = self.png("b.png", 10, 10, 3, bytes(cand))

        code, report = self.run_compare(str(a), str(b), "--tolerance", "3")
        self.assertEqual(code, 0)
        self.assertEqual(report["diff_pixel_count"], 0)

        code, report = self.run_compare(str(a), str(b), "--max-diff-ratio", "0.02")
        self.assertEqual(code, 0)
        self.assertEqual(report["diff_pixel_count"], 1)
        self.assertEqual(report["status"], "pass")

    def test_grayscale_and_rgba_inputs_are_comparable(self) -> None:
        gray = self.png("g.png", 4, 4, 1, make_solid(4, 4, 1, (128,)))
        rgba = self.png(
            "r.png", 4, 4, 4, make_solid(4, 4, 4, (128, 128, 128, 255))
        )
        code, report = self.run_compare(str(gray), str(rgba))
        self.assertEqual(code, 0)
        self.assertEqual(report["status"], "pass")

    def test_size_mismatch_is_an_error(self) -> None:
        a = self.png("a.png", 4, 4, 3, make_solid(4, 4, 3, (0, 0, 0)))
        b = self.png("b.png", 5, 4, 3, make_solid(5, 4, 3, (0, 0, 0)))
        code, report = self.run_compare(str(a), str(b))
        self.assertEqual(code, 2)
        self.assertEqual(report["status"], "error")
        self.assertEqual(report["reason"], "size_mismatch")

    def test_missing_file_is_an_error(self) -> None:
        a = self.png("a.png", 4, 4, 3, make_solid(4, 4, 3, (0, 0, 0)))
        code, report = self.run_compare(str(a), str(self.tmp / "nope.png"))
        self.assertEqual(code, 2)
        self.assertEqual(report["status"], "error")

    def test_report_file_is_written(self) -> None:
        pixels = make_solid(4, 4, 3, (1, 2, 3))
        a = self.png("a.png", 4, 4, 3, pixels)
        b = self.png("b.png", 4, 4, 3, pixels)
        report_path = self.tmp / "report.json"
        code, _ = self.run_compare(str(a), str(b), "--report", str(report_path))
        self.assertEqual(code, 0)
        saved = json.loads(report_path.read_text(encoding="utf-8"))
        self.assertEqual(saved["status"], "pass")


if __name__ == "__main__":
    unittest.main()
