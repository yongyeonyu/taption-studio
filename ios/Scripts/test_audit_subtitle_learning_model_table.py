#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("audit_subtitle_learning_model_table.py")
ROOT = Path(__file__).resolve().parents[2]
SOURCES = {
    "--matrix": ROOT / ".agents/skills/taption-speech-ai/references/subtitle-learning-model-matrix.json",
    "--trainer": ROOT / "tools/subtitle_learning_trainer/catalog.py",
    "--app": ROOT
    / "ios/Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/LocalLLM/AIModelCatalogStore.swift",
    "--versions": ROOT / "ios/Taption/Resources/DependencyVersions.json",
}
SMALL_REVISION = "3b1b1768f8f8cf8351c712464f906e86c2b8269e"


class ModelTableAuditTests(unittest.TestCase):
    def setUp(self) -> None:
        self.directory = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.directory, ignore_errors=True)
        self.copies = {}
        for flag, source in SOURCES.items():
            copy = self.directory / f"{flag.strip('-')}{source.suffix}"
            shutil.copyfile(source, copy)
            self.copies[flag] = copy

    def run_audit(self) -> tuple[int, dict]:
        arguments = [sys.executable, str(SCRIPT)]
        for flag, copy in self.copies.items():
            arguments += [flag, str(copy)]
        result = subprocess.run(arguments, check=False, text=True, stdout=subprocess.PIPE)
        return result.returncode, json.loads(result.stdout)

    def replace(self, flag: str, old: str, new: str, count: int = -1) -> None:
        path = self.copies[flag]
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new, count), encoding="utf-8")

    def gates(self) -> set[str]:
        code, report = self.run_audit()
        self.assertEqual(code, 1)
        self.assertEqual(report["status"], "fail")
        return {failure["gate"] for failure in report["failures"]}

    def test_current_repository_tables_agree(self) -> None:
        code, report = self.run_audit()
        self.assertEqual(code, 0, report)
        self.assertEqual(report["model_ids"], ["qwen3-1.7b-4bit", "qwen3-4b-4bit"])

    def test_trainer_revision_changed_alone_fails(self) -> None:
        self.replace("--trainer", SMALL_REVISION, "0" * 40)
        self.assertIn("trainer.qwen3-1.7b-4bit.revision", self.gates())

    def test_app_descriptor_revision_changed_alone_fails(self) -> None:
        self.replace("--app", SMALL_REVISION, "0" * 40, count=1)
        gates = self.gates()
        self.assertIn("app.qwen3-1.7b-4bit.revision", gates)
        self.assertNotIn("app.manifest.qwen3-1.7b-4bit.revision", gates)

    def test_app_manifest_revision_must_follow_descriptor(self) -> None:
        self.replace("--app", SMALL_REVISION, "0" * 40)
        self.assertIn("app.manifest.qwen3-1.7b-4bit.revision", self.gates())

    def test_matrix_changed_alone_fails_both_followers(self) -> None:
        self.replace("--matrix", SMALL_REVISION, "0" * 40)
        gates = self.gates()
        self.assertIn("trainer.qwen3-1.7b-4bit.revision", gates)
        self.assertIn("app.qwen3-1.7b-4bit.revision", gates)

    def test_trainer_default_outside_table_fails(self) -> None:
        self.replace(
            "--trainer", 'DEFAULT_MODEL_ID = "qwen3-1.7b-4bit"', 'DEFAULT_MODEL_ID = "other-8b-4bit"'
        )
        self.assertIn("trainer.default_model", self.gates())

    def test_added_trainer_model_without_matrix_row_fails(self) -> None:
        self.replace("--trainer", 'id="qwen3-4b-4bit"', 'id="other-4b-4bit"')
        self.assertIn("trainer.ids", self.gates())

    def test_runtime_version_drift_fails(self) -> None:
        self.replace("--trainer", 'mlx_swift_lm_version="3.31.4"', 'mlx_swift_lm_version="3.31.5"', count=1)
        self.assertIn("trainer.qwen3-1.7b-4bit.mlx_swift_lm_version", self.gates())

    def test_app_runtime_version_must_match_pinned_package(self) -> None:
        self.replace("--app", 'mlxSwiftVersion: "0.31.6"', 'mlxSwiftVersion: "0.31.7"', count=1)
        self.assertIn("app.qwen3-1.7b-4bit.mlx_swift_version", self.gates())

    def test_license_and_memory_drift_fail(self) -> None:
        self.replace("--trainer", "minimum_physical_memory_gib=8", "minimum_physical_memory_gib=6")
        self.replace("--matrix", '"weightsLicense": "Apache-2.0"', '"weightsLicense": "GPL-3.0"', count=1)
        gates = self.gates()
        self.assertIn("trainer.qwen3-4b-4bit.minimum_physical_memory_gib", gates)
        self.assertIn("matrix.qwen3-1.7b-4bit.model_license", gates)


if __name__ == "__main__":
    unittest.main()
