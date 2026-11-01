#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
IOS_DIR="${SCRIPT_DIR:h}"
DEVICE_ID="${1:-${TAPTION_DEVICE_ID:-}}"
DERIVED_DATA_PATH="${TAPTION_DERIVED_DATA_PATH:-/tmp/sg-dd}"
XCODE_DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

if [[ -z "$DEVICE_ID" ]]; then
  echo "usage: $0 <device-udid>" >&2
  exit 64
fi

source "$SCRIPT_DIR/build_lock.sh"
taption_build_lock_acquire || exit 1

cd "$IOS_DIR"
set +e
DEVELOPER_DIR="$XCODE_DEVELOPER_DIR" xcodebuild build \
  -project taption.xcodeproj \
  -scheme Taption \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -configuration Debug \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  SWIFT_VERSION=5 \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO
build_status=$?
set -e

taption_build_lock_release
exit "$build_status"
