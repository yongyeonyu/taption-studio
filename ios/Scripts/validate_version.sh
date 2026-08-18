#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_FILE="$ROOT_DIR/taption.xcodeproj/project.pbxproj"
APP_VERSION_FILE="$ROOT_DIR/Taption/Core/Common/AppVersion.swift"
ENGINE_VERSION_FILE="$ROOT_DIR/Taption/Core/Engine/EngineVersion.swift"
ENGINE_PACKAGE_VERSION_FILE="$ROOT_DIR/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/TaptionCoreEngineVersion.swift"
DEPENDENCY_CATALOG_SCRIPT="$ROOT_DIR/Scripts/build_dependency_version_catalog.py"

APP_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$APP_VERSION_FILE" | head -n 1)"
APP_BUILD="$(sed -n 's/.*static let initialBuildNumber = "\(.*\)".*/\1/p' "$APP_VERSION_FILE" | head -n 1)"
ENGINE_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$ENGINE_PACKAGE_VERSION_FILE" | head -n 1)"
MARKETING_VERSIONS="$(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' "$PROJECT_FILE" | sort -u)"
BUILD_VERSIONS="$(sed -n 's/.*CURRENT_PROJECT_VERSION = \(.*\);/\1/p' "$PROJECT_FILE" | sort -u)"
RELEASE_DOC="$ROOT_DIR/../docs/release_notes/RELEASE_v${APP_VERSION}.md"

if [[ -z "$APP_VERSION" ]]; then
  echo "AppVersion.current not found" >&2
  exit 1
fi

RELEASE_NOTE_COUNT="$(
  find "$ROOT_DIR/../docs/release_notes" -maxdepth 1 -type f \
    -name 'RELEASE_v*.md' | wc -l | tr -d ' '
)"
if [[ "$RELEASE_NOTE_COUNT" != "1" ]]; then
  echo "Expected exactly one active release note, found $RELEASE_NOTE_COUNT" >&2
  find "$ROOT_DIR/../docs/release_notes" -maxdepth 1 -type f \
    -name 'RELEASE_v*.md' -print >&2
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

if [[ -z "$APP_BUILD" ]]; then
  echo "AppVersion.initialBuildNumber not found" >&2
  exit 1
fi

if [[ "$BUILD_VERSIONS" != "$APP_BUILD" ]]; then
  echo "Build number mismatch" >&2
  echo "AppVersion.initialBuildNumber: $APP_BUILD" >&2
  echo "CURRENT_PROJECT_VERSION values:" >&2
  echo "$BUILD_VERSIONS" >&2
  exit 1
fi

if [[ ! -f "$RELEASE_DOC" ]]; then
  echo "Missing release note: $(basename "$RELEASE_DOC")" >&2
  exit 1
fi

if [[ ! -f "$DEPENDENCY_CATALOG_SCRIPT" ]]; then
  echo "Missing dependency catalog validator: $DEPENDENCY_CATALOG_SCRIPT" >&2
  exit 1
fi
python3 "$DEPENDENCY_CATALOG_SCRIPT" check

EXPECTED_RELEASE_HEADER="# Taption $APP_VERSION ($APP_BUILD)"
if [[ "$(head -n 1 "$RELEASE_DOC")" != "$EXPECTED_RELEASE_HEADER" ]]; then
  echo "Release note header mismatch in $(basename "$RELEASE_DOC")" >&2
  echo "Expected: $EXPECTED_RELEASE_HEADER" >&2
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

if ! grep -Fq "App build number: \`$APP_BUILD\`" "$RELEASE_DOC" &&
  ! grep -Fq "TestFlight build number: \`$APP_BUILD\`" "$RELEASE_DOC"; then
  echo "Release note build number mismatch in $(basename "$RELEASE_DOC")" >&2
  echo "CURRENT_PROJECT_VERSION values:" >&2
  echo "$BUILD_VERSIONS" >&2
  exit 1
fi

if ! grep -Fxq "## Evidence status" "$RELEASE_DOC"; then
  echo "Release note is missing an exact '## Evidence status' heading in $(basename "$RELEASE_DOC")" >&2
  exit 1
fi

# Engine contract version (C-1). Independent of the shipped app version, but
# still a single source of truth: the literal lives in the public package and
# Taption/Core/Engine/EngineVersion.swift must forward it.
if [[ ! -f "$ENGINE_VERSION_FILE" ]]; then
  echo "Missing EngineVersion.swift: $ENGINE_VERSION_FILE" >&2
  exit 1
fi

if [[ ! -f "$ENGINE_PACKAGE_VERSION_FILE" ]]; then
  echo "Missing TaptionCoreEngineVersion.swift: $ENGINE_PACKAGE_VERSION_FILE" >&2
  exit 1
fi

if [[ -z "$ENGINE_VERSION" ]]; then
  echo "TaptionCoreEngineVersion.current not found" >&2
  exit 1
fi

if [[ ! "$ENGINE_VERSION" =~ ^[0-9]{2}\.[0-9]{2}\.[0-9]{2}$ ]]; then
  echo "Invalid engine contract version: $ENGINE_VERSION" >&2
  exit 1
fi

ENGINE_VERSION_LITERAL_COUNT="$(grep -rF "\"$ENGINE_VERSION\"" "$ROOT_DIR/Packages/TaptionCoreEngine" --include='*.swift' | wc -l | tr -d ' ')"
if [[ "$ENGINE_VERSION_LITERAL_COUNT" != "1" ]]; then
  echo "Engine version literal must appear exactly once under Packages/TaptionCoreEngine (found $ENGINE_VERSION_LITERAL_COUNT)" >&2
  grep -rnF "\"$ENGINE_VERSION\"" "$ROOT_DIR/Packages/TaptionCoreEngine" --include='*.swift' >&2
  exit 1
fi

if ! grep -Fq 'static let current = TaptionCoreEngineVersion.current' "$ENGINE_VERSION_FILE"; then
  echo "EngineVersion.current must forward TaptionCoreEngineVersion.current" >&2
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

CHECKPOINT_MISSING=""
for EXPECTED in \
  "AppVersion.current == \"$APP_VERSION\"" \
  "AppVersion.releaseTag == \"v$APP_VERSION\"" \
  "AppVersion.documentVersion == \"$APP_VERSION-ios\"" \
  "AppVersion.initialBuildNumber == \"$APP_BUILD\""; do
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
echo "Build OK: $APP_BUILD"
echo "Release note contract OK: one active note, header, metadata, Evidence status"
echo "Dependency catalog contract OK"
echo "Engine contract OK: $ENGINE_VERSION"
echo "Release checkpoint OK: 4 literals match" 
