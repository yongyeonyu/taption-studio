#!/usr/bin/env python3

from __future__ import annotations

from pathlib import Path
import sys
import tempfile
import unittest


SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

from validate_documentation import (  # noqa: E402
    current_document_failures,
    documentation_layout_failures,
)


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


class CurrentDocumentTests(unittest.TestCase):
    def write_current_documents(self, root: Path) -> None:
        (root / "AGENTS.md").write_text("# AGENTS.md\n", encoding="utf-8")
        (root / "KPD_OWNER_DIRECTIVES.md").write_text(
            "# KPD\n\n"
            "## Current objective\n\n"
            "## Active handoff\n\n"
            "## Physical gates\n\n"
            "## Label risks\n\n"
            "## Closure\n",
            encoding="utf-8",
        )
        action_items = root / "docs/planning_queue/ACTION_ITEMS.md"
        action_items.parent.mkdir(parents=True)
        action_items.write_text(
            "# ACTION_ITEMS\n\n"
            "## Release blocker\n\n"
            "## Physical verification\n\n"
            "## Bug\n\n"
            "## Performance\n\n"
            "## Feature\n\n"
            "## Experiment\n\n"
            "## Documentation drift\n",
            encoding="utf-8",
        )

    def test_current_owner_documents_pass(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_current_documents(root)

            failures = current_document_failures(root)

        self.assertEqual(failures, [])

    def test_dated_agents_handoff_and_live_version_fail(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_current_documents(root)
            (root / "AGENTS.md").write_text(
                "# AGENTS.md\n\n## Next work\n\nCandidate 00.00.35\n",
                encoding="utf-8",
            )

            failures = current_document_failures(root)

        self.assertIn(
            "AGENTS.md: dated next-work handoff belongs in KPD directives",
            failures,
        )
        self.assertIn("AGENTS.md: live app version snapshots are forbidden", failures)

    def test_kpd_live_version_snapshot_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_current_documents(root)
            kpd = root / "KPD_OWNER_DIRECTIVES.md"
            kpd.write_text(
                kpd.read_text(encoding="utf-8") + "00.00.35 (36)\n",
                encoding="utf-8",
            )

            failures = current_document_failures(root)

        self.assertIn(
            "KPD_OWNER_DIRECTIVES.md: copy live labels from source, not prose",
            failures,
        )

    def test_completed_action_item_state_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_current_documents(root)
            action_items = root / "docs/planning_queue/ACTION_ITEMS.md"
            action_items.write_text(
                action_items.read_text(encoding="utf-8")
                + "\n## Owner batch — EXECUTING\n\nSOURCE COMPLETE\n",
                encoding="utf-8",
            )

            failures = current_document_failures(root)

        self.assertTrue(
            any("completed or shift-state marker" in failure for failure in failures),
            failures,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
