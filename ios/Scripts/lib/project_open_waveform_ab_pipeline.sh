#!/usr/bin/env bash
#
# Shared project-open waveform A/B pipeline library (PR19 rev18).
#
# This library holds the ENTIRE plan + live-drive + manifest + analyze pipeline.
# It is sourced by exactly two thin entry points, which are the ONLY difference
# between a production acceptance and a synthetic test:
#
#   * run_project_open_waveform_ab.sh          — PRODUCTION acceptance. Hard-pins the
#     committed device runner/probe and the canonical fixture identity, sets
#     AB_HARNESS_MODE=production, and refuses to start if ANY synthetic/override env
#     is present. It cannot select a fake runner/probe or a fake fixture identity.
#
#   * test_project_open_waveform_ab_harness.sh — TEST-ONLY synthetic driver. Injects a
#     fake runner/probe + synthetic fixture identity and sets AB_HARNESS_MODE=test so
#     the analyzer marks the run non-production. It does NOT invoke the production
#     script; it sources this same library directly.
#
# Because the synthetic seams live behind a SEPARATE entry point (never reachable from
# the production script), a fake DEVICE_ID + fake runner can never be selected by a real
# acceptance run, and the analyzer's single success definition — current-session physical
# acceptance — is the only thing that returns process exit 0 / report pass=true (rev18).
#
# The caller MUST set, before calling ab_run_live:
#   AB_HARNESS_MODE            production | test
#   AB_SCRIPT_DIR              canonical Scripts dir (for analyzer + committed bins)
#   AB_RUNNER_BIN              per-launch device runner executable
#   AB_PROBE_BIN               remote cold-namespace probe executable
#   AB_CANONICAL_MEDIA_SHA256  canonical MP4 sha256 pin
#   AB_CANONICAL_SUBTITLE_SHA256
#   AB_CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS
#   AB_CANONICAL_VIDEO_TRACK_DURATION_SECONDS
#   AB_CANONICAL_CONTAINER_DURATION_SECONDS
#   AB_CANONICAL_SUBTITLE_COUNT
#   AB_CANONICAL_SOURCE_FPS
# and may set from the environment: DEVICE_ID, CANONICAL_MEDIA_PATH,
# CANONICAL_SUBTITLE_PATH, RUN_STAMP, OUTPUT_DIR, CLEAN_OUTPUT_DIR, REPETITIONS,
# REMOTE_NAMESPACE_ROOT, BUNDLE_ID, TAPTION_BUILD_COMMIT_SHA.

# ---- Plan construction ------------------------------------------------------
# Emit one JSON object per launch. The ordering interleaves each cold launch with
# its paired warm launch so the warm reuses the cold's freshly staged media path.
ab_emit_plan() {
  local repetitions="${REPETITIONS:-3}"
  printf '['
  local first=1
  local index=0
  local flag rep group cold build install skip_build skip_media namespace lifecycle
  for flag in 0 1; do
    for ((rep = 1; rep <= repetitions; rep++)); do
      # A fresh media namespace per cold launch; the paired warm reuses it.
      namespace="ns-reuse${flag}-rep${rep}"
      for cold in 1 0; do
        index=$((index + 1))
        if [[ "$flag" == "0" ]]; then
          group=$([[ "$cold" == "1" ]] && echo "off_cold" || echo "off_warm")
        else
          group=$([[ "$cold" == "1" ]] && echo "on_cold" || echo "on_warm")
        fi
        # Only the very first launch builds + installs. All others skip build.
        if [[ "$index" == "1" ]]; then
          build=1; install=1; skip_build=0
        else
          build=0; install=0; skip_build=1
        fi
        # Cold stages fresh media (new namespace); warm reuses the staged path.
        if [[ "$cold" == "1" ]]; then
          skip_media=0
        else
          skip_media=1
        fi
        # One ON lifecycle assertion on the last launch of the matrix.
        if [[ "$index" == "$((2 * 2 * repetitions))" && "$flag" == "1" ]]; then
          lifecycle=1
        else
          lifecycle=0
        fi
        [[ "$first" == "1" ]] && first=0 || printf ','
        printf '{"index":%d,"group":"%s","reuse_flag":"%s","rep":%d,"cold":%s,"build":%s,"install":%s,"skip_build":%s,"skip_media_copy":%s,"media_namespace":"%s","lifecycle_assert":%s}' \
          "$index" "$group" "$flag" "$rep" \
          "$([[ "$cold" == "1" ]] && echo true || echo false)" \
          "$([[ "$build" == "1" ]] && echo true || echo false)" \
          "$([[ "$install" == "1" ]] && echo true || echo false)" \
          "$([[ "$skip_build" == "1" ]] && echo true || echo false)" \
          "$([[ "$skip_media" == "1" ]] && echo true || echo false)" \
          "$namespace" \
          "$([[ "$lifecycle" == "1" ]] && echo true || echo false)"
      done
    done
  done
  printf ']\n'
}

# ---- Fail-closed clean-source gate (rev18) ----------------------------------
# The acceptance SHA is bound to git HEAD, so the build MUST come from that exact
# committed source. Reject ANY dirty tracked/untracked build-linked local input or dirty
# submodule before build/install/hash. Build/runtime artifacts (Reports/) and repo docs/
# stay OUTSIDE the gate. There is NO dirty-source override.
#
# rev19: the gate must be independent of EVERY exclude/ignore source — repository-local
# `core.excludesFile`, `.git/info/exclude`, an in-tree `.gitignore`, and any caller/global/
# system Git config — because Xcode synchronized folders compile any file physically present
# under the source dirs, so an ignored/untracked build input must never be hidden. Two
# independent enumerations run inside a fully sanitized Git config environment
# (GIT_CONFIG_GLOBAL/SYSTEM=/dev/null, GIT_CONFIG_NOSYSTEM=1, `-c core.excludesFile=/dev/null`):
#   1. `git status --porcelain=v1 --untracked-files=all` — reports tracked-dirty and
#      non-ignored untracked build inputs with readable paths.
#   2. `git ls-files --others` WITHOUT `--exclude-standard` — lists EVERY untracked file
#      regardless of any exclude/ignore rule, so a hostile local core.excludesFile /
#      .git/info/exclude / caller env can no longer bury an untracked build input.
# A failure of any enumeration itself fails closed (it is never treated as clean).
ab_clean_source_gate() {
  local root_dir="$1"
  local pathspecs=(
    Taption TaptionTests TaptionTestsApp TaptionUITests Scripts
    Packages ThirdParty Config taption.xcodeproj
  )
  local -a git_clean=(
    env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
    git -C "$root_dir" -c core.excludesFile=/dev/null
  )
  local dirty_source
  if ! dirty_source="$("${git_clean[@]}" -c status.showUntrackedFiles=all \
        status --porcelain=v1 --untracked-files=all -- "${pathspecs[@]}")"; then
    echo "Refusing to build: 'git status' failed; cannot prove the product source is clean (rev19)." >&2
    echo "The acceptance SHA is bound to git HEAD; a build whose source cannot be proven clean fails closed." >&2
    exit 7
  fi
  # Exclude-proof: enumerate ALL untracked files (including ignored ones) with no exclude
  # source honored at all, so no local/global/system/caller exclude can hide a build input.
  # Python bytecode caches (`*.pyc`) and macOS `.DS_Store` are the only genuinely non-build
  # artifacts that appear under the gated dirs (Scripts tooling); they are filtered out so a
  # real acceptance run is not false-tripped, while every other ignored/untracked file — the
  # actual threat (e.g. a hidden `.swift`/framework build input) — still fails the gate.
  local all_untracked
  if ! all_untracked="$("${git_clean[@]}" ls-files --others -- "${pathspecs[@]}")"; then
    echo "Refusing to build: 'git ls-files --others' failed; cannot prove no hidden build input (rev19)." >&2
    exit 7
  fi
  local hidden_untracked
  hidden_untracked="$(printf '%s\n' "$all_untracked" | grep -Ev '\.pyc$|(^|/)\.DS_Store$' || true)"
  if [[ -n "$dirty_source" || -n "$hidden_untracked" ]]; then
    echo "Refusing to build: product source is dirty (tracked/untracked changes not in HEAD)." >&2
    echo "A binary built from uncommitted or ignored source would falsely carry the clean HEAD SHA (rev19)." >&2
    echo "Dirty paths:" >&2
    printf '%s\n' "$dirty_source" >&2
    if [[ -n "$hidden_untracked" ]]; then
      echo "Untracked/ignored build inputs (exclude-proof enumeration):" >&2
      printf '%s\n' "$hidden_untracked" >&2
    fi
    echo "Commit or stash the changes; there is no dirty-source override for a real acceptance run." >&2
    exit 7
  fi
  # Inspect only gitlinks inside the build-linked source pathspecs. The repository also
  # carries historical mode-160000 entries under generated `build-device/SourcePackages`
  # without `.gitmodules` mappings; a repository-wide `git submodule status` therefore
  # fails before a clean production build can start even though those generated paths are
  # deliberately outside this source gate. For every in-scope gitlink, validate the index
  # OID against its own checkout and require a completely clean nested worktree. Running
  # recursive status from the checkout (rather than from the outer repository) keeps real
  # nested submodules fail-closed without depending on an outer `.gitmodules` mapping.
  local gitlink_entries
  if ! gitlink_entries="$("${git_clean[@]}" ls-files --stage -- "${pathspecs[@]}" | awk '$1 == "160000" && $3 == "0"')"; then
    echo "Refusing to build: cannot enumerate gated gitlinks from the index (rev20)." >&2
    exit 7
  fi
  if [[ -n "$gitlink_entries" ]]; then
    local gitlink_meta gitlink_path gitlink_mode gitlink_oid gitlink_stage
    while IFS=$'\t' read -r gitlink_meta gitlink_path; do
      read -r gitlink_mode gitlink_oid gitlink_stage <<< "$gitlink_meta"
      local gitlink_checkout="$root_dir/$gitlink_path"
      local gitlink_top gitlink_head gitlink_dirty gitlink_nested
      if [[ ! -d "$gitlink_checkout" ]] || \
         ! gitlink_top="$(git -C "$gitlink_checkout" rev-parse --show-toplevel 2>/dev/null)" || \
         [[ "$(cd "$gitlink_checkout" 2>/dev/null && pwd -P)" != "$(cd "$gitlink_top" 2>/dev/null && pwd -P)" ]]; then
        echo "Refusing to build: gated gitlink '$gitlink_path' has no inspectable checkout (rev20)." >&2
        exit 7
      fi
      if ! gitlink_head="$(git -C "$gitlink_checkout" rev-parse HEAD 2>/dev/null)" || \
         [[ "$gitlink_head" != "$gitlink_oid" ]]; then
        echo "Refusing to build: gated gitlink '$gitlink_path' HEAD ${gitlink_head:-missing} != index $gitlink_oid (rev20)." >&2
        exit 7
      fi
      if ! gitlink_dirty="$(git -C "$gitlink_checkout" status --porcelain=v1 --untracked-files=all 2>/dev/null)"; then
        echo "Refusing to build: cannot inspect gated gitlink '$gitlink_path' worktree (rev20)." >&2
        exit 7
      fi
      if [[ -n "$gitlink_dirty" ]]; then
        echo "Refusing to build: gated gitlink '$gitlink_path' is dirty (rev20)." >&2
        printf '%s\n' "$gitlink_dirty" >&2
        exit 7
      fi
      if ! gitlink_nested="$(git -C "$gitlink_checkout" submodule status --recursive 2>/dev/null)"; then
        echo "Refusing to build: nested submodule inspection failed for gated gitlink '$gitlink_path' (rev20)." >&2
        exit 7
      fi
      if printf '%s\n' "$gitlink_nested" | grep -Eq '^[+U-]'; then
        echo "Refusing to build: gated gitlink '$gitlink_path' has an uninitialized, mismatched, or conflicted nested submodule (rev20)." >&2
        printf '%s\n' "$gitlink_nested" >&2
        exit 7
      fi
    done <<< "$gitlink_entries"
  fi
}

# ---- Live device path -------------------------------------------------------
ab_run_live() {
  local root_dir
  root_dir="$(cd "$AB_SCRIPT_DIR/.." && pwd)"

  local canonical_media_sha256="$AB_CANONICAL_MEDIA_SHA256"
  local canonical_subtitle_sha256="$AB_CANONICAL_SUBTITLE_SHA256"
  local canonical_video_timeline_duration="$AB_CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS"
  local canonical_video_track_duration="$AB_CANONICAL_VIDEO_TRACK_DURATION_SECONDS"
  local canonical_container_duration="$AB_CANONICAL_CONTAINER_DURATION_SECONDS"
  local canonical_subtitle_count="$AB_CANONICAL_SUBTITLE_COUNT"
  local canonical_source_fps="$AB_CANONICAL_SOURCE_FPS"

  local run_beta_device_test_bin="$AB_RUNNER_BIN"
  local remote_namespace_probe_bin="$AB_PROBE_BIN"

  local canonical_media_path="${CANONICAL_MEDIA_PATH:-}"
  local canonical_subtitle_path="${CANONICAL_SUBTITLE_PATH:-}"
  local remote_namespace_root="${REMOTE_NAMESPACE_ROOT:-Library/Caches/TaptionBetaDeviceTest}"
  local bundle_id_for_readback="${BUNDLE_ID:-com.taption.app}"

  # RUN_STAMP is unique by default so a fresh live run never reuses a prior run's
  # remote media namespace or local output. A caller may pin RUN_STAMP explicitly, but
  # then the OUTPUT_DIR guard below refuses to overwrite an existing run unless
  # CLEAN_OUTPUT_DIR=1, so stale cache/logs cannot masquerade as a new cold run.
  local run_stamp="${RUN_STAMP:-$(date -u +%Y%m%dT%H%M%SZ)-$$}"
  local output_dir="${OUTPUT_DIR:-$root_dir/Reports/BetaDeviceTest/project-open-waveform-ab-$run_stamp}"

  local plan_json
  plan_json="$(ab_emit_plan)"

  if [[ -z "${DEVICE_ID:-}" ]]; then
    echo "DEVICE_ID is not set. The live 12-launch A/B needs a connected device." >&2
    echo "Set DEVICE_ID=<device-id> (see: xcrun devicectl list devices), or run with" >&2
    echo "PLAN_ONLY=1 / --dry-run to only emit the launch plan." >&2
    exit 2
  fi
  if [[ -z "$canonical_media_path" || ! -f "$canonical_media_path" ]]; then
    echo "CANONICAL_MEDIA_PATH must point at the canonical MP4 fixture: '$canonical_media_path'" >&2
    exit 2
  fi
  if [[ -z "$canonical_subtitle_path" || ! -f "$canonical_subtitle_path" ]]; then
    echo "CANONICAL_SUBTITLE_PATH must point at the canonical SRT fixture: '$canonical_subtitle_path'" >&2
    exit 2
  fi

  # Refuse (or, with CLEAN_OUTPUT_DIR=1, clean) a pre-existing output directory so a
  # stale run's cached logs/manifest/analysis cannot be re-read and pass as a fresh
  # cold run.
  if [[ -e "$output_dir" ]]; then
    if [[ -n "$(ls -A "$output_dir" 2>/dev/null)" ]]; then
      if [[ "${CLEAN_OUTPUT_DIR:-0}" == "1" ]]; then
        echo "Cleaning existing non-empty OUTPUT_DIR before the run: $output_dir" >&2
        rm -rf "${output_dir:?}/"*
      else
        echo "OUTPUT_DIR already exists and is non-empty: $output_dir" >&2
        echo "Refusing to reuse it so stale cache/logs cannot masquerade as a new cold run." >&2
        echo "Use a fresh RUN_STAMP/OUTPUT_DIR, or pass CLEAN_OUTPUT_DIR=1 to wipe it." >&2
        exit 5
      fi
    fi
  fi

  # Pinned build identity for provenance + the analyzer's exact-SHA binding.
  local expected_app_version expected_app_build
  expected_app_version="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$root_dir/Taption/Core/Common/AppVersion.swift" | head -n 1)"
  expected_app_build="$(sed -n 's/.*CURRENT_PROJECT_VERSION = \(.*\);/\1/p' "$root_dir/taption.xcodeproj/project.pbxproj" | sort -u | head -n 1)"

  # Exact-SHA provenance: the acceptance/expected commit SHA is bound UNCONDITIONALLY to
  # the exact worktree HEAD — never a caller override.
  local expected_commit_sha
  expected_commit_sha="$(git -C "$root_dir" rev-parse HEAD 2>/dev/null || echo "")"
  if [[ -z "$expected_commit_sha" ]]; then
    echo "Could not resolve the exact git HEAD for the manifest commit expectation." >&2
    echo "Run the live A/B inside the git worktree." >&2
    exit 2
  fi

  # TAPTION_BUILD_COMMIT_SHA is honored ONLY as the build-injection value and ONLY when it
  # EXACTLY equals git HEAD; a mismatched caller override is rejected before any work.
  if [[ -n "${TAPTION_BUILD_COMMIT_SHA:-}" && "$TAPTION_BUILD_COMMIT_SHA" != "$expected_commit_sha" ]]; then
    echo "TAPTION_BUILD_COMMIT_SHA=$TAPTION_BUILD_COMMIT_SHA does not equal git HEAD $expected_commit_sha." >&2
    echo "The acceptance SHA is bound to the exact worktree HEAD; refusing to build/install a spoofed provenance." >&2
    exit 2
  fi

  ab_clean_source_gate "$root_dir"

  mkdir -p "$output_dir"
  printf '%s\n' "$plan_json" > "$output_dir/plan.json"
  local commands_log="$output_dir/commands.log"
  : > "$commands_log"

  local media_filename="canonical.mp4"
  local subtitle_filename="canonical.srt"

  local launch_count
  launch_count=$(printf '%s' "$plan_json" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))')
  local aborted_index=""
  local abort_reason=""
  local i
  for ((i = 0; i < launch_count; i++)); do
    local row index group reuse_flag skip_build skip_media namespace lifecycle
    row=$(printf '%s' "$plan_json" | python3 -c 'import sys,json; print(json.dumps(json.load(sys.stdin)['"$i"']))')
    index=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["index"])')
    group=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["group"])')
    reuse_flag=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["reuse_flag"])')
    skip_build=$(printf '%s' "$row" | python3 -c 'import sys,json;print("1" if json.load(sys.stdin)["skip_build"] else "0")')
    skip_media=$(printf '%s' "$row" | python3 -c 'import sys,json;print("1" if json.load(sys.stdin)["skip_media_copy"] else "0")')
    namespace=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["media_namespace"])')
    lifecycle=$(printf '%s' "$row" | python3 -c 'import sys,json;print("1" if json.load(sys.stdin)["lifecycle_assert"] else "0")')

    local run_report_dir="$output_dir/run-$index"
    local remote_test_dir="$remote_namespace_root/reuse-$run_stamp-$namespace"

    # Before a cold launch stages fresh media, prove its remote namespace is absent (or
    # fail closed). A warm launch deliberately reuses its paired cold's just-staged
    # namespace and is not re-probed.
    local remote_namespace_precheck
    if [[ "$skip_media" == "0" ]]; then
      local namespace_probe_status=0
      env DEVICE_ID="$DEVICE_ID" \
          BUNDLE_ID="$bundle_id_for_readback" \
          REMOTE_TEST_DIR="$remote_test_dir" \
          REMOTE_NAMESPACE_PROBE_JSON="$output_dir/run-$index.remote-namespace-probe.json" \
          "$remote_namespace_probe_bin" \
          >"$output_dir/run-$index.remote-namespace-probe.log" 2>&1 || namespace_probe_status=$?
      if [[ "$namespace_probe_status" != "0" ]]; then
        echo "Remote cold namespace preflight failed for run $index ($remote_test_dir)." >&2
        echo "Refusing to stage a cold run over stale remote state (rev13 gate 4)." >&2
        echo "See $output_dir/run-$index.remote-namespace-probe.log" >&2
        exit 6
      fi
      remote_namespace_precheck="absent"
    else
      remote_namespace_precheck="reuse_paired_cold"
    fi

    local run_env=(
      "DEVICE_ID=$DEVICE_ID"
      "TEST_PLAN=project_open_waveform_ab"
      "TAPTION_BETA_DEVICE_TEST_PLAN=project_open_waveform_ab"
      "MEDIA_PATH=$canonical_media_path"
      "MEDIA_FILENAME=$media_filename"
      "SUBTITLE_PATH=$canonical_subtitle_path"
      "SUBTITLE_FILENAME=$subtitle_filename"
      "STAGE_PAIRED_SUBTITLE=1"
      "SKIP_BUILD=$skip_build"
      "SKIP_MEDIA_COPY=$skip_media"
      # The acceptance analyzer consumes the separately copied JSONL/structured receipts;
      # copying the whole remote test directory would duplicate the 1.86 GB canonical
      # fixture on every launch and exhaust the host before the 12-run matrix completes.
      "SKIP_OUTPUT_COPY=1"
      "REMOTE_TEST_DIR=$remote_test_dir"
      "REPORT_DIR=$run_report_dir"
      "RUN_ID=reuse-$run_stamp-$index"
      "DURATION_SECONDS=1800"
      "ANALYZE_BETA_DEVICE_TEST=0"
      "AISS_NLE_WAVEFORM_SOURCE_REUSE=$reuse_flag"
      "AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE=$lifecycle"
      "AB_GROUP=$group"
      "TAPTION_BETA_DEVICE_TEST_HOST_RUN_ID=reuse-$run_stamp-$index"
      "TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX=$index"
      "TAPTION_BETA_DEVICE_TEST_HOST_GROUP=$group"
      "TAPTION_BETA_DEVICE_TEST_HOST_NAMESPACE=$namespace"
      "AB_EXPECTED_APP_VERSION=$expected_app_version"
      "AB_EXPECTED_APP_BUILD=$expected_app_build"
      "AB_EXPECTED_COMMIT_SHA=$expected_commit_sha"
      "AB_EXPECTED_MEDIA_SHA256=$canonical_media_sha256"
      "AB_EXPECTED_SUBTITLE_SHA256=$canonical_subtitle_sha256"
      "TAPTION_BUILD_COMMIT_SHA=$expected_commit_sha"
      "EXPECTED_APP_VERSION=$expected_app_version"
      "EXPECTED_APP_BUILD=$expected_app_build"
    )

    {
      printf 'launch index=%s group=%s reuse=%s skip_build=%s skip_media=%s namespace=%s lifecycle=%s\n' \
        "$index" "$group" "$reuse_flag" "$skip_build" "$skip_media" "$namespace" "$lifecycle"
      printf 'env %s %s\n' "${run_env[*]}" "$run_beta_device_test_bin"
    } >> "$commands_log"

    local launch_status=0
    env "${run_env[@]}" "$run_beta_device_test_bin" \
      > "$output_dir/run-$index.stdout.log" 2> "$output_dir/run-$index.stderr.log" \
      || launch_status=$?

    # The cold-run staging media is a byte-identical temporary copy used only by the
    # completed device transfer. Keep receipts, hashes, subtitle and logs, but release the
    # large local duplicate before the next cold run. The immutable canonical source is
    # outside this output tree and is never removed.
    rm -f "$run_report_dir/staging/test/$media_filename"

    local collected_log="$run_report_dir/beta-device-test.jsonl"
    local run_log_dest="$output_dir/run-$index.jsonl"
    if [[ -f "$collected_log" ]]; then
      cp "$collected_log" "$run_log_dest"
    else
      : > "$run_log_dest"
    fi

    # Fold the child's ACTUAL terminate + execution result artifacts into the per-run
    # meta, plus the cold-namespace precheck, so the manifest carries real host-side
    # outcomes rather than requested plan metadata.
    python3 - "$output_dir/run-$index.meta.json" "$index" "$group" "$reuse_flag" \
      "$skip_build" "$skip_media" "$namespace" "$lifecycle" "$launch_status" \
      "$remote_test_dir" "$run_report_dir" "$remote_namespace_precheck" <<'PY'
import json, os, sys
(dest, index, group, reuse_flag, skip_build, skip_media,
 namespace, lifecycle, status, remote, report, precheck) = sys.argv[1:13]

def load(name):
    path = os.path.join(report, name)
    if os.path.exists(path):
        try:
            with open(path) as handle:
                return json.load(handle)
        except (OSError, json.JSONDecodeError):
            return None
    return None

terminate = load("device-terminate-result.json")
execution = load("device-execution-result.json")
json.dump({
    "index": int(index), "group": group, "reuse_flag": reuse_flag,
    "skip_build": skip_build == "1", "skip_media_copy": skip_media == "1",
    "media_namespace": namespace, "lifecycle_assert": lifecycle == "1",
    "launch_exit_status": int(status),
    "remote_test_dir": remote, "report_dir": report,
    "remote_namespace_precheck": precheck,
    "host_terminate": terminate,
    "actual_execution": execution,
}, open(dest, "w"), indent=2)
PY

    # The child writes its RAW structured devicectl receipts (device-launch.json,
    # device-build.log, device-install.log, device-installed-app.json, …) directly into
    # REPORT_DIR, which is exactly "$output_dir/run-$index" — the path the analyzer's rev18
    # physical-provenance gate resolves. No extra copy is needed; missing files are simply
    # absent and the analyzer fails closed on any missing production receipt.
    local completion_status
    completion_status=$(python3 - "$run_log_dest" <<'PY'
import json, sys
status = "absent"
try:
    with open(sys.argv[1]) as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            if obj.get("event") == "beta_device_test_completed":
                status = obj.get("status", "absent")
except OSError:
    pass
print(status)
PY
)
    printf 'result index=%s launch_exit=%s completion=%s\n' \
      "$index" "$launch_status" "$completion_status" >> "$commands_log"
    if [[ "$launch_status" != "0" || "$completion_status" != "ok" ]]; then
      aborted_index="$index"
      abort_reason="launch_exit=$launch_status,completion=$completion_status"
      echo "Run $index FAILED ($abort_reason). Aborting the remaining launches before the next cold ~1.86 GB fixture copy (rev15 gate 4)." >&2
      printf 'aborted after index=%s reason=%s\n' "$aborted_index" "$abort_reason" >> "$commands_log"
      break
    fi
  done

  # ---- Manifest + automatic analysis ----------------------------------------
  stream_sha256() {
    python3 - "$1" <<'PY'
import hashlib, sys
digest = hashlib.sha256()
with open(sys.argv[1], "rb") as handle:
    for chunk in iter(lambda: handle.read(1 << 20), b""):
        digest.update(chunk)
print(digest.hexdigest())
PY
  }
  local canonical_media_sha256_actual canonical_subtitle_sha256_actual
  canonical_media_sha256_actual=$(stream_sha256 "$canonical_media_path")
  canonical_subtitle_sha256_actual=$(stream_sha256 "$canonical_subtitle_path")

  local installed_app_readback_path="$output_dir/run-1/device-installed-app.json"
  local installed_app_readback_parsed_path="$output_dir/run-1/device-installed-app-parsed.json"

  # ---- Connected-device identity (rev17/rev18 physical provenance) -----------
  # Capture BOTH the RAW text `devicectl list devices` output AND the STRUCTURED JSON
  # (`--json-output`) so the analyzer can parse the connected DEVICE_ID plus its host USB
  # transport evidence. In the internal test harness there is no USB; both captures are
  # skipped and the analyzer marks the run non-production instead of demanding devicectl
  # evidence.
  local device_listing_log="$output_dir/device-listing.log"
  local device_listing_json="$output_dir/device-listing.json"
  local device_listing_present=false
  local device_listing_json_present=false
  if [[ "$AB_HARNESS_MODE" == "production" ]]; then
    if xcrun devicectl list devices >"$device_listing_log" 2>&1; then
      if grep -q -- "$DEVICE_ID" "$device_listing_log"; then
        device_listing_present=true
      fi
    fi
    if xcrun devicectl list devices --json-output "$device_listing_json" >/dev/null 2>&1; then
      if [[ -s "$device_listing_json" ]]; then
        device_listing_json_present=true
      fi
    fi
  fi
  local provenance_json
  provenance_json="$(python3 - "$AB_HARNESS_MODE" "$DEVICE_ID" "$(basename "$device_listing_log")" \
      "$device_listing_present" "$(basename "$device_listing_json")" "$device_listing_json_present" \
      "$bundle_id_for_readback" <<'PY'
import json, sys
(harness_mode, device_id, listing_log, listing_present,
 listing_json, listing_json_present, bundle_id) = sys.argv[1:8]
print(json.dumps({
    "harness_mode": harness_mode,
    "device_id": device_id,
    "device_listing_log": listing_log,
    "device_listing_present": listing_present == "true",
    "device_listing_json": listing_json,
    "device_listing_json_present": listing_json_present == "true",
    "bundle_id": bundle_id,
}))
PY
)"

  local manifest_path="$output_dir/manifest.json"
  python3 - "$manifest_path" "$plan_json" "$canonical_media_path" "$canonical_subtitle_path" \
    "$canonical_media_sha256" "$canonical_subtitle_sha256" \
    "$canonical_video_timeline_duration" "$canonical_subtitle_count" "$canonical_source_fps" \
    "$canonical_media_sha256_actual" "$canonical_subtitle_sha256_actual" \
    "$output_dir" "$run_stamp" "$expected_app_version" "$expected_app_build" \
    "$expected_commit_sha" "$installed_app_readback_path" "$bundle_id_for_readback" \
    "$installed_app_readback_parsed_path" "$canonical_container_duration" \
    "$aborted_index" "$abort_reason" "$provenance_json" "$canonical_video_track_duration" <<'PY'
import json, os, sys
(dest, plan_json, media_path, subtitle_path, media_sha, subtitle_sha,
 duration, cue_count, fps, media_sha_actual, subtitle_sha_actual,
 output_dir, run_stamp, app_version, app_build, commit_sha,
 readback_path, bundle_id, readback_parsed_path,
 container_duration, aborted_index, abort_reason) = sys.argv[1:23]
provenance = json.loads(sys.argv[23])
video_track_duration = sys.argv[24]
plan = json.loads(plan_json)
if media_sha_actual != media_sha:
    sys.stderr.write(f"canonical media hash drift: {media_sha_actual} != pinned {media_sha}\n")
    raise SystemExit(3)
if subtitle_sha_actual != subtitle_sha:
    sys.stderr.write(f"canonical subtitle hash drift: {subtitle_sha_actual} != pinned {subtitle_sha}\n")
    raise SystemExit(3)

runs = []
for r in plan:
    idx = r["index"]
    meta_path = os.path.join(output_dir, f"run-{idx}.meta.json")
    meta = {}
    if os.path.exists(meta_path):
        with open(meta_path) as handle:
            meta = json.load(handle)
    runs.append({
        "index": idx, "group": r["group"], "reuse_flag": r["reuse_flag"],
        "rep": r["rep"], "cold": r["cold"], "lifecycle_assert": r["lifecycle_assert"],
        "log": f"run-{idx}.jsonl",
        "expected_run_id": f"reuse-{run_stamp}-{idx}",
        "launch_exit_status": meta.get("launch_exit_status"),
        "remote_test_dir": meta.get("remote_test_dir"),
        "media_namespace": meta.get("media_namespace"),
        "skip_build": meta.get("skip_build"),
        "skip_media_copy": meta.get("skip_media_copy"),
        "remote_namespace_precheck": meta.get("remote_namespace_precheck"),
        "host_terminate": meta.get("host_terminate"),
        "actual_execution": meta.get("actual_execution"),
    })

readback_present = False
if os.path.exists(readback_path):
    try:
        readback_present = bundle_id in open(readback_path, encoding="utf-8", errors="replace").read()
    except OSError:
        readback_present = False
readback_parsed = None
if os.path.exists(readback_parsed_path):
    try:
        with open(readback_parsed_path) as handle:
            readback_parsed = json.load(handle)
    except (OSError, json.JSONDecodeError):
        readback_parsed = None

json.dump({
    "media_path": media_path,
    "subtitle_path": subtitle_path,
    "expected_media_sha256": media_sha,
    "expected_subtitle_sha256": subtitle_sha,
    "expected_subtitle_count": int(cue_count),
    "expected_duration_seconds": float(duration),
    "expected_video_timeline_duration_seconds": float(duration),
    "expected_video_track_duration_seconds": float(video_track_duration),
    "expected_container_duration_seconds": float(container_duration),
    "expected_source_fps": fps,
    "aborted_after_index": int(aborted_index) if aborted_index else None,
    "abort_reason": abort_reason or None,
    "expected_app_version": app_version,
    "expected_app_build": app_build,
    "expected_commit_sha": commit_sha,
    "host_run_stamp": run_stamp,
    "harness_mode": provenance["harness_mode"],
    "device_identity": {
        "device_id": provenance["device_id"],
        "listing_log": provenance["device_listing_log"],
        "listing_present": provenance["device_listing_present"],
        "listing_json": provenance["device_listing_json"],
        "listing_json_present": provenance["device_listing_json_present"],
    },
    "bundle_id": bundle_id,
    "installed_app_readback": {
        "path": readback_path,
        "parsed_path": readback_parsed_path,
        "present": readback_present,
        "parsed": readback_parsed,
        "version": (readback_parsed or {}).get("version"),
        "bundle_version": (readback_parsed or {}).get("bundle_version"),
        "matched": (readback_parsed or {}).get("matched"),
    },
    "runs": runs,
}, open(dest, "w"), indent=2)
PY

  echo "manifest=$manifest_path"
  echo "commands=$commands_log"
  echo "output_dir=$output_dir"
  echo "Analyzing collected 12-run logs..." >&2
  local analysis_status=0
  python3 "$AB_SCRIPT_DIR/analyze_project_open_waveform_ab.py" \
    --manifest "$manifest_path" \
    --json-out "$output_dir/analysis.json" \
    --tsv-out "$output_dir/analysis.tsv" || analysis_status=$?
  echo "analysis=$output_dir/analysis.json"
  return "$analysis_status"
}
