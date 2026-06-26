#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$ROOT_DIR/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPad Air 11-inch (M4)}"
SIMULATOR_ID="${SIMULATOR_ID:-booted}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
FIXTURE_DIR="$ROOT_DIR/Reports/Fixtures/Generated"
ARTIFACT_DIR="$ROOT_DIR/Reports/Automation"
RUN_ID="${TAPTION_AV1_REHEARSAL_RUN_ID:-av1-hevc-rehearsal}"
SOURCE_PATH="${TAPTION_AV1_REHEARSAL_SOURCE_PATH:-$FIXTURE_DIR/nle-c29-long-av1-30s.mp4}"
OUTPUT_PATH="${TAPTION_AV1_REHEARSAL_OUTPUT_PATH:-$ARTIFACT_DIR/nle-c29-long-av1-30s-to-hevc-output.mp4}"
GENERATE_LOG_PATH="${TAPTION_AV1_REHEARSAL_GENERATE_LOG_PATH:-$LOG_DIR/$RUN_ID-generate-long-av1-fixture.log}"
XCODE_LOG_PATH="${TAPTION_AV1_REHEARSAL_XCODE_LOG_PATH:-$LOG_DIR/$RUN_ID-xctest.log}"
SOURCE_FFPROBE_LOG_PATH="${TAPTION_AV1_REHEARSAL_SOURCE_FFPROBE_LOG_PATH:-$LOG_DIR/$RUN_ID-source-ffprobe.log}"
OUTPUT_FFPROBE_LOG_PATH="${TAPTION_AV1_REHEARSAL_OUTPUT_FFPROBE_LOG_PATH:-$LOG_DIR/$RUN_ID-output-ffprobe.log}"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

mkdir -p "$LOG_DIR" "$FIXTURE_DIR" "$ARTIFACT_DIR"

choose_av1_encoder() {
  if ffmpeg -hide_banner -encoders 2>/dev/null | grep -q 'libsvtav1'; then
    printf '%s\n' "libsvtav1 -preset 12"
    return 0
  fi
  if ffmpeg -hide_banner -encoders 2>/dev/null | grep -q 'libaom-av1'; then
    printf '%s\n' "libaom-av1 -cpu-used 8"
    return 0
  fi
  echo "No supported ffmpeg AV1 encoder found. Need libsvtav1 or libaom-av1." >&2
  return 1
}

generate_fixture_if_needed() {
  if [[ -s "$SOURCE_PATH" ]]; then
    return 0
  fi

  local encoder_args
  # shellcheck disable=SC2206
  encoder_args=($(choose_av1_encoder))

  ffmpeg -hide_banner -y \
    -f lavfi -i "testsrc2=size=160x90:rate=15" \
    -f lavfi -i "sine=frequency=440:sample_rate=48000" \
    -t 30 \
    -c:v "${encoder_args[0]}" "${encoder_args[@]:1}" \
    -pix_fmt yuv420p \
    -c:a libopus -b:a 32k \
    "$SOURCE_PATH" >"$GENERATE_LOG_PATH" 2>&1
}

probe_source() {
  ffprobe -v error \
    -select_streams v:0 \
    -show_entries stream=codec_name,codec_tag_string,width,height,r_frame_rate,nb_frames \
    -show_entries format=duration,size \
    -of default=noprint_wrappers=1 \
    "$SOURCE_PATH" >"$SOURCE_FFPROBE_LOG_PATH"

  grep -q '^codec_name=av1$' "$SOURCE_FFPROBE_LOG_PATH"
  grep -q '^codec_tag_string=av01$' "$SOURCE_FFPROBE_LOG_PATH"
  grep -q '^duration=30\.000000$' "$SOURCE_FFPROBE_LOG_PATH"
}

run_artifact_test() {
  xcrun simctl spawn "$SIMULATOR_ID" launchctl setenv TAPTION_AV1_FIXTURE_PATH "$SOURCE_PATH"
  xcrun simctl spawn "$SIMULATOR_ID" launchctl setenv TAPTION_AV1_ARTIFACT_OUTPUT_PATH "$OUTPUT_PATH"
  xcrun simctl spawn "$SIMULATOR_ID" launchctl setenv TAPTION_AV1_REHEARSAL_STRICT 1

  rm -f "$OUTPUT_PATH"

  run_xcodebuild_quiet "$XCODE_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -destination "$DESTINATION" \
    -parallel-testing-enabled NO \
    -only-testing:TaptionTests/AV1HEVCTranscodingServiceArtifactXCTests/testTranscodesExternalAV1FixtureToHEVCWhenProvided \
    test

  if [[ ! -s "$OUTPUT_PATH" ]]; then
    echo "Missing AV1 rehearsal output artifact: $OUTPUT_PATH" >&2
    return 1
  fi
}

probe_output() {
  ffprobe -v error \
    -select_streams v:0 \
    -show_entries stream=codec_name,codec_tag_string,width,height,r_frame_rate,nb_frames \
    -show_entries format=duration,size \
    -of default=noprint_wrappers=1 \
    "$OUTPUT_PATH" >"$OUTPUT_FFPROBE_LOG_PATH"

  grep -q '^codec_name=hevc$' "$OUTPUT_FFPROBE_LOG_PATH"
  grep -Eq '^codec_tag_string=(hvc1|hev1)$' "$OUTPUT_FFPROBE_LOG_PATH"
  grep -q '^duration=30\.000000$' "$OUTPUT_FFPROBE_LOG_PATH"
  grep -q '^nb_frames=450$' "$OUTPUT_FFPROBE_LOG_PATH"
}

generate_fixture_if_needed
probe_source
run_artifact_test
probe_output

echo "AV1 rehearsal passed"
echo "source: $SOURCE_PATH"
echo "output: $OUTPUT_PATH"
echo "xcode log: $XCODE_LOG_PATH"
echo "source ffprobe: $SOURCE_FFPROBE_LOG_PATH"
echo "output ffprobe: $OUTPUT_FFPROBE_LOG_PATH"
