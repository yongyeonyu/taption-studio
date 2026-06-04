#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
DESTINATION="${DESTINATION:-generic/platform=iOS Simulator}"
CONFIGURATION="${CONFIGURATION:-Debug}"

xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "$DESTINATION" \
  build
