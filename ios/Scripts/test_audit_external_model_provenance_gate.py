#!/usr/bin/env python3

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT_PATH = REPO_ROOT / "ios/Scripts/audit_external_model_provenance_gate.py"
SPEC = importlib.util.spec_from_file_location("external_model_gate", SCRIPT_PATH)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class ExternalModelProvenanceGateTests(unittest.TestCase):
    def test_current_repo_accounts_for_internal_medium_and_blocked_transnet(self) -> None:
        result = MODULE.audit(REPO_ROOT)
        self.assertEqual(result["status"], "passed_accounted")
        self.assertEqual(result["findings"], [])

    def _fixture(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temporary = tempfile.TemporaryDirectory()
        root = Path(temporary.name)
        evidence_path = root / MODULE.EVIDENCE_PATH
        evidence_path.parent.mkdir(parents=True)
        evidence_path.write_text(
            (REPO_ROOT / MODULE.EVIDENCE_PATH).read_text(encoding="utf-8"),
            encoding="utf-8",
        )
        action_path = root / MODULE.ACTION_PATH
        action_path.parent.mkdir(parents=True)
        action_path.write_text(
            "Medium model artifact and lifecycle gate\nTransNetV2 legal gate\n",
            encoding="utf-8",
        )
        (root / "ios/Taption").mkdir(parents=True)
        return temporary, root

    def test_rejects_unrecorded_medium_acceptance(self) -> None:
        temporary, root = self._fixture()
        with temporary:
            path = root / MODULE.EVIDENCE_PATH
            payload = json.loads(path.read_text(encoding="utf-8"))
            payload["candidates"]["medium_multilingual"]["status"] = "accepted"
            path.write_text(json.dumps(payload), encoding="utf-8")
            self.assertIn("medium_internal_runtime_accounted", MODULE.audit(root)["findings"])

    def test_rejects_transnet_app_target_integration(self) -> None:
        temporary, root = self._fixture()
        with temporary:
            source = root / "ios/Taption/TransNetRuntime.swift"
            source.write_text("struct TransNetV2Runtime {}", encoding="utf-8")
            self.assertIn(
                "no_transnet_app_target_integration", MODULE.audit(root)["findings"]
            )


if __name__ == "__main__":
    unittest.main()
