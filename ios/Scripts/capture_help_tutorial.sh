#!/usr/bin/env bash
set -euo pipefail

# Mac-side Help TUTORIAL capture host.
#
# Captures, per tutorial step:
#   1. a STILL of the real UI in that step's forced state, marker-gated and
#      fail-closed through the existing HelpScreenshotCaptureUITests, and
#   2. a CLIP — a real `simctl io recordVideo` recording of the app sitting in
#      (and settling into) that same forced state.
#
# Both land in a STAGING directory first. Nothing is written into the shipping
# Help bundles automatically: the clips and stills are reviewed, then promoted.
# The clip uses a marker/recorder handshake and a requested real interaction;
# launch frames, static captures and stale output fail closed.
#
# Usage:
#   Scripts/capture_help_tutorial.sh --step <stepID>
#   Scripts/capture_help_tutorial.sh --all
#   Scripts/capture_help_tutorial.sh --all --print-commands
#
# Selection (exactly one):
#   --step <id>        capture one step (any reachability; follow-ups are flagged).
#   --all              capture all 28 tutorial steps.
#   --all-immediate    capture every launch-reproducible step; SKIP follow-ups.
#
# Options:
#   --output-dir <p>   staging dir (default ios/Reports/HelpTutorial/staging)
#   --device <id>      simulator udid (else booted)
#   --video-path <p>   owner-free fixture video for preloading steps
#   --srt-path <p>     owner-free fixture SRT for preloading steps
#   --settle <s>       seconds to let the forced state settle before the still
#   --host-bundle-id <id>
#                      bundle id the STILL is captured from. Defaults to
#                      `com.taption.studio.tests`, because the Help force-state
#                      seams and the `help.shot.ready.*` marker live in
#                      `Taption/test/` which is a membership exception on the
#                      plain `Taption` app target. That host renders the same
#                      chrome-free `ContentView()` under
#                      `TAPTION_XCUI_EDITOR_HOST=1`. The clip uses the same host
#                      because that target owns the internal marker seam.
#   --still-scheme <s> scheme used to build/run the still XCUITest. Defaults to
#                      `TaptionPhysicalUITests`, the scheme that builds the
#                      `Taption Tests` host.
#   --clip-only        skip the separate still PNG; useful for all 28 tutorial
#                      clips, where some valid before-states are intentionally
#                      identical and the still duplicate guard must stay strict.
#   --print-commands   print the resolved plan as JSON and exit
#
# Exit codes: 0 ok; 1 a capture failed; 2 usage error.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGISTRY_PY="$ROOT_DIR/Scripts/lib/help_tutorial_registry.py"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="${SCHEME:-Taption}"
UITEST_TARGET="${UITEST_TARGET:-TaptionUITests}"
UITEST_CLASS="${UITEST_CLASS:-HelpScreenshotCaptureUITests}"
UITEST_METHOD="${UITEST_METHOD:-testCaptureRequestedHelpScreenshot}"
CLIP_UITEST_METHOD="${CLIP_UITEST_METHOD:-testRecordRequestedHelpTutorialClip}"
BUNDLE_ID="${BUNDLE_ID:-com.taption.studio}"
OUTPUT_DIR="${HELP_TUTORIAL_OUTPUT_DIR:-$ROOT_DIR/Reports/HelpTutorial/staging}"
# Optional explicit derived data. `test-without-building` only finds products in
# the location the preceding build used, so when the build is done with
# -derivedDataPath this MUST be the same path -- otherwise the still step fails
# with "no such module"/missing test bundle.
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-}"
DEVICE_ID="${DEVICE_ID:-}"
# The still must come from the host that actually compiles the marker seam.
HOST_BUNDLE_ID="${HELP_TUTORIAL_HOST_BUNDLE_ID:-com.taption.studio.tests}"
STILL_SCHEME="${STILL_SCHEME:-TaptionPhysicalUITests}"
VIDEO_PATH="${HELP_TUTORIAL_VIDEO_PATH:-}"
SRT_PATH="${HELP_TUTORIAL_SRT_PATH:-}"
LANGUAGE="${HELP_TUTORIAL_LANGUAGE:-en}"
SETTLE="${SETTLE:-4}"
MARKER_TIMEOUT="${MARKER_TIMEOUT:-30}"
PRINT_ONLY=0
CLIP_ONLY=0
SELECTION=""

usage() { sed -n '2,40p' "${BASH_SOURCE[0]}"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --step) SELECTION="$2"; shift 2 ;;
    --all) SELECTION="__all_steps__"; shift ;;
    --all-immediate) SELECTION="__all__"; shift ;;
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    --device) DEVICE_ID="$2"; shift 2 ;;
    --video-path) VIDEO_PATH="$2"; shift 2 ;;
    --srt-path) SRT_PATH="$2"; shift 2 ;;
    --language) LANGUAGE="$2"; shift 2 ;;
    --settle) SETTLE="$2"; shift 2 ;;
    --host-bundle-id) HOST_BUNDLE_ID="$2"; shift 2 ;;
    --still-scheme) STILL_SCHEME="$2"; shift 2 ;;
    --clip-only) CLIP_ONLY=1; shift ;;
    --print-commands) PRINT_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$SELECTION" ]] || { echo "select --step <id>, --all, or --all-immediate" >&2; exit 2; }
case "$LANGUAGE" in
  en|ko) ;;
  *) echo "--language must be en or ko" >&2; exit 2 ;;
esac
# The XCUITest runner writes directly to this host path. Resolve caller-relative
# paths before forwarding them so a path such as ios/Reports/ALL922P002-help is
# not interpreted inside the simulator/test runner as /ios/Reports/....
if [[ "$OUTPUT_DIR" != /* ]]; then
  OUTPUT_DIR="$(pwd -P)/$OUTPUT_DIR"
fi
PY="${PYTHON:-python3}"
# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/build_lock.sh"

if [[ "$SELECTION" == "__all_steps__" ]]; then
  STEPS="$("$PY" "$REGISTRY_PY" list-all)"
elif [[ "$SELECTION" == "__all__" ]]; then
  STEPS="$("$PY" "$REGISTRY_PY" list-immediate)"
else
  STEPS="$SELECTION"
fi

if [[ "$PRINT_ONLY" == "1" ]]; then
  # The plan printer reads REGISTRY_PY / VIDEO_PATH / SRT_PATH / OUTPUT_DIR from
  # the environment; without exporting them it dies with KeyError.
  export REGISTRY_PY VIDEO_PATH SRT_PATH OUTPUT_DIR
  "$PY" - "$STEPS" <<'PY'
import json, os, subprocess, sys
registry = os.environ["REGISTRY_PY"]
steps = sys.argv[1].split()
plan = []
for step in steps:
    env = json.loads(subprocess.check_output(
        [sys.executable, registry, "env", step,
         "--video-path", os.environ.get("VIDEO_PATH", ""),
         "--srt-path", os.environ.get("SRT_PATH", "")]))
    seconds = subprocess.check_output(
        [sys.executable, registry, "record-seconds", step]).decode().strip()
    crop = subprocess.check_output(
        [sys.executable, registry, "crop-region", step]).decode().strip()
    plan.append({"step": step, "env": env, "record_seconds": int(seconds),
                 "crop_region": crop})
print(json.dumps({"output_dir": os.environ["OUTPUT_DIR"], "plan": plan}, indent=2))
PY
  exit 0
fi

[[ -n "$DEVICE_ID" ]] || DEVICE_ID="booted"
mkdir -p "$OUTPUT_DIR"

capture_step() {
  local step="$1"
  echo "==> $step"

  if ! "$PY" "$REGISTRY_PY" crop-region "$step" >/dev/null 2>&1; then
    echo "    unknown step id; skipping"
    return 0
  fi

  # 1. Marker-gated still through the existing XCUITest host.
  # `${arr[@]+"${arr[@]}"}` instead of a bare `"${arr[@]}"`: the script runs under
  # `set -u` on macOS's bash 3.2, where expanding an EMPTY array is an
  # "unbound variable" hard error. Without this the still step died at the
  # xcodebuild line whenever DERIVED_DATA_PATH was unset (the default).
  local derived_args=()
  [[ -n "$DERIVED_DATA_PATH" ]] && derived_args+=("-derivedDataPath" "$DERIVED_DATA_PATH")

  # `xcodebuild test` forwards ONLY env vars carrying the TEST_RUNNER_ prefix
  # into the test runner process; a bare export never arrives. Without these the
  # XCUITest silently skips, exits 0, and the step reports success while writing
  # no PNG -- which is exactly the false-pass this used to produce. The scenario
  # env is handed over as JSON because the test (not xcodebuild) launches the app.
  local launch_env_json
  launch_env_json="$("$PY" "$REGISTRY_PY" env "$step" \
      --video-path "$VIDEO_PATH" --srt-path "$SRT_PATH")"

  if [[ "$CLIP_ONLY" != "1" ]]; then
    taption_build_lock_acquire || return 1
    set +e
    env \
        TEST_RUNNER_HELP_SHOT_REQUESTED=1 \
        TEST_RUNNER_HELP_SHOT_IMAGE="$step" \
        TEST_RUNNER_HELP_SHOT_MARKER_ID="help.shot.ready.$step" \
        TEST_RUNNER_HELP_SHOT_OUTPUT_DIR="$OUTPUT_DIR" \
        TEST_RUNNER_HELP_SHOT_MARKER_TIMEOUT="$MARKER_TIMEOUT" \
        TEST_RUNNER_HELP_SHOT_LAUNCH_ENV_JSON="$launch_env_json" \
        TEST_RUNNER_HELP_SHOT_LANGUAGE="$LANGUAGE" \
        TEST_RUNNER_HELP_SHOT_HOST_BUNDLE_ID="$HOST_BUNDLE_ID" \
        xcodebuild -project "$PROJECT_PATH" -scheme "$STILL_SCHEME" \
        -destination "platform=iOS Simulator,id=$DEVICE_ID" \
        ${derived_args[@]+"${derived_args[@]}"} \
        -skipPackagePluginValidation -skipMacroValidation \
        -collect-test-diagnostics never \
        -only-testing:"$UITEST_TARGET/$UITEST_CLASS/$UITEST_METHOD" \
        test-without-building >"$OUTPUT_DIR/.still-$step.log" 2>&1
    local xcode_status=$?
    set -e
    taption_build_lock_release
    if [[ "$xcode_status" != "0" ]]; then
      echo "    still: FAILED (marker not reached) — step left uncaptured"
      echo "    xcodebuild log: $OUTPUT_DIR/.still-$step.log (last 20 lines)"
      tail -20 "$OUTPUT_DIR/.still-$step.log" 2>/dev/null | sed 's/^/      /'
      return 1
    fi
  fi

  # 2. Marker-gated clip of the same forced state. The XCUITest launches the
  # host and writes `ready`; only then does this host start recordVideo and
  # acknowledge `recording`. This excludes SpringBoard and launch frames.
  # The test drives a real interaction and writes `done`, so a static launch
  # transition cannot satisfy the clip contract.
  local seconds
  seconds="$("$PY" "$REGISTRY_PY" record-seconds "$step")"
  local mp4="$OUTPUT_DIR/$step.mp4"
  local recorded_mp4="$OUTPUT_DIR/.recording-$step-$$-$(date +%s).mp4"
  local signal_dir="$OUTPUT_DIR/.clip-signals/$step-$$-$(date +%s)"
  local ready_signal="$signal_dir/ready"
  local recording_signal="$signal_dir/recording"
  local done_signal="$signal_dir/done"
  mkdir -p "$signal_dir"

  taption_build_lock_acquire || return 1
  set +e
  env \
      TEST_RUNNER_HELP_CLIP_REQUESTED=1 \
      TEST_RUNNER_HELP_SHOT_IMAGE="$step" \
      TEST_RUNNER_HELP_SHOT_MARKER_ID="help.shot.ready.$step" \
      TEST_RUNNER_HELP_SHOT_MARKER_TIMEOUT="$MARKER_TIMEOUT" \
      TEST_RUNNER_HELP_SHOT_LAUNCH_ENV_JSON="$launch_env_json" \
      TEST_RUNNER_HELP_SHOT_LANGUAGE="$LANGUAGE" \
      TEST_RUNNER_HELP_SHOT_HOST_BUNDLE_ID="$HOST_BUNDLE_ID" \
      TEST_RUNNER_HELP_CLIP_SIGNAL_DIR="$signal_dir" \
      TEST_RUNNER_HELP_CLIP_RECORD_SECONDS="$seconds" \
      xcodebuild -project "$PROJECT_PATH" -scheme "$STILL_SCHEME" \
      -destination "platform=iOS Simulator,id=$DEVICE_ID" \
      ${derived_args[@]+"${derived_args[@]}"} \
      -skipPackagePluginValidation -skipMacroValidation \
      -collect-test-diagnostics never \
      -only-testing:"$UITEST_TARGET/$UITEST_CLASS/$CLIP_UITEST_METHOD" \
      test-without-building >"$OUTPUT_DIR/.clip-$step.log" 2>&1 &
  local xcode_pid=$!

  # XCTest startup can take longer than the per-step marker timeout on a cold
  # simulator. Prior Help28 step-02 runs wrote this exact ready path 65s and 81s
  # after launch; allow 120s for the app-ready handshake while keeping a bound.
  local waits=0
  local ready_wait_limit=600
  while [[ ! -f "$ready_signal" ]] && kill -0 "$xcode_pid" 2>/dev/null; do
    sleep 0.2
    waits=$((waits + 1))
    (( waits < ready_wait_limit )) || break
  done
  if [[ ! -f "$ready_signal" ]]; then
    wait "$xcode_pid"
    local early_xcode_status=$?
    taption_build_lock_release
    set -e
    echo "    clip: FAILED (app-ready handshake missing; xcode=$early_xcode_status)"
    tail -20 "$OUTPUT_DIR/.clip-$step.log" 2>/dev/null | sed 's/^/      /'
    return 1
  fi

  xcrun simctl io "$DEVICE_ID" recordVideo --force "$recorded_mp4" \
      >"$OUTPUT_DIR/.recorder-$step.log" 2>&1 &
  local recorder=$!
  sleep 0.5
  touch "$recording_signal"

  waits=0
  local max_waits=$(((seconds + 30) * 5))
  while [[ ! -f "$done_signal" ]] && kill -0 "$xcode_pid" 2>/dev/null; do
    sleep 0.2
    waits=$((waits + 1))
    (( waits < max_waits )) || break
  done
  sleep 0.5
  kill -INT "$recorder" 2>/dev/null
  wait "$recorder"
  local recorder_status=$?
  wait "$xcode_pid"
  local clip_xcode_status=$?
  taption_build_lock_release
  set -e

  if [[ ! -f "$done_signal" || "$clip_xcode_status" != "0" || "$recorder_status" != "0" ]]; then
    echo "    clip: FAILED (done=$([[ -f "$done_signal" ]] && echo yes || echo no), xcode=$clip_xcode_status, recorder=$recorder_status)"
    tail -20 "$OUTPUT_DIR/.clip-$step.log" 2>/dev/null | sed 's/^/      /'
    tail -20 "$OUTPUT_DIR/.recorder-$step.log" 2>/dev/null | sed 's/^/      /'
    return 1
  fi

  if [[ ! -s "$recorded_mp4" ]]; then
    echo "    clip: FAILED (no output)"
    return 1
  fi
  if ! ffprobe -v error -select_streams v:0 -show_entries stream=width,height \
      -of csv=p=0 "$recorded_mp4" | grep -Eq '^[1-9][0-9]*,[1-9][0-9]*,?$'; then
    echo "    clip: FAILED (invalid video stream)"
    return 1
  fi
  mv -f "$recorded_mp4" "$mp4"
  echo "    clip: $mp4"
  echo "$step" >> "$OUTPUT_DIR/.captured"
}

help_capture_status=0
while IFS= read -r step; do
  [[ -n "$step" ]] || continue
  if capture_step "$step"; then
    continue
  fi

  echo "    retrying once after the failed capture"
  for kind in still clip recorder; do
    log="$OUTPUT_DIR/.$kind-$step.log"
    [[ -f "$log" ]] && cp -p "$log" "$OUTPUT_DIR/.$kind-$step.attempt-1.log"
  done
  capture_step "$step" || help_capture_status=1
done <<< "$STEPS"

exit "$help_capture_status"
