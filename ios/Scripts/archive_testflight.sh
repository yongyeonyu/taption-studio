#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT_DIR/Reports/Archives/Taption.xcarchive}"
LOG_DIR="${TAPTION_LOG_DIR:-$ROOT_DIR/Reports/Logs}"
LOG_PATH="$LOG_DIR/testflight-archive.log"
source "$ROOT_DIR/Scripts/lib/work_volume.sh"
taption_require_external_dir DERIVED_DATA_PATH "${DERIVED_DATA_PATH:-}" || exit 1
# PHG1208A01: a release archive without the local PostHog key would send
# neither usage statistics nor problem reports. Stop before the archive.
"$ROOT_DIR/Scripts/check_posthog_local_key.sh" || exit 10

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

# Xcode 27 selects Swift 6 package manifests while the current dependency graph
# still contains Swift 6.2 lifetime-gated source. Keep the app in Swift 5 mode,
# enable the lifetime feature explicitly and bypass the plug-in sandbox response
# failure. Callers can override either setting for another toolchain.
DEFAULT_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex'
SWIFT_FLAGS="${TAPTION_ARCHIVE_SWIFT_FLAGS-$DEFAULT_SWIFT_FLAGS}"
SWIFT_LANGUAGE_VERSION="${TAPTION_ARCHIVE_SWIFT_VERSION:-5}"

# A candidate must link exactly the versions pinned in Package.resolved. A failed
# or partial resolution otherwise rewrites the pins (build 343) and the in-app
# DependencyVersions.json no longer describes the binary.
COMMAND=(xcodebuild
  -project "$ROOT_DIR/taption.xcodeproj" \
  -scheme Taption \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  -onlyUsePackageVersionsFromResolvedFile \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  SWIFT_VERSION="$SWIFT_LANGUAGE_VERSION" \
  OTHER_SWIFT_FLAGS="$SWIFT_FLAGS")

if [[ -n "${DERIVED_DATA_PATH:-}" ]]; then
  COMMAND+=(-derivedDataPath "$DERIVED_DATA_PATH")
fi

if [[ "${ALLOW_PROVISIONING_UPDATES:-0}" == "1" ]]; then
  COMMAND+=(-allowProvisioningUpdates)
fi

COMMAND+=(archive)

run_xcodebuild_quiet "$LOG_PATH" "${COMMAND[@]:1}"

REPO_ROOT="$(git -C "$ROOT_DIR" rev-parse --show-toplevel)"
if [[ -n "$(git -C "$REPO_ROOT" status --porcelain --untracked-files=no)" ]]; then
  echo "Archive rejected: tracked files changed during the archive (dependency pins or sources)." >&2
  git -C "$REPO_ROOT" status --porcelain --untracked-files=no >&2
  exit 1
fi

echo "Archive saved: $ARCHIVE_PATH"
