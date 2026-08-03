#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-com.taption.studio}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
DERIVED_DATA_PATH="$ROOT_DIR/build/DerivedData"
SOURCE_PACKAGES_PATH="$DERIVED_DATA_PATH/SourcePackages"
WORKSPACE_STATE_PATH="$SOURCE_PACKAGES_PATH/workspace-state.json"
PACKAGE_RESOLVE_LOG_PATH="${DEVICE_PACKAGE_RESOLVE_LOG_PATH:-$LOG_DIR/device-package-resolve.log}"
BUILD_LOG_PATH="${DEVICE_BUILD_LOG_PATH:-$LOG_DIR/device-build.log}"
BUILD_SETTINGS_LOG_PATH="${DEVICE_BUILD_SETTINGS_LOG_PATH:-$LOG_DIR/device-build-settings.log}"

mkdir -p "$LOG_DIR"

# This script and everything it sources must stay free of a `status` variable.
# `status` is read-only in zsh, so a zsh driver that sources this install path
# fails its post-processing with `zsh: read-only variable: status` even though
# the build, install and launch below already succeeded — which then pollutes
# the cycle log with a false install error. Use `exit_status` / `<tool>_status`.
# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with DEVICE_ID=<device-id> Scripts/install_connected_device.sh" >&2
  exit 2
fi

if [[ -f "$WORKSPACE_STATE_PATH" ]] && ! awk -v expected="\"path\" : \"$SOURCE_PACKAGES_PATH/artifacts/" '
  /"path" : "\// && index($0, expected) == 0 { invalid = 1 }
  END { exit invalid ? 1 : 0 }
' "$WORKSPACE_STATE_PATH"; then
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
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build

BUILT_PRODUCTS_DIR="$(read_xcode_build_setting BUILT_PRODUCTS_DIR "$BUILD_SETTINGS_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED_DATA_PATH")"
FULL_PRODUCT_NAME="$(read_xcode_build_setting FULL_PRODUCT_NAME "$BUILD_SETTINGS_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED_DATA_PATH")"
APP_PATH="$BUILT_PRODUCTS_DIR/$FULL_PRODUCT_NAME"

xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" >"$LOG_DIR/device-install.log" 2>&1
echo "device install succeeded: $LOG_DIR/device-install.log"
xcrun devicectl device process launch --device "$DEVICE_ID" "$BUNDLE_ID" >"$LOG_DIR/device-launch.log" 2>&1
echo "device launch succeeded: $LOG_DIR/device-launch.log"

echo "Installed and launched on device: $DEVICE_ID"
