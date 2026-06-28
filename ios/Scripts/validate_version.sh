#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_FILE="$ROOT_DIR/taption.xcodeproj/project.pbxproj"
APP_VERSION_FILE="$ROOT_DIR/Taption/Core/Common/AppVersion.swift"

APP_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$APP_VERSION_FILE" | head -n 1)"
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

echo "Version OK: $APP_VERSION"
