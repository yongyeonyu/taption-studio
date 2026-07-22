#!/usr/bin/env bash
#
# Remote cold-namespace absence probe (PR19 rev13 gate 4, hardened rev14).
#
# Before every cold launch stages a fresh run-scoped remote media namespace, the
# A/B runner must PROVE that namespace is absent — otherwise a pinned RUN_STAMP
# rerun (even with CLEAN_OUTPUT_DIR=1, which only wipes local output) could reuse a
# prior run's remote cold state and a "cold" launch would silently read stale
# staged media / caches.
#
# rev14 closes two rev13 false-PASS holes:
#   * A failed/errored direct-target listing (invalid device, disconnected/locked
#     device, permission/query failure, malformed JSON) was treated as proof of
#     absence — a fail-open. Absence is now proven ONLY by a SUCCESSFUL listing of a
#     known-present parent; any device/transport/permission/JSON/non-success failure
#     on that parent fails nonzero.
#   * A SUCCESSFUL listing of the exact target with an EMPTY files array was treated
#     as absent. A successful direct listing of the target proves the namespace
#     EXISTS, even when empty, and now fails closed.
#
# Contract:
#   exit 0  -> the remote namespace is confirmed ABSENT (safe to stage a cold run),
#              proven by a successful known-parent listing.
#   exit 12 -> the remote namespace is PRESENT (a successful direct target listing,
#              even empty, or the target found in the parent listing): FAIL CLOSED.
#   exit 13 -> absence could NOT be proven (device/transport/permission/query/JSON
#              failure on the known parent): FAIL CLOSED.
#
# devicectl exposes no reliable per-path delete, so a present namespace fails
# closed (the runner then refuses the run). A fresh unique RUN_STAMP always yields
# an absent namespace; only an explicit pinned/reused stamp can collide.
#
# Inputs (env): DEVICE_ID, BUNDLE_ID, REMOTE_TEST_DIR, optional REMOTE_NAMESPACE_PARENT
# (the known-present parent, default Library/Caches), REMOTE_NAMESPACE_PROBE_JSON /
# REMOTE_NAMESPACE_PARENT_PROBE_JSON (where the listing JSON is written), and the
# DEVICECTL_FILES_BIN test seam (a stand-in for `xcrun devicectl device info files`
# that takes <subdirectory> <json-output-path> and returns the devicectl exit code).
set -euo pipefail

: "${DEVICE_ID:?DEVICE_ID required}"
: "${BUNDLE_ID:?BUNDLE_ID required}"
: "${REMOTE_TEST_DIR:?REMOTE_TEST_DIR required}"
PROBE_JSON="${REMOTE_NAMESPACE_PROBE_JSON:-$(mktemp)}"
PARENT_PROBE_JSON="${REMOTE_NAMESPACE_PARENT_PROBE_JSON:-${PROBE_JSON}.parent.json}"

# A known-present parent inside the app data container. The exact run namespace is a
# descendant of this parent; proving absence requires a SUCCESSFUL parent listing.
KNOWN_PARENT="${REMOTE_NAMESPACE_PARENT:-Library/Caches}"

# Test seam: override the devicectl invocation so real-schema negative tests can run
# with no connected device. It receives <subdirectory> <json-output-path> and must
# return the same exit status devicectl would.
DEVICECTL_FILES_BIN="${DEVICECTL_FILES_BIN:-}"

list_files() {
  # $1 = subdirectory, $2 = json output path. Returns the devicectl exit status.
  local subdirectory="$1" json_out="$2"
  if [[ -n "$DEVICECTL_FILES_BIN" ]]; then
    "$DEVICECTL_FILES_BIN" "$subdirectory" "$json_out"
  else
    xcrun devicectl device info files \
      --device "$DEVICE_ID" \
      --domain-type appDataContainer \
      --domain-identifier "$BUNDLE_ID" \
      --subdirectory "$subdirectory" \
      --json-output "$json_out" \
      >/dev/null 2>&1
  fi
}

classify_listing() {
  # $1 = json path, $2 = process exit code. Prints "success" only for a rc-0 devicectl
  # result whose JSON reports info.outcome == "success" AND a list result.files; any
  # nonzero rc, malformed JSON, missing info/result/files, or non-success outcome is a
  # "failure". A successful classification means the listed subdirectory EXISTS.
  local json_path="$1" rc="$2"
  if [[ "$rc" != "0" ]]; then
    printf 'failure'
    return 0
  fi
  python3 - "$json_path" <<'PY'
import json, sys
try:
    payload = json.load(open(sys.argv[1]))
except Exception:
    print("failure", end="")
    raise SystemExit(0)
if not isinstance(payload, dict):
    print("failure", end="")
    raise SystemExit(0)
info = payload.get("info")
outcome = info.get("outcome") if isinstance(info, dict) else None
result = payload.get("result")
files = result.get("files") if isinstance(result, dict) else None
if outcome == "success" and isinstance(files, list):
    print("success", end="")
else:
    print("failure", end="")
PY
}

namespace_present_in_parent() {
  # $1 = parent json, $2 = known parent, $3 = remote test dir. Exit 0 iff the exact
  # target relative path appears as an entry in the parent's successful listing.
  python3 - "$1" "$2" "$3" <<'PY'
import json, sys
from pathlib import PurePosixPath
parent_json, known_parent, target = sys.argv[1:4]
try:
    rel = PurePosixPath(target).relative_to(PurePosixPath(known_parent))
except ValueError:
    # Target is not a descendant of the known parent; the failed direct listing plus
    # a successful parent listing already established absence.
    raise SystemExit(1)
rel_str = str(rel)
try:
    payload = json.load(open(parent_json))
except Exception:
    raise SystemExit(1)
files = (payload.get("result") or {}).get("files") or []
for entry in files:
    if not isinstance(entry, dict):
        continue
    candidate = entry.get("relativePath") or entry.get("name")
    if isinstance(candidate, str) and str(PurePosixPath(candidate)) == rel_str:
        raise SystemExit(0)  # present
raise SystemExit(1)  # absent
PY
}

# ---- Step 1: direct target listing ------------------------------------------
# A SUCCESSFUL listing (valid success schema) means the namespace EXISTS, even if its
# files array is empty — fail closed. A failed/errored listing is NOT proof of absence.
target_rc=0
list_files "$REMOTE_TEST_DIR" "$PROBE_JSON" || target_rc=$?
target_class="$(classify_listing "$PROBE_JSON" "$target_rc")"
if [[ "$target_class" == "success" ]]; then
  echo "remote namespace PRESENT (direct listing succeeded): $REMOTE_TEST_DIR" >&2
  exit 12
fi

# ---- Step 2: prove absence via a SUCCESSFUL known-parent listing ------------
# Any invalid/disconnected/locked device, permission/query failure, malformed JSON,
# missing result/files, or non-success outcome on the parent must fail nonzero: a
# failed direct-target listing alone can never establish absence.
parent_rc=0
list_files "$KNOWN_PARENT" "$PARENT_PROBE_JSON" || parent_rc=$?
parent_class="$(classify_listing "$PARENT_PROBE_JSON" "$parent_rc")"
if [[ "$parent_class" != "success" ]]; then
  echo "remote namespace probe FAILED: no successful listing of known parent '$KNOWN_PARENT' (rc=$parent_rc)." >&2
  echo "A failed target listing is not proof of absence; refusing to certify the cold namespace." >&2
  exit 13
fi

# The parent listed successfully (device reachable and queryable). Prove the exact
# namespace relative path is absent from that successful JSON — defense in depth beyond
# the failed direct listing.
if namespace_present_in_parent "$PARENT_PROBE_JSON" "$KNOWN_PARENT" "$REMOTE_TEST_DIR"; then
  echo "remote namespace PRESENT (found in known-parent listing): $REMOTE_TEST_DIR" >&2
  exit 12
fi

echo "remote namespace absent (verified via successful listing of known parent '$KNOWN_PARENT'): $REMOTE_TEST_DIR"
exit 0
