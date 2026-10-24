#!/usr/bin/env bash
# Single source of truth for the physical-device test host.
#
# The staged-fixture seams (BetaDeviceTestRunner, HelpScreenshotScenarioRunner)
# are compiled ONLY into the `Taption Tests` app: `#if TAPTION_TESTS_APP`
# (ios/Taption/UI/Release/ContentViewModel.swift:3055) plus the 32 `test/*`
# membership exceptions on the `Taption` target. A staged-fixture run is
# therefore valid only when three coordinates name the same bundle:
#
#   1. the binary that contains the seam      -> UI_TEST_HOST_SCHEME
#   2. the data container holding the fixture -> UI_TEST_HOST_BUNDLE_ID
#   3. the test bundle's target application   -> UI_TEST_HOST_TEST_TARGET
#
# Runners source this file instead of hardcoding any of them. Override any
# value through the environment; do not edit a runner in isolation.
#
# See ios/Reports/HARN022A01/ for the review and the contract design.

UI_TEST_HOST_SCHEME="${UI_TEST_HOST_SCHEME:-TaptionPhysicalUITests}"
UI_TEST_HOST_TEST_TARGET="${UI_TEST_HOST_TEST_TARGET:-Taption Tests}"
UI_TEST_HOST_PRODUCT_NAME="${UI_TEST_HOST_PRODUCT_NAME:-Taption Tests}"
UI_TEST_HOST_BUNDLE_ID="${UI_TEST_HOST_BUNDLE_ID:-com.taption.studio.tests}"
UI_TEST_HOST_FIXTURE_DIR="${UI_TEST_HOST_FIXTURE_DIR:-Documents/test}"

# A log event emitted only by the tests-app sources. Its absence from a built
# product proves the seam is not compiled in, so the run cannot produce a
# proof log no matter how long it waits.
UI_TEST_HOST_SEAM_MARKER="${UI_TEST_HOST_SEAM_MARKER:-beta_device_test_completed}"

# ui_test_host_code_containers <app-path> <executable-name>
#
# Prints every file in the bundle that can hold compiled code, most likely
# first. A Debug app is built with "Debug Dylib" support: the CFBundleExecutable
# is a ~90 KB launcher stub and the real Swift code sits next to it in
# `<Product>.debug.dylib`. Grepping only the stub therefore reports a false
# negative on a perfectly good tests host (observed 2026-10-24: stub 91,872 B
# with 0 markers, dylib 281,026,320 B with 1 marker).
ui_test_host_code_containers() {
  local app_path="$1"
  local executable_name="$2"

  # 1. the declared main executable
  [[ -f "$app_path/$executable_name" ]] && printf '%s\n' "$app_path/$executable_name"

  # 2. Debug-dylib sibling(s) at the bundle root
  local candidate
  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] && printf '%s\n' "$candidate"
  done < <(find "$app_path" -maxdepth 1 -type f -name '*.dylib' 2>/dev/null | LC_ALL=C sort)

  # 3. embedded framework / dylib payloads
  if [[ -d "$app_path/Frameworks" ]]; then
    while IFS= read -r candidate; do
      [[ -n "$candidate" ]] && printf '%s\n' "$candidate"
    done < <(find "$app_path/Frameworks" -maxdepth 3 -type f -perm -111 2>/dev/null | LC_ALL=C sort)
  fi
}

# ui_test_host_assert_seam <app-path>
#
# Fails closed (returns 1) when the product about to be installed cannot run a
# staged-fixture plan. Prints the reason on stderr; callers decide the exit
# code so each runner can report its own status.
ui_test_host_assert_seam() {
  local app_path="$1"
  if [[ ! -d "$app_path" ]]; then
    echo "ui_test_host: product does not exist: $app_path" >&2
    return 1
  fi
  app_path="$(cd "$app_path" && pwd)"

  local info_plist="$app_path/Info.plist"
  if [[ ! -f "$info_plist" ]]; then
    echo "ui_test_host: product has no Info.plist (incomplete build): $app_path" >&2
    return 1
  fi

  local executable_name
  executable_name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$info_plist" 2>/dev/null || true)"
  if [[ -z "$executable_name" || "$executable_name" == *"Does Not Exist"* || "$executable_name" == *"Will Create"* ]]; then
    echo "ui_test_host: cannot read CFBundleExecutable from $info_plist" >&2
    return 1
  fi

  local bundle_id
  bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info_plist" 2>/dev/null || true)"

  local containers
  containers="$(ui_test_host_code_containers "$app_path" "$executable_name")"
  if [[ -z "$containers" ]]; then
    echo "ui_test_host: product contains no executable code: $app_path" >&2
    return 1
  fi

  # Accumulate as a string rather than an array: this library is also sourced
  # from interactive zsh, where `arr+=("a" b)` behaves differently from bash.
  # `hits` is declared once, outside the loop: re-running `local hits` on an
  # already-local zsh variable echoes its value to stdout.
  local scanned=""
  local container
  local hits
  while IFS= read -r container; do
    [[ -z "$container" ]] && continue
    hits="$(LC_ALL=C grep -a -c "$UI_TEST_HOST_SEAM_MARKER" "$container" 2>/dev/null || true)"
    scanned="${scanned}    - $(basename "$container") hits=${hits:-0}
"
    if [[ "${hits:-0}" != "0" ]]; then
      UI_TEST_HOST_SEAM_BINARY="$container"
      return 0
    fi
  done <<< "$containers"

  {
    echo "ui_test_host: this product cannot run a staged-fixture plan."
    echo "  product:   $app_path"
    echo "  bundle id: ${bundle_id:-<unreadable>}"
    echo "  missing:   $UI_TEST_HOST_SEAM_MARKER"
    echo "  expected:  $UI_TEST_HOST_PRODUCT_NAME ($UI_TEST_HOST_BUNDLE_ID) from scheme $UI_TEST_HOST_SCHEME"
    echo "  scanned:"
    printf '%s' "$scanned"
    echo "  the seam is compiled only into the tests host; see ios/Scripts/lib/ui_test_host.sh"
  } >&2
  return 1
}

# ui_test_host_describe — one line for run artifacts and logs.
ui_test_host_describe() {
  printf 'scheme=%s test_target=%s bundle=%s fixture_dir=%s\n' \
    "$UI_TEST_HOST_SCHEME" \
    "$UI_TEST_HOST_TEST_TARGET" \
    "$UI_TEST_HOST_BUNDLE_ID" \
    "$UI_TEST_HOST_FIXTURE_DIR"
}

# ---------------------------------------------------------------------------
# Fixture staging (decision 2026-10-24, Q10 = A)
#
# Staging is owned here, next to the seam guard, for the same reason the seam
# guard lives here: a staged-fixture run is invalid unless the fixture and the
# binary agree. Five runners used to hand-roll their own `staging/test` copy,
# so a missing or stale fixture failed silently inside the app (observed
# 2026-10-24: `Documents/test` did not exist, the copy failed with CoreDevice
# error 7000, and the run only surfaced it as "Missing video filename label").
#
# The contract is: build a local tree -> push it -> read it back and compare
# sizes. The readback is the point; a push that reports success is not proof
# that the bytes are there.
# ---------------------------------------------------------------------------

# ui_test_host_stage_local_dir <staging-root>
# The local directory that maps 1:1 onto UI_TEST_HOST_FIXTURE_DIR.
ui_test_host_stage_local_dir() {
  printf '%s/%s\n' "$1" "$(basename "$UI_TEST_HOST_FIXTURE_DIR")"
}

# ui_test_host_stage_begin <staging-root>
# Recreates the local staging tree from scratch so no earlier run leaks in.
ui_test_host_stage_begin() {
  local staging_root="$1"
  if [[ -z "$staging_root" || "$staging_root" == "/" ]]; then
    echo "ui_test_host: refusing to reset an unsafe staging root: '${staging_root}'" >&2
    return 1
  fi
  local local_dir
  local_dir="$(ui_test_host_stage_local_dir "$staging_root")"
  rm -rf "$local_dir"
  mkdir -p "$local_dir"
  printf '%s\n' "$local_dir"
}

# ui_test_host_stage_put <staging-root> <local-path> [remote-name]
# Copies one fixture in. Fails closed on a missing or empty source.
ui_test_host_stage_put() {
  local staging_root="$1"
  local source_path="$2"
  local remote_name="${3:-$(basename "$2")}"
  local local_dir
  local_dir="$(ui_test_host_stage_local_dir "$staging_root")"

  if [[ ! -f "$source_path" ]]; then
    echo "ui_test_host: fixture source does not exist: $source_path" >&2
    return 1
  fi
  if [[ ! -s "$source_path" ]]; then
    echo "ui_test_host: fixture source is empty: $source_path" >&2
    return 1
  fi
  cp "$source_path" "$local_dir/$remote_name"
  printf '%s\n' "$local_dir/$remote_name"
}

# ui_test_host_stage_touch <staging-root> <remote-name>
# Creates an empty file (e.g. the proof log the host app appends to).
ui_test_host_stage_touch() {
  local staging_root="$1"
  local remote_name="$2"
  local local_dir
  local_dir="$(ui_test_host_stage_local_dir "$staging_root")"
  : >"$local_dir/$remote_name"
  printf '%s\n' "$local_dir/$remote_name"
}

# ui_test_host_stage_verify_local <staging-root> <required-name>...
# Pre-flight: every named fixture must exist and be non-empty before we spend
# a build or a device install on the run.
ui_test_host_stage_verify_local() {
  local staging_root="$1"
  shift
  local local_dir
  local_dir="$(ui_test_host_stage_local_dir "$staging_root")"
  local missing=""
  local name
  for name in "$@"; do
    if [[ ! -s "$local_dir/$name" ]]; then
      missing="${missing}    - $name
"
    fi
  done
  if [[ -n "$missing" ]]; then
    echo "ui_test_host: staged fixture is incomplete in $local_dir:" >&2
    printf '%s' "$missing" >&2
    return 1
  fi
  return 0
}

# ui_test_host_stage_readback_verify <device-id> <staging-root> [remote-dir]
# Reads the fixture back off the device and compares byte sizes against the
# staged tree. This is the guard: a copy that reports success is not proof the
# bytes landed, and a missing fixture otherwise surfaces much later as an
# unrelated in-app failure ("Missing video filename label").
ui_test_host_stage_readback_verify() {
  local device_id="$1"
  local staging_root="$2"
  local remote_dir="${3:-$UI_TEST_HOST_FIXTURE_DIR}"
  local local_dir
  local_dir="$(ui_test_host_stage_local_dir "$staging_root")"

  local readback_root
  readback_root="$(mktemp -d "${TMPDIR:-/tmp}/taption-fixture-readback.XXXXXX")"
  if ! xcrun devicectl device copy from \
    --device "$device_id" \
    --domain-type appDataContainer \
    --domain-identifier "$UI_TEST_HOST_BUNDLE_ID" \
    --source "$remote_dir" \
    --destination "$readback_root" >&2; then
    echo "ui_test_host: failed to read the fixture back from $UI_TEST_HOST_BUNDLE_ID:$remote_dir" >&2
    rm -rf "$readback_root"
    return 1
  fi

  # `devicectl copy from` places the tree under a directory named after the
  # source's basename; fall back to the root itself if it copied contents.
  local readback_dir="$readback_root/$(basename "$remote_dir")"
  [[ -d "$readback_dir" ]] || readback_dir="$readback_root"

  local name
  local expected
  local actual
  local report=""
  local status=0
  while IFS= read -r name; do
    [[ -z "$name" ]] && continue
    expected="$(wc -c <"$local_dir/$name" | tr -d ' ')"
    if [[ ! -f "$readback_dir/$name" ]]; then
      report="${report}    - $name: MISSING on device (expected ${expected} B)
"
      status=1
      continue
    fi
    actual="$(wc -c <"$readback_dir/$name" | tr -d ' ')"
    if [[ "$actual" != "$expected" ]]; then
      report="${report}    - $name: size ${actual} B on device, ${expected} B staged
"
      status=1
    fi
  done < <(cd "$local_dir" && LC_ALL=C ls -1)

  rm -rf "$readback_root"

  if [[ "$status" != "0" ]]; then
    echo "ui_test_host: fixture readback mismatch for $UI_TEST_HOST_BUNDLE_ID:$remote_dir" >&2
    printf '%s' "$report" >&2
    return 1
  fi
  return 0
}

# ui_test_host_stage_push <device-id> <staging-root> [remote-dir]
# Pushes the staged tree into the host container, then verifies by readback.
ui_test_host_stage_push() {
  local device_id="$1"
  local staging_root="$2"
  local remote_dir="${3:-$UI_TEST_HOST_FIXTURE_DIR}"
  local local_dir
  local_dir="$(ui_test_host_stage_local_dir "$staging_root")"

  if [[ ! -d "$local_dir" ]]; then
    echo "ui_test_host: no staged fixture tree at $local_dir" >&2
    return 1
  fi

  # Copy the directory (not each file) so the container creates the parent
  # fixture directory itself; copying a file into a missing directory is what
  # produced CoreDevice error 7000.
  if ! xcrun devicectl device copy to \
    --device "$device_id" \
    --domain-type appDataContainer \
    --domain-identifier "$UI_TEST_HOST_BUNDLE_ID" \
    --source "$local_dir" \
    --destination "$remote_dir" >&2; then
    echo "ui_test_host: failed to push fixture to $UI_TEST_HOST_BUNDLE_ID:$remote_dir" >&2
    return 1
  fi

  ui_test_host_stage_readback_verify "$device_id" "$staging_root" "$remote_dir" || return 1
  return 0
}

# ui_test_host_stage <device-id> <staging-root> <required-name>...
# Convenience: verify locally, push, and read back in one call.
ui_test_host_stage() {
  local device_id="$1"
  local staging_root="$2"
  shift 2
  ui_test_host_stage_verify_local "$staging_root" "$@" || return 1
  ui_test_host_stage_push "$device_id" "$staging_root" || return 1
  return 0
}
