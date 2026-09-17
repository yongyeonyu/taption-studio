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
# Both land in a STAGING directory first. Nothing is written into
# Assets.xcassets or into HelpTutorialClips.bundle automatically: the clips and
# stills are reviewed, then promoted.
#
# Honest limitation: the still is marker-gated, but a shell cannot query the
# accessibility marker, so the clip is a TIMED capture of the same forced
# launch. That is why it is staged for review and never auto-promoted.
#
# Usage:
#   Scripts/capture_help_tutorial.sh --step <stepID>
#   Scripts/capture_help_tutorial.sh --all-immediate
#   Scripts/capture_help_tutorial.sh --all-immediate --print-commands
#
# Selection (exactly one):
#   --step <id>        capture one step (any reachability; follow-ups are flagged).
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
#                      `TAPTION_XCUI_EDITOR_HOST=1`. The CLIP always uses
#                      $BUNDLE_ID (the real app).
#   --still-scheme <s> scheme used to build/run the still XCUITest. Defaults to
#                      `TaptionPhysicalUITests`, the scheme that builds the
#                      `Taption Tests` host.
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
SETTLE="${SETTLE:-4}"
MARKER_TIMEOUT="${MARKER_TIMEOUT:-30}"
PRINT_ONLY=0
SELECTION=""

usage() { sed -n '2,40p' "${BASH_SOURCE[0]}"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --step) SELECTION="$2"; shift 2 ;;
    --all-immediate) SELECTION="__all__"; shift ;;
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    --device) DEVICE_ID="$2"; shift 2 ;;
    --video-path) VIDEO_PATH="$2"; shift 2 ;;
    --srt-path) SRT_PATH="$2"; shift 2 ;;
    --settle) SETTLE="$2"; shift 2 ;;
    --host-bundle-id) HOST_BUNDLE_ID="$2"; shift 2 ;;
    --still-scheme) STILL_SCHEME="$2"; shift 2 ;;
    --print-commands) PRINT_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$SELECTION" ]] || { echo "select --step <id> or --all-immediate" >&2; exit 2; }
PY="${PYTHON:-python3}"

if [[ "$SELECTION" == "__all__" ]]; then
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
  local env_args=()
  while IFS= read -r line; do
    env_args+=("$line")
  done < <("$PY" "$REGISTRY_PY" env "$step" \
      --video-path "$VIDEO_PATH" --srt-path "$SRT_PATH" --format shell)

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

  if ! env \
      TEST_RUNNER_HELP_SHOT_REQUESTED=1 \
      TEST_RUNNER_HELP_SHOT_IMAGE="$step" \
      TEST_RUNNER_HELP_SHOT_MARKER_ID="help.shot.ready.$step" \
      TEST_RUNNER_HELP_SHOT_OUTPUT_DIR="$OUTPUT_DIR" \
      TEST_RUNNER_HELP_SHOT_MARKER_TIMEOUT="$MARKER_TIMEOUT" \
      TEST_RUNNER_HELP_SHOT_LAUNCH_ENV_JSON="$launch_env_json" \
      TEST_RUNNER_HELP_SHOT_HOST_BUNDLE_ID="$HOST_BUNDLE_ID" \
      xcodebuild -project "$PROJECT_PATH" -scheme "$STILL_SCHEME" \
      -destination "platform=iOS Simulator,id=$DEVICE_ID" \
      ${derived_args[@]+"${derived_args[@]}"} \
      -skipPackagePluginValidation -skipMacroValidation \
      -only-testing:"$UITEST_TARGET/$UITEST_CLASS/$UITEST_METHOD" \
      test-without-building >"$OUTPUT_DIR/.still-$step.log" 2>&1; then
    echo "    still: FAILED (marker not reached) — step left uncaptured"
    echo "    xcodebuild log: $OUTPUT_DIR/.still-$step.log (last 20 lines)"
    tail -20 "$OUTPUT_DIR/.still-$step.log" 2>/dev/null | sed 's/^/      /'
    return 1
  fi

  # 2. Timed clip of the same forced state.
  # The still phase launches the test host (Taption Tests.app) because the
  # force-state seams live there. The clip phase must use the same host or
  # the forced state (TAPTION_HELP_SHOT + AISS_FORCE_*) is never applied
  # and the recording captures the wrong screen (or hangs because nothing
  # drives the app into a deterministic state).
  local seconds
  seconds="$("$PY" "$REGISTRY_PY" record-seconds "$step")"
  local mp4="$OUTPUT_DIR/$step.mp4"
  rm -f "$mp4"
  xcrun simctl io "$DEVICE_ID" recordVideo --force "$mp4" &
  local recorder=$!
  env ${env_args[@]+"${env_args[@]}"} xcrun simctl launch --terminate-running-process \
      "$DEVICE_ID" "$HOST_BUNDLE_ID" >/dev/null
  sleep "$seconds"
  kill -INT "$recorder" 2>/dev/null || true
  wait "$recorder" 2>/dev/null || true

  if [[ ! -s "$mp4" ]]; then
    echo "    clip: FAILED (no output)"
    return 1
  fi
  echo "    clip: $mp4"
  echo "$step" >> "$OUTPUT_DIR/.captured"
}

status=0
echo "$STEPS" | while read -r step; do
  [[ -n "$step" ]] || continue
  capture_step "$step" || status=1
done

exit $status
