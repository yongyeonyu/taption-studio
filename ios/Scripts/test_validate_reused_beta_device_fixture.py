from __future__ import annotations

import importlib.util
from pathlib import Path
import unittest


MODULE_PATH = Path(__file__).with_name("validate_reused_beta_device_fixture.py")
SPEC = importlib.util.spec_from_file_location("validate_reused_beta_device_fixture", MODULE_PATH)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)
validate_manifest = MODULE.validate_manifest


def manifest(*files: tuple[str, int, bool]) -> dict:
    return {
        "info": {"outcome": "success"},
        "result": {
            "files": [
                {
                    "name": name,
                    "relativePath": name,
                    "metadata": {"size": size},
                    "resources": {"isDirectory": is_directory, "isReadable": True},
                }
                for name, size, is_directory in files
            ]
        },
    }


class ReusedBetaDeviceFixtureTests(unittest.TestCase):
    def test_accepts_nonempty_required_media_and_subtitle(self) -> None:
        payload = manifest(
            ("fixture/video.mp4", 1_000, False),
            ("fixture/video.srt", 100, False),
        )

        self.assertEqual(
            validate_manifest(payload, ["video.mp4", "video.srt"]),
            {"video.mp4": 1_000, "video.srt": 100},
        )

    def test_rejects_missing_or_empty_required_files(self) -> None:
        with self.assertRaisesRegex(ValueError, "missing or empty: video.mp4"):
            validate_manifest(manifest(("video.srt", 100, False)), ["video.mp4"])
        with self.assertRaisesRegex(ValueError, "missing or empty: video.mp4"):
            validate_manifest(manifest(("video.mp4", 0, False)), ["video.mp4"])

    def test_rejects_directories_and_unreadable_entries(self) -> None:
        payload = manifest(("video.mp4", 1_000, True))
        with self.assertRaisesRegex(ValueError, "missing or empty: video.mp4"):
            validate_manifest(payload, ["video.mp4"])

        payload = manifest(("video.mp4", 1_000, False))
        payload["result"]["files"][0]["resources"]["isReadable"] = False
        with self.assertRaisesRegex(ValueError, "missing or empty: video.mp4"):
            validate_manifest(payload, ["video.mp4"])

    def test_rejects_failed_manifest_and_non_basename_requirements(self) -> None:
        with self.assertRaisesRegex(ValueError, "outcome is not success"):
            validate_manifest({"info": {"outcome": "failure"}}, [])
        with self.assertRaisesRegex(ValueError, "must be a basename"):
            validate_manifest(manifest(("video.mp4", 1_000, False)), ["nested/video.mp4"])


if __name__ == "__main__":
    unittest.main()
