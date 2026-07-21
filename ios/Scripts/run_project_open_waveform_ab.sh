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
# RUN_BETA_DEVICE_TEST_BIN overrides the per-launch executable (a test seam); it
# defaults to run_beta_device_test.sh.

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
CANONICAL_DURATION_SECONDS="${CANONICAL_DURATION_SECONDS:-1800.021333}"
CANONICAL_SUBTITLE_COUNT="${CANONICAL_SUBTITLE_COUNT:-1000}"
CANONICAL_SOURCE_FPS="${CANONICAL_SOURCE_FPS:-60000/1001}"

RUN_STAMP="${RUN_STAMP:-plan}"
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
RUN_BETA_DEVICE_TEST_BIN="${RUN_BETA_DEVICE_TEST_BIN:-$SCRIPT_DIR/run_beta_device_test.sh}"
CANONICAL_MEDIA_PATH="${CANONICAL_MEDIA_PATH:-}"
CANONICAL_SUBTITLE_PATH="${CANONICAL_SUBTITLE_PATH:-}"
REMOTE_NAMESPACE_ROOT="${REMOTE_NAMESPACE_ROOT:-Library/Caches/TaptionBetaDeviceTest}"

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

  python3 - "$OUTPUT_DIR/run-$index.meta.json" "$index" "$group" "$reuse_flag" \
    "$skip_build" "$skip_media" "$namespace" "$lifecycle" "$launch_status" \
    "$remote_test_dir" "$run_report_dir" <<'PY'
import json, sys
(dest, index, group, reuse_flag, skip_build, skip_media,
 namespace, lifecycle, status, remote, report) = sys.argv[1:12]
json.dump({
    "index": int(index), "group": group, "reuse_flag": reuse_flag,
    "skip_build": skip_build == "1", "skip_media_copy": skip_media == "1",
    "media_namespace": namespace, "lifecycle_assert": lifecycle == "1",
    "launch_exit_status": int(status),
    "remote_test_dir": remote, "report_dir": report,
}, open(dest, "w"), indent=2)
PY
done

# ---- Manifest + automatic analysis -----------------------------------------
CANONICAL_MEDIA_SHA256_ACTUAL=$(python3 -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$CANONICAL_MEDIA_PATH")
CANONICAL_SUBTITLE_SHA256_ACTUAL=$(python3 -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$CANONICAL_SUBTITLE_PATH")

MANIFEST_PATH="$OUTPUT_DIR/manifest.json"
python3 - "$MANIFEST_PATH" "$PLAN_JSON" "$CANONICAL_MEDIA_PATH" "$CANONICAL_SUBTITLE_PATH" \
  "$CANONICAL_MEDIA_SHA256" "$CANONICAL_SUBTITLE_SHA256" \
  "$CANONICAL_DURATION_SECONDS" "$CANONICAL_SUBTITLE_COUNT" "$CANONICAL_SOURCE_FPS" \
  "$CANONICAL_MEDIA_SHA256_ACTUAL" "$CANONICAL_SUBTITLE_SHA256_ACTUAL" <<'PY'
import json, sys
(dest, plan_json, media_path, subtitle_path, media_sha, subtitle_sha,
 duration, cue_count, fps, media_sha_actual, subtitle_sha_actual) = sys.argv[1:12]
plan = json.loads(plan_json)
runs = [{
    "index": r["index"], "group": r["group"], "reuse_flag": r["reuse_flag"],
    "rep": r["rep"], "cold": r["cold"], "lifecycle_assert": r["lifecycle_assert"],
    "log": f"run-{r['index']}.jsonl",
} for r in plan]
# The pinned canonical hashes and the freshly recomputed hashes must agree, or the
# fixture on disk is not the immutable canonical media the analyzer expects.
if media_sha_actual != media_sha:
    sys.stderr.write(f"canonical media hash drift: {media_sha_actual} != pinned {media_sha}\n")
    raise SystemExit(3)
if subtitle_sha_actual != subtitle_sha:
    sys.stderr.write(f"canonical subtitle hash drift: {subtitle_sha_actual} != pinned {subtitle_sha}\n")
    raise SystemExit(3)
json.dump({
    "media_path": media_path,
    "subtitle_path": subtitle_path,
    "expected_media_sha256": media_sha,
    "expected_subtitle_sha256": subtitle_sha,
    "expected_subtitle_count": int(cue_count),
    "expected_duration_seconds": float(duration),
    "expected_source_fps": fps,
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
