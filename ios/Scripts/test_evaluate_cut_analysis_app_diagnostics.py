#!/usr/bin/env python3

from __future__ import annotations

from contextlib import redirect_stderr
import gzip
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock


SCRIPT = Path(__file__).with_name("evaluate_cut_analysis_app_diagnostics.py")
SPEC = importlib.util.spec_from_file_location("evaluate_cut_analysis_app_diagnostics", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def diagnostic(frame: int, value: float = 0) -> dict[str, float | int]:
    return {
        "frame": frame,
        **{field: value for field in MODULE.APP_RECOVERY_FIELDS},
    }


def report(
    transitions: list[dict[str, float | int]],
    level: int | None,
    source_video: Path,
    package_root: Path,
    executable: Path,
    includes_gradual_transitions: bool = True,
) -> dict:
    profile_manifest = json.dumps(
        {
            "schema": MODULE.PROFILE_SCHEMA,
            "levels": [
                {
                    "level": level,
                    "cost_units": index + 1,
                    "enabled_detectors": ["hard"],
                    "hard_threshold": 0.5,
                    "structural_threshold": 1.0,
                    "local_change_threshold": 1.0,
                    "motion_jump_threshold": 1.0,
                    "face_candidate_threshold": 1.0,
                    "gradual_transition_threshold": 1.0,
                    "minimum_distance_frames": 2,
                    "refinement_radius_frames": 1,
                }
                for index, level in enumerate(range(-10, 11))
            ],
        },
        separators=(",", ":"),
        sort_keys=True,
    )
    return {
        "schema": MODULE.SCHEMA,
        "source_video": str(source_video),
        "source_video_sha256": MODULE.sha256(source_video),
        "source_fps": 60.0,
        "total_frames": len(transitions) + 1,
        "prepared_level": level,
        "includes_gradual_transitions": includes_gradual_transitions,
        "package_root": str(package_root),
        "package_source_sha256": MODULE.package_source_sha256(package_root),
        "executable_path": str(executable),
        "executable_sha256": MODULE.sha256(executable),
        "profile_origin": "bundled",
        "profile_manifest": profile_manifest,
        "profile_sha256": hashlib.sha256(profile_manifest.encode("utf-8")).hexdigest(),
        "build_configuration": "release",
        "transitions": transitions,
    }


class AppDiagnosticsEvaluationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary_directory.name)
        self.source_video = self.root / "fixture.mov"
        self.source_video.write_bytes(b"fixture-video")
        self.package_root = self.root / "Package"
        (self.package_root / "Sources" / "Fixture").mkdir(parents=True)
        (self.package_root / "Package.swift").write_text(
            "// fixture\n",
            encoding="utf-8",
        )
        (self.package_root / "Sources" / "Fixture" / "Fixture.swift").write_text(
            "struct Fixture {}\n",
            encoding="utf-8",
        )
        self.executable = self.root / "TaptionCutLab"
        self.executable.write_bytes(b"fixture-executable")

    def tearDown(self) -> None:
        self.temporary_directory.cleanup()

    def write(self, name: str, payload: dict) -> Path:
        path = self.root / name
        path.write_text(json.dumps(payload), encoding="utf-8")
        return path

    def report(
        self,
        transitions: list[dict[str, float | int]],
        level: int | None,
        includes_gradual_transitions: bool = True,
    ) -> dict:
        return report(
            transitions,
            level,
            self.source_video,
            self.package_root,
            self.executable,
            includes_gradual_transitions,
        )

    def test_exact_app_fields_pass(self) -> None:
        baseline = self.write(
            "baseline.json", self.report([diagnostic(1), diagnostic(2)], None)
        )
        candidate = self.write(
            "candidate.json", self.report([diagnostic(1), diagnostic(2)], 0)
        )

        evaluation = MODULE.evaluate(baseline, [candidate], "level-qualified")

        self.assertEqual(evaluation["status"], "passed")
        self.assertEqual(evaluation["baseline_sha256"], MODULE.sha256(baseline))
        self.assertEqual(
            evaluation["candidates"][0]["candidate_sha256"],
            MODULE.sha256(candidate),
        )
        self.assertEqual(evaluation["candidates"][0]["mismatched_field_count"], 0)

    def test_snake_case_recovery_field_difference_fails(self) -> None:
        baseline_row = diagnostic(1)
        candidate_row = diagnostic(1)
        candidate_row["edge_flow_support"] = 0.5
        baseline = self.write("baseline.json", self.report([baseline_row], None))
        candidate = self.write("candidate.json", self.report([candidate_row], -10))

        row = MODULE.evaluate(baseline, [candidate], "level-qualified")["candidates"][0]

        self.assertEqual(row["status"], "failed")
        self.assertEqual(row["mismatched_transition_count"], 1)
        self.assertEqual(row["mismatches_by_field"]["edge_flow_support"], 1)
        self.assertEqual(row["first_mismatch_frames"], [1])

    def test_identity_mismatch_fails(self) -> None:
        baseline = self.write(
            "baseline.json", self.report([diagnostic(1), diagnostic(2)], None)
        )
        candidate_payload = self.report([diagnostic(1), diagnostic(2)], 2)
        candidate_payload["build_configuration"] = "debug"
        candidate = self.write("candidate.json", candidate_payload)

        row = MODULE.evaluate(baseline, [candidate], "level-qualified")["candidates"][0]

        self.assertEqual(row["identity_mismatches"], ["build_configuration"])
        self.assertEqual(row["frame_index_mismatch_count"], 0)
        self.assertEqual(row["status"], "failed")

    def test_profile_origin_mismatch_fails(self) -> None:
        baseline = self.write("baseline.json", self.report([diagnostic(1)], None))
        candidate_payload = self.report([diagnostic(1)], 0)
        candidate_payload["profile_origin"] = "custom"
        candidate = self.write("candidate.json", candidate_payload)

        row = MODULE.evaluate(baseline, [candidate], "level-qualified")["candidates"][0]

        self.assertEqual(row["identity_mismatches"], ["profile_origin"])
        self.assertEqual(row["status"], "failed")

    def test_full_no_gradual_mode_passes(self) -> None:
        baseline = self.write("baseline.json", self.report([diagnostic(1)], None))
        candidate = self.write(
            "candidate.json",
            self.report([diagnostic(1)], None, includes_gradual_transitions=False),
        )

        evaluation = MODULE.evaluate(baseline, [candidate], "full-no-gradual")

        self.assertEqual(evaluation["status"], "passed")
        self.assertEqual(evaluation["candidate_mode"], "full-no-gradual")

    def test_gzip_diagnostics_preserve_content_identity(self) -> None:
        baseline_payload = self.report([diagnostic(1)], None)
        candidate_payload = self.report([diagnostic(1)], 10)
        baseline = self.root / "baseline.json.gz"
        candidate = self.root / "candidate.json.gz"
        with gzip.GzipFile(
            filename=str(baseline), mode="wb", compresslevel=9, mtime=0
        ) as handle:
            handle.write(json.dumps(baseline_payload).encode("utf-8"))
        with gzip.GzipFile(
            filename=str(candidate), mode="wb", compresslevel=9, mtime=0
        ) as handle:
            handle.write(json.dumps(candidate_payload).encode("utf-8"))

        evaluation = MODULE.evaluate(baseline, [candidate], "level-qualified")

        self.assertEqual(evaluation["status"], "passed")
        self.assertEqual(
            evaluation["baseline_content_sha256"],
            MODULE.diagnostics_content_sha256(baseline),
        )
        self.assertEqual(
            evaluation["candidates"][0]["candidate_content_sha256"],
            MODULE.diagnostics_content_sha256(candidate),
        )

    def test_baseline_mode_is_enforced(self) -> None:
        baseline = self.write("baseline.json", self.report([diagnostic(1)], 0))
        candidate = self.write("candidate.json", self.report([diagnostic(1)], 0))

        with self.assertRaisesRegex(ValueError, "baseline"):
            MODULE.evaluate(baseline, [candidate], "level-qualified")

    def test_candidate_mode_is_enforced(self) -> None:
        baseline = self.write("baseline.json", self.report([diagnostic(1)], None))
        candidate = self.write(
            "candidate.json",
            self.report([diagnostic(1)], None, includes_gradual_transitions=False),
        )

        with self.assertRaisesRegex(ValueError, "level-qualified"):
            MODULE.evaluate(baseline, [candidate], "level-qualified")

    def test_nonfinite_recovery_value_is_rejected(self) -> None:
        row = diagnostic(1)
        row["hard"] = float("nan")
        path = self.write("invalid.json", self.report([row], None))

        with self.assertRaisesRegex(ValueError, "diagnostics JSON"):
            MODULE.load_diagnostics(path)

    def test_huge_numeric_value_is_rejected(self) -> None:
        row = diagnostic(1)
        row["hard"] = 10**1_000
        path = self.write("invalid.json", self.report([row], None))

        with self.assertRaisesRegex(ValueError, "hard"):
            MODULE.load_diagnostics(path)

    def test_malformed_and_nonobject_json_are_rejected(self) -> None:
        malformed = self.root / "malformed.json"
        malformed.write_text("{", encoding="utf-8")
        nonobject = self.root / "nonobject.json"
        nonobject.write_text("[]", encoding="utf-8")

        with self.assertRaisesRegex(ValueError, "diagnostics JSON"):
            MODULE.load_diagnostics(malformed)
        with self.assertRaisesRegex(ValueError, "diagnostics JSON"):
            MODULE.load_diagnostics(nonobject)

    def test_corrupt_gzip_is_reported_as_invalid_input(self) -> None:
        corrupt = self.root / "corrupt.json.gz"
        corrupt.write_bytes(b"\x1f\x8bnot-a-valid-stream")

        with self.assertRaisesRegex(ValueError, "cannot read diagnostics"):
            MODULE.load_diagnostics(corrupt)

        error_output = io.StringIO()
        with redirect_stderr(error_output):
            status = MODULE.main(
                [
                    "--baseline",
                    str(corrupt),
                    "--candidate",
                    str(corrupt),
                    "--candidate-mode",
                    "level-qualified",
                    "--output",
                    str(self.root / "unused.json"),
                ]
            )
        self.assertEqual(status, 2)
        self.assertIn('"status": "invalid"', error_output.getvalue())

    def test_boolean_frame_is_rejected(self) -> None:
        row = diagnostic(1)
        row["frame"] = True
        path = self.write("invalid.json", self.report([row], None))

        with self.assertRaisesRegex(ValueError, "transition 0"):
            MODULE.load_diagnostics(path)

    def test_profile_manifest_structure_is_enforced(self) -> None:
        payload = self.report([diagnostic(1)], None)
        payload["profile_manifest"] = '{"schema":"wrong","levels":[]}'
        payload["profile_sha256"] = hashlib.sha256(
            payload["profile_manifest"].encode("utf-8")
        ).hexdigest()
        path = self.write("invalid.json", payload)

        with self.assertRaisesRegex(ValueError, "profile manifest"):
            MODULE.load_diagnostics(path)

    def test_boolean_profile_level_is_rejected(self) -> None:
        payload = self.report([diagnostic(1)], None)
        manifest = json.loads(payload["profile_manifest"])
        manifest["levels"][0]["level"] = True
        payload["profile_manifest"] = json.dumps(
            manifest,
            separators=(",", ":"),
            sort_keys=True,
        )
        payload["profile_sha256"] = hashlib.sha256(
            payload["profile_manifest"].encode("utf-8")
        ).hexdigest()
        path = self.write("invalid.json", payload)

        with self.assertRaisesRegex(ValueError, "profile manifest"):
            MODULE.load_diagnostics(path)

    def test_profile_manifest_semantics_are_enforced(self) -> None:
        mutations = {
            "missing threshold": lambda levels: levels[0].pop("hard_threshold"),
            "nonlinear cost": lambda levels: levels[3].update(cost_units=99),
            "duplicate detector": lambda levels: levels[2].update(
                enabled_detectors=["hard", "hard"]
            ),
            "out of range threshold": lambda levels: levels[4].update(
                hard_threshold=1.1
            ),
            "increasing distance": lambda levels: levels[5].update(
                minimum_distance_frames=3
            ),
            "increasing threshold": lambda levels: levels[6].update(
                hard_threshold=0.6
            ),
        }
        for label, mutate in mutations.items():
            with self.subTest(label=label):
                payload = self.report([diagnostic(1)], None)
                manifest = json.loads(payload["profile_manifest"])
                mutate(manifest["levels"])
                payload["profile_manifest"] = json.dumps(
                    manifest,
                    separators=(",", ":"),
                    sort_keys=True,
                )
                payload["profile_sha256"] = hashlib.sha256(
                    payload["profile_manifest"].encode("utf-8")
                ).hexdigest()
                path = self.write(f"invalid-{label.replace(' ', '-')}.json", payload)

                with self.assertRaisesRegex(ValueError, "profile"):
                    MODULE.load_diagnostics(path)

    def test_frame_sequence_is_enforced(self) -> None:
        path = self.write(
            "invalid.json",
            self.report([diagnostic(2), diagnostic(1)], None),
        )

        with self.assertRaisesRegex(ValueError, "transition 0"):
            MODULE.load_diagnostics(path)

    def test_actual_source_provenance_is_enforced(self) -> None:
        baseline = self.write("baseline.json", self.report([diagnostic(1)], None))
        candidate = self.write("candidate.json", self.report([diagnostic(1)], 0))
        self.source_video.write_bytes(b"changed-after-diagnostics")

        with self.assertRaisesRegex(ValueError, "source video hash mismatch"):
            MODULE.evaluate(baseline, [candidate], "level-qualified")

    def test_missing_app_field_is_rejected(self) -> None:
        row = diagnostic(1)
        del row["local_change"]
        path = self.write("invalid.json", self.report([row], None))

        with self.assertRaisesRegex(ValueError, "local_change"):
            MODULE.load_diagnostics(path)

    def test_output_is_atomic_and_not_overwritten(self) -> None:
        output = self.root / "reports" / "evaluation.json"
        MODULE.write_report(output, {"status": "passed"})

        self.assertEqual(json.loads(output.read_text()), {"status": "passed"})
        with self.assertRaises(FileExistsError):
            MODULE.write_report(output, {"status": "failed"})

    def test_gzip_output_contains_gzip_json(self) -> None:
        output = self.root / "reports" / "evaluation.json.gz"
        MODULE.write_report(output, {"status": "passed"})

        with gzip.open(output, "rt", encoding="utf-8") as handle:
            self.assertEqual(json.load(handle), {"status": "passed"})

    def test_atomic_publish_does_not_overwrite_racing_writer(self) -> None:
        output = self.root / "reports" / "evaluation.json"
        real_link = MODULE.os.link

        def racing_link(source: Path, destination: Path) -> None:
            Path(destination).write_text("winner\n", encoding="utf-8")
            real_link(source, destination)

        with mock.patch.object(MODULE.os, "link", side_effect=racing_link):
            with self.assertRaises(FileExistsError):
                MODULE.write_report(output, {"status": "lost"})

        self.assertEqual(output.read_text(encoding="utf-8"), "winner\n")

    def test_loaded_hashes_describe_the_parsed_bytes(self) -> None:
        path = self.write("diagnostics.json", self.report([diagnostic(1)], None))
        expected_artifact_sha256 = MODULE.sha256(path)

        loaded = MODULE.load_diagnostics(path)
        path.write_text("{}", encoding="utf-8")

        self.assertEqual(loaded.artifact_sha256, expected_artifact_sha256)
        self.assertEqual(loaded.content_sha256, expected_artifact_sha256)


if __name__ == "__main__":
    unittest.main()
