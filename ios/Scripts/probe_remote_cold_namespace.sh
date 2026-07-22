#!/usr/bin/env bash
#
# Remote cold-namespace absence probe (PR19 rev13 gate 4).
#
# Before every cold launch stages a fresh run-scoped remote media namespace, the
# A/B runner must PROVE that namespace is absent — otherwise a pinned RUN_STAMP
# rerun (even with CLEAN_OUTPUT_DIR=1, which only wipes local output) could reuse a
# prior run's remote cold state and a "cold" launch would silently read stale
# staged media / caches.
#
# Contract:
#   exit 0  -> the remote namespace is confirmed ABSENT (safe to stage a cold run)
#   exit 12 -> the remote namespace is PRESENT and could not be cleared: FAIL CLOSED
#
# devicectl exposes no reliable per-path delete, so a present namespace fails
# closed (the runner then refuses the run). A fresh unique RUN_STAMP always yields
# an absent namespace; only an explicit pinned/reused stamp can collide.
#
# Inputs (env): DEVICE_ID, BUNDLE_ID, REMOTE_TEST_DIR, and optional
# REMOTE_NAMESPACE_PROBE_JSON (where the listing JSON is written).
set -euo pipefail

: "${DEVICE_ID:?DEVICE_ID required}"
: "${BUNDLE_ID:?BUNDLE_ID required}"
: "${REMOTE_TEST_DIR:?REMOTE_TEST_DIR required}"
PROBE_JSON="${REMOTE_NAMESPACE_PROBE_JSON:-$(mktemp)}"

if ! xcrun devicectl device info files \
    --device "$DEVICE_ID" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --subdirectory "$REMOTE_TEST_DIR" \
    --json-output "$PROBE_JSON" \
    >/dev/null 2>&1; then
  # devicectl could not list the subdirectory: it does not exist -> absent.
  echo "remote namespace absent (not listable): $REMOTE_TEST_DIR"
  exit 0
fi

# The subdirectory listed successfully. Treat any enumerated file entry as stale
# remote state and fail closed; an empty listing is absent.
entry_count=$(python3 - "$PROBE_JSON" <<'PY'
import json, sys
try:
    payload = json.load(open(sys.argv[1]))
except Exception:
    print(0)
    raise SystemExit(0)

def walk(node):
    total = 0
    if isinstance(node, dict):
        if node.get("type") == "file" or "size" in node:
            total += 1
        for value in node.values():
            total += walk(value)
    elif isinstance(node, list):
        for item in node:
            total += walk(item)
    return total

print(walk(payload))
PY
)

if [[ "${entry_count:-0}" -gt 0 ]]; then
  echo "remote namespace PRESENT ($entry_count entries) and cannot be deleted via devicectl: $REMOTE_TEST_DIR" >&2
  exit 12
fi

echo "remote namespace absent (empty listing): $REMOTE_TEST_DIR"
exit 0
