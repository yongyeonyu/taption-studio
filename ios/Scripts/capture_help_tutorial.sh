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
DEVICE_ID="${DEVICE_ID:-}"
VIDEO_PATH="${HELP_TUTORIAL_VIDEO_PATH:-}"
SRT_PATH="${HELP_TUTORIAL_SRT_PATH:-}"
SETTLE="${SETTLE:-4}"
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

  if ! env "${env_args[@]}" TAPTION_HELP_SHOT="$step" \
      xcodebuild -project "$PROJECT_PATH" -scheme "$SCHEME" \
      -destination "platform=iOS Simulator,id=$DEVICE_ID" \
      -skipPackagePluginValidation -skipMacroValidation \
      -only-testing:"$UITEST_TARGET/$UITEST_CLASS/$UITEST_METHOD" \
      test-without-building >/dev/null 2>&1; then
    echo "    still: FAILED (marker not reached) — step left uncaptured"
    return 1
  fi

  # 2. Timed clip of the same forced state.
  local seconds
  seconds="$("$PY" "$REGISTRY_PY" record-seconds "$step")"
  local mp4="$OUTPUT_DIR/$step.mp4"
  rm -f "$mp4"
  xcrun simctl io "$DEVICE_ID" recordVideo --force "$mp4" &
  local recorder=$!
  env "${env_args[@]}" xcrun simctl launch --terminate-running-process \
      "$DEVICE_ID" "$BUNDLE_ID" >/dev/null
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
