#!/bin/bash
# Builds the per-slide recorded-editor frame sequence consumed by
# HelpRecordedEditorPlaybackPolicy.
#
#   HelpNatureBlue[KO].bundle/Slides/<slideID>/frame-000.jpg … frame-011.jpg
#
# The Help screen plays these back at HelpRecordedEditorPlaybackPolicy.framesPerSecond
# (12 fps) and discovers the count at runtime with availableFrameCount(in:), which
# counts contiguous frame-%03d.jpg starting at 000. So the contract is just:
# contiguous, zero-padded, three digits, starting at 000. Producing 12 frames
# (defaultFrameCount) is what Task 3 asked for; more is legal, fewer is not a
# smooth animation.
#
# Usage:
#   build_help_slide_frames.sh --clip <file.mp4> --slide-id <id> \
#       [--bundle <HelpNatureBlue|HelpNatureBlueKO>] [--frames 12] [--fps 12] \
#       [--width 1280] [--resource-dir <dir>] [--spread-across-clip] [--dry-run]
#
# --resource-dir defaults to ios/Taption/Resources; tests point it at a temp dir
# so they never touch the shipping bundles.
#
# Notes:
# - ffmpeg auto-rotates by default, so a clip recorded in a rotated orientation
#   is written back upright. Pass --no-autorotate to opt out.
# - Existing frame-*.jpg in the target directory are removed first, so re-running
#   never leaves a longer stale sequence behind (availableFrameCount would
#   otherwise keep counting the old tail).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RESOURCE_DIR="$REPO_ROOT/ios/Taption/Resources"

CLIP=""
SLIDE_ID=""
BUNDLE="HelpNatureBlue"
FRAMES=12
FPS=12
WIDTH=1280
DRY_RUN=0
AUTOROTATE=1
SPREAD_ACROSS_CLIP=0
RESOURCE_DIR_ARG=""

usage() {
  sed -n '2,26p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --clip) CLIP="${2:-}"; shift 2 ;;
    --slide-id) SLIDE_ID="${2:-}"; shift 2 ;;
    --bundle) BUNDLE="${2:-}"; shift 2 ;;
    --frames) FRAMES="${2:-}"; shift 2 ;;
    --fps) FPS="${2:-}"; shift 2 ;;
    --width) WIDTH="${2:-}"; shift 2 ;;
    --resource-dir) RESOURCE_DIR_ARG="${2:-}"; shift 2 ;;
    --spread-across-clip) SPREAD_ACROSS_CLIP=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --no-autorotate) AUTOROTATE=0; shift ;;
    -h|--help) usage ;;
    *) echo "unknown argument: $1" >&2; usage ;;
  esac
done

[[ -n "$CLIP" ]] || { echo "--clip is required" >&2; exit 2; }
[[ -n "$SLIDE_ID" ]] || { echo "--slide-id is required" >&2; exit 2; }
[[ -f "$CLIP" ]] || { echo "clip not found: $CLIP" >&2; exit 2; }
[[ "$FRAMES" =~ ^[0-9]+$ ]] && (( FRAMES >= 1 )) || { echo "--frames must be >= 1" >&2; exit 2; }

case "$BUNDLE" in
  HelpNatureBlue|HelpNatureBlueKO) ;;
  *) echo "--bundle must be HelpNatureBlue or HelpNatureBlueKO (got: $BUNDLE)" >&2; exit 2 ;;
esac

FFMPEG="${FFMPEG:-$(command -v ffmpeg || true)}"
[[ -n "$FFMPEG" ]] || { echo "ffmpeg not found on PATH" >&2; exit 3; }
FFPROBE="${FFPROBE:-$(command -v ffprobe || true)}"
[[ -n "$FFPROBE" ]] || { echo "ffprobe not found on PATH" >&2; exit 3; }

if [[ -n "$RESOURCE_DIR_ARG" ]]; then
  RESOURCE_DIR="$RESOURCE_DIR_ARG"
fi

TARGET_DIR="$RESOURCE_DIR/$BUNDLE.bundle/Slides/$SLIDE_ID"

echo "clip      : $CLIP"
echo "bundle    : $BUNDLE.bundle"
echo "slide     : $SLIDE_ID"
echo "target    : $TARGET_DIR"
echo "frames    : $FRAMES @ ${FPS} fps (width <= ${WIDTH})"

if (( DRY_RUN )); then
  echo "dry-run: nothing written"
  exit 0
fi

mkdir -p "$TARGET_DIR"
# Clear only frame-*.jpg so a shorter re-run cannot leave a stale tail that
# availableFrameCount(in:) would keep counting.
find "$TARGET_DIR" -maxdepth 1 -name 'frame-*.jpg' -type f -delete

EXTRACTION_FPS="$FPS"
if (( SPREAD_ACROSS_CLIP )); then
  duration="$($FFPROBE -v error -show_entries format=duration \
    -of default=noprint_wrappers=1:nokey=1 "$CLIP")"
  EXTRACTION_FPS="$(python3 - "$FRAMES" "$duration" <<'PY'
import math
import sys

frames = int(sys.argv[1])
duration = float(sys.argv[2])
if not math.isfinite(duration) or duration <= 0:
    raise SystemExit("clip duration must be finite and positive")
print(f"{frames / duration:.12f}")
PY
)"
  echo "sampling  : spread across ${duration}s (${EXTRACTION_FPS} fps)"
fi

vf="fps=$EXTRACTION_FPS,scale='min(${WIDTH},iw)':-2:flags=lanczos"
if (( AUTOROTATE == 0 )); then
  vf="noautorotate,$vf"
fi

set +e
"$FFMPEG" -nostdin -hide_banner -loglevel error -y -i "$CLIP" \
  -an -vf "$vf" -frames:v "$FRAMES" -q:v 4 \
  -start_number 0 \
  "$TARGET_DIR/frame-%03d.jpg"
ffmpeg_status=$?
set -e
if (( ffmpeg_status != 0 )); then
  echo "ffmpeg failed with status $ffmpeg_status" >&2
  exit 4
fi

# Verify the contiguous-000 contract the runtime relies on.
missing=0
for (( i = 0; i < FRAMES; i++ )); do
  printf -v f_name 'frame-%03d.jpg' "$i"
  [[ -f "$TARGET_DIR/$f_name" ]] || { echo "missing $f_name" >&2; missing=1; }
done
if (( missing )); then
  echo "frame sequence is not contiguous from frame-000.jpg" >&2
  exit 5
fi

echo "wrote $FRAMES frames to $TARGET_DIR"
