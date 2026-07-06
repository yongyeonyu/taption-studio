#!/usr/bin/env bash
set -euo pipefail

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
RUNNER_SCRIPT="${RUNNER_SCRIPT:-$IOS_ROOT/Scripts/run_connected_ipad_taption_ui_tests.py}"
TEST_FILTER="TaptionUITests/TaptionUITests/testSettingsPopupKeepsStableFrameAcrossCategories"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-settings-modal-unified-frame-proof}"
REPORT_DIR="${REPORT_DIR:-$IOS_ROOT/Reports/BetaDeviceTest/$RUN_ID}"
MANIFEST_PATH="${MANIFEST_PATH:-$REPORT_DIR/connected-ipad-taption-ui-tests.json}"
DRY_RUN="${DRY_RUN:-0}"

quote_command() {
  local first=1
  for part in "$@"; do
    if (( first == 0 )); then
      printf ' '
    fi
    printf '%q' "$part"
    first=0
  done
  printf '\n'
}

runner_command=(
  python3
  "$RUNNER_SCRIPT"
  --repo-root
  "$REPO_ROOT"
  --run-id
  "$RUN_ID"
  --report-dir
  "$REPORT_DIR"
  --manifest-path
  "$MANIFEST_PATH"
  --test-filter
  "$TEST_FILTER"
)

if [[ -n "${DEVICE_ID:-}" ]]; then
  runner_command+=(--device-id "$DEVICE_ID")
fi

if [[ "$DRY_RUN" == "1" ]]; then
  runner_command+=(--dry-run)
  echo "Runner command:"
  quote_command "${runner_command[@]}"
  exit 0
fi

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is required unless DRY_RUN=1." >&2
  exit 2
fi

set +e
"${runner_command[@]}"
runner_status=$?
set -e

if [[ ! -f "$MANIFEST_PATH" ]]; then
  echo "Settings modal proof manifest missing: $MANIFEST_PATH" >&2
  if (( runner_status != 0 )); then
    exit "$runner_status"
  fi
  exit 4
fi

set +e
python3 - "$MANIFEST_PATH" "$TEST_FILTER" "$runner_status" <<'PY'
import json
import sys
from pathlib import Path

manifest_path = Path(sys.argv[1])
expected_filter = sys.argv[2]
runner_status = int(sys.argv[3])

payload = json.loads(manifest_path.read_text(encoding="utf-8"))
failures = []

if runner_status != 0:
    failures.append(f"runner_exit_code={runner_status}")
if payload.get("status") != "passed":
    failures.append(f"status={payload.get('status')}")
if payload.get("dry_run"):
    failures.append("dry_run_manifest_cannot_close_proof")
if payload.get("connected_ipad_present") is not True:
    failures.append("connected_ipad_present_not_true")
if payload.get("simulator_substituted") is not False:
    failures.append("simulator_substituted_not_false")
if payload.get("command_available") is not True:
    failures.append("command_unavailable")
if payload.get("xcodebuild_exit_code") != 0:
    failures.append(f"xcodebuild_exit_code={payload.get('xcodebuild_exit_code')}")
if expected_filter not in payload.get("test_filters", []):
    failures.append("settings_stable_frame_filter_missing")

preflight_status = payload.get("automation_preflight_status")
automation_mode_status = payload.get("automation_mode_status")

if failures:
    print(
        "Settings modal unified-frame proof gate failed: "
        + ", ".join(failures),
        file=sys.stderr,
    )
    print(f"manifest={manifest_path}", file=sys.stderr)
    print(f"automation_preflight_status={preflight_status}", file=sys.stderr)
    print(f"automation_mode_status={automation_mode_status}", file=sys.stderr)
    sys.exit(4)

print("Settings modal unified-frame proof gate accepted.")
print(f"manifest={manifest_path}")
print(f"automation_preflight_status={preflight_status}")
print(f"automation_mode_status={automation_mode_status}")
PY
validation_status=$?
set -e

if (( validation_status != 0 )); then
  if (( runner_status != 0 )); then
    exit "$runner_status"
  fi
  exit "$validation_status"
fi

exit 0
