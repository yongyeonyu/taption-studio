#!/usr/bin/env bash

set -euo pipefail

xcode_log_tail_lines() {
  printf '%s\n' "${XCODE_LOG_TAIL_LINES:-80}"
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
  local default_package_auth_args=()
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
    default_package_auth_args=(-packageAuthorizationProvider "$provider")
  fi

  if xcodebuild "${default_package_auth_args[@]}" "$@" -quiet >"$log_path" 2>&1; then
    echo "xcodebuild succeeded: $log_path"
    return 0
  fi

  echo "xcodebuild failed: $log_path" >&2
  tail -n "$(xcode_log_tail_lines)" "$log_path" >&2 || true
  return 1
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
  local default_package_auth_args=()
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
    default_package_auth_args=(-packageAuthorizationProvider "$provider")
  fi

  local value
  value="$(
    xcodebuild "${default_package_auth_args[@]}" "$@" -showBuildSettings 2>"$log_path" |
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
