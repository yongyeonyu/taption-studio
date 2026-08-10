#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import importlib.util
import io
import pathlib
import sys
import tempfile
import unittest
from contextlib import redirect_stderr


SCRIPT = pathlib.Path(__file__).with_name(
    "verify_taption_cut_analysis_runtime_v1_1_seal.py"
)
SPEC = importlib.util.spec_from_file_location("cut_analysis_v11_seal", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
MODULE = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


class CutAnalysisV11PostSealVerifierTests(unittest.TestCase):
    def common_evidence(
        self,
        *,
        ground_truth_schema: str,
        video_sha256: str,
    ) -> dict[str, object]:
        return {
            "schema": MODULE.EVIDENCE_SCHEMA,
            "inputs": {
                "ground_truth_schema": ground_truth_schema,
                "results_schema": MODULE.RESULTS_SCHEMA,
                "provenance": {
                    "package_source_sha256": MODULE.PACKAGE_PROVENANCE_SHA256,
                    "profile_sha256": MODULE.PROFILE_SHA256,
                    "executable_sha256": MODULE.EXECUTABLE_SHA256,
                    "source_video_sha256": video_sha256,
                },
                "video": {"sha256": video_sha256},
            },
            "summary": {},
            "settings": {},
            "levels": [{"level": level} for level in range(-10, 11)],
        }

    def accuracy_evidence(self) -> dict[str, object]:
        payload = self.common_evidence(
            ground_truth_schema="taption_controlled_4k_flow_ladder_v3",
            video_sha256="4864f005bc899643662502703e6cd195c8e3c1411685d63149ef9444f03fc820",
        )
        payload["settings"] = {
            "evaluation_mode": "exploratory",
            "boundary_tolerance_frames": 0,
            "timing_relative_tolerance": 0.05,
            "timing_absolute_tolerance_seconds": 0.005,
            "minimum_timing_repetitions": 1,
            "minimum_timing_r_squared": 0.9,
            "minimum_endpoint_runtime_ratio": 1.2,
            "timing_basis": "analysis_seconds",
        }
        payload["summary"] = {
            "accuracy_pass": True,
            "detection_monotonic_pass": True,
            "plus_ten_63_of_63_extra_zero_pass": True,
        }
        levels = payload["levels"]
        assert isinstance(levels, list)
        for index, level in enumerate(levels):
            assert isinstance(level, dict)
            expected = (index + 1) * 3
            level.update(
                expected=expected,
                detected=expected,
                matched=expected,
                missed=0,
                extra=0,
                run_count=1,
                accuracy_pass=True,
            )
        payload["detection_monotonic_steps"] = [
            {"from_level": level, "to_level": level + 1, "pass": True}
            for level in range(-10, 10)
        ]
        return payload

    def timing_evidence(self) -> dict[str, object]:
        payload = self.common_evidence(
            ground_truth_schema="taption_cut_analysis_level_ladder_v1",
            video_sha256="409cacef1f4ef5f21890edef95e9e27533b76615a8b6328f6dee3d7a212320e1",
        )
        payload["settings"] = {
            "evaluation_mode": "canonical_seal",
            "boundary_tolerance_frames": 0,
            "timing_relative_tolerance": 0.05,
            "timing_absolute_tolerance_seconds": 0.005,
            "minimum_timing_repetitions": 7,
            "minimum_timing_r_squared": 0.9,
            "minimum_endpoint_runtime_ratio": 1.2,
            "timing_basis": "total_seconds",
        }
        payload["summary"] = {
            "timing_pass": True,
            "minus_ten_fastest_with_tolerance": True,
            "plus_ten_slowest_with_tolerance": True,
            "timing_minimum_repetitions_pass": True,
            "cold_timing_evidence_pass": True,
            "timing_linearity_pass": True,
            "endpoint_runtime_ratio_pass": True,
            "endpoint_runtime_ratio": 10.054162054903683,
        }
        payload["timing_linearity_diagnostic"] = {
            "r_squared": 0.9847538705242113,
        }
        levels = payload["levels"]
        assert isinstance(levels, list)
        for level in levels:
            assert isinstance(level, dict)
            level.update(run_count=7, detection_consistent_across_runs=True)
        payload["timing_steps"] = [
            {"from_level": level, "to_level": level + 1, "pass": True}
            for level in range(-10, 10)
        ]
        return payload

    def write_fixture(self, root: pathlib.Path) -> tuple[pathlib.Path, pathlib.Path]:
        artifact = root / MODULE.ARTIFACT_NAME
        artifact.mkdir()
        payload = artifact / "payload"
        payload.write_bytes(b"sealed")
        digest = hashlib.sha256(payload.read_bytes()).hexdigest()
        lock = root / f"{MODULE.MODULE_NAME}.binary.sha256"
        lock.write_text(
            f"{digest}  {MODULE.ARTIFACT_NAME}/payload\n",
            encoding="utf-8",
        )
        return artifact, lock

    def test_current_v10_and_v11_seals_match_without_rebuilding(self) -> None:
        MODULE.verify_runtime(MODULE.V1_0_SEAL)
        MODULE.verify_runtime(MODULE.V1_1_SEAL)

    def test_binary_lock_accepts_the_exact_regular_file_set(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = pathlib.Path(temporary_directory)
            _, lock = self.write_fixture(root)
            MODULE.verify_binary_lock(root, lock)

    def test_binary_lock_rejects_an_unlocked_file(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = pathlib.Path(temporary_directory)
            artifact, lock = self.write_fixture(root)
            (artifact / "injected").write_bytes(b"not sealed")
            with self.assertRaises(MODULE.SealVerificationError):
                MODULE.verify_binary_lock(root, lock)

    def test_binary_lock_rejects_a_symlink(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = pathlib.Path(temporary_directory)
            artifact, lock = self.write_fixture(root)
            (artifact / "link").symlink_to(artifact / "payload")
            with self.assertRaises(MODULE.SealVerificationError):
                MODULE.verify_binary_lock(root, lock)

    def test_tag_object_and_source_revision_are_pinned(self) -> None:
        self.assertEqual(
            MODULE.V1_0_SEAL.tag_object,
            "ba290d91ec5b70423fcae28539010163c4560f5d",
        )
        self.assertEqual(
            MODULE.V1_1_SEAL.tag_object,
            "ee43f56a29e3bf17c9e159f0d9b657f3a923c030",
        )
        self.assertEqual(
            MODULE.V1_1_SEAL.source_revision,
            "bc0edb18ba9aeb3d764b5bb49bc4d3687dd14398",
        )

    def test_runtime_root_symlink_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            base = pathlib.Path(temporary_directory)
            real_runtime = base / "real-runtime"
            real_runtime.mkdir()
            linked_runtime = base / "linked-runtime"
            linked_runtime.symlink_to(real_runtime, target_is_directory=True)
            with self.assertRaises(MODULE.SealVerificationError):
                MODULE.require_directory_chain(linked_runtime, base=base)

    def test_accuracy_evidence_requires_the_canonical_63_boundary_ladder(self) -> None:
        payload = self.accuracy_evidence()
        MODULE.verify_accuracy_evidence(payload)
        levels = payload["levels"]
        assert isinstance(levels, list) and isinstance(levels[-1], dict)
        levels[-1]["extra"] = 1
        with self.assertRaises(MODULE.SealVerificationError):
            MODULE.verify_accuracy_evidence(payload)

    def test_timing_evidence_requires_147_cold_runs_and_sealed_metrics(self) -> None:
        payload = self.timing_evidence()
        MODULE.verify_timing_evidence(payload)
        levels = payload["levels"]
        assert isinstance(levels, list) and isinstance(levels[0], dict)
        levels[0]["run_count"] = 6
        with self.assertRaises(MODULE.SealVerificationError):
            MODULE.verify_timing_evidence(payload)

    def test_public_cli_cannot_skip_the_builder(self) -> None:
        with redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit):
                MODULE.parse_args(
                    [
                        "--accuracy-evidence",
                        "accuracy.json",
                        "--timing-evidence",
                        "timing.json",
                        "--skip-builder",
                    ]
                )


if __name__ == "__main__":
    unittest.main()
