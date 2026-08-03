#!/usr/bin/env bash
set -euo pipefail

# Retrieve the Taption Tests unified run store from a connected iPad WITHOUT
# owner involvement (KPD-151 slice 5).
#
# The app mirrors every beta device-test run into a stable, pull-friendly store
# (KPD-151 slice 2, ios/Taption/test/BetaDeviceTestRunStore.swift):
#
#   Documents/TaptionTests/index.jsonl            one JSON line per run
#   Documents/TaptionTests/Runs/<run_id>/         mirrored artifacts
#   Documents/TaptionTests/Runs/<run_id>/run.json manifest (files[].md5 etc.)
#
# This script pulls index.jsonl plus the selected run director(ies) via
# `xcrun devicectl`, using the same appDataContainer / com.taption.studio domain
# idiom as run_beta_device_test.sh, then verifies integrity (recompute each
# manifest md5, KPD-149) and runs the zero-execution gate (a 0-assertion run is
# never a PASS) via taption_tests_run_store.py.
#
# Usage:
#   Scripts/pull_taption_tests_runs.sh --latest
#   Scripts/pull_taption_tests_runs.sh --run-id <run_id>
#   Scripts/pull_taption_tests_runs.sh --all
#   Scripts/pull_taption_tests_runs.sh --list
#   DEVICE_ID=<id> Scripts/pull_taption_tests_runs.sh --latest
#
# Flags:
#   --run-id <id>     pull exactly this run
#   --latest          pull the most recent run (greatest started_at in index)
#   --all             pull every run listed in index.jsonl
#   --list            pull + print index.jsonl only (no run directories)
#   --device <id>     target device (else DEVICE_ID env, else auto-detect a
#                     single connected device)
#   --reports-dir <p> local landing dir (default ios/Reports/TaptionTests)
#   --index-file <p>  use this local index.jsonl instead of pulling it (offline
#                     re-resolve / re-verify; also drives --print-commands)
#   --min-executed <n> executed-unit floor for the zero-execution gate (default 1)
#   --print-commands  resolve the plan and print the devicectl command contract
#                     as JSON, then exit — no device, Xcode, or filesystem work
#   -h | --help       this help
#
# Exit codes: 0 ok / empty store; 1 verification or incomplete-pull failure;
#             2 usage or device-resolution error; 3 device locked;
#             4 app container not found.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_STORE_PY="$ROOT_DIR/Scripts/taption_tests_run_store.py"

BUNDLE_ID="${BUNDLE_ID:-com.taption.studio}"
DOMAIN_TYPE="appDataContainer"
REMOTE_ROOT="Documents/TaptionTests"
INDEX_FILENAME="index.jsonl"
REPORTS_DIR="${REPORTS_DIR:-$ROOT_DIR/Reports/TaptionTests}"
MIN_EXECUTED="${MIN_EXECUTED:-1}"
DEVICE_ID="${DEVICE_ID:-}"
INDEX_FILE=""
PRINT_COMMANDS=0
SELECT=""
RUN_ID=""

usage() {
  sed -n '3,45p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

set_select() {
  local next="$1"
  if [[ -n "$SELECT" ]]; then
    echo "choose exactly one of --run-id / --latest / --all / --list" >&2
    exit 2
  fi
  SELECT="$next"
}

# A run_id names a local directory and a remote subdirectory, so reject any
# value that could escape either (path separators, dot-dot, leading dot, or
# exotic chars). Real run_ids are timestamps (20260711T045500Z) or explicit
# tokens like kpd151-demo.01.
run_id_is_safe() {
  local rid="$1"
  case "$rid" in
    ""|*/*|*..*|.*) return 1 ;;
    *[!A-Za-z0-9._-]*) return 1 ;;
  esac
  return 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --run-id)
      set_select one
      RUN_ID="${2:-}"
      [[ -z "$RUN_ID" ]] && { echo "--run-id requires a value" >&2; exit 2; }
      shift 2
      ;;
    --latest) set_select latest; shift ;;
    --all) set_select all; shift ;;
    --list) set_select list; shift ;;
    --device)
      DEVICE_ID="${2:-}"
      [[ -z "$DEVICE_ID" ]] && { echo "--device requires a value" >&2; exit 2; }
      shift 2
      ;;
    --reports-dir)
      REPORTS_DIR="${2:-}"
      [[ -z "$REPORTS_DIR" ]] && { echo "--reports-dir requires a value" >&2; exit 2; }
      shift 2
      ;;
    --index-file)
      INDEX_FILE="${2:-}"
      [[ -z "$INDEX_FILE" ]] && { echo "--index-file requires a value" >&2; exit 2; }
      shift 2
      ;;
    --min-executed)
      MIN_EXECUTED="${2:-}"
      [[ -z "$MIN_EXECUTED" ]] && { echo "--min-executed requires a value" >&2; exit 2; }
      shift 2
      ;;
    --print-commands) PRINT_COMMANDS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$SELECT" ]]; then
  echo "choose exactly one of --run-id / --latest / --all / --list" >&2
  exit 2
fi

if [[ "$SELECT" == "one" ]] && ! run_id_is_safe "$RUN_ID"; then
  echo "unsafe --run-id (no path separators, dot-dot, or leading dot): $RUN_ID" >&2
  exit 2
fi

# Resolve the target run_ids offline when an index is available (an explicit
# --index-file, or --select one which needs none). Used by the pull loop and by
# the --print-commands contract.
resolve_run_ids_offline() {
  RESOLVED_RUN_IDS=()
  local list_args=(list-run-ids)
  case "$SELECT" in
    one)
      RESOLVED_RUN_IDS=("$RUN_ID")
      return 0
      ;;
    list)
      return 0
      ;;
    all|latest)
      [[ -z "$INDEX_FILE" ]] && return 0
      list_args+=(--index "$INDEX_FILE" --select "$SELECT")
      ;;
  esac
  local line
  while IFS= read -r line; do
    [[ -n "$line" ]] && RESOLVED_RUN_IDS+=("$line")
  done < <(python3 "$RUN_STORE_PY" "${list_args[@]}")
}

# --- Dry-run: print the resolved devicectl command contract as JSON. ---------
if [[ "$PRINT_COMMANDS" == "1" ]]; then
  DEVICE_ID="${DEVICE_ID:-<device-id>}"
  resolve_run_ids_offline
  RUN_IDS_NL=""
  for rid in "${RESOLVED_RUN_IDS[@]:-}"; do
    [[ -z "$rid" ]] && continue
    RUN_IDS_NL+="$rid"$'\n'
  done
  PC_DEVICE_ID="$DEVICE_ID" \
  PC_BUNDLE_ID="$BUNDLE_ID" \
  PC_DOMAIN_TYPE="$DOMAIN_TYPE" \
  PC_REPORTS_DIR="$REPORTS_DIR" \
  PC_REMOTE_ROOT="$REMOTE_ROOT" \
  PC_INDEX_FILENAME="$INDEX_FILENAME" \
  PC_SELECT="$SELECT" \
  PC_MIN_EXECUTED="$MIN_EXECUTED" \
  PC_RUN_IDS="$RUN_IDS_NL" \
  python3 <<'PY'
import json
import os


def copy_from_argv(device, domain_type, bundle_id, source, destination):
    return [
        "xcrun", "devicectl", "device", "copy", "from",
        "--device", device,
        "--domain-type", domain_type,
        "--domain-identifier", bundle_id,
        "--source", source,
        "--destination", destination,
    ]


device = os.environ["PC_DEVICE_ID"]
bundle_id = os.environ["PC_BUNDLE_ID"]
domain_type = os.environ["PC_DOMAIN_TYPE"]
reports_dir = os.environ["PC_REPORTS_DIR"]
remote_root = os.environ["PC_REMOTE_ROOT"]
index_filename = os.environ["PC_INDEX_FILENAME"]
select = os.environ["PC_SELECT"]
run_ids = [r for r in os.environ["PC_RUN_IDS"].splitlines() if r]

index_remote = f"{remote_root}/{index_filename}"
index_local = f"{reports_dir}/{index_filename}"
runs = []
for run_id in run_ids:
    remote_source = f"{remote_root}/Runs/{run_id}"
    staging = f"{reports_dir}/.{run_id}.partial"
    final = f"{reports_dir}/{run_id}"
    runs.append({
        "run_id": run_id,
        "remote_source": remote_source,
        "staging_destination": staging,
        "final_destination": final,
        "copy_from_argv": copy_from_argv(
            device, domain_type, bundle_id, remote_source, staging
        ),
    })

plan = {
    "device_id": device,
    "bundle_id": bundle_id,
    "domain_type": domain_type,
    "reports_dir": reports_dir,
    "remote_root": remote_root,
    "select": select,
    "min_executed": int(os.environ["PC_MIN_EXECUTED"]),
    "index": {
        "remote_source": index_remote,
        "local_destination": index_local,
        "copy_from_argv": copy_from_argv(
            device, domain_type, bundle_id, index_remote, index_local
        ),
    },
    "run_ids": run_ids,
    "runs": runs,
}
print(json.dumps(plan, indent=2, sort_keys=True))
PY
  exit 0
fi

# --- Real device work. -------------------------------------------------------
mkdir -p "$REPORTS_DIR"

copy_from() {
  local source="$1" dest="$2" json="$3" out="$4" err="$5"
  xcrun devicectl device copy from \
    --device "$DEVICE_ID" \
    --domain-type "$DOMAIN_TYPE" \
    --domain-identifier "$BUNDLE_ID" \
    --source "$source" \
    --destination "$dest" \
    --json-output "$json" \
    >"$out" 2>"$err"
}

resolve_device_id() {
  if [[ -n "$DEVICE_ID" ]]; then
    return 0
  fi
  local list_json="$REPORTS_DIR/.devices.json"
  if ! xcrun devicectl list devices --json-output "$list_json" >/dev/null 2>&1; then
    echo "could not list devices; pass --device <id> or set DEVICE_ID" >&2
    exit 2
  fi
  DEVICE_ID="$(python3 - "$list_json" <<'PY'
import json
import sys
from pathlib import Path

try:
    payload = json.loads(Path(sys.argv[1]).read_text())
except Exception:
    print("")
    raise SystemExit(0)
devices = payload.get("result", {}).get("devices", [])
ids = []
for device in devices:
    ident = device.get("identifier")
    if not ident:
        ident = device.get("hardwareProperties", {}).get("udid")
    if ident:
        ids.append(ident)
print(ids[0] if len(ids) == 1 else "")
PY
)"
  if [[ -z "$DEVICE_ID" ]]; then
    echo "could not auto-detect a single connected device; pass --device <id> or set DEVICE_ID" >&2
    xcrun devicectl list devices >&2 || true
    exit 2
  fi
}

device_is_locked() {
  local lock_log="$REPORTS_DIR/device-lock-state.log"
  xcrun devicectl device info lockState --device "$DEVICE_ID" >"$lock_log" 2>&1 || true
  grep -q "passcodeRequired: true" "$lock_log"
}

resolve_device_id

if device_is_locked; then
  echo "blocked_reason=device_locked" >&2
  echo "device is locked; unlock the iPad and rerun. lock log: $REPORTS_DIR/device-lock-state.log" >&2
  exit 3
fi

# Obtain the index: either the caller's --index-file, or pulled from the device.
INDEX_LOCAL="$REPORTS_DIR/$INDEX_FILENAME"
if [[ -n "$INDEX_FILE" ]]; then
  if [[ ! -f "$INDEX_FILE" ]]; then
    echo "--index-file not found: $INDEX_FILE" >&2
    exit 2
  fi
  INDEX_LOCAL="$INDEX_FILE"
else
  if copy_from "$REMOTE_ROOT/$INDEX_FILENAME" "$INDEX_LOCAL" \
      "$REPORTS_DIR/.index.copy.json" "$REPORTS_DIR/.index.copy.out" "$REPORTS_DIR/.index.copy.err"; then
    if [[ ! -s "$INDEX_LOCAL" ]]; then
      echo "status=empty_store reason=index_empty"
      echo "no runs recorded on the device yet (index.jsonl is empty)."
      exit 0
    fi
  else
    if xcrun devicectl device info files \
        --device "$DEVICE_ID" \
        --domain-type "$DOMAIN_TYPE" \
        --domain-identifier "$BUNDLE_ID" \
        --subdirectory "Documents" \
        >"$REPORTS_DIR/.documents-probe.out" 2>&1; then
      echo "status=empty_store reason=no_taption_tests_index"
      echo "app container is reachable but no $REMOTE_ROOT/$INDEX_FILENAME exists yet (no runs recorded)."
      exit 0
    fi
    echo "blocked_reason=app_container_not_found" >&2
    echo "could not read the app's Documents container. Is $BUNDLE_ID installed and has it run once? see $REPORTS_DIR/.index.copy.err and $REPORTS_DIR/.documents-probe.out" >&2
    exit 4
  fi
fi

echo "index=$INDEX_LOCAL"

if [[ "$SELECT" == "list" ]]; then
  python3 "$RUN_STORE_PY" list-runs --index "$INDEX_LOCAL"
  exit 0
fi

# Resolve target run_ids from the obtained index.
RESOLVED_RUN_IDS=()
if [[ "$SELECT" == "one" ]]; then
  RESOLVED_RUN_IDS=("$RUN_ID")
else
  line=""
  while IFS= read -r line; do
    [[ -n "$line" ]] && RESOLVED_RUN_IDS+=("$line")
  done < <(python3 "$RUN_STORE_PY" list-run-ids --index "$INDEX_LOCAL" --select "$SELECT")
fi

if [[ "${#RESOLVED_RUN_IDS[@]}" -eq 0 ]]; then
  echo "status=empty_store reason=no_matching_runs"
  echo "no runs matched the selection in $INDEX_LOCAL."
  exit 0
fi

pull_one_run() {
  local run_id="$1"
  if ! run_id_is_safe "$run_id"; then
    echo "run_id=$run_id status=rejected reason=unsafe_run_id"
    return 1
  fi
  local remote_source="$REMOTE_ROOT/Runs/$run_id"
  local staging="$REPORTS_DIR/.$run_id.partial"
  local final="$REPORTS_DIR/$run_id"
  local incomplete="$REPORTS_DIR/$run_id.incomplete"

  rm -rf "$staging" "$incomplete"
  mkdir -p "$staging"

  if ! copy_from "$remote_source" "$staging" \
      "$staging.copy.json" "$staging.copy.out" "$staging.copy.err"; then
    rm -rf "$incomplete"
    mv "$staging" "$incomplete" 2>/dev/null || true
    echo "run_id=$run_id status=incomplete reason=copy_failed dir=$incomplete"
    return 1
  fi

  # devicectl may nest the copied directory under an extra path component; find
  # the shallowest run.json and treat its parent as the run root. The subshell
  # + `|| true` keeps a SIGPIPE from `head` under `set -o pipefail` benign.
  local manifest
  manifest="$( { find "$staging" -type f -name run.json 2>/dev/null \
    | awk -F/ '{ print NF, $0 }' | sort -n | head -n 1 | cut -d' ' -f2-; } || true )"
  if [[ -z "$manifest" ]]; then
    rm -rf "$incomplete"
    mv "$staging" "$incomplete" 2>/dev/null || true
    echo "run_id=$run_id status=incomplete reason=run_json_missing dir=$incomplete"
    return 1
  fi

  local run_root
  run_root="$(dirname "$manifest")"
  rm -rf "$final"
  mv "$run_root" "$final"
  rm -rf "$staging"

  echo "--- run $run_id ---"
  if python3 "$RUN_STORE_PY" verify \
      --run-dir "$final" \
      --min-executed "$MIN_EXECUTED" \
      --summary "$final/verify-summary.json"; then
    echo "run_id=$run_id status=ok dir=$final"
    return 0
  fi
  echo "run_id=$run_id status=verify_failed dir=$final"
  return 1
}

attempted=0
failed=0
for rid in "${RESOLVED_RUN_IDS[@]}"; do
  attempted=$((attempted + 1))
  if pull_one_run "$rid"; then
    :
  else
    failed=$((failed + 1))
  fi
done

echo "--- summary ---"
echo "attempted=$attempted failed=$failed reports_dir=$REPORTS_DIR"
[[ "$failed" -eq 0 ]]
