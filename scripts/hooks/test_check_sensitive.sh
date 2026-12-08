#!/usr/bin/env bash
# Throwaway-repo test for scripts/hooks/check_sensitive.sh. Never touches the
# real repo. Run: bash scripts/hooks/test_check_sensitive.sh
set -uo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SANDBOX="$(mktemp -d /tmp/taption-sensitive-test.XXXXXX)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "  ok   - $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL - $1"; }

cd "$SANDBOX" || exit 1
git init -q repo && cd repo || exit 1
git config user.email "t@example.com"; git config user.name "t"; git config commit.gpgsign false
mkdir -p scripts/hooks/lib
cp "$SRC_DIR/pre-commit" "$SRC_DIR/check_sensitive.sh" "$SRC_DIR/sensitive_allowlist.txt" scripts/hooks/
cp "$SRC_DIR/lib/is_test_path.sh" scripts/hooks/lib/
chmod +x scripts/hooks/pre-commit scripts/hooks/check_sensitive.sh
git config core.hooksPath scripts/hooks
echo base > base.txt && git add -A && git commit -q -m base || { echo "setup failed"; exit 1; }

# expect <blocked|allowed> <description> <path> <content> [env]
expect() {
  local want="$1" desc="$2" path="$3" content="$4" env_kv="${5:-}"
  mkdir -p "$(dirname "$path")"; printf '%s\n' "$content" > "$path"; git add -- "$path"
  local got="allowed"
  if [[ -n "$env_kv" ]]; then env "$env_kv" git commit -q -m t >/dev/null 2>&1 || got="blocked"
  else git commit -q -m t >/dev/null 2>&1 || got="blocked"; fi
  [[ "$got" == "$want" ]] && ok "$desc" || bad "$desc (wanted $want, got $got)"
  git reset -q --hard HEAD; git clean -q -fd
}

FAKE_KEY="sk-ant-$(printf 'a%.0s' $(seq 1 40))"
FAKE_ORG="org_$(printf 'Z%.0s' $(seq 1 24))"
expect blocked "API key in a doc"                     docs/a.md   "key: $FAKE_KEY"
expect blocked "private key header"                   keys/k.txt  "-----BEGIN RSA PRIVATE KEY-----"
expect blocked "account e-mail in a bridge directive" pickle-bridge/inbox/x.md "계정 \`someone@company.co.kr\`"
expect blocked "vendor organisation ID"               pickle-bridge/inbox/y.md "조직 \`$FAKE_ORG\`"
expect allowed "public support address"               docs/b.md   "Contact support@bokkiyaw.com"
expect allowed "example.com address"                  docs/c.md   "user@example.com"
expect allowed "third-party AUTHORS file"             ios/ThirdParty/x/AUTHORS "Jane <jane@gmail.com>"
expect allowed "ordinary source"                      src/a.swift "let organization_name = \"x\""
expect allowed "explicit bypass"                      docs/d.md   "owner@company.co.kr" "ALLOW_SENSITIVE=1"
expect blocked "test-deletion bypass does not skip it" docs/e.md  "key: $FAKE_KEY" "ALLOW_TEST_DELETION=1"

cd /tmp && rm -rf "$SANDBOX"
echo "passed $PASS, failed $FAIL"
(( FAIL == 0 ))
