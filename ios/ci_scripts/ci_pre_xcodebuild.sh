#!/bin/zsh
# ci_scripts/ci_pre_xcodebuild.sh
#
# Xcode Cloud pre-build hook: syncs help content from Notion.
#
# Setup required in Xcode Cloud console (App Store Connect → Xcode Cloud):
#   - Add environment variable: NOTION_API_KEY   (secret, value = your Notion integration token)
#   - Add environment variable: NOTION_DATABASE_ID (secret, value = your help database ID)
#
# Xcode Cloud automatically runs scripts in ci_scripts/:
#   ci_post_clone.sh     → after repository clone
#   ci_pre_xcodebuild.sh → before Xcode build
#   ci_post_xcodebuild.sh → after Xcode build
#
# This script runs `sync_notion_help.py --import` to pull help content
# from Notion and update HelpContent.swift + Xcode image assets.
# The updated files are used in the build automatically.

set -e

echo "=== Taption: Syncing help content from Notion ==="

# Resolve paths relative to the repository root (CI_WORKSPACE)
REPO_ROOT="${CI_WORKSPACE:-$(cd "$(dirname "$0")/.." && pwd)}"
IOS_DIR="${REPO_ROOT}/ios"
SYNC_SCRIPT="${IOS_DIR}/Scripts/sync_notion_help.py"

# Validate required environment variables
if [ -z "${NOTION_API_KEY}" ]; then
    echo "ERROR: NOTION_API_KEY environment variable is not set."
    echo "Please add it as a secret environment variable in Xcode Cloud console."
    exit 1
fi

if [ -z "${NOTION_DATABASE_ID}" ]; then
    echo "ERROR: NOTION_DATABASE_ID environment variable is not set."
    echo "Please add it as a secret environment variable in Xcode Cloud console."
    exit 1
fi

# Validate sync script exists
if [ ! -f "${SYNC_SCRIPT}" ]; then
    echo "ERROR: sync_notion_help.py not found at ${SYNC_SCRIPT}"
    exit 1
fi

# Check Python 3
if ! command -v python3 &>/dev/null; then
    echo "ERROR: python3 not found. Xcode Cloud should provide it."
    exit 1
fi

echo "Repository root: ${REPO_ROOT}"
echo "Sync script: ${SYNC_SCRIPT}"
echo "Running: python3 ${SYNC_SCRIPT} --import"

# Export env vars for the Python script
export NOTION_API_KEY
export NOTION_DATABASE_ID

cd "${IOS_DIR}"
python3 "${SYNC_SCRIPT}" --import

echo "=== Help content sync complete ==="
