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
# Two sources are read, in this order:
#
#   1. the upload log itself. `altool --upload-app` already polls processing and
#      prints the outcome in its own success block, together with
#      `DELIVERY-UUID`. That block is Apple's answer about *this* upload, so it
#      is decisive on its own and needs no second query.
#   2. `altool --build-status --delivery-id <DELIVERY-UUID>`, when the log has no
#      status block yet (an interrupted upload, or a log captured mid-flight).
#
# Do not substitute "the first UUID in the log" for `DELIVERY-UUID`: the log also
# carries the CDUploads bookkeeping id, and asking `--build-status` about that id
# returns 404 "no resource of type 'builds'".
#
# Usage:
#   verify_testflight_upload.sh --delivery-id <uuid> [--wait]
#   verify_testflight_upload.sh --apple-id <email> --bundle-version <version>
#   verify_testflight_upload.sh --from-upload-log <path>   # read the log's block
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
    -h|--help) sed -n '2,40p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

# Reads whatever decisive facts a log holds. Prints one JSON object; an empty
# "verdict" means "not decidable from this log".
read_log_facts() {
  "$ASC_PYTHON" - "$1" <<'PY'
import json, re, sys

path = sys.argv[1]
try:
    text = open(path, encoding="utf-8", errors="ignore").read()
except OSError:
    print(json.dumps({"verdict": "", "detail": "cannot read log", "deliveryID": "",
                      "buildStatus": "", "importStatus": "",
                      "isOnAppStoreConnect": None, "log": path}))
    raise SystemExit


def field(name):
    match = re.search(name + r":\s*([A-Za-z0-9_.-]+)", text)
    return match.group(1) if match else ""


delivery = field("DELIVERY-UUID")
build_state = field("BUILD-STATUS")
import_state = field("IMPORT-STATUS")
on_asc = field("IS-ON-APP-STORE-CONNECT")

if "NOT_AUTHORIZED" in text or "status code 401" in text:
    verdict, detail = "fail", "Apple returned 401 NOT_AUTHORIZED"
elif build_state == "VALID" and import_state == "VALID":
    verdict, detail = "valid", "build=VALID import=VALID (read from the upload log)"
elif build_state or import_state:
    verdict, detail = "pending", "build=" + (build_state or "?") + " import=" + (import_state or "?")
else:
    verdict, detail = "", ""

print(json.dumps({
    "verdict": verdict,
    "detail": detail,
    "deliveryID": delivery,
    "buildStatus": build_state,
    "importStatus": import_state,
    "isOnAppStoreConnect": on_asc.lower() == "true" if on_asc else None,
    "log": path,
}))
PY
}

json_field() {
  "$ASC_PYTHON" -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1]) or "")' "$1"
}

VERDICT=""
STATUS_LOG=""

if [[ -n "$UPLOAD_LOG" ]]; then
  if [[ ! -f "$UPLOAD_LOG" ]]; then
    echo "upload log not found: $UPLOAD_LOG" >&2
    exit 19
  fi
  LOG_FACTS="$(read_log_facts "$UPLOAD_LOG")"
  LOG_VERDICT="$(printf '%s' "$LOG_FACTS" | json_field verdict)"
  LOG_DELIVERY="$(printf '%s' "$LOG_FACTS" | json_field deliveryID)"
  if [[ -n "$LOG_VERDICT" ]]; then
    VERDICT="$LOG_FACTS"
  else
    # No status block yet: fall back to asking Apple about the recorded delivery.
    DELIVERY_ID="${DELIVERY_ID:-$LOG_DELIVERY}"
    if [[ -z "$DELIVERY_ID" ]]; then
      echo "no DELIVERY-UUID in $UPLOAD_LOG and no status block — the upload did not reach Apple" >&2
      tail -20 "$UPLOAD_LOG" >&2 || true
      exit 19
    fi
  fi
fi

if [[ -z "$VERDICT" ]]; then
  if [[ -z "$DELIVERY_ID" && -z "$APPLE_ID" ]]; then
    echo "need --delivery-id, --from-upload-log or --apple-id/--bundle-version" >&2
    exit 2
  fi

  RESOLVED="$(asc_resolve)" || true
  ISSUER_ID="$(asc_json_field "$RESOLVED" issuerID)"
  KEY_ID="$(asc_json_field "$RESOLVED" keyID)"

  STATUS_LOG="${TMPDIR:-/tmp}/asc-build-status.log"
  STATUS_ARGS=(--build-status --api-key "$KEY_ID" --api-issuer "$ISSUER_ID")
  if [[ -n "$DELIVERY_ID" ]]; then
    STATUS_ARGS+=(--delivery-id "$DELIVERY_ID")
  else
    STATUS_ARGS+=(--apple-id "$APPLE_ID" --bundle-version "$BUNDLE_VERSION")
  fi
  [[ "$WAIT" == "1" ]] && STATUS_ARGS+=(--wait)

  xcrun altool ${STATUS_ARGS[@]+"${STATUS_ARGS[@]}"} >"$STATUS_LOG" 2>&1 || true
  VERDICT="$(read_log_facts "$STATUS_LOG")"
fi

# Formatted with concatenation rather than an f-string: f-string expressions
# may not contain backslashes before Python 3.12, and the system interpreter is
# older than that.
printf '%s' "$VERDICT" | "$ASC_PYTHON" -c 'import json,sys; d=json.load(sys.stdin); print("build status: " + (d["verdict"] or "unknown") + " — " + d["detail"])'
if [[ -n "$STATUS_LOG" ]]; then
  echo "log: $STATUS_LOG"
fi

if [[ -n "$EVIDENCE_PATH" ]]; then
  mkdir -p "$(dirname "$EVIDENCE_PATH")"
  printf '%s\n' "$VERDICT" > "$EVIDENCE_PATH"
  echo "evidence: $EVIDENCE_PATH"
fi

if [[ "$(printf '%s' "$VERDICT" | json_field verdict)" == "valid" ]]; then
  exit 0
fi
exit 19
