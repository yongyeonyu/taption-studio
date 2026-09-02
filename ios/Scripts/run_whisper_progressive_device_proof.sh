#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="${SCHEME:-Taption}"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-com.taption.studio}"
MEDIA_PATH="${MEDIA_PATH:-/tmp/taption-heydealer-first180s.mp4}"
MEDIA_FILENAME="${MEDIA_FILENAME:-$(basename "$MEDIA_PATH")}"
PROOF_LOCALE="${PROOF_LOCALE:-${LOCALE:-ko-KR}}"
PROOF_LANGUAGE_CODE="${PROOF_LANGUAGE_CODE:-${LANGUAGE_CODE:-${PROOF_LOCALE%%[-_]*}}}"
PROOF_CLIP_ID="${PROOF_CLIP_ID:-${MEDIA_FILENAME%.*}}"
PROOF_MEDIA_OWNERSHIP="${PROOF_MEDIA_OWNERSHIP:-}"
PROOF_MODEL_ID="${PROOF_MODEL_ID:-${MODEL_ID:-small_multilingual}}"
PROOF_STT2_MODEL_ID="${PROOF_STT2_MODEL_ID:-${STT2_MODEL_ID:-large_v3_turbo_stt2}}"
PROOF_PREPROCESSING_MODE="${PROOF_PREPROCESSING_MODE:-${AUDIO_PREPROCESSING_MODE:-denoise_plus_clear_voice}}"
PROOF_VAD_POLICY="${PROOF_VAD_POLICY:-${VAD_POLICY:-overlap_merge}}"
DURATION_SECONDS="${DURATION_SECONDS:-60}"
WINDOW_SECONDS="${WINDOW_SECONDS:-180}"
WINDOW_STRATEGY="${WINDOW_STRATEGY:-adaptive_window}"
SIMULATE_EDIT="${SIMULATE_EDIT:-1}"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)}"
PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-whisper-progressive-proof-$RUN_ID.jsonl}"
PROOF_LOG_BASENAME="${PROOF_LOG_FILENAME%.jsonl}"
PROOF_HYPOTHESIS_TRANSCRIPT_FILENAME="${PROOF_HYPOTHESIS_TRANSCRIPT_FILENAME:-$PROOF_LOG_BASENAME-hypothesis.txt}"
PROOF_HYPOTHESIS_TIMED_TRANSCRIPT_FILENAME="${PROOF_HYPOTHESIS_TIMED_TRANSCRIPT_FILENAME:-$PROOF_LOG_BASENAME-hypothesis-timed.json}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/WhisperProgressiveProof/$RUN_ID}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/WhisperProgressiveProofDerivedData}"
SOURCE_PACKAGES_PATH="$DERIVED_DATA_PATH/SourcePackages"
PACKAGE_RESOLVE_LOG_PATH="$REPORT_DIR/device-package-resolve.log"
BUILD_LOG_PATH="$REPORT_DIR/device-build.log"
BUILD_SETTINGS_LOG_PATH="$REPORT_DIR/device-build-settings.log"
INSTALL_LOG_PATH="$REPORT_DIR/device-install.log"
LAUNCH_LOG_PATH="$REPORT_DIR/device-launch.log"
LAUNCH_JSON_PATH="$REPORT_DIR/device-launch.json"
TERMINATE_LOG_PATH="$REPORT_DIR/device-terminate.log"
TERMINATE_JSON_PATH="$REPORT_DIR/device-terminate.json"
TERMINATE_STATUS_PATH="$REPORT_DIR/device-terminate-status.txt"
COPY_MEDIA_LOG_PATH="$REPORT_DIR/device-copy-media.log"
COPY_MEDIA_JSON_PATH="$REPORT_DIR/device-copy-media.json"
PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-300}"
PROOF_POLL_SECONDS="${PROOF_POLL_SECONDS:-5}"
PROOF_LOG_COPY_TIMEOUT_SECONDS="${PROOF_LOG_COPY_TIMEOUT_SECONDS:-12}"
TERMINATE_AFTER_TEST="${TERMINATE_AFTER_TEST:-1}"
PREWARM_BEFORE_TIMER="${PREWARM_BEFORE_TIMER:-1}"
PROOF_CANCEL_AFTER_VISIBLE_DRAFT="${PROOF_CANCEL_AFTER_VISIBLE_DRAFT:-0}"
PROOF_EXPECT_CANCELLED="${PROOF_EXPECT_CANCELLED:-0}"
PROOF_STT2_CANDIDATE_ENABLED="${PROOF_STT2_CANDIDATE_ENABLED:-0}"
PROOF_EXECUTE_STT2_CANDIDATE="${PROOF_EXECUTE_STT2_CANDIDATE:-0}"
REQUIRE_PLAYBACK_EDIT_MEASURED="${REQUIRE_PLAYBACK_EDIT_MEASURED:-0}"
REQUIRE_RESOURCE_GOVERNOR_THROTTLE_DURING_RECOGNITION="${REQUIRE_RESOURCE_GOVERNOR_THROTTLE_DURING_RECOGNITION:-0}"
REQUIRE_SUBTITLE_PATCH_PUBLISH="${REQUIRE_SUBTITLE_PATCH_PUBLISH:-0}"
REQUIRE_EDIT_ACTIVE_RESOURCE_GOVERNOR="${REQUIRE_EDIT_ACTIVE_RESOURCE_GOVERNOR:-0}"
REQUIRE_MEMORY_PRESSURE_RESOURCE_GOVERNOR="${REQUIRE_MEMORY_PRESSURE_RESOURCE_GOVERNOR:-0}"
REQUIRE_WHISPERKIT_RUNTIME_CACHE_RELEASE_UNDER_MEMORY_PRESSURE="${REQUIRE_WHISPERKIT_RUNTIME_CACHE_RELEASE_UNDER_MEMORY_PRESSURE:-0}"
REQUIRE_STT2_CANDIDATE_EXECUTED="${REQUIRE_STT2_CANDIDATE_EXECUTED:-0}"
REQUIRE_CONNECTED_DEVICE_RESOURCE_PROOF="${REQUIRE_CONNECTED_DEVICE_RESOURCE_PROOF:-0}"
REQUIRE_CONNECTED_DEVICE_MEMORY_PRESSURE_EVIDENCE="${REQUIRE_CONNECTED_DEVICE_MEMORY_PRESSURE_EVIDENCE:-0}"
REQUIRE_VAD_RUNTIME_EVIDENCE="${REQUIRE_VAD_RUNTIME_EVIDENCE:-0}"
REQUIRE_HIGH_TIER_FINAL_ASSEMBLY_SELECTION_PROOF="${REQUIRE_HIGH_TIER_FINAL_ASSEMBLY_SELECTION_PROOF:-0}"
REQUIRE_MODEL_INSTALL_CHECKSUM_CACHE_HIT="${REQUIRE_MODEL_INSTALL_CHECKSUM_CACHE_HIT:-0}"
REQUIRE_MODEL_INSTALL_MANIFEST_FIELDS="${REQUIRE_MODEL_INSTALL_MANIFEST_FIELDS:-0}"
MAX_FIRST_VISIBLE_DRAFT_LATENCY_SEC="${MAX_FIRST_VISIBLE_DRAFT_LATENCY_SEC:-12}"
MAX_RECOGNITION_FIRST_VISIBLE_DRAFT_LATENCY_SEC="${MAX_RECOGNITION_FIRST_VISIBLE_DRAFT_LATENCY_SEC:-8}"
MAX_PLACEHOLDER_LATENCY_SEC="${MAX_PLACEHOLDER_LATENCY_SEC:-0.25}"
MAX_EDIT_RESPONSIVENESS_P95_MS="${MAX_EDIT_RESPONSIVENESS_P95_MS:-}"
MAX_SEEK_RESPONSIVENESS_P95_MS="${MAX_SEEK_RESPONSIVENESS_P95_MS:-}"
MAX_PLAYBACK_TOGGLE_RESPONSIVENESS_P95_MS="${MAX_PLAYBACK_TOGGLE_RESPONSIVENESS_P95_MS:-}"
MAX_PLAYBACK_TOGGLE_START_COMMAND_P95_MS="${MAX_PLAYBACK_TOGGLE_START_COMMAND_P95_MS:-}"
MAX_SNAPSHOT_MAIN_ACTOR_PUBLISH_MS="${MAX_SNAPSHOT_MAIN_ACTOR_PUBLISH_MS:-}"
MAX_MAIN_ACTOR_HEARTBEAT_P95_MS="${MAX_MAIN_ACTOR_HEARTBEAT_P95_MS:-}"
MAX_MAIN_ACTOR_HEARTBEAT_MAX_MS="${MAX_MAIN_ACTOR_HEARTBEAT_MAX_MS:-}"
MAX_MEMORY_PRESSURE_STAGE="${MAX_MEMORY_PRESSURE_STAGE:-}"

mkdir -p "$REPORT_DIR" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

LAUNCHED_PID=""
TERMINATE_COMPLETED=0

terminate_launched_app() {
  local reason="${1:-exit}"
  if [[ "$TERMINATE_AFTER_TEST" != "1" || -z "$LAUNCHED_PID" || "$TERMINATE_COMPLETED" == "1" ]]; then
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
  echo "Run again with DEVICE_ID=<device-id> Scripts/run_whisper_progressive_device_proof.sh" >&2
  exit 2
fi

if [[ ! -f "$MEDIA_PATH" ]]; then
  echo "MEDIA_PATH does not exist: $MEDIA_PATH" >&2
  exit 2
fi

case "$PROOF_VAD_POLICY" in
  disabled|raw|overlap_merge) ;;
  *)
    echo "PROOF_VAD_POLICY must be one of: disabled, raw, overlap_merge" >&2
    exit 2
    ;;
esac

if [[ "$MEDIA_FILENAME" == *\"* || "$MEDIA_FILENAME" == *\\* || "$PROOF_LOG_FILENAME" == *\"* || "$PROOF_LOG_FILENAME" == *\\* || "$PROOF_HYPOTHESIS_TRANSCRIPT_FILENAME" == *\"* || "$PROOF_HYPOTHESIS_TRANSCRIPT_FILENAME" == *\\* || "$PROOF_HYPOTHESIS_TIMED_TRANSCRIPT_FILENAME" == *\"* || "$PROOF_HYPOTHESIS_TIMED_TRANSCRIPT_FILENAME" == *\\* || "$WINDOW_STRATEGY" == *\"* || "$WINDOW_STRATEGY" == *\\* || "$PROOF_LOCALE" == *\"* || "$PROOF_LOCALE" == *\\* || "$PROOF_LANGUAGE_CODE" == *\"* || "$PROOF_LANGUAGE_CODE" == *\\* || "$PROOF_CLIP_ID" == *\"* || "$PROOF_CLIP_ID" == *\\* || "$PROOF_MEDIA_OWNERSHIP" == *\"* || "$PROOF_MEDIA_OWNERSHIP" == *\\* || "$PROOF_MODEL_ID" == *\"* || "$PROOF_MODEL_ID" == *\\* || "$PROOF_STT2_MODEL_ID" == *\"* || "$PROOF_STT2_MODEL_ID" == *\\* || "$PROOF_PREPROCESSING_MODE" == *\"* || "$PROOF_PREPROCESSING_MODE" == *\\* || "$PROOF_VAD_POLICY" == *\"* || "$PROOF_VAD_POLICY" == *\\* || "$PROOF_CANCEL_AFTER_VISIBLE_DRAFT" == *\"* || "$PROOF_CANCEL_AFTER_VISIBLE_DRAFT" == *\\* || "$PROOF_STT2_CANDIDATE_ENABLED" == *\"* || "$PROOF_STT2_CANDIDATE_ENABLED" == *\\* || "$PROOF_EXECUTE_STT2_CANDIDATE" == *\"* || "$PROOF_EXECUTE_STT2_CANDIDATE" == *\\* || "$RUN_ID" == *\"* || "$RUN_ID" == *\\* ]]; then
  echo "MEDIA_FILENAME, PROOF_LOG_FILENAME, transcript filenames, WINDOW_STRATEGY, PROOF_LOCALE, PROOF_LANGUAGE_CODE, PROOF_CLIP_ID, PROOF_MEDIA_OWNERSHIP, PROOF_MODEL_ID, PROOF_STT2_MODEL_ID, PROOF_PREPROCESSING_MODE, PROOF_VAD_POLICY, PROOF_CANCEL_AFTER_VISIBLE_DRAFT, PROOF_STT2_CANDIDATE_ENABLED, PROOF_EXECUTE_STT2_CANDIDATE, and RUN_ID must not contain quotes or backslashes." >&2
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

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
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
    build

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

  xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" >"$INSTALL_LOG_PATH" 2>&1
fi

STAGING_DIR="$REPORT_DIR/staging"
mkdir -p "$STAGING_DIR/WhisperProof"
cp "$MEDIA_PATH" "$STAGING_DIR/WhisperProof/$MEDIA_FILENAME"
MEDIA_SHA256="$(shasum -a 256 "$MEDIA_PATH" | awk '{print $1}')"
MEDIA_BYTE_COUNT="$(wc -c <"$MEDIA_PATH" | tr -d '[:space:]')"

xcrun devicectl device copy to \
  --device "$DEVICE_ID" \
  --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" \
  --source "$STAGING_DIR" \
  --destination "Documents" \
  --json-output "$COPY_MEDIA_JSON_PATH" \
  --log-output "$COPY_MEDIA_LOG_PATH" >/dev/null

if device_is_locked; then
  echo "device locked after media copy; unlock the device and rerun with SKIP_BUILD=1. lock log: $REPORT_DIR/device-lock-state.log" >&2
  exit 3
fi

ENV_JSON=$(printf '{"AISS_DEBUG_PREMIUM_OVERRIDE":"premium","AISS_FORCE_LAUNCH_AD_MODE":"0","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF":"1","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_FILENAME":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_SHA256":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_BYTE_COUNT":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_OWNERSHIP":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LOCALE":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LANGUAGE_CODE":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_CLIP_ID":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MODEL_ID":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_STT2_MODEL_ID":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_PREPROCESSING_MODE":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_VAD_POLICY":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_RUN_ID":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LOG_FILENAME":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_DURATION":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_WINDOW":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_WINDOW_STRATEGY":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_SIMULATE_EDIT":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_PREWARM_BEFORE_TIMER":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_CANCEL_AFTER_VISIBLE_DRAFT":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_STT2_CANDIDATE_ENABLED":"%s","TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_EXECUTE_STT2_CANDIDATE":"%s"}' "$MEDIA_FILENAME" "$MEDIA_SHA256" "$MEDIA_BYTE_COUNT" "$PROOF_MEDIA_OWNERSHIP" "$PROOF_LOCALE" "$PROOF_LANGUAGE_CODE" "$PROOF_CLIP_ID" "$PROOF_MODEL_ID" "$PROOF_STT2_MODEL_ID" "$PROOF_PREPROCESSING_MODE" "$PROOF_VAD_POLICY" "$RUN_ID" "$PROOF_LOG_FILENAME" "$DURATION_SECONDS" "$WINDOW_SECONDS" "$WINDOW_STRATEGY" "$SIMULATE_EDIT" "$PREWARM_BEFORE_TIMER" "$PROOF_CANCEL_AFTER_VISIBLE_DRAFT" "$PROOF_STT2_CANDIDATE_ENABLED" "$PROOF_EXECUTE_STT2_CANDIDATE")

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

REMOTE_LOG_PATH="Documents/WhisperProof/$PROOF_LOG_FILENAME"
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
      if grep -q "whisper_progressive_proof_completed" "$REPORT_DIR/$PROOF_LOG_FILENAME"; then
        status="completed"
        break
      fi
      if grep -q "whisper_progressive_proof_cancelled" "$REPORT_DIR/$PROOF_LOG_FILENAME"; then
        status="cancelled"
        break
      fi
      if grep -q "whisper_progressive_proof_failed" "$REPORT_DIR/$PROOF_LOG_FILENAME"; then
        status="failed"
        break
      fi
    fi
  fi
  sleep "$PROOF_POLL_SECONDS"
  elapsed=$((elapsed + PROOF_POLL_SECONDS))
done

snapshot_count=0
if [[ -f "$REPORT_DIR/$PROOF_LOG_FILENAME" ]]; then
  snapshot_count="$(grep -c "whisper_progressive_review_snapshot" "$REPORT_DIR/$PROOF_LOG_FILENAME" || true)"
fi

copy_optional_proof_artifact() {
  local filename="$1"
  local label="$2"
  local remote_path="Documents/WhisperProof/$filename"
  local destination_path="$REPORT_DIR/$filename"
  if xcrun devicectl device copy from \
    --timeout "$PROOF_LOG_COPY_TIMEOUT_SECONDS" \
    --device "$DEVICE_ID" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --source "$remote_path" \
    --destination "$destination_path" \
    >"$REPORT_DIR/device-copy-$label.out" 2>"$REPORT_DIR/device-copy-$label.err"; then
    if [[ -f "$destination_path" ]]; then
      local digest
      digest="$(shasum -a 256 "$destination_path" | awk '{print $1}')"
      echo "$label=$destination_path"
      echo "${label}_sha256=$digest"
    fi
  fi
}

if [[ "$status" == "completed" ]]; then
  copy_optional_proof_artifact "$PROOF_HYPOTHESIS_TRANSCRIPT_FILENAME" "hypothesis_transcript"
  copy_optional_proof_artifact "$PROOF_HYPOTHESIS_TIMED_TRANSCRIPT_FILENAME" "hypothesis_timed_transcript"
fi

run_progressive_analyzer() {
  local analyzer_args=()
  if [[ -n "${PROGRESSIVE_ANALYZER_ARGS:-}" ]]; then
    # shellcheck disable=SC2206
    analyzer_args=($PROGRESSIVE_ANALYZER_ARGS)
  elif [[ "$SIMULATE_EDIT" == "1" ]]; then
    analyzer_args=(
      --require-ok
      --require-user-edit-simulated
      --require-edit-during-active-stream
      --require-later-protected-snapshot
      --require-final-protected-row
      --require-edited-text-hash-match
      --require-progress-visible
      --require-one-line-clean
      --require-placeholder-timeline
      --min-snapshot-count 1
      --min-progressive-update-count 1
      --max-placeholder-latency-sec "$MAX_PLACEHOLDER_LATENCY_SEC"
      --max-first-visible-draft-latency-sec "$MAX_FIRST_VISIBLE_DRAFT_LATENCY_SEC"
      --max-recognition-first-visible-draft-latency-sec "$MAX_RECOGNITION_FIRST_VISIBLE_DRAFT_LATENCY_SEC"
    )
  else
    analyzer_args=(
      --require-ok
      --require-progress-visible
      --require-one-line-clean
      --min-snapshot-count 1
      --require-placeholder-timeline
      --max-placeholder-latency-sec "$MAX_PLACEHOLDER_LATENCY_SEC"
      --max-first-visible-draft-latency-sec "$MAX_FIRST_VISIBLE_DRAFT_LATENCY_SEC"
      --max-recognition-first-visible-draft-latency-sec "$MAX_RECOGNITION_FIRST_VISIBLE_DRAFT_LATENCY_SEC"
    )
  fi
  if [[ "$REQUIRE_SUBTITLE_PATCH_PUBLISH" == "1" ]]; then
    analyzer_args+=(--require-subtitle-patch-publish)
  fi
  if [[ "$REQUIRE_PLAYBACK_EDIT_MEASURED" == "1" ]]; then
    analyzer_args+=(--require-playback-edit-measured)
  fi
  if [[ -n "$MAX_EDIT_RESPONSIVENESS_P95_MS" ]]; then
    analyzer_args+=(--max-edit-responsiveness-p95-ms "$MAX_EDIT_RESPONSIVENESS_P95_MS")
  fi
  if [[ -n "$MAX_SEEK_RESPONSIVENESS_P95_MS" ]]; then
    analyzer_args+=(--max-seek-responsiveness-p95-ms "$MAX_SEEK_RESPONSIVENESS_P95_MS")
  fi
  if [[ -n "$MAX_PLAYBACK_TOGGLE_RESPONSIVENESS_P95_MS" ]]; then
    analyzer_args+=(--max-playback-toggle-responsiveness-p95-ms "$MAX_PLAYBACK_TOGGLE_RESPONSIVENESS_P95_MS")
  fi
  if [[ -n "$MAX_PLAYBACK_TOGGLE_START_COMMAND_P95_MS" ]]; then
    analyzer_args+=(--max-playback-toggle-start-command-p95-ms "$MAX_PLAYBACK_TOGGLE_START_COMMAND_P95_MS")
  fi
  if [[ -n "$MAX_SNAPSHOT_MAIN_ACTOR_PUBLISH_MS" ]]; then
    analyzer_args+=(--max-snapshot-main-actor-publish-ms "$MAX_SNAPSHOT_MAIN_ACTOR_PUBLISH_MS")
  fi
  if [[ -n "$MAX_MAIN_ACTOR_HEARTBEAT_P95_MS" ]]; then
    analyzer_args+=(--max-main-actor-heartbeat-p95-ms "$MAX_MAIN_ACTOR_HEARTBEAT_P95_MS")
  fi
  if [[ -n "$MAX_MAIN_ACTOR_HEARTBEAT_MAX_MS" ]]; then
    analyzer_args+=(--max-main-actor-heartbeat-max-ms "$MAX_MAIN_ACTOR_HEARTBEAT_MAX_MS")
  fi
  if [[ -n "$MAX_MEMORY_PRESSURE_STAGE" ]]; then
    analyzer_args+=(--max-memory-pressure-stage "$MAX_MEMORY_PRESSURE_STAGE")
  fi
  if [[ "$REQUIRE_RESOURCE_GOVERNOR_THROTTLE_DURING_RECOGNITION" == "1" ]]; then
    analyzer_args+=(--require-resource-governor-throttle-during-recognition)
  fi
  if [[ "$REQUIRE_EDIT_ACTIVE_RESOURCE_GOVERNOR" == "1" ]]; then
    analyzer_args+=(--require-edit-active-resource-governor)
  fi
  if [[ "$REQUIRE_MEMORY_PRESSURE_RESOURCE_GOVERNOR" == "1" ]]; then
    analyzer_args+=(--require-memory-pressure-resource-governor)
  fi
  if [[ "$REQUIRE_WHISPERKIT_RUNTIME_CACHE_RELEASE_UNDER_MEMORY_PRESSURE" == "1" ]]; then
    analyzer_args+=(--require-whisperkit-runtime-cache-release-under-memory-pressure)
  fi
  if [[ "$REQUIRE_STT2_CANDIDATE_EXECUTED" == "1" ]]; then
    analyzer_args+=(--require-stt2-candidate-executed)
  fi
  if [[ "$REQUIRE_CONNECTED_DEVICE_RESOURCE_PROOF" == "1" ]]; then
    analyzer_args+=(--require-connected-device-resource-proof)
  fi
  if [[ "$REQUIRE_CONNECTED_DEVICE_MEMORY_PRESSURE_EVIDENCE" == "1" ]]; then
    analyzer_args+=(--require-connected-device-memory-pressure-evidence)
  fi
  if [[ "$REQUIRE_VAD_RUNTIME_EVIDENCE" == "1" ]]; then
    analyzer_args+=(--require-vad-runtime-evidence)
  fi
  if [[ "$REQUIRE_HIGH_TIER_FINAL_ASSEMBLY_SELECTION_PROOF" == "1" ]]; then
    analyzer_args+=(--require-high-tier-final-assembly-selection-proof)
  fi
  if [[ "$REQUIRE_MODEL_INSTALL_CHECKSUM_CACHE_HIT" == "1" ]]; then
    analyzer_args+=(--require-model-install-checksum-cache-hit)
  fi
  if [[ "$REQUIRE_MODEL_INSTALL_MANIFEST_FIELDS" == "1" ]]; then
    analyzer_args+=(--require-model-install-manifest-fields)
  fi
  analyzer_args+=(--expect-vad-policy "$PROOF_VAD_POLICY")

  python3 "$ROOT_DIR/Scripts/analyze_whisper_progressive_proof.py" \
    --log "$REPORT_DIR/$PROOF_LOG_FILENAME" \
    --summary "$REPORT_DIR/whisper-progressive-proof-analysis.json" \
    "${analyzer_args[@]}"
  echo "analysis=$REPORT_DIR/whisper-progressive-proof-analysis.json"
}

echo "report=$REPORT_DIR"
echo "status=$status"
echo "snapshot_count=$snapshot_count"
echo "proof_log=$REPORT_DIR/$PROOF_LOG_FILENAME"
if [[ "$status" == "completed" && -f "$REPORT_DIR/$PROOF_LOG_FILENAME" ]]; then
  run_progressive_analyzer
fi
terminate_launched_app "after_test"
echo "terminate_status=$TERMINATE_STATUS_PATH"

if [[ "$status" != "completed" && ! ( "$PROOF_EXPECT_CANCELLED" == "1" && "$status" == "cancelled" ) ]]; then
  exit 1
fi
