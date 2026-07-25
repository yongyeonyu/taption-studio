#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_app_store_text_submission_packet.py"


def current_project_target() -> tuple[str, str]:
    text = (REPO_ROOT / "ios/taption.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    values: list[str] = []
    for name in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION"):
        matches = {
            match.group(1).strip().strip('"')
            for match in re.finditer(rf"\b{name}\s*=\s*([^;]+);", text)
        }
        assert len(matches) == 1
        values.append(next(iter(matches)))
    return values[0], values[1]


def png_fixture(width: int, height: int) -> bytes:
    def chunk(kind: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload))
            + kind
            + payload
            + struct.pack(">I", zlib.crc32(kind + payload) & 0xFFFFFFFF)
        )

    scanline = b"\x00" + (b"\x00\x00\x00" * width)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(scanline * height, level=9))
        + chunk(b"IEND", b"")
    )


LANDSCAPE_IPAD_PNG = png_fixture(2732, 2048)


def run_writer(root: Path, output: Path, *extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            sys.executable,
            str(SCRIPT),
            "--repo-root",
            str(root),
            "--output",
            str(output),
            *extra,
        ],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class AppStoreTextSubmissionPacketWriterTests(unittest.TestCase):
    def test_current_source_writes_ready_account_entry_packet(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "packet.json"
            screenshot_dir = Path(temp) / "screenshots"
            screenshot_dir.mkdir()
            for index in range(6):
                (screenshot_dir / f"screenshot-{index}.png").write_bytes(LANDSCAPE_IPAD_PNG)
            completed = run_writer(
                REPO_ROOT,
                output,
                "--screenshot-dir",
                str(screenshot_dir),
                "--require-ready",
            )

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            packet = json.loads(output.read_text(encoding="utf-8"))

        self.assertEqual(packet["schema"], "taption.app_store_text_submission_packet.v1")
        current_version, current_build = current_project_target()
        self.assertEqual(packet["version"], current_version)
        self.assertEqual(packet["build"], current_build)
        self.assertEqual(packet["target_source"], "xcode_project")
        self.assertFalse(packet["account_probe_matches_target"])
        self.assertIsNone(packet["delivery_uuid"])
        self.assertEqual(packet["bundle_id"], "com.taption.app")
        self.assertEqual(packet["metadata"]["marketing_url"], "https://github.com/yongyeonyu/taption-support")
        self.assertEqual(packet["metadata"]["support_url"], "https://github.com/yongyeonyu/taption-support")
        self.assertEqual(packet["pricing_privacy"]["price_tier"], "Paid upfront")
        self.assertEqual(packet["pricing_privacy"]["privacy_label"], "Data Not Collected")
        self.assertTrue(packet["ready_for_account_entry"])
        self.assertTrue(packet["ready_for_text_entry"])
        self.assertFalse(packet["account_side_closeout_ready"])
        self.assertEqual(packet["budget_violations"], [])
        self.assertEqual(packet["missing_description_tokens"], [])
        self.assertEqual(packet["missing_review_note_tokens"], [])
        self.assertEqual(packet["forbidden_public_claims"], [])
        self.assertTrue(packet["proof"]["ready_for_account_entry"])
        self.assertTrue(packet["proof"]["screenshot_dimensions_valid"])
        self.assertFalse(packet["proof"]["account_side_closeout_ready"])
        self.assertEqual(packet["proof"]["budget_violations"], [])
        self.assertEqual(packet["proof"]["missing_description_tokens"], [])
        self.assertEqual(packet["proof"]["missing_review_note_tokens"], [])
        self.assertEqual(packet["proof"]["forbidden_public_claims"], [])
        self.assertGreaterEqual(packet["screenshots"]["screenshot_count"], packet["screenshots"]["caption_count"])

    def test_require_ready_fails_when_screenshots_are_missing(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            source = root / "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift"
            source.parent.mkdir(parents=True, exist_ok=True)
            source.write_text(
                (REPO_ROOT / "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift").read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            probe = root / "ios/Reports/ValidationEvidence/app_store_connect_account_probe_20260703.json"
            probe.parent.mkdir(parents=True, exist_ok=True)
            probe.write_text(
                json.dumps({
                    "version": "01.00.56",
                    "build": "113",
                    "delivery_uuid": "81a21000-87df-4566-8dbc-d3ee2b989c4e",
                    "account_side_fields": {},
                }),
                encoding="utf-8",
            )
            output = root / "packet.json"
            completed = run_writer(root, output, "--require-ready")

            self.assertEqual(completed.returncode, 5, completed.stderr + completed.stdout)
            packet = json.loads(output.read_text(encoding="utf-8"))

        self.assertFalse(packet["proof"]["ready_for_account_entry"])
        self.assertFalse(packet["proof"]["screenshot_files_present"])

    def test_current_target_override_does_not_reuse_historical_account_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "packet.json"
            screenshot_dir = Path(temp) / "screenshots"
            screenshot_dir.mkdir()
            for index in range(6):
                (screenshot_dir / f"screenshot-{index}.png").write_bytes(LANDSCAPE_IPAD_PNG)
            completed = run_writer(
                REPO_ROOT,
                output,
                "--screenshot-dir",
                str(screenshot_dir),
                "--target-version",
                "01.01.63",
                "--target-build",
                "195",
                "--require-ready",
            )

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            packet = json.loads(output.read_text(encoding="utf-8"))

        self.assertEqual(packet["version"], "01.01.63")
        self.assertEqual(packet["build"], "195")
        self.assertEqual(packet["target_source"], "explicit")
        self.assertIsNone(packet["delivery_uuid"])
        self.assertFalse(packet["account_probe_matches_target"])
        self.assertEqual(packet["account_side_fields_from_probe"], {})
        self.assertTrue(packet["ready_for_text_entry"])
        self.assertTrue(packet["ready_for_account_entry"])
        self.assertFalse(packet["account_side_closeout_ready"])

    def test_require_ready_rejects_portrait_or_unrotated_screenshots(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "packet.json"
            screenshot_dir = Path(temp) / "screenshots"
            screenshot_dir.mkdir()
            portrait_png = png_fixture(2048, 2732)
            for index in range(6):
                (screenshot_dir / f"screenshot-{index}.png").write_bytes(portrait_png)
            completed = run_writer(
                REPO_ROOT,
                output,
                "--screenshot-dir",
                str(screenshot_dir),
                "--require-ready",
            )

            self.assertEqual(completed.returncode, 5, completed.stderr + completed.stdout)
            packet = json.loads(output.read_text(encoding="utf-8"))

        self.assertTrue(packet["proof"]["screenshot_files_present"])
        self.assertFalse(packet["proof"]["screenshot_dimensions_valid"])
        self.assertFalse(packet["proof"]["ready_for_account_entry"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
