#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# The beta plans call BetaDeviceTestRunner, which is compiled only into the
# `Taption Tests` host (`#if TAPTION_TESTS_APP`). The installed product and the
# launched bundle must therefore be the tests host, not the shipping app.
# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/ui_test_host.sh"

safe_remove_paths() {
  python3 - "$@" <<'PY'
from pathlib import Path
import shutil
import sys

for value in sys.argv[1:]:
    path = Path(value)
    if path.is_symlink() or path.is_file():
        path.unlink(missing_ok=True)
    elif path.is_dir():
        shutil.rmtree(path)
PY
}

safe_clear_directory() {
  python3 - "$1" <<'PY'
from pathlib import Path
import shutil
import sys

directory = Path(sys.argv[1])
if directory.is_dir():
    for child in directory.iterdir():
        if child.is_symlink() or child.is_file():
            child.unlink(missing_ok=True)
        elif child.is_dir():
            shutil.rmtree(child)
PY
}
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="${SCHEME:-$UI_TEST_HOST_SCHEME}"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-$UI_TEST_HOST_BUNDLE_ID}"
TEST_PLAN="${TEST_PLAN:-nle_playback}"
WHISPER_MODEL_ID="${WHISPER_MODEL_ID:-${TAPTION_BETA_DEVICE_TEST_MODEL_ID:-}}"
STT2_MODEL_ID="${STT2_MODEL_ID:-${TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID:-large_v3_turbo_stt2}}"
EXPECTED_CODEC="${EXPECTED_CODEC:-${TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC:-}}"
EXPORT_MODE="${EXPORT_MODE:-${TAPTION_BETA_DEVICE_TEST_EXPORT_MODE:-burned}}"
EXPORT_AUDIO_MODE="${EXPORT_AUDIO_MODE:-${TAPTION_BETA_DEVICE_TEST_EXPORT_AUDIO_MODE:-passthrough}}"
FORCE_HARDWARE_UNAVAILABLE="${FORCE_HARDWARE_UNAVAILABLE:-${TAPTION_BETA_DEVICE_TEST_FORCE_HARDWARE_UNAVAILABLE:-0}}"
USE_CURRENT_IPAD_VIDEO="${USE_CURRENT_IPAD_VIDEO:-${TAPTION_BETA_DEVICE_TEST_USE_CURRENT_VIDEO:-0}}"
MEDIA_PATH="${MEDIA_PATH:-/tmp/taption-heydealer-first180s.mp4}"
if [[ "$USE_CURRENT_IPAD_VIDEO" == "1" && "${MEDIA_PATH:-}" == "/tmp/taption-heydealer-first180s.mp4" ]]; then
  MEDIA_PATH=""
fi
MEDIA_FILENAME="${MEDIA_FILENAME:-$(basename "$MEDIA_PATH")}"
if [[ "$USE_CURRENT_IPAD_VIDEO" == "1" && -z "$MEDIA_FILENAME" ]]; then
  MEDIA_FILENAME="current-ipad-video.mp4"
fi
SUBTITLE_PATH="${SUBTITLE_PATH:-}"
SUBTITLE_FILENAME="${SUBTITLE_FILENAME:-${MEDIA_FILENAME%.*}.srt}"
PROJECT_ASSETS_PATH="${PROJECT_ASSETS_PATH:-}"
STAGE_PROJECT_ASSETS="${STAGE_PROJECT_ASSETS:-0}"
# Passing an explicit subtitle fixture is itself a request to stage it. The old
# default silently ignored SUBTITLE_PATH unless callers also knew to repeat the
# intent through STAGE_PAIRED_SUBTITLE=1, which made real-device media-pair
# validation fall back to synthetic subtitles.
if [[ -n "$SUBTITLE_PATH" ]]; then
  STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-1}"
else
  STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-0}"
fi
STAGE_DENSE_SUBTITLE="${STAGE_DENSE_SUBTITLE:-0}"
DENSE_SUBTITLE_COUNT="${DENSE_SUBTITLE_COUNT:-48}"
PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test.jsonl}"
DURATION_SECONDS="${DURATION_SECONDS:-180}"
PLAYBACK_SECONDS="${PLAYBACK_SECONDS:-16}"
START_DELAY_SECONDS="${START_DELAY_SECONDS:-4}"
STT_PREWARM_DELAY_SECONDS="${STT_PREWARM_DELAY_SECONDS:-${TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS:-0}}"
FORCE_MAGNET_SNAPPING="${FORCE_MAGNET_SNAPPING:-${MAGNET_SNAPPING_ENABLED:-}}"
TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE="${TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE:-${TAPTION_BETA_DEVICE_TEST_TEXT_VISIBLE_ZOOM_SCALE:-}}"
REQUIRED_MEDIA_FILENAME_PREFIX="${REQUIRED_MEDIA_FILENAME_PREFIX:-${TAPTION_BETA_DEVICE_TEST_REQUIRED_MEDIA_FILENAME_PREFIX:-}}"
REQUIRED_INTERFACE_ORIENTATION="${REQUIRED_INTERFACE_ORIENTATION:-${TAPTION_BETA_DEVICE_TEST_REQUIRED_INTERFACE_ORIENTATION:-}}"
STT_PLAYBACK_DURING_RECOGNITION="${STT_PLAYBACK_DURING_RECOGNITION:-${TAPTION_BETA_DEVICE_TEST_STT_PLAYBACK_DURING_RECOGNITION:-0}}"
STT2_MODE="${STT2_MODE:-${TAPTION_BETA_DEVICE_TEST_STT2_MODE:-}}"
SPEAKER_DIARIZATION_ENGINE="${SPEAKER_DIARIZATION_ENGINE:-${TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE:-}}"
REQUIRE_SPEAKER_GROUND_TRUTH="${REQUIRE_SPEAKER_GROUND_TRUTH:-${TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH:-0}}"
FORCE_SOFTWARE_KEYBOARD_ORIENTATION="${AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION:-0}"
FORCE_NLE_MULTICLIP_FIXTURE="${AISS_FORCE_NLE_MULTICLIP_FIXTURE:-0}"
FORCE_VIDEO_ANALYSIS_POPUP="${AISS_FORCE_VIDEO_ANALYSIS_POPUP:-0}"
KEYBOARD_LIFECYCLE_TRACE="${TAPTION_KEYBOARD_LIFECYCLE_TRACE:-0}"
if [[ "$REQUIRED_INTERFACE_ORIENTATION" == "portrait" ]]; then
  FORCE_SOFTWARE_KEYBOARD_ORIENTATION=1
fi
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/BetaDeviceTestDerivedData}"
SOURCE_PACKAGES_PATH="$DERIVED_DATA_PATH/SourcePackages"

# Restricted-host build overrides. Both default to OFF: a normal host resolves
# packages over the network and lets the compiler sandbox its macro plugin
# server, and neither should be weakened just because this harness exists.
#
#   TAPTION_SWIFTPM_CACHE_DIR=<dir>  reuse an already-populated SourcePackages
#                                    tree instead of cloning 18 packages (a host
#                                    with no outbound network otherwise fails as
#                                    "Could not resolve package dependencies")
#   TAPTION_DISABLE_NESTED_SANDBOX=1 the compiler runs macro expansion inside
#                                    sandbox-exec, and Xcode's User Script
#                                    Sandboxing wraps script phases in it too.
#                                    When the OUTER environment already denies
#                                    sandbox_apply, both die with
#                                    "sandbox-exec: sandbox_apply: Operation not
#                                    permitted", which surfaces as the
#                                    misleading "external macro implementation
#                                    type 'SwiftMacros.TaskLocalMacro' could not
#                                    be found ... produced malformed response".
XCODEBUILD_OVERRIDE_ARGS=()
if [[ -n "${TAPTION_SWIFTPM_CACHE_DIR:-}" ]]; then
  XCODEBUILD_OVERRIDE_ARGS+=(-clonedSourcePackagesDirPath "$TAPTION_SWIFTPM_CACHE_DIR")
fi
if [[ "${TAPTION_DISABLE_NESTED_SANDBOX:-}" == "1" ]]; then
  XCODEBUILD_OVERRIDE_ARGS+=("OTHER_SWIFT_FLAGS=\$(inherited) -disable-sandbox")
  XCODEBUILD_OVERRIDE_ARGS+=("ENABLE_USER_SCRIPT_SANDBOXING=NO")
fi
PACKAGE_RESOLVE_LOG_PATH="$REPORT_DIR/device-package-resolve.log"
BUILD_LOG_PATH="$REPORT_DIR/device-build.log"
BUILD_SETTINGS_LOG_PATH="$REPORT_DIR/device-build-settings.log"
INSTALL_LOG_PATH="$REPORT_DIR/device-install.log"
LAUNCH_LOG_PATH="$REPORT_DIR/device-launch.log"
LAUNCH_JSON_PATH="$REPORT_DIR/device-launch.json"
CONSOLE_CAPTURE="${CONSOLE_CAPTURE:-1}"
# Fixed filename so a handoff cycle can copy it without discovering it
# (VALIDATION.md "Console / runtime-warning capture"): the app-container
# JSONL proof log never carries SwiftUI runtime warnings such as
# "Modifying state during view update" because nothing in the app process
# intercepts them. This is the only capture of the actual device
# console/os_log stream for the exact interaction window.
CONSOLE_LOG_PATH="$REPORT_DIR/console-stream.log"
CONSOLE_LAUNCH_JSON_PATH="$REPORT_DIR/device-console-launch.json"
CONSOLE_LAUNCH_LOG_PATH="$REPORT_DIR/device-console-launch.log"
CONSOLE_PID_DISCOVERY_LOG_PATH="$REPORT_DIR/device-console-pid-discovery.log"
TERMINATE_LOG_PATH="$REPORT_DIR/device-terminate.log"
TERMINATE_JSON_PATH="$REPORT_DIR/device-terminate.json"
TERMINATE_STATUS_PATH="$REPORT_DIR/device-terminate-status.txt"
COPY_MEDIA_LOG_PATH="$REPORT_DIR/device-copy-media.log"
COPY_MEDIA_JSON_PATH="$REPORT_DIR/device-copy-media.json"
REMOTE_AUTOMATION_DIR="${REMOTE_AUTOMATION_DIR:-tmp/TaptionTemporaryWorkspace/Diagnostics/Automation}"
REMOTE_AUTOMATION_LOG_PATH="${REMOTE_AUTOMATION_LOG_PATH:-$REMOTE_AUTOMATION_DIR/latest.jsonl}"
REMOTE_INPUT_LOG_PATH="${REMOTE_INPUT_LOG_PATH:-$REMOTE_AUTOMATION_DIR/input.jsonl}"
REMOTE_TEST_DIR="${REMOTE_TEST_DIR:-Library/Caches/TaptionBetaDeviceTest/$RUN_ID}"
AUTOMATION_LOG_COPY_PATH="$REPORT_DIR/automation-latest.jsonl"
INPUT_LOG_COPY_PATH="$REPORT_DIR/automation-input.jsonl"
PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-150}"
PROOF_POLL_SECONDS="${PROOF_POLL_SECONDS:-3}"
PROOF_LOG_COPY_TIMEOUT_SECONDS="${PROOF_LOG_COPY_TIMEOUT_SECONDS:-12}"
AUTOMATION_LOG_COPY_TIMEOUT_SECONDS="${AUTOMATION_LOG_COPY_TIMEOUT_SECONDS:-60}"
AUTOMATION_LOG_COPY_RETRIES="${AUTOMATION_LOG_COPY_RETRIES:-3}"
AUTOMATION_LOG_STABLE_COPY="${AUTOMATION_LOG_STABLE_COPY:-0}"
AUTOMATION_LOG_STABLE_COPY_DELAY_SECONDS="${AUTOMATION_LOG_STABLE_COPY_DELAY_SECONDS:-1}"
VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-1}"
ANALYZE_BETA_DEVICE_TEST="${ANALYZE_BETA_DEVICE_TEST:-1}"
ANALYZE_NLE_TIMELINE_LOG="${ANALYZE_NLE_TIMELINE_LOG:-0}"
TERMINATE_AFTER_TEST="${TERMINATE_AFTER_TEST:-1}"
SKIP_MEDIA_COPY="${SKIP_MEDIA_COPY:-0}"
SKIP_OUTPUT_COPY="${SKIP_OUTPUT_COPY:-0}"
SKIP_BUILD="${SKIP_BUILD:-0}"
DEBUG_AV_ONLY_CPU_PROBE="${TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE:-0}"
DEBUG_SCRUB_BUS_SKIP_SURFACE="${TAPTION_DEBUG_SCRUB_BUS_SKIP_SURFACE:-none}"
DEBUG_SKIP_INTERMEDIATE_PLAYER_SEEK="${TAPTION_DEBUG_TIMELINE_SKIP_INTERMEDIATE_PLAYER_SEEK:-0}"
# The shipped app default is retained-spine ON. Device proof without an
# explicit A/B override must exercise that public default; callers can still
# force the legacy baseline with AISS_NLE_RENDER_SPINE=0.
NLE_RENDER_SPINE="${AISS_NLE_RENDER_SPINE:-1}"
# Reactive-body reeval bench (analyze_reactive_body_reeval_cost.py) needs the
# instrumentation ENABLED and its flag_state label consistent with the code-path
# flag. The app only emits nle_reactive_body_eval / nle_cache_build rows when
# AISS_NLE_REACTIVE_BODY_TRACE is truthy, and it labels each row from
# AISS_NLE_REACTIVE_BODY_FLAG_STATE (explicit) or AISS_NLE_PERF_OVERHAUL. Derive a
# label consistent with the render-spine flag unless an explicit label is given so
# paired baseline(off)/candidate(on) logs are bucketed correctly, and forward the
# trace toggle so a bench run actually captures rows.
NLE_REACTIVE_BODY_TRACE="${AISS_NLE_REACTIVE_BODY_TRACE:-0}"
if [[ -n "${AISS_NLE_REACTIVE_BODY_FLAG_STATE:-}" ]]; then
  NLE_REACTIVE_BODY_FLAG_STATE="$AISS_NLE_REACTIVE_BODY_FLAG_STATE"
elif [[ "$NLE_RENDER_SPINE" == "1" ]]; then
  NLE_REACTIVE_BODY_FLAG_STATE="on"
else
  NLE_REACTIVE_BODY_FLAG_STATE="off"
fi
NLE_PERF_OVERHAUL="${AISS_NLE_PERF_OVERHAUL:-$NLE_RENDER_SPINE}"
EDITOR_SUBTITLE_VIEWPORT_WINDOWING="${AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING:-1}"
# Dark, launch-frozen NLE LOD/surface flags. TRI-STATE (DEX-105): an UNSET var is
# OMITTED from the device ENV_JSON so the app exercises its own compiled default;
# a set 0/1 is forwarded to force that state. Previously these defaulted to "0" and
# were always forwarded, so an "unspecified" run silently forced every flag OFF and
# could not validate a default-ON promotion. `<name>_PRESENT=1` marks a set var.
for _nle_lod_flag in AISS_NLE_TEXT_FOCUS_LOD AISS_NLE_STATIC_SURFACE_TRANSFORM AISS_NLE_LOW_ZOOM_LOD AISS_NLE_LOW_ZOOM_STABLE_WINDOW AISS_NLE_SEGMENT_SURFACE_LAYER AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH AISS_NLE_HIDE_LOW_ZOOM_BLOCKS AISS_NLE_RETAINED_PLAYHEAD_PROVEN AISS_NLE_RETAINED_CONTENT_PROVEN AISS_NLE_WIDGET_HOST_FENCE; do
  _nle_lod_var="NLE_${_nle_lod_flag#AISS_NLE_}"
  if [[ -n "${!_nle_lod_flag+x}" ]]; then
    printf -v "$_nle_lod_var" '%s' "${!_nle_lod_flag}"
    printf -v "${_nle_lod_var}_PRESENT" '%s' "1"
  else
    printf -v "$_nle_lod_var" '%s' ""
    printf -v "${_nle_lod_var}_PRESENT" '%s' "0"
  fi
done

if [[ "$TEST_PLAN" == "basic_features" && -z "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="--require-media-open-waveform-vad-idle --require-close-indicator-red-dim-visual-contract"
fi
if [[ "$TEST_PLAN" == "stt_installed_small_prewarm" && -z "${BETA_ANALYZER_ARGS:-}" ]]; then
  expected_model_id="${WHISPER_MODEL_ID:-small_multilingual}"
  BETA_ANALYZER_ARGS="--require-whisper-menu-prepare-proof --expected-whisper-menu-prepare-source prewarm_task --require-whisper-menu-prepare-cache-hit --expected-whisper-menu-prepare-model-id $expected_model_id --max-whisper-menu-prepare-wait-sec 0.5 --require-whisper-menu-recognition-progress-visible --require-whisper-menu-prewarm-ui-responsiveness --max-whisper-menu-prewarm-heartbeat-p95-ms 50 --max-whisper-menu-prewarm-heartbeat-max-ms 120 --require-whisper-progressive-live-snapshot --require-whisper-progressive-one-line-clean --require-whisper-progressive-live-editable"
fi
if [[ "$TEST_PLAN" == "stt_large_document_picker_repro" && -z "${BETA_ANALYZER_ARGS:-}" ]]; then
  expected_model_id="${WHISPER_MODEL_ID:-large_multilingual}"
  BETA_ANALYZER_ARGS="--require-whisper-menu-prepare-proof --expected-whisper-menu-prepare-model-id $expected_model_id --require-whisper-menu-recognition-progress-visible --require-whisper-background-lane-priority --expected-whisper-background-task-priority utility_heavy_model --require-whisper-model-version-info --require-whisper-progressive-live-snapshot --require-whisper-progressive-one-line-clean --require-whisper-progressive-live-editable --require-stt-large-post-completion-playback --max-stt-large-playback-start-latency-ms 250 --max-stt-large-playback-heartbeat-p95-ms 50 --max-stt-large-playback-heartbeat-max-ms 120"
fi
if [[ "$TEST_PLAN" == "stt_model_lifecycle_relaunch" && -z "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="--require-whisper-model-lifecycle-post-relaunch"
fi
if [[ "$TEST_PLAN" == "stt_apple_recognition" && -z "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="--require-apple-recognition"
fi
if [[ "$TEST_PLAN" == "stt_whisper_recognition" && -z "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="--require-whisper-recognition"
fi
if [[ "$REQUIRED_INTERFACE_ORIENTATION" == "portrait" && ( "$TEST_PLAN" == "basic_features" || "$TEST_PLAN" == "device_regression" ) ]]; then
  BETA_ANALYZER_ARGS="${BETA_ANALYZER_ARGS:-} --require-portrait-loaded-video-snapshot --require-portrait-media-open-waveform-vad-idle"
fi
if [[ "$REQUIRED_INTERFACE_ORIENTATION" == "portrait" && "$TEST_PLAN" == "real_device_basic_validation" && -z "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="--require-portrait-real-device-keyboard-flow --require-portrait-touch-target-overlap-proof"
fi

if [[ "$STAGE_DENSE_SUBTITLE" == "1" ]]; then
  STAGE_PAIRED_SUBTITLE=1
fi

if [[ "$DEBUG_AV_ONLY_CPU_PROBE" != "0" && "$DEBUG_AV_ONLY_CPU_PROBE" != "1" ]]; then
  echo "TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE must be 0 or 1." >&2
  exit 2
fi
case "$DEBUG_SCRUB_BUS_SKIP_SURFACE" in
  none|subtitle_editor|subtitle_frame_track|video_overlay|playhead|all) ;;
  *)
    echo "TAPTION_DEBUG_SCRUB_BUS_SKIP_SURFACE must be none, subtitle_editor, subtitle_frame_track, video_overlay, playhead, or all." >&2
    exit 2
    ;;
esac
case "$EXPECTED_CODEC" in
  ""|av1|vp8|vp9|hevc|h264) ;;
  *)
    echo "EXPECTED_CODEC must be av1, vp8, vp9, hevc, h264, or empty." >&2
    exit 2
    ;;
esac
case "$EXPORT_MODE" in
  burned|alpha) ;;
  *)
    echo "EXPORT_MODE must be burned or alpha." >&2
    exit 2
    ;;
esac
case "$EXPORT_AUDIO_MODE" in
  passthrough|edited_aac) ;;
  *)
    echo "EXPORT_AUDIO_MODE must be passthrough or edited_aac." >&2
    exit 2
    ;;
esac
if [[ "$FORCE_HARDWARE_UNAVAILABLE" != "0" && "$FORCE_HARDWARE_UNAVAILABLE" != "1" ]]; then
  echo "FORCE_HARDWARE_UNAVAILABLE must be 0 or 1." >&2
  exit 2
fi
if [[ "$EXPORT_MODE" == "alpha" && "$EXPECTED_CODEC" == "h264" ]]; then
  echo "EXPORT_MODE=alpha requires EXPECTED_CODEC=hevc or empty." >&2
  exit 2
fi
if [[ "$EXPORT_MODE" == "alpha" && "$EXPORT_AUDIO_MODE" != "passthrough" ]]; then
  echo "EXPORT_MODE=alpha does not contain audio; use EXPORT_AUDIO_MODE=passthrough." >&2
  exit 2
fi
if [[ "$FORCE_HARDWARE_UNAVAILABLE" == "1" && "$EXPORT_MODE" != "burned" ]]; then
  echo "FORCE_HARDWARE_UNAVAILABLE=1 requires EXPORT_MODE=burned." >&2
  exit 2
fi
case "$SPEAKER_DIARIZATION_ENGINE" in
  ""|on_device_acoustic_window_cluster_v2|fluidaudio_pyannote_community_1) ;;
  *)
    echo "SPEAKER_DIARIZATION_ENGINE must be on_device_acoustic_window_cluster_v2, fluidaudio_pyannote_community_1, or empty." >&2
    exit 2
    ;;
esac
if [[ "$REQUIRE_SPEAKER_GROUND_TRUTH" != "0" && "$REQUIRE_SPEAKER_GROUND_TRUTH" != "1" ]]; then
  echo "REQUIRE_SPEAKER_GROUND_TRUTH must be 0 or 1." >&2
  exit 2
fi
if [[ "$STAGE_PAIRED_SUBTITLE" != "0" && "$STAGE_PAIRED_SUBTITLE" != "1" ]]; then
  echo "STAGE_PAIRED_SUBTITLE must be 0 or 1." >&2
  exit 2
fi
if [[ "$REQUIRE_SPEAKER_GROUND_TRUTH" == "1" && -z "$SPEAKER_DIARIZATION_ENGINE" ]]; then
  echo "REQUIRE_SPEAKER_GROUND_TRUTH=1 requires an explicit SPEAKER_DIARIZATION_ENGINE." >&2
  exit 2
fi
if [[ "$REQUIRE_SPEAKER_GROUND_TRUTH" == "1" && "$STAGE_PAIRED_SUBTITLE" != "1" ]]; then
  echo "REQUIRE_SPEAKER_GROUND_TRUTH=1 requires STAGE_PAIRED_SUBTITLE=1." >&2
  exit 2
fi
if [[ "$NLE_RENDER_SPINE" != "0" && "$NLE_RENDER_SPINE" != "1" ]]; then
  echo "AISS_NLE_RENDER_SPINE must be 0 or 1." >&2
  exit 2
fi
if [[ "$NLE_REACTIVE_BODY_FLAG_STATE" != "on" && "$NLE_REACTIVE_BODY_FLAG_STATE" != "off" ]]; then
  echo "AISS_NLE_REACTIVE_BODY_FLAG_STATE must be on or off." >&2
  exit 2
fi
if [[ "$NLE_REACTIVE_BODY_TRACE" != "0" && "$NLE_REACTIVE_BODY_TRACE" != "1" ]]; then
  echo "AISS_NLE_REACTIVE_BODY_TRACE must be 0 or 1." >&2
  exit 2
fi
if [[ "$EDITOR_SUBTITLE_VIEWPORT_WINDOWING" != "0" && "$EDITOR_SUBTITLE_VIEWPORT_WINDOWING" != "1" ]]; then
  echo "AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING must be 0 or 1." >&2
  exit 2
fi
if [[ "$KEYBOARD_LIFECYCLE_TRACE" != "0" && "$KEYBOARD_LIFECYCLE_TRACE" != "1" ]]; then
  echo "TAPTION_KEYBOARD_LIFECYCLE_TRACE must be 0 or 1." >&2
  exit 2
fi
if [[ "$CONSOLE_CAPTURE" != "0" && "$CONSOLE_CAPTURE" != "1" ]]; then
  echo "CONSOLE_CAPTURE must be 0 or 1." >&2
  exit 2
fi
if [[ "$SKIP_MEDIA_COPY" != "0" && "$SKIP_MEDIA_COPY" != "1" ]]; then
  echo "SKIP_MEDIA_COPY must be 0 or 1." >&2
  exit 2
fi
if [[ "$SKIP_OUTPUT_COPY" != "0" && "$SKIP_OUTPUT_COPY" != "1" ]]; then
  echo "SKIP_OUTPUT_COPY must be 0 or 1." >&2
  exit 2
fi
if [[ "$STAGE_PROJECT_ASSETS" != "0" && "$STAGE_PROJECT_ASSETS" != "1" ]]; then
  echo "STAGE_PROJECT_ASSETS must be 0 or 1." >&2
  exit 2
fi
if [[ "$STAGE_PROJECT_ASSETS" == "1" ]]; then
  if [[ -z "$PROJECT_ASSETS_PATH" || ! -d "$PROJECT_ASSETS_PATH" ]]; then
    echo "PROJECT_ASSETS_PATH must name an existing project assets directory." >&2
    exit 2
  fi
  if [[ "${MEDIA_PATH##*.}" != "fcpxml" ]]; then
    echo "STAGE_PROJECT_ASSETS=1 requires an FCPXML MEDIA_PATH." >&2
    exit 2
  fi
fi
if [[ "$SKIP_BUILD" != "0" && "$SKIP_BUILD" != "1" ]]; then
  echo "SKIP_BUILD must be 0 or 1." >&2
  exit 2
fi
if [[ "$SKIP_MEDIA_COPY" == "1" && "$SKIP_BUILD" != "1" ]]; then
  echo "SKIP_MEDIA_COPY=1 requires SKIP_BUILD=1 so app installation cannot reset the reused data container." >&2
  exit 2
fi
# Validate only PRESENT (explicitly set) LOD flags, and build the JSON fragment
# of just those flags. An omitted flag never appears in ENV_JSON, so the device
# falls back to the app's compiled default (DEX-105 tri-state contract).
NLE_LOD_FLAGS_JSON=""
NLE_LOD_FLAGS_RESOLVED=""
for _nle_lod_flag in AISS_NLE_TEXT_FOCUS_LOD AISS_NLE_STATIC_SURFACE_TRANSFORM AISS_NLE_LOW_ZOOM_LOD AISS_NLE_LOW_ZOOM_STABLE_WINDOW AISS_NLE_SEGMENT_SURFACE_LAYER AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH AISS_NLE_HIDE_LOW_ZOOM_BLOCKS AISS_NLE_RETAINED_PLAYHEAD_PROVEN AISS_NLE_RETAINED_CONTENT_PROVEN AISS_NLE_WIDGET_HOST_FENCE; do
  _nle_lod_var="NLE_${_nle_lod_flag#AISS_NLE_}"
  _nle_lod_present_var="${_nle_lod_var}_PRESENT"
  if [[ "${!_nle_lod_present_var}" != "1" ]]; then
    _nle_lod_resolved="unset"
  else
    _nle_lod_value="${!_nle_lod_var}"
    if [[ "$_nle_lod_value" != "0" && "$_nle_lod_value" != "1" ]]; then
      echo "${_nle_lod_flag} must be 0 or 1." >&2
      exit 2
    fi
    NLE_LOD_FLAGS_JSON+=",\"${_nle_lod_flag}\":\"${_nle_lod_value}\""
    _nle_lod_resolved="$_nle_lod_value"
  fi
  [[ -n "$NLE_LOD_FLAGS_RESOLVED" ]] && NLE_LOD_FLAGS_RESOLVED+=","
  NLE_LOD_FLAGS_RESOLVED+="\"${_nle_lod_flag}\":\"${_nle_lod_resolved}\""
done

# Adaptive-resource-governor overrides (owner: "모든 상황을 테스트"): optional
# passthrough so a device run can force each memory/thermal budget stage
# without real pressure. Unset = omitted from ENV_JSON → the app samples the
# real device signals. The app validates the same vocabulary
# (AdaptiveResourceBudgetPolicy.forced*).
RESOURCE_STAGE_FLAGS_JSON=""
if [[ -n "${AISS_FORCE_RESOURCE_STAGE+x}" ]]; then
  case "${AISS_FORCE_RESOURCE_STAGE}" in
    normal|warning|critical) ;;
    *)
      echo "AISS_FORCE_RESOURCE_STAGE must be normal, warning, or critical." >&2
      exit 2
      ;;
  esac
  RESOURCE_STAGE_FLAGS_JSON+=",\"AISS_FORCE_RESOURCE_STAGE\":\"${AISS_FORCE_RESOURCE_STAGE}\""
fi
if [[ -n "${AISS_FORCE_RESOURCE_THERMAL+x}" ]]; then
  case "${AISS_FORCE_RESOURCE_THERMAL}" in
    nominal|fair|serious|critical) ;;
    *)
      echo "AISS_FORCE_RESOURCE_THERMAL must be nominal, fair, serious, or critical." >&2
      exit 2
      ;;
  esac
  RESOURCE_STAGE_FLAGS_JSON+=",\"AISS_FORCE_RESOURCE_THERMAL\":\"${AISS_FORCE_RESOURCE_THERMAL}\""
fi

# Optional render-surface A/B flags. Omitted means the app's compiled default;
# explicit 0/1 is forwarded so physical drag probes can isolate GPU
# compositing without changing the shipping path.
RENDER_SURFACE_FLAGS_JSON=""
for _render_surface_flag in AISS_SUBTITLE_SEGMENT_DRAWING_GROUP AISS_WAVEFORM_RETAINED_WINDOW AISS_TIMELINE_RULER_DRAWING_GROUP AISS_TIMELINE_WAVEFORM_DRAWING_GROUP AISS_TIMELINE_CLIP_BOX_DRAWING_GROUP; do
  if [[ -z "${!_render_surface_flag+x}" ]]; then
    continue
  fi
  _render_surface_value="${!_render_surface_flag}"
  if [[ "$_render_surface_value" != "0" && "$_render_surface_value" != "1" ]]; then
    echo "${_render_surface_flag} must be 0 or 1." >&2
    exit 2
  fi
  RENDER_SURFACE_FLAGS_JSON+=",\"${_render_surface_flag}\":\"${_render_surface_value}\""
done

# Metal present-mode A/B (mode A = transaction, mode B = immediate/default).
# Not a 0/1 flag, so it is forwarded verbatim after the same parse the app uses;
# omitted means the app's compiled default.
if [[ -n "${AISS_METAL_PRESENT_MODE+x}" ]]; then
  case "$(printf '%s' "${AISS_METAL_PRESENT_MODE}" | tr '[:upper:]' '[:lower:]')" in
    a|transaction|ca|sync|b|immediate|async|commandbuffer|command_buffer) ;;
    *)
      echo "AISS_METAL_PRESENT_MODE must be a|transaction|ca|sync or b|immediate|async|commandbuffer|command_buffer." >&2
      exit 2
      ;;
  esac
  RENDER_SURFACE_FLAGS_JSON+=",\"AISS_METAL_PRESENT_MODE\":\"${AISS_METAL_PRESENT_MODE}\""
fi

# Generic AISS_* passthrough (664 root cause). Every flag above is a
# hand-maintained NAME. A flag the caller exports that nobody remembered to add
# — `AISS_RELEASE_SEEK_PRIMING` in the 664 opt-in A/B, `AISS_METAL_PRESENT_MODE`
# before c207622ad — was silently dropped from ENV_JSON, so the app never saw
# it (`release_seek_priming_enabled: false`) and BOTH arms of the A/B ran with
# the flag OFF while the run still reported numbers. Extending the whitelist
# repeats that accident on the next flag, so the rule is now the PREFIX: any
# `AISS_*` variable present in this script's environment is forwarded verbatim.
# Names already emitted explicitly are skipped so ENV_JSON cannot carry a
# duplicate key.
EXPLICIT_AISS_FLAG_NAMES=(
  AISS_DEBUG_PREMIUM_OVERRIDE
  AISS_FORCE_LAUNCH_AD_MODE
  AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION
  AISS_FORCE_NLE_MULTICLIP_FIXTURE
  AISS_FORCE_VIDEO_ANALYSIS_POPUP
  AISS_PREVIEW_PROXY_MAX_WIDTH
  AISS_NLE_RENDER_SPINE
  AISS_NLE_REACTIVE_BODY_TRACE
  AISS_NLE_REACTIVE_BODY_FLAG_STATE
  AISS_NLE_PERF_OVERHAUL
  AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING
  AISS_NLE_TEXT_FOCUS_LOD
  AISS_NLE_STATIC_SURFACE_TRANSFORM
  AISS_NLE_LOW_ZOOM_LOD
  AISS_NLE_LOW_ZOOM_STABLE_WINDOW
  AISS_NLE_SEGMENT_SURFACE_LAYER
  AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH
  AISS_NLE_HIDE_LOW_ZOOM_BLOCKS
  AISS_NLE_RETAINED_PLAYHEAD_PROVEN
  AISS_NLE_RETAINED_CONTENT_PROVEN
  AISS_NLE_WIDGET_HOST_FENCE
  AISS_FORCE_RESOURCE_STAGE
  AISS_FORCE_RESOURCE_THERMAL
  AISS_SUBTITLE_SEGMENT_DRAWING_GROUP
  AISS_WAVEFORM_RETAINED_WINDOW
  AISS_TIMELINE_RULER_DRAWING_GROUP
  AISS_TIMELINE_WAVEFORM_DRAWING_GROUP
  AISS_TIMELINE_CLIP_BOX_DRAWING_GROUP
  AISS_METAL_PRESENT_MODE
  AISS_AUTOMATION_LOG_PATH
)
PASSTHROUGH_AISS_FLAGS_JSON=""
PASSTHROUGH_AISS_FLAG_NAMES=""
while IFS= read -r _aiss_name; do
  [[ -z "$_aiss_name" ]] && continue
  _aiss_explicit=0
  for _explicit_name in "${EXPLICIT_AISS_FLAG_NAMES[@]}"; do
    if [[ "$_aiss_name" == "$_explicit_name" ]]; then
      _aiss_explicit=1
      break
    fi
  done
  [[ "$_aiss_explicit" == "1" ]] && continue
  _aiss_value="${!_aiss_name}"
  # ENV_JSON is assembled with printf, not a JSON encoder, so a value carrying
  # a quote or backslash would corrupt the whole launch payload. Fail closed
  # with the offending name instead of shipping malformed JSON.
  if [[ "$_aiss_value" == *\"* || "$_aiss_value" == *\\* ]]; then
    echo "${_aiss_name} must not contain quotes or backslashes." >&2
    exit 2
  fi
  PASSTHROUGH_AISS_FLAGS_JSON+=",\"${_aiss_name}\":\"${_aiss_value}\""
  [[ -n "$PASSTHROUGH_AISS_FLAG_NAMES" ]] && PASSTHROUGH_AISS_FLAG_NAMES+=","
  PASSTHROUGH_AISS_FLAG_NAMES+="$_aiss_name"
done < <(env | sed -n 's/^\(AISS_[A-Za-z0-9_]*\)=.*/\1/p' | sort -u)

# Testable seam: print the AISS_* flags this run forwards to the device, so the
# prefix rule itself is testable without a device.
if [[ "${PRINT_FORWARDED_AISS_FLAGS:-0}" == "1" ]]; then
  printf '{"passthrough_names":"%s","passthrough_json":"%s"}\n' \
    "$PASSTHROUGH_AISS_FLAG_NAMES" \
    "$(printf '%s' "$PASSTHROUGH_AISS_FLAGS_JSON" | sed 's/"/\\"/g')"
  exit 0
fi

# Testable seam: print the resolved NLE flags (render spine ↔ reactive-body
# label/trace ↔ perf-overhaul consistency; LOD flags show "unset" when omitted)
# and exit before any device work.
if [[ "${PRINT_RESOLVED_NLE_FLAGS:-0}" == "1" ]]; then
  printf '{"AISS_NLE_RENDER_SPINE":"%s","AISS_NLE_REACTIVE_BODY_FLAG_STATE":"%s","AISS_NLE_REACTIVE_BODY_TRACE":"%s","AISS_NLE_PERF_OVERHAUL":"%s","AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING":"%s","STAGE_PAIRED_SUBTITLE":"%s","SPEAKER_DIARIZATION_ENGINE":"%s","REQUIRE_SPEAKER_GROUND_TRUTH":"%s","EXPORT_MODE":"%s","EXPORT_AUDIO_MODE":"%s","FORCE_HARDWARE_UNAVAILABLE":"%s","EXPECTED_CODEC":"%s",%s}\n' \
    "$NLE_RENDER_SPINE" "$NLE_REACTIVE_BODY_FLAG_STATE" "$NLE_REACTIVE_BODY_TRACE" "$NLE_PERF_OVERHAUL" "$EDITOR_SUBTITLE_VIEWPORT_WINDOWING" "$STAGE_PAIRED_SUBTITLE" "$SPEAKER_DIARIZATION_ENGINE" "$REQUIRE_SPEAKER_GROUND_TRUTH" "$EXPORT_MODE" "$EXPORT_AUDIO_MODE" "$FORCE_HARDWARE_UNAVAILABLE" "$EXPECTED_CODEC" \
    "$NLE_LOD_FLAGS_RESOLVED"
  exit 0
fi

if [[ "$REQUIRE_SPEAKER_GROUND_TRUTH" == "1" && "$SKIP_MEDIA_COPY" != "1" ]]; then
  if [[ -z "$SUBTITLE_PATH" ]]; then
    echo "REQUIRE_SPEAKER_GROUND_TRUTH=1 requires SUBTITLE_PATH for the labeled SRT." >&2
    exit 2
  fi
  if [[ ! -f "${SUBTITLE_PATH}.taption.json" ]]; then
    echo "Speaker ground-truth sidecar does not exist: ${SUBTITLE_PATH}.taption.json" >&2
    exit 2
  fi
fi

mkdir -p "$REPORT_DIR" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

LAUNCHED_PID=""
CONSOLE_LAUNCH_BG_PID=""
TERMINATE_COMPLETED=0

# Waits (bounded) for the backgrounded console-capture `devicectl --console`
# process to exit, so console-stream.log is fully flushed before this script
# returns control to a caller that wants to read it immediately.
wait_for_console_capture_exit() {
  [[ -z "$CONSOLE_LAUNCH_BG_PID" ]] && return 0
  local waited=0
  while kill -0 "$CONSOLE_LAUNCH_BG_PID" 2>/dev/null && [[ "$waited" -lt 20 ]]; do
    sleep 1
    waited=$((waited + 1))
  done
  if kill -0 "$CONSOLE_LAUNCH_BG_PID" 2>/dev/null; then
    kill -KILL "$CONSOLE_LAUNCH_BG_PID" 2>/dev/null || true
  fi
}

terminate_launched_app() {
  local reason="${1:-exit}"
  if [[ "$TERMINATE_AFTER_TEST" != "1" || "$TERMINATE_COMPLETED" == "1" ]]; then
    return 0
  fi
  if [[ "$CONSOLE_CAPTURE" == "1" ]]; then
    [[ -z "$CONSOLE_LAUNCH_BG_PID" ]] && return 0
  else
    [[ -z "$LAUNCHED_PID" ]] && return 0
  fi
  TERMINATE_COMPLETED=1
  {
    echo "reason=$reason"
    echo "pid=$LAUNCHED_PID"
    echo "bundle_id=$BUNDLE_ID"
  } >"$TERMINATE_STATUS_PATH"
  if [[ "$CONSOLE_CAPTURE" == "1" ]]; then
    # `--console` mode only writes its json/log output after the app exits,
    # so the on-device PID it reports cannot be used to terminate it. Instead,
    # send a catchable signal to the LOCAL backgrounded devicectl process:
    # devicectl forwards catchable signals to the remote app (documented
    # behavior, confirmed empirically — SIGTERM here produces "App terminated
    # due to signal 15" in console-stream.log and the app exits on-device).
    if kill -TERM "$CONSOLE_LAUNCH_BG_PID" 2>/dev/null; then
      echo "status=terminate_signal_sent" >>"$TERMINATE_STATUS_PATH"
    else
      echo "status=terminate_signal_send_failed" >>"$TERMINATE_STATUS_PATH"
    fi
    wait_for_console_capture_exit
  elif xcrun devicectl device process terminate \
      --device "$DEVICE_ID" \
      --pid "$LAUNCHED_PID" \
      --timeout 12 \
      --json-output "$TERMINATE_JSON_PATH" \
      --log-output "$TERMINATE_LOG_PATH" \
      >/dev/null 2>&1; then
    echo "status=terminated" >>"$TERMINATE_STATUS_PATH"
  else
    echo "status=terminate_failed" >>"$TERMINATE_STATUS_PATH"
    echo "terminate failed for pid=$LAUNCHED_PID; see $TERMINATE_LOG_PATH" >>"$TERMINATE_LOG_PATH"
  fi
}

cleanup_launched_app() {
  local exit_status=$?
  terminate_launched_app "script_exit"
  return "$exit_status"
}

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with DEVICE_ID=<device-id> Scripts/run_beta_device_test.sh" >&2
  exit 2
fi

if [[ "$SKIP_MEDIA_COPY" != "1" && "$USE_CURRENT_IPAD_VIDEO" != "1" && ! -f "$MEDIA_PATH" ]]; then
  if [[ "$MEDIA_PATH" == "/tmp/taption-heydealer-first180s.mp4" ]]; then
    echo "Default test fixture is missing: $MEDIA_PATH" >&2
    echo "Provide the media one of these ways:" >&2
    echo "  - place the HeyDealer first-180s clip at $MEDIA_PATH, or" >&2
    echo "  - pass MEDIA_PATH=<path-to-your.mp4> Scripts/run_beta_device_test.sh, or" >&2
    echo "  - use the clip already loaded on the iPad: USE_CURRENT_IPAD_VIDEO=1 Scripts/run_beta_device_test.sh" >&2
  else
    echo "MEDIA_PATH does not exist: $MEDIA_PATH" >&2
    echo "Pass a real file with MEDIA_PATH=<path-to-your.mp4>, or run with USE_CURRENT_IPAD_VIDEO=1 to reuse the clip on the iPad." >&2
  fi
  exit 2
fi

if [[ "$MEDIA_FILENAME" == *\"* || "$MEDIA_FILENAME" == *\\* || "$PROOF_LOG_FILENAME" == *\"* || "$PROOF_LOG_FILENAME" == *\\* || "$SUBTITLE_FILENAME" == *\"* || "$SUBTITLE_FILENAME" == *\\* || "$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE" == *\"* || "$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE" == *\\* || "$REQUIRED_MEDIA_FILENAME_PREFIX" == *\"* || "$REQUIRED_MEDIA_FILENAME_PREFIX" == *\\* || "$USE_CURRENT_IPAD_VIDEO" == *\"* || "$USE_CURRENT_IPAD_VIDEO" == *\\* || "$WHISPER_MODEL_ID" == *\"* || "$WHISPER_MODEL_ID" == *\\* || "$STT2_MODEL_ID" == *\"* || "$STT2_MODEL_ID" == *\\* || "$SPEAKER_DIARIZATION_ENGINE" == *\"* || "$SPEAKER_DIARIZATION_ENGINE" == *\\* ]]; then
  echo "MEDIA_FILENAME, SUBTITLE_FILENAME, PROOF_LOG_FILENAME, TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE, REQUIRED_MEDIA_FILENAME_PREFIX, USE_CURRENT_IPAD_VIDEO, WHISPER_MODEL_ID, STT2_MODEL_ID, and SPEAKER_DIARIZATION_ENGINE must not contain quotes or backslashes." >&2
  exit 2
fi

if [[ "$USE_CURRENT_IPAD_VIDEO" != "1" && -n "$REQUIRED_MEDIA_FILENAME_PREFIX" && "$MEDIA_FILENAME" != "$REQUIRED_MEDIA_FILENAME_PREFIX"* ]]; then
  echo "MEDIA_FILENAME must start with REQUIRED_MEDIA_FILENAME_PREFIX: filename=$MEDIA_FILENAME prefix=$REQUIRED_MEDIA_FILENAME_PREFIX" >&2
  exit 2
fi

write_lock_state() {
  xcrun devicectl device info lockState --device "$DEVICE_ID" >"$REPORT_DIR/device-lock-state.log" 2>&1 || true
}

device_is_locked() {
  write_lock_state
  grep -q "passcodeRequired: true" "$REPORT_DIR/device-lock-state.log"
}

if device_is_locked; then
  echo "device locked; unlock the device and rerun. lock log: $REPORT_DIR/device-lock-state.log" >&2
  exit 3
fi

if [[ "$SKIP_MEDIA_COPY" == "1" ]]; then
  REUSED_REMOTE_MANIFEST_PATH="$REPORT_DIR/reused-remote-fixture-files.json"
  REUSED_REMOTE_MANIFEST_LOG_PATH="$REPORT_DIR/reused-remote-fixture-files.log"
  if ! xcrun devicectl device info files \
      --device "$DEVICE_ID" \
      --domain-type appDataContainer \
      --domain-identifier "$BUNDLE_ID" \
      --subdirectory "$REMOTE_TEST_DIR" \
      --json-output "$REUSED_REMOTE_MANIFEST_PATH" \
      >"$REUSED_REMOTE_MANIFEST_LOG_PATH" 2>&1; then
    echo "Reused remote fixture directory is not readable: $REMOTE_TEST_DIR" >&2
    echo "See $REUSED_REMOTE_MANIFEST_LOG_PATH" >&2
    exit 4
  fi
  REUSED_REMOTE_REQUIREMENTS=(
    python3 "$ROOT_DIR/Scripts/validate_reused_beta_device_fixture.py"
    --manifest "$REUSED_REMOTE_MANIFEST_PATH"
  )
  if [[ "$USE_CURRENT_IPAD_VIDEO" != "1" ]]; then
    REUSED_REMOTE_REQUIREMENTS+=(--require-file "$MEDIA_FILENAME")
  fi
  if [[ "$STAGE_PAIRED_SUBTITLE" == "1" ]]; then
    REUSED_REMOTE_REQUIREMENTS+=(--require-file "$SUBTITLE_FILENAME")
    if [[ "$REQUIRE_SPEAKER_GROUND_TRUTH" == "1" ]]; then
      REUSED_REMOTE_REQUIREMENTS+=(--require-file "$SUBTITLE_FILENAME.taption.json")
    fi
  fi
  if ! "${REUSED_REMOTE_REQUIREMENTS[@]}" \
      >"$REPORT_DIR/reused-remote-fixture-preflight.json"; then
    echo "Reused remote fixture preflight failed: $REMOTE_TEST_DIR" >&2
    exit 4
  fi
fi

if [[ "$SKIP_BUILD" != "1" ]]; then
  if [[ -f "$SOURCE_PACKAGES_PATH/workspace-state.json" ]] && ! awk -v expected="\"path\" : \"$SOURCE_PACKAGES_PATH/artifacts/" '
    /"path" : "\// && index($0, "/artifacts/") > 0 && index($0, expected) == 0 { invalid = 1 }
    END { exit invalid ? 1 : 0 }
  ' "$SOURCE_PACKAGES_PATH/workspace-state.json"; then
    echo "Resetting stale SourcePackages state under $SOURCE_PACKAGES_PATH" >&2
    safe_remove_paths "$SOURCE_PACKAGES_PATH"
  fi

  run_xcodebuild_quiet "$PACKAGE_RESOLVE_LOG_PATH" \
    -resolvePackageDependencies \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    ${XCODEBUILD_OVERRIDE_ARGS[@]+"${XCODEBUILD_OVERRIDE_ARGS[@]}"}

  run_xcodebuild_quiet "$BUILD_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "generic/platform=iOS" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    ${XCODEBUILD_OVERRIDE_ARGS[@]+"${XCODEBUILD_OVERRIDE_ARGS[@]}"} \
    build

  BUILT_PRODUCTS_DIR="$(read_xcode_build_setting BUILT_PRODUCTS_DIR "$BUILD_SETTINGS_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "generic/platform=iOS" \
    -derivedDataPath "$DERIVED_DATA_PATH")"
  FULL_PRODUCT_NAME="$(read_xcode_build_setting FULL_PRODUCT_NAME "$BUILD_SETTINGS_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "generic/platform=iOS" \
    -derivedDataPath "$DERIVED_DATA_PATH")"
  APP_PATH="$BUILT_PRODUCTS_DIR/$FULL_PRODUCT_NAME"

  # Fail closed before installing and waiting: a product without the seam can
  # never write the proof log, and the old behavior was an opaque timeout.
  if ! ui_test_host_assert_seam "$APP_PATH"; then
    echo "beta device test cannot start: build the tests host instead of the shipping app." >&2
    exit 5
  fi

  xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" >"$INSTALL_LOG_PATH" 2>&1
fi

STAGING_DIR="$REPORT_DIR/staging"
mkdir -p "$STAGING_DIR/test"
if [[ "$SKIP_MEDIA_COPY" == "1" ]]; then
  printf 'reused_remote_test_dir=%s\n' "$REMOTE_TEST_DIR" >"$STAGING_DIR/reused-remote-test-dir.txt"
elif [[ "$USE_CURRENT_IPAD_VIDEO" == "1" ]]; then
  printf 'use_current_ipad_video=1\n' >"$STAGING_DIR/test/current-ipad-video-request.txt"
  # 663 stt-large-default: a fresh install has no current-video reference in
  # the app container, and the STT lane then died with
  # current_opened_video_missing BEFORE recognition started. Stage the local
  # media too (when it exists) so the app's staged-proxy fallback
  # (BetaDeviceTestRunner.resolveBetaDeviceTestConfiguration) can open it and
  # still run recognition on a fresh install.
  if [[ -f "$MEDIA_PATH" ]]; then
    cp "$MEDIA_PATH" "$STAGING_DIR/test/$MEDIA_FILENAME"
  fi
else
  cp "$MEDIA_PATH" "$STAGING_DIR/test/$MEDIA_FILENAME"
fi
if [[ "$SKIP_MEDIA_COPY" != "1" && "$STAGE_PROJECT_ASSETS" == "1" ]]; then
  cp -R "$PROJECT_ASSETS_PATH" "$STAGING_DIR/test/"
fi
if [[ "$SKIP_MEDIA_COPY" != "1" && "$STAGE_PAIRED_SUBTITLE" == "1" ]]; then
  if [[ -n "$SUBTITLE_PATH" ]]; then
    if [[ ! -f "$SUBTITLE_PATH" ]]; then
      echo "SUBTITLE_PATH does not exist: $SUBTITLE_PATH" >&2
      exit 2
    fi
    cp "$SUBTITLE_PATH" "$STAGING_DIR/test/$SUBTITLE_FILENAME"
    if [[ -f "${SUBTITLE_PATH}.taption.json" ]]; then
      cp "${SUBTITLE_PATH}.taption.json" \
        "$STAGING_DIR/test/$SUBTITLE_FILENAME.taption.json"
    fi
  elif [[ "$STAGE_DENSE_SUBTITLE" == "1" ]]; then
    # The dense fixture must be INTERNALLY CONSISTENT. The app declares the
    # timeline duration from TAPTION_BETA_DEVICE_TEST_DURATION
    # (BetaDeviceTestRunner.prepareBetaDeviceTestMedia sets videoState.duration
    # and totalFrames straight from it) while loading this SRT unchanged. The
    # previous generator used a fixed 0.45 s stride regardless of duration, so
    # DENSE_SUBTITLE_COUNT=1000 produced 450 s of subtitles over a 12 s declared
    # timeline: every subtitle past the media end still materialized a row
    # (1000 subtitles + 999 gaps = 1999 rows), and the resulting vector-surface
    # numbers described a document the product can never contain.
    #
    # Keep the dense 0.45 s clustering when it fits the declared duration (so
    # the existing 48/320-subtitle probes are unchanged), compress it only when
    # it would overflow, and fail closed when even the minimum stride cannot fit.
    python3 - "$STAGING_DIR/test/$SUBTITLE_FILENAME" "$DENSE_SUBTITLE_COUNT" "$DURATION_SECONDS" <<'PY'
from pathlib import Path
import sys

# The dense clustering this fixture exists to produce.
DENSE_STRIDE_SECONDS = 0.45
DENSE_SPAN_SECONDS = 0.32
# Below this a subtitle spans fewer than ~3 frames at 30 fps, so the fixture
# stops describing anything the editor can actually show.
MINIMUM_STRIDE_SECONDS = 0.10

def timestamp(seconds: float) -> str:
    millis = int(round(seconds * 1000))
    hours, remainder = divmod(millis, 3_600_000)
    minutes, remainder = divmod(remainder, 60_000)
    secs, ms = divmod(remainder, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d},{ms:03d}"

path = Path(sys.argv[1])
count = max(1, int(sys.argv[2]))
duration = float(sys.argv[3])

if duration <= 0:
    sys.exit(
        "dense fixture duration must be positive; got DURATION_SECONDS="
        f"{sys.argv[3]}"
    )

required = count * DENSE_STRIDE_SECONDS
if required <= duration:
    stride = DENSE_STRIDE_SECONDS
    span = DENSE_SPAN_SECONDS
else:
    stride = duration / count
    if stride < MINIMUM_STRIDE_SECONDS:
        maximum = int(duration / MINIMUM_STRIDE_SECONDS)
        sys.exit(
            "dense fixture is internally inconsistent: "
            f"DENSE_SUBTITLE_COUNT={count} needs {required:g}s but "
            f"DURATION_SECONDS={duration:g} (stride {stride:.4f}s < "
            f"{MINIMUM_STRIDE_SECONDS}s). Use DENSE_SUBTITLE_COUNT<={maximum} "
            "or a longer DURATION_SECONDS."
        )
    span = min(stride * 0.72, DENSE_SPAN_SECONDS)
    sys.stderr.write(
        f"dense fixture compressed to fit the declared timeline: count={count} "
        f"duration={duration:g}s stride={stride:.4f}s (was "
        f"{DENSE_STRIDE_SECONDS}s)\n"
    )

rows = []
for index in range(count):
    start = index * stride
    end = min(start + span, duration)
    rows.append(
        f"{index + 1}\n"
        f"{timestamp(start)} --> {timestamp(end)}\n"
        f"Dense real device validation subtitle {index + 1}\n"
    )
path.write_text("\n".join(rows), encoding="utf-8")
PY
  else
    cat >"$STAGING_DIR/test/$SUBTITLE_FILENAME" <<'SRT'
1
00:00:00,000 --> 00:00:02,000
Real device validation subtitle 1

2
00:00:02,000 --> 00:00:04,000
Real device validation subtitle 2

3
00:00:04,000 --> 00:00:06,000
Real device validation subtitle 3

4
00:00:06,000 --> 00:00:09,000
Real device validation subtitle 4
SRT
  fi
fi
: >"$STAGING_DIR/test/$PROOF_LOG_FILENAME"

# A paired A/B run may reuse the already staged multi-gigabyte media directory.
# In that mode the staging folder contains only the fresh proof-log sentinel, so
# this copy resets the proof without retransmitting the media or subtitle files.
xcrun devicectl device copy to \
  --device "$DEVICE_ID" \
  --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" \
  --source "$STAGING_DIR/test" \
  --destination "$REMOTE_TEST_DIR" \
  --json-output "$COPY_MEDIA_JSON_PATH" \
  --log-output "$COPY_MEDIA_LOG_PATH" >/dev/null

# Decision (2026-10-24, Q10 = A): staging is owned by the runner library, and a
# copy that reports success is not proof the bytes landed. Verify by reading the
# fixture back before spending the launch. Only files staged locally are
# checked, so a reuse run (proof-log sentinel only) stays cheap.
# Exit 7 = staged fixture missing/short on device (2 config, 3 locked,
# 4 build, 5 seam, 6 pixel gate).
if ! ui_test_host_stage_readback_verify "$DEVICE_ID" "$STAGING_DIR" "$REMOTE_TEST_DIR"; then
  echo "staged fixture did not survive the copy; refusing to launch. copy log: $COPY_MEDIA_LOG_PATH" >&2
  exit 7
fi

if device_is_locked; then
  echo "device locked after media copy; unlock the device and rerun with SKIP_BUILD=1. lock log: $REPORT_DIR/device-lock-state.log" >&2
  exit 3
fi

ENV_JSON=$(printf '{"TAPTION_XCUI_EDITOR_HOST":"1","AISS_DEBUG_PREMIUM_OVERRIDE":"premium","AISS_FORCE_LAUNCH_AD_MODE":"0","AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION":"%s","AISS_FORCE_NLE_MULTICLIP_FIXTURE":"%s","AISS_FORCE_VIDEO_ANALYSIS_POPUP":"%s","AISS_PREVIEW_PROXY_MAX_WIDTH":"%s","AISS_NLE_RENDER_SPINE":"%s","AISS_NLE_REACTIVE_BODY_TRACE":"%s","AISS_NLE_REACTIVE_BODY_FLAG_STATE":"%s","AISS_NLE_PERF_OVERHAUL":"%s","AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING":"%s"%s%s%s,"TAPTION_KEYBOARD_LIFECYCLE_TRACE":"%s","TAPTION_BETA_DEVICE_TEST":"1","TAPTION_BETA_DEVICE_TEST_PLAN":"%s","TAPTION_BETA_DEVICE_TEST_MODEL_ID":"%s","TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID":"%s","TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC":"%s","TAPTION_BETA_DEVICE_TEST_EXPORT_MODE":"%s","TAPTION_BETA_DEVICE_TEST_EXPORT_AUDIO_MODE":"%s","TAPTION_BETA_DEVICE_TEST_FORCE_HARDWARE_UNAVAILABLE":"%s","TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME":"%s","TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME":"%s","TAPTION_BETA_DEVICE_TEST_LOG_FILENAME":"%s","TAPTION_BETA_DEVICE_TEST_DIRECTORY":"%s","TAPTION_BETA_DEVICE_TEST_DURATION":"%s","TAPTION_BETA_DEVICE_TEST_PLAY_SECONDS":"%s","TAPTION_BETA_DEVICE_TEST_START_DELAY":"%s","TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS":"%s","TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS":"%s","TAPTION_BETA_DEVICE_TEST_FORCE_MAGNET_SNAPPING":"%s","TAPTION_BETA_DEVICE_TEST_TEXT_VISIBLE_ZOOM_SCALE":"%s","TAPTION_BETA_DEVICE_TEST_REQUIRED_MEDIA_FILENAME_PREFIX":"%s","TAPTION_BETA_DEVICE_TEST_REQUIRED_INTERFACE_ORIENTATION":"%s","TAPTION_BETA_DEVICE_TEST_USE_CURRENT_VIDEO":"%s","TAPTION_BETA_DEVICE_TEST_STT_PLAYBACK_DURING_RECOGNITION":"%s","TAPTION_BETA_DEVICE_TEST_STT2_MODE":"%s","TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE":"%s","TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH":"%s","TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE":"%s","TAPTION_DEBUG_SCRUB_BUS_SKIP_SURFACE":"%s","TAPTION_DEBUG_TIMELINE_SKIP_INTERMEDIATE_PLAYER_SEEK":"%s"}' "$FORCE_SOFTWARE_KEYBOARD_ORIENTATION" "$FORCE_NLE_MULTICLIP_FIXTURE" "$FORCE_VIDEO_ANALYSIS_POPUP" "${AISS_PREVIEW_PROXY_MAX_WIDTH:-}" "$NLE_RENDER_SPINE" "$NLE_REACTIVE_BODY_TRACE" "$NLE_REACTIVE_BODY_FLAG_STATE" "$NLE_PERF_OVERHAUL" "$EDITOR_SUBTITLE_VIEWPORT_WINDOWING" "$NLE_LOD_FLAGS_JSON" "$RESOURCE_STAGE_FLAGS_JSON" "$RENDER_SURFACE_FLAGS_JSON$PASSTHROUGH_AISS_FLAGS_JSON" "$KEYBOARD_LIFECYCLE_TRACE" "$TEST_PLAN" "$WHISPER_MODEL_ID" "$STT2_MODEL_ID" "$EXPECTED_CODEC" "$EXPORT_MODE" "$EXPORT_AUDIO_MODE" "$FORCE_HARDWARE_UNAVAILABLE" "$MEDIA_FILENAME" "$SUBTITLE_FILENAME" "$PROOF_LOG_FILENAME" "$REMOTE_TEST_DIR" "$DURATION_SECONDS" "$PLAYBACK_SECONDS" "$START_DELAY_SECONDS" "$STT_PREWARM_DELAY_SECONDS" "$VISUAL_SNAPSHOTS" "$FORCE_MAGNET_SNAPPING" "$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE" "$REQUIRED_MEDIA_FILENAME_PREFIX" "$REQUIRED_INTERFACE_ORIENTATION" "$USE_CURRENT_IPAD_VIDEO" "$STT_PLAYBACK_DURING_RECOGNITION" "$STT2_MODE" "$SPEAKER_DIARIZATION_ENGINE" "$REQUIRE_SPEAKER_GROUND_TRUTH" "$DEBUG_AV_ONLY_CPU_PROBE" "$DEBUG_SCRUB_BUS_SKIP_SURFACE" "$DEBUG_SKIP_INTERMEDIATE_PLAYER_SEEK")

if [[ "$CONSOLE_CAPTURE" == "1" ]]; then
  # `--console` streams the app's actual stdio to this file for the whole
  # interaction window (this is the ONLY route to a SwiftUI runtime warning
  # like "Modifying state during view update" — see VALIDATION.md "Console /
  # runtime-warning capture"). devicectl only writes its own json/log output
  # AFTER the app exits in this mode, so LAUNCHED_PID below is best-effort
  # (report only); termination does not depend on it (see
  # terminate_launched_app).
  : >"$CONSOLE_LOG_PATH"
  xcrun devicectl device process launch \
    --device "$DEVICE_ID" \
    --terminate-existing \
    --console \
    --environment-variables "$ENV_JSON" \
    --json-output "$CONSOLE_LAUNCH_JSON_PATH" \
    --log-output "$CONSOLE_LAUNCH_LOG_PATH" \
    "$BUNDLE_ID" >"$CONSOLE_LOG_PATH" 2>&1 &
  CONSOLE_LAUNCH_BG_PID=$!
  LAUNCHED_PID=""
  for _console_pid_attempt in $(seq 1 30); do
    LAUNCHED_PID="$(
      { xcrun devicectl device info processes --device "$DEVICE_ID" 2>>"$CONSOLE_PID_DISCOVERY_LOG_PATH" \
        | grep -F "/${UI_TEST_HOST_PRODUCT_NAME}.app/${UI_TEST_HOST_PRODUCT_NAME}" | awk '{print $1}' | head -n 1; } || true
    )"
    [[ -n "$LAUNCHED_PID" ]] && break
    kill -0 "$CONSOLE_LAUNCH_BG_PID" 2>/dev/null || break
    sleep 0.5
  done
  if [[ -z "$LAUNCHED_PID" ]]; then
    echo "console-capture launch: could not discover the on-device PID within timeout (informational only; termination signals the local devicectl process instead). See $CONSOLE_PID_DISCOVERY_LOG_PATH" >&2
  fi
  trap cleanup_launched_app EXIT
else
  xcrun devicectl device process launch \
    --device "$DEVICE_ID" \
    --terminate-existing \
    --environment-variables "$ENV_JSON" \
    --json-output "$LAUNCH_JSON_PATH" \
    --log-output "$LAUNCH_LOG_PATH" \
    "$BUNDLE_ID" >/dev/null

  LAUNCHED_PID="$(python3 - "$LAUNCH_JSON_PATH" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    payload = json.loads(path.read_text())
except Exception:
    print("")
    raise SystemExit(0)
process = payload.get("result", {}).get("process", {})
pid = process.get("processIdentifier", "")
print(pid if isinstance(pid, int) else "")
PY
)"
  if [[ -n "$LAUNCHED_PID" ]]; then
    trap cleanup_launched_app EXIT
  fi
fi

REMOTE_LOG_PATH="$REMOTE_TEST_DIR/$PROOF_LOG_FILENAME"
COLLECT_DIR="$REPORT_DIR/collected"
mkdir -p "$COLLECT_DIR"
COLLECTED_LOG_PATH="$COLLECT_DIR/$PROOF_LOG_FILENAME"

status="timeout"
elapsed=0
while [[ "$elapsed" -le "$PROOF_TIMEOUT_SECONDS" ]]; do
  safe_clear_directory "$COLLECT_DIR"
  if xcrun devicectl device copy from \
      --timeout "$PROOF_LOG_COPY_TIMEOUT_SECONDS" \
      --device "$DEVICE_ID" \
      --domain-type appDataContainer \
      --domain-identifier "$BUNDLE_ID" \
      --source "$REMOTE_LOG_PATH" \
      --destination "$COLLECTED_LOG_PATH" \
      >"$REPORT_DIR/device-copy-proof-log.out" 2>"$REPORT_DIR/device-copy-proof-log.err"; then
    if [[ -f "$COLLECTED_LOG_PATH" ]]; then
      cp "$COLLECTED_LOG_PATH" "$REPORT_DIR/$PROOF_LOG_FILENAME"
      if grep -q "beta_device_test_completed" "$REPORT_DIR/$PROOF_LOG_FILENAME"; then
        status="completed"
        break
      fi
      if grep -q "beta_device_test_failed" "$REPORT_DIR/$PROOF_LOG_FILENAME"; then
        status="failed"
        break
      fi
    fi
  fi
  sleep "$PROOF_POLL_SECONDS"
  elapsed=$((elapsed + PROOF_POLL_SECONDS))
done

echo "report=$REPORT_DIR"
echo "status=$status"
echo "proof_log=$REPORT_DIR/$PROOF_LOG_FILENAME"

# Snapshot evidence provenance (KPD-144): both the remote source
# ($REMOTE_TEST_DIR = .../TaptionBetaDeviceTest/$RUN_ID) and this local copy
# destination embed $RUN_ID in their directory paths, so copied snapshot
# files can never collide across runs. Filenames themselves are kept exactly
# as the proof log records them because analyze_beta_device_test.py resolves
# artifacts by that logged filename.
OUTPUT_COPY_DIR="$REPORT_DIR/device-test-output"
safe_remove_paths "$OUTPUT_COPY_DIR"
mkdir -p "$OUTPUT_COPY_DIR"
xcrun devicectl device info files \
  --device "$DEVICE_ID" \
  --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" \
  --subdirectory "$REMOTE_TEST_DIR" \
  --json-output "$REPORT_DIR/device-test-output-files.json" \
  >"$REPORT_DIR/device-test-output-files.txt" 2>&1 || true
if [[ "$SKIP_OUTPUT_COPY" != "1" ]]; then
  xcrun devicectl device copy from \
    --timeout "$PROOF_LOG_COPY_TIMEOUT_SECONDS" \
    --device "$DEVICE_ID" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --source "$REMOTE_TEST_DIR" \
    --destination "$OUTPUT_COPY_DIR" \
    >"$REPORT_DIR/device-copy-test-output.out" 2>"$REPORT_DIR/device-copy-test-output.err" || true
else
  printf 'reused_remote_test_dir=%s\n' "$REMOTE_TEST_DIR" >"$REPORT_DIR/device-copy-test-output.out"
fi
echo "output_dir=$OUTPUT_COPY_DIR"

jsonl_file_is_readable() {
  local path="$1"
  [[ -s "$path" ]] || return 1
  python3 - "$path" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    lines = path.read_text(encoding="utf-8").splitlines()
    if not lines:
        raise ValueError("empty jsonl")
    for line in lines:
        json.loads(line)
except Exception:
    raise SystemExit(1)
PY
}

copy_optional_app_file() {
  local label="$1"
  local source_path="$2"
  local destination_path="$3"
  local stdout_path="$4"
  local stderr_path="$5"
  local json_path="$6"
  local attempt=1

  safe_remove_paths "$stdout_path" "$stderr_path" "$json_path" "$destination_path" "$destination_path.stable"
  while (( attempt <= AUTOMATION_LOG_COPY_RETRIES )); do
    echo "attempt=$attempt source=$source_path" >>"$stdout_path"
    safe_remove_paths "$destination_path"
    if xcrun devicectl device copy from \
        --timeout "$AUTOMATION_LOG_COPY_TIMEOUT_SECONDS" \
        --device "$DEVICE_ID" \
        --domain-type appDataContainer \
        --domain-identifier "$BUNDLE_ID" \
        --source "$source_path" \
        --destination "$destination_path" \
        --json-output "$json_path" \
        >>"$stdout_path" 2>>"$stderr_path"; then
      if jsonl_file_is_readable "$destination_path"; then
        if [[ "$AUTOMATION_LOG_STABLE_COPY" == "1" ]]; then
          sleep "$AUTOMATION_LOG_STABLE_COPY_DELAY_SECONDS"
          safe_remove_paths "$destination_path.stable"
          if xcrun devicectl device copy from \
              --timeout "$AUTOMATION_LOG_COPY_TIMEOUT_SECONDS" \
              --device "$DEVICE_ID" \
              --domain-type appDataContainer \
              --domain-identifier "$BUNDLE_ID" \
              --source "$source_path" \
              --destination "$destination_path.stable" \
              --json-output "${json_path%.json}-stable.json" \
              >>"$stdout_path" 2>>"$stderr_path" && jsonl_file_is_readable "$destination_path.stable"; then
            mv -f "$destination_path.stable" "$destination_path"
          else
            safe_remove_paths "$destination_path.stable"
            echo "$label stable copy failed; using first non-empty copy" >>"$stderr_path"
          fi
        fi
        echo "$label=$destination_path"
        return 0
      fi
      echo "$label copy attempt $attempt produced an empty file: $source_path" >>"$stderr_path"
    else
      if jsonl_file_is_readable "$destination_path"; then
        echo "$label copy attempt $attempt exited nonzero but produced readable JSONL; accepting fallback" >>"$stderr_path"
        echo "$label=$destination_path"
        return 0
      fi
      echo "$label copy attempt $attempt failed: $source_path" >>"$stderr_path"
    fi
    attempt=$((attempt + 1))
    sleep 1
  done
  echo "$label=missing"
  return 1
}

automation_latest_copied=0
automation_input_copied=0
if copy_optional_app_file \
    "automation_latest_log" \
    "$REMOTE_AUTOMATION_LOG_PATH" \
    "$AUTOMATION_LOG_COPY_PATH" \
    "$REPORT_DIR/device-copy-automation-log.out" \
    "$REPORT_DIR/device-copy-automation-log.err" \
    "$REPORT_DIR/device-copy-automation-log.json"; then
  automation_latest_copied=1
fi
if copy_optional_app_file \
    "automation_input_log" \
    "$REMOTE_INPUT_LOG_PATH" \
    "$INPUT_LOG_COPY_PATH" \
    "$REPORT_DIR/device-copy-input-log.out" \
    "$REPORT_DIR/device-copy-input-log.err" \
    "$REPORT_DIR/device-copy-input-log.json"; then
  automation_input_copied=1
fi

if [[ "$CONSOLE_CAPTURE" == "1" ]]; then
  # `--console` is a live, open-ended stream: while the app is still running,
  # console-stream.log is still being appended and analyze_beta_device_test.py
  # cannot tell a genuinely partial/never-attached capture apart from one that
  # simply has not finished yet. All device-side artifacts this script needs
  # are already copied above, so nothing below requires the app to still be
  # running — end the capture window here so analysis always sees a finished,
  # flushed file. The unconditional terminate_launched_app call near the end
  # of this script becomes a harmless no-op the second time (its own
  # TERMINATE_COMPLETED guard).
  terminate_launched_app "console_capture_complete"
fi

if [[ "$ANALYZE_NLE_TIMELINE_LOG" == "1" ]]; then
  if [[ "$automation_latest_copied" != "1" ]]; then
    echo "ANALYZE_NLE_TIMELINE_LOG=1 but automation latest log was not copied" >&2
    exit 5
  fi
  nle_analyzer_args=(--latest "$AUTOMATION_LOG_COPY_PATH")
  if [[ "$automation_input_copied" == "1" ]]; then
    nle_analyzer_args+=(--input "$INPUT_LOG_COPY_PATH")
  fi
  if [[ -n "${NLE_ANALYZER_ARGS:-}" ]]; then
    # shellcheck disable=SC2206
    extra_nle_analyzer_args=($NLE_ANALYZER_ARGS)
    nle_analyzer_args+=("${extra_nle_analyzer_args[@]}")
  fi
  python3 "$ROOT_DIR/Scripts/analyze_device_timeline_log.py" "${nle_analyzer_args[@]}" \
    | tee "$REPORT_DIR/nle-device-timeline-analysis.txt"
fi

if [[ "$ANALYZE_BETA_DEVICE_TEST" == "1" && -f "$REPORT_DIR/$PROOF_LOG_FILENAME" ]]; then
  beta_analyzer_args=(
    --log "$REPORT_DIR/$PROOF_LOG_FILENAME"
    --artifact-dir "$OUTPUT_COPY_DIR"
    --summary "$REPORT_DIR/beta-device-test-analysis.json"
    --require-ok
  )
  # Fixed-name console capture (see CONSOLE_CAPTURE above). Always handed to
  # the analyzer when it exists so every run reports a real
  # console_capture_status instead of silently omitting the field; this does
  # not by itself fail the lane — pass --require-console-capture and/or
  # --max-console-swiftui-view-update-warning-count through BETA_ANALYZER_ARGS
  # to make a specific lane hard-gate on it.
  if [[ -f "$CONSOLE_LOG_PATH" ]]; then
    beta_analyzer_args+=(--console-log "$CONSOLE_LOG_PATH")
  fi
  # Governor events live in the app-wide automation log (DEX-121): hand it to
  # the analyzer as the adaptive-gate aux input (latest-session filtered there).
  if [[ -f "$AUTOMATION_LOG_COPY_PATH" ]]; then
    beta_analyzer_args+=(--adaptive-aux-log "$AUTOMATION_LOG_COPY_PATH")
  fi
  # KPD-144 duplicated-evidence gate across paired lanes: point
  # PAIRED_ARTIFACT_DIRS (space-separated) at sibling lane output dirs (e.g.
  # the PASS lane's device-test-output) so byte-identical snapshot files
  # across lanes hard-fail the analyzer.
  if [[ -n "${PAIRED_ARTIFACT_DIRS:-}" ]]; then
    for paired_artifact_dir in $PAIRED_ARTIFACT_DIRS; do
      beta_analyzer_args+=(--paired-artifact-dir "$paired_artifact_dir")
    done
  fi
  if [[ -n "${BETA_ANALYZER_ARGS:-}" ]]; then
    # shellcheck disable=SC2206
    extra_beta_analyzer_args=($BETA_ANALYZER_ARGS)
    beta_analyzer_args+=("${extra_beta_analyzer_args[@]}")
  fi
  python3 "$ROOT_DIR/Scripts/analyze_beta_device_test.py" "${beta_analyzer_args[@]}"
fi

# KPD-144 objective pixel gate (opt-in): set PIXEL_GATE_BASELINE to a baseline
# PNG to pixel-compare a copied device snapshot against it with
# compare_snapshot_regions.py, replacing eyeball PASS/FAIL judgment.
#   PIXEL_GATE_BASELINE            baseline PNG path (enables the gate)
#   PIXEL_GATE_CANDIDATE           candidate PNG: absolute path, or a filename
#                                  resolved inside $OUTPUT_COPY_DIR (required)
#   PIXEL_GATE_REGIONS             space-separated name:x,y,w,h specs (optional;
#                                  default = full image)
#   PIXEL_GATE_MAX_MEAN_ABS_DIFF   fail regions differing more than this (optional)
#   PIXEL_GATE_MIN_MEAN_ABS_DIFF   fail regions differing LESS than this (optional;
#                                  use when the run must visibly differ from baseline)
if [[ -n "${PIXEL_GATE_BASELINE:-}" ]]; then
  if [[ ! -f "$PIXEL_GATE_BASELINE" ]]; then
    echo "PIXEL_GATE_BASELINE is set but not a file: $PIXEL_GATE_BASELINE" >&2
    exit 6
  fi
  pixel_gate_candidate="${PIXEL_GATE_CANDIDATE:-}"
  if [[ -z "$pixel_gate_candidate" ]]; then
    echo "PIXEL_GATE_BASELINE requires PIXEL_GATE_CANDIDATE (path or filename in $OUTPUT_COPY_DIR)" >&2
    exit 6
  fi
  if [[ ! -f "$pixel_gate_candidate" ]]; then
    pixel_gate_candidate="$(find "$OUTPUT_COPY_DIR" -type f -name "$PIXEL_GATE_CANDIDATE" -print 2>/dev/null | head -n 1 || true)"
  fi
  if [[ -z "$pixel_gate_candidate" || ! -f "$pixel_gate_candidate" ]]; then
    echo "pixel gate candidate snapshot not found: PIXEL_GATE_CANDIDATE=$PIXEL_GATE_CANDIDATE (searched $OUTPUT_COPY_DIR)" >&2
    exit 6
  fi
  pixel_gate_args=(
    --candidate "$pixel_gate_candidate"
    --baseline "$PIXEL_GATE_BASELINE"
    --output "$REPORT_DIR/pixel-gate-report.json"
  )
  if [[ -n "${PIXEL_GATE_REGIONS:-}" ]]; then
    for pixel_gate_region in $PIXEL_GATE_REGIONS; do
      pixel_gate_args+=(--region "$pixel_gate_region")
    done
  fi
  if [[ -n "${PIXEL_GATE_MAX_MEAN_ABS_DIFF:-}" ]]; then
    pixel_gate_args+=(--max-mean-abs-diff "$PIXEL_GATE_MAX_MEAN_ABS_DIFF")
  fi
  if [[ -n "${PIXEL_GATE_MIN_MEAN_ABS_DIFF:-}" ]]; then
    pixel_gate_args+=(--min-mean-abs-diff "$PIXEL_GATE_MIN_MEAN_ABS_DIFF")
  fi
  echo "pixel_gate_report=$REPORT_DIR/pixel-gate-report.json"
  python3 "$ROOT_DIR/Scripts/compare_snapshot_regions.py" "${pixel_gate_args[@]}"
fi

terminate_launched_app "after_test"
echo "terminate_status=$TERMINATE_STATUS_PATH"

if [[ "$status" != "completed" ]]; then
  exit 1
fi
