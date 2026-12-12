#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
IOS_DIR="${SCRIPT_DIR:h}"
DEVICE_ID="${1:-${TAPTION_DEVICE_ID:-}}"
DERIVED_DATA_PATH="${TAPTION_DERIVED_DATA_PATH:-}"
source "$SCRIPT_DIR/lib/work_volume.sh"
taption_require_external_dir TAPTION_DERIVED_DATA_PATH "$DERIVED_DATA_PATH" || exit 1
XCODE_DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
# IPHNUX1107: an unoptimized (-Onone) Debug app overflows the 1 MB device main
# stack on opening the editor (SwiftUI values sized at run time). The device
# Debug build is optimized by default; DEBUG and the internal-channel seams stay.
# TAPTION_DEVICE_DEBUG_ONONE=1 restores -Onone (simulator debugging only).
SWIFT_OPTIMIZATION="-O"
[[ "${TAPTION_DEVICE_DEBUG_ONONE:-0}" == "1" ]] && SWIFT_OPTIMIZATION="-Onone"

if [[ -z "$DEVICE_ID" ]]; then
  echo "usage: $0 <device-udid>" >&2
  exit 64
fi

source "$SCRIPT_DIR/build_lock.sh"
taption_build_lock_acquire || exit 1

cd "$IOS_DIR"
set +e
# INCBLD1212: clear a stale incremental build before reusing the lane.
python3 "$SCRIPT_DIR/incremental_build_guard.py" --derived-data "$DERIVED_DATA_PATH" || { taption_build_lock_release; exit 1; }
DEVELOPER_DIR="$XCODE_DEVELOPER_DIR" xcodebuild build \
  -project taption.xcodeproj \
  -scheme Taption \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -configuration Debug \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  SWIFT_VERSION=5 \
  SWIFT_OPTIMIZATION_LEVEL="$SWIFT_OPTIMIZATION" \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO
build_status=$?
set -e

taption_build_lock_release
exit "$build_status"
