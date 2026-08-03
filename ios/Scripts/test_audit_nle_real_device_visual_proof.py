#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("audit_nle_real_device_visual_proof.py")
REQUIRED_SCENARIOS = [
    "segment_fill_border",
    "playhead_tail",
    "resize_dashed_preview",
    "move_guide",
    "arrow_diamond_handles",
    "keyboard_focus_edit_mode",
]


class NLERealDeviceVisualProofAuditTests(unittest.TestCase):
    def run_script(self, repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), "--repo-root", str(repo_root), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def initialize_repo(self, root: Path) -> str:
        subprocess.run(["git", "init"], cwd=root, check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=root, check=True)
        subprocess.run(["git", "config", "user.name", "Test"], cwd=root, check=True)
        (root / "README.md").write_text("fixture\n", encoding="utf-8")
        subprocess.run(["git", "add", "."], cwd=root, check=True)
        subprocess.run(
            ["git", "commit", "-m", "fixture"],
            cwd=root,
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()

    def write_ref(self, root: Path, relative: str, content: str = "proof\n") -> str:
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
        return relative

    def sha256_ref(self, root: Path, relative: str) -> str:
        return hashlib.sha256((root / relative).read_bytes()).hexdigest()

    def write_complete_evidence(self, root: Path, git_sha: str) -> Path:
        evidence_path = root / "ios/Reports/ValidationEvidence/nle_real_device_visual_proof.json"
        evidence_path.parent.mkdir(parents=True, exist_ok=True)
        log_ref = self.write_ref(root, "ios/Reports/Logs/visual-device-latest.jsonl")
        manifest_ref = self.write_ref(root, "ios/Reports/Logs/visual-real-device-proof-manifest.json")
        termination_ref = self.write_ref(
            root,
            "ios/Reports/Logs/visual-device-terminate-status.txt",
            "reason=after_test\npid=123\nbundle_id=com.taption.studio\nstatus=terminated\n",
        )
        scenarios = {}
        for scenario_id in REQUIRED_SCENARIOS:
            screenshot_ref = self.write_ref(
                root,
                f"ios/Reports/Snapshots/{scenario_id}.png",
                "fake image bytes\n",
            )
            analysis_ref = self.write_ref(
                root,
                f"ios/Reports/Snapshots/{scenario_id}-analysis.json",
                json.dumps({"status": "pass"}),
            )
            scenarios[scenario_id] = {
                "status": "pass",
                "capture_source": "connected_device",
                "screenshot_ref": screenshot_ref,
                "screenshot_sha256": self.sha256_ref(root, screenshot_ref),
                "analysis_ref": analysis_ref,
                "analysis_sha256": self.sha256_ref(root, analysis_ref),
                "reviewer": "Dex",
                "notes": f"{scenario_id} reviewed on connected iPad.",
            }
        evidence_path.write_text(
            json.dumps(
                {
                    "schema_version": 1,
                    "status": "pass",
                    "is_real_device_proof": True,
                    "capture_source": "connected_device",
                    "git_sha": git_sha,
                    "device_id": "fixture-ipad",
                    "real_device_log_ref": log_ref,
                    "real_device_manifest_ref": manifest_ref,
                    "termination_status_ref": termination_ref,
                    "termination_status_sha256": self.sha256_ref(root, termination_ref),
                    "scenarios": scenarios,
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        return evidence_path

    def test_missing_evidence_is_unproved(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.initialize_repo(root)

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "unproved")
        self.assertIn("visual proof evidence file is missing", payload["missing"])

    def test_complete_current_real_device_visual_manifest_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            self.write_complete_evidence(root, git_sha)

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "proved")
        self.assertEqual(payload["missing"], [])
        self.assertEqual(payload["required_scenarios"], REQUIRED_SCENARIOS)

    def test_complete_visual_manifest_can_be_committed_as_evidence_only_followup(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            self.write_complete_evidence(root, git_sha)
            subprocess.run(["git", "add", "ios/Reports/ValidationEvidence/nle_real_device_visual_proof.json"], cwd=root, check=True)
            subprocess.run(
                ["git", "commit", "-m", "visual evidence"],
                cwd=root,
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "proved")
        self.assertEqual(payload["missing"], [])

    def test_runtime_change_after_evidence_sha_blocks_followup_commit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            self.write_complete_evidence(root, git_sha)
            runtime_path = root / "ios/Taption/UI/Release/TimelineViewportCanvas.swift"
            runtime_path.parent.mkdir(parents=True, exist_ok=True)
            runtime_path.write_text("runtime change after evidence\n", encoding="utf-8")
            subprocess.run(["git", "add", "."], cwd=root, check=True)
            subprocess.run(
                ["git", "commit", "-m", "runtime after evidence"],
                cwd=root,
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertIn(
            "ios/Taption/UI/Release/TimelineViewportCanvas.swift",
            payload["committed_visual_proof_relevant_changes_after_evidence"],
        )
        self.assertTrue(any("after evidence git_sha" in item for item in payload["missing"]))

    def test_stale_sha_and_missing_scenario_keep_gate_partial(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            evidence_path = self.write_complete_evidence(root, git_sha)
            payload = json.loads(evidence_path.read_text(encoding="utf-8"))
            payload["git_sha"] = "stale"
            del payload["scenarios"]["playhead_tail"]
            evidence_path.write_text(json.dumps(payload), encoding="utf-8")

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertTrue(any("git_sha must match current HEAD" in item for item in payload["missing"]))
        self.assertIn("missing scenario: playhead_tail", payload["missing"])

    def test_simulator_or_unreviewed_refs_do_not_pass_as_visual_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            evidence_path = self.write_complete_evidence(root, git_sha)
            payload = json.loads(evidence_path.read_text(encoding="utf-8"))
            payload["is_real_device_proof"] = False
            payload["capture_source"] = "simulator"
            payload["scenarios"]["segment_fill_border"]["reviewer"] = ""
            payload["scenarios"]["segment_fill_border"]["analysis_ref"] = "missing.json"
            evidence_path.write_text(json.dumps(payload), encoding="utf-8")

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertIn("is_real_device_proof must be true", payload["missing"])
        self.assertTrue(
            any("segment_fill_border" in item and "analysis_ref" in item for item in payload["missing"])
        )

    def test_simulator_paths_do_not_pass_even_when_top_level_claims_real_device(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            evidence_path = self.write_complete_evidence(root, git_sha)
            payload = json.loads(evidence_path.read_text(encoding="utf-8"))
            screenshot_ref = self.write_ref(
                root,
                "ios/Reports/Snapshots/simulator-segment_fill_border.png",
                "fake simulator image bytes\n",
            )
            analysis_ref = self.write_ref(
                root,
                "ios/Reports/Snapshots/simulator-segment_fill_border-analysis.json",
                json.dumps({"status": "pass"}),
            )
            payload["scenarios"]["segment_fill_border"]["screenshot_ref"] = screenshot_ref
            payload["scenarios"]["segment_fill_border"]["screenshot_sha256"] = self.sha256_ref(root, screenshot_ref)
            payload["scenarios"]["segment_fill_border"]["analysis_ref"] = analysis_ref
            payload["scenarios"]["segment_fill_border"]["analysis_sha256"] = self.sha256_ref(root, analysis_ref)
            evidence_path.write_text(json.dumps(payload), encoding="utf-8")

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertTrue(
            any("segment_fill_border" in item and "simulator evidence" in item for item in payload["missing"])
        )

    def test_missing_termination_status_blocks_visual_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            evidence_path = self.write_complete_evidence(root, git_sha)
            payload = json.loads(evidence_path.read_text(encoding="utf-8"))
            payload["termination_status_ref"] = "missing-termination.txt"
            payload["termination_status_sha256"] = ""
            evidence_path.write_text(json.dumps(payload), encoding="utf-8")

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertTrue(any("termination_status_ref" in item for item in payload["missing"]))

    def test_dirty_visual_proof_relevant_runtime_change_blocks_current_sha(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            self.write_complete_evidence(root, git_sha)
            runtime_path = root / "ios/Taption/UI/Release/TimelineViewportCanvas.swift"
            runtime_path.parent.mkdir(parents=True, exist_ok=True)
            runtime_path.write_text("dirty runtime visual path\n", encoding="utf-8")

            result = self.run_script(root, "--require-pass")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertIn(
            "ios/Taption/UI/Release/TimelineViewportCanvas.swift",
            payload["dirty_visual_proof_relevant_changes"],
        )
        self.assertTrue(any("visual proof-relevant dirty files exist" in item for item in payload["missing"]))


if __name__ == "__main__":
    unittest.main(verbosity=2)
