#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT_DIR/Reports/Archives/iPadSubtitleEditor.xcarchive}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
LOG_PATH="$LOG_DIR/testflight-archive.log"

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$LOG_DIR"

COMMAND=(xcodebuild
  -project "$ROOT_DIR/iPadSubtitleEditor.xcodeproj" \
  -scheme iPadSubtitleEditor \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH")

if [[ "${ALLOW_PROVISIONING_UPDATES:-0}" == "1" ]]; then
  COMMAND+=(-allowProvisioningUpdates)
fi

COMMAND+=(archive)

"${COMMAND[@]}" | tee "$LOG_PATH"

echo "Archive saved: $ARCHIVE_PATH"
