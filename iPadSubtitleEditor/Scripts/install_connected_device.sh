#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/Taption.xcodeproj"
SCHEME="Taption"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-com.soseolgayumossi.iPadSubtitleEditor}"
LOG_DIR="$ROOT_DIR/Reports/Logs"

mkdir -p "$LOG_DIR"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with DEVICE_ID=<device-id> Scripts/install_connected_device.sh" >&2
  exit 2
fi

xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$ROOT_DIR/build/DerivedData" \
  build | tee "$LOG_DIR/device-build.log"

BUILT_PRODUCTS_DIR="$(xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$ROOT_DIR/build/DerivedData" \
  -showBuildSettings | awk -F'= ' '/BUILT_PRODUCTS_DIR =/ { print $2; exit }')"
FULL_PRODUCT_NAME="$(xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$ROOT_DIR/build/DerivedData" \
  -showBuildSettings | awk -F'= ' '/FULL_PRODUCT_NAME =/ { print $2; exit }')"
APP_PATH="$BUILT_PRODUCTS_DIR/$FULL_PRODUCT_NAME"

xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" | tee "$LOG_DIR/device-install.log"
xcrun devicectl device process launch --device "$DEVICE_ID" "$BUNDLE_ID" | tee "$LOG_DIR/device-launch.log"

echo "Installed and launched on device: $DEVICE_ID"
