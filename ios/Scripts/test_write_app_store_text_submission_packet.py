#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_app_store_text_submission_packet.py"
DEFAULT_ACCOUNT_PROBE = REPO_ROOT / "docs/validation_evidence/app_store_connect_account_probe_20260703.json"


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
            completed = run_writer(REPO_ROOT, output, "--require-ready")

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            packet = json.loads(output.read_text(encoding="utf-8"))
            account_probe = json.loads(DEFAULT_ACCOUNT_PROBE.read_text(encoding="utf-8"))

        self.assertEqual(packet["schema"], "taption.app_store_text_submission_packet.v1")
        self.assertEqual(packet["version"], account_probe["version"])
        self.assertEqual(packet["build"], account_probe["build"])
        self.assertEqual(packet["bundle_id"], "com.taption.app")
        self.assertEqual(packet["metadata"]["marketing_url"], "https://github.com/yongyeonyu/taption-support")
        self.assertEqual(packet["metadata"]["support_url"], "https://github.com/yongyeonyu/taption-support")
        self.assertEqual(packet["pricing_privacy"]["price_tier"], "Paid upfront")
        self.assertEqual(packet["pricing_privacy"]["privacy_label"], "Data Not Collected")
        self.assertTrue(packet["ready_for_account_entry"])
        self.assertFalse(packet["account_side_closeout_ready"])
        self.assertEqual(packet["budget_violations"], [])
        self.assertEqual(packet["missing_description_tokens"], [])
        self.assertEqual(packet["missing_review_note_tokens"], [])
        self.assertEqual(packet["forbidden_public_claims"], [])
        self.assertTrue(packet["proof"]["ready_for_account_entry"])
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
            probe = root / "docs/validation_evidence/app_store_connect_account_probe_20260703.json"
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


if __name__ == "__main__":
    unittest.main(verbosity=2)
