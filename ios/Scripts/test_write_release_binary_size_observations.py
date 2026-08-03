#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
import zipfile


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_release_binary_size_observations.py"


class ReleaseBinarySizeObservationsTests(unittest.TestCase):
    def write_fixture_repo(self, root: Path) -> tuple[Path, Path]:
        project = root / "ios/taption.xcodeproj"
        project.mkdir(parents=True, exist_ok=True)
        (project / "project.pbxproj").write_text(
            "MARKETING_VERSION = 01.00.15;\nCURRENT_PROJECT_VERSION = 50;\n",
            encoding="utf-8",
        )

        export_dir = root / "ios/Reports/TestFlightExport/01.00.17-73"
        export_dir.mkdir(parents=True, exist_ok=True)
        ipa = export_dir / "Taption.ipa"
        with zipfile.ZipFile(ipa, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            archive.writestr("Payload/Taption.app/Taption", b"app-binary" * 1024)
            archive.writestr("Payload/Taption.app/Assets.car", b"assets" * 128)
        distribution = {
            "Taption.ipa": [
                {
                    "name": "Taption.app",
                    "versionNumber": "01.00.17",
                    "buildNumber": "73",
                    "architectures": ["arm64"],
                    "embeddedBinaries": [
                        {
                            "name": "UserMessagingPlatform.framework",
                            "versionNumber": "3.1.0",
                            "buildNumber": "1",
                            "architectures": ["arm64"],
                        }
                    ],
                }
            ]
        }
        with (export_dir / "DistributionSummary.plist").open("wb") as handle:
            plistlib.dump(distribution, handle)

        archive_root = root / "ios/Reports/Archives/Taption-01.00.17-73.xcarchive"
        app = archive_root / "Products/Applications/Taption.app"
        framework = app / "Frameworks/UserMessagingPlatform.framework"
        framework.mkdir(parents=True, exist_ok=True)
        (app / "Taption").write_bytes(b"app-binary" * 1024)
        (app / "Assets.car").write_bytes(b"assets" * 128)
        with (app / "Info.plist").open("wb") as handle:
            plistlib.dump(
                {
                    "CFBundleExecutable": "Taption",
                    "CFBundleIdentifier": "com.taption.studio",
                    "CFBundleShortVersionString": "01.00.17",
                    "CFBundleVersion": "73",
                },
                handle,
            )
        with (framework / "Info.plist").open("wb") as handle:
            plistlib.dump(
                {
                    "CFBundleShortVersionString": "3.1.0",
                    "CFBundleVersion": "1",
                },
                handle,
            )
        (framework / "UserMessagingPlatform").write_bytes(b"framework" * 512)
        return ipa, archive_root

    def test_writes_size_observations_without_approval(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            ipa, archive_root = self.write_fixture_repo(root)
            output = root / "ios/Reports/ValidationEvidence/release_binary_size_observations.json"

            completed = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(root),
                    "--ipa",
                    str(ipa),
                    "--archive",
                    str(archive_root),
                    "--output",
                    str(output),
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )

            self.assertEqual(completed.returncode, 0, completed.stderr)
            payload = json.loads(output.read_text(encoding="utf-8"))
            self.assertEqual(payload["release_approval"], "not_granted")
            self.assertEqual(payload["binary_size_approval"], "not_granted")
            self.assertIn("not owner binary-size approval", payload["proof_boundary"])
            self.assertEqual(payload["selected_export_label"]["version"], "01.00.17")
            self.assertEqual(payload["selected_export_label"]["build"], "73")
            self.assertFalse(payload["selected_artifact_matches_current_project_version"])
            self.assertGreater(payload["ipa"]["size_bytes"], 0)
            self.assertTrue(payload["ipa_zip"]["valid_zip"])
            self.assertEqual(payload["app_bundle"]["info"]["marketing_version"], "01.00.17")
            self.assertEqual(payload["executable"]["size_human"], "10.0KB")
            self.assertEqual(payload["embedded_frameworks"][0]["name"], "UserMessagingPlatform.framework")
            self.assertEqual(
                payload["distribution_summary"]["embedded_binaries"][0]["name"],
                "UserMessagingPlatform.framework",
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
