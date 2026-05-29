#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_FILE="$ROOT_DIR/iPadSubtitleEditor.xcodeproj/project.pbxproj"
APP_VERSION_FILE="$ROOT_DIR/iPadSubtitleEditor/Core/AppVersion.swift"

APP_VERSION="$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' "$APP_VERSION_FILE" | head -n 1)"
MARKETING_VERSIONS="$(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' "$PROJECT_FILE" | sort -u)"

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

echo "Version OK: $APP_VERSION"
