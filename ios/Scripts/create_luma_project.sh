#!/usr/bin/env bash
set -euo pipefail

# This script runs the LumaFusion project generation test in Xcode.
# It takes three arguments: video path, .srt path, and output directory path.

if [ "$#" -lt 3 ]; then
  echo "Usage: $0 <video_file> <subtitles.srt> <output_directory>"
  echo "Example: $0 /path/to/video.mp4 /path/to/subtitles.srt /path/to/output_dir"
  exit 1
fi

LUMA_VIDEO_PATH="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
LUMA_SRT_PATH="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
LUMA_OUTPUT_DIR="$3"

# Ensure output directory path is absolute
if [[ ! "$LUMA_OUTPUT_DIR" = /* ]]; then
  LUMA_OUTPUT_DIR="$(pwd)/$LUMA_OUTPUT_DIR"
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DERIVED_DATA_PATH="$ROOT_DIR/build/LumaDerivedData"
LOG_DIR="$ROOT_DIR/Reports/Logs"
LOG_PATH="${LUMA_PROJECT_TEST_LOG_PATH:-$LOG_DIR/luma-project-test.log}"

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
echo "  - Video File:        $LUMA_VIDEO_PATH"
echo "  - SRT Subtitles:     $LUMA_SRT_PATH"
echo "  - Output Directory:  $LUMA_OUTPUT_DIR"
echo "============================================="

# Create the JSON config file on the host Downloads directory
cat <<EOF > "$CONFIG_FILE"
{
  "videoPath": "${LUMA_VIDEO_PATH}",
  "srtPath": "${LUMA_SRT_PATH}",
  "outputDir": "${LUMA_OUTPUT_DIR}"
}
EOF

# Ensure cleanup of config file on exit
cleanup() {
  echo "Cleaning up host temporary config..."
  rm -f "$CONFIG_FILE"
}
trap cleanup EXIT

echo "============================================="
echo "Generating LumaFusion Project inside Simulator"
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
