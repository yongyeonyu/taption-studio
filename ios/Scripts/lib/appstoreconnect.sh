#!/usr/bin/env bash
# Shared helpers for the TestFlight pipeline.
#
# Every script that needs the Issuer ID, Key ID or key path goes through here,
# and here goes through `appstoreconnect_config.py`. That keeps one resolution
# path: `ios/Config/AppStoreConnect.json` (committed, non-secret) plus the
# `ASC_API_KEY` / `ASC_API_ISSUER` overrides. Nothing else reads those values
# directly, so a run can always state where its credentials came from.
#
# Callers must set ASC_REPO_ROOT before sourcing, or accept the default of the
# directory two levels above this file.

if [[ -z "${ASC_REPO_ROOT:-}" ]]; then
  ASC_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
fi

ASC_IOS_DIR="$ASC_REPO_ROOT/ios"
# PATH `python3`, matching the other scripts in this directory. The module uses
# `from __future__ import annotations`, so it runs on older interpreters too.
ASC_PYTHON="${ASC_PYTHON:-python3}"
ASC_CONFIG_MODULE="$ASC_IOS_DIR/Scripts/appstoreconnect_config.py"
ASC_PROJECT_FILE="$ASC_IOS_DIR/taption.xcodeproj/project.pbxproj"
ASC_EVIDENCE_DIR="$ASC_IOS_DIR/Reports/TestFlight"

# Exit codes, kept distinct so a wrapper can tell "credentials" from "build".
ASC_EXIT_CONFIG=10        # declaration missing/malformed
ASC_EXIT_KEY=11           # .p8 missing or not an EC P-256 key
ASC_EXIT_AUTH=12          # Apple rejected the Issuer ID / Key ID pair
ASC_EXIT_APP_NOT_VISIBLE=13
ASC_EXIT_BUILD_DELIVERED=14
ASC_EXIT_DIRTY_TREE=15
ASC_EXIT_ARCHIVE=16
ASC_EXIT_EXPORT=17
ASC_EXIT_UPLOAD=18
ASC_EXIT_VERIFY=19

asc_resolve() {
  "$ASC_PYTHON" "$ASC_CONFIG_MODULE" --repo-root "$ASC_REPO_ROOT" --json "$@"
}

asc_json_field() {
  # asc_json_field <json> <field> — prints empty for null/missing.
  "$ASC_PYTHON" - "$@" <<'PY'
import json, sys
payload = json.loads(sys.argv[1])
value = payload.get(sys.argv[2])
print("" if value is None else value)
PY
}

# The app target's Release build settings as KEY=VALUE lines. Resolved per
# target because the project also carries test targets with their own bundle id.
asc_project_settings() {
  "$ASC_PYTHON" "$ASC_CONFIG_MODULE" --repo-root "$ASC_REPO_ROOT" --project-settings
}

# The single distinct value of a build setting, or empty when the project has
# several (which would mean the target set is inconsistent and must not be
# guessed at).
asc_project_setting() {
  local name="$1"
  [[ -f "$ASC_PROJECT_FILE" ]] || return 0
  awk -v key="$name" '
    index($0, key) {
      line = $0
      if (line !~ "^[[:space:]]*" key "[[:space:]]*=") next
      sub(/^[^=]*=[[:space:]]*/, "", line)
      sub(/;.*/, "", line)
      gsub(/[[:space:]"]/, "", line)
      if (line == "") next
      if (!(line in seen)) { seen[line] = 1; count++; value = line }
    }
    END { if (count == 1) print value }
  ' "$ASC_PROJECT_FILE"
}

asc_appversion_value() {
  # asc_appversion_value <field>  — e.g. current / initialBuildNumber
  local field="$1" file="$ASC_IOS_DIR/Taption/Core/Common/AppVersion.swift"
  [[ -f "$file" ]] || return 0
  sed -n "s/.*static let $field = \"\\([^\"]*\\)\".*/\\1/p" "$file" | head -1
}

asc_evidence_path() {
  local version="$1" build="$2"
  printf '%s/%s-%s.json\n' "$ASC_EVIDENCE_DIR" "$version" "$build"
}

# A build counts as delivered only when a previous run recorded a successful
# upload for exactly this version+build. TestFlight silently rejects a duplicate
# build number, so this is what turns that into a clear pre-flight stop.
asc_build_already_delivered() {
  local version="$1" build="$2" path
  path="$(asc_evidence_path "$version" "$build")"
  [[ -f "$path" ]] || return 1
  "$ASC_PYTHON" - "$path" <<'PY'
import json, sys
try:
    payload = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    sys.exit(1)
upload = payload.get("upload") or {}
sys.exit(0 if upload.get("delivered") is True else 1)
PY
}

asc_require_clean_tree() {
  local repo="$1" dirty
  dirty="$(git -C "$repo" status --porcelain --untracked-files=no)"
  if [[ -n "$dirty" ]]; then
    printf '%s\n' "$dirty" >&2
    return 1
  fi
  return 0
}
