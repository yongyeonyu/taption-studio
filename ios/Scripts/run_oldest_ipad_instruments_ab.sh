#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVICE_ID="${DEVICE_ID:-}"
MEDIA_PATH="${MEDIA_PATH:-}"
SUBTITLE_PATH="${SUBTITLE_PATH:-}"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-oldest-ipad-instruments-ab}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/Instruments/$RUN_ID}"
TRACE_SECONDS="${TRACE_SECONDS:-40}"
APP_PLAN_START_DELAY_SECONDS="${APP_PLAN_START_DELAY_SECONDS:-12}"
ALLOW_NON_OLDEST_DEVICE="${ALLOW_NON_OLDEST_DEVICE:-0}"
OLDEST_PRODUCT_TYPES="${OLDEST_PRODUCT_TYPES:-iPad7,11 iPad7,12}"
LANES="${LANES-baseline candidate}"

if [[ -z "$DEVICE_ID" || -z "$MEDIA_PATH" || -z "$SUBTITLE_PATH" ]]; then
  echo "DEVICE_ID, MEDIA_PATH and SUBTITLE_PATH are required." >&2
  exit 2
fi
if [[ ! -f "$MEDIA_PATH" || ! -f "$SUBTITLE_PATH" ]]; then
  echo "Media or subtitle fixture is missing." >&2
  exit 2
fi
if [[ "$ALLOW_NON_OLDEST_DEVICE" != "0" && "$ALLOW_NON_OLDEST_DEVICE" != "1" ]]; then
  echo "ALLOW_NON_OLDEST_DEVICE must be 0 or 1." >&2
  exit 2
fi

mkdir -p "$REPORT_DIR"
DETAILS_LOG="$REPORT_DIR/device-details.log"
LOCK_LOG="$REPORT_DIR/device-lock-state.log"
xcrun devicectl device info details --device "$DEVICE_ID" >"$DETAILS_LOG" 2>&1
xcrun devicectl device info lockState --device "$DEVICE_ID" >"$LOCK_LOG" 2>&1
if grep -q 'passcodeRequired: true' "$LOCK_LOG"; then
  echo "Device is locked; unlock it before Instruments capture." >&2
  exit 3
fi

PRODUCT_TYPE="$(sed -n 's/.*productType: //p' "$DETAILS_LOG" | head -1 | tr -d '[:space:]')"
HARDWARE_UDID="$(sed -n 's/.*udid: //p' "$DETAILS_LOG" | head -1 | tr -d '[:space:]')"
DEVICE_NAME="$(sed -n 's/.*name: //p' "$DETAILS_LOG" | head -1 | sed 's/[[:space:]]*$//')"
if [[ -z "$PRODUCT_TYPE" || -z "$HARDWARE_UDID" || -z "$DEVICE_NAME" ]]; then
  echo "Could not resolve product type, hardware UDID or device name." >&2
  exit 3
fi

IS_OLDEST=0
for oldest in $OLDEST_PRODUCT_TYPES; do
  if [[ "$PRODUCT_TYPE" == "$oldest" ]]; then IS_OLDEST=1; fi
done
if [[ "$IS_OLDEST" != "1" && "$ALLOW_NON_OLDEST_DEVICE" != "1" ]]; then
  echo "Refusing completion capture on non-oldest device $PRODUCT_TYPE. Use ALLOW_NON_OLDEST_DEVICE=1 for rehearsal only." >&2
  exit 4
fi

INSTRUMENTS_ONLINE=0
for _attempt in 1 2 3; do
  xcrun devicectl device info lockState --device "$DEVICE_ID" >/dev/null 2>&1 || true
  if xcrun xctrace list devices | sed -n '/== Devices ==/,/== Devices Offline ==/p' | grep -Fq "$HARDWARE_UDID"; then
    INSTRUMENTS_ONLINE=1
    break
  fi
  sleep 2
done
if [[ "$INSTRUMENTS_ONLINE" != "1" ]]; then
  echo "Instruments does not list the iPad online: $HARDWARE_UDID" >&2
  exit 5
fi

record_lane() {
  local label="$1"
  local render_spine="$2"
  local lane_dir="$REPORT_DIR/$label"
  local trace="$lane_dir/taption-$label.trace"
  local processes_json="$lane_dir/processes.json"
  mkdir -p "$lane_dir"
  rm -rf "$trace"

  xcrun devicectl device process terminate \
    --device "$DEVICE_ID" \
    com.taption.studio >/dev/null 2>&1 || true
  sleep 1

  DEVICE_ID="$DEVICE_ID" \
    SKIP_BUILD=1 \
    TEST_PLAN=nle_playback \
    MEDIA_PATH="$MEDIA_PATH" \
    SUBTITLE_PATH="$SUBTITLE_PATH" \
    STAGE_DENSE_SUBTITLE=1 \
    DENSE_SUBTITLE_COUNT=320 \
    START_DELAY_SECONDS="$APP_PLAN_START_DELAY_SECONDS" \
    AISS_NLE_RENDER_SPINE="$render_spine" \
    AISS_NLE_REACTIVE_BODY_TRACE=1 \
    RUN_ID="$RUN_ID-$label" \
    REPORT_DIR="$lane_dir/beta-device-test" \
    VISUAL_SNAPSHOTS=0 \
    ANALYZE_BETA_DEVICE_TEST=0 \
    "$ROOT_DIR/Scripts/run_beta_device_test.sh" >"$lane_dir/driver.log" 2>&1 &
  local driver_pid=$!

  local app_pid=""
  for _attempt in $(seq 1 30); do
    if xcrun devicectl device info processes \
      --device "$DEVICE_ID" \
      --json-output "$processes_json" \
      --quiet >/dev/null 2>&1; then
      app_pid="$(python3 - "$processes_json" <<'PY'
import json
import sys
from pathlib import Path

payload = json.loads(Path(sys.argv[1]).read_text())
for process in payload.get("result", {}).get("runningProcesses", []):
    if "Taption.app/Taption" in str(process.get("executable", "")):
        print(process.get("processIdentifier", ""))
        break
PY
)"
    fi
    if [[ -n "$app_pid" ]]; then break; fi
    if ! kill -0 "$driver_pid" 2>/dev/null; then break; fi
    sleep 1
  done
  if [[ -z "$app_pid" ]]; then
    wait "$driver_pid" || true
    echo "$label could not resolve the launched Taption PID." >&2
    exit 6
  fi

  xcrun xctrace record --quiet \
    --template SwiftUI \
    --device "$DEVICE_NAME" \
    --attach "$app_pid" \
    --time-limit "${TRACE_SECONDS}s" \
    --output "$trace" >"$lane_dir/xctrace-record.log" 2>&1 &
  local trace_pid=$!

  set +e
  wait "$driver_pid"
  local driver_status=$?
  wait "$trace_pid"
  local trace_status=$?
  set -e

  if [[ "$driver_status" != "0" || "$trace_status" != "0" || ! -d "$trace" ]]; then
    echo "$label capture failed: driver=$driver_status trace=$trace_status" >&2
    exit 6
  fi
  python3 "$ROOT_DIR/Scripts/analyze_instruments_trace.py" \
    "$trace" --output "$lane_dir/analysis.json" >"$lane_dir/analysis.stdout.json"
}

for lane in $LANES; do
  case "$lane" in
    baseline) record_lane baseline 0 ;;
    candidate) record_lane candidate 1 ;;
    *) echo "LANES accepts only baseline and candidate." >&2; exit 2 ;;
  esac
done

if [[ ! -f "$REPORT_DIR/baseline/analysis.json" || ! -f "$REPORT_DIR/candidate/analysis.json" ]]; then
  echo "Partial capture complete; both analysis files are required before A/B summary."
  echo "report=$REPORT_DIR"
  exit 0
fi

python3 - "$REPORT_DIR" "$IS_OLDEST" <<'PY'
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
baseline = json.loads((root / "baseline" / "analysis.json").read_text())
candidate = json.loads((root / "candidate" / "analysis.json").read_text())
same_device = baseline["info"]["device_udid"] == candidate["info"]["device_udid"]
summary = {
    "status": "measured_oldest_device" if sys.argv[2] == "1" else "rehearsal_non_oldest_device",
    "same_device": same_device,
    "device_model": candidate["info"]["device_model"],
    "baseline": baseline,
    "candidate": candidate,
    "delta": {
        "sampled_cpu_percent": round(candidate["time_profile"]["sampled_cpu_percent"] - baseline["time_profile"]["sampled_cpu_percent"], 3),
        "sampled_main_thread_cpu_percent": round(candidate["time_profile"]["sampled_main_thread_cpu_percent"] - baseline["time_profile"]["sampled_main_thread_cpu_percent"], 3),
        "swiftui_update_count": candidate["swiftui_updates"]["count"] - baseline["swiftui_updates"]["count"],
        "hitch_count": candidate["hitches"]["count"] - baseline["hitches"]["count"],
        "potential_hang_count": candidate["potential_hangs"]["count"] - baseline["potential_hangs"]["count"],
    },
    "completion_gate_closed": False,
    "completion_gate_reason": "Requires oldest-device trace plus retained scrub FPS/hitch signpost comparison and manual open/playback smoothness review.",
}
failures = []
if summary["delta"]["sampled_cpu_percent"] >= 0:
    failures.append("candidate_sampled_cpu_not_lower")
if summary["delta"]["sampled_main_thread_cpu_percent"] >= 0:
    failures.append("candidate_main_thread_cpu_not_lower")
if summary["delta"]["swiftui_update_count"] > 0:
    failures.append("candidate_swiftui_updates_increased")
if summary["delta"]["hitch_count"] > 0:
    failures.append("candidate_hitches_increased")
if candidate["potential_hangs"]["count"] > 0:
    failures.append("candidate_potential_hang_present")
summary["instruments_improvement_passed"] = not failures
summary["instruments_improvement_failures"] = failures
(root / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
print(root / "summary.json")
PY

echo "report=$REPORT_DIR"
