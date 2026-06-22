#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_FILE="$ROOT_DIR/taption.xcodeproj/project.pbxproj"
APP_VERSION_FILE="$ROOT_DIR/Taption/Core/Common/AppVersion.swift"
INFO_PLIST_FILE="$ROOT_DIR/Taption/Info.plist"

APP_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$APP_VERSION_FILE" | head -n 1)"
MARKETING_VERSIONS="$(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' "$PROJECT_FILE" | sort -u)"
BUILD_VERSIONS="$(sed -n 's/.*CURRENT_PROJECT_VERSION = \(.*\);/\1/p' "$PROJECT_FILE" | sort -u)"
INFO_PLIST_BUILD_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$INFO_PLIST_FILE" 2>/dev/null || true)"
INFO_PLIST_FILE_SHARING="$(/usr/libexec/PlistBuddy -c 'Print :UIFileSharingEnabled' "$INFO_PLIST_FILE" 2>/dev/null || true)"
INFO_PLIST_OPEN_IN_PLACE="$(/usr/libexec/PlistBuddy -c 'Print :LSSupportsOpeningDocumentsInPlace' "$INFO_PLIST_FILE" 2>/dev/null || true)"
RELEASE_DOC="$ROOT_DIR/../docs/releases/RELEASE_v${APP_VERSION}.md"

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

if [[ "$INFO_PLIST_BUILD_VERSION" != "\$(CURRENT_PROJECT_VERSION)" && "$INFO_PLIST_BUILD_VERSION" != "$BUILD_VERSIONS" ]]; then
  echo "Info.plist CFBundleVersion mismatch" >&2
  echo "Info.plist CFBundleVersion: $INFO_PLIST_BUILD_VERSION" >&2
  echo "CURRENT_PROJECT_VERSION values:" >&2
  echo "$BUILD_VERSIONS" >&2
  exit 1
fi

if [[ "$INFO_PLIST_FILE_SHARING" != "true" ]]; then
  echo "Info.plist UIFileSharingEnabled must be true for Files-visible project/temp folders" >&2
  echo "UIFileSharingEnabled: ${INFO_PLIST_FILE_SHARING:-missing}" >&2
  exit 1
fi

if [[ "$INFO_PLIST_OPEN_IN_PLACE" != "true" ]]; then
  echo "Info.plist LSSupportsOpeningDocumentsInPlace must be true for Files-visible project/temp folders" >&2
  echo "LSSupportsOpeningDocumentsInPlace: ${INFO_PLIST_OPEN_IN_PLACE:-missing}" >&2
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

if ! grep -Fq "TestFlight build number: \`$BUILD_VERSIONS\`" "$RELEASE_DOC"; then
  echo "Release note build number mismatch in $(basename "$RELEASE_DOC")" >&2
  echo "CURRENT_PROJECT_VERSION values:" >&2
  echo "$BUILD_VERSIONS" >&2
  exit 1
fi

echo "Version OK: $APP_VERSION"
