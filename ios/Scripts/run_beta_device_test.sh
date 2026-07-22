#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="${SCHEME:-Taption}"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-com.taption.app}"
TEST_PLAN="${TEST_PLAN:-nle_playback}"
# Exact-SHA provenance (PR19 rev13 gate 1, hardened rev14): the injected commit SHA is
# the exact worktree HEAD injected into the built artifact's Info.plist
# (TaptionBuildCommitSHA) at build time — NOT a caller override. Independent of
# BuildInfo.commitSHA (a source pin that cannot equal the commit that changes it).
# A caller TAPTION_BUILD_COMMIT_SHA is honored only when it EXACTLY equals git HEAD; a
# mismatch is rejected before build/install (enforced in the build block below). The
# A/B runner forwards the exact HEAD, so a real device build always agrees.
GIT_HEAD_COMMIT_SHA="$(git -C "$ROOT_DIR" rev-parse HEAD 2>/dev/null || echo "")"
BUILD_COMMIT_SHA="$GIT_HEAD_COMMIT_SHA"
# Exact installed-app readback expectations (rev13 gate 3): when set, the readback
# must list the bundle id AND this exact version/build, or the run fails closed.
EXPECTED_APP_VERSION="${EXPECTED_APP_VERSION:-}"
EXPECTED_APP_BUILD="${EXPECTED_APP_BUILD:-}"
WHISPER_MODEL_ID="${WHISPER_MODEL_ID:-${TAPTION_BETA_DEVICE_TEST_MODEL_ID:-}}"
EXPECTED_CODEC="${EXPECTED_CODEC:-${TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC:-}}"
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
PACKAGE_RESOLVE_LOG_PATH="$REPORT_DIR/device-package-resolve.log"
BUILD_LOG_PATH="$REPORT_DIR/device-build.log"
BUILD_SETTINGS_LOG_PATH="$REPORT_DIR/device-build-settings.log"
INSTALL_LOG_PATH="$REPORT_DIR/device-install.log"
INSTALL_JSON_PATH="$REPORT_DIR/device-install.json"
INSTALLED_APP_READBACK_JSON="$REPORT_DIR/device-installed-app.json"
INSTALLED_APP_READBACK_PARSED_JSON="$REPORT_DIR/device-installed-app-parsed.json"
INSTALLED_APP_READBACK_LOG="$REPORT_DIR/device-installed-app.log"
EXECUTION_RESULT_JSON="$REPORT_DIR/device-execution-result.json"
TERMINATE_RESULT_JSON="$REPORT_DIR/device-terminate-result.json"
LAUNCH_LOG_PATH="$REPORT_DIR/device-launch.log"
LAUNCH_JSON_PATH="$REPORT_DIR/device-launch.json"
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
NLE_RENDER_SPINE="${AISS_NLE_RENDER_SPINE:-0}"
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
for _nle_lod_flag in AISS_NLE_TEXT_FOCUS_LOD AISS_NLE_STATIC_SURFACE_TRANSFORM AISS_NLE_LOW_ZOOM_LOD AISS_NLE_LOW_ZOOM_STABLE_WINDOW AISS_NLE_SEGMENT_SURFACE_LAYER AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH AISS_NLE_HIDE_LOW_ZOOM_BLOCKS; do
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
case "$EXPECTED_CODEC" in
  ""|av1|vp8|vp9|hevc|h264) ;;
  *)
    echo "EXPECTED_CODEC must be av1, vp8, vp9, hevc, h264, or empty." >&2
    exit 2
    ;;
esac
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
if [[ "$SKIP_MEDIA_COPY" != "0" && "$SKIP_MEDIA_COPY" != "1" ]]; then
  echo "SKIP_MEDIA_COPY must be 0 or 1." >&2
  exit 2
fi
if [[ "$SKIP_OUTPUT_COPY" != "0" && "$SKIP_OUTPUT_COPY" != "1" ]]; then
  echo "SKIP_OUTPUT_COPY must be 0 or 1." >&2
  exit 2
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
for _nle_lod_flag in AISS_NLE_TEXT_FOCUS_LOD AISS_NLE_STATIC_SURFACE_TRANSFORM AISS_NLE_LOW_ZOOM_LOD AISS_NLE_LOW_ZOOM_STABLE_WINDOW AISS_NLE_SEGMENT_SURFACE_LAYER AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH AISS_NLE_HIDE_LOW_ZOOM_BLOCKS; do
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

# Source-reuse device A/B tri-state passthrough (rev10). Both waveform flags keep
# the same DEX-105 tri-state contract as the LOD flags: an unset flag is OMITTED
# from ENV_JSON so the device exercises its own compiled default
# (AISS_NLE_WAVEFORM_SOURCE_REUSE default OFF; AISS_WAVEFORM_PARALLEL_DECODE its
# own default), while an explicit 0/1 is validated and forwarded verbatim so an
# OFF/ON cold/warm A/B can pin exactly one path per launch. Existing plans that
# never set these stay byte-identical because the fragment is empty when unset.
WAVEFORM_REUSE_FLAGS_JSON=""
WAVEFORM_REUSE_FLAGS_RESOLVED=""
for _wf_reuse_flag in AISS_NLE_WAVEFORM_SOURCE_REUSE AISS_WAVEFORM_PARALLEL_DECODE; do
  if [[ -z "${!_wf_reuse_flag+x}" ]]; then
    _wf_reuse_resolved="unset"
  else
    _wf_reuse_value="${!_wf_reuse_flag}"
    if [[ "$_wf_reuse_value" != "0" && "$_wf_reuse_value" != "1" ]]; then
      echo "${_wf_reuse_flag} must be 0 or 1." >&2
      exit 2
    fi
    WAVEFORM_REUSE_FLAGS_JSON+=",\"${_wf_reuse_flag}\":\"${_wf_reuse_value}\""
    _wf_reuse_resolved="$_wf_reuse_value"
  fi
  [[ -n "$WAVEFORM_REUSE_FLAGS_RESOLVED" ]] && WAVEFORM_REUSE_FLAGS_RESOLVED+=","
  WAVEFORM_REUSE_FLAGS_RESOLVED+="\"${_wf_reuse_flag}\":\"${_wf_reuse_resolved}\""
done

# Project-open waveform A/B lifecycle + host run-identity passthrough (rev12). The
# rev11 driver set AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE and a unique host RUN_ID
# but never forwarded either into the device ENV_JSON, so the designated lifecycle
# run could not execute and every launch derived its in-app run id from the remote
# directory (shared between a cold launch and its warm pair). Forward the lifecycle
# flag plus the unique host run index/id/group/namespace verbatim so the in-app plan
# binds each of the 12 logs to its own launch identity. Each value is a safe token
# (validated below); an unset value is omitted so non-A/B plans stay byte-identical.
PROJECT_OPEN_AB_LIFECYCLE="${AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE:-}"
if [[ -n "$PROJECT_OPEN_AB_LIFECYCLE" && "$PROJECT_OPEN_AB_LIFECYCLE" != "0" && "$PROJECT_OPEN_AB_LIFECYCLE" != "1" ]]; then
  echo "AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE must be 0 or 1." >&2
  exit 2
fi
PROJECT_OPEN_AB_ENV_JSON=""
append_project_open_ab_env() {
  local key="$1" val="$2"
  [[ -z "$val" ]] && return 0
  if [[ "$val" == *[^A-Za-z0-9._:/-]* ]]; then
    echo "$key must be a safe token (A-Za-z0-9._:/-): '$val'" >&2
    exit 2
  fi
  PROJECT_OPEN_AB_ENV_JSON+=",\"${key}\":\"${val}\""
}
append_project_open_ab_env "AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE" "$PROJECT_OPEN_AB_LIFECYCLE"
append_project_open_ab_env "TAPTION_BETA_DEVICE_TEST_HOST_RUN_ID" "${TAPTION_BETA_DEVICE_TEST_HOST_RUN_ID:-}"
append_project_open_ab_env "TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX" "${TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX:-}"
append_project_open_ab_env "TAPTION_BETA_DEVICE_TEST_HOST_GROUP" "${TAPTION_BETA_DEVICE_TEST_HOST_GROUP:-}"
append_project_open_ab_env "TAPTION_BETA_DEVICE_TEST_HOST_NAMESPACE" "${TAPTION_BETA_DEVICE_TEST_HOST_NAMESPACE:-}"

# Testable seam: print the resolved NLE flags (render spine ↔ reactive-body
# label/trace ↔ perf-overhaul consistency; LOD flags show "unset" when omitted)
# and exit before any device work.
if [[ "${PRINT_RESOLVED_NLE_FLAGS:-0}" == "1" ]]; then
  printf '{"AISS_NLE_RENDER_SPINE":"%s","AISS_NLE_REACTIVE_BODY_FLAG_STATE":"%s","AISS_NLE_REACTIVE_BODY_TRACE":"%s","AISS_NLE_PERF_OVERHAUL":"%s","AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING":"%s","STAGE_PAIRED_SUBTITLE":"%s",%s,%s}\n' \
    "$NLE_RENDER_SPINE" "$NLE_REACTIVE_BODY_FLAG_STATE" "$NLE_REACTIVE_BODY_TRACE" "$NLE_PERF_OVERHAUL" "$EDITOR_SUBTITLE_VIEWPORT_WINDOWING" "$STAGE_PAIRED_SUBTITLE" \
    "$NLE_LOD_FLAGS_RESOLVED" "$WAVEFORM_REUSE_FLAGS_RESOLVED"
  exit 0
fi

mkdir -p "$REPORT_DIR" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

LAUNCHED_PID=""
TERMINATE_COMPLETED=0
# Terminate acknowledgement (rev13 gate 5): the ACTUAL host devicectl process
# termination bound to acceptance. `terminated` only when devicectl acknowledges a
# real PID; the in-app `app_will_terminate` marker is NOT host termination.
TERMINATE_RESULT_STATUS="not_attempted"

write_terminate_result_json() {
  python3 - "$TERMINATE_RESULT_JSON" "$TERMINATE_RESULT_STATUS" "${LAUNCHED_PID:-}" \
    "$BUNDLE_ID" "$TERMINATE_AFTER_TEST" <<'PY'
import json, sys
dest, status, pid, bundle_id, required = sys.argv[1:6]
json.dump({
    "status": status,
    "pid": int(pid) if pid.isdigit() else None,
    "bundle_id": bundle_id,
    "required": required == "1",
    "acknowledged": status == "terminated",
}, open(dest, "w"), indent=2)
PY
}

terminate_launched_app() {
  local reason="${1:-exit}"
  if [[ "$TERMINATE_COMPLETED" == "1" ]]; then
    return 0
  fi
  if [[ "$TERMINATE_AFTER_TEST" != "1" ]]; then
    TERMINATE_RESULT_STATUS="not_required"
    write_terminate_result_json
    return 0
  fi
  if [[ -z "$LAUNCHED_PID" ]]; then
    # Required but no PID acknowledgement to terminate — fail closed.
    TERMINATE_COMPLETED=1
    TERMINATE_RESULT_STATUS="pid_missing"
    { echo "reason=$reason"; echo "pid="; echo "bundle_id=$BUNDLE_ID"; echo "status=pid_missing"; } >"$TERMINATE_STATUS_PATH"
    write_terminate_result_json
    return 0
  fi
  TERMINATE_COMPLETED=1
  {
    echo "reason=$reason"
    echo "pid=$LAUNCHED_PID"
    echo "bundle_id=$BUNDLE_ID"
  } >"$TERMINATE_STATUS_PATH"
  if xcrun devicectl device process terminate \
      --device "$DEVICE_ID" \
      --pid "$LAUNCHED_PID" \
      --timeout 12 \
      --json-output "$TERMINATE_JSON_PATH" \
      --log-output "$TERMINATE_LOG_PATH" \
      >/dev/null 2>&1; then
    echo "status=terminated" >>"$TERMINATE_STATUS_PATH"
    TERMINATE_RESULT_STATUS="terminated"
  else
    echo "status=terminate_failed" >>"$TERMINATE_STATUS_PATH"
    echo "terminate failed for pid=$LAUNCHED_PID; see $TERMINATE_LOG_PATH" >>"$TERMINATE_LOG_PATH"
    TERMINATE_RESULT_STATUS="terminate_failed"
  fi
  write_terminate_result_json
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

if [[ "$MEDIA_FILENAME" == *\"* || "$MEDIA_FILENAME" == *\\* || "$PROOF_LOG_FILENAME" == *\"* || "$PROOF_LOG_FILENAME" == *\\* || "$SUBTITLE_FILENAME" == *\"* || "$SUBTITLE_FILENAME" == *\\* || "$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE" == *\"* || "$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE" == *\\* || "$REQUIRED_MEDIA_FILENAME_PREFIX" == *\"* || "$REQUIRED_MEDIA_FILENAME_PREFIX" == *\\* || "$USE_CURRENT_IPAD_VIDEO" == *\"* || "$USE_CURRENT_IPAD_VIDEO" == *\\* || "$WHISPER_MODEL_ID" == *\"* || "$WHISPER_MODEL_ID" == *\\* ]]; then
  echo "MEDIA_FILENAME, SUBTITLE_FILENAME, PROOF_LOG_FILENAME, TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE, REQUIRED_MEDIA_FILENAME_PREFIX, USE_CURRENT_IPAD_VIDEO, and WHISPER_MODEL_ID must not contain quotes or backslashes." >&2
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
  fi
  if ! "${REUSED_REMOTE_REQUIREMENTS[@]}" \
      >"$REPORT_DIR/reused-remote-fixture-preflight.json"; then
    echo "Reused remote fixture preflight failed: $REMOTE_TEST_DIR" >&2
    exit 4
  fi
fi

if [[ "$SKIP_BUILD" != "1" ]]; then
  # Exact-SHA provenance gate (rev14): refuse to build/install a spoofed provenance. The
  # injected commit SHA must be the exact worktree HEAD; a caller TAPTION_BUILD_COMMIT_SHA
  # is honored only when it equals HEAD. The A/B runner forwards the exact HEAD, so a real
  # device build always agrees; a mismatched direct caller fails closed here.
  if [[ -z "$GIT_HEAD_COMMIT_SHA" ]]; then
    echo "Could not resolve git HEAD for exact-SHA provenance; run inside the git worktree." >&2
    exit 2
  fi
  if [[ -n "${TAPTION_BUILD_COMMIT_SHA:-}" && "$TAPTION_BUILD_COMMIT_SHA" != "$GIT_HEAD_COMMIT_SHA" ]]; then
    echo "TAPTION_BUILD_COMMIT_SHA=$TAPTION_BUILD_COMMIT_SHA does not equal git HEAD $GIT_HEAD_COMMIT_SHA; refusing to build a spoofed provenance." >&2
    exit 2
  fi

  if [[ -f "$SOURCE_PACKAGES_PATH/workspace-state.json" ]] && ! awk -v expected="\"path\" : \"$SOURCE_PACKAGES_PATH/artifacts/" '
    /"path" : "\// && index($0, expected) == 0 { invalid = 1 }
    END { exit invalid ? 1 : 0 }
  ' "$SOURCE_PACKAGES_PATH/workspace-state.json"; then
    echo "Resetting stale SourcePackages state under $SOURCE_PACKAGES_PATH" >&2
    rm -rf "$SOURCE_PACKAGES_PATH"
  fi

  run_xcodebuild_quiet "$PACKAGE_RESOLVE_LOG_PATH" \
    -resolvePackageDependencies \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -derivedDataPath "$DERIVED_DATA_PATH"

  run_xcodebuild_quiet "$BUILD_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "platform=iOS,id=$DEVICE_ID" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    "TAPTION_BUILD_COMMIT_SHA=$BUILD_COMMIT_SHA" \
    build
  # `run_xcodebuild_quiet` records the authoritative structured exit_status receipt but
  # Xcode's quiet output may omit its human success trailer. Emit the marker only after the
  # wrapper returned success so the analyzer can require both independent evidence forms.
  printf '\n** BUILD SUCCEEDED **\n' >> "$BUILD_LOG_PATH"

  BUILT_PRODUCTS_DIR="$(read_xcode_build_setting BUILT_PRODUCTS_DIR "$BUILD_SETTINGS_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "platform=iOS,id=$DEVICE_ID" \
    -derivedDataPath "$DERIVED_DATA_PATH")"
  FULL_PRODUCT_NAME="$(read_xcode_build_setting FULL_PRODUCT_NAME "$BUILD_SETTINGS_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "platform=iOS,id=$DEVICE_ID" \
    -derivedDataPath "$DERIVED_DATA_PATH")"
  APP_PATH="$BUILT_PRODUCTS_DIR/$FULL_PRODUCT_NAME"

  # rev19: capture the RAW structured install receipt (--json-output) so the analyzer can
  # verify the parsed successful outcome, the exact device, the installed bundle id and the
  # installation path — a non-empty text log is not proof of a successful install.
  xcrun devicectl device install app --device "$DEVICE_ID" \
    --json-output "$INSTALL_JSON_PATH" "$APP_PATH" >"$INSTALL_LOG_PATH" 2>&1

  # Installed-app readback after the single install (rev13 gate 3): PARSE the
  # devicectl JSON and require the bundle id AND, when the expectations are set, the
  # EXACT version and bundleVersion — not a mere substring grep, which a stale build
  # of any version would satisfy. The parsed values are persisted so the manifest
  # and analyzer carry the real installed identity, not a present-only boolean.
  if xcrun devicectl device info apps \
      --device "$DEVICE_ID" \
      --json-output "$INSTALLED_APP_READBACK_JSON" \
      >"$INSTALLED_APP_READBACK_LOG" 2>&1; then
    if ! python3 "$ROOT_DIR/Scripts/parse_installed_app_readback.py" \
        --readback "$INSTALLED_APP_READBACK_JSON" \
        --bundle-id "$BUNDLE_ID" \
        --expected-version "$EXPECTED_APP_VERSION" \
        --expected-build "$EXPECTED_APP_BUILD" \
        --out "$INSTALLED_APP_READBACK_PARSED_JSON" \
        >>"$INSTALLED_APP_READBACK_LOG" 2>&1; then
      echo "Installed-app readback did not match $BUNDLE_ID $EXPECTED_APP_VERSION ($EXPECTED_APP_BUILD); see $INSTALLED_APP_READBACK_LOG" >&2
      exit 7
    fi
  else
    echo "Installed-app readback failed after install; see $INSTALLED_APP_READBACK_LOG" >&2
    exit 7
  fi
fi

STAGING_DIR="$REPORT_DIR/staging"
mkdir -p "$STAGING_DIR/test"
if [[ "$SKIP_MEDIA_COPY" == "1" ]]; then
  printf 'reused_remote_test_dir=%s\n' "$REMOTE_TEST_DIR" >"$STAGING_DIR/reused-remote-test-dir.txt"
elif [[ "$USE_CURRENT_IPAD_VIDEO" == "1" ]]; then
  printf 'use_current_ipad_video=1\n' >"$STAGING_DIR/test/current-ipad-video-request.txt"
else
  cp "$MEDIA_PATH" "$STAGING_DIR/test/$MEDIA_FILENAME"
fi
if [[ "$SKIP_MEDIA_COPY" != "1" && "$STAGE_PAIRED_SUBTITLE" == "1" ]]; then
  if [[ -n "$SUBTITLE_PATH" ]]; then
    if [[ ! -f "$SUBTITLE_PATH" ]]; then
      echo "SUBTITLE_PATH does not exist: $SUBTITLE_PATH" >&2
      exit 2
    fi
    cp "$SUBTITLE_PATH" "$STAGING_DIR/test/$SUBTITLE_FILENAME"
  elif [[ "$STAGE_DENSE_SUBTITLE" == "1" ]]; then
    python3 - "$STAGING_DIR/test/$SUBTITLE_FILENAME" "$DENSE_SUBTITLE_COUNT" <<'PY'
from pathlib import Path
import sys

def timestamp(seconds: float) -> str:
    millis = int(round(seconds * 1000))
    hours, remainder = divmod(millis, 3_600_000)
    minutes, remainder = divmod(remainder, 60_000)
    secs, ms = divmod(remainder, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d},{ms:03d}"

path = Path(sys.argv[1])
count = max(1, int(sys.argv[2]))
rows = []
for index in range(count):
    start = index * 0.45
    end = start + 0.32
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

if device_is_locked; then
  echo "device locked after media copy; unlock the device and rerun with SKIP_BUILD=1. lock log: $REPORT_DIR/device-lock-state.log" >&2
  exit 3
fi

ENV_JSON=$(printf '{"AISS_DEBUG_PREMIUM_OVERRIDE":"premium","AISS_FORCE_LAUNCH_AD_MODE":"0","AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION":"%s","AISS_FORCE_NLE_MULTICLIP_FIXTURE":"%s","AISS_FORCE_VIDEO_ANALYSIS_POPUP":"%s","AISS_PREVIEW_PROXY_MAX_WIDTH":"%s","AISS_NLE_RENDER_SPINE":"%s","AISS_NLE_REACTIVE_BODY_TRACE":"%s","AISS_NLE_REACTIVE_BODY_FLAG_STATE":"%s","AISS_NLE_PERF_OVERHAUL":"%s","AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING":"%s"%s%s%s%s,"TAPTION_KEYBOARD_LIFECYCLE_TRACE":"%s","TAPTION_BETA_DEVICE_TEST":"1","TAPTION_BETA_DEVICE_TEST_PLAN":"%s","TAPTION_BETA_DEVICE_TEST_MODEL_ID":"%s","TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC":"%s","TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME":"%s","TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME":"%s","TAPTION_BETA_DEVICE_TEST_LOG_FILENAME":"%s","TAPTION_BETA_DEVICE_TEST_DIRECTORY":"%s","TAPTION_BETA_DEVICE_TEST_DURATION":"%s","TAPTION_BETA_DEVICE_TEST_PLAY_SECONDS":"%s","TAPTION_BETA_DEVICE_TEST_START_DELAY":"%s","TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS":"%s","TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS":"%s","TAPTION_BETA_DEVICE_TEST_FORCE_MAGNET_SNAPPING":"%s","TAPTION_BETA_DEVICE_TEST_TEXT_VISIBLE_ZOOM_SCALE":"%s","TAPTION_BETA_DEVICE_TEST_REQUIRED_MEDIA_FILENAME_PREFIX":"%s","TAPTION_BETA_DEVICE_TEST_REQUIRED_INTERFACE_ORIENTATION":"%s","TAPTION_BETA_DEVICE_TEST_USE_CURRENT_VIDEO":"%s","TAPTION_BETA_DEVICE_TEST_STT_PLAYBACK_DURING_RECOGNITION":"%s","TAPTION_BETA_DEVICE_TEST_STT2_MODE":"%s","TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE":"%s"}' "$FORCE_SOFTWARE_KEYBOARD_ORIENTATION" "$FORCE_NLE_MULTICLIP_FIXTURE" "$FORCE_VIDEO_ANALYSIS_POPUP" "${AISS_PREVIEW_PROXY_MAX_WIDTH:-}" "$NLE_RENDER_SPINE" "$NLE_REACTIVE_BODY_TRACE" "$NLE_REACTIVE_BODY_FLAG_STATE" "$NLE_PERF_OVERHAUL" "$EDITOR_SUBTITLE_VIEWPORT_WINDOWING" "$NLE_LOD_FLAGS_JSON" "$RESOURCE_STAGE_FLAGS_JSON" "$WAVEFORM_REUSE_FLAGS_JSON" "$PROJECT_OPEN_AB_ENV_JSON" "$KEYBOARD_LIFECYCLE_TRACE" "$TEST_PLAN" "$WHISPER_MODEL_ID" "$EXPECTED_CODEC" "$MEDIA_FILENAME" "$SUBTITLE_FILENAME" "$PROOF_LOG_FILENAME" "$REMOTE_TEST_DIR" "$DURATION_SECONDS" "$PLAYBACK_SECONDS" "$START_DELAY_SECONDS" "$STT_PREWARM_DELAY_SECONDS" "$VISUAL_SNAPSHOTS" "$FORCE_MAGNET_SNAPPING" "$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE" "$REQUIRED_MEDIA_FILENAME_PREFIX" "$REQUIRED_INTERFACE_ORIENTATION" "$USE_CURRENT_IPAD_VIDEO" "$STT_PLAYBACK_DURING_RECOGNITION" "$STT2_MODE" "$DEBUG_AV_ONLY_CPU_PROBE")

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

REMOTE_LOG_PATH="$REMOTE_TEST_DIR/$PROOF_LOG_FILENAME"
COLLECT_DIR="$REPORT_DIR/collected"
mkdir -p "$COLLECT_DIR"
COLLECTED_LOG_PATH="$COLLECT_DIR/$PROOF_LOG_FILENAME"

status="timeout"
elapsed=0
while [[ "$elapsed" -le "$PROOF_TIMEOUT_SECONDS" ]]; do
  rm -rf "$COLLECT_DIR"/*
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
rm -rf "$OUTPUT_COPY_DIR"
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

  rm -f "$stdout_path" "$stderr_path" "$json_path" "$destination_path" "$destination_path.stable"
  while (( attempt <= AUTOMATION_LOG_COPY_RETRIES )); do
    echo "attempt=$attempt source=$source_path" >>"$stdout_path"
    rm -f "$destination_path"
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
          rm -f "$destination_path.stable"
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
            rm -f "$destination_path.stable"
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
echo "terminate_result=$TERMINATE_RESULT_JSON"

# Execution-result artifact (rev13 gate 7): what this launch ACTUALLY did, so the
# manifest/analyzer enforce the real 12-run topology (one build/install, 11 skips,
# cold stages media, warm reuses) instead of trusting requested plan metadata.
_built=0; _installed=0
if [[ "$SKIP_BUILD" != "1" ]]; then _built=1; _installed=1; fi
_staged_media=0
if [[ "$SKIP_MEDIA_COPY" != "1" ]]; then _staged_media=1; fi
python3 - "$EXECUTION_RESULT_JSON" "$_built" "$_installed" "$_staged_media" \
  "$SKIP_BUILD" "$SKIP_MEDIA_COPY" "$REMOTE_TEST_DIR" <<'PY'
import json, sys
dest, built, installed, staged, skip_build, skip_media, remote = sys.argv[1:8]
json.dump({
    "built": built == "1", "installed": installed == "1",
    "staged_media": staged == "1",
    "skip_build": skip_build == "1", "skip_media_copy": skip_media == "1",
    "remote_test_dir": remote,
}, open(dest, "w"), indent=2)
PY
echo "execution_result=$EXECUTION_RESULT_JSON"

# Fail closed (rev13 gate 5): host termination bound to acceptance. When the run
# required termination but devicectl never acknowledged a real PID kill, the run
# fails rather than trusting the in-app release marker.
if [[ "$TERMINATE_AFTER_TEST" == "1" && "$TERMINATE_RESULT_STATUS" != "terminated" ]]; then
  echo "host process termination not acknowledged (status=$TERMINATE_RESULT_STATUS); see $TERMINATE_JSON_PATH" >&2
  exit 8
fi

if [[ "$status" != "completed" ]]; then
  exit 1
fi
