#!/usr/bin/env bash

set -euo pipefail

# NOTE: never introduce a shell variable named `status` in this file or in any
# script that sources it. `status` is a READ-ONLY special variable in zsh, so a
# zsh wrapper that sources the install/build path aborts with
# `zsh: read-only variable: status` AFTER the build/install/launch already
# succeeded — exactly the post-processing warning seen in the 657 install log.
# The locals below are named `exit_status` / `xcodebuild_status` for that reason.

xcode_log_tail_lines() {
  printf '%s\n' "${XCODE_LOG_TAIL_LINES:-80}"
}

write_xcodebuild_run_manifest() {
  if [[ "$#" -lt 6 ]]; then
    echo "usage: write_xcodebuild_run_manifest <manifest-path> <log-path> <status> <start-epoch> <end-epoch> <git-sha> <args...>" >&2
    return 2
  fi

  local manifest_path="$1"
  local log_path="$2"
  local exit_status="$3"
  local start_epoch="$4"
  local end_epoch="$5"
  local git_sha="$6"
  shift 6

  mkdir -p "$(dirname "$manifest_path")"

  python3 - "$manifest_path" "$log_path" "$exit_status" "$start_epoch" "$end_epoch" "$git_sha" "$@" <<'PY'
import json
import pathlib
import sys
from datetime import datetime, timezone

manifest_path = pathlib.Path(sys.argv[1])
log_path = sys.argv[2]
status = int(sys.argv[3])
start_epoch = int(sys.argv[4])
end_epoch = int(sys.argv[5])
git_sha = sys.argv[6]
args = sys.argv[7:]

def arg_after(flag):
    try:
        index = args.index(flag)
    except ValueError:
        return None
    next_index = index + 1
    if next_index >= len(args):
        return None
    return args[next_index]

manifest = {
    "tool": "xcodebuild",
    "log_path": log_path,
    "manifest_path": str(manifest_path),
    "git_sha": git_sha or None,
    "exit_status": status,
    "started_at": datetime.fromtimestamp(start_epoch, timezone.utc).isoformat().replace("+00:00", "Z"),
    "ended_at": datetime.fromtimestamp(end_epoch, timezone.utc).isoformat().replace("+00:00", "Z"),
    "duration_seconds": max(0, end_epoch - start_epoch),
    "project": arg_after("-project"),
    "scheme": arg_after("-scheme"),
    "destination": arg_after("-destination"),
    "result_bundle_path": arg_after("-resultBundlePath"),
    "only_testing": [args[index + 1] for index, value in enumerate(args) if value == "-only-testing" and index + 1 < len(args)],
    "command_args": args,
}
manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
PY
}

run_xcodebuild_quiet() {
  if [[ "$#" -lt 2 ]]; then
    echo "usage: run_xcodebuild_quiet <log-path> <xcodebuild args...>" >&2
    return 2
  fi

  local log_path="$1"
  shift

  mkdir -p "$(dirname "$log_path")"

  local provider="${TAPTION_XCODEBUILD_PACKAGE_AUTH_PROVIDER-netrc}"
  local xcodebuild_args=("$@")
  local arg
  if [[ -n "$provider" ]]; then
    for arg in "$@"; do
      if [[ "$arg" == "-packageAuthorizationProvider" ]]; then
        provider=""
        break
      fi
    done
  fi
  if [[ -n "$provider" ]]; then
    xcodebuild_args=(-packageAuthorizationProvider "$provider" "${xcodebuild_args[@]}")
  fi

  local start_epoch end_epoch xcodebuild_status git_sha manifest_path logging_dir repo_root
  logging_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  # INCBLD1212: a reused DerivedData lane can keep a stale incremental build
  # after an opaque-result (`some View`) source changes; the guard clears the
  # app intermediates first.
  local previous_arg=""
  for arg in "$@"; do
    if [[ "$previous_arg" == "-derivedDataPath" ]]; then
      python3 "$logging_dir/../incremental_build_guard.py" --derived-data "$arg" || return 1
    fi
    previous_arg="$arg"
  done
  start_epoch="$(date -u '+%s')"
  repo_root="$(cd "$logging_dir/../../.." && pwd)"
  git_sha="$(git -C "$repo_root" rev-parse HEAD 2>/dev/null || true)"
  manifest_path="${log_path}.json"

  if xcodebuild "${xcodebuild_args[@]}" -quiet >"$log_path" 2>&1; then
    xcodebuild_status=0
    end_epoch="$(date -u '+%s')"
    write_xcodebuild_run_manifest \
      "$manifest_path" \
      "$log_path" \
      "$xcodebuild_status" \
      "$start_epoch" \
      "$end_epoch" \
      "$git_sha" \
      "${xcodebuild_args[@]}"
    echo "xcodebuild succeeded: $log_path"
    return 0
  else
    xcodebuild_status=$?
    end_epoch="$(date -u '+%s')"
    write_xcodebuild_run_manifest \
      "$manifest_path" \
      "$log_path" \
      "$xcodebuild_status" \
      "$start_epoch" \
      "$end_epoch" \
      "$git_sha" \
      "${xcodebuild_args[@]}"
    echo "xcodebuild failed: $log_path" >&2
    tail -n "$(xcode_log_tail_lines)" "$log_path" >&2 || true
    return 1
  fi
}

read_xcode_build_setting() {
  if [[ "$#" -lt 3 ]]; then
    echo "usage: read_xcode_build_setting <setting> <log-path> <xcodebuild args...>" >&2
    return 2
  fi

  local setting="$1"
  local log_path="$2"
  shift 2

  mkdir -p "$(dirname "$log_path")"

  local provider="${TAPTION_XCODEBUILD_PACKAGE_AUTH_PROVIDER-netrc}"
  local xcodebuild_args=("$@")
  local arg
  if [[ -n "$provider" ]]; then
    for arg in "$@"; do
      if [[ "$arg" == "-packageAuthorizationProvider" ]]; then
        provider=""
        break
      fi
    done
  fi
  if [[ -n "$provider" ]]; then
    xcodebuild_args=(-packageAuthorizationProvider "$provider" "${xcodebuild_args[@]}")
  fi

  local value
  value="$(
    xcodebuild "${xcodebuild_args[@]}" -showBuildSettings 2>"$log_path" |
      awk -F'= ' -v key="$setting" '$1 ~ "^[[:space:]]*" key "[[:space:]]*$" { print $2; exit }'
  )"

  if [[ -n "$value" ]]; then
    printf '%s\n' "$value"
    return 0
  fi

  echo "xcodebuild setting lookup failed for $setting: $log_path" >&2
  tail -n "$(xcode_log_tail_lines)" "$log_path" >&2 || true
  return 1
}
