#!/usr/bin/env bash
# One command for "connect TestFlight and build it up":
#   pre-flight -> archive -> export IPA -> [upload] -> verify -> evidence
#
# Trigger
# -------
# The owner's phrase "테스트플라이트 연결해서 빌드업해" maps to:
#
#   ios/Scripts/build_testflight.sh --authorized
#
# See `ios/Reports/TestFlight/README.md` for the flow and AGENTS.md for the rule
# that upload needs explicit authorization. `--authorized` is that
# authorization in a form the script can enforce and record; without it the run
# stops after a verified IPA and uploads nothing.
#
# Deliberately NOT automated: cutting the version/build. That is a four-owner
# change governed by `.agents/skills/taption-release-version` (AppVersion,
# project, test checkpoint, release note) and it must be committed first,
# because `archive_testflight.sh` rejects an archive built from a dirty tree.
# A duplicate build number is caught in pre-flight, not discovered at upload.
#
# Exit codes follow ios/Scripts/lib/appstoreconnect.sh (10-19), plus:
#   20 archive failed   21 export failed   22 not authorized to upload
#   23 Release stack gate failed (see check_release_stack.sh)
#
# Usage:
#   ios/Scripts/build_testflight.sh                    # archive + IPA, no upload
#   ios/Scripts/build_testflight.sh --authorized       # full pipeline
#   ios/Scripts/build_testflight.sh --authorized --skip-network   # offline dry run
#   ios/Scripts/build_testflight.sh --preflight-only   # credentials/candidate only

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASC_REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
# shellcheck source=lib/appstoreconnect.sh
source "$SCRIPT_DIR/lib/appstoreconnect.sh"
# shellcheck source=build_lock.sh
source "$SCRIPT_DIR/build_lock.sh"

AUTHORIZED=0
PREFLIGHT_ONLY=0
VERIFY_ONLY=0
SKIP_NETWORK=0
SKIP_TREE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --authorized) AUTHORIZED=1; shift ;;
    --preflight-only) PREFLIGHT_ONLY=1; shift ;;
    --verify-only) VERIFY_ONLY=1; shift ;;
    --skip-network) SKIP_NETWORK=1; shift ;;
    # Rehearsal only: lets the pipeline be exercised on a working tree that has
    # uncommitted edits. A real run must not use it — archive_testflight.sh
    # rejects an archive built from a dirty tree, and rightly so.
    --skip-tree-check) SKIP_TREE=1; shift ;;
    -h|--help) sed -n '2,33p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

ARCHIVE_PATH="${ARCHIVE_PATH:-$ASC_IOS_DIR/Reports/Archives/Taption.xcarchive}"
EXPORT_PATH="${EXPORT_PATH:-$ASC_IOS_DIR/Reports/TestFlightExport}"
IPA_PATH="$EXPORT_PATH/Taption.ipa"
export TAPTION_FLIGHT_TEMP="${TMPDIR:-/tmp}"
UPLOAD_LOG="$TAPTION_FLIGHT_TEMP/asc-upload.log"
VERIFY_JSON="$TAPTION_FLIGHT_TEMP/asc-verify.json"
IPA_READBACK_LOG="$TAPTION_FLIGHT_TEMP/asc-ipa-readback.log"
STARTED_AT="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# Uploading without having verified the credentials first is the exact failure
# this pipeline exists to prevent: the archive succeeds, the upload fails, and
# the operator has spent 20 minutes to learn the Issuer ID is wrong.
if [[ "$AUTHORIZED" == "1" && "$SKIP_NETWORK" == "1" ]]; then
  echo "--authorized cannot be combined with --skip-network." >&2
  echo "Uploading without checking the credentials is the failure this guards against." >&2
  exit 2
fi

step() { printf '\n== %s\n' "$1"; }

# --- 1. pre-flight ------------------------------------------------------------
# Re-verifies an existing upload log and rewrites the evidence for the current
# candidate. The log is immutable; only the verdict derived from it changes, so
# this is how a delivery is re-checked after Apple finishes processing - or
# after the verifier itself was fixed.
run_verification_and_evidence() {
# --- 5. verification ---------------------------------------------------------
step "verify delivery"
mkdir -p "$ASC_EVIDENCE_DIR"
if "$SCRIPT_DIR/verify_testflight_upload.sh" --from-upload-log "$UPLOAD_LOG" --wait \
     --evidence "$VERIFY_JSON"; then
  VERIFY_OK=1
else
  VERIFY_OK=0
fi

# --- 6. evidence -------------------------------------------------------------
step "evidence"
"$ASC_PYTHON" - "$EVIDENCE_PATH" "$STARTED_AT" "$VERSION" "$BUILD" "$BUNDLE_ID" \
  "$ISSUER_ID" "$KEY_ID" "$ARCHIVE_PATH" "$IPA_PATH" "$IPA_LINE" "$UPLOAD_LOG" \
  "$VERIFY_OK" "$VERIFY_ONLY" <<'PY'
import json, os, sys
from datetime import datetime, timezone

(path, started_at, version, build, bundle_id, issuer_id, key_id, archive_path,
 ipa_path, ipa_line, upload_log, verify_ok, verify_only) = sys.argv[1:14]

verification = {}
try:
    verification = json.load(open(os.path.join(os.environ["TAPTION_FLIGHT_TEMP"], "asc-verify.json"), encoding="utf-8"))
except Exception:
    verification = {}

payload = {
    "version": version,
    "build": build,
    "bundleID": bundle_id,
    "identity": {
        "issuerID": issuer_id,
        "keyID": key_id,
        "note": "resolved from ios/Config/AppStoreConnect.json by appstoreconnect_config.py",
    },
    "startedAt": started_at,
    "recordedAt": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
    "archive": {"path": archive_path, "ok": True},
    "export": {"ipa": ipa_path, "readback": ipa_line, "ok": True},
    "upload": {
        "attempted": True,
        "delivered": bool(verification.get("verdict") == "valid"),
        "deliveryID": verification.get("deliveryID"),
        "log": upload_log,
    },
    "verification": verification or {"verdict": "unavailable"},
    "authorization": "explicit (--authorized)",
}

# A re-verification must not overwrite the build facts it did not observe. The
# archive, the IPA readback and the original start time belong to the run that
# produced them; only the verdict and the delivery id are re-derived here.
if verify_only == "1":
    try:
        previous = json.load(open(path, encoding="utf-8"))
    except Exception:
        previous = {}
    for key in ("archive", "export", "startedAt", "authorization"):
        if previous.get(key):
            payload[key] = previous[key]

open(path, "w", encoding="utf-8").write(json.dumps(payload, indent=2, sort_keys=True) + "\n")
print(f"wrote {path}")
PY

echo
if [[ "$VERIFY_OK" == "1" ]]; then
  echo "TestFlight delivery VERIFIED — $VERSION ($BUILD), $BUNDLE_ID"
  exit 0
fi
echo "TestFlight delivery NOT verified — see $EVIDENCE_PATH" >&2
exit "$ASC_EXIT_VERIFY"
}

# `--verify-only` needs no archive: it re-reads UPLOAD_LOG for the candidate the
# project currently declares.
if [[ "$VERIFY_ONLY" == "1" ]]; then
  RESOLVED="$(asc_resolve)" || true
  ISSUER_ID="$(asc_json_field "$RESOLVED" issuerID)"
  KEY_ID="$(asc_json_field "$RESOLVED" keyID)"
  BUNDLE_ID="$(asc_json_field "$RESOLVED" bundleID)"
  PROJECT_SETTINGS="$(asc_project_settings)"
  VERSION="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^MARKETING_VERSION=//p')"
  BUILD="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^CURRENT_PROJECT_VERSION=//p')"
  EVIDENCE_PATH="$(asc_evidence_path "$VERSION" "$BUILD")"
  IPA_LINE="not re-read (--verify-only)"
  STARTED_AT="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  run_verification_and_evidence
  exit $?
fi

step "pre-flight"
PREFLIGHT_ARGS=()
[[ "$SKIP_NETWORK" == "1" ]] && PREFLIGHT_ARGS+=(--skip-network)
[[ "$SKIP_TREE" == "1" ]] && PREFLIGHT_ARGS+=(--skip-tree-check)
# macOS ships bash 3.2, where `set -u` treats an empty array expansion as an
# unbound variable. The `+` form expands to nothing instead of erroring, so the
# default (no flags) path works as well as the flagged ones.
"$SCRIPT_DIR/testflight_preflight.sh" ${PREFLIGHT_ARGS[@]+"${PREFLIGHT_ARGS[@]}"}
PREFLIGHT_RC=$?
if [[ "$PREFLIGHT_RC" -ne 0 ]]; then
  echo "" >&2
  echo "Stopping: pre-flight failed (exit $PREFLIGHT_RC). Nothing was archived or uploaded." >&2
  exit "$PREFLIGHT_RC"
fi

if [[ "$PREFLIGHT_ONLY" == "1" ]]; then
  echo
  echo "pre-flight only — no archive attempted."
  exit 0
fi

RESOLVED="$(asc_resolve)" || true
ISSUER_ID="$(asc_json_field "$RESOLVED" issuerID)"
KEY_ID="$(asc_json_field "$RESOLVED" keyID)"
BUNDLE_ID="$(asc_json_field "$RESOLVED" bundleID)"
PROJECT_SETTINGS="$(asc_project_settings)"
VERSION="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^MARKETING_VERSION=//p')"
BUILD="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^CURRENT_PROJECT_VERSION=//p')"
EVIDENCE_PATH="$(asc_evidence_path "$VERSION" "$BUILD")"

# --- 2. Release stack gate -----------------------------------------------------
# Simulator UI tests cannot see a device stack overflow, and build 360 shipped one.
step "Release stack gate"
if ! "$SCRIPT_DIR/check_release_stack.sh"; then
  echo "Stopping: the Release stack gate failed. Nothing was archived or uploaded." >&2
  exit 23
fi

# --- 3. archive + export under the shared build lock --------------------------
step "build lock"
if ! taption_build_lock_acquire; then
  echo "Could not acquire the build lock; another build owns it." >&2
  exit 3
fi
echo "lock acquired (pid $$)"
# build_lock.sh already installed the EXIT/INT/TERM cleanup for this shell;
# installing another trap here would replace it rather than add to it.

step "archive $VERSION ($BUILD)"
if ! "$SCRIPT_DIR/archive_testflight.sh"; then
  echo "Archive failed." >&2
  exit 20
fi

step "export IPA"
if ! "$SCRIPT_DIR/export_testflight_ipa.sh"; then
  echo "IPA export failed." >&2
  exit 21
fi

if [[ ! -f "$IPA_PATH" ]]; then
  echo "Expected IPA not found: $IPA_PATH" >&2
  exit 21
fi

step "IPA readback"
if ! "$SCRIPT_DIR/testflight_preflight.sh" --skip-tree-check --skip-network --ipa "$IPA_PATH" \
     >"$IPA_READBACK_LOG" 2>&1; then
  echo "IPA readback rejected the exported IPA (log: $IPA_READBACK_LOG)" >&2
  tail -12 "$IPA_READBACK_LOG" >&2 || true
  exit 21
fi
IPA_LINE="$(grep -m1 'IPA is ' "$IPA_READBACK_LOG" | sed 's/.*IPA is //')"
echo "IPA verified: $IPA_LINE"

taption_build_lock_release
echo "lock released"

# --- 4. upload (authorization required) --------------------------------------
if [[ "$AUTHORIZED" != "1" ]]; then
  echo
  echo "Archive and IPA are ready; upload was NOT attempted."
  echo "AGENTS.md: upload requires explicit authorization."
  echo "Re-run with --authorized (or say \"테스트플라이트 연결해서 빌드업해\")."
  exit 22
fi

step "upload $VERSION ($BUILD) to TestFlight"
# The pipeline resolves credentials once, here, and hands them to the uploader.
# That is what makes "the upload used the configured Issuer ID" a fact.
export ASC_API_KEY="$KEY_ID"
export ASC_API_ISSUER="$ISSUER_ID"
export IPA_PATH

if ! "$SCRIPT_DIR/upload_testflight.sh" >"$UPLOAD_LOG" 2>&1; then
  echo "Upload command failed (log: $UPLOAD_LOG)" >&2
  tail -20 "$UPLOAD_LOG" >&2 || true
  exit "$ASC_EXIT_UPLOAD"
fi

# altool can exit 0 without delivering, so the log is the verdict.
if grep -qE "NOT_AUTHORIZED|status code 401" "$UPLOAD_LOG"; then
  echo "Upload rejected: authentication failed (log: $UPLOAD_LOG)" >&2
  exit "$ASC_EXIT_AUTH"
fi
if ! grep -qiE "UPLOAD SUCCEEDED|No errors uploading" "$UPLOAD_LOG"; then
  echo "Upload produced no success marker (log: $UPLOAD_LOG)" >&2
  tail -20 "$UPLOAD_LOG" >&2 || true
  exit "$ASC_EXIT_UPLOAD"
fi
echo "upload accepted by Apple"

run_verification_and_evidence
exit $?
