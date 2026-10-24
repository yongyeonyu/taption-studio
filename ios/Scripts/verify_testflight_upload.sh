#!/usr/bin/env bash
# Verify a TestFlight upload actually reached App Store Connect.
#
# Why this does not trust an exit code
# ------------------------------------
# `altool` returns status 0 when Apple answers 401: it prints the error and
# "No applications found." and exits successfully. The same is true of some
# upload failures. So every verdict here is read from the output text, never
# from `$?`, and the recorded evidence carries the parsed states rather than
# "the command succeeded".
#
# A delivery is only reported VALID when Apple says both:
#     BUILD-STATUS: VALID
#     IMPORT-STATUS: VALID
#
# Usage:
#   verify_testflight_upload.sh --delivery-id <uuid> [--wait]
#   verify_testflight_upload.sh --apple-id <email> --bundle-version <version>
#   verify_testflight_upload.sh --from-upload-log <path>   # extract the UUID first
#
# Exit: 0 valid, 19 not valid / not verifiable.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASC_REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
# shellcheck source=lib/appstoreconnect.sh
source "$SCRIPT_DIR/lib/appstoreconnect.sh"

DELIVERY_ID=""
APPLE_ID=""
BUNDLE_VERSION=""
UPLOAD_LOG=""
WAIT=0
EVIDENCE_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --delivery-id) DELIVERY_ID="${2:-}"; shift 2 ;;
    --apple-id) APPLE_ID="${2:-}"; shift 2 ;;
    --bundle-version) BUNDLE_VERSION="${2:-}"; shift 2 ;;
    --from-upload-log) UPLOAD_LOG="${2:-}"; shift 2 ;;
    --evidence) EVIDENCE_PATH="${2:-}"; shift 2 ;;
    --wait) WAIT=1; shift ;;
    -h|--help) sed -n '2,26p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

RESOLVED="$(asc_resolve)" || true
ISSUER_ID="$(asc_json_field "$RESOLVED" issuerID)"
KEY_ID="$(asc_json_field "$RESOLVED" keyID)"

if [[ -z "$DELIVERY_ID" && -n "$UPLOAD_LOG" ]]; then
  if [[ ! -f "$UPLOAD_LOG" ]]; then
    echo "upload log not found: $UPLOAD_LOG" >&2
    exit 19
  fi
  # altool prints the delivery UUID in its success block.
  DELIVERY_ID="$(grep -oiE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' "$UPLOAD_LOG" | head -1)"
  if [[ -z "$DELIVERY_ID" ]]; then
    echo "no delivery UUID in $UPLOAD_LOG — the upload did not reach Apple" >&2
    tail -20 "$UPLOAD_LOG" >&2 || true
    exit 19
  fi
fi

if [[ -z "$DELIVERY_ID" && -z "$APPLE_ID" ]]; then
  echo "need --delivery-id, --from-upload-log or --apple-id/--bundle-version" >&2
  exit 2
fi

STATUS_LOG="/tmp/asc-build-status.log"
STATUS_ARGS=(--build-status --api-key "$KEY_ID" --api-issuer "$ISSUER_ID")
if [[ -n "$DELIVERY_ID" ]]; then
  STATUS_ARGS+=(--delivery-id "$DELIVERY_ID")
else
  STATUS_ARGS+=(--apple-id "$APPLE_ID" --bundle-version "$BUNDLE_VERSION")
fi
[[ "$WAIT" == "1" ]] && STATUS_ARGS+=(--wait)

xcrun altool "${STATUS_ARGS[@]}" >"$STATUS_LOG" 2>&1 || true

VERDICT="$("$ASC_PYTHON" - "$STATUS_LOG" "$DELIVERY_ID" <<'PY'
import json, re, sys

path, delivery_id = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8", errors="ignore").read()

def field(name):
    match = re.search(rf"{name}:\s*([A-Za-z0-9_.-]+)", text)
    return match.group(1) if match else ""

build_state = field("BUILD-STATUS")
import_state = field("IMPORT-STATUS")
on_asc = field("IS-ON-APP-STORE-CONNECT")

if "NOT_AUTHORIZED" in text or "status code 401" in text:
    verdict, detail = "fail", "authentication rejected while polling build status"
elif not build_state and not import_state:
    verdict, detail = "fail", "no build status in altool output"
elif build_state != "VALID" or import_state != "VALID":
    verdict, detail = "pending", f"build={build_state or '?'} import={import_state or '?'}"
else:
    verdict, detail = "valid", f"build={build_state} import={import_state}"

print(json.dumps({
    "verdict": verdict,
    "detail": detail,
    "deliveryID": delivery_id,
    "buildStatus": build_state,
    "importStatus": import_state,
    "isOnAppStoreConnect": on_asc.lower() == "true" if on_asc else None,
    "log": path,
}))
PY
)"

# Formatted with concatenation rather than an f-string: f-string expressions
# may not contain backslashes before Python 3.12, and the system interpreter is
# older than that.
echo "$VERDICT" | "$ASC_PYTHON" -c 'import json,sys; d=json.load(sys.stdin); print("build status: " + d["verdict"] + " — " + d["detail"])'
echo "log: $STATUS_LOG"

if [[ -n "$EVIDENCE_PATH" ]]; then
  mkdir -p "$(dirname "$EVIDENCE_PATH")"
  printf '%s\n' "$VERDICT" > "$EVIDENCE_PATH"
  echo "evidence: $EVIDENCE_PATH"
fi

if echo "$VERDICT" | grep -q '"verdict": "valid"'; then
  exit 0
fi
exit 19
