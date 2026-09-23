#!/usr/bin/env bash
set -euo pipefail

# Mac-side Help-screenshot CAPTURE HOST (DEX-176).
#
# The app-side runner (KPD-179, HelpScreenshotScenarioRunner.swift) drives the
# real editor into each Help slide's exact state when launched with
# `TAPTION_HELP_SHOT=<imageName>`, then publishes an accessibility marker
# `help.shot.ready.<imageName>` (crop region in the marker's accessibility value)
# plus a `help_screenshot_scenario_ready` automation row. `simctl io screenshot`
# grabs pixels but cannot QUERY that marker, so a fixed sleep would risk
# capturing a stale / wrong screen and violate the exact-state contract.
#
# This thin driver runs the HelpScreenshotCaptureUITests XCUITest (which waits on
# the real marker, reads the crop region, crops, and FAILS CLOSED on a bad frame)
# once per `imageName`. It resolves each scenario's launch environment and the
# 28-immediate / follow-up split from the device-free registry mirror
# (Scripts/lib/help_screenshot_registry.py — a mirror of the Swift registry).
#
# Staging-first: PNGs land in a STAGING output dir (never written into
# Assets.xcassets directly). Dex visually inspects each shot, then copies the
# ready-to-move `.imageset` folder into the asset catalog.
#
# Usage:
#   Scripts/capture_help_screenshots.sh --image <imageName>
#   Scripts/capture_help_screenshots.sh --all-immediate
#   Scripts/capture_help_screenshots.sh --all-immediate --print-commands
#
# Selection (exactly one):
#   --image <name>    capture a single scenario (any reachability; a follow-up
#                     scenario captures its base surface and is flagged).
#   --all-immediate   capture every launch-reproducible scenario; SKIP the
#                     follow-up-seam scenarios (logged "follow-up seam pending").
#
# Options:
#   --output-dir <p>    staging dir (default ios/Reports/HelpScreenshots/staging;
#                       also honored via HELP_SHOT_OUTPUT_DIR)
#   --video-path <p>    owner-free fixture video (20-60s, with audio); required
#                       for any scenario that preloads the media fixture. Also
#                       via HELP_SHOT_VIDEO_PATH.
#   --srt-path <p>      owner-free fixture SRT (4-8 cues). Also HELP_SHOT_SRT_PATH.
#   --device <id>       target device (else DEVICE_ID env, else placeholder in
#                       --print-commands / auto-detect for a real run).
#   --marker-timeout <s>  marker waitForExistence timeout seconds (default 30).
#   --print-commands    resolve the plan and print the per-image command contract
#                       as JSON, then exit — no device, Xcode, or filesystem work.
#   -h | --help         this help
#
# Exit codes: 0 ok; 1 a capture failed; 2 usage/selection error; 3 device locked.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
REGISTRY_PY="$ROOT_DIR/Scripts/lib/help_screenshot_registry.py"

SCHEME="${SCHEME:-Taption}"
CONFIGURATION="${CONFIGURATION:-Debug}"
UITEST_TARGET="${UITEST_TARGET:-TaptionUITests}"
UITEST_CLASS="${UITEST_CLASS:-HelpScreenshotCaptureUITests}"
UITEST_METHOD="${UITEST_METHOD:-testCaptureRequestedHelpScreenshot}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/HelpScreenshotXCUITestDerivedData}"
OUTPUT_DIR="${HELP_SHOT_OUTPUT_DIR:-$ROOT_DIR/Reports/HelpScreenshots/staging}"
VIDEO_PATH="${HELP_SHOT_VIDEO_PATH:-}"
SRT_PATH="${HELP_SHOT_SRT_PATH:-}"
MARKER_TIMEOUT="${HELP_SHOT_MARKER_TIMEOUT:-30}"
DEVICE_ID="${DEVICE_ID:-}"
PRINT_COMMANDS=0
SELECT=""
IMAGE_NAME=""

usage() { sed -n '3,54p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

set_select() {
  if [[ -n "$SELECT" ]]; then
    echo "choose exactly one of --image / --all-immediate" >&2
    exit 2
  fi
  SELECT="$1"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --image)
      set_select image
      IMAGE_NAME="${2:-}"
      [[ -z "$IMAGE_NAME" ]] && { echo "--image requires a value" >&2; exit 2; }
      shift 2 ;;
    --all-immediate) set_select all_immediate; shift ;;
    --output-dir) OUTPUT_DIR="${2:-}"; [[ -z "$OUTPUT_DIR" ]] && { echo "--output-dir requires a value" >&2; exit 2; }; shift 2 ;;
    --video-path) VIDEO_PATH="${2:-}"; [[ -z "$VIDEO_PATH" ]] && { echo "--video-path requires a value" >&2; exit 2; }; shift 2 ;;
    --srt-path) SRT_PATH="${2:-}"; [[ -z "$SRT_PATH" ]] && { echo "--srt-path requires a value" >&2; exit 2; }; shift 2 ;;
    --device) DEVICE_ID="${2:-}"; [[ -z "$DEVICE_ID" ]] && { echo "--device requires a value" >&2; exit 2; }; shift 2 ;;
    --marker-timeout) MARKER_TIMEOUT="${2:-}"; [[ -z "$MARKER_TIMEOUT" ]] && { echo "--marker-timeout requires a value" >&2; exit 2; }; shift 2 ;;
    --print-commands) PRINT_COMMANDS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ "$OUTPUT_DIR" != /* ]]; then
  OUTPUT_DIR="$(pwd -P)/$OUTPUT_DIR"
fi

if [[ -z "$SELECT" ]]; then
  echo "choose exactly one of --image / --all-immediate" >&2
  exit 2
fi

# Resolve the selected image names (immediate set from the registry mirror).
SELECTED_IMAGES=()
SKIPPED_IMAGES=()
if [[ "$SELECT" == "image" ]]; then
  if ! python3 "$REGISTRY_PY" marker "$IMAGE_NAME" >/dev/null 2>&1; then
    echo "unknown image_name: $IMAGE_NAME" >&2
    exit 2
  fi
  SELECTED_IMAGES=("$IMAGE_NAME")
else
  while IFS= read -r line; do [[ -n "$line" ]] && SELECTED_IMAGES+=("$line"); done \
    < <(python3 "$REGISTRY_PY" list-immediate)
  while IFS= read -r line; do [[ -n "$line" ]] && SKIPPED_IMAGES+=("$line"); done \
    < <(python3 "$REGISTRY_PY" list-followup)
fi

# Honest 28/8 split: always log which follow-up-seam scenarios are skipped. In
# --print-commands mode this goes to stderr so stdout stays pure JSON (the JSON
# also carries skipped_images); in a real run it is the human summary on stdout.
log_skips() {
  local stream="$1"
  [[ "${#SKIPPED_IMAGES[@]}" -eq 0 ]] && return 0
  {
    echo "--- follow-up seam pending (skipped, not placeholdered): ${#SKIPPED_IMAGES[@]} ---"
    for img in "${SKIPPED_IMAGES[@]}"; do
      echo "skip image=$img reason=follow_up_seam_pending"
    done
  } >&"$stream"
}
if [[ "$PRINT_COMMANDS" == "1" ]]; then
  log_skips 2
else
  log_skips 1
fi

test_filter_for() { echo "$UITEST_TARGET/$UITEST_CLASS/$UITEST_METHOD"; }

# --- Dry-run: print the per-image command contract as JSON. -------------------
if [[ "$PRINT_COMMANDS" == "1" ]]; then
  DEVICE_ID="${DEVICE_ID:-<device-id>}"
  IMAGES_NL=""
  for img in "${SELECTED_IMAGES[@]:-}"; do [[ -n "$img" ]] && IMAGES_NL+="$img"$'\n'; done
  SKIPPED_NL=""
  for img in "${SKIPPED_IMAGES[@]:-}"; do [[ -n "$img" ]] && SKIPPED_NL+="$img"$'\n'; done
  PC_DEVICE_ID="$DEVICE_ID" \
  PC_PROJECT_PATH="$PROJECT_PATH" \
  PC_SCHEME="$SCHEME" \
  PC_CONFIGURATION="$CONFIGURATION" \
  PC_DERIVED_DATA_PATH="$DERIVED_DATA_PATH" \
  PC_OUTPUT_DIR="$OUTPUT_DIR" \
  PC_VIDEO_PATH="$VIDEO_PATH" \
  PC_SRT_PATH="$SRT_PATH" \
  PC_MARKER_TIMEOUT="$MARKER_TIMEOUT" \
  PC_TEST_FILTER="$(test_filter_for)" \
  PC_SELECT="$SELECT" \
  PC_IMAGES="$IMAGES_NL" \
  PC_SKIPPED="$SKIPPED_NL" \
  PC_REGISTRY_PY="$REGISTRY_PY" \
  python3 <<'PY'
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.environ["PC_REGISTRY_PY"]))
import help_screenshot_registry as reg

device = os.environ["PC_DEVICE_ID"]
project = os.environ["PC_PROJECT_PATH"]
scheme = os.environ["PC_SCHEME"]
configuration = os.environ["PC_CONFIGURATION"]
derived = os.environ["PC_DERIVED_DATA_PATH"]
output_dir = os.environ["PC_OUTPUT_DIR"]
video_path = os.environ["PC_VIDEO_PATH"]
srt_path = os.environ["PC_SRT_PATH"]
marker_timeout = os.environ["PC_MARKER_TIMEOUT"]
test_filter = os.environ["PC_TEST_FILTER"]
select = os.environ["PC_SELECT"]
images = [i for i in os.environ["PC_IMAGES"].splitlines() if i]
skipped = [i for i in os.environ["PC_SKIPPED"].splitlines() if i]


def xcodebuild_test_argv(image):
    return [
        "xcrun", "xcodebuild",
        "-project", project,
        "-scheme", scheme,
        "-configuration", configuration,
        "-destination", f"platform=iOS,id={device}",
        "-derivedDataPath", derived,
        "-parallel-testing-enabled", "NO",
        f"-only-testing:{test_filter}",
        "test",
    ]


captures = []
missing_fixture = []
for image in images:
    env = reg.resolved_launch_env(image, video_path, srt_path)
    needs_fixture = reg.needs_fixture(image)
    if needs_fixture and not (video_path and srt_path):
        missing_fixture.append(image)
    captures.append({
        "image_name": image,
        "marker_id": reg.marker_id(image),
        "crop_region": reg.scenario(image)["crop_region"],
        "reachability": reg.scenario(image)["reachability"],
        "needs_fixture": needs_fixture,
        "launch_environment": env,
        # `test_environment` documents the logical driver contract (the keys the
        # XCUITest reads via ProcessInfo). `runner_environment` is how they are
        # actually handed to `xcodebuild test`: each is prefixed `TEST_RUNNER_`
        # so xcodebuild forwards it into the test RUNNER process (a bare export
        # would never reach the runner). HELP_SHOT_REQUESTED is the always-set
        # sentinel that turns a missing image into a hard failure, not a skip.
        "test_environment": {
            "HELP_SHOT_REQUESTED": "1",
            "HELP_SHOT_IMAGE": image,
            "HELP_SHOT_MARKER_ID": reg.marker_id(image),
            "HELP_SHOT_OUTPUT_DIR": output_dir,
            "HELP_SHOT_MARKER_TIMEOUT": marker_timeout,
            "HELP_SHOT_LAUNCH_ENV_JSON": json.dumps(env, sort_keys=True),
        },
        "runner_environment": {
            "TEST_RUNNER_HELP_SHOT_REQUESTED": "1",
            "TEST_RUNNER_HELP_SHOT_IMAGE": image,
            "TEST_RUNNER_HELP_SHOT_MARKER_ID": reg.marker_id(image),
            "TEST_RUNNER_HELP_SHOT_OUTPUT_DIR": output_dir,
            "TEST_RUNNER_HELP_SHOT_MARKER_TIMEOUT": marker_timeout,
            "TEST_RUNNER_HELP_SHOT_LAUNCH_ENV_JSON": json.dumps(env, sort_keys=True),
        },
        "xcodebuild_test_argv": xcodebuild_test_argv(image),
    })

plan = {
    "select": select,
    "device_id": device,
    "scheme": scheme,
    "configuration": configuration,
    "test_filter": test_filter,
    "output_dir": output_dir,
    "video_path": video_path,
    "srt_path": srt_path,
    "marker_timeout": marker_timeout,
    "image_count": len(images),
    "skipped_count": len(skipped),
    "images": images,
    "skipped_images": skipped,
    "missing_fixture_images": missing_fixture,
    "captures": captures,
}
print(json.dumps(plan, indent=2, sort_keys=True))
PY
  exit 0
fi

# --- Real device work. --------------------------------------------------------
if [[ -z "$DEVICE_ID" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with --device <id> or DEVICE_ID=<id> Scripts/capture_help_screenshots.sh" >&2
  exit 2
fi

# Fixture media is required for any preload scenario; refuse to launch a
# fixture scenario without it rather than capture an empty editor.
for img in "${SELECTED_IMAGES[@]}"; do
  if python3 "$REGISTRY_PY" env "$img" >/dev/null 2>&1 \
     && python3 -c "import sys,os; sys.path.insert(0, os.path.dirname('$REGISTRY_PY')); import help_screenshot_registry as r; sys.exit(0 if r.needs_fixture('$img') else 1)"; then
    if [[ -z "$VIDEO_PATH" || -z "$SRT_PATH" ]]; then
      echo "image=$img needs a media fixture; pass --video-path and --srt-path (owner-free 20-60s clip + SRT)" >&2
      exit 2
    fi
  fi
done

mkdir -p "$OUTPUT_DIR"
# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh" 2>/dev/null || true
# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/build_lock.sh"

TEST_FILTER="$(test_filter_for)"
attempted=0
failed=0
for img in "${SELECTED_IMAGES[@]}"; do
  attempted=$((attempted + 1))
  env_json="$(python3 "$REGISTRY_PY" env "$img" --video-path "$VIDEO_PATH" --srt-path "$SRT_PATH")"
  marker="$(python3 "$REGISTRY_PY" marker "$img")"
  crop="$(python3 "$REGISTRY_PY" crop-region "$img")"
  log_path="$OUTPUT_DIR/$img.xcodebuild.log"
  result_bundle="$OUTPUT_DIR/$img.xcresult"
  rm -rf "$result_bundle"

  # `xcodebuild test` only forwards env vars into the XCUITest RUNNER process
  # when they carry the `TEST_RUNNER_` prefix (xcodebuild strips the prefix and
  # injects the rest into the runner's environment). A plain `export FOO=...` is
  # visible to xcodebuild itself but NEVER reaches the test process, so the old
  # bare exports left HELP_SHOT_IMAGE absent inside the runner and the test
  # skipped. Prefix every driver var so it actually lands in the runner.
  #
  # HELP_SHOT_REQUESTED is a sentinel the driver ALWAYS sets: it tells the test
  # it was explicitly invoked as part of a capture run, so a missing/blank
  # HELP_SHOT_IMAGE is a hard failure rather than a benign skip.
  export TEST_RUNNER_HELP_SHOT_REQUESTED="1"
  export TEST_RUNNER_HELP_SHOT_IMAGE="$img"
  export TEST_RUNNER_HELP_SHOT_MARKER_ID="$marker"
  export TEST_RUNNER_HELP_SHOT_OUTPUT_DIR="$OUTPUT_DIR"
  export TEST_RUNNER_HELP_SHOT_MARKER_TIMEOUT="$MARKER_TIMEOUT"
  export TEST_RUNNER_HELP_SHOT_LAUNCH_ENV_JSON="$env_json"

  taption_build_lock_acquire || exit 1
  set +e
  xcrun xcodebuild \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "platform=iOS,id=$DEVICE_ID" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    -parallel-testing-enabled NO \
    -collect-test-diagnostics never \
    -resultBundlePath "$result_bundle" \
    "-only-testing:$TEST_FILTER" \
    test >"$log_path" 2>&1
  help_exit_code=$?
  set -e
  taption_build_lock_release

  png_path="$OUTPUT_DIR/$img.png"
  if [[ "$help_exit_code" == "0" && -f "$png_path" ]]; then
    echo "image=$img marker=$marker crop=$crop status=ok png=$png_path"
  else
    failed=$((failed + 1))
    reason="capture_failed"
    [[ ! -f "$png_path" ]] && reason="no_png_fail_closed"
    echo "image=$img marker=$marker crop=$crop status=fail reason=$reason log=$log_path"
  fi
done

echo "--- summary ---"
echo "attempted=$attempted failed=$failed skipped=${#SKIPPED_IMAGES[@]} output_dir=$OUTPUT_DIR"
[[ "$failed" -eq 0 ]]
