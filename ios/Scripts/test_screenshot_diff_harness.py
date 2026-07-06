#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/screenshot_diff_harness.py"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def png_chunk(chunk_type: bytes, payload: bytes) -> bytes:
    import binascii

    return (
        struct.pack(">I", len(payload))
        + chunk_type
        + payload
        + struct.pack(">I", binascii.crc32(chunk_type + payload) & 0xFFFFFFFF)
    )


def write_png(path: Path, width: int, height: int, pixels: list[tuple[int, int, int, int]]) -> None:
    assert len(pixels) == width * height
    raw_rows: list[bytes] = []
    for y in range(height):
        row = bytearray([0])
        for x in range(width):
            row.extend(pixels[y * width + x])
        raw_rows.append(bytes(row))
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.write_bytes(
        PNG_SIGNATURE
        + png_chunk(b"IHDR", ihdr)
        + png_chunk(b"IDAT", zlib.compress(b"".join(raw_rows)))
        + png_chunk(b"IEND", b"")
    )


def run_diff(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class ScreenshotDiffHarnessTests(unittest.TestCase):
    def write_pair(
        self,
        root: Path,
        *,
        candidate_pixels: list[tuple[int, int, int, int]] | None = None,
        candidate_size: tuple[int, int] = (2, 2),
    ) -> tuple[Path, Path]:
        baseline_pixels = [
            (10, 20, 30, 255),
            (40, 50, 60, 255),
            (70, 80, 90, 255),
            (100, 110, 120, 255),
        ]
        baseline = root / "baseline.png"
        candidate = root / "candidate.png"
        write_png(baseline, 2, 2, baseline_pixels)
        if candidate_pixels is None:
            candidate_pixels = baseline_pixels
        write_png(candidate, candidate_size[0], candidate_size[1], candidate_pixels)
        return baseline, candidate

    def test_identical_pngs_pass_and_write_output(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline, candidate = self.write_pair(root)
            output = root / "diff.json"
            completed = run_diff(
                "--baseline",
                str(baseline),
                "--candidate",
                str(candidate),
                "--output",
                str(output),
                "--require-pass",
            )
            output_exists = output.exists()

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["schema"], "taption.simulator_screenshot_diff.v1")
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["different_pixel_count"], 0)
        self.assertEqual(payload["compared_pixel_count"], 4)
        self.assertTrue(payload["baseline"]["sha256"])
        self.assertTrue(output_exists)

    def test_different_pixel_fails_when_strict(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline, candidate = self.write_pair(
                root,
                candidate_pixels=[
                    (10, 20, 30, 255),
                    (41, 50, 60, 255),
                    (70, 80, 90, 255),
                    (100, 110, 120, 255),
                ],
            )
            completed = run_diff(
                "--baseline",
                str(baseline),
                "--candidate",
                str(candidate),
                "--require-pass",
            )

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertEqual(payload["different_pixel_count"], 1)
        self.assertEqual(payload["different_pixel_ratio"], 0.25)
        self.assertIn("different_pixel_ratio_too_high", payload["failures"])

    def test_channel_tolerance_ignores_minor_delta(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline, candidate = self.write_pair(
                root,
                candidate_pixels=[
                    (10, 20, 30, 255),
                    (41, 50, 60, 255),
                    (70, 80, 90, 255),
                    (100, 110, 120, 255),
                ],
            )
            completed = run_diff(
                "--baseline",
                str(baseline),
                "--candidate",
                str(candidate),
                "--channel-tolerance",
                "1",
                "--require-pass",
            )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["different_pixel_count"], 0)
        self.assertEqual(payload["max_channel_delta"], 1)

    def test_ignore_rect_excludes_dynamic_pixel(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline, candidate = self.write_pair(
                root,
                candidate_pixels=[
                    (10, 20, 30, 255),
                    (255, 0, 0, 255),
                    (70, 80, 90, 255),
                    (100, 110, 120, 255),
                ],
            )
            completed = run_diff(
                "--baseline",
                str(baseline),
                "--candidate",
                str(candidate),
                "--ignore-rect",
                "1,0,1,1",
                "--require-pass",
            )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["ignored_pixel_count"], 1)
        self.assertEqual(payload["compared_pixel_count"], 3)

    def test_dimension_mismatch_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline, candidate = self.write_pair(
                root,
                candidate_size=(1, 1),
                candidate_pixels=[(10, 20, 30, 255)],
            )
            completed = run_diff(
                "--baseline",
                str(baseline),
                "--candidate",
                str(candidate),
                "--require-pass",
            )

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertIn("png_dimensions_mismatch", payload["failures"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
