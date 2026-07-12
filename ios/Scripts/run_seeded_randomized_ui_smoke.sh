#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/randomized-ui-smoke}"
DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/RandomizedUISmokeDerivedData}"
RESULT_BUNDLE_PATH="${RESULT_BUNDLE_PATH:-$REPORT_DIR/randomized-ui-smoke.xcresult}"
ATTACHMENTS_DIR="${ATTACHMENTS_DIR:-$REPORT_DIR/attachments}"
ANALYSIS_PATH="${ANALYSIS_PATH:-$REPORT_DIR/analysis.json}"
BUILD_LOG_PATH="${BUILD_LOG_PATH:-$REPORT_DIR/build-for-testing.log}"
TEST_LOG_PATH="${TEST_LOG_PATH:-$REPORT_DIR/test-without-building.log}"
TEST_FILTER="TaptionUITests/RandomizedInteractionSmokeUITests/testSeededPublicInteractionSmokeKeepsAppAlive"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

mkdir -p "$REPORT_DIR"
rm -rf "$RESULT_BUNDLE_PATH" "$ATTACHMENTS_DIR"

base_args=(
  -project "$ROOT_DIR/taption.xcodeproj"
  -scheme Taption
  -configuration Debug
  -destination "$DESTINATION"
  -derivedDataPath "$DERIVED_DATA_PATH"
  -parallel-testing-enabled NO
  "-only-testing:$TEST_FILTER"
)

run_xcodebuild_quiet "$BUILD_LOG_PATH" "${base_args[@]}" build-for-testing
run_xcodebuild_quiet \
  "$TEST_LOG_PATH" \
  "${base_args[@]}" \
  -resultBundlePath "$RESULT_BUNDLE_PATH" \
  test-without-building

xcrun xcresulttool export attachments \
  --path "$RESULT_BUNDLE_PATH" \
  --output-path "$ATTACHMENTS_DIR" \
  >"$REPORT_DIR/export-attachments.log"

trace_path="$(python3 - "$ATTACHMENTS_DIR/manifest.json" "$ATTACHMENTS_DIR" <<'PY'
import json
import pathlib
import sys

manifest_path = pathlib.Path(sys.argv[1])
root = pathlib.Path(sys.argv[2])
manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
matches = []
for test in manifest:
    for attachment in test.get("attachments", []):
        suggested = str(attachment.get("suggestedHumanReadableName") or "")
        exported = str(attachment.get("exportedFileName") or "")
        if suggested.startswith("randomized-ui-smoke-trace") and exported:
            matches.append(root / exported)
if len(matches) != 1:
    raise SystemExit(f"expected one randomized trace attachment, got {len(matches)}")
print(matches[0])
PY
)"

python3 "$ROOT_DIR/Scripts/analyze_randomized_ui_smoke.py" \
  --trace "$trace_path" \
  --minimum-steps 32 \
  --minimum-action-kinds 3 \
  --output "$ANALYSIS_PATH" \
  --require-pass

echo "randomized_ui_smoke_result=$RESULT_BUNDLE_PATH"
echo "randomized_ui_smoke_analysis=$ANALYSIS_PATH"
