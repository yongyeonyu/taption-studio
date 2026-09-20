#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT_DIR/Reports/Archives/Taption.xcarchive}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
LOG_PATH="$LOG_DIR/testflight-archive.log"

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

# Xcode 27 selects Swift 6 package manifests while the current dependency graph
# still contains Swift 6.2 lifetime-gated source. Keep the app in Swift 5 mode,
# enable the lifetime feature explicitly and bypass the plug-in sandbox response
# failure. Callers can override either setting for another toolchain.
DEFAULT_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex'
SWIFT_FLAGS="${TAPTION_ARCHIVE_SWIFT_FLAGS-$DEFAULT_SWIFT_FLAGS}"
SWIFT_LANGUAGE_VERSION="${TAPTION_ARCHIVE_SWIFT_VERSION:-5}"

COMMAND=(xcodebuild
  -project "$ROOT_DIR/taption.xcodeproj" \
  -scheme Taption \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  SWIFT_VERSION="$SWIFT_LANGUAGE_VERSION" \
  OTHER_SWIFT_FLAGS="$SWIFT_FLAGS")

if [[ -n "${DERIVED_DATA_PATH:-}" ]]; then
  COMMAND+=(-derivedDataPath "$DERIVED_DATA_PATH")
fi

if [[ "${ALLOW_PROVISIONING_UPDATES:-0}" == "1" ]]; then
  COMMAND+=(-allowProvisioningUpdates)
fi

COMMAND+=(archive)

run_xcodebuild_quiet "$LOG_PATH" "${COMMAND[@]:1}"

echo "Archive saved: $ARCHIVE_PATH"
