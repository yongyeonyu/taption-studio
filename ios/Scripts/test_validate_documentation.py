#!/usr/bin/env python3

from __future__ import annotations

from pathlib import Path
import sys
import tempfile
import unittest


SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

from validate_documentation import documentation_layout_failures  # noqa: E402


class DocumentationLayoutTests(unittest.TestCase):
    def write_base(self, root: Path, version: str = "01.06.40") -> None:
        app_version = root / "ios/Taption/Core/Common/AppVersion.swift"
        app_version.parent.mkdir(parents=True)
        app_version.write_text(
            f'enum AppVersion {{ static let current = "{version}" }}\n',
            encoding="utf-8",
        )
        release = root / f"docs/release_notes/RELEASE_v{version}.md"
        release.parent.mkdir(parents=True)
        release.write_text(f"# Taption {version} (1)\n", encoding="utf-8")

    def test_one_matching_release_note_and_markdown_only_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_base(root)

            failures = documentation_layout_failures(root)

        self.assertEqual(failures, [])

    def test_inactive_release_note_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_base(root)
            (root / "docs/release_notes/RELEASE_v01.06.39.md").write_text(
                "# historical\n",
                encoding="utf-8",
            )

            failures = documentation_layout_failures(root)

        self.assertTrue(
            any("must contain only" in failure for failure in failures),
            failures,
        )

    def test_generated_validation_artifact_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_base(root)
            artifact = root / "docs/validation_evidence/run.json"
            artifact.parent.mkdir(parents=True)
            artifact.write_text("{}\n", encoding="utf-8")

            failures = documentation_layout_failures(root)

        self.assertIn(
            "docs/validation_evidence/run.json: generated or skill-owned artifact "
            "does not belong under docs/validation_evidence",
            failures,
        )

    def test_filesystem_metadata_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_base(root)
            (root / "docs/.DS_Store").write_bytes(b"metadata")

            failures = documentation_layout_failures(root)

        self.assertIn(
            "docs/.DS_Store: filesystem metadata does not belong under docs",
            failures,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
