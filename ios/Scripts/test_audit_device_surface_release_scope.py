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
SCRIPT = REPO_ROOT / "ios/Scripts/audit_device_surface_release_scope.py"


def run_audit_for_repo(repo_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class DeviceSurfaceReleaseScopeAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        *,
        project_device_family: str = "2",
        ipad_orientations: list[str] | None = None,
        compatible_devices_text: str | None = None,
        app_store_copy_text: str | None = None,
    ) -> None:
        project_path = root / "ios/taption.xcodeproj/project.pbxproj"
        project_path.parent.mkdir(parents=True, exist_ok=True)
        project_path.write_text(
            textwrap.dedent(
                f"""\
                ABCD /* Release */ = {{
                    isa = XCBuildConfiguration;
                    buildSettings = {{
                        PRODUCT_BUNDLE_IDENTIFIER = com.taption.app;
                        TARGETED_DEVICE_FAMILY = {project_device_family};
                    }};
                    name = Release;
                }};
                """
            ),
            encoding="utf-8",
        )

        orientations = ipad_orientations or [
            "UIInterfaceOrientationLandscapeLeft",
            "UIInterfaceOrientationLandscapeRight",
            "UIInterfaceOrientationPortrait",
        ]
        orientation_xml = "\n".join(f"<string>{item}</string>" for item in orientations)
        info_path = root / "ios/Taption/Info.plist"
        info_path.parent.mkdir(parents=True, exist_ok=True)
        info_path.write_text(
            textwrap.dedent(
                f"""\
                <?xml version="1.0" encoding="UTF-8"?>
                <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
                <plist version="1.0">
                <dict>
                    <key>UISupportedInterfaceOrientations~ipad</key>
                    <array>
                        {orientation_xml}
                    </array>
                </dict>
                </plist>
                """
            ),
            encoding="utf-8",
        )

        devices_path = root / "docs/project_reference/COMPATIBLE_DEVICES.md"
        devices_path.parent.mkdir(parents=True, exist_ok=True)
        devices_path.write_text(
            compatible_devices_text
            or textwrap.dedent(
                """\
                - Device families: `iPad`
                - Public release scope: `iPad landscape + iPad portrait integrated edit mode`
                - Next device roadmap: `iPhone support`
                - iPhone is not part of the first public release.
                """
            ),
            encoding="utf-8",
        )

        copy_path = root / "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift"
        copy_path.parent.mkdir(parents=True, exist_ok=True)
        copy_path.write_text(
            app_store_copy_text
            or textwrap.dedent(
                """\
                let description = "This release is optimized for iPad."
                let notes = "Public release scope is iPad only."
                """
            ),
            encoding="utf-8",
        )

    def test_current_repo_passes_device_surface_scope_audit(self) -> None:
        completed = run_audit_for_repo(REPO_ROOT, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["device_surface_release_scope_ready"])
        self.assertEqual(result["findings"], [])

    def test_release_phone_family_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, project_device_family='"1,2"')

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["release_target_is_ipad_only"])

    def test_missing_ipad_portrait_orientation_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                ipad_orientations=[
                    "UIInterfaceOrientationLandscapeLeft",
                    "UIInterfaceOrientationLandscapeRight",
                ],
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(
            result["gates"]["ipad_landscape_and_portrait_integrated_orientation"]
        )

    def test_iphone_marketing_copy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                app_store_copy_text='let description = "iPhone support is ready."',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["app_store_copy_does_not_market_iphone"])

    def test_missing_compatible_devices_deferral_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, compatible_devices_text="- Device families: `iPad`")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["compatible_devices_defer_iphone"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
