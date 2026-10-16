#!/usr/bin/env python3
from __future__ import annotations

import copy
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest


IOS_ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = IOS_ROOT / "Scripts" / "build_taption_cut_analysis_runtime_xcframework.sh"
RUNTIME_MANIFEST = IOS_ROOT / "Scripts" / "fixtures" / "TaptionCutAnalysisRuntime.Package.swift"
BINARY_CONSUMER = (
    IOS_ROOT
    / "Packages/TaptionCutAnalysisKit/Tests/TaptionCutAnalysisKitBinaryConsumer/"
    "TaptionCutAnalysisKitBinaryConsumer.swift"
)


class CutAnalysisV13XCFrameworkSealScriptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = SCRIPT.read_text(encoding="utf-8")
        cls.manifest = RUNTIME_MANIFEST.read_text(encoding="utf-8")

    def run_evidence_validator(self, accuracy: dict, timing: dict) -> subprocess.CompletedProcess[str]:
        function_source = self.source.split("validate_evidence() {", 1)[1]
        validator = function_source.split("<<'PY'\n", 1)[1].split("\nPY\n", 1)[0]
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = pathlib.Path(temporary_directory)
            accuracy_path = root / "accuracy.json"
            timing_path = root / "timing.json"
            accuracy_path.write_text(json.dumps(accuracy), encoding="utf-8")
            timing_path.write_text(json.dumps(timing), encoding="utf-8")
            return subprocess.run(
                [
                    sys.executable,
                    "-c",
                    validator,
                    str(accuracy_path),
                    str(timing_path),
                    "a" * 64,
                    "b" * 64,
                    "c" * 64,
                    "c" * 64,
                ],
                capture_output=True,
                text=True,
            )

    @staticmethod
    def valid_evidence() -> tuple[dict, dict]:
        def levels(repetitions: int) -> list[dict]:
            payload = []
            for level in range(-10, 11):
                count = 3 * (level + 11)
                frames = list(range(count))
                payload.append(
                    {
                        "level": level,
                        "expected": count,
                        "detected": count,
                        "matched": count,
                        "missed": 0,
                        "extra": 0,
                        "max_abs_error_frames": 0,
                        "run_count": repetitions,
                        "detection_consistent_across_runs": True,
                        "accuracy_pass": True,
                        "expected_frames": frames,
                        "detected_frames": frames,
                        "p50_analysis_seconds": level + 11,
                        "p50_total_seconds": level + 12,
                    }
                )
            return payload

        def inputs(ground_truth: str, video_sha: str) -> dict:
            return {
                "ground_truth_schema": ground_truth,
                "results_schema": "taption_cut_analysis_results_v1",
                "video": {"sha256": video_sha},
                "provenance": {
                    "source_video_sha256": video_sha,
                    "package_source_sha256": "a" * 64,
                    "profile_origin": "bundled",
                    "profile_sha256": "b" * 64,
                    "build_configuration": "release",
                    "executable_sha256": "e" * 64,
                },
            }

        monotonic_steps = [
            {"from_level": level, "to_level": level + 1, "pass": True}
            for level in range(-10, 10)
        ]
        accuracy = {
            "schema": "taption_cut_analysis_level_ladder_evaluation_v1",
            "inputs": inputs("taption_controlled_4k_flow_ladder_v3", "c" * 64),
            "settings": {
                "evaluation_mode": "exploratory",
                "boundary_tolerance_frames": 0,
                "timing_relative_tolerance": 0.05,
                "timing_absolute_tolerance_seconds": 0.005,
                "minimum_timing_repetitions": 1,
                "timing_basis": "analysis_seconds",
            },
            "summary": {
                "accuracy_pass": True,
                "detection_monotonic_pass": True,
                "plus_ten_63_of_63_extra_zero_pass": True,
            },
            "levels": levels(1),
            "detection_monotonic_steps": monotonic_steps,
        }
        timing_summary_keys = (
            "accuracy_pass",
            "detection_monotonic_pass",
            "plus_ten_63_of_63_extra_zero_pass",
            "timing_pass",
            "minus_ten_fastest_with_tolerance",
            "plus_ten_slowest_with_tolerance",
            "timing_minimum_repetitions_pass",
            "cold_timing_evidence_pass",
            "timing_linearity_pass",
            "endpoint_runtime_ratio_pass",
            "quality_pass",
            "seal_pass",
            "overall_pass",
        )
        timing = {
            "schema": "taption_cut_analysis_level_ladder_evaluation_v1",
            "status": "passed",
            "inputs": inputs("taption_controlled_4k_flow_ladder_v3", "c" * 64),
            "settings": {
                "evaluation_mode": "canonical_seal",
                "boundary_tolerance_frames": 0,
                "timing_relative_tolerance": 0.05,
                "timing_absolute_tolerance_seconds": 0.005,
                "minimum_timing_repetitions": 7,
                "minimum_timing_r_squared": 0.9,
                "minimum_endpoint_runtime_ratio": 1.2,
                "timing_basis": "total_seconds",
            },
            "summary": {**{key: True for key in timing_summary_keys}, "endpoint_runtime_ratio": 1.2},
            "timing_linearity_diagnostic": {"r_squared": 0.9},
            "levels": levels(7),
            "timing_steps": monotonic_steps,
            "detection_monotonic_steps": monotonic_steps,
        }
        return accuracy, timing

    def test_shell_syntax_is_valid(self) -> None:
        subprocess.run(["bash", "-n", str(SCRIPT)], check=True)

    def test_candidate_rejects_shipping_versions_and_output_override(self) -> None:
        for arguments in [
            ["--candidate-version", "1.3.3"],
            ["--candidate-version", "../1.3.4"],
            ["--candidate-version", "1.3.04"],
            ["--candidate-version", "1.3.4", "--output", str(IOS_ROOT)],
        ]:
            with self.subTest(arguments=arguments):
                result = subprocess.run(
                    ["bash", str(SCRIPT), *arguments],
                    capture_output=True, text=True, timeout=10,
                )
                self.assertEqual(result.returncode, 2, result.stderr)

    def test_v14_candidate_requires_reference_gate_with_negative_control(self) -> None:
        for arguments in [["--candidate-version", "1.5.0"], ["--candidate-version", "1.4.01"]]:
            with self.subTest(arguments=arguments):
                result = subprocess.run(
                    ["bash", str(SCRIPT), *arguments],
                    capture_output=True, text=True, timeout=10,
                )
                self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn('if [[ "$CONTRACT_VERSION" == 1.4.* ]]; then', self.source)
        self.assertIn("taption_cut_analysis_reference_gate_v2", self.source)
        self.assertNotIn("taption_cut_analysis_reference_gate_v1", self.source)
        self.assertIn("work_monotonic_all_levels_wall_time_product_pairs_v2", self.source)
        self.assertIn('candidate.get("work_monotonic_pass") is True', self.source)
        self.assertIn('candidate.get("product_wall_time_pass") is True', self.source)
        self.assertIn('gate.get("negative_control_rejected") is True', self.source)
        self.assertIn("LADDER_V14_VIDEO_SHA256=", self.source)
        self.assertIn("REFERENCE_V134_PACKAGE_SHA256=", self.source)

    def test_candidate_keeps_source_tag_and_seal_gates(self) -> None:
        self.assertIn('CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"', self.source)
        self.assertIn('Candidates/$CONTRACT_VERSION', self.source)
        self.assertIn(
            "collect_source_paths\nrequire_source_tag\nverify_frozen_source\ncompute_hashes\nvalidate_evidence",
            self.source,
        )

    def test_help_is_read_only(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            output = pathlib.Path(temporary_directory) / "runtime"
            completed = subprocess.run(
                [str(SCRIPT), "--output", str(output), "--help"],
                check=True,
                capture_output=True,
                text=True,
            )
            self.assertIn("--verify-existing", completed.stdout)
            self.assertIn("v1.2-linked client", completed.stdout)
            self.assertFalse(output.exists())

    def test_v13_uses_a_distinct_annotated_source_tag(self) -> None:
        self.assertIn('CONTRACT_VERSION="1.3.3"', self.source)
        self.assertIn('CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"', self.source)
        self.assertIn('cat-file -t "refs/tags/$CONTRACT_TAG"', self.source)
        self.assertIn('[[ "$tag_type" == "tag" ]]', self.source)

    def test_v12_runtime_is_only_the_historical_compatibility_baseline(self) -> None:
        self.assertIn('COMPATIBILITY_VERSION="1.0.0"', self.source)
        self.assertIn('BASELINE_RUNTIME_ROOT_RELATIVE="ios/Packages/TaptionCutAnalysisRuntime"', self.source)
        self.assertIn('BASELINE_CONTRACT_TAG="cut-analysis-v1.2.0"', self.source)
        self.assertIn('BASELINE_TAG_OBJECT="d237a47edffe5b6220778c5bfaa0daef5a4c16c3"', self.source)
        self.assertIn('BASELINE_SOURCE_REVISION="dabadc0b646f43ce22330ae1e43be84125176260"', self.source)
        self.assertIn("v1.2 manifest hash mismatch", self.source)
        self.assertIn("v1.2 metadata hash mismatch", self.source)
        self.assertIn("v1.2 binary lock hash mismatch", self.source)
        self.assertIn('shasum -a 256 -c "$(basename "$BASELINE_BINARY_LOCK_RELATIVE")"', self.source)
        self.assertIn('OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime"', self.source)
        self.assertIn("git -C \"$REPOSITORY_ROOT\" archive", self.source)
        self.assertIn('[[ -z "$BASELINE_DIRECTORY" ]] || return 0', self.source)

    def test_manifest_exports_the_existing_public_module_name(self) -> None:
        self.assertIn('name: "TaptionCutAnalysisRuntime"', self.manifest)
        self.assertIn('.library(name: "TaptionCutAnalysisKit"', self.manifest)
        self.assertIn('path: "TaptionCutAnalysisKit.xcframework"', self.manifest)
        self.assertIn("RUNTIME_MANIFEST_TEMPLATE_RELATIVE", self.source)
        self.assertIn('SCRATCH_MANIFEST="$STAGED_PACKAGE/Package.swift"', self.source)
        self.assertIn('cmp -s "$REPOSITORY_ROOT/$RUNTIME_MANIFEST_TEMPLATE_RELATIVE"', self.source)

    def test_manifest_is_accepted_by_swift_package(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            package_root = pathlib.Path(temporary_directory)
            shutil.copy2(RUNTIME_MANIFEST, package_root / "Package.swift")
            (package_root / "TaptionCutAnalysisKit.xcframework").mkdir()
            completed = subprocess.run(
                ["swift", "package", "--package-path", str(package_root), "dump-package"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)

    def test_source_profile_policy_and_binary_locks_are_recorded(self) -> None:
        self.assertIn("$MODULE_NAME.sources.sha256", self.source)
        self.assertIn("$MODULE_NAME.profile.sha256", self.source)
        self.assertIn("$MODULE_NAME.distribution.sha256", self.source)
        self.assertIn("$MODULE_NAME.binary.sha256", self.source)
        self.assertIn("DistributionPolicySHA256", self.source)

    def test_build_requires_accuracy_and_cold_timing_evidence(self) -> None:
        self.assertIn("--accuracy-evidence", self.source)
        self.assertIn("--timing-evidence", self.source)
        self.assertIn("plus_ten_63_of_63_extra_zero_pass", self.source)
        self.assertIn("cold_timing_evidence_pass", self.source)
        self.assertIn("PackageProvenanceSHA256", self.source)
        self.assertIn('"taption_controlled_4k_flow_ladder_v3"', self.source)
        self.assertIn('TIMING_VIDEO_SHA256="$ACCURACY_VIDEO_SHA256"', self.source)
        self.assertIn('"canonical_seal"', self.source)
        self.assertIn('timing_settings.get("minimum_timing_repetitions") == 7', self.source)
        self.assertIn('timing_settings.get("timing_basis") == "total_seconds"', self.source)
        self.assertIn('sum(entry["run_count"] for entry in timing["levels"]) == 147', self.source)
        self.assertIn("Evidence executable hashes differ", self.source)
        self.assertIn("profile hash mismatch", self.source)
        self.assertIn(
            'EVIDENCE_PROFILE_SHA256="f4df344a06f0c76c0f9601957290656f56325bddc67b7958d30bac4fa6a37d8c"',
            self.source,
        )
        self.assertIn('"$EVIDENCE_PROFILE_SHA256"', self.source)

    def test_evidence_validator_accepts_only_the_split_seal_contract(self) -> None:
        accuracy, timing = self.valid_evidence()
        completed = self.run_evidence_validator(accuracy, timing)
        self.assertEqual(completed.returncode, 0, completed.stderr)

        mutations = {
            "timing basis": lambda value: value[1]["settings"].__setitem__("timing_basis", "analysis_seconds"),
            "timing repetitions": lambda value: value[1]["levels"][0].__setitem__("run_count", 6),
            "executable identity": lambda value: value[1]["inputs"]["provenance"].__setitem__("executable_sha256", "f" * 64),
            "accuracy video": lambda value: value[0]["inputs"]["video"].__setitem__("sha256", "0" * 64),
        }
        for label, mutate in mutations.items():
            with self.subTest(label=label):
                invalid = copy.deepcopy((accuracy, timing))
                mutate(invalid)
                rejected = self.run_evidence_validator(*invalid)
                self.assertNotEqual(rejected.returncode, 0)

    def test_source_tag_freezes_distribution_policy(self) -> None:
        self.assertIn('"${POLICY_PATHS[@]}"', self.source)
        self.assertIn('verify_source_file_at_tag "$relative_path"', self.source)
        for relative_path in (
            "RUNTIME_MANIFEST_TEMPLATE_RELATIVE",
            "API_CONTRACT_RELATIVE",
            "BUILD_SCRIPT_RELATIVE",
            "BINARY_CONSUMER_RELATIVE",
        ):
            self.assertIn(relative_path, self.source)

    def test_all_slices_enable_library_evolution_and_binary_consumer_checks(self) -> None:
        self.assertIn("-enable-library-evolution", self.source)
        self.assertIn("arm64-apple-ios18.0", self.source)
        self.assertIn("arm64-apple-ios18.0-simulator", self.source)
        self.assertIn("arm64-apple-macos15.0", self.source)
        self.assertGreaterEqual(self.source.count("verify_binary_consumer"), 4)

    def test_binary_builds_are_checkout_path_independent(self) -> None:
        self.assertIn('-debug-prefix-map "$REPOSITORY_ROOT=."', self.source)
        self.assertIn('-file-prefix-map "$REPOSITORY_ROOT=."', self.source)
        self.assertIn('payload.replace(source_prefix, "taption-source-root/")', self.source)

    def test_binary_consumer_compiles_the_shipping_tuning_spi(self) -> None:
        consumer = BINARY_CONSUMER.read_text(encoding="utf-8")
        self.assertIn("@_spi(Tuning) import TaptionCutAnalysisKit", consumer)
        self.assertIn("transitionDiagnostics(", consumer)

    def test_public_interface_and_runtime_substitution_are_required(self) -> None:
        self.assertIn("verify_public_interface_compatibility", self.source)
        self.assertIn("public_signatures", self.source)
        self.assertIn("spi_group_names", self.source)
        self.assertIn("verify_macos_abi_substitution", self.source)
        self.assertIn("DYLD_FRAMEWORK_PATH", self.source)
        self.assertIn("CutAnalysisResult(", self.source)
        self.assertIn("TaptionCutAnalyzer(resourcePolicy:", self.source)
        self.assertIn("let decoded = try JSONDecoder().decode(CutAnalysisResult.self", self.source)
        self.assertIn("precondition(decoded == result)", self.source)
        self.assertIn("TAPTION_CUT_ANALYSIS_ABI_OK", self.source)

    def test_macho_versions_are_explicit(self) -> None:
        self.assertIn("-current_version", self.source)
        self.assertIn("-compatibility_version", self.source)
        self.assertIn('current version $CONTRACT_VERSION', self.source)
        self.assertIn('compatibility version $COMPATIBILITY_VERSION', self.source)

    def test_publication_refuses_existing_artifacts(self) -> None:
        self.assertGreaterEqual(self.source.count("Refusing to overwrite"), 2)
        self.assertIn("pathlib.Path(sys.argv[1]).resolve()", self.source)
        self.assertIn('[[ ! -e "$OUTPUT_DIRECTORY" ]]', self.source)
        self.assertIn('STAGED_PACKAGE="$SCRATCH_DIRECTORY/package"', self.source)
        self.assertIn("os.rename(source, destination)", self.source)
        self.assertNotIn('mv "$SCRATCH_ARTIFACT" "$ARTIFACT_PATH"', self.source)
        self.assertIn(".taption-cut-analysis-publish-token", self.source)
        self.assertIn('[[ "$(<"$PUBLISH_MARKER")" == "$PUBLISH_TOKEN" ]]', self.source)
        self.assertIn("PUBLISH_STARTED=1", self.source)
        self.assertIn("PUBLISH_SUCCEEDED=1", self.source)
        self.assertIn('rm -rf "$OUTPUT_DIRECTORY"', self.source)

    def test_verification_and_failure_cleanup_share_the_build_lock(self) -> None:
        verify_branch = self.source.split("if (( VERIFY_EXISTING )); then", 1)[1].split(
            "\nfi\n\ncollect_source_paths", 1
        )[0]
        self.assertIn("taption_build_lock_acquire", verify_branch)
        self.assertIn("taption_build_lock_release", verify_branch)
        self.assertLess(
            verify_branch.index("taption_build_lock_acquire"),
            verify_branch.index("trap cleanup_verification_directories EXIT"),
        )
        build_branch = self.source.split('mkdir -p "$OUTPUT_PARENT"', 1)[1].split(
            '[[ ! -e "$OUTPUT_DIRECTORY" ]]', 1
        )[0]
        self.assertLess(
            build_branch.index("taption_build_lock_acquire"),
            build_branch.index("trap cleanup EXIT"),
        )
        self.assertLess(
            build_branch.index("trap cleanup EXIT"),
            build_branch.index("prepare_baseline_artifact"),
        )
        self.assertGreaterEqual(self.source.count("trap cleanup EXIT"), 2)
        self.assertIn("cleanup_verification_directories", self.source)
        self.assertIn('API_TEMPORARY_DIRECTORY="$(mktemp -d', self.source)
        self.assertIn('ABI_TEMPORARY_DIRECTORY="$(mktemp -d', self.source)


if __name__ == "__main__":
    unittest.main()
