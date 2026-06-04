#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-com.taption.app}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
DERIVED_DATA_PATH="$ROOT_DIR/build/DerivedData"
SOURCE_PACKAGES_PATH="$DERIVED_DATA_PATH/SourcePackages"
WORKSPACE_STATE_PATH="$SOURCE_PACKAGES_PATH/workspace-state.json"

mkdir -p "$LOG_DIR"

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

xcodebuild \
  -resolvePackageDependencies \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  > "$LOG_DIR/device-package-resolve.log"

xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build | tee "$LOG_DIR/device-build.log"

BUILT_PRODUCTS_DIR="$(xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  -showBuildSettings | awk -F'= ' '/BUILT_PRODUCTS_DIR =/ { print $2; exit }')"
FULL_PRODUCT_NAME="$(xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  -showBuildSettings | awk -F'= ' '/FULL_PRODUCT_NAME =/ { print $2; exit }')"
APP_PATH="$BUILT_PRODUCTS_DIR/$FULL_PRODUCT_NAME"

xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" | tee "$LOG_DIR/device-install.log"
xcrun devicectl device process launch --device "$DEVICE_ID" "$BUNDLE_ID" | tee "$LOG_DIR/device-launch.log"

echo "Installed and launched on device: $DEVICE_ID"
