#!/usr/bin/env bash
set -euo pipefail

# This script runs the LumaFusion project refactoring test in Xcode.
# It takes three arguments: input .lfarchive path, .srt path, and output .lfarchive path.

if [ "$#" -lt 3 ]; then
  echo "Usage: $0 <input_project.lfarchive> <subtitles.srt> <output_project.lfarchive>"
  echo "Example: $0 /path/to/input.lfarchive /path/to/subtitles.srt /path/to/output.lfarchive"
  exit 1
fi

LUMA_IN_PATH="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
SRT_PATH="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
LUMA_OUT_PATH="$3"

# Ensure output path is absolute
if [[ ! "$LUMA_OUT_PATH" = /* ]]; then
  LUMA_OUT_PATH="$(pwd)/$LUMA_OUT_PATH"
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DERIVED_DATA_PATH="$ROOT_DIR/build/LumaDerivedData"
LOG_DIR="$ROOT_DIR/Reports/Logs"
LOG_PATH="${LUMA_REFACTOR_TEST_LOG_PATH:-$LOG_DIR/luma-refactor-test.log}"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

# Find booted simulator or fall back to iPad Pro 13-inch (M5)
BOOTED_DEVICE_ID=$(xcrun simctl list devices | grep -E '\(Booted\)' | head -n 1 | sed -E 's/.* \(([0-9A-F\-]+)\) \(Booted\).*/\1/' || true)
BOOTED_DEVICE_ID=$(echo "$BOOTED_DEVICE_ID" | tr -d '[:space:]')
if [ -z "$BOOTED_DEVICE_ID" ]; then
  # Fallback to the known iPad Pro 13-inch (M5) ID
  BOOTED_DEVICE_ID="53AF990A-9628-4817-BCCF-34F5B4158A92"
  echo "No booted simulator found. Booting default iPad Pro 13-inch (M5) [$BOOTED_DEVICE_ID]..."
  xcrun simctl boot "$BOOTED_DEVICE_ID" || true
else
  echo "Using booted simulator ID: $BOOTED_DEVICE_ID"
fi

CONFIG_FILE="/Users/u_mo_c/Downloads/luma_refactor_config.json"

echo "============================================="
echo "Writing config to host Downloads..."
echo "  - Input Project:   $LUMA_IN_PATH"
echo "  - SRT Subtitles:   $SRT_PATH"
echo "  - Output Project:  $LUMA_OUT_PATH"
echo "============================================="

# Create the JSON config file on the host Downloads directory
cat <<EOF > "$CONFIG_FILE"
{
  "inPath": "${LUMA_IN_PATH}",
  "srtPath": "${SRT_PATH}",
  "outPath": "${LUMA_OUT_PATH}"
}
EOF

# Ensure cleanup of config file on exit
cleanup() {
  echo "Cleaning up host temporary config..."
  rm -f "$CONFIG_FILE"
}
trap cleanup EXIT

echo "============================================="
echo "Running LumaFusion Subtitle Injection Refactor inside Simulator"
echo "============================================="

# Execute the test target with absolute derivedDataPath
run_xcodebuild_quiet "$LOG_PATH" \
  -project taption.xcodeproj \
  -scheme Taption \
  -destination "platform=iOS Simulator,id=$BOOTED_DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/LumaProjectRefactorTests \
  test

echo "============================================="
echo "Process completed successfully."
echo "============================================="
