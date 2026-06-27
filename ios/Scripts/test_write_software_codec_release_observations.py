#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_software_codec_release_observations.py"


class SoftwareCodecReleaseObservationsTests(unittest.TestCase):
    def write_fixture_repo(self, root: Path) -> tuple[Path, Path]:
        package_resolved = root / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        package_resolved.parent.mkdir(parents=True, exist_ok=True)
        package_resolved.write_text(
            json.dumps(
                {
                    "pins": [
                        {
                            "identity": "swiftvlc",
                            "kind": "remoteSourceControl",
                            "location": "https://github.com/harflabs/SwiftVLC.git",
                            "state": {
                                "revision": "fixture-revision",
                                "version": "0.10.0",
                            },
                        }
                    ]
                }
            ),
            encoding="utf-8",
        )

        help_path = root / "ios/Taption/Core/Common/Help/HelpContent.swift"
        help_path.parent.mkdir(parents=True, exist_ok=True)
        help_path.write_text(
            "Open Source Notices: SwiftVLC libVLC AV1 compatibility conversion\n",
            encoding="utf-8",
        )

        av1_path = root / "ios/Taption/Core/Release/Media/AV1Fixture.swift"
        av1_path.parent.mkdir(parents=True, exist_ok=True)
        av1_path.write_text(
            "import CLibVLC\nfunc call() { libvlc_media_new_path(nil, nil) }\n",
            encoding="utf-8",
        )

        artifact_root = root / "DerivedData/taption-fixture/SourcePackages/artifacts/swiftvlc"
        slice_dir = artifact_root / "libvlc/libvlc.xcframework/ios-arm64"
        slice_dir.mkdir(parents=True, exist_ok=True)
        (slice_dir / "libvlc.a").write_bytes(b"fixture-libvlc")

        checkout_root = root / "DerivedData/taption-fixture/SourcePackages/checkouts/SwiftVLC"
        checkout_root.mkdir(parents=True, exist_ok=True)
        (checkout_root / "LICENSE").write_text("MIT License\nfixture\n", encoding="utf-8")
        return artifact_root, checkout_root

    def test_writes_observation_evidence_without_granting_release_approval(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            artifact_root, checkout_root = self.write_fixture_repo(root)
            output = root / "docs/validation_evidence/software_codec_release_observations.json"

            completed = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(root),
                    "--artifact-root",
                    str(artifact_root),
                    "--checkout-root",
                    str(checkout_root),
                    "--output",
                    str(output),
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )

            self.assertEqual(completed.returncode, 0, completed.stderr)
            self.assertTrue(output.exists())
            payload = json.loads(output.read_text(encoding="utf-8"))
            self.assertEqual(payload["release_approval"], "not_granted")
            self.assertIn("not legal approval", payload["proof_boundary"])
            self.assertEqual(payload["swiftvlc_pin"]["version"], "0.10.0")
            self.assertEqual(payload["swiftvlc_license"]["first_line"], "MIT License")
            self.assertGreater(payload["artifact_size_bytes"], 0)
            self.assertEqual(payload["libvlc_slices"][0]["name"], "ios-arm64")
            self.assertTrue(payload["libvlc_slices"][0]["exists"])
            self.assertIsNotNone(payload["libvlc_slices"][0]["sha256"])
            self.assertTrue(payload["app_help_notice"]["mentions"]["SwiftVLC"])
            self.assertIn(
                "ios/Taption/Core/Release/Media/AV1Fixture.swift",
                payload["source_refs"]["clibvlc_import_files"],
            )
            self.assertIn(
                "ios/Taption/Core/Release/Media/AV1Fixture.swift",
                payload["source_refs"]["libvlc_call_files"],
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
