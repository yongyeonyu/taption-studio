#!/usr/bin/env bash
# PHG1208A01: a release (TestFlight) archive must carry the PostHog project key.
#
# The key is not in source. It comes from the git-ignored
# ios/Config/PostHog.local.xcconfig; without it the archive still builds, but
# usage statistics and problem reports silently send nothing. This stops the
# release pipeline before the archive instead. Simulator and test builds do
# not call it and keep working without the key.
#
# Prints only whether the key is present, never its value.
#
# Usage: ios/Scripts/check_posthog_local_key.sh [path-to-local-xcconfig]
# Exit:  0 present, 1 file missing, 2 file has no POSTHOG_API_KEY value

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILE="${1:-$SCRIPT_DIR/../Config/PostHog.local.xcconfig}"

if [[ ! -f "$FILE" ]]; then
  echo "PostHog key file missing: ios/Config/PostHog.local.xcconfig"
  echo "Create it with one line 'POSTHOG_API_KEY = <project key>' (the file is git-ignored)."
  exit 1
fi
if ! grep -Eq '^[[:space:]]*POSTHOG_API_KEY[[:space:]]*=[[:space:]]*[^[:space:]/]' "$FILE"; then
  echo "PostHog key file has no POSTHOG_API_KEY value: ios/Config/PostHog.local.xcconfig"
  exit 2
fi
echo "PostHog project key present"
