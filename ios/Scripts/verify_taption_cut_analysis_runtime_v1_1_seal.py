#!/usr/bin/env python3
"""Verify the immutable cut-analysis v1.0 baseline and v1.1 post-seal chain."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import pathlib
import plistlib
import re
import subprocess
import sys
from collections.abc import Callable
from dataclasses import dataclass


IOS_ROOT = pathlib.Path(__file__).resolve().parents[1]
REPOSITORY_ROOT = IOS_ROOT.parent
MODULE_NAME = "TaptionCutAnalysisKit"
ARTIFACT_NAME = f"{MODULE_NAME}.xcframework"
SHA256_PATTERN = re.compile(r"^[0-9a-f]{64}$")
EVIDENCE_SCHEMA = "taption_cut_analysis_level_ladder_evaluation_v1"
RESULTS_SCHEMA = "taption_cut_analysis_results_v1"
PACKAGE_PROVENANCE_SHA256 = "d870db8519e6359731091d55ad73ccc88fae909c2bf80ecdd0c818406d15b15b"
PROFILE_SHA256 = "f4df344a06f0c76c0f9601957290656f56325bddc67b7958d30bac4fa6a37d8c"
EXECUTABLE_SHA256 = "52e13bf942a5dcfa493f291a820ef6d4746807fa426c96bf32dc3994f220731b"
ACCURACY_EVIDENCE_SHA256 = "8dc00c471677bb599c99d351078006e9393a8917d52e11e39f56e51df17e9382"
TIMING_EVIDENCE_SHA256 = "579589ad069101b6e12876340b271ceac8e9df80820a48d6306ed2d08fb59cc0"


class SealVerificationError(RuntimeError):
    pass


@dataclass(frozen=True)
class RuntimeSeal:
    relative_root: str
    contract_version: str
    contract_tag: str
    tag_object: str
    source_revision: str
    manifest_sha256: str
    metadata_sha256: str
    binary_lock_sha256: str
    metadata_values: dict[str, str]


V1_0_SEAL = RuntimeSeal(
    relative_root="ios/Packages/TaptionCutAnalysisRuntime",
    contract_version="1.0.0",
    contract_tag="cut-analysis-v1.0.0",
    tag_object="ba290d91ec5b70423fcae28539010163c4560f5d",
    source_revision="b23d7328e3c16b5e5d15829eec69a41f28d5a4e4",
    manifest_sha256="ba0539bb726cb437f066cba14bd863908afee31ba15d3cd0ca2b57b5949528e4",
    metadata_sha256="77b2b23b9edbf2cb6d6169813d082835699e12af3a970ee4b6afe730142dbb2a",
    binary_lock_sha256="3d481f402376f93d43b737e92fd4f27d99465ebf04b01b741fc2ec6c5ee3134c",
    metadata_values={},
)

V1_1_SEAL = RuntimeSeal(
    relative_root="ios/Packages/TaptionCutAnalysisRuntimeV1_1",
    contract_version="1.1.0",
    contract_tag="cut-analysis-v1.1.0",
    tag_object="ee43f56a29e3bf17c9e159f0d9b657f3a923c030",
    source_revision="bc0edb18ba9aeb3d764b5bb49bc4d3687dd14398",
    manifest_sha256="a3f42a755e95f482d1848617b9979ff2b1076c3ba16d4c6f1e4c55d5c015706a",
    metadata_sha256="26deae0ad4d908d72918c59ab0f2008feb1d48f25c2ddca5737a2c3afa3f20fe",
    binary_lock_sha256="2d751400bea0d5b7551861cb311cf248318e4fce944d655bb565cbce0869fc5f",
    metadata_values={
        "AccuracyEvidenceSHA256": ACCURACY_EVIDENCE_SHA256,
        "TimingEvidenceSHA256": TIMING_EVIDENCE_SHA256,
        "PackageProvenanceSHA256": PACKAGE_PROVENANCE_SHA256,
        "SourceSetSHA256": "edee182e24c2bbcc628a12451702c98854b7911ba626034613e0e99d50b67b6a",
        "ProfileSHA256": "a795008adaca500d6806f34e442a821e342aba5f8be23d76c292faa6cefdf622",
        "DistributionPolicySHA256": "66feaa7ea3b2f422ca3e798f3bf3cd4cc7d1a4b6b1ea333a68cd7af37346fdae",
    },
)


def sha256_file(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        while chunk := handle.read(1_048_576):
            digest.update(chunk)
    return digest.hexdigest()


def require_file_sha256(path: pathlib.Path, expected: str) -> None:
    if not path.is_file() or path.is_symlink():
        raise SealVerificationError(f"Missing regular sealed file: {path}")
    observed = sha256_file(path)
    if observed != expected:
        raise SealVerificationError(
            f"Sealed file hash mismatch: {path} expected={expected} observed={observed}"
        )


def require_directory_chain(path: pathlib.Path, *, base: pathlib.Path) -> None:
    try:
        relative = path.relative_to(base)
    except ValueError as error:
        raise SealVerificationError(f"Sealed directory escapes repository: {path}") from error
    current = base
    for part in relative.parts:
        current /= part
        if current.is_symlink() or not current.is_dir():
            raise SealVerificationError(f"Sealed directory must not be a symlink: {current}")


def require_mapping(value: object, label: str) -> dict[str, object]:
    if not isinstance(value, dict):
        raise SealVerificationError(f"Evidence mapping is missing: {label}")
    return value


def require_exact(value: object, expected: object, label: str) -> None:
    if type(value) is not type(expected) or value != expected:
        raise SealVerificationError(
            f"Evidence value mismatch: {label} expected={expected!r} observed={value!r}"
        )


def require_true(mapping: dict[str, object], keys: tuple[str, ...], label: str) -> None:
    for key in keys:
        if mapping.get(key) is not True:
            raise SealVerificationError(f"Evidence gate failed: {label}.{key}")


def verify_common_evidence(
    payload: dict[str, object],
    *,
    ground_truth_schema: str,
    video_sha256: str,
) -> tuple[dict[str, object], dict[str, object], list[object]]:
    require_exact(payload.get("schema"), EVIDENCE_SCHEMA, "schema")
    inputs = require_mapping(payload.get("inputs"), "inputs")
    require_exact(inputs.get("ground_truth_schema"), ground_truth_schema, "inputs.ground_truth_schema")
    require_exact(inputs.get("results_schema"), RESULTS_SCHEMA, "inputs.results_schema")
    provenance = require_mapping(inputs.get("provenance"), "inputs.provenance")
    require_exact(
        provenance.get("package_source_sha256"),
        PACKAGE_PROVENANCE_SHA256,
        "inputs.provenance.package_source_sha256",
    )
    require_exact(
        provenance.get("profile_sha256"),
        PROFILE_SHA256,
        "inputs.provenance.profile_sha256",
    )
    require_exact(
        provenance.get("executable_sha256"),
        EXECUTABLE_SHA256,
        "inputs.provenance.executable_sha256",
    )
    require_exact(
        provenance.get("source_video_sha256"),
        video_sha256,
        "inputs.provenance.source_video_sha256",
    )
    video = require_mapping(inputs.get("video"), "inputs.video")
    require_exact(video.get("sha256"), video_sha256, "inputs.video.sha256")
    summary = require_mapping(payload.get("summary"), "summary")
    settings = require_mapping(payload.get("settings"), "settings")
    levels = payload.get("levels")
    if not isinstance(levels, list) or len(levels) != 21:
        raise SealVerificationError("Evidence must contain exactly 21 levels")
    observed_levels = []
    for index, raw_level in enumerate(levels):
        level = require_mapping(raw_level, f"levels[{index}]")
        require_exact(level.get("level"), index - 10, f"levels[{index}].level")
        observed_levels.append(level)
    return summary, settings, observed_levels


def verify_step_gates(payload: dict[str, object], key: str) -> None:
    steps = payload.get(key)
    if not isinstance(steps, list) or len(steps) != 20:
        raise SealVerificationError(f"Evidence must contain exactly 20 {key}")
    for index, raw_step in enumerate(steps):
        step = require_mapping(raw_step, f"{key}[{index}]")
        require_exact(step.get("from_level"), index - 10, f"{key}[{index}].from_level")
        require_exact(step.get("to_level"), index - 9, f"{key}[{index}].to_level")
        if step.get("pass") is not True:
            raise SealVerificationError(f"Evidence step failed: {key}[{index}]")


def verify_accuracy_evidence(payload: dict[str, object]) -> None:
    summary, settings, levels = verify_common_evidence(
        payload,
        ground_truth_schema="taption_controlled_4k_flow_ladder_v3",
        video_sha256="4864f005bc899643662502703e6cd195c8e3c1411685d63149ef9444f03fc820",
    )
    expected_settings: dict[str, object] = {
        "evaluation_mode": "exploratory",
        "boundary_tolerance_frames": 0,
        "timing_relative_tolerance": 0.05,
        "timing_absolute_tolerance_seconds": 0.005,
        "minimum_timing_repetitions": 1,
        "minimum_timing_r_squared": 0.9,
        "minimum_endpoint_runtime_ratio": 1.2,
        "timing_basis": "analysis_seconds",
    }
    for key, expected in expected_settings.items():
        require_exact(settings.get(key), expected, f"settings.{key}")
    require_true(
        summary,
        (
            "accuracy_pass",
            "detection_monotonic_pass",
            "plus_ten_63_of_63_extra_zero_pass",
        ),
        "summary",
    )
    for index, level in enumerate(levels):
        expected_count = (index + 1) * 3
        for key in ("expected", "detected", "matched"):
            require_exact(level.get(key), expected_count, f"levels[{index}].{key}")
        for key in ("missed", "extra"):
            require_exact(level.get(key), 0, f"levels[{index}].{key}")
        require_exact(level.get("run_count"), 1, f"levels[{index}].run_count")
        if level.get("accuracy_pass") is not True:
            raise SealVerificationError(f"Accuracy level failed: {index - 10}")
    verify_step_gates(payload, "detection_monotonic_steps")


def verify_timing_evidence(payload: dict[str, object]) -> None:
    summary, settings, levels = verify_common_evidence(
        payload,
        ground_truth_schema="taption_cut_analysis_level_ladder_v1",
        video_sha256="409cacef1f4ef5f21890edef95e9e27533b76615a8b6328f6dee3d7a212320e1",
    )
    expected_settings: dict[str, object] = {
        "evaluation_mode": "canonical_seal",
        "boundary_tolerance_frames": 0,
        "timing_relative_tolerance": 0.05,
        "timing_absolute_tolerance_seconds": 0.005,
        "minimum_timing_repetitions": 7,
        "minimum_timing_r_squared": 0.9,
        "minimum_endpoint_runtime_ratio": 1.2,
        "timing_basis": "total_seconds",
    }
    for key, expected in expected_settings.items():
        require_exact(settings.get(key), expected, f"settings.{key}")
    require_true(
        summary,
        (
            "timing_pass",
            "minus_ten_fastest_with_tolerance",
            "plus_ten_slowest_with_tolerance",
            "timing_minimum_repetitions_pass",
            "cold_timing_evidence_pass",
            "timing_linearity_pass",
            "endpoint_runtime_ratio_pass",
        ),
        "summary",
    )
    require_exact(
        summary.get("endpoint_runtime_ratio"),
        10.054162054903683,
        "summary.endpoint_runtime_ratio",
    )
    diagnostic = require_mapping(
        payload.get("timing_linearity_diagnostic"), "timing_linearity_diagnostic"
    )
    r_squared = diagnostic.get("r_squared")
    if not isinstance(r_squared, float) or not math.isclose(
        r_squared, 0.9847538705242113, rel_tol=0, abs_tol=1e-15
    ):
        raise SealVerificationError(
            f"Evidence value mismatch: timing_linearity_diagnostic.r_squared={r_squared!r}"
        )
    for index, level in enumerate(levels):
        require_exact(level.get("run_count"), 7, f"levels[{index}].run_count")
        if level.get("detection_consistent_across_runs") is not True:
            raise SealVerificationError(f"Cold timing detections are inconsistent: {index - 10}")
    if sum(int(level["run_count"]) for level in levels) != 147:
        raise SealVerificationError("Cold timing evidence must contain exactly 147 runs")
    verify_step_gates(payload, "timing_steps")


def verify_evidence_file(
    path: pathlib.Path,
    *,
    expected_sha256: str,
    validator: Callable[[dict[str, object]], None],
) -> None:
    require_file_sha256(path, expected_sha256)
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise SealVerificationError(f"Invalid evidence JSON: {path}") from error
    if not isinstance(payload, dict):
        raise SealVerificationError(f"Evidence root must be a mapping: {path}")
    validator(payload)


def git_output(*arguments: str) -> str:
    completed = subprocess.run(
        ["git", "-C", str(REPOSITORY_ROOT), *arguments],
        check=True,
        capture_output=True,
        text=True,
    )
    return completed.stdout.strip()


def verify_tag(seal: RuntimeSeal) -> None:
    tag_reference = f"refs/tags/{seal.contract_tag}"
    tag_type = git_output("cat-file", "-t", tag_reference)
    if tag_type != "tag":
        raise SealVerificationError(f"Source tag is not annotated: {seal.contract_tag}")
    observed_object = git_output("rev-parse", tag_reference)
    observed_source = git_output("rev-parse", f"{tag_reference}^{{commit}}")
    if observed_object != seal.tag_object or observed_source != seal.source_revision:
        raise SealVerificationError(
            f"Source tag identity mismatch: {seal.contract_tag} "
            f"object={observed_object} source={observed_source}"
        )


def parse_binary_lock(lock_path: pathlib.Path) -> dict[str, str]:
    entries: dict[str, str] = {}
    for line_number, raw_line in enumerate(
        lock_path.read_text(encoding="utf-8").splitlines(), start=1
    ):
        parts = raw_line.split()
        if len(parts) != 2 or not SHA256_PATTERN.fullmatch(parts[0]):
            raise SealVerificationError(
                f"Invalid binary lock line {lock_path}:{line_number}"
            )
        relative_text = parts[1]
        relative_path = pathlib.PurePosixPath(relative_text)
        if (
            relative_path.is_absolute()
            or ".." in relative_path.parts
            or relative_path.as_posix() != relative_text
            or not relative_path.parts
            or relative_path.parts[0] != ARTIFACT_NAME
        ):
            raise SealVerificationError(
                f"Unsafe binary lock path {lock_path}:{line_number}: {relative_text}"
            )
        if relative_text in entries:
            raise SealVerificationError(f"Duplicate binary lock path: {relative_text}")
        entries[relative_text] = parts[0]
    if not entries:
        raise SealVerificationError(f"Binary lock is empty: {lock_path}")
    return entries


def artifact_regular_files(runtime_root: pathlib.Path) -> dict[str, pathlib.Path]:
    artifact_root = runtime_root / ARTIFACT_NAME
    if not artifact_root.is_dir() or artifact_root.is_symlink():
        raise SealVerificationError(f"Missing regular XCFramework directory: {artifact_root}")

    files: dict[str, pathlib.Path] = {}
    for directory, directory_names, file_names in os.walk(artifact_root, followlinks=False):
        directory_path = pathlib.Path(directory)
        for name in directory_names:
            candidate = directory_path / name
            if candidate.is_symlink():
                raise SealVerificationError(f"Symlink is forbidden in XCFramework: {candidate}")
        for name in file_names:
            candidate = directory_path / name
            if candidate.is_symlink() or not candidate.is_file():
                raise SealVerificationError(
                    f"Non-regular file is forbidden in XCFramework: {candidate}"
                )
            relative = candidate.relative_to(runtime_root).as_posix()
            files[relative] = candidate
    return files


def verify_binary_lock(runtime_root: pathlib.Path, lock_path: pathlib.Path) -> None:
    locked = parse_binary_lock(lock_path)
    actual = artifact_regular_files(runtime_root)
    if set(locked) != set(actual):
        missing = sorted(set(locked) - set(actual))
        unlocked = sorted(set(actual) - set(locked))
        raise SealVerificationError(
            f"XCFramework file set mismatch: missing={missing} unlocked={unlocked}"
        )
    for relative_path, expected in locked.items():
        observed = sha256_file(actual[relative_path])
        if observed != expected:
            raise SealVerificationError(
                f"XCFramework file hash mismatch: {relative_path} "
                f"expected={expected} observed={observed}"
            )


def verify_runtime(seal: RuntimeSeal) -> None:
    runtime_root = REPOSITORY_ROOT / seal.relative_root
    require_directory_chain(runtime_root, base=REPOSITORY_ROOT)
    manifest = runtime_root / "Package.swift"
    metadata = runtime_root / f"{MODULE_NAME}.lock.plist"
    binary_lock = runtime_root / f"{MODULE_NAME}.binary.sha256"
    require_file_sha256(manifest, seal.manifest_sha256)
    require_file_sha256(metadata, seal.metadata_sha256)
    require_file_sha256(binary_lock, seal.binary_lock_sha256)
    verify_tag(seal)

    with metadata.open("rb") as handle:
        values = plistlib.load(handle)
    expected_values = {
        "ModuleName": MODULE_NAME,
        "ContractVersion": seal.contract_version,
        "ContractTag": seal.contract_tag,
        "SourceRevision": seal.source_revision,
        **seal.metadata_values,
    }
    for key, expected in expected_values.items():
        if values.get(key) != expected:
            raise SealVerificationError(
                f"Runtime metadata mismatch: {seal.relative_root}:{key}"
            )
    verify_binary_lock(runtime_root, binary_lock)


def verify_post_seal(
    *,
    accuracy_evidence: pathlib.Path,
    timing_evidence: pathlib.Path,
    run_builder: bool,
) -> None:
    verify_runtime(V1_0_SEAL)
    verify_runtime(V1_1_SEAL)
    verify_evidence_file(
        accuracy_evidence,
        expected_sha256=ACCURACY_EVIDENCE_SHA256,
        validator=verify_accuracy_evidence,
    )
    verify_evidence_file(
        timing_evidence,
        expected_sha256=TIMING_EVIDENCE_SHA256,
        validator=verify_timing_evidence,
    )
    if run_builder:
        subprocess.run(
            [
                str(IOS_ROOT / "Scripts" / "build_taption_cut_analysis_runtime_v1_1_xcframework.sh"),
                "--verify-existing",
            ],
            cwd=REPOSITORY_ROOT,
            check=True,
        )


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--accuracy-evidence",
        type=pathlib.Path,
        required=True,
        help="Canonical controlled-4K accuracy evaluation JSON.",
    )
    parser.add_argument(
        "--timing-evidence",
        type=pathlib.Path,
        required=True,
        help="Canonical seven-cold-run timing evaluation JSON.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        verify_post_seal(
            accuracy_evidence=args.accuracy_evidence,
            timing_evidence=args.timing_evidence,
            run_builder=True,
        )
    except (OSError, subprocess.CalledProcessError, SealVerificationError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print("TAPTION_CUT_ANALYSIS_V1_1_POST_SEAL_OK")
    print(f"V1_0_TAG_OBJECT={V1_0_SEAL.tag_object}")
    print(f"V1_0_SOURCE_REVISION={V1_0_SEAL.source_revision}")
    print(f"V1_1_TAG_OBJECT={V1_1_SEAL.tag_object}")
    print(f"V1_1_SOURCE_REVISION={V1_1_SEAL.source_revision}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
