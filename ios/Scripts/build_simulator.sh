#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
DESTINATION="${DESTINATION:-generic/platform=iOS Simulator}"
CONFIGURATION="${CONFIGURATION:-Debug}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
LOG_PATH="${BUILD_SIMULATOR_LOG_PATH:-$LOG_DIR/build-simulator.log}"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

run_xcodebuild_quiet "$LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "$DESTINATION" \
  build \
  "$@"
