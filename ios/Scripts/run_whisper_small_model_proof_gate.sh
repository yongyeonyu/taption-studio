#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$IOS_ROOT/.." && pwd)"

BUNDLE_ID="${BUNDLE_ID:-com.taption.app}"
DEVICE_ID="${DEVICE_ID:-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E}"
PROXY_PATH="${PROXY_PATH:-/tmp/taption-heydealer-first180s.mp4}"
PROXY_FILENAME="${PROXY_FILENAME:-taption-heydealer-first180s.mp4}"
PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-1800}"
POLL_SECONDS="${POLL_SECONDS:-20}"
RUN_ID="${RUN_ID:-$(date -u '+%Y%m%dT%H%M%SZ')}"
REPORT_DIR="${REPORT_DIR:-$IOS_ROOT/Reports/WhisperProof/$RUN_ID}"
LOCAL_PAYLOAD_DIR="$REPORT_DIR/payload/WhisperProof"
PROOF_LOG_NAME="${PROOF_LOG_NAME:-whisper-device-proof.jsonl}"
PROOF_LOG_LOCAL="$REPORT_DIR/$PROOF_LOG_NAME"

source "$SCRIPT_DIR/lib/xcode_logging.sh"

mkdir -p "$REPORT_DIR" "$LOCAL_PAYLOAD_DIR"

find_heydealer_source() {
  if [[ -n "${SOURCE_VIDEO:-}" ]]; then
    printf '%s\n' "$SOURCE_VIDEO"
    return 0
  fi

  find /Volumes/photo/22_* -path '*20260209*' -type f -name '*.MP4' 2>/dev/null |
    rg '헤이딜러_최종\.MP4$' |
    head -1 || true
}

ensure_proxy() {
  if [[ -s "$PROXY_PATH" ]]; then
    return 0
  fi

  local source_video
  source_video="$(find_heydealer_source)"
  if [[ -z "$source_video" || ! -f "$source_video" ]]; then
    echo "HeyDealer source video not found. Set SOURCE_VIDEO=/path/to/video.mp4." >&2
    return 1
  fi

  ffmpeg -y -v error \
    -t 180 \
    -i "$source_video" \
    -map 0:v:0 \
    -map 0:a:0 \
    -vf 'scale=640:-2' \
    -c:v libx264 \
    -preset ultrafast \
    -crf 30 \
    -c:a aac \
    -b:a 96k \
    "$PROXY_PATH"
}

copy_proxy_payload() {
  rm -rf "$REPORT_DIR/payload"
  mkdir -p "$LOCAL_PAYLOAD_DIR"
  cp "$PROXY_PATH" "$LOCAL_PAYLOAD_DIR/$PROXY_FILENAME"
  xcrun devicectl device copy to \
    --device "$DEVICE_ID" \
    --source "$REPORT_DIR/payload/WhisperProof" \
    --destination Documents \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --timeout 120 \
    --quiet \
    --json-output "$REPORT_DIR/device-copy-to.json"
}

install_app() {
  (
    cd "$IOS_ROOT"
    DEVICE_ID="$DEVICE_ID" Scripts/install_connected_device.sh
  ) >"$REPORT_DIR/install-connected-device.log" 2>&1
}

launch_proof_app() {
  local env_json
  env_json="$(
    python3 - "$PROXY_FILENAME" "$PROOF_LOG_NAME" <<'PY'
import json
import sys

print(json.dumps({
    "TAPTION_WHISPER_DEVICE_PROOF": "1",
    "TAPTION_WHISPER_DEVICE_PROOF_MEDIA_FILENAME": sys.argv[1],
    "TAPTION_WHISPER_DEVICE_PROOF_LOG_FILENAME": sys.argv[2],
    "TAPTION_WHISPER_DEVICE_PROOF_LOCALE": "ko-KR",
    "TAPTION_WHISPER_DEVICE_PROOF_VERIFY_REDOWNLOAD": "1",
}, ensure_ascii=False))
PY
  )"

  set +e
  python3 - "$DEVICE_ID" "$env_json" "$REPORT_DIR/device-launch.json" "$REPORT_DIR/device-launch.log" "$BUNDLE_ID" <<'PY'
import subprocess
import sys

device_id, env_json, json_output, log_output, bundle_id = sys.argv[1:]
command = [
    "xcrun",
    "devicectl",
    "device",
    "process",
    "launch",
    "--device",
    device_id,
    "--terminate-existing",
    "--environment-variables",
    env_json,
    "--timeout",
    "90",
    "--json-output",
    json_output,
    bundle_id,
]

with open(log_output, "w", encoding="utf-8") as log:
    try:
        completed = subprocess.run(
            command,
            stdout=log,
            stderr=subprocess.STDOUT,
            timeout=100,
            check=False,
        )
    except subprocess.TimeoutExpired:
        log.write("ERROR: devicectl launch timed out after 100 seconds\n")
        sys.exit(124)

sys.exit(completed.returncode)
PY
  local launch_status=$?
  set -e
  if (( launch_status != 0 )); then
    return "$launch_status"
  fi
  if rg -q 'ERROR:|failed to launch|Unable to launch|RequestDenied|Locked' "$REPORT_DIR/device-launch.log"; then
    return 1
  fi
}

copy_proof_log_from_device() {
  xcrun devicectl device copy from \
    --device "$DEVICE_ID" \
    --source "Documents/WhisperProof/$PROOF_LOG_NAME" \
    --destination "$REPORT_DIR" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --timeout 60 \
    --quiet \
    --json-output "$REPORT_DIR/device-copy-from.json" >/dev/null 2>&1
}

wait_for_proof_log() {
  local deadline now
  deadline=$(( $(date '+%s') + PROOF_TIMEOUT_SECONDS ))

  while true; do
    copy_proof_log_from_device || true

    if [[ -f "$PROOF_LOG_LOCAL" ]]; then
      if rg -q '"event":"whisper_device_proof_completed".*"status":"ok"|"status":"ok".*"event":"whisper_device_proof_completed"' "$PROOF_LOG_LOCAL"; then
        return 0
      fi
      if rg -q '"event":"whisper_device_proof_failed"|whisper_device_proof_failed' "$PROOF_LOG_LOCAL"; then
        return 1
      fi
    fi

    now="$(date '+%s')"
    if (( now >= deadline )); then
      return 124
    fi
    sleep "$POLL_SECONDS"
  done
}

write_manifest() {
  local status="$1"
  python3 - "$REPORT_DIR/manifest.json" "$status" "$DEVICE_ID" "$PROXY_PATH" "$PROOF_LOG_LOCAL" "$REPO_ROOT" <<'PY'
import json
import pathlib
import subprocess
import sys
from datetime import datetime, timezone

manifest_path = pathlib.Path(sys.argv[1])
status = int(sys.argv[2])
device_id = sys.argv[3]
proxy_path = sys.argv[4]
proof_log = sys.argv[5]
repo_root = sys.argv[6]

try:
    git_sha = subprocess.check_output(
        ["git", "-C", repo_root, "rev-parse", "HEAD"],
        text=True,
        stderr=subprocess.DEVNULL,
    ).strip()
except Exception:
    git_sha = None

manifest = {
    "tool": "run_whisper_small_model_proof_gate",
    "status": status,
    "ended_at": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
    "device_id": device_id,
    "proxy_path": proxy_path,
    "proof_log": proof_log,
    "git_sha": git_sha,
}
manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
PY
}

main() {
  ensure_proxy
  cp "$PROXY_PATH" "$REPORT_DIR/$PROXY_FILENAME"

  xcrun devicectl device info lockState \
    --device "$DEVICE_ID" \
    --timeout 30 \
    --json-output "$REPORT_DIR/device-lock-state.json" >"$REPORT_DIR/device-lock-state.log" 2>&1 || true

  install_app
  copy_proxy_payload
  launch_proof_app
  wait_for_proof_log
}

if main; then
  write_manifest 0
  echo "Whisper small-model proof succeeded: $REPORT_DIR"
else
  status=$?
  write_manifest "$status"
  echo "Whisper small-model proof failed with status $status: $REPORT_DIR" >&2
  if [[ -f "$REPORT_DIR/install-connected-device.log" ]]; then
    tail -n 80 "$REPORT_DIR/install-connected-device.log" >&2 || true
  fi
  if [[ -f "$REPORT_DIR/device-launch.log" ]]; then
    tail -n 80 "$REPORT_DIR/device-launch.log" >&2 || true
  fi
  if [[ -f "$PROOF_LOG_LOCAL" ]]; then
    tail -n 80 "$PROOF_LOG_LOCAL" >&2 || true
  fi
  exit "$status"
fi
