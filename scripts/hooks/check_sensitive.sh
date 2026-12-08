#!/usr/bin/env bash
#
# check_sensitive.sh — keep API keys, tokens and personal account details out
# of GitHub (owner directive, 2026-12-08).
#
# Why this exists
# ---------------
# A bridge directive was pushed with an account e-mail and a vendor
# organisation ID in it. Nothing was leaked that authenticates, but the rule
# is simpler than judging each case: credentials and personal identifiers do
# not go into this repository. Write "see the internal Notion page" instead.
#
# Usage
#   check_sensitive.sh                 # staged changes (pre-commit)
#   check_sensitive.sh --range A..B    # commits in a range (CI)
#   check_sensitive.sh --all           # every tracked file (audit)
#
# Only ADDED lines are checked, so existing history never blocks a commit.
#
# Deliberate bypass (a false positive, or a value that is public by design):
#   ALLOW_SENSITIVE=1 git commit ...   — and say why in the commit message,
# or add the exact value to scripts/hooks/sensitive_allowlist.txt.

set -uo pipefail

if [[ "${ALLOW_SENSITIVE:-}" == "1" ]]; then
  echo "check_sensitive: ALLOW_SENSITIVE=1 — skipping." >&2
  exit 0
fi

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALLOWLIST="$HOOK_DIR/sensitive_allowlist.txt"

# Credentials: blocked everywhere.
SECRET_RE='(sk-ant-[A-Za-z0-9_-]{20,}|sk-[A-Za-z0-9]{32,}|sk_(live|test|car)_[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|ph[cx]_[A-Za-z0-9]{30,}|hf_[A-Za-z0-9]{30,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,})'
# Personal / account identifiers: blocked outside vendored third-party text.
PII_RE='([A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}|(^|[^A-Za-z0-9_])(org|acct|cus|proj|user)_[A-Za-z0-9]{16,}|010-[0-9]{4}-[0-9]{4}|[0-9]{6}-[1-4][0-9]{6})'
# Paths where third-party author e-mails legitimately appear, or that hold
# fixtures for this very check.
PII_SKIP_RE='^(ios/ThirdParty/|(.*/)?(AUTHORS|CONTRIBUTORS|LICENSE|NOTICE|COPYING)[^/]*$|ios/Taption/Resources/ThirdPartyNotices/|.*\.pbxproj$|.*/Package\.resolved$|scripts/hooks/test_check_sensitive\.sh$|scripts/hooks/sensitive_allowlist\.txt$)'
SECRET_SKIP_RE='^(scripts/hooks/test_check_sensitive\.sh$|scripts/hooks/sensitive_allowlist\.txt$)'

mode="staged"; range=""
case "${1:-}" in
  --range) mode="range"; range="${2:?--range needs A..B}" ;;
  --all)   mode="all" ;;
  "")      ;;
  *) echo "check_sensitive: unknown option $1" >&2; exit 2 ;;
esac

# Emit "path<TAB>added line" for everything under inspection.
added_lines() {
  case "$mode" in
    all)
      git grep -n -I -E "$SECRET_RE|$PII_RE" -- . 2>/dev/null \
        | sed -E 's/^([^:]+):[0-9]+:/\1\t/'
      ;;
    *)
      local diff_args=(--cached)
      [[ "$mode" == "range" ]] && diff_args=("$range")
      git diff "${diff_args[@]}" --no-color --unified=0 --diff-filter=AM --no-renames 2>/dev/null \
        | awk '
            /^\+\+\+ / { path = substr($0, 5); sub(/^b\//, "", path); next }
            /^\+/      { print path "\t" substr($0, 2) }
          '
      ;;
  esac
}

allowed() {
  # $1 = matched value. Example domains and listed public values pass.
  local value="$1"
  case "$value" in
    *@example.com|*@example.org|*@users.noreply.github.com|noreply@anthropic.com|git@github.com) return 0 ;;
  esac
  [[ -f "$ALLOWLIST" ]] && grep -v '^#' "$ALLOWLIST" | grep -q -x -F -- "$value"
}

hits=()
while IFS=$'\t' read -r path line; do
  [[ -n "${path:-}" ]] || continue
  if [[ ! "$path" =~ $SECRET_SKIP_RE ]]; then
    while IFS= read -r m; do
      [[ -n "$m" ]] || continue
      allowed "$m" || hits+=("$path: credential-like value: ${m:0:12}…")
    done < <(printf '%s\n' "$line" | grep -o -E -- "$SECRET_RE" || true)
  fi
  if [[ ! "$path" =~ $PII_SKIP_RE ]]; then
    while IFS= read -r m; do
      [[ -n "$m" ]] || continue
      m="$(printf '%s' "$m" | sed -E 's/^[^A-Za-z0-9]//')"
      allowed "$m" || hits+=("$path: personal/account identifier: $m")
    done < <(printf '%s\n' "$line" | grep -o -E -- "$PII_RE" || true)
  fi
done < <(added_lines)

(( ${#hits[@]} == 0 )) && exit 0

{
  echo ""
  echo "check_sensitive: ${#hits[@]} value(s) that must not go to GitHub:"
  printf '%s\n' "${hits[@]}" | sort -u | sed 's/^/  - /'
  echo ""
  echo "Remove the value and point to where it lives instead (for example"
  echo "\"see the internal Notion page\"). If it is public by design, add the"
  echo "exact value to scripts/hooks/sensitive_allowlist.txt, or bypass once:"
  echo ""
  echo "  ALLOW_SENSITIVE=1 git commit ...   (say why in the commit message)"
  echo ""
} >&2
exit 1
