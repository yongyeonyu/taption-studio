#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-com.taption.studio}"
SIMULATOR_NAME="${SIMULATOR_NAME:-iPad Air 11-inch (M4)}"
SIMULATOR_OS="${SIMULATOR_OS:-26.5}"
DEVICE_ID="${DEVICE_ID:-}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/SimulatorDerivedData}"
BUILD_LOG_PATH="${SIMULATOR_RUN_BUILD_LOG_PATH:-$LOG_DIR/simulator-run-build.log}"
BUILD_SETTINGS_LOG_PATH="${SIMULATOR_RUN_BUILD_SETTINGS_LOG_PATH:-$LOG_DIR/simulator-run-build-settings.log}"
INSTALL_LOG_PATH="${SIMULATOR_RUN_INSTALL_LOG_PATH:-$LOG_DIR/simulator-run-install.log}"
LAUNCH_LOG_PATH="${SIMULATOR_RUN_LAUNCH_LOG_PATH:-$LOG_DIR/simulator-run-launch.log}"
STOP_STALE_XCODEBUILD="${STOP_STALE_XCODEBUILD:-1}"
OPEN_SIMULATOR_APP="${OPEN_SIMULATOR_APP:-1}"

mkdir -p "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

resolve_device_id() {
  if [[ -n "$DEVICE_ID" ]]; then
    printf '%s\n' "$DEVICE_ID"
    return 0
  fi

  local resolved
  resolved="$(
    xcrun simctl list devices available | awk -v name="$SIMULATOR_NAME" -v os="$SIMULATOR_OS" '
      /^-- / {
        current_os = $2
        gsub(/ --$/, "", current_os)
        next
      }
      index($0, name) && current_os == os {
        for (idx = 1; idx <= NF; idx++) {
          field = $idx
          gsub(/[()]/, "", field)
          if (field ~ /^[0-9A-Fa-f-]{36}$/) {
            print field
            exit
          }
        }
      }
    '
  )"
  if [[ -n "$resolved" ]]; then
    printf '%s\n' "$resolved"
    return 0
  fi

  resolved="$(
    xcrun simctl list devices available | awk -v name="$SIMULATOR_NAME" '
      index($0, name) && index($0, "(Booted)") {
        for (idx = 1; idx <= NF; idx++) {
          field = $idx
          gsub(/[()]/, "", field)
          if (field ~ /^[0-9A-Fa-f-]{36}$/) {
            print field
            exit
          }
        }
      }
    '
  )"
  if [[ -n "$resolved" ]]; then
    printf '%s\n' "$resolved"
    return 0
  fi

  echo "Simulator not found for name=$SIMULATOR_NAME os=$SIMULATOR_OS" >&2
  xcrun simctl list devices available >&2 || true
  return 1
}

stop_stale_xcodebuild() {
  [[ "$STOP_STALE_XCODEBUILD" == "1" ]] || return 0

  local pids
  pids="$(pgrep -f "xcodebuild .*taption.xcodeproj" || true)"
  [[ -n "$pids" ]] || return 0

  echo "Stopping stale Taption xcodebuild processes: $pids"
  while IFS= read -r pid; do
    [[ -n "$pid" ]] || continue
    kill "$pid" >/dev/null 2>&1 || true
  done <<<"$pids"
  sleep 1

  pids="$(pgrep -f "xcodebuild .*taption.xcodeproj" || true)"
  [[ -n "$pids" ]] || return 0

  while IFS= read -r pid; do
    [[ -n "$pid" ]] || continue
    kill -9 "$pid" >/dev/null 2>&1 || true
  done <<<"$pids"
  sleep 1
}

DEVICE_ID="$(resolve_device_id)"
stop_stale_xcodebuild

if [[ "$OPEN_SIMULATOR_APP" == "1" ]]; then
  open -a Simulator >/dev/null 2>&1 || true
fi

xcrun simctl boot "$DEVICE_ID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$DEVICE_ID" -b

echo "Using simulator: $DEVICE_ID ($SIMULATOR_NAME iOS $SIMULATOR_OS)"

run_xcodebuild_quiet "$BUILD_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build

BUILT_PRODUCTS_DIR="$(read_xcode_build_setting BUILT_PRODUCTS_DIR "$BUILD_SETTINGS_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH")"
FULL_PRODUCT_NAME="$(read_xcode_build_setting FULL_PRODUCT_NAME "$BUILD_SETTINGS_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH")"
EXECUTABLE_PATH="$(read_xcode_build_setting EXECUTABLE_PATH "$BUILD_SETTINGS_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH")"

APP_PATH="$BUILT_PRODUCTS_DIR/$FULL_PRODUCT_NAME"
APP_EXECUTABLE_PATH="$BUILT_PRODUCTS_DIR/$EXECUTABLE_PATH"

if [[ ! -x "$APP_EXECUTABLE_PATH" ]]; then
  echo "Built app is missing its executable: $APP_EXECUTABLE_PATH" >&2
  exit 1
fi

xcrun simctl install "$DEVICE_ID" "$APP_PATH" >"$INSTALL_LOG_PATH" 2>&1
echo "simulator install succeeded: $INSTALL_LOG_PATH"
xcrun simctl launch --terminate-running-process "$DEVICE_ID" "$BUNDLE_ID" | tee "$LAUNCH_LOG_PATH"
echo "simulator launch log: $LAUNCH_LOG_PATH"
echo "Installed and launched on simulator: $DEVICE_ID"
