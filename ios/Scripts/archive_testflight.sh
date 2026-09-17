#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT_DIR/Reports/Archives/Taption.xcarchive}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
LOG_PATH="$LOG_DIR/testflight-archive.log"

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

# Swift macro plug-ins cannot start their sandbox on this machine, so without
# these flags the archive dies at "Validate plug-in ... in package mlx-swift"
# (the same failure a local build hits, see the xcode-macro-plugin-recovery
# skill). Set TAPTION_ARCHIVE_SWIFT_FLAGS= (empty) to opt out on a machine that
# does not need the workaround, and DERIVED_DATA_PATH to reuse a build cache.
DEFAULT_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox -plugin-path /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins'
SWIFT_FLAGS="${TAPTION_ARCHIVE_SWIFT_FLAGS-$DEFAULT_SWIFT_FLAGS}"

COMMAND=(xcodebuild
  -project "$ROOT_DIR/taption.xcodeproj" \
  -scheme Taption \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  -skipPackagePluginValidation \
  -skipMacroValidation \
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
