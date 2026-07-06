#!/usr/bin/env bash
# Slice-0 screenshot-diff gate for the NLE render-engine restructure.
#
# Captures the app screenshot via the existing capture_simulator_snapshot.sh
# (unmodified) and pixel-compares it against a per-scenario baseline with
# compare_screenshots.py. Every visual surface migration slice runs this gate
# before its legacy render path may be deleted (pixel parity acceptance bar).
#
# Usage:
#   SCENARIO=editor_default Scripts/run_screenshot_diff_gate.sh
#   UPDATE_BASELINE=1 SCENARIO=editor_default Scripts/run_screenshot_diff_gate.sh
#
# Env:
#   SCENARIO           scenario key used for baseline/candidate names
#                      (default: editor_default)
#   BASELINE_DIR       baseline storage (default: Reports/ScreenshotDiff/baselines)
#   OUTPUT_DIR         run artifacts (default: Reports/ScreenshotDiff)
#   UPDATE_BASELINE=1  promote the fresh capture to be the new baseline
#   TOLERANCE          per-channel tolerance (default 0)
#   MAX_DIFF_RATIO     allowed differing-pixel fraction (default 0.0)
#   SIMULATOR_NAME     forwarded to capture_simulator_snapshot.sh
#   SKIP_CAPTURE=1     compare an existing CANDIDATE_PATH instead of capturing
#   CANDIDATE_PATH     candidate PNG when SKIP_CAPTURE=1
#
# Exit codes: 0 pass / 1 pixel diff beyond gate / 2 setup, capture, or decode error
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCENARIO="${SCENARIO:-editor_default}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/ScreenshotDiff}"
BASELINE_DIR="${BASELINE_DIR:-$OUTPUT_DIR/baselines}"
TOLERANCE="${TOLERANCE:-0}"
MAX_DIFF_RATIO="${MAX_DIFF_RATIO:-0.0}"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

safe_scenario="$(printf '%s' "$SCENARIO" | tr -c '[:alnum:]_.-' '_')"
baseline_path="$BASELINE_DIR/${safe_scenario}.png"
run_dir="$OUTPUT_DIR/runs/${TIMESTAMP}-${safe_scenario}"
candidate_path="${CANDIDATE_PATH:-$run_dir/candidate.png}"

mkdir -p "$BASELINE_DIR" "$run_dir"

if [[ "${SKIP_CAPTURE:-0}" != "1" ]]; then
  SNAPSHOT_DIR="$run_dir" \
  SNAPSHOT_PATH="$run_dir/full.png" \
  APP_SNAPSHOT_PATH="$candidate_path" \
    "$ROOT_DIR/Scripts/capture_simulator_snapshot.sh"
fi

if [[ ! -f "$candidate_path" ]]; then
  echo "Candidate screenshot missing: $candidate_path" >&2
  exit 2
fi

if [[ "${UPDATE_BASELINE:-0}" == "1" ]]; then
  cp "$candidate_path" "$baseline_path"
  echo "Baseline updated: $baseline_path (scenario: $SCENARIO)"
  exit 0
fi

if [[ ! -f "$baseline_path" ]]; then
  echo "No baseline for scenario '$SCENARIO' at $baseline_path" >&2
  echo "Run once with UPDATE_BASELINE=1 to record it." >&2
  exit 2
fi

report_path="$run_dir/report.json"
diff_path="$run_dir/diff.png"

set +e
python3 "$ROOT_DIR/Scripts/compare_screenshots.py" \
  "$baseline_path" \
  "$candidate_path" \
  --tolerance "$TOLERANCE" \
  --max-diff-ratio "$MAX_DIFF_RATIO" \
  --report "$report_path" \
  --diff-output "$diff_path"
status=$?
set -e

echo "Screenshot diff report: $report_path"
if [[ $status -eq 1 ]]; then
  echo "PIXEL PARITY GATE FAILED (scenario: $SCENARIO). Diff highlight: $diff_path" >&2
fi
exit $status
