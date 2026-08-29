#!/usr/bin/env python3
"""Compare app-consumed cut-analysis diagnostics against an all-level baseline."""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import math
import os
from pathlib import Path
import sys
import tempfile
from typing import Any, NamedTuple
import zlib


SCHEMA = "taption_cut_analysis_diagnostics_v2"
REPORT_SCHEMA = "taption_cut_analysis_app_diagnostics_evaluation_v2"
CANDIDATE_MODES = ("level-qualified", "full-no-gradual")
SHA256_FIELDS = (
    "source_video_sha256",
    "package_source_sha256",
    "executable_sha256",
    "profile_sha256",
)
IDENTITY_FIELDS = (
    "source_video_sha256",
    "source_fps",
    "total_frames",
    "package_source_sha256",
    "executable_sha256",
    "profile_sha256",
    "profile_origin",
    "build_configuration",
)
APP_RECOVERY_FIELDS = (
    "hard",
    "structural",
    "local_change",
    "persistent_change",
    "edge_flow_impulse_score",
    "edge_flow_regional_impulse_score",
    "edge_flow_support",
    "edge_flow_regional_support",
    "edge_flow_spatial_tile_coverage",
    "edge_flow_regional_topology_support",
    "edge_flow_regional_topology_turnover",
    "edge_flow_effective_trajectory_impulse_score",
    "edge_flow_trajectory_consensus_score",
    "low_texture_persistent_appearance",
    "low_texture_persistent_area",
)
PROFILE_SCHEMA = "taption_cut_analysis_profile_v1"
PROFILE_DETECTORS = (
    "hard",
    "structural",
    "local_change",
    "motion_jump",
    "face_candidate",
    "gradual_transition",
)
PROFILE_THRESHOLD_FIELDS = (
    "hard_threshold",
    "structural_threshold",
    "local_change_threshold",
    "motion_jump_threshold",
    "face_candidate_threshold",
    "gradual_transition_threshold",
)


class DiagnosticsDocument(NamedTuple):
    path: Path
    payload: dict[str, Any]
    artifact_sha256: str
    content_sha256: str


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        while chunk := handle.read(1_048_576):
            digest.update(chunk)
    return digest.hexdigest()


def _diagnostics_artifact_and_content(path: Path) -> tuple[bytes, bytes]:
    try:
        artifact = path.read_bytes()
        content = gzip.decompress(artifact) if path.suffix == ".gz" else artifact
    except (OSError, EOFError, zlib.error) as error:
        raise ValueError(f"cannot read diagnostics: {path}") from error
    return artifact, content


def diagnostics_bytes(path: Path) -> bytes:
    return _diagnostics_artifact_and_content(path)[1]


def diagnostics_content_sha256(path: Path) -> str:
    return hashlib.sha256(diagnostics_bytes(path)).hexdigest()


def package_source_sha256(package_root: Path) -> str:
    package_file = package_root / "Package.swift"
    sources = package_root / "Sources"
    if (
        not package_root.is_dir()
        or package_root.is_symlink()
        or not package_file.is_file()
        or package_file.is_symlink()
        or not sources.is_dir()
        or sources.is_symlink()
    ):
        raise ValueError(f"invalid package root: {package_root}")
    files = [package_file]
    files.extend(
        path
        for path in sources.rglob("*")
        if path.is_file()
        and not path.is_symlink()
        and path.suffix.lower() in (".swift", ".json")
        and not any(part.startswith(".") for part in path.relative_to(sources).parts)
    )
    files.sort(key=lambda path: path.relative_to(package_root).as_posix())
    digest = hashlib.sha256()
    for path in files:
        digest.update(path.relative_to(package_root).as_posix().encode("utf-8"))
        digest.update(b"\0")
        with path.open("rb") as handle:
            while chunk := handle.read(1_048_576):
                digest.update(chunk)
        digest.update(b"\0")
    return digest.hexdigest()


def _require_sha256(payload: dict[str, Any], field: str, path: Path) -> None:
    value = payload.get(field)
    if (
        not isinstance(value, str)
        or len(value) != 64
        or any(character not in "0123456789abcdef" for character in value)
    ):
        raise ValueError(f"invalid {field}: {path}")


def _require_finite_number(value: Any, label: str, path: Path) -> None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"invalid {label}: {path}")
    try:
        finite = math.isfinite(value)
    except (OverflowError, TypeError, ValueError):
        finite = False
    if not finite:
        raise ValueError(f"invalid {label}: {path}")


def _reject_json_constant(value: str) -> None:
    raise ValueError(f"nonfinite JSON constant: {value}")


def _unique_json_object(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key}")
        result[key] = value
    return result


def _json_object(data: bytes | str, label: str, path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(
            data,
            parse_constant=_reject_json_constant,
            object_pairs_hook=_unique_json_object,
        )
    except (UnicodeDecodeError, json.JSONDecodeError, TypeError, ValueError) as error:
        raise ValueError(f"invalid {label}: {path}") from error
    if not isinstance(payload, dict):
        raise ValueError(f"invalid {label}: {path}")
    return payload


def _profile_manifest(payload: dict[str, Any], path: Path) -> dict[str, Any]:
    manifest = _json_object(payload["profile_manifest"], "profile manifest", path)
    levels = manifest.get("levels")
    if manifest.get("schema") != PROFILE_SCHEMA or not isinstance(levels, list):
        raise ValueError(f"invalid profile manifest: {path}")
    if len(levels) != 21 or any(not isinstance(level, dict) for level in levels):
        raise ValueError(f"invalid profile manifest: {path}")

    previous: dict[str, Any] | None = None
    for index, level in enumerate(levels):
        expected_level = index - 10
        raw_level = level.get("level")
        cost_units = level.get("cost_units")
        minimum_distance = level.get("minimum_distance_frames")
        refinement_radius = level.get("refinement_radius_frames")
        detectors = level.get("enabled_detectors")
        if (
            isinstance(raw_level, bool)
            or not isinstance(raw_level, int)
            or raw_level != expected_level
            or isinstance(cost_units, bool)
            or not isinstance(cost_units, int)
            or cost_units != index + 1
            or isinstance(minimum_distance, bool)
            or not isinstance(minimum_distance, int)
            or minimum_distance < 1
            or isinstance(refinement_radius, bool)
            or not isinstance(refinement_radius, int)
            or refinement_radius < 0
            or not isinstance(detectors, list)
            or any(not isinstance(detector, str) for detector in detectors)
            or any(detector not in PROFILE_DETECTORS for detector in detectors)
            or len(set(detectors)) != len(detectors)
        ):
            raise ValueError(f"invalid profile manifest: {path}")
        for field in PROFILE_THRESHOLD_FIELDS:
            value = level.get(field)
            _require_finite_number(value, f"profile level {raw_level} {field}", path)
            if value < 0 or value > 1:
                raise ValueError(f"invalid profile manifest: {path}")
        if previous is not None:
            if not set(previous["enabled_detectors"]).issubset(detectors):
                raise ValueError(f"invalid profile manifest: {path}")
            if minimum_distance > previous["minimum_distance_frames"]:
                raise ValueError(f"invalid profile manifest: {path}")
            for field in PROFILE_THRESHOLD_FIELDS:
                if level[field] > previous[field] + 1e-12:
                    raise ValueError(f"invalid profile manifest: {path}")
        previous = level
    return manifest


def load_diagnostics(path: Path) -> DiagnosticsDocument:
    artifact, content = _diagnostics_artifact_and_content(path)
    payload = _json_object(content, "diagnostics JSON", path)
    if payload.get("schema") != SCHEMA:
        raise ValueError(f"unexpected diagnostics schema: {path}")
    for field in SHA256_FIELDS:
        _require_sha256(payload, field, path)
    _require_finite_number(payload.get("source_fps"), "source_fps", path)
    if payload["source_fps"] <= 0:
        raise ValueError(f"source_fps must be positive: {path}")
    total_frames = payload.get("total_frames")
    if isinstance(total_frames, bool) or not isinstance(total_frames, int) or total_frames < 1:
        raise ValueError(f"invalid total_frames: {path}")
    if "prepared_level" not in payload:
        raise ValueError(f"missing prepared_level: {path}")
    prepared_level = payload["prepared_level"]
    if prepared_level is not None and (
        isinstance(prepared_level, bool)
        or not isinstance(prepared_level, int)
        or prepared_level < -10
        or prepared_level > 10
    ):
        raise ValueError(f"invalid prepared_level: {path}")
    if not isinstance(payload.get("includes_gradual_transitions"), bool):
        raise ValueError(f"invalid includes_gradual_transitions: {path}")
    for field in ("source_video", "package_root", "executable_path", "profile_manifest"):
        if not isinstance(payload.get(field), str) or not payload[field]:
            raise ValueError(f"invalid {field}: {path}")
    if payload.get("profile_origin") not in ("bundled", "custom"):
        raise ValueError(f"invalid profile_origin: {path}")
    if payload.get("build_configuration") not in ("debug", "release"):
        raise ValueError(f"invalid build_configuration: {path}")
    manifest_sha256 = hashlib.sha256(payload["profile_manifest"].encode("utf-8")).hexdigest()
    if manifest_sha256 != payload["profile_sha256"]:
        raise ValueError(f"profile_manifest hash mismatch: {path}")
    _profile_manifest(payload, path)
    transitions = payload.get("transitions")
    if not isinstance(transitions, list):
        raise ValueError(f"missing transitions array: {path}")
    if len(transitions) != total_frames - 1:
        raise ValueError(f"transition count does not match total_frames: {path}")
    for expected_frame, transition in enumerate(transitions, start=1):
        frame = transition.get("frame") if isinstance(transition, dict) else None
        if (
            isinstance(frame, bool)
            or not isinstance(frame, int)
            or frame != expected_frame
        ):
            index = expected_frame - 1
            raise ValueError(f"invalid transition {index}: {path}")
        missing = [field for field in APP_RECOVERY_FIELDS if field not in transition]
        if missing:
            raise ValueError(
                f"transition {expected_frame - 1} is missing {','.join(missing)}: {path}"
            )
        for field in APP_RECOVERY_FIELDS:
            _require_finite_number(
                transition[field],
                f"transition {expected_frame - 1} {field}",
                path,
            )
    return DiagnosticsDocument(
        path=path.resolve(),
        payload=payload,
        artifact_sha256=hashlib.sha256(artifact).hexdigest(),
        content_sha256=hashlib.sha256(content).hexdigest(),
    )


def validate_mode(payload: dict[str, Any], mode: str, path: Path) -> None:
    if mode == "baseline":
        valid = (
            payload["prepared_level"] is None
            and payload["includes_gradual_transitions"] is True
        )
    elif mode == "level-qualified":
        valid = (
            isinstance(payload["prepared_level"], int)
            and not isinstance(payload["prepared_level"], bool)
            and payload["includes_gradual_transitions"] is True
        )
    elif mode == "full-no-gradual":
        valid = (
            payload["prepared_level"] is None
            and payload["includes_gradual_transitions"] is False
        )
    else:
        raise ValueError(f"unsupported candidate mode: {mode}")
    if not valid:
        raise ValueError(f"diagnostics mode does not match {mode}: {path}")


def validate_baseline_artifacts(payload: dict[str, Any], path: Path) -> None:
    source_video = Path(payload["source_video"]).expanduser()
    if not source_video.is_file() or source_video.is_symlink():
        raise ValueError(f"source video is unavailable: {source_video}")
    if sha256(source_video) != payload["source_video_sha256"]:
        raise ValueError(f"source video hash mismatch: {path}")
    package_root = Path(payload["package_root"]).expanduser()
    if package_source_sha256(package_root) != payload["package_source_sha256"]:
        raise ValueError(f"package source hash mismatch: {path}")
    executable = Path(payload["executable_path"]).expanduser()
    if not executable.is_file() or executable.is_symlink():
        raise ValueError(f"executable is unavailable: {executable}")
    if sha256(executable) != payload["executable_sha256"]:
        raise ValueError(f"executable hash mismatch: {path}")


def compare_candidate(
    baseline: DiagnosticsDocument,
    candidate: DiagnosticsDocument,
) -> dict[str, Any]:
    baseline_payload = baseline.payload
    candidate_payload = candidate.payload
    baseline_transitions = baseline_payload["transitions"]
    candidate_transitions = candidate_payload["transitions"]
    identity_mismatches = [
        field
        for field in IDENTITY_FIELDS
        if baseline_payload.get(field) != candidate_payload.get(field)
    ]
    transition_count_matches = len(baseline_transitions) == len(candidate_transitions)
    mismatches_by_field = {field: 0 for field in APP_RECOVERY_FIELDS}
    frame_index_mismatch_count = 0
    mismatched_transition_count = 0
    first_mismatch_frames: list[int] = []

    for baseline_row, candidate_row in zip(baseline_transitions, candidate_transitions):
        frame = baseline_row["frame"]
        row_mismatch = baseline_row["frame"] != candidate_row["frame"]
        if row_mismatch:
            frame_index_mismatch_count += 1
        for field in APP_RECOVERY_FIELDS:
            if baseline_row[field] != candidate_row[field]:
                mismatches_by_field[field] += 1
                row_mismatch = True
        if row_mismatch:
            mismatched_transition_count += 1
            if len(first_mismatch_frames) < 20:
                first_mismatch_frames.append(frame)

    passed = (
        not identity_mismatches
        and transition_count_matches
        and frame_index_mismatch_count == 0
        and mismatched_transition_count == 0
    )
    return {
        "candidate": str(candidate.path),
        "candidate_sha256": candidate.artifact_sha256,
        "candidate_content_sha256": candidate.content_sha256,
        "prepared_level": candidate_payload.get("prepared_level"),
        "includes_gradual_transitions": candidate_payload.get(
            "includes_gradual_transitions"
        ),
        "status": "passed" if passed else "failed",
        "identity_mismatches": identity_mismatches,
        "transition_count": len(candidate_transitions),
        "transition_count_matches": transition_count_matches,
        "frame_index_mismatch_count": frame_index_mismatch_count,
        "mismatched_transition_count": mismatched_transition_count,
        "mismatched_field_count": sum(mismatches_by_field.values()),
        "mismatches_by_field": mismatches_by_field,
        "first_mismatch_frames": first_mismatch_frames,
    }


def evaluate(
    baseline_path: Path,
    candidate_paths: list[Path],
    candidate_mode: str,
) -> dict[str, Any]:
    if candidate_mode not in CANDIDATE_MODES:
        raise ValueError(f"unsupported candidate mode: {candidate_mode}")
    baseline = load_diagnostics(baseline_path)
    validate_mode(baseline.payload, "baseline", baseline_path)
    validate_baseline_artifacts(baseline.payload, baseline_path)
    candidates = []
    for path in candidate_paths:
        candidate = load_diagnostics(path)
        validate_mode(candidate.payload, candidate_mode, path)
        candidates.append(compare_candidate(baseline, candidate))
    passed = bool(candidates) and all(row["status"] == "passed" for row in candidates)
    baseline_payload = baseline.payload
    return {
        "schema": REPORT_SCHEMA,
        "status": "passed" if passed else "failed",
        "candidate_mode": candidate_mode,
        "baseline": str(baseline.path),
        "baseline_sha256": baseline.artifact_sha256,
        "baseline_content_sha256": baseline.content_sha256,
        "source_video_sha256": baseline_payload.get("source_video_sha256"),
        "source_fps": baseline_payload.get("source_fps"),
        "total_frames": baseline_payload.get("total_frames"),
        "package_source_sha256": baseline_payload.get("package_source_sha256"),
        "executable_sha256": baseline_payload.get("executable_sha256"),
        "profile_sha256": baseline_payload.get("profile_sha256"),
        "profile_origin": baseline_payload.get("profile_origin"),
        "build_configuration": baseline_payload.get("build_configuration"),
        "app_recovery_fields": list(APP_RECOVERY_FIELDS),
        "candidates": candidates,
    }


def write_report(path: Path, report: dict[str, Any]) -> None:
    destination = path.resolve()
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists():
        raise FileExistsError(f"output already exists: {destination}")
    encoded = (
        json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    ).encode("utf-8")
    if destination.suffix == ".gz":
        encoded = gzip.compress(encoded, compresslevel=9, mtime=0)
    temporary: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="wb",
            dir=destination.parent,
            prefix=f".{destination.name}.",
            delete=False,
        ) as handle:
            temporary = Path(handle.name)
            handle.write(encoded)
        os.link(temporary, destination)
    except FileExistsError as error:
        raise FileExistsError(f"output already exists: {destination}") from error
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, action="append", required=True)
    parser.add_argument("--candidate-mode", choices=CANDIDATE_MODES, required=True)
    parser.add_argument("--output", type=Path, required=True)
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        report = evaluate(args.baseline, args.candidate, args.candidate_mode)
        write_report(args.output, report)
    except (OSError, ValueError) as error:
        print(
            json.dumps({"status": "invalid", "error": str(error)}, ensure_ascii=False),
            file=sys.stderr,
        )
        return 2
    print(json.dumps({"status": report["status"], "output": str(args.output.resolve())}))
    return 0 if report["status"] == "passed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
