#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-video-analysis-device}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
ANALYSIS_PATH="$REPORT_DIR/video-analysis-device-analysis.json"
RUNTIME_LOCK="$ROOT_DIR/Packages/TaptionCutAnalysisRuntime/TaptionCutAnalysisKit.lock.plist"
runtime_version="$(plutil -extract ContractVersion raw -o - "$RUNTIME_LOCK")"
runtime_contract_tag="$(plutil -extract ContractTag raw -o - "$RUNTIME_LOCK")"
runtime_source_revision="$(plutil -extract SourceRevision raw -o - "$RUNTIME_LOCK")"

export RUN_ID
export REPORT_DIR
export SCHEME="${SCHEME:-Taption Tests}"
export BUNDLE_ID="${BUNDLE_ID:-com.taption.studio.tests}"
export TEST_PLAN=video_analysis
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-video-analysis.jsonl}"
export DURATION_SECONDS="${DURATION_SECONDS:-60}"
export START_DELAY_SECONDS="${START_DELAY_SECONDS:-4}"
export STAGE_PAIRED_SUBTITLE=1
export VISUAL_SNAPSHOTS=1
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-900}"
export PROOF_LOG_COPY_TIMEOUT_SECONDS="${PROOF_LOG_COPY_TIMEOUT_SECONDS:-30}"
export AUTOMATION_LOG_COPY_TIMEOUT_SECONDS="${AUTOMATION_LOG_COPY_TIMEOUT_SECONDS:-90}"
export AUTOMATION_LOG_STABLE_COPY=1
export ANALYZE_BETA_DEVICE_TEST=0
export TERMINATE_AFTER_TEST=1
export AISS_FORCE_NLE_MULTICLIP_FIXTURE="${AISS_FORCE_NLE_MULTICLIP_FIXTURE:-1}"
export AISS_FORCE_VIDEO_ANALYSIS_POPUP=1

set +e
"$ROOT_DIR/Scripts/run_beta_device_test.sh"
device_status=$?
set -e

latest_log="$REPORT_DIR/automation-latest.jsonl"
input_log="$REPORT_DIR/automation-input.jsonl"
log_package="$(find "$REPORT_DIR/device-test-output" -type f \( -name 'FINALiERLogs-*.txt.gz' -o -name 'FINALiERLogs-*.txt' -o -name 'TaptionLogs-*.txt.gz' -o -name 'TaptionLogs-*.txt' \) -print 2>/dev/null | sort | tail -1)"

analysis_status=0
analyzer_args=(
  --latest "$latest_log"
  --log-package "$log_package"
  --output "$ANALYSIS_PATH"
  --expected-runtime-version "${EXPECTED_CUT_RUNTIME_VERSION:-$runtime_version}"
  --expected-runtime-contract-tag "${EXPECTED_CUT_RUNTIME_CONTRACT_TAG:-$runtime_contract_tag}"
  --expected-runtime-source-revision "${EXPECTED_CUT_RUNTIME_SOURCE_REVISION:-$runtime_source_revision}"
)
if [[ -s "$input_log" ]]; then
  analyzer_args+=(--input "$input_log")
fi
# Cut-boundary accuracy gate (ACTION_ITEMS R5 step 3): when a ground-truth
# fixture exists, hand it to the analyzer. The analyzer itself SKIPS unless the
# run's video id has an entry in the fixture, and fails closed when it does.
BOUNDARY_GROUND_TRUTH="${BOUNDARY_GROUND_TRUTH:-$ROOT_DIR/Scripts/fixtures/cut_boundary_ground_truth.json}"
if [[ -s "$BOUNDARY_GROUND_TRUTH" ]]; then
  analyzer_args+=(
    --boundary-ground-truth "$BOUNDARY_GROUND_TRUTH"
    --boundary-tolerance-ms "${BOUNDARY_TOLERANCE_MS:-40}"
    --boundary-over-detection-threshold "${BOUNDARY_OVER_DETECTION_THRESHOLD:-0}"
  )
  if [[ "${BOUNDARY_REQUIRE_EXACT_FRAMES:-0}" == "1" ]]; then
    analyzer_args+=(--require-exact-boundary-frames)
  fi
fi
if [[ -s "$latest_log" && -n "$log_package" && -s "$log_package" ]]; then
  python3 "$ROOT_DIR/Scripts/analyze_video_analysis_device_test.py" "${analyzer_args[@]}" \
    | tee "$REPORT_DIR/video-analysis-device-analysis.txt" || analysis_status=$?
else
  echo "missing proof artifact: latest=$latest_log package=${log_package:-missing}" >&2
  analysis_status=6
fi

echo "report_dir=$REPORT_DIR"
echo "analysis=$ANALYSIS_PATH"
echo "log_package=${log_package:-missing}"
echo "screenshots=$REPORT_DIR/device-test-output"

if [[ "$device_status" -ne 0 ]]; then
  exit "$device_status"
fi
if [[ "$analysis_status" -ne 0 ]]; then
  exit "$analysis_status"
fi
