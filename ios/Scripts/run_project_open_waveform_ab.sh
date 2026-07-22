#!/usr/bin/env bash
#
# Project-open waveform source-reuse device A/B host runner (PR19 rev10).
#
# Drives exactly 12 app launches from ONE build/install to compare the
# project-open waveform path with AISS_NLE_WAVEFORM_SOURCE_REUSE OFF vs ON, each
# in a cold and a warm launch, three repetitions each:
#
#   off_cold x3, off_warm x3, on_cold x3, on_warm x3   (= 12 launches)
#
# Pairing: every cold launch stages a FRESH run-scoped media namespace (fresh
# file identity + waveform cache namespace); the immediately-following warm
# launch reuses that EXACT staged remote media path with no rebuild/reinstall
# (SKIP_BUILD=1 SKIP_MEDIA_COPY=1), so warm exercises the resident/disk cache and
# in-flight reuse joins. Only the first launch builds and installs; the other 11
# skip build so the matrix cannot silently reinstall between runs.
#
# Every launch forwards the immutable canonical fixture (staged once) so each run
# verifies the same media; the analyzer fails closed on any wrong hash / cue
# count. The final ON warm launch additionally asserts one lifecycle
# close/project-switch/exit path.
#
# Plan-only / dry-run mode (PLAN_ONLY=1 or --dry-run) prints the full 12-launch
# plan as JSON and exits WITHOUT building, installing, staging, or launching, so
# Dex can prove "12 launches, exactly one build/install, no unintended repetition"
# before connecting USB.
#
# The LIVE path actually drives the 12 launches: it requires a connected DEVICE_ID
# plus the canonical MP4/SRT fixture, then shells to run_beta_device_test.sh once
# per launch (TEST_PLAN=project_open_waveform_ab) — exactly one build/install on
# the first launch, every warm launch reusing its paired cold's staged remote
# media (SKIP_BUILD=1 SKIP_MEDIA_COPY=1 into the SAME remote namespace), the single
# designated ON run additionally executing the close/project-switch/exit lifecycle
# — preserving every launch's command, log, metadata and a run manifest, then
# automatically invokes analyze_project_open_waveform_ab.py over the collected
# logs. It does not defer the driver back to a human: the only thing it cannot do
# itself is physically connect the USB device.
#
# The production acceptance command drives the COMMITTED per-launch executable
# (run_beta_device_test.sh) and the COMMITTED remote-namespace probe unconditionally
# from the canonical script directory; it does NOT read RUN_BETA_DEVICE_TEST_BIN or
# REMOTE_NAMESPACE_PROBE_BIN. Those seams — and a synthetic pipeline in general — are
# reachable ONLY under the internal test-harness gate (AB_INTERNAL_TEST_HARNESS=1),
# which stamps the run harness_mode="test" so its analysis can never be presented as a
# production acceptance (the analyzer's production_acceptance stays false). A fake
# DEVICE_ID plus a fake runner therefore cannot synthesize a production PASS (rev17).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

REPETITIONS="${REPETITIONS:-3}"
PLAN_ONLY="${PLAN_ONLY:-0}"
for arg in "$@"; do
  case "$arg" in
    --dry-run|--plan-only) PLAN_ONLY=1 ;;
    *) echo "Unknown argument: $arg" >&2; exit 2 ;;
  esac
done

if [[ "$REPETITIONS" -lt 1 ]]; then
  echo "REPETITIONS must be >= 1." >&2
  exit 2
fi

# Canonical immutable fixture (staged remote media). The analyzer re-verifies
# these hashes/counts from the actual staged files and per-run logs; they are
# repeated here only so a live run refuses to stage the wrong media.
# The pins default to the immutable canonical fixture identity. They are
# overridable only so the host-side driver test can drive the full pipeline
# against a synthetic fixture; the analyzer and the in-app plan each re-verify the
# real hashes independently (the in-app plan against its own Swift-side constants),
# so an override cannot make a live device run pass on the wrong media.
CANONICAL_MEDIA_SHA256="${CANONICAL_MEDIA_SHA256:-230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae}"
CANONICAL_SUBTITLE_SHA256="${CANONICAL_SUBTITLE_SHA256:-24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d}"
# Two DISTINCT durations of the canonical fixture, kept as separate expectations:
#   * video-timeline = AVURLAsset.duration (what the app's NLE timeline uses) —
#     the analyzer's duration acceptance gate matches THIS value,
#   * container/audio = the container/audio duration (~0.018s longer) — recorded as
#     separate evidence, not the acceptance gate.
# CANONICAL_DURATION_SECONDS is retained as a backward-compatible alias for the
# video-timeline value so existing callers keep working.
CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS="${CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS:-${CANONICAL_DURATION_SECONDS:-1800.003}}"
CANONICAL_CONTAINER_DURATION_SECONDS="${CANONICAL_CONTAINER_DURATION_SECONDS:-1800.021333}"
CANONICAL_DURATION_SECONDS="$CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS"
CANONICAL_SUBTITLE_COUNT="${CANONICAL_SUBTITLE_COUNT:-1000}"
CANONICAL_SOURCE_FPS="${CANONICAL_SOURCE_FPS:-60000/1001}"

# RUN_STAMP is unique by default so a fresh live run never reuses a prior run's
# remote media namespace or local output. The plan-only path never stages media, so
# it keeps the stable "plan" stamp. A caller may pin RUN_STAMP explicitly, but then
# the OUTPUT_DIR guard below refuses to overwrite an existing run unless
# CLEAN_OUTPUT_DIR=1, so stale cache/logs cannot masquerade as a new cold run.
if [[ "$PLAN_ONLY" == "1" ]]; then
  RUN_STAMP="${RUN_STAMP:-plan}"
else
  RUN_STAMP="${RUN_STAMP:-$(date -u +%Y%m%dT%H%M%SZ)-$$}"
fi
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/project-open-waveform-ab-$RUN_STAMP}"

# ---- Plan construction ------------------------------------------------------
# Emit one JSON object per launch. The ordering interleaves each cold launch with
# its paired warm launch so the warm reuses the cold's freshly staged media path.
emit_plan() {
  printf '['
  local first=1
  local index=0
  local flag rep group cold build install skip_build skip_media namespace lifecycle
  for flag in 0 1; do
    for ((rep = 1; rep <= REPETITIONS; rep++)); do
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
        if [[ "$index" == "$((2 * 2 * REPETITIONS))" && "$flag" == "1" ]]; then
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

PLAN_JSON="$(emit_plan)"

if [[ "$PLAN_ONLY" == "1" ]]; then
  # Prove the matrix shape without any device work.
  BUILD_COUNT=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; p=json.load(sys.stdin); print(sum(1 for r in p if r["build"]))')
  LAUNCH_COUNT=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))')
  printf '%s\n' "$PLAN_JSON"
  echo "PLAN_ONLY: launches=$LAUNCH_COUNT builds=$BUILD_COUNT repetitions=$REPETITIONS" >&2
  exit 0
fi

# ---- Live device path (connected device) ------------------------------------
# Production vs internal-test-harness gate (rev17). The per-launch executable and the
# remote-namespace probe are caller-replaceable ONLY inside the harness; the production
# acceptance command pins the committed defaults at the canonical script path and
# refuses any override, so no synthetic runner/probe can be selected by a real run.
AB_INTERNAL_TEST_HARNESS="${AB_INTERNAL_TEST_HARNESS:-0}"
if [[ "$AB_INTERNAL_TEST_HARNESS" == "1" ]]; then
  HARNESS_MODE="test"
  # Test-only seams: a synthetic runner/probe can drive the full pipeline with no USB.
  # The run is stamped harness_mode="test" so its analysis is never a production PASS.
  RUN_BETA_DEVICE_TEST_BIN="${RUN_BETA_DEVICE_TEST_BIN:-$SCRIPT_DIR/run_beta_device_test.sh}"
  REMOTE_NAMESPACE_PROBE_BIN="${REMOTE_NAMESPACE_PROBE_BIN:-$SCRIPT_DIR/probe_remote_cold_namespace.sh}"
else
  HARNESS_MODE="production"
  # Committed executables only — caller overrides are ignored. This is what makes a
  # fake runner + fake device unable to synthesize a production analysis PASS.
  RUN_BETA_DEVICE_TEST_BIN="$SCRIPT_DIR/run_beta_device_test.sh"
  REMOTE_NAMESPACE_PROBE_BIN="$SCRIPT_DIR/probe_remote_cold_namespace.sh"
  for committed_bin in "$RUN_BETA_DEVICE_TEST_BIN" "$REMOTE_NAMESPACE_PROBE_BIN"; do
    if [[ ! -f "$committed_bin" || ! -x "$committed_bin" ]]; then
      echo "Production acceptance requires the committed executable at: $committed_bin (rev17)." >&2
      exit 2
    fi
    case "$committed_bin" in
      "$SCRIPT_DIR/"*) : ;;
      *) echo "Refusing a non-canonical device runner/probe path: $committed_bin (rev17)." >&2; exit 2 ;;
    esac
  done
fi
CANONICAL_MEDIA_PATH="${CANONICAL_MEDIA_PATH:-}"
CANONICAL_SUBTITLE_PATH="${CANONICAL_SUBTITLE_PATH:-}"
REMOTE_NAMESPACE_ROOT="${REMOTE_NAMESPACE_ROOT:-Library/Caches/TaptionBetaDeviceTest}"
BUNDLE_ID_FOR_READBACK="${BUNDLE_ID:-com.taption.app}"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. The live 12-launch A/B needs a connected device." >&2
  echo "Set DEVICE_ID=<device-id> (see: xcrun devicectl list devices), or run with" >&2
  echo "PLAN_ONLY=1 / --dry-run to only emit the launch plan." >&2
  exit 2
fi
if [[ -z "$CANONICAL_MEDIA_PATH" || ! -f "$CANONICAL_MEDIA_PATH" ]]; then
  echo "CANONICAL_MEDIA_PATH must point at the canonical MP4 fixture: '$CANONICAL_MEDIA_PATH'" >&2
  exit 2
fi
if [[ -z "$CANONICAL_SUBTITLE_PATH" || ! -f "$CANONICAL_SUBTITLE_PATH" ]]; then
  echo "CANONICAL_SUBTITLE_PATH must point at the canonical SRT fixture: '$CANONICAL_SUBTITLE_PATH'" >&2
  exit 2
fi

# Refuse (or, with CLEAN_OUTPUT_DIR=1, clean) a pre-existing output directory so a
# stale run's cached logs/manifest/analysis cannot be re-read and pass as a fresh
# cold run. This is the local half of the "no stale proof" gate; the unique
# RUN_STAMP is the remote half (each cold launch stages a run-stamped remote
# namespace no prior run ever wrote).
if [[ -e "$OUTPUT_DIR" ]]; then
  if [[ -n "$(ls -A "$OUTPUT_DIR" 2>/dev/null)" ]]; then
    if [[ "${CLEAN_OUTPUT_DIR:-0}" == "1" ]]; then
      echo "Cleaning existing non-empty OUTPUT_DIR before the run: $OUTPUT_DIR" >&2
      rm -rf "${OUTPUT_DIR:?}/"*
    else
      echo "OUTPUT_DIR already exists and is non-empty: $OUTPUT_DIR" >&2
      echo "Refusing to reuse it so stale cache/logs cannot masquerade as a new cold run." >&2
      echo "Use a fresh RUN_STAMP/OUTPUT_DIR, or pass CLEAN_OUTPUT_DIR=1 to wipe it." >&2
      exit 5
    fi
  fi
fi

# Pinned build identity for provenance + the analyzer's exact-SHA binding.
#
# App version/build are read from source (kept in lockstep with the built Info.plist
# by validate_version.sh). The exact commit SHA, however, is derived INDEPENDENTLY
# from git — NOT from BuildInfo.commitSHA (rev13 gate 1): a source constant can never
# equal the commit that changes it, so pinning the manifest expectation to that
# constant is circular. The manifest expects `git rev-parse HEAD`, and that exact
# full HEAD is injected into the built artifact's Info.plist (TaptionBuildCommitSHA)
# at build time; on device the app reads that compiled value and the analyzer fails
# closed if the two independent sources disagree (a stale/parent-SHA binary fails).
EXPECTED_APP_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$ROOT_DIR/Taption/Core/Common/AppVersion.swift" | head -n 1)"
EXPECTED_APP_BUILD="$(sed -n 's/.*CURRENT_PROJECT_VERSION = \(.*\);/\1/p' "$ROOT_DIR/taption.xcodeproj/project.pbxproj" | sort -u | head -n 1)"

# Exact-SHA provenance (rev13 gate 1, hardened rev14): the acceptance/expected commit
# SHA is bound UNCONDITIONALLY to the exact worktree HEAD — never a caller override.
# rev13 resolved it as ${TAPTION_BUILD_COMMIT_SHA:-git HEAD}, so a caller could supply a
# stale/parent SHA and make BOTH the manifest expectation and the injected artifact
# identity agree on that false value (Dex spoofed 1111… → manifest expected 1111… → pass).
EXPECTED_COMMIT_SHA="$(git -C "$ROOT_DIR" rev-parse HEAD 2>/dev/null || echo "")"
if [[ -z "$EXPECTED_COMMIT_SHA" ]]; then
  echo "Could not resolve the exact git HEAD for the manifest commit expectation." >&2
  echo "Run the live A/B inside the git worktree." >&2
  exit 2
fi

# TAPTION_BUILD_COMMIT_SHA is honored ONLY as the build-injection value and ONLY when
# it EXACTLY equals git HEAD; a mismatched caller override is rejected here, before any
# build/install/stage, with NO exception. rev15 kept a test-only spoof opt-in (an env
# flag plus a non-default runner-binary path) that let the manifest expectation be
# overridden to a spoofed SHA; a wrapper/symlink around the real runner satisfied the
# path check while still doing real USB work, so caller-controlled provenance could
# pass. That seam is removed: the acceptance SHA is UNCONDITIONALLY the
# exact worktree HEAD and there is no override path. Synthetic host-driver tests exercise
# the full pipeline against a real temp git HEAD (a committed throwaway worktree), never
# by spoofing this production provenance seam.
if [[ -n "${TAPTION_BUILD_COMMIT_SHA:-}" && "$TAPTION_BUILD_COMMIT_SHA" != "$EXPECTED_COMMIT_SHA" ]]; then
  echo "TAPTION_BUILD_COMMIT_SHA=$TAPTION_BUILD_COMMIT_SHA does not equal git HEAD $EXPECTED_COMMIT_SHA." >&2
  echo "The acceptance SHA is bound to the exact worktree HEAD; refusing to build/install a spoofed provenance." >&2
  exit 2
fi

# ---- Fail-closed clean-source gate (rev17) ----------------------------------
# The acceptance SHA is bound to git HEAD, so the build MUST come from that exact
# committed source. Reject ANY dirty tracked/untracked build-linked local input or dirty
# submodule before build/install/hash — a binary compiled from uncommitted code/config
# would otherwise carry the clean HEAD SHA and pass exact-SHA analysis. The gate now
# covers every local source/config/framework/test-host/UI-test input the Xcode project
# links, not just the app/tests/scripts (rev16 omitted Packages/ThirdParty/Config and the
# test-host/UI-test targets). Build/runtime artifacts (Reports/) and repo docs/ stay
# OUTSIDE the gate: they are outputs, not the product source the acceptance SHA
# identifies. There is NO dirty-source override: the check ALWAYS runs, and a failure of
# the Git status/submodule command itself fails closed (it is never treated as clean).
SOURCE_CLEAN_PATHSPECS=(
  Taption TaptionTests TaptionTestsApp TaptionUITests Scripts
  Packages ThirdParty Config taption.xcodeproj
)
if ! dirty_source="$(git -C "$ROOT_DIR" status --porcelain -- "${SOURCE_CLEAN_PATHSPECS[@]}")"; then
  echo "Refusing to build: 'git status' failed; cannot prove the product source is clean (rev17)." >&2
  echo "The acceptance SHA is bound to git HEAD; a build whose source cannot be proven clean fails closed." >&2
  exit 7
fi
if [[ -n "$dirty_source" ]]; then
  echo "Refusing to build: product source is dirty (tracked/untracked changes not in HEAD)." >&2
  echo "A binary built from uncommitted source would falsely carry the clean HEAD SHA (rev17)." >&2
  echo "Dirty paths:" >&2
  printf '%s\n' "$dirty_source" >&2
  echo "Commit or stash the changes; there is no dirty-source override for a real acceptance run." >&2
  exit 7
fi
if ! submodule_status="$(git -C "$ROOT_DIR" submodule status --recursive)"; then
  echo "Refusing to build: 'git submodule status' failed; cannot prove submodules are clean (rev17)." >&2
  exit 7
fi
dirty_submodule="$(printf '%s\n' "$submodule_status" | grep -E '^[+U]' || true)"
if [[ -n "$dirty_submodule" ]]; then
  echo "Refusing to build: a submodule is dirty or on an uncommitted checkout (rev17)." >&2
  printf '%s\n' "$dirty_submodule" >&2
  exit 7
fi

mkdir -p "$OUTPUT_DIR"
printf '%s\n' "$PLAN_JSON" > "$OUTPUT_DIR/plan.json"
COMMANDS_LOG="$OUTPUT_DIR/commands.log"
: > "$COMMANDS_LOG"

MEDIA_FILENAME="canonical.mp4"
SUBTITLE_FILENAME="canonical.srt"

# Drive each planned launch in order. The plan interleaves each cold launch with
# its paired warm launch, so the warm reuses the cold's freshly staged remote
# namespace with no rebuild/reinstall.
LAUNCH_COUNT=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))')
# rev15 gate 4: abort the matrix on the FIRST failed in-app completion / precondition
# so a real FAIL does not keep re-copying the ~1.86 GB cold fixture for the remaining
# launches. Empty until an abort actually happens.
ABORTED_INDEX=""
ABORT_REASON=""
for ((i = 0; i < LAUNCH_COUNT; i++)); do
  row=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; print(json.dumps(json.load(sys.stdin)['"$i"']))')
  index=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["index"])')
  group=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["group"])')
  reuse_flag=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["reuse_flag"])')
  skip_build=$(printf '%s' "$row" | python3 -c 'import sys,json;print("1" if json.load(sys.stdin)["skip_build"] else "0")')
  skip_media=$(printf '%s' "$row" | python3 -c 'import sys,json;print("1" if json.load(sys.stdin)["skip_media_copy"] else "0")')
  namespace=$(printf '%s' "$row" | python3 -c 'import sys,json;print(json.load(sys.stdin)["media_namespace"])')
  lifecycle=$(printf '%s' "$row" | python3 -c 'import sys,json;print("1" if json.load(sys.stdin)["lifecycle_assert"] else "0")')

  run_report_dir="$OUTPUT_DIR/run-$index"
  remote_test_dir="$REMOTE_NAMESPACE_ROOT/reuse-$RUN_STAMP-$namespace"

  # rev13 gate 4: before a cold launch stages fresh media, prove its remote
  # namespace is absent (or fail closed). A warm launch deliberately reuses its
  # paired cold's just-staged namespace and is not re-probed.
  if [[ "$skip_media" == "0" ]]; then
    namespace_probe_status=0
    env DEVICE_ID="$DEVICE_ID" \
        BUNDLE_ID="$BUNDLE_ID_FOR_READBACK" \
        REMOTE_TEST_DIR="$remote_test_dir" \
        REMOTE_NAMESPACE_PROBE_JSON="$OUTPUT_DIR/run-$index.remote-namespace-probe.json" \
        "$REMOTE_NAMESPACE_PROBE_BIN" \
        >"$OUTPUT_DIR/run-$index.remote-namespace-probe.log" 2>&1 || namespace_probe_status=$?
    if [[ "$namespace_probe_status" != "0" ]]; then
      echo "Remote cold namespace preflight failed for run $index ($remote_test_dir)." >&2
      echo "Refusing to stage a cold run over stale remote state (rev13 gate 4)." >&2
      echo "See $OUTPUT_DIR/run-$index.remote-namespace-probe.log" >&2
      exit 6
    fi
    remote_namespace_precheck="absent"
  else
    remote_namespace_precheck="reuse_paired_cold"
  fi

  run_env=(
    "DEVICE_ID=$DEVICE_ID"
    "TEST_PLAN=project_open_waveform_ab"
    "TAPTION_BETA_DEVICE_TEST_PLAN=project_open_waveform_ab"
    "MEDIA_PATH=$CANONICAL_MEDIA_PATH"
    "MEDIA_FILENAME=$MEDIA_FILENAME"
    "SUBTITLE_PATH=$CANONICAL_SUBTITLE_PATH"
    "SUBTITLE_FILENAME=$SUBTITLE_FILENAME"
    "STAGE_PAIRED_SUBTITLE=1"
    "SKIP_BUILD=$skip_build"
    "SKIP_MEDIA_COPY=$skip_media"
    "REMOTE_TEST_DIR=$remote_test_dir"
    "REPORT_DIR=$run_report_dir"
    "RUN_ID=reuse-$RUN_STAMP-$index"
    "DURATION_SECONDS=1800"
    "ANALYZE_BETA_DEVICE_TEST=0"
    "AISS_NLE_WAVEFORM_SOURCE_REUSE=$reuse_flag"
    "AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE=$lifecycle"
    "AB_GROUP=$group"
    # Unique per-launch host identity forwarded into the device ENV_JSON so the
    # in-app plan binds each of the 12 proof logs to its own launch (the remote
    # directory name alone is shared between a cold launch and its warm pair).
    "TAPTION_BETA_DEVICE_TEST_HOST_RUN_ID=reuse-$RUN_STAMP-$index"
    "TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX=$index"
    "TAPTION_BETA_DEVICE_TEST_HOST_GROUP=$group"
    "TAPTION_BETA_DEVICE_TEST_HOST_NAMESPACE=$namespace"
    # Expected build identity, so the harness seam (fake runner) can echo the same
    # values the manifest pins. The real run_beta_device_test.sh ignores the AB_*
    # aliases and the real app emits its own compiled Info.plist values independently.
    "AB_EXPECTED_APP_VERSION=$EXPECTED_APP_VERSION"
    "AB_EXPECTED_APP_BUILD=$EXPECTED_APP_BUILD"
    "AB_EXPECTED_COMMIT_SHA=$EXPECTED_COMMIT_SHA"
    "AB_EXPECTED_MEDIA_SHA256=$CANONICAL_MEDIA_SHA256"
    "AB_EXPECTED_SUBTITLE_SHA256=$CANONICAL_SUBTITLE_SHA256"
    # Real child inputs (rev13): inject the exact HEAD into the built artifact and
    # require the exact installed version/build on the readback of the build launch.
    "TAPTION_BUILD_COMMIT_SHA=$EXPECTED_COMMIT_SHA"
    "EXPECTED_APP_VERSION=$EXPECTED_APP_VERSION"
    "EXPECTED_APP_BUILD=$EXPECTED_APP_BUILD"
  )

  {
    printf 'launch index=%s group=%s reuse=%s skip_build=%s skip_media=%s namespace=%s lifecycle=%s\n' \
      "$index" "$group" "$reuse_flag" "$skip_build" "$skip_media" "$namespace" "$lifecycle"
    printf 'env %s %s\n' "${run_env[*]}" "$RUN_BETA_DEVICE_TEST_BIN"
  } >> "$COMMANDS_LOG"

  launch_status=0
  env "${run_env[@]}" "$RUN_BETA_DEVICE_TEST_BIN" \
    > "$OUTPUT_DIR/run-$index.stdout.log" 2> "$OUTPUT_DIR/run-$index.stderr.log" \
    || launch_status=$?

  collected_log="$run_report_dir/beta-device-test.jsonl"
  run_log_dest="$OUTPUT_DIR/run-$index.jsonl"
  if [[ -f "$collected_log" ]]; then
    cp "$collected_log" "$run_log_dest"
  else
    : > "$run_log_dest"
  fi

  # Fold the child's ACTUAL terminate + execution result artifacts (rev13 gates
  # 5/7) into the per-run meta, plus the cold-namespace precheck (gate 4), so the
  # manifest carries real host-side outcomes rather than requested plan metadata.
  python3 - "$OUTPUT_DIR/run-$index.meta.json" "$index" "$group" "$reuse_flag" \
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

  # rev15 gate 4: read this launch's ACTUAL in-app completion status from its
  # collected proof log. A precondition failure returns early WITHOUT a completion
  # event (status "absent"); an honest FAIL emits status "failed". Either — or a
  # nonzero host launch exit — aborts the remaining launches immediately, BEFORE the
  # next cold launch re-stages the ~1.86 GB fixture. The per-run terminate/meta
  # evidence already written above is preserved; the manifest + analyzer still run
  # over what was collected so the FAIL is explicit rather than silently truncated.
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
    "$index" "$launch_status" "$completion_status" >> "$COMMANDS_LOG"
  if [[ "$launch_status" != "0" || "$completion_status" != "ok" ]]; then
    ABORTED_INDEX="$index"
    ABORT_REASON="launch_exit=$launch_status,completion=$completion_status"
    echo "Run $index FAILED ($ABORT_REASON). Aborting the remaining launches before the next cold ~1.86 GB fixture copy (rev15 gate 4)." >&2
    printf 'aborted after index=%s reason=%s\n' "$ABORTED_INDEX" "$ABORT_REASON" >> "$COMMANDS_LOG"
    break
  fi
done

# ---- Manifest + automatic analysis -----------------------------------------
# Stream the host SHA-256 in bounded 1 MiB chunks (rev13 gate 2): the canonical MP4
# is ~1.86 GB, so an open-read-whole would balloon host memory. This mirrors the
# device-side streaming hasher exactly.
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
CANONICAL_MEDIA_SHA256_ACTUAL=$(stream_sha256 "$CANONICAL_MEDIA_PATH")
CANONICAL_SUBTITLE_SHA256_ACTUAL=$(stream_sha256 "$CANONICAL_SUBTITLE_PATH")

INSTALLED_APP_READBACK_PATH="$OUTPUT_DIR/run-1/device-installed-app.json"
INSTALLED_APP_READBACK_PARSED_PATH="$OUTPUT_DIR/run-1/device-installed-app-parsed.json"

# ---- Connected-device identity (rev17 physical provenance) -------------------
# Capture the RAW `devicectl list devices` output and confirm the acceptance DEVICE_ID
# appears in it, so the manifest binds the run to a physically connected device. In the
# internal test harness there is no USB; the listing is skipped and the analyzer marks
# the run non-production instead of demanding raw devicectl evidence.
DEVICE_LISTING_LOG="$OUTPUT_DIR/device-listing.log"
DEVICE_LISTING_PRESENT=false
if [[ "$HARNESS_MODE" == "production" ]]; then
  if xcrun devicectl list devices >"$DEVICE_LISTING_LOG" 2>&1; then
    if grep -q -- "$DEVICE_ID" "$DEVICE_LISTING_LOG"; then
      DEVICE_LISTING_PRESENT=true
    fi
  fi
fi
PROVENANCE_JSON="$(python3 - "$HARNESS_MODE" "$DEVICE_ID" "$(basename "$DEVICE_LISTING_LOG")" "$DEVICE_LISTING_PRESENT" <<'PY'
import json, sys
harness_mode, device_id, listing_log, listing_present = sys.argv[1:5]
print(json.dumps({
    "harness_mode": harness_mode,
    "device_id": device_id,
    "device_listing_log": listing_log,
    "device_listing_present": listing_present == "true",
}))
PY
)"

MANIFEST_PATH="$OUTPUT_DIR/manifest.json"
python3 - "$MANIFEST_PATH" "$PLAN_JSON" "$CANONICAL_MEDIA_PATH" "$CANONICAL_SUBTITLE_PATH" \
  "$CANONICAL_MEDIA_SHA256" "$CANONICAL_SUBTITLE_SHA256" \
  "$CANONICAL_DURATION_SECONDS" "$CANONICAL_SUBTITLE_COUNT" "$CANONICAL_SOURCE_FPS" \
  "$CANONICAL_MEDIA_SHA256_ACTUAL" "$CANONICAL_SUBTITLE_SHA256_ACTUAL" \
  "$OUTPUT_DIR" "$RUN_STAMP" "$EXPECTED_APP_VERSION" "$EXPECTED_APP_BUILD" \
  "$EXPECTED_COMMIT_SHA" "$INSTALLED_APP_READBACK_PATH" "$BUNDLE_ID_FOR_READBACK" \
  "$INSTALLED_APP_READBACK_PARSED_PATH" "$CANONICAL_CONTAINER_DURATION_SECONDS" \
  "$ABORTED_INDEX" "$ABORT_REASON" "$PROVENANCE_JSON" <<'PY'
import json, os, sys
(dest, plan_json, media_path, subtitle_path, media_sha, subtitle_sha,
 duration, cue_count, fps, media_sha_actual, subtitle_sha_actual,
 output_dir, run_stamp, app_version, app_build, commit_sha,
 readback_path, bundle_id, readback_parsed_path,
 container_duration, aborted_index, abort_reason) = sys.argv[1:23]
provenance = json.loads(sys.argv[23])
plan = json.loads(plan_json)
# The pinned canonical hashes and the freshly recomputed hashes must agree, or the
# fixture on disk is not the immutable canonical media the analyzer expects.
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
        # Unique per-launch identity the in-app plan must echo back verbatim.
        "expected_run_id": f"reuse-{run_stamp}-{idx}",
        # Launch meta + exit status folded straight into the manifest (rev12): the
        # analyzer gates on these, so a nonzero or missing launch fails closed.
        "launch_exit_status": meta.get("launch_exit_status"),
        "remote_test_dir": meta.get("remote_test_dir"),
        "media_namespace": meta.get("media_namespace"),
        "skip_build": meta.get("skip_build"),
        "skip_media_copy": meta.get("skip_media_copy"),
        # Actual host-side outcomes (rev13 gates 4/5/7): the real termination
        # acknowledgement, the real per-launch execution result, and the cold
        # namespace precheck — enforced by the analyzer, not just recorded.
        "remote_namespace_precheck": meta.get("remote_namespace_precheck"),
        "host_terminate": meta.get("host_terminate"),
        "actual_execution": meta.get("actual_execution"),
    })

# Installed-app readback provenance from the single build/install launch (rev13
# gate 3): persist the PARSED identity (bundle id, exact version, bundleVersion),
# not a present-only substring boolean.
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
    # Video-timeline duration (AVURLAsset.duration) — the acceptance gate value.
    # `expected_duration_seconds` stays as the analyzer's primary gate key.
    "expected_duration_seconds": float(duration),
    "expected_video_timeline_duration_seconds": float(duration),
    # Container/audio duration — separate evidence, not the acceptance gate.
    "expected_container_duration_seconds": float(container_duration),
    "expected_source_fps": fps,
    # rev15 gate 4: if the runner aborted the matrix on a failed launch, record it so
    # the FAIL is explicit (the analyzer still fails closed on the missing run logs).
    "aborted_after_index": int(aborted_index) if aborted_index else None,
    "abort_reason": abort_reason or None,
    "expected_app_version": app_version,
    "expected_app_build": app_build,
    "expected_commit_sha": commit_sha,
    "host_run_stamp": run_stamp,
    # rev17 physical-provenance binding. In production the analyzer demands raw devicectl
    # evidence (device listing + per-run launch/build/install/readback logs) bound to this
    # connected device; a "test" harness_mode marks the run non-production (no USB).
    "harness_mode": provenance["harness_mode"],
    "device_identity": {
        "device_id": provenance["device_id"],
        "listing_log": provenance["device_listing_log"],
        "listing_present": provenance["device_listing_present"],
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

echo "manifest=$MANIFEST_PATH"
echo "commands=$COMMANDS_LOG"
echo "output_dir=$OUTPUT_DIR"
echo "Analyzing collected 12-run logs..." >&2
python3 "$SCRIPT_DIR/analyze_project_open_waveform_ab.py" \
  --manifest "$MANIFEST_PATH" \
  --json-out "$OUTPUT_DIR/analysis.json" \
  --tsv-out "$OUTPUT_DIR/analysis.tsv"
analysis_status=$?
echo "analysis=$OUTPUT_DIR/analysis.json"
exit "$analysis_status"
