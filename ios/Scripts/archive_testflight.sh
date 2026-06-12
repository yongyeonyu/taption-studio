#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT_DIR/Reports/Archives/Taption.xcarchive}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
LOG_PATH="$LOG_DIR/testflight-archive.log"

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

COMMAND=(xcodebuild
  -project "$ROOT_DIR/taption.xcodeproj" \
  -scheme Taption \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH")

if [[ "${ALLOW_PROVISIONING_UPDATES:-0}" == "1" ]]; then
  COMMAND+=(-allowProvisioningUpdates)
fi

COMMAND+=(archive)

run_xcodebuild_quiet "$LOG_PATH" "${COMMAND[@]:1}"

echo "Archive saved: $ARCHIVE_PATH"
