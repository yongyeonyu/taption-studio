#!/usr/bin/env bash
# TestFlight pre-flight: prove the credentials and the candidate before spending
# an archive on them.
#
# Why this exists
# ---------------
# Without it, a wrong Issuer ID is only discovered by `altool` at the very end —
# after a ~20 minute archive and export — and the error Apple returns
# (`401 NOT_AUTHORIZED`) does not say whether the Issuer ID, the Key ID or the
# .p8 is at fault. This checks the identity *and* the candidate first, and gives
# each failure its own exit code.
#
# It checks, in order:
#   1. the committed declaration parses                (10)
#   2. the .p8 exists and is an EC P-256 key           (11)
#   3. the project's bundle id / team id agree with it
#   4. AppVersion and the project agree on version/build
#   5. Scripts/validate_version.sh passes
#   6. the working tree is clean                       (15)
#   7. this version+build has not already been delivered (14)
#   8. Apple accepts the Issuer ID / Key ID pair        (12)
#   9. that key can see the app                         (13)
#
# Steps 8-9 need the network; `--skip-network` stops after step 7.
#
# Usage:
#   ios/Scripts/testflight_preflight.sh
#   ios/Scripts/testflight_preflight.sh --skip-network
#   ios/Scripts/testflight_preflight.sh --ipa ios/Reports/TestFlightExport/Taption.ipa

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASC_REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
# shellcheck source=lib/appstoreconnect.sh
source "$SCRIPT_DIR/lib/appstoreconnect.sh"

SKIP_NETWORK=0
SKIP_TREE=0
IPA_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-network) SKIP_NETWORK=1; shift ;;
    --skip-tree-check) SKIP_TREE=1; shift ;;
    --ipa) IPA_PATH="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,30p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

FAILURES=()
EXIT_CODE=0

pass() { printf '  ok    %s\n' "$1"; }
fail() {
  # fail <exit-code> <gate> <detail>
  printf '  FAIL  %-22s %s\n' "$2" "$3"
  FAILURES+=("$2: $3")
  if [[ "$EXIT_CODE" -eq 0 ]]; then EXIT_CODE="$1"; fi
}

echo "TestFlight pre-flight — $ASC_REPO_ROOT"
echo

# --- 1-2. declaration and key -------------------------------------------------
echo "[1/9] credentials declaration and key"
RESOLVED="$(asc_resolve)" || true
if [[ -z "$RESOLVED" ]]; then
  fail "$ASC_EXIT_CONFIG" config "appstoreconnect_config.py produced no output"
  echo; echo "pre-flight FAILED"; exit "$ASC_EXIT_CODE"
fi

ISSUER_ID="$(asc_json_field "$RESOLVED" issuerID)"
KEY_ID="$(asc_json_field "$RESOLVED" keyID)"
KEY_PATH="$(asc_json_field "$RESOLVED" keyPath)"
BUNDLE_ID="$(asc_json_field "$RESOLVED" bundleID)"
TEAM_ID="$(asc_json_field "$RESOLVED" teamID)"
ISSUER_SOURCE="$(asc_json_field "$RESOLVED" issuerSource)"

STATIC_PROBLEMS="$("$ASC_PYTHON" - "$RESOLVED" <<'PY'
import json, sys
payload = json.loads(sys.argv[1])
for problem in payload.get("problems") or []:
    print(f"{problem['gate']}\t{problem['detail']}")
PY
)"

if [[ -n "$STATIC_PROBLEMS" ]]; then
  while IFS=$'\t' read -r gate detail; do
    [[ -n "$gate" ]] || continue
    case "$gate" in
      config|issuer_id_format|key_id_format) fail "$ASC_EXIT_CONFIG" "$gate" "$detail" ;;
      *) fail "$ASC_EXIT_KEY" "$gate" "$detail" ;;
    esac
  done <<< "$STATIC_PROBLEMS"
else
  pass "config + key ($KEY_ID, key at $KEY_PATH)"
  [[ "$ISSUER_SOURCE" == "environment" ]] && \
    echo "        note: Issuer ID came from ASC_API_ISSUER, not the committed config"
fi

# --- 3. project identity agrees with the declaration --------------------------
# Read from the app target's own Release configuration: the project also
# carries `com.taption.studioTests`, so "the project's bundle id" is ambiguous
# unless it is asked per target.
echo "[2/9] project identity"
PROJECT_SETTINGS="$(asc_project_settings)"
if [[ -z "$PROJECT_SETTINGS" ]]; then
  fail "$ASC_EXIT_CONFIG" project_settings "cannot resolve the app target's Release settings"
  PROJECT_BUNDLE=""; PROJECT_TEAM=""; PROJECT_VERSION=""; PROJECT_BUILD=""
else
  PROJECT_BUNDLE="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^PRODUCT_BUNDLE_IDENTIFIER=//p')"
  PROJECT_TEAM="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^DEVELOPMENT_TEAM=//p')"
  PROJECT_VERSION="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^MARKETING_VERSION=//p')"
  PROJECT_BUILD="$(printf '%s\n' "$PROJECT_SETTINGS" | sed -n 's/^CURRENT_PROJECT_VERSION=//p')"
fi
if [[ "$PROJECT_BUNDLE" == "$BUNDLE_ID" ]]; then
  pass "bundle id $BUNDLE_ID"
else
  fail "$ASC_EXIT_CONFIG" bundle_id \
    "app target has ${PROJECT_BUNDLE:-<unresolved>}, config says $BUNDLE_ID"
fi
if [[ "$PROJECT_TEAM" == "$TEAM_ID" ]]; then
  pass "team id $TEAM_ID"
else
  fail "$ASC_EXIT_CONFIG" team_id \
    "app target has ${PROJECT_TEAM:-<unresolved>}, config says $TEAM_ID"
fi

# --- 4. version consistency ---------------------------------------------------
echo "[3/9] candidate version"
APP_VERSION="$(asc_appversion_value current)"
APP_BUILD="$(asc_appversion_value initialBuildNumber)"
if [[ -n "$APP_VERSION" && "$APP_VERSION" == "$PROJECT_VERSION" ]]; then
  pass "version $APP_VERSION"
else
  fail "$ASC_EXIT_CONFIG" version \
    "AppVersion.current=${APP_VERSION:-<none>} project=${PROJECT_VERSION:-<none>}"
fi
if [[ -n "$APP_BUILD" && "$APP_BUILD" == "$PROJECT_BUILD" ]]; then
  pass "build $APP_BUILD"
else
  fail "$ASC_EXIT_CONFIG" build \
    "AppVersion.initialBuildNumber=${APP_BUILD:-<none>} project=${PROJECT_BUILD:-<none>}"
fi

# --- 5. the repo's own version validator --------------------------------------
echo "[4/9] Scripts/validate_version.sh"
if [[ -x "$ASC_IOS_DIR/Scripts/validate_version.sh" ]]; then
  if ( cd "$ASC_IOS_DIR" && ./Scripts/validate_version.sh ) >${TMPDIR:-/tmp}/asc-validate-version.log 2>&1; then
    pass "validate_version.sh"
  else
    fail "$ASC_EXIT_CONFIG" validate_version \
      "validate_version.sh failed (log: ${TMPDIR:-/tmp}/asc-validate-version.log)"
  fi
else
  fail "$ASC_EXIT_CONFIG" validate_version "Scripts/validate_version.sh missing"
fi

# --- 6. clean tree ------------------------------------------------------------
echo "[5/9] working tree"
if [[ "$SKIP_TREE" == "1" ]]; then
  echo "  skip  (--skip-tree-check)"
elif asc_require_clean_tree "$ASC_REPO_ROOT"; then
  pass "no tracked changes"
else
  fail "$ASC_EXIT_DIRTY_TREE" dirty_tree \
    "tracked files changed; archive_testflight.sh would reject the archive"
fi

# --- 6b. PostHog project key (PHG1208A01) -------------------------------------
# The key lives in a git-ignored local xcconfig. An archive without it builds
# but sends neither usage statistics nor problem reports.
echo "[5b/9] PostHog project key"
if POSTHOG_KEY_NOTE="$("$SCRIPT_DIR/check_posthog_local_key.sh" 2>&1)"; then
  pass "local key file has a value"
else
  fail "$ASC_EXIT_CONFIG" posthog_key "$(printf '%s' "$POSTHOG_KEY_NOTE" | head -1)"
fi

# --- 6c. subtitle-learning model table (PERS1201A01 G1) ------------------------
# The base-model rows live in the matrix, the Mac trainer and the app catalog.
# An adapter trained against a row the app does not carry is rejected on device.
echo "[5c/9] subtitle-learning model table"
if python3 "$SCRIPT_DIR/audit_subtitle_learning_model_table.py" >/dev/null 2>&1; then
  pass "matrix, trainer and app catalog agree"
else
  fail "$ASC_EXIT_CONFIG" learning_model_table \
    "model tables differ; run ios/Scripts/audit_subtitle_learning_model_table.py"
fi

# --- 7. build not already delivered ------------------------------------------
echo "[6/9] build not already delivered"
if asc_build_already_delivered "$APP_VERSION" "$APP_BUILD"; then
  fail "$ASC_EXIT_BUILD_DELIVERED" build_delivered \
    "$APP_VERSION ($APP_BUILD) already has delivery evidence; cut the next build first"
else
  pass "$APP_VERSION ($APP_BUILD) has no delivery evidence yet"
fi

# --- optional: IPA readback ---------------------------------------------------
if [[ -n "$IPA_PATH" ]]; then
  echo "[7/9] IPA readback"
  IPA_JSON="$(asc_resolve --ipa "$IPA_PATH" 2>/dev/null)" || true
  IPA_LINE="$("$ASC_PYTHON" - "$IPA_JSON" <<'PY'
import json, sys
try:
    payload = json.loads(sys.argv[1])
except Exception:
    print(""); raise SystemExit
ipa = payload.get("ipa") or {}
if not ipa:
    print("")
else:
    print(f"{ipa.get('bundleID')}\t{ipa.get('version')}\t{ipa.get('build')}")
PY
)"
  if [[ -z "$IPA_LINE" ]]; then
    fail "$ASC_EXIT_EXPORT" ipa "cannot read IPA identity: $IPA_PATH"
  else
    IFS=$'\t' read -r IPA_BUNDLE IPA_VERSION IPA_BUILD <<< "$IPA_LINE"
    if [[ "$IPA_BUNDLE" == "$BUNDLE_ID" && "$IPA_VERSION" == "$APP_VERSION" \
          && "$IPA_BUILD" == "$APP_BUILD" ]]; then
      pass "IPA is $IPA_BUNDLE $IPA_VERSION ($IPA_BUILD)"
    else
      fail "$ASC_EXIT_EXPORT" ipa \
        "IPA is $IPA_BUNDLE $IPA_VERSION ($IPA_BUILD), candidate is $BUNDLE_ID $APP_VERSION ($APP_BUILD)"
    fi
  fi
else
  echo "[7/9] IPA readback"
  echo "  skip  (no --ipa)"
fi

# --- 8-9. live authentication and app visibility -----------------------------
# altool returns exit status 0 even when Apple answers 401 — it prints the error
# and "No applications found." and still exits 0. Judging this by exit status
# therefore reports a wrong Issuer ID as a success, so the log content is the
# verdict here.
echo "[8/9] Apple authentication"
echo "[9/9] app visibility"
if [[ "$SKIP_NETWORK" == "1" ]]; then
  echo "  skip  authentication (--skip-network)"
  echo "  skip  app visibility (--skip-network)"
else
  LIST_LOG="${TMPDIR:-/tmp}/asc-list-apps.log"
  xcrun altool --list-apps --api-key "$KEY_ID" --api-issuer "$ISSUER_ID" \
    --output-format json >"$LIST_LOG" 2>&1 || true

  AUTH_VERDICT="$("$ASC_PYTHON" - "$LIST_LOG" "$BUNDLE_ID" <<'PY'
import json, sys

path, bundle_id = sys.argv[1], sys.argv[2]
try:
    text = open(path, encoding="utf-8", errors="ignore").read()
except OSError:
    print("auth\tskip\tcannot read altool log")
    raise SystemExit

if "NOT_AUTHORIZED" in text or "status code 401" in text:
    print("auth\tfail\tApple returned 401 NOT_AUTHORIZED")
    raise SystemExit

# altool prints a "Running altool at path ..." preamble before the JSON, and the
# payload is a top-level *array* of apps. Slicing from the first "{" therefore
# starts inside the first element and never parses — the earlier version of this
# check did exactly that and reported a healthy credential as broken.
starts = [index for index in (text.find("["), text.find("{")) if index >= 0]
if not starts:
    print("auth\tfail\taltool printed no app list")
    raise SystemExit
try:
    payload = json.loads(text[min(starts):])
except json.JSONDecodeError as error:
    print("auth\tfail\taltool output is not valid JSON (%s)" % error)
    raise SystemExit

if isinstance(payload, dict):
    apps = payload.get("apps") or payload.get("app") or payload.get("data") or []
    if isinstance(apps, dict):
        apps = [apps]
else:
    apps = payload

apps = [app for app in apps if isinstance(app, dict)]
if not apps:
    print("auth\tfail\tApple returned an empty app list")
    raise SystemExit

print("auth\tok\tApple accepted the pair (%d apps visible)" % len(apps))


def bundle_of(app):
    for key in ("bundleId", "bundleID", "bundle_id"):
        value = app.get(key)
        if value:
            return str(value)
    attributes = app.get("attributes")
    if isinstance(attributes, dict):
        return str(attributes.get("bundleId") or "")
    return ""


visible = any(bundle_of(app) == bundle_id for app in apps)
if visible:
    print("app\tok\t%s is visible to this key" % bundle_id)
else:
    names = ", ".join(bundle_of(app) or "?" for app in apps)
    print("app\tfail\t%s not in this key's apps (%s)" % (bundle_id, names))
PY
)"

  while IFS=$'\t' read -r gate verdict detail; do
    [[ -n "$gate" ]] || continue
    case "$gate:$verdict" in
      auth:ok) pass "$detail" ;;
      app:ok) pass "$detail" ;;
      auth:fail) fail "$ASC_EXIT_AUTH" authentication "$detail (log: $LIST_LOG)" ;;
      app:fail) fail "$ASC_EXIT_APP_NOT_VISIBLE" app_visibility "$detail (log: $LIST_LOG)" ;;
      *) fail "$ASC_EXIT_AUTH" authentication "${detail:-unknown}" ;;
    esac
  done <<< "$AUTH_VERDICT"

  if grep -q "NOT_AUTHORIZED" "$LIST_LOG" 2>/dev/null; then
    echo "        A 401 says nothing about the build — the Issuer ID / Key ID pair is wrong:"
    echo "          a) the Issuer ID may be a near-miss transcription of the real one"
    echo "             (Apple's Issuer IDs are opaque; one wrong character still parses"
    echo "             as a valid UUID and still returns 401), or"
    echo "          b) Issuer $ISSUER_ID may belong to a different team than AuthKey_${KEY_ID}.p8, or"
    echo "          c) that key may have been revoked in App Store Connect."
    echo "        Compare against the machine's own record first:"
    echo "          cat ~/.appstoreconnect/issuer-id.txt"
    echo "        Then confirm at App Store Connect ▸ Users and Access ▸ Integrations."
  fi
fi

# --- verdict ------------------------------------------------------------------
echo
if [[ "${#FAILURES[@]}" -eq 0 ]]; then
  echo "pre-flight PASSED — $APP_VERSION ($APP_BUILD), $BUNDLE_ID, Issuer $ISSUER_ID"
  exit 0
fi

echo "pre-flight FAILED (exit $EXIT_CODE) — ${#FAILURES[@]} problem(s):"
for failure in "${FAILURES[@]}"; do
  echo "  - $failure"
done
exit "$EXIT_CODE"
