#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_FILE="$ROOT_DIR/taption.xcodeproj/project.pbxproj"
APP_VERSION_FILE="$ROOT_DIR/Taption/Core/Common/AppVersion.swift"
ENGINE_VERSION_FILE="$ROOT_DIR/Taption/Core/Engine/EngineVersion.swift"

APP_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$APP_VERSION_FILE" | head -n 1)"
ENGINE_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$ENGINE_VERSION_FILE" | head -n 1)"
MARKETING_VERSIONS="$(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' "$PROJECT_FILE" | sort -u)"
BUILD_VERSIONS="$(sed -n 's/.*CURRENT_PROJECT_VERSION = \(.*\);/\1/p' "$PROJECT_FILE" | sort -u)"
RELEASE_DOC="$ROOT_DIR/../docs/release_notes/RELEASE_v${APP_VERSION}.md"

if [[ ! -f "$RELEASE_DOC" ]]; then
  LEGACY_RELEASE_DOC="$ROOT_DIR/RELEASE_v${APP_VERSION}.md"
  if [[ -f "$LEGACY_RELEASE_DOC" ]]; then
    RELEASE_DOC="$LEGACY_RELEASE_DOC"
  fi
fi

if [[ -z "$APP_VERSION" ]]; then
  echo "AppVersion.current not found" >&2
  exit 1
fi

if [[ "$MARKETING_VERSIONS" != "$APP_VERSION" ]]; then
  echo "Version mismatch" >&2
  echo "AppVersion.current: $APP_VERSION" >&2
  echo "MARKETING_VERSION values:" >&2
  echo "$MARKETING_VERSIONS" >&2
  exit 1
fi

if [[ ! "$APP_VERSION" =~ ^[0-9]{2}\.[0-9]{2}\.[0-9]{2}$ ]]; then
  echo "Invalid desktop-style version: $APP_VERSION" >&2
  exit 1
fi

if [[ -z "$BUILD_VERSIONS" ]]; then
  echo "CURRENT_PROJECT_VERSION not found" >&2
  exit 1
fi

if [[ ! -f "$RELEASE_DOC" ]]; then
  echo "Missing release note: $(basename "$RELEASE_DOC")" >&2
  exit 1
fi

if ! grep -Fq "Release app version: \`$APP_VERSION\`" "$RELEASE_DOC"; then
  echo "Release note app version mismatch in $(basename "$RELEASE_DOC")" >&2
  exit 1
fi

if ! grep -Fq "Document version: \`$APP_VERSION-ios\`" "$RELEASE_DOC"; then
  echo "Release note document version mismatch in $(basename "$RELEASE_DOC")" >&2
  exit 1
fi

if ! grep -Fq "App build number: \`$BUILD_VERSIONS\`" "$RELEASE_DOC" &&
  ! grep -Fq "TestFlight build number: \`$BUILD_VERSIONS\`" "$RELEASE_DOC"; then
  echo "Release note build number mismatch in $(basename "$RELEASE_DOC")" >&2
  echo "CURRENT_PROJECT_VERSION values:" >&2
  echo "$BUILD_VERSIONS" >&2
  exit 1
fi

# Engine contract version (C-1). Independent of the shipped app version, but
# still a single source of truth: the literal must live only in
# Taption/Core/Engine/EngineVersion.swift so no surface can drift from it.
if [[ ! -f "$ENGINE_VERSION_FILE" ]]; then
  echo "Missing EngineVersion.swift: $ENGINE_VERSION_FILE" >&2
  exit 1
fi

if [[ -z "$ENGINE_VERSION" ]]; then
  echo "EngineVersion.current not found" >&2
  exit 1
fi

if [[ ! "$ENGINE_VERSION" =~ ^[0-9]{2}\.[0-9]{2}\.[0-9]{2}$ ]]; then
  echo "Invalid engine contract version: $ENGINE_VERSION" >&2
  exit 1
fi

ENGINE_VERSION_LITERAL_COUNT="$(grep -rF "\"$ENGINE_VERSION\"" "$ROOT_DIR/Taption" --include='*.swift' | wc -l | tr -d ' ')"
if [[ "$ENGINE_VERSION_LITERAL_COUNT" != "1" ]]; then
  echo "EngineVersion literal must appear exactly once under Taption/ (found $ENGINE_VERSION_LITERAL_COUNT)" >&2
  grep -rnF "\"$ENGINE_VERSION\"" "$ROOT_DIR/Taption" --include='*.swift' >&2
  exit 1
fi

for ENGINE_LAYER in Frame Presentation Policy Waveform Sync; do
  if [[ ! -d "$ROOT_DIR/Taption/Core/Engine/$ENGINE_LAYER" ]]; then
    echo "Missing engine layer: Taption/Core/Engine/$ENGINE_LAYER" >&2
    exit 1
  fi
done

ENGINE_UI_IMPORTS="$(grep -rlE '^[[:space:]]*import (UIKit|SwiftUI|AppKit)' "$ROOT_DIR/Taption/Core/Engine" --include='*.swift' || true)"
if [[ -n "$ENGINE_UI_IMPORTS" ]]; then
  echo "Engine must not import UIKit/SwiftUI/AppKit:" >&2
  echo "$ENGINE_UI_IMPORTS" >&2
  exit 1
fi

# The release checkpoint test pins the version in four literals of its own.
# Nothing else catches them: a bump that updates AppVersion, the project file
# and the release note still leaves that one test failing 0/1, and because it
# is the only failure it reads as an unrelated flake. Check them here.
CHECKPOINT_FILE="$ROOT_DIR/TaptionTests/TaptionTests.swift"
if [[ ! -f "$CHECKPOINT_FILE" ]]; then
  echo "Missing release checkpoint test: $CHECKPOINT_FILE" >&2
  exit 1
fi

CHECKPOINT_BUILD="$(printf '%s' "$BUILD_VERSIONS" | head -n 1)"
CHECKPOINT_MISSING=""
for EXPECTED in \
  "AppVersion.current == \"$APP_VERSION\"" \
  "AppVersion.releaseTag == \"v$APP_VERSION\"" \
  "AppVersion.documentVersion == \"$APP_VERSION-ios\"" \
  "AppVersion.initialBuildNumber == \"$CHECKPOINT_BUILD\""; do
  if ! grep -Fq "$EXPECTED" "$CHECKPOINT_FILE"; then
    CHECKPOINT_MISSING="$CHECKPOINT_MISSING\n  $EXPECTED"
  fi
done

if [[ -n "$CHECKPOINT_MISSING" ]]; then
  echo "Release checkpoint test is stale in $(basename "$CHECKPOINT_FILE")." >&2
  echo "Expected these to be present:" >&2
  printf '%b\n' "$CHECKPOINT_MISSING" >&2
  exit 1
fi

echo "Version OK: $APP_VERSION"
echo "Engine contract OK: $ENGINE_VERSION"
echo "Release checkpoint OK: 4 literals match" 
