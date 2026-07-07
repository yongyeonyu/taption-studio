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
SCRIPT = REPO_ROOT / "ios/Scripts/audit_release_device_family_hold.py"


def run_audit_for_repo(repo_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def make_pbxproj(*, debug_family: str, release_family: str) -> str:
    """Minimal pbxproj with app Debug/Release plus a Tests config to prove filtering."""
    return textwrap.dedent(
        f"""\
        // !$*UTF8*$!
        {{
        \tobjects = {{
        \t\tAAAA111111111111 /* Debug */ = {{
        \t\t\tisa = XCBuildConfiguration;
        \t\t\tbuildSettings = {{
        \t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.taption.app;
        \t\t\t\tTARGETED_DEVICE_FAMILY = {debug_family};
        \t\t\t}};
        \t\t\tname = Debug;
        \t\t}};
        \t\tBBBB222222222222 /* Release */ = {{
        \t\t\tisa = XCBuildConfiguration;
        \t\t\tbuildSettings = {{
        \t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.taption.app;
        \t\t\t\tTARGETED_DEVICE_FAMILY = {release_family};
        \t\t\t}};
        \t\t\tname = Release;
        \t\t}};
        \t\tCCCC333333333333 /* Release */ = {{
        \t\t\tisa = XCBuildConfiguration;
        \t\t\tbuildSettings = {{
        \t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.taption.appTests;
        \t\t\t\tTARGETED_DEVICE_FAMILY = 2;
        \t\t\t}};
        \t\t\tname = Release;
        \t\t}};
        \t}};
        }}
        """
    )


DEFAULT_DOC = textwrap.dedent(
    """\
    # Compatible Devices

    ## Current app target
    - Device families: `iPad`
    - Next device roadmap: `iPhone support`

    ## Deferred device families
    - iPhone is not part of the first public release.
    - The next device-surface roadmap is `iPhone support`.
    """
)


class ReleaseDeviceFamilyHoldAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        *,
        debug_family: str = '"1,2"',
        release_family: str = "2",
        doc_text: str | None = None,
    ) -> None:
        project_path = root / "ios/taption.xcodeproj/project.pbxproj"
        project_path.parent.mkdir(parents=True, exist_ok=True)
        project_path.write_text(
            make_pbxproj(debug_family=debug_family, release_family=release_family),
            encoding="utf-8",
        )
        doc_path = root / "docs/project_reference/COMPATIBLE_DEVICES.md"
        doc_path.parent.mkdir(parents=True, exist_ok=True)
        doc_path.write_text(doc_text if doc_text is not None else DEFAULT_DOC, encoding="utf-8")

    def test_current_repo_passes_hold_intact(self) -> None:
        completed = run_audit_for_repo(REPO_ROOT, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["iphone_support_hold_intact"])
        self.assertEqual(result["facts"]["release_device_families"], ["2"])
        self.assertEqual(result["findings"], [])
        self.assertIn("HOLD intact", completed.stderr)

    def test_fixture_debug_one_two_is_allowed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, debug_family='"1,2"', release_family="2")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertTrue(result["iphone_support_hold_intact"])
        self.assertEqual(result["facts"]["debug_device_families"], ["1", "2"])
        self.assertEqual(result["facts"]["release_device_families"], ["2"])

    def test_release_family_includes_iphone_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, release_family='"1,2"')

            completed = run_audit_for_repo(root)

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "fail")
        self.assertFalse(result["gates"]["release_device_family_ipad_only"])
        self.assertTrue(result["facts"]["iphone_included_in_release"])
        self.assertIn("HOLD broken", completed.stderr)

    def test_release_family_iphone_only_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, release_family="1")

            completed = run_audit_for_repo(root)

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["release_device_family_ipad_only"])
        self.assertEqual(result["facts"]["release_device_families"], ["1"])

    def test_doc_no_longer_defers_iphone_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                doc_text="# Compatible Devices\n\niPhone is fully supported at launch.\n",
            )

            completed = run_audit_for_repo(root)

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["compatible_devices_defers_iphone"])
        self.assertEqual(
            result["facts"]["missing_iphone_deferral_phrases"],
            [
                "Deferred device families",
                "iPhone is not part of the first public release.",
            ],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
