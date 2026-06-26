#!/usr/bin/env python3
from __future__ import annotations

import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("audit_nle_goal_completion.py")


class NLEGoalCompletionAuditTests(unittest.TestCase):
    def run_script(self, repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), "--repo-root", str(repo_root), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def write_fixture_repo(self, root: Path) -> None:
        docs = root / "docs"
        scripts = root / "ios/Scripts"
        logs = root / "ios/Reports/Logs"
        code = root / "ios/Taption/Core/Codecs"
        ui = root / "ios/Taption/UI/Release"
        for path in [docs, scripts, logs, code, ui]:
            path.mkdir(parents=True, exist_ok=True)

        (docs / "NLE_C43_FULL_NON_DEVICE_GOAL_REHEARSAL_RUNNER_CHECKPOINT_20260626.md").write_text(
            "# C43\n",
            encoding="utf-8",
        )
        (docs / "NLE_C21_DEVICE_PROOF_UNAVAILABLE_CHECKPOINT_20260626.md").write_text(
            "# C21\n",
            encoding="utf-8",
        )
        (docs / "NLE_GOAL_PROTOCOL.md").write_text(
            "active subtitle lookup\ncompatibility output\n",
            encoding="utf-8",
        )
        (docs / "NLE_EXECUTION_PROTOCOL.md").write_text(
            "C14\nC20\n수정채택\n",
            encoding="utf-8",
        )
        (root / "implementation_plan.md").write_text("", encoding="utf-8")
        (root / "optimize.md").write_text("", encoding="utf-8")
        (docs / "ACTION_ITEMS.md").write_text("", encoding="utf-8")
        (docs / "test_result.md").write_text("", encoding="utf-8")
        (code / "MediaCodecRouteOwner.swift").write_text("enum MediaCodecRouteOwner {}\n", encoding="utf-8")
        (ui / "TimelineViewportCanvas.swift").write_text("struct TimelineFrameXCoordinateCache {}\n", encoding="utf-8")
        (scripts / "analyze_device_timeline_log.py").write_text("# analyzer\n", encoding="utf-8")
        (scripts / "audit_av1_current_path.py").write_text("# audit\n", encoding="utf-8")
        evidence_dir = docs / "evidence"
        evidence_dir.mkdir(parents=True, exist_ok=True)
        (evidence_dir / "software_codec_release_gate.json").write_text(
            json.dumps(
                {
                    "schema_version": 1,
                    "release_ready_intent": False,
                    "license_notice": {"status": "open", "evidence_refs": []},
                    "binary_size_review": {"status": "open", "evidence_refs": []},
                    "app_store_review": {"status": "open", "evidence_refs": []},
                    "real_device_proof": {"status": "open", "evidence_refs": []},
                }
            ),
            encoding="utf-8",
        )
        (logs / "nle-c43-full-non-device-goal-manifest.json").write_text(
            json.dumps(
                {
                    "git_sha": "fixture-sha",
                    "scope_kind": "full_non_device_goal_rehearsal",
                    "is_real_device_proof": False,
                    "includes_timeline_ui_drift": True,
                    "includes_av1_rehearsal": True,
                    "preflight_log": str(logs / "preflight.log"),
                    "generic_build_log": str(logs / "generic.log"),
                    "timeline_suite_manifest": str(logs / "timeline-suite.json"),
                    "av1_rehearsal_manifest": str(logs / "av1-manifest.json"),
                }
            ),
            encoding="utf-8",
        )
        for proof_path in [
            logs / "preflight.log",
            logs / "generic.log",
            logs / "timeline-suite.json",
            logs / "av1-manifest.json",
        ]:
            proof_path.write_text("proof\n", encoding="utf-8")

    def test_current_shape_remains_partial_without_device_and_release_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertGreater(payload["counts"]["unproved"], 0)
        self.assertTrue(payload["non_device_manifest"]["proof_files_exist"])
        self.assertIn(
            "software-codec-release-gate",
            [item["id"] for item in payload["criteria"] if item["status"] == "unproved"],
        )

    def test_require_complete_fails_when_any_gate_is_partial_or_unproved(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_script(root, "--require-complete")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")

    def test_missing_manifest_proof_file_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            (root / "ios/Reports/Logs/av1-manifest.json").unlink()

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertFalse(payload["non_device_manifest"]["proof_files_exist"])
        self.assertTrue(payload["non_device_manifest"]["missing_proof_files"])

    def test_software_codec_gate_requires_all_named_gates(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            evidence_path = root / "docs/evidence/software_codec_release_gate.json"
            ref_path = root / "docs/evidence/license.md"
            ref_path.write_text("proof\n", encoding="utf-8")
            evidence_path.write_text(
                json.dumps(
                    {
                        "schema_version": 1,
                        "release_ready_intent": True,
                        "license_notice": {
                            "status": "approved",
                            "evidence_refs": ["docs/evidence/license.md"],
                        },
                    }
                ),
                encoding="utf-8",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        codec_gate = payload["software_codec_release_gate"]
        self.assertFalse(codec_gate["all_closed"])
        self.assertIn("binary_size_review", codec_gate["missing_named_gates"])


if __name__ == "__main__":
    unittest.main()
