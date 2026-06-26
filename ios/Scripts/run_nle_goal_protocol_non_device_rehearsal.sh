#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$ROOT_DIR/.." && pwd)"
LOG_DIR="$ROOT_DIR/Reports/Logs"
RUN_ID="${TAPTION_NLE_FULL_NON_DEVICE_RUN_ID:-nle-goal-full-non-device}"
RUN_UI_DRIFT="${RUN_UI_DRIFT:-1}"
MANIFEST_PATH="${TAPTION_NLE_FULL_NON_DEVICE_MANIFEST_PATH:-$LOG_DIR/$RUN_ID-manifest.json}"
PREFLIGHT_LOG_PATH="$LOG_DIR/$RUN_ID-preflight.log"

mkdir -p "$LOG_DIR"

TAPTION_NLE_GOAL_PREFLIGHT_RUN_ID="$RUN_ID" \
RUN_GENERIC_BUILD=1 \
RUN_TIMELINE_REHEARSAL=1 \
RUN_AV1_REHEARSAL=1 \
RUN_UI_DRIFT="$RUN_UI_DRIFT" \
  "$ROOT_DIR/Scripts/run_nle_goal_protocol_preflight.sh" \
  >"$PREFLIGHT_LOG_PATH" 2>&1

git_sha="$(git -C "$REPO_ROOT" rev-parse HEAD)"
timeline_manifest="$LOG_DIR/$RUN_ID-timeline-suite-manifest.json"
av1_manifest="$LOG_DIR/$RUN_ID-av1-manifest.json"
generic_build_log="$LOG_DIR/$RUN_ID-generic-ios-build.log"

python3 - "$MANIFEST_PATH" "$RUN_ID" "$git_sha" "$RUN_UI_DRIFT" "$PREFLIGHT_LOG_PATH" "$generic_build_log" "$timeline_manifest" "$av1_manifest" <<'PY'
import json
import pathlib
import hashlib
import sys

manifest_path = pathlib.Path(sys.argv[1])
run_id = sys.argv[2]
git_sha = sys.argv[3]
run_ui_drift = sys.argv[4] == "1"
preflight_log = pathlib.Path(sys.argv[5])
generic_build_log = pathlib.Path(sys.argv[6])
timeline_manifest = pathlib.Path(sys.argv[7])
av1_manifest = pathlib.Path(sys.argv[8])

missing = [
    str(path)
    for path in [preflight_log, generic_build_log, timeline_manifest, av1_manifest]
    if not path.exists()
]
if missing:
    raise SystemExit(f"missing expected rehearsal proof files: {missing}")

def proof_file(path: pathlib.Path) -> dict:
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    return {
        "path": str(path),
        "sha256": digest,
        "size_bytes": path.stat().st_size,
    }

proof_files = {
    "preflight_log": proof_file(preflight_log),
    "generic_build_log": proof_file(generic_build_log),
    "timeline_suite_manifest": proof_file(timeline_manifest),
    "av1_rehearsal_manifest": proof_file(av1_manifest),
}

manifest = {
    "run_id": run_id,
    "git_sha": git_sha,
    "scope_kind": "full_non_device_goal_rehearsal",
    "is_real_device_proof": False,
    "includes_goal_preflight": True,
    "includes_generic_ios_build": True,
    "includes_timeline_rehearsal": True,
    "includes_timeline_ui_drift": run_ui_drift,
    "includes_av1_rehearsal": True,
    "preflight_log": str(preflight_log),
    "generic_build_log": str(generic_build_log),
    "timeline_suite_manifest": str(timeline_manifest),
    "av1_rehearsal_manifest": str(av1_manifest),
    "proof_files": proof_files,
    "proof_boundary": [
        "non-device proof only",
        "does not prove connected-iPad 120Hz behavior",
        "does not prove real-device CPU, thermal, blur, jitter, or keyboard behavior",
        "does not approve software-codec release readiness",
    ],
}
manifest_path.parent.mkdir(parents=True, exist_ok=True)
manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
PY

echo "NLE full non-device goal rehearsal passed"
echo "run_id: $RUN_ID"
echo "ui_drift: $RUN_UI_DRIFT"
echo "manifest: $MANIFEST_PATH"
echo "logs: $LOG_DIR/$RUN_ID-*"
