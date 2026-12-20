#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT_DIR/Reports/Archives/Taption.xcarchive}"
EXPORT_PATH="${EXPORT_PATH:-$ROOT_DIR/Reports/TestFlightExport}"
OPTIONS_PATH="${OPTIONS_PATH:-$ROOT_DIR/Config/ExportOptions.AppStoreConnect.plist}"
LOG_DIR="${TAPTION_LOG_DIR:-$ROOT_DIR/Reports/Logs}"
LOG_PATH="$LOG_DIR/testflight-export.log"

mkdir -p "$EXPORT_PATH" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

COMMAND=(xcodebuild
  -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist "$OPTIONS_PATH")

if [[ "${ALLOW_PROVISIONING_UPDATES:-0}" == "1" ]]; then
  COMMAND+=(-allowProvisioningUpdates)
fi

run_xcodebuild_quiet "$LOG_PATH" "${COMMAND[@]:1}"

echo "IPA export directory: $EXPORT_PATH"
