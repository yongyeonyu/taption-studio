#!/usr/bin/env bash
set -euo pipefail

# Builds the canonical v1.3 cut-analysis binary. Earlier artifacts remain
# immutable in Git history while the shipping package keeps one stable
# TaptionCutAnalysisRuntime identity.

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
PACKAGE_ROOT="$IOS_ROOT/Packages/TaptionCutAnalysisKit"
LIBRARY_SOURCE_ROOT="$PACKAGE_ROOT/Sources/TaptionCutAnalysisKit"
LIBRARY_SOURCE_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Sources/TaptionCutAnalysisKit"
PROFILE_RELATIVE="$LIBRARY_SOURCE_RELATIVE/Resources/default-cut-analysis-profile-v1.json"
PACKAGE_MANIFEST_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Package.swift"
RUNTIME_MANIFEST_TEMPLATE_RELATIVE="ios/Scripts/fixtures/TaptionCutAnalysisRuntime.Package.swift"
API_CONTRACT_RELATIVE="ios/Packages/TaptionCutAnalysisKit/API_CONTRACT.md"
BUILD_SCRIPT_RELATIVE="ios/Scripts/build_taption_cut_analysis_runtime_xcframework.sh"
BINARY_CONSUMER_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Tests/TaptionCutAnalysisKitBinaryConsumer/TaptionCutAnalysisKitBinaryConsumer.swift"
BASELINE_ARTIFACT_REVISION="0508a1b0d75798be3a5c9d9c138417511758976e"
BASELINE_RUNTIME_ROOT_RELATIVE="ios/Packages/TaptionCutAnalysisRuntime"
BASELINE_ARTIFACT_RELATIVE="$BASELINE_RUNTIME_ROOT_RELATIVE/TaptionCutAnalysisKit.xcframework"
BASELINE_MANIFEST_RELATIVE="$BASELINE_RUNTIME_ROOT_RELATIVE/Package.swift"
BASELINE_METADATA_RELATIVE="$BASELINE_RUNTIME_ROOT_RELATIVE/TaptionCutAnalysisKit.lock.plist"
BASELINE_BINARY_LOCK_RELATIVE="$BASELINE_RUNTIME_ROOT_RELATIVE/TaptionCutAnalysisKit.binary.sha256"
BASELINE_CONTRACT_VERSION="1.2.0"
BASELINE_CONTRACT_TAG="cut-analysis-v1.2.0"
BASELINE_TAG_OBJECT="d237a47edffe5b6220778c5bfaa0daef5a4c16c3"
BASELINE_SOURCE_REVISION="dabadc0b646f43ce22330ae1e43be84125176260"
BASELINE_MANIFEST_SHA256="ba0539bb726cb437f066cba14bd863908afee31ba15d3cd0ca2b57b5949528e4"
BASELINE_METADATA_SHA256="c7c720c04d6de47c63673dd184873d6d47200683f419e29bd78a5888a4b3bea8"
BASELINE_BINARY_LOCK_SHA256="e8c9a7cc98d9fb374231aa4ccb2a3b27ca804273887fa8213b702093a6381208"

MODULE_NAME="TaptionCutAnalysisKit"
CONTRACT_VERSION="1.3.3"
COMPATIBILITY_VERSION="1.0.0"
CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"
ACCURACY_VIDEO_SHA256="9c50e983c36a0d43f22e422966a167abdcf1b3b8ff2e9f015922b7553dbc164b"
TIMING_VIDEO_SHA256="$ACCURACY_VIDEO_SHA256"
EVIDENCE_PROFILE_SHA256="f4df344a06f0c76c0f9601957290656f56325bddc67b7958d30bac4fa6a37d8c"
# v1.4 (CUT015E): the controlled v3 4K source is unavailable, so 1.4 candidates
# are gated on the reproducible synthetic level ladder against the frozen
# v1.3.4 reference engine, with a corrupted-detector negative control. Gate v2
# times only work that differs: levels with identical measured work are not
# distinguishable by wall time (see evaluate_cut_analysis_level_ladder.py).
LADDER_V14_VIDEO_SHA256="216af7dcf159b7018bb6a79dabc3cdf519fb0e6bc1328483e13483a71d047b44"
REFERENCE_V134_PACKAGE_SHA256="9bc77133ed7d0b30eb550967f2ec91c6e653a550f143216f2209d88e5fcc15c3"
OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime"
VERIFY_EXISTING=0
ACCURACY_EVIDENCE=""
TIMING_EVIDENCE=""
CANDIDATE_VERSION=""
OUTPUT_EXPLICIT=0

SOURCE_PATHS=()
SOURCE_FILES=()
SOURCE_REVISION=""
SOURCE_SET_SHA256=""
PROFILE_SHA256=""
POLICY_SHA256=""
PACKAGE_PROVENANCE_SHA256=""
ACCURACY_EVIDENCE_SHA256=""
TIMING_EVIDENCE_SHA256=""
PUBLISH_STARTED=0
PUBLISH_SUCCEEDED=0
BUILD_LOCK_ACQUIRED=0
BASELINE_DIRECTORY=""
BASELINE_ARTIFACT=""
API_TEMPORARY_DIRECTORY=""
ABI_TEMPORARY_DIRECTORY=""
PUBLISH_TOKEN=""
PUBLISH_MARKER=""

usage() {
  cat <<'USAGE'
Usage: build_taption_cut_analysis_runtime_xcframework.sh --accuracy-evidence JSON --timing-evidence JSON [--output DIRECTORY]
       build_taption_cut_analysis_runtime_xcframework.sh [--output DIRECTORY] --verify-existing
       build_taption_cut_analysis_runtime_xcframework.sh --candidate-version 1.3.4 --accuracy-evidence JSON --timing-evidence JSON
       build_taption_cut_analysis_runtime_xcframework.sh --candidate-version 1.4.0 --accuracy-evidence GATE_JSON --timing-evidence GATE_JSON

Builds the annotated cut-analysis-v1.3.3 source as an arm64 iOS device,
arm64 iOS simulator and arm64 macOS XCFramework. It verifies the v1.2 public
interface, typechecks a public consumer against every slice and runs a macOS
v1.2-linked client with the replacement v1.3 binary.
Candidate versions must be newer 1.3 patch releases or 1.4 releases. 1.4
evidence is the reference gate JSON from evaluate_cut_analysis_level_ladder.py
--reference-results (tune or cold accuracy run; cold timing run). The v2 gate
requires work-monotonic counters (Vision requests, decoded frames) across
every adjacent level and median wall time within the jitter band across the
product ladder (-8,-3,+5,+6,+8,+9); equal-work pairs are recorded and their
wall time is not compared. Their annotated source
tag and all existing evidence gates remain mandatory. Candidate output is
fixed under TaptionCutAnalysisRuntime/Candidates/VERSION and cannot overwrite
the shipping runtime; --output cannot be combined with --candidate-version.
USAGE
}

while (( $# > 0 )); do
  case "$1" in
    --output)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      OUTPUT_DIRECTORY="$2"
      OUTPUT_EXPLICIT=1
      shift 2
      ;;
    --candidate-version)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      CANDIDATE_VERSION="$2"
      shift 2
      ;;
    --verify-existing)
      VERIFY_EXISTING=1
      shift
      ;;
    --accuracy-evidence)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      ACCURACY_EVIDENCE="$2"
      shift 2
      ;;
    --timing-evidence)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      TIMING_EVIDENCE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -n "$CANDIDATE_VERSION" ]]; then
  [[ "$CANDIDATE_VERSION" =~ ^1\.(3\.([4-9]|[1-9][0-9]+)|4\.(0|[1-9][0-9]*))$ ]] || {
    echo "Candidate version must be a 1.3 patch release newer than 1.3.3 or a 1.4 release." >&2
    exit 2
  }
  (( OUTPUT_EXPLICIT == 0 )) || {
    echo "Candidate output is fixed; do not combine --candidate-version and --output." >&2
    exit 2
  }
  CONTRACT_VERSION="$CANDIDATE_VERSION"
  CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"
  OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime/Candidates/$CONTRACT_VERSION"
fi

OUTPUT_DIRECTORY="$(python3 -c 'import pathlib, sys; print(pathlib.Path(sys.argv[1]).resolve())' "$OUTPUT_DIRECTORY")"
ARTIFACT_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.xcframework"
RUNTIME_MANIFEST="$OUTPUT_DIRECTORY/Package.swift"
SOURCE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.sources.sha256"
PROFILE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.profile.sha256"
POLICY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.distribution.sha256"
BINARY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.binary.sha256"
METADATA_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.lock.plist"

POLICY_PATHS=(
  "$RUNTIME_MANIFEST_TEMPLATE_RELATIVE"
  "$API_CONTRACT_RELATIVE"
  "$BUILD_SCRIPT_RELATIVE"
  "$BINARY_CONSUMER_RELATIVE"
)

collect_source_paths() {
  local source_file relative_path tracked_paths current_paths
  SOURCE_PATHS=()
  SOURCE_FILES=()

  while IFS= read -r source_file; do
    relative_path="${source_file#"$REPOSITORY_ROOT/"}"
    SOURCE_PATHS+=("$relative_path")
    SOURCE_FILES+=("$source_file")
  done < <(find "$LIBRARY_SOURCE_ROOT" -type f -name '*.swift' -print | LC_ALL=C sort)

  (( ${#SOURCE_PATHS[@]} > 0 )) || {
    echo "TaptionCutAnalysisKit has no Swift library sources." >&2
    exit 1
  }
  tracked_paths="$(git -C "$REPOSITORY_ROOT" ls-files "$LIBRARY_SOURCE_RELATIVE" | awk '/\.swift$/' | LC_ALL=C sort)"
  current_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  [[ "$tracked_paths" == "$current_paths" ]] || {
    echo "TaptionCutAnalysisKit source set differs from the tracked source set." >&2
    exit 1
  }
}

require_source_tag() {
  local tag_type
  tag_type="$(git -C "$REPOSITORY_ROOT" cat-file -t "refs/tags/$CONTRACT_TAG" 2>/dev/null || true)"
  [[ "$tag_type" == "tag" ]] || {
    echo "Missing annotated source tag: $CONTRACT_TAG" >&2
    exit 1
  }
  SOURCE_REVISION="$(git -C "$REPOSITORY_ROOT" rev-parse "refs/tags/$CONTRACT_TAG^{commit}")"
}

verify_source_file_at_tag() {
  local relative_path="$1"
  local tag_blob current_blob
  git -C "$REPOSITORY_ROOT" ls-files --error-unmatch "$relative_path" >/dev/null
  tag_blob="$(git -C "$REPOSITORY_ROOT" rev-parse "$SOURCE_REVISION:$relative_path" 2>/dev/null || true)"
  [[ -n "$tag_blob" ]] || {
    echo "Tagged source is missing: $relative_path" >&2
    exit 1
  }
  current_blob="$(git -C "$REPOSITORY_ROOT" hash-object "$REPOSITORY_ROOT/$relative_path")"
  [[ "$tag_blob" == "$current_blob" ]] || {
    echo "Current source differs from $CONTRACT_TAG: $relative_path" >&2
    exit 1
  }
}

verify_frozen_source() {
  local expected_paths tagged_paths relative_path
  expected_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  tagged_paths="$(git -C "$REPOSITORY_ROOT" ls-tree -r --name-only "$SOURCE_REVISION" -- "$LIBRARY_SOURCE_RELATIVE" | awk '/\.swift$/' | LC_ALL=C sort)"
  [[ "$expected_paths" == "$tagged_paths" ]] || {
    echo "Tagged library source set differs from the current source set." >&2
    exit 1
  }
  for relative_path in \
    "${SOURCE_PATHS[@]}" \
    "$PACKAGE_MANIFEST_RELATIVE" \
    "$PROFILE_RELATIVE" \
    "${POLICY_PATHS[@]}"
  do
    verify_source_file_at_tag "$relative_path"
  done
}

compute_hashes() {
  local source_lines policy_lines
  source_lines="$(cd "$REPOSITORY_ROOT" && shasum -a 256 "${SOURCE_PATHS[@]}")"
  SOURCE_SET_SHA256="$(printf '%s\n' "$source_lines" | shasum -a 256 | awk '{print $1}')"
  PROFILE_SHA256="$(shasum -a 256 "$REPOSITORY_ROOT/$PROFILE_RELATIVE" | awk '{print $1}')"
  policy_lines="$(cd "$REPOSITORY_ROOT" && shasum -a 256 "${POLICY_PATHS[@]}")"
  POLICY_SHA256="$(printf '%s\n' "$policy_lines" | shasum -a 256 | awk '{print $1}')"
  PACKAGE_PROVENANCE_SHA256="$(python3 - "$PACKAGE_ROOT" <<'PY'
import hashlib
import pathlib
import sys

root = pathlib.Path(sys.argv[1]).resolve()
files = [root / "Package.swift"]
files.extend(
    path for path in (root / "Sources").rglob("*")
    if path.is_file() and not path.is_symlink() and path.suffix.lower() in {".swift", ".json"}
)
digest = hashlib.sha256()
for path in sorted(files, key=lambda item: item.relative_to(root).as_posix()):
    digest.update(path.relative_to(root).as_posix().encode())
    digest.update(b"\0")
    with path.open("rb") as handle:
        while chunk := handle.read(1_048_576):
            digest.update(chunk)
    digest.update(b"\0")
print(digest.hexdigest())
PY
)"
}

validate_v14_gate_evidence() {
  python3 - \
    "$ACCURACY_EVIDENCE" \
    "$TIMING_EVIDENCE" \
    "$PACKAGE_PROVENANCE_SHA256" \
    "$EVIDENCE_PROFILE_SHA256" \
    "$LADDER_V14_VIDEO_SHA256" \
    "$REFERENCE_V134_PACKAGE_SHA256" <<'PY'
import json
import pathlib
import sys

accuracy_path, timing_path, expected_source, expected_profile, expected_video, reference_source = sys.argv[1:]

def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)

def validate(label: str, path: str, timing: bool) -> str:
    gate = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    require(gate.get("schema") == "taption_cut_analysis_reference_gate_v2", f"{label} gate schema mismatch")
    require(
        gate.get("timing_rule") == "work_monotonic_all_levels_wall_time_product_pairs_v2",
        f"{label} gate timing rule mismatch",
    )
    require(gate.get("status") == "passed", f"{label} gate did not pass")
    require(gate.get("negative_control_rejected") is True, f"{label} negative control was not rejected")
    inputs = gate.get("inputs", {})
    require(inputs.get("ground_truth_schema") == "taption_cut_analysis_level_ladder_v1", f"{label} fixture schema mismatch")
    require(inputs.get("video", {}).get("sha256") == expected_video, f"{label} fixture hash mismatch")
    provenance = inputs.get("provenance", {})
    require(provenance.get("package_source_sha256") == expected_source, f"{label} source hash mismatch")
    require(provenance.get("profile_origin") == "bundled", f"{label} profile origin mismatch")
    require(provenance.get("profile_sha256") == expected_profile, f"{label} profile hash mismatch")
    require(provenance.get("build_configuration") == "release", f"{label} build is not release")
    require(
        gate.get("reference_provenance", {}).get("package_source_sha256") == reference_source,
        f"{label} reference is not the sealed v1.3.4 source",
    )
    require(
        {-8, -3, 5, 6, 8, 9}.issubset(set(gate.get("reference_enforced_levels", []))),
        f"{label} gate does not enforce the product ladder levels",
    )
    candidate = gate.get("candidate", {})
    require(candidate.get("accuracy_pass") is True, f"{label} accuracy failed")
    require(candidate.get("detection_monotonic_pass") is True, f"{label} cumulative ladder failed")
    levels = candidate.get("levels", [])
    require([row.get("level") for row in levels] == list(range(-10, 11)), f"{label} level set mismatch")
    require(all(row.get("pass") is True and row.get("extra") == 0 for row in levels), f"{label} level failed")
    if timing:
        require(gate.get("candidate_timing_basis") == "total_seconds", "timing evidence is not a cold run")
        require(candidate.get("timing_pass") is True, "timing evidence failed")
        require(candidate.get("work_monotonic_pass") is True, "timing evidence work is not monotonic")
        require(candidate.get("product_wall_time_pass") is True, "timing evidence product ladder wall time failed")
        timing_detail = candidate.get("timing") or {}
        require(timing_detail.get("work_range_pass") is True, "timing evidence work ladder is flat")
        require(
            timing_detail.get("product_ladder_engine_levels") == [-8, -3, 5, 6, 8, 9],
            "timing evidence product ladder mismatch",
        )
    return provenance.get("executable_sha256", "")

accuracy_executable = validate("accuracy", accuracy_path, False)
timing_executable = validate("timing", timing_path, True)
require(accuracy_executable == timing_executable, "Evidence executable hashes differ")
PY
  ACCURACY_EVIDENCE_SHA256="$(shasum -a 256 "$ACCURACY_EVIDENCE" | awk '{print $1}')"
  TIMING_EVIDENCE_SHA256="$(shasum -a 256 "$TIMING_EVIDENCE" | awk '{print $1}')"
}

validate_evidence() {
  [[ -f "$ACCURACY_EVIDENCE" ]] || { echo "Missing canonical accuracy evidence." >&2; exit 1; }
  [[ -f "$TIMING_EVIDENCE" ]] || { echo "Missing canonical timing evidence." >&2; exit 1; }
  if [[ "$CONTRACT_VERSION" == 1.4.* ]]; then
    validate_v14_gate_evidence
    return 0
  fi
  python3 - \
    "$ACCURACY_EVIDENCE" \
    "$TIMING_EVIDENCE" \
    "$PACKAGE_PROVENANCE_SHA256" \
    "$EVIDENCE_PROFILE_SHA256" \
    "$ACCURACY_VIDEO_SHA256" \
    "$TIMING_VIDEO_SHA256" <<'PY'
import json
import math
import pathlib
import sys

(
    accuracy_path,
    timing_path,
    expected_source,
    expected_profile,
    expected_accuracy_video,
    expected_timing_video,
) = sys.argv[1:]
accuracy = json.loads(pathlib.Path(accuracy_path).read_text(encoding="utf-8"))
timing = json.loads(pathlib.Path(timing_path).read_text(encoding="utf-8"))

def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)

def validate_common(label: str, report: dict, ground_truth: str, video_sha: str) -> str:
    require(
        report.get("schema") == "taption_cut_analysis_level_ladder_evaluation_v1",
        f"{label} evidence schema mismatch",
    )
    inputs = report.get("inputs", {})
    require(inputs.get("ground_truth_schema") == ground_truth, f"{label} ground-truth schema mismatch")
    require(inputs.get("results_schema") == "taption_cut_analysis_results_v1", f"{label} results schema mismatch")
    video = inputs.get("video", {})
    require(video.get("sha256") == video_sha, f"{label} video hash mismatch")
    provenance = inputs.get("provenance", {})
    require(provenance.get("source_video_sha256") == video_sha, f"{label} source video hash mismatch")
    require(provenance.get("package_source_sha256") == expected_source, f"{label} source hash mismatch")
    require(provenance.get("profile_origin") == "bundled", f"{label} profile origin mismatch")
    require(provenance.get("profile_sha256") == expected_profile, f"{label} profile hash mismatch")
    require(provenance.get("build_configuration") == "release", f"{label} build is not release")
    executable_sha = provenance.get("executable_sha256")
    require(
        isinstance(executable_sha, str)
        and len(executable_sha) == 64
        and all(character in "0123456789abcdef" for character in executable_sha),
        f"{label} executable hash is invalid",
    )
    levels = report.get("levels", [])
    require([entry.get("level") for entry in levels] == list(range(-10, 11)), f"{label} level set mismatch")
    return executable_sha

def validate_levels(label: str, report: dict, repetitions: int, timing_key: str) -> None:
    for entry in report["levels"]:
        level = entry["level"]
        expected_count = 3 * (level + 11)
        require(entry.get("expected") == expected_count, f"{label} level {level} expected count mismatch")
        require(entry.get("detected") == expected_count, f"{label} level {level} detected count mismatch")
        require(entry.get("matched") == expected_count, f"{label} level {level} matched count mismatch")
        require(entry.get("missed") == 0, f"{label} level {level} has missed boundaries")
        require(entry.get("extra") == 0, f"{label} level {level} has extra boundaries")
        require(entry.get("max_abs_error_frames") == 0, f"{label} level {level} is not frame exact")
        require(entry.get("run_count") == repetitions, f"{label} level {level} repetition mismatch")
        require(entry.get("detection_consistent_across_runs") is True, f"{label} level {level} is inconsistent")
        require(entry.get("accuracy_pass") is True, f"{label} level {level} accuracy failed")
        require(entry.get("expected_frames") == entry.get("detected_frames"), f"{label} level {level} frame set mismatch")
        timing_seconds = entry.get(timing_key)
        require(
            isinstance(timing_seconds, (int, float))
            and math.isfinite(timing_seconds)
            and timing_seconds >= 0,
            f"{label} level {level} timing is invalid",
        )

accuracy_executable = validate_common(
    "accuracy", accuracy, "taption_controlled_4k_flow_ladder_v3", expected_accuracy_video
)
timing_executable = validate_common(
    "timing", timing, "taption_controlled_4k_flow_ladder_v3", expected_timing_video
)
require(accuracy_executable == timing_executable, "Evidence executable hashes differ")

accuracy_settings = accuracy.get("settings", {})
require(accuracy_settings.get("evaluation_mode") == "exploratory", "Accuracy evidence mode mismatch")
require(accuracy_settings.get("boundary_tolerance_frames") == 0, "Accuracy tolerance must be zero")
require(accuracy_settings.get("timing_relative_tolerance") == 0.05, "Accuracy relative timing tolerance mismatch")
require(accuracy_settings.get("timing_absolute_tolerance_seconds") == 0.005, "Accuracy absolute timing tolerance mismatch")
require(accuracy_settings.get("minimum_timing_repetitions") == 1, "Accuracy repetition contract mismatch")
require(accuracy_settings.get("timing_basis") == "analysis_seconds", "Accuracy timing basis mismatch")
accuracy_summary = accuracy.get("summary", {})
for key in ("accuracy_pass", "detection_monotonic_pass", "plus_ten_63_of_63_extra_zero_pass"):
    require(accuracy_summary.get(key) is True, f"Canonical accuracy evidence failed: {key}")
validate_levels("accuracy", accuracy, 1, "p50_analysis_seconds")
accuracy_steps = accuracy.get("detection_monotonic_steps", [])
require(len(accuracy_steps) == 20, "Accuracy monotonic step count mismatch")
require(all(step.get("pass") is True for step in accuracy_steps), "Accuracy monotonic step failed")

timing_settings = timing.get("settings", {})
require(timing_settings.get("evaluation_mode") == "canonical_seal", "Timing evidence mode mismatch")
require(timing_settings.get("boundary_tolerance_frames") == 0, "Timing tolerance must be zero")
require(timing_settings.get("timing_relative_tolerance") == 0.05, "Timing relative tolerance mismatch")
require(timing_settings.get("timing_absolute_tolerance_seconds") == 0.005, "Timing absolute tolerance mismatch")
require(timing_settings.get("minimum_timing_repetitions") == 7, "Timing repetition contract mismatch")
require(timing_settings.get("minimum_timing_r_squared") == 0.9, "Timing R-squared contract mismatch")
require(timing_settings.get("minimum_endpoint_runtime_ratio") == 1.2, "Timing endpoint ratio contract mismatch")
require(timing_settings.get("timing_basis") == "total_seconds", "Timing basis mismatch")
require(timing.get("status") == "passed", "Canonical timing evidence status failed")
timing_summary = timing.get("summary", {})
for key in (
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
):
    require(timing_summary.get(key) is True, f"Canonical timing evidence failed: {key}")
require(timing_summary.get("endpoint_runtime_ratio", 0) >= 1.2, "Timing endpoint ratio is below contract")
diagnostic = timing.get("timing_linearity_diagnostic", {})
require(diagnostic.get("r_squared", 0) >= 0.9, "Timing R-squared is below contract")
validate_levels("timing", timing, 7, "p50_total_seconds")
require(sum(entry["run_count"] for entry in timing["levels"]) == 147, "Timing total repetition count mismatch")
timing_steps = timing.get("timing_steps", [])
require(len(timing_steps) == 20, "Timing step count mismatch")
require(all(step.get("pass") is True for step in timing_steps), "Timing monotonic step failed")
detection_steps = timing.get("detection_monotonic_steps", [])
require(len(detection_steps) == 20, "Timing detection step count mismatch")
require(all(step.get("pass") is True for step in detection_steps), "Timing detection step failed")
PY
  ACCURACY_EVIDENCE_SHA256="$(shasum -a 256 "$ACCURACY_EVIDENCE" | awk '{print $1}')"
  TIMING_EVIDENCE_SHA256="$(shasum -a 256 "$TIMING_EVIDENCE" | awk '{print $1}')"
}

prepare_baseline_artifact() {
  local observed
  [[ -z "$BASELINE_DIRECTORY" ]] || return 0
  [[ "$(git -C "$REPOSITORY_ROOT" cat-file -t "refs/tags/$BASELINE_CONTRACT_TAG" 2>/dev/null || true)" == "tag" ]] || {
    echo "Missing annotated v1.2 baseline tag." >&2
    exit 1
  }
  [[ "$(git -C "$REPOSITORY_ROOT" rev-parse "refs/tags/$BASELINE_CONTRACT_TAG")" == "$BASELINE_TAG_OBJECT" ]] || {
    echo "v1.2 baseline tag object mismatch." >&2
    exit 1
  }
  [[ "$(git -C "$REPOSITORY_ROOT" rev-parse "refs/tags/$BASELINE_CONTRACT_TAG^{commit}")" == "$BASELINE_SOURCE_REVISION" ]] || {
    echo "v1.2 baseline source revision mismatch." >&2
    exit 1
  }
  BASELINE_DIRECTORY="$(mktemp -d "${TMPDIR:-/tmp}/TaptionCutAnalysisV12.XXXXXX")"
  git -C "$REPOSITORY_ROOT" archive \
    "$BASELINE_ARTIFACT_REVISION" "$BASELINE_RUNTIME_ROOT_RELATIVE" \
    | tar -xf - -C "$BASELINE_DIRECTORY"
  BASELINE_ARTIFACT="$BASELINE_DIRECTORY/$BASELINE_ARTIFACT_RELATIVE"
  [[ -d "$BASELINE_ARTIFACT" ]] || {
    echo "Missing immutable v1.2 baseline XCFramework." >&2
    exit 1
  }
  observed="$(shasum -a 256 "$BASELINE_DIRECTORY/$BASELINE_MANIFEST_RELATIVE" | awk '{print $1}')"
  [[ "$observed" == "$BASELINE_MANIFEST_SHA256" ]] || { echo "v1.2 manifest hash mismatch." >&2; exit 1; }
  observed="$(shasum -a 256 "$BASELINE_DIRECTORY/$BASELINE_METADATA_RELATIVE" | awk '{print $1}')"
  [[ "$observed" == "$BASELINE_METADATA_SHA256" ]] || { echo "v1.2 metadata hash mismatch." >&2; exit 1; }
  observed="$(shasum -a 256 "$BASELINE_DIRECTORY/$BASELINE_BINARY_LOCK_RELATIVE" | awk '{print $1}')"
  [[ "$observed" == "$BASELINE_BINARY_LOCK_SHA256" ]] || { echo "v1.2 binary lock hash mismatch." >&2; exit 1; }
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :ContractVersion' "$BASELINE_DIRECTORY/$BASELINE_METADATA_RELATIVE")" == "$BASELINE_CONTRACT_VERSION" ]] || {
    echo "v1.2 metadata version mismatch." >&2
    exit 1
  }
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :ContractTag' "$BASELINE_DIRECTORY/$BASELINE_METADATA_RELATIVE")" == "$BASELINE_CONTRACT_TAG" ]] || {
    echo "v1.2 metadata tag mismatch." >&2
    exit 1
  }
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :SourceRevision' "$BASELINE_DIRECTORY/$BASELINE_METADATA_RELATIVE")" == "$BASELINE_SOURCE_REVISION" ]] || {
    echo "v1.2 metadata source revision mismatch." >&2
    exit 1
  }
  (cd "$BASELINE_DIRECTORY/$BASELINE_RUNTIME_ROOT_RELATIVE" && shasum -a 256 -c "$(basename "$BASELINE_BINARY_LOCK_RELATIVE")")
}

cleanup_baseline() {
  if [[ -n "$BASELINE_DIRECTORY" && -d "$BASELINE_DIRECTORY" && "$BASELINE_DIRECTORY" == "${TMPDIR:-/tmp}/TaptionCutAnalysisV12."* ]]; then
    rm -rf "$BASELINE_DIRECTORY"
  fi
  BASELINE_DIRECTORY=""
  BASELINE_ARTIFACT=""
}

cleanup_verification_directories() {
  if [[ -n "$API_TEMPORARY_DIRECTORY" && -d "$API_TEMPORARY_DIRECTORY" && "$API_TEMPORARY_DIRECTORY" == "${TMPDIR:-/tmp}/TaptionCutAnalysisAPI."* ]]; then
    rm -rf "$API_TEMPORARY_DIRECTORY"
  fi
  if [[ -n "$ABI_TEMPORARY_DIRECTORY" && -d "$ABI_TEMPORARY_DIRECTORY" && "$ABI_TEMPORARY_DIRECTORY" == "${TMPDIR:-/tmp}/TaptionCutAnalysisABI."* ]]; then
    rm -rf "$ABI_TEMPORARY_DIRECTORY"
  fi
  API_TEMPORARY_DIRECTORY=""
  ABI_TEMPORARY_DIRECTORY=""
  cleanup_baseline
  if (( BUILD_LOCK_ACQUIRED )); then
    taption_build_lock_release || true
    BUILD_LOCK_ACQUIRED=0
  fi
}

trap cleanup_verification_directories EXIT

verify_slice() {
  local artifact_root="$1" slice_name="$2" module_triple="$3"
  local framework="$artifact_root/$slice_name/$MODULE_NAME.framework"
  local module_directory="$framework/Modules/$MODULE_NAME.swiftmodule"
  [[ -f "$framework/$MODULE_NAME" ]] || { echo "Missing binary slice: $slice_name" >&2; exit 1; }
  [[ -f "$module_directory/$module_triple.swiftinterface" ]] || { echo "Missing public interface: $slice_name" >&2; exit 1; }
  [[ -f "$module_directory/$module_triple.api.json" ]] || { echo "Missing API descriptor: $slice_name" >&2; exit 1; }
  plutil -lint "$framework/Info.plist" >/dev/null
  otool -L "$framework/$MODULE_NAME" | grep -F "compatibility version $COMPATIBILITY_VERSION" >/dev/null
  otool -L "$framework/$MODULE_NAME" | grep -F "current version $CONTRACT_VERSION" >/dev/null
}

verify_binary_consumer() {
  local sdk_name="$1" target="$2" framework_parent="$3" sdk_path
  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  xcrun --sdk "$sdk_name" swiftc -typecheck -target "$target" -sdk "$sdk_path" \
    -F "$framework_parent" "$REPOSITORY_ROOT/$BINARY_CONSUMER_RELATIVE"
}

verify_public_interface_compatibility() {
  local sdk_name target slice_name sdk_path
  API_TEMPORARY_DIRECTORY="$(mktemp -d "${TMPDIR:-/tmp}/TaptionCutAnalysisAPI.XXXXXX")"
  while IFS=$'\t' read -r sdk_name target slice_name; do
    sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
    xcrun swift-api-digester \
      -dump-sdk -swift-only -avoid-location -avoid-tool-args \
      -module "$MODULE_NAME" -target "$target" -sdk "$sdk_path" \
      -F "$BASELINE_ARTIFACT/$slice_name" \
      -o "$API_TEMPORARY_DIRECTORY/$slice_name-v1.2.json"
    xcrun swift-api-digester \
      -dump-sdk -swift-only -avoid-location -avoid-tool-args \
      -module "$MODULE_NAME" -target "$target" -sdk "$sdk_path" \
      -F "$ARTIFACT_PATH/$slice_name" \
      -o "$API_TEMPORARY_DIRECTORY/$slice_name-v1.3.json"
    python3 - "$API_TEMPORARY_DIRECTORY/$slice_name-v1.2.json" "$API_TEMPORARY_DIRECTORY/$slice_name-v1.3.json" <<'PY'
import json
import pathlib
import sys

def public_signatures(path: str) -> set[tuple[object, ...]]:
    payload = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    signatures: set[tuple[object, ...]] = set()

    def visit(value: object, inherited_spi: bool = False) -> None:
        if isinstance(value, dict):
            is_spi = inherited_spi or bool(value.get("spi_group_names"))
            if (
                not is_spi
                and value.get("moduleName") == "TaptionCutAnalysisKit"
                and value.get("usr")
            ):
                signatures.add(
                    (
                        value.get("kind"),
                        value.get("declKind"),
                        value.get("usr"),
                        value.get("printedName"),
                        tuple(value.get("declAttributes", [])),
                    )
                )
            if not is_spi:
                for child in value.values():
                    visit(child, is_spi)
        elif isinstance(value, list):
            for child in value:
                visit(child, inherited_spi)

    visit(payload)
    return signatures

baseline = public_signatures(sys.argv[1])
candidate = public_signatures(sys.argv[2])
removed = sorted(baseline - candidate)
if removed:
    raise SystemExit(f"Public API compatibility failure; removed or changed={removed[:5]}")
PY
  done <<SLICES
iphoneos	arm64-apple-ios18.0	ios-arm64
iphonesimulator	arm64-apple-ios18.0-simulator	ios-arm64-simulator
macosx	arm64-apple-macos15.0	macos-arm64
SLICES
  rm -rf "$API_TEMPORARY_DIRECTORY"
  API_TEMPORARY_DIRECTORY=""
}

verify_macos_abi_substitution() {
  local sdk_path
  sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
  ABI_TEMPORARY_DIRECTORY="$(mktemp -d "${TMPDIR:-/tmp}/TaptionCutAnalysisABI.XXXXXX")"
  cat > "$ABI_TEMPORARY_DIRECTORY/main.swift" <<'SWIFT'
import Foundation
import TaptionCutAnalysisKit

let level = try CutAnalysisLevel(validating: 0)
precondition(level.rawValue == 0)
precondition(CutAnalysisLevel.allowedRange == -10...10)
let boundary = CutBoundary(frame: 90, timeSeconds: 3, kind: .hard, score: 1, minimumLevel: level)
let result = CutAnalysisResult(
    level: level,
    sourceFPS: 30,
    totalFrames: 300,
    decodedFrameCount: 300,
    candidateCount: 1,
    verifiedCount: 1,
    rejectedCount: 0,
    boundaries: [boundary],
    decodeSeconds: 1,
    featureExtractionSeconds: 0.75,
    candidateSeconds: 0.1,
    refinementSeconds: 0.1,
    verificationSeconds: 0.05,
    analysisSeconds: 0.25
)
precondition(result.detectedFrames == [90])
precondition(result.totalSeconds == 1.25)
let progress = CutAnalysisProgress(stage: .complete, completedUnits: 1, totalUnits: 1)
precondition(progress.fractionCompleted == 1)
let metadata = CutAnalysisSourceMetadata(sourceFPS: 30, totalFrames: 300, durationSeconds: 10)
precondition(metadata.totalFrames == 300)
let policy = CutAnalysisResourcePolicy(maximumCachedFrames: 3_000)
let analyzer = try TaptionCutAnalyzer(resourcePolicy: policy)
precondition(analyzer.resourcePolicy == policy)
let profile = try CutAnalysisProfile.bundled()
precondition(profile.profile(for: level).level == level)
let token = CutAnalysisCancellationToken()
token.cancel()
precondition(token.isCancelled)
let encoded = try JSONEncoder().encode(result)
let decoded = try JSONDecoder().decode(CutAnalysisResult.self, from: encoded)
precondition(decoded == result)
print("TAPTION_CUT_ANALYSIS_ABI_OK")
SWIFT
  xcrun --sdk macosx swiftc \
    -target arm64-apple-macos15.0 \
    -sdk "$sdk_path" \
    -F "$BASELINE_ARTIFACT/macos-arm64" \
    -framework "$MODULE_NAME" \
    "$ABI_TEMPORARY_DIRECTORY/main.swift" \
    -o "$ABI_TEMPORARY_DIRECTORY/consumer"
  DYLD_FRAMEWORK_PATH="$ARTIFACT_PATH/macos-arm64" "$ABI_TEMPORARY_DIRECTORY/consumer" \
    | grep -Fx TAPTION_CUT_ANALYSIS_ABI_OK >/dev/null
  rm -rf "$ABI_TEMPORARY_DIRECTORY"
  ABI_TEMPORARY_DIRECTORY=""
}

read_metadata() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$METADATA_PATH"
}

verify_embedded_metadata() {
  local framework_info key expected observed
  for framework_info in \
    "$ARTIFACT_PATH/ios-arm64/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/ios-arm64-simulator/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/macos-arm64/$MODULE_NAME.framework/Info.plist"
  do
    while IFS=$'\t' read -r key expected; do
      observed="$(/usr/libexec/PlistBuddy -c "Print :$key" "$framework_info")"
      [[ "$observed" == "$expected" ]] || { echo "Embedded metadata mismatch: $key" >&2; exit 1; }
    done <<VALUES
TaptionCutAnalysisKitContractVersion	$CONTRACT_VERSION
TaptionCutAnalysisKitContractTag	$CONTRACT_TAG
TaptionCutAnalysisKitSourceRevision	$SOURCE_REVISION
TaptionCutAnalysisKitSourceSetSHA256	$SOURCE_SET_SHA256
TaptionCutAnalysisKitProfileSHA256	$PROFILE_SHA256
TaptionCutAnalysisKitDistributionPolicySHA256	$POLICY_SHA256
TaptionCutAnalysisKitPackageProvenanceSHA256	$(read_metadata PackageProvenanceSHA256)
TaptionCutAnalysisKitAccuracyEvidenceSHA256	$(read_metadata AccuracyEvidenceSHA256)
TaptionCutAnalysisKitTimingEvidenceSHA256	$(read_metadata TimingEvidenceSHA256)
VALUES
  done
}

verify_existing() {
  local locked_revision
  collect_source_paths
  require_source_tag
  verify_frozen_source
  compute_hashes
  [[ -d "$ARTIFACT_PATH" ]] || { echo "Missing v1.3 XCFramework." >&2; exit 1; }
  [[ -f "$RUNTIME_MANIFEST" ]] || { echo "Missing v1.3 runtime manifest." >&2; exit 1; }
  cmp -s "$REPOSITORY_ROOT/$RUNTIME_MANIFEST_TEMPLATE_RELATIVE" "$RUNTIME_MANIFEST" || {
    echo "Runtime manifest differs from the sealed template." >&2
    exit 1
  }
  for lock in "$SOURCE_LOCK" "$PROFILE_LOCK" "$POLICY_LOCK" "$BINARY_LOCK" "$METADATA_PATH"; do
    [[ -f "$lock" ]] || { echo "Missing v1.3 lock: $lock" >&2; exit 1; }
  done
  locked_revision="$(read_metadata SourceRevision)"
  [[ "$locked_revision" == "$SOURCE_REVISION" ]] || { echo "Source revision metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata ContractVersion)" == "$CONTRACT_VERSION" ]] || { echo "Version metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata ContractTag)" == "$CONTRACT_TAG" ]] || { echo "Tag metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata SourceSetSHA256)" == "$SOURCE_SET_SHA256" ]] || { echo "Source hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata ProfileSHA256)" == "$PROFILE_SHA256" ]] || { echo "Profile hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata DistributionPolicySHA256)" == "$POLICY_SHA256" ]] || { echo "Distribution policy hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata PackageProvenanceSHA256)" == "$PACKAGE_PROVENANCE_SHA256" ]] || { echo "Package provenance hash metadata mismatch." >&2; exit 1; }
  [[ "$(read_metadata AccuracyEvidenceSHA256)" =~ ^[0-9a-f]{64}$ ]] || { echo "Accuracy evidence hash metadata is invalid." >&2; exit 1; }
  [[ "$(read_metadata TimingEvidenceSHA256)" =~ ^[0-9a-f]{64}$ ]] || { echo "Timing evidence hash metadata is invalid." >&2; exit 1; }
  (cd "$REPOSITORY_ROOT" && shasum -a 256 -c "$SOURCE_LOCK" && shasum -a 256 -c "$PROFILE_LOCK" && shasum -a 256 -c "$POLICY_LOCK")
  (cd "$OUTPUT_DIRECTORY" && shasum -a 256 -c "$(basename "$BINARY_LOCK")")
  verify_slice "$ARTIFACT_PATH" ios-arm64 arm64-apple-ios
  verify_slice "$ARTIFACT_PATH" ios-arm64-simulator arm64-apple-ios-simulator
  verify_slice "$ARTIFACT_PATH" macos-arm64 arm64-apple-macos
  verify_embedded_metadata
  verify_binary_consumer iphoneos arm64-apple-ios18.0 "$ARTIFACT_PATH/ios-arm64"
  verify_binary_consumer iphonesimulator arm64-apple-ios18.0-simulator "$ARTIFACT_PATH/ios-arm64-simulator"
  verify_binary_consumer macosx arm64-apple-macos15.0 "$ARTIFACT_PATH/macos-arm64"
  prepare_baseline_artifact
  verify_public_interface_compatibility
  verify_macos_abi_substitution
  cleanup_baseline
  printf 'VERIFIED_XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
  printf 'CONTRACT_TAG=%s\n' "$CONTRACT_TAG"
  printf 'SOURCE_REVISION=%s\n' "$SOURCE_REVISION"
}

source "$IOS_ROOT/Scripts/build_lock.sh"

if (( VERIFY_EXISTING )); then
  taption_build_lock_acquire
  BUILD_LOCK_ACQUIRED=1
  trap cleanup_verification_directories EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  verify_existing
  taption_build_lock_release
  BUILD_LOCK_ACQUIRED=0
  exit 0
fi

collect_source_paths
require_source_tag
verify_frozen_source
compute_hashes
validate_evidence

OUTPUT_PARENT="$(dirname "$OUTPUT_DIRECTORY")"
SCRATCH_DIRECTORY=""
SCRATCH_BUILD_DIRECTORY=""
STAGED_PACKAGE=""
SCRATCH_ARTIFACT=""
SCRATCH_MANIFEST=""

cleanup() {
  local exit_code=$?
  if (( PUBLISH_STARTED && ! PUBLISH_SUCCEEDED )) \
    && [[ -n "$PUBLISH_TOKEN" && -f "$PUBLISH_MARKER" ]] \
    && [[ "$(<"$PUBLISH_MARKER")" == "$PUBLISH_TOKEN" ]]
  then
    rm -rf "$OUTPUT_DIRECTORY"
  fi
  if [[ -n "$SCRATCH_DIRECTORY" && -d "$SCRATCH_DIRECTORY" && "$SCRATCH_DIRECTORY" == "$OUTPUT_PARENT/.${MODULE_NAME}.v1_3."* ]]; then
    rm -rf "$SCRATCH_DIRECTORY"
  fi
  cleanup_verification_directories
  return "$exit_code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ "$OUTPUT_DIRECTORY" != "/" && "$OUTPUT_DIRECTORY" != "$REPOSITORY_ROOT" && "$OUTPUT_DIRECTORY" != "$IOS_ROOT" ]] || {
  echo "Unsafe runtime output directory: $OUTPUT_DIRECTORY" >&2
  exit 1
}
[[ "$OUTPUT_DIRECTORY/" == "$REPOSITORY_ROOT/"* ]] || {
  echo "Runtime output must stay inside the repository: $OUTPUT_DIRECTORY" >&2
  exit 1
}
mkdir -p "$OUTPUT_PARENT"
taption_build_lock_acquire
BUILD_LOCK_ACQUIRED=1
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
prepare_baseline_artifact
[[ ! -e "$OUTPUT_DIRECTORY" ]] || { echo "Refusing to overwrite runtime package: $OUTPUT_DIRECTORY" >&2; exit 1; }
SCRATCH_DIRECTORY="$(mktemp -d "$OUTPUT_PARENT/.${MODULE_NAME}.v1_3.XXXXXX")"
SCRATCH_BUILD_DIRECTORY="$SCRATCH_DIRECTORY/build"
STAGED_PACKAGE="$SCRATCH_DIRECTORY/package"
SCRATCH_ARTIFACT="$STAGED_PACKAGE/$MODULE_NAME.xcframework"
SCRATCH_MANIFEST="$STAGED_PACKAGE/Package.swift"
mkdir -p "$SCRATCH_BUILD_DIRECTORY" "$STAGED_PACKAGE"

create_info_plist() {
  local path="$1" platform="$2" minimum_os="$3"
  plutil -create xml1 "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $MODULE_NAME" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.taption.cut-analysis-kit" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleName string $MODULE_NAME" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string FMWK" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $CONTRACT_VERSION" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 1" "$path"
  /usr/libexec/PlistBuddy -c "Add :MinimumOSVersion string $minimum_os" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" "$path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms:0 string $platform" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitContractVersion string $CONTRACT_VERSION" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitContractTag string $CONTRACT_TAG" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitSourceRevision string $SOURCE_REVISION" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitSourceSetSHA256 string $SOURCE_SET_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitProfileSHA256 string $PROFILE_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitDistributionPolicySHA256 string $POLICY_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitPackageProvenanceSHA256 string $PACKAGE_PROVENANCE_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitAccuracyEvidenceSHA256 string $ACCURACY_EVIDENCE_SHA256" "$path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitTimingEvidenceSHA256 string $TIMING_EVIDENCE_SHA256" "$path"
}

compile_slice() {
  local sdk_name="$1" target="$2" module_triple="$3" platform="$4" folder="$5" minimum_os="$6"
  local sdk_path slice_root framework module_directory
  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  slice_root="$SCRATCH_BUILD_DIRECTORY/$folder"
  framework="$slice_root/$MODULE_NAME.framework"
  module_directory="$framework/Modules/$MODULE_NAME.swiftmodule"
  mkdir -p "$module_directory"
  create_info_plist "$framework/Info.plist" "$platform" "$minimum_os"
  xcrun --sdk "$sdk_name" swiftc \
    -parse-as-library -target "$target" -sdk "$sdk_path" -language-mode 6 -O \
    -debug-prefix-map "$REPOSITORY_ROOT=." -file-prefix-map "$REPOSITORY_ROOT=." \
    -enable-library-evolution -emit-library -emit-module -module-name "$MODULE_NAME" \
    -emit-module-path "$module_directory/$module_triple.swiftmodule" \
    -emit-module-interface-path "$module_directory/$module_triple.swiftinterface" \
    -emit-api-descriptor-path "$module_directory/$module_triple.api.json" \
    -o "$framework/$MODULE_NAME" \
    -Xlinker -install_name -Xlinker "@rpath/$MODULE_NAME.framework/$MODULE_NAME" \
    -Xlinker -current_version -Xlinker "$CONTRACT_VERSION" \
    -Xlinker -compatibility_version -Xlinker "$COMPATIBILITY_VERSION" \
    "${SOURCE_FILES[@]}"
  python3 - "$module_directory/$module_triple.api.json" "$REPOSITORY_ROOT/" <<'PY'
import pathlib
import sys

descriptor = pathlib.Path(sys.argv[1])
source_prefix = sys.argv[2]
payload = descriptor.read_text(encoding="utf-8")
descriptor.write_text(
    payload.replace(source_prefix, "taption-source-root/"),
    encoding="utf-8",
)
PY
}

compile_slice iphoneos arm64-apple-ios18.0 arm64-apple-ios iPhoneOS ios-device 18.0
compile_slice iphonesimulator arm64-apple-ios18.0-simulator arm64-apple-ios-simulator iPhoneSimulator ios-simulator 18.0
compile_slice macosx arm64-apple-macos15.0 arm64-apple-macos MacOSX macos 15.0

xcodebuild -create-xcframework \
  -framework "$SCRATCH_BUILD_DIRECTORY/ios-device/$MODULE_NAME.framework" \
  -framework "$SCRATCH_BUILD_DIRECTORY/ios-simulator/$MODULE_NAME.framework" \
  -framework "$SCRATCH_BUILD_DIRECTORY/macos/$MODULE_NAME.framework" \
  -output "$SCRATCH_ARTIFACT"

cp "$REPOSITORY_ROOT/$RUNTIME_MANIFEST_TEMPLATE_RELATIVE" "$SCRATCH_MANIFEST"

(cd "$REPOSITORY_ROOT" && shasum -a 256 "${SOURCE_PATHS[@]}") > "$STAGED_PACKAGE/$(basename "$SOURCE_LOCK")"
(cd "$REPOSITORY_ROOT" && shasum -a 256 "$PROFILE_RELATIVE") > "$STAGED_PACKAGE/$(basename "$PROFILE_LOCK")"
(cd "$REPOSITORY_ROOT" && shasum -a 256 "${POLICY_PATHS[@]}") > "$STAGED_PACKAGE/$(basename "$POLICY_LOCK")"
(cd "$STAGED_PACKAGE" && find "$MODULE_NAME.xcframework" -type f -print | LC_ALL=C sort | while IFS= read -r file; do shasum -a 256 "$file"; done) > "$STAGED_PACKAGE/$(basename "$BINARY_LOCK")"

plutil -create xml1 "$STAGED_PACKAGE/$(basename "$METADATA_PATH")"
metadata="$STAGED_PACKAGE/$(basename "$METADATA_PATH")"
/usr/libexec/PlistBuddy -c "Add :ModuleName string $MODULE_NAME" "$metadata"
/usr/libexec/PlistBuddy -c "Add :ContractVersion string $CONTRACT_VERSION" "$metadata"
/usr/libexec/PlistBuddy -c "Add :CompatibilityVersion string $COMPATIBILITY_VERSION" "$metadata"
/usr/libexec/PlistBuddy -c "Add :ContractTag string $CONTRACT_TAG" "$metadata"
/usr/libexec/PlistBuddy -c "Add :SourceRevision string $SOURCE_REVISION" "$metadata"
/usr/libexec/PlistBuddy -c "Add :SourceSetSHA256 string $SOURCE_SET_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :ProfileSHA256 string $PROFILE_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :DistributionPolicySHA256 string $POLICY_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :PackageProvenanceSHA256 string $PACKAGE_PROVENANCE_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :AccuracyEvidenceSHA256 string $ACCURACY_EVIDENCE_SHA256" "$metadata"
/usr/libexec/PlistBuddy -c "Add :TimingEvidenceSHA256 string $TIMING_EVIDENCE_SHA256" "$metadata"

PUBLISH_TOKEN="$(uuidgen)"
printf '%s' "$PUBLISH_TOKEN" > "$STAGED_PACKAGE/.taption-cut-analysis-publish-token"
PUBLISH_MARKER="$OUTPUT_DIRECTORY/.taption-cut-analysis-publish-token"
[[ ! -e "$OUTPUT_DIRECTORY" ]] || { echo "Refusing to overwrite runtime package during publish: $OUTPUT_DIRECTORY" >&2; exit 1; }
PUBLISH_STARTED=1
python3 - "$STAGED_PACKAGE" "$OUTPUT_DIRECTORY" <<'PY'
import os
import pathlib
import sys

source = pathlib.Path(sys.argv[1])
destination = pathlib.Path(sys.argv[2])
for path in sorted(source.rglob("*")):
    if path.is_file() and not path.is_symlink():
        descriptor = os.open(path, os.O_RDONLY)
        try:
            os.fsync(descriptor)
        finally:
            os.close(descriptor)
for path in sorted(
    (entry for entry in source.rglob("*") if entry.is_dir()),
    key=lambda entry: len(entry.parts),
    reverse=True,
):
    descriptor = os.open(path, os.O_RDONLY)
    try:
        os.fsync(descriptor)
    finally:
        os.close(descriptor)
descriptor = os.open(source, os.O_RDONLY)
try:
    os.fsync(descriptor)
finally:
    os.close(descriptor)
os.rename(source, destination)
descriptor = os.open(destination.parent, os.O_RDONLY)
try:
    os.fsync(descriptor)
finally:
    os.close(descriptor)
PY

verify_existing
PUBLISH_SUCCEEDED=1
rm -f "$PUBLISH_MARKER"
python3 - "$OUTPUT_DIRECTORY" <<'PY'
import os
import pathlib
import sys

output = pathlib.Path(sys.argv[1])
for path in (output, output.parent):
    descriptor = os.open(path, os.O_RDONLY)
    try:
        os.fsync(descriptor)
    finally:
        os.close(descriptor)
PY
printf 'XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
printf 'CONTRACT_TAG=%s\n' "$CONTRACT_TAG"
printf 'SOURCE_REVISION=%s\n' "$SOURCE_REVISION"
