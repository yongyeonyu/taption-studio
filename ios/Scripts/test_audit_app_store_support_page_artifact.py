#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_app_store_support_page_artifact.py"


def valid_page_source() -> str:
    required_copy = (
        "Taption Help Support Auto Caption Privacy Data Not Collected paid upfront "
        "iPad iPhone SRT on-device not uploaded Open Source Notices libfvad dav1d libwebm "
        "libvpx Opus BSD 2-Clause BSD 3-Clause WebRTC audio processing Abseil RNNoise "
        "patent notices WhisperKit Argmax OSS OpenAI Whisper first-party code "
        "does not show advertising "
    )
    return textwrap.dedent(
        f"""\
        <!doctype html>
        <html lang="en">
        <head>
          <title>Taption Help</title>
          <meta name="viewport" content="width=device-width, initial-scale=1">
        </head>
        <body><main>{required_copy * 8}</main></body>
        </html>
        """
    )


def run_audit(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class AppStoreSupportPageArtifactAuditTests(unittest.TestCase):
    def test_valid_self_contained_candidate_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            page = Path(temp) / "support.html"
            page.write_text(valid_page_source(), encoding="utf-8")
            completed = run_audit("--page", str(page), "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["findings"], [])
        self.assertEqual(payload["facts"]["remote_refs"], [])
        self.assertEqual(len(payload["facts"]["source_sha256"]), 64)

    def test_missing_auto_caption_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            page = Path(temp) / "support.html"
            page.write_text(
                textwrap.dedent(
                    """\
                    <!doctype html><title>Taption Help</title>
                    <main>Taption Help Support Privacy Data Not Collected paid upfront iPad SRT
                    on-device not uploaded Open Source Notices libfvad dav1d libwebm libvpx Opus
                    BSD 2-Clause BSD 3-Clause
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text
                    enough text enough text enough text enough text enough text enough text enough text</main>
                    """
                ),
                encoding="utf-8",
            )
            completed = run_audit("--page", str(page), "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("Auto Caption", payload["facts"]["missing_tokens"])

    def test_forbidden_ad_copy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            page = Path(temp) / "support.html"
            page.write_text(
                valid_page_source().replace("does not show advertising", "has banner ad"),
                encoding="utf-8",
            )
            completed = run_audit("--page", str(page), "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("banner ad", payload["facts"]["forbidden_hits"])

    def test_removed_vlc_runtime_copy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            page = Path(temp) / "support.html"
            page.write_text(
                valid_page_source().replace(
                    "does not show advertising",
                    "uses SwiftVLC and libVLC",
                ),
                encoding="utf-8",
            )
            completed = run_audit("--page", str(page), "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertEqual(["SwiftVLC", "libVLC"], payload["facts"]["forbidden_hits"])

    def test_remote_script_fails_self_contained_static_page_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            page = Path(temp) / "support.html"
            source = valid_page_source()
            page.write_text(
                source.replace("</body>", '<script src="https://example.com/app.js"></script></body>'),
                encoding="utf-8",
            )
            completed = run_audit("--page", str(page), "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["no_script_or_iframe"])
        self.assertFalse(payload["gates"]["no_remote_dependencies"])
        self.assertIn("script", payload["facts"]["blocked_tags"])
        self.assertIn("https://example.com/app.js", payload["facts"]["remote_refs"])

    def test_missing_viewport_and_lang_fail_publish_readiness(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            page = Path(temp) / "support.html"
            source = valid_page_source()
            source = source.replace('<html lang="en">', "<html>")
            source = source.replace(
                '  <meta name="viewport" content="width=device-width, initial-scale=1">\n',
                "",
            )
            page.write_text(source, encoding="utf-8")
            completed = run_audit("--page", str(page), "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["html_lang_en"])
        self.assertFalse(payload["gates"]["viewport_meta_present"])

    def test_permission_error_page_fails_publish_readiness(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            page = Path(temp) / "support.html"
            page.write_text(
                valid_page_source().replace(
                    "does not show advertising",
                    "You do not have permission to view this page",
                ),
                encoding="utf-8",
            )
            completed = run_audit("--page", str(page), "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn(
            "You do not have permission",
            payload["facts"]["forbidden_hits"],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
