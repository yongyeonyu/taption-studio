#!/usr/bin/env bash
set -euo pipefail

echo "== Connected physical devices =="
xcrun devicectl list devices || true

echo
echo "== Available iPad simulators =="
xcrun simctl list devices available | grep -E "iPad|-- iOS" || true
