#!/usr/bin/env bash
# Throwaway-repo test for scripts/hooks/pre-commit. Never touches the real repo.
set -uo pipefail

HOOK_SRC="/Users/u_mo_c/Documents/taption studio/scripts/hooks/pre-commit"
HOOK_LIB_SRC="/Users/u_mo_c/Documents/taption studio/scripts/hooks/lib/is_test_path.sh"
SANDBOX="$(mktemp -d /tmp/taption-hook-test.XXXXXX)"
PASS=0
FAIL=0

ok()   { PASS=$((PASS + 1)); echo "  ok   - $1"; }
bad()  { FAIL=$((FAIL + 1)); echo "  FAIL - $1"; }

setup_repo() {
  # Leave the repo directory before deleting it: removing the current working
  # directory makes every later `cd` and subprocess fail with uv_cwd/ENOENT.
  cd "$SANDBOX" || exit 1
  rm -rf "$SANDBOX/repo"
  mkdir -p "$SANDBOX/repo"
  cd "$SANDBOX/repo" || exit 1
  git init -q .
  git config user.email "t@example.com"
  git config user.name "t"
  git config commit.gpgsign false
  mkdir -p ios/TaptionTests/Core/Export ios/TaptionTests/Fixtures ios/TaptionUITests src src/Contests
  echo "test" > ios/TaptionTests/Core/Export/BurnedSubtitleExportContentSyncTests.swift
  # This repository's dominant extension naming: the file does not end in
  # `Tests.swift`, so a name-only matcher misses it.
  echo "ext" > "ios/TaptionTests/Core/ContentViewModelTests+Boundary.swift"
  # A fixture inside a test directory: deleting it breaks tests silently too.
  echo "{}" > ios/TaptionTests/Fixtures/sample.json
  # An Objective-C test: a different extension.
  echo "objc" > ios/TaptionTests/Core/OfflineNoiseReductionPrototypeBridgeTests.m
  # A test-directory file with no test-like name at all.
  echo "ui" > ios/TaptionUITests/HelpCaptureScripts.swift
  echo "prod" > src/Feature.swift
  echo "x" > scripts_test_placeholder.txt 2>/dev/null || true
  echo "t" > test_something.py
  # Negative controls: must NOT be treated as tests.
  echo "contest" > src/Contests/index.swift
  echo "att" > src/AttestationHelper.swift
  git add -A
  git commit -qm "init"
  cp "$HOOK_SRC" .git/hooks/pre-commit
  # The hook sources its matcher from lib/ relative to its own location, so the
  # copy has to bring the lib along.
  mkdir -p .git/hooks/lib
  cp "$HOOK_LIB_SRC" .git/hooks/lib/is_test_path.sh
  # pre-commit calls check_sensitive.sh from its own directory.
  cp "$(dirname "$HOOK_SRC")/check_sensitive.sh" "$(dirname "$HOOK_SRC")/sensitive_allowlist.txt" .git/hooks/
  chmod +x .git/hooks/check_sensitive.sh
  chmod +x .git/hooks/pre-commit
}

run_hook() { .git/hooks/pre-commit >/dev/null 2>"$SANDBOX/err.txt"; echo $?; }

echo "== 1. staged deletion of a Tests/ file is blocked"
setup_repo
rm ios/TaptionTests/Core/Export/BurnedSubtitleExportContentSyncTests.swift
git add -A
rc="$(run_hook)"
[[ "$rc" == "1" ]] && ok "exit 1" || bad "expected exit 1, got $rc"
grep -q "BurnedSubtitleExportContentSyncTests.swift" "$SANDBOX/err.txt" \
  && ok "names the file" || bad "did not name the file"
grep -q "ALLOW_TEST_DELETION=1" "$SANDBOX/err.txt" \
  && ok "documents the bypass" || bad "missing bypass hint"

echo "== 2. the documented bypass works"
rc="$(ALLOW_TEST_DELETION=1 .git/hooks/pre-commit >/dev/null 2>&1; echo $?)"
[[ "$rc" == "0" ]] && ok "bypass exits 0" || bad "bypass exited $rc"

echo "== 3. staged deletion of a test_*.py is blocked"
setup_repo
rm test_something.py
git add -A
rc="$(run_hook)"
[[ "$rc" == "1" ]] && ok "exit 1" || bad "expected exit 1, got $rc"

echo "== 4. deleting a production file is allowed"
setup_repo
rm src/Feature.swift
git add -A
rc="$(run_hook)"
[[ "$rc" == "0" ]] && ok "exit 0" || bad "expected exit 0, got $rc"

echo "== 5. deleting an unrelated file is allowed"
setup_repo
echo "y" > README.md
git add -A
git commit -qm "add readme"
rm README.md
git add -A
rc="$(run_hook)"
[[ "$rc" == "0" ]] && ok "exit 0" || bad "expected exit 0, got $rc"

echo "== 6. nothing staged at all is allowed"
setup_repo
rc="$(run_hook)"
[[ "$rc" == "0" ]] && ok "exit 0" || bad "expected exit 0, got $rc"

echo "== 7. a rename out of Tests/ is caught (as a deletion of the old path)"
setup_repo
git mv ios/TaptionTests/Core/Export/BurnedSubtitleExportContentSyncTests.swift \
       src/BurnedSubtitleExportContentSyncTests.swift 2>/dev/null
git add -A
rc="$(run_hook)"
if [[ "$rc" == "1" ]]; then
  ok "exit 1 (rename out of the suite counts as removal)"
else
  # With --no-renames git may present this as D + A, or as R; either way the
  # guard must not silently allow a test to leave the suite.
  bad "expected exit 1, got $rc"
fi

echo "== 8. modifying (not deleting) a test file is allowed"
setup_repo
echo "more" >> ios/TaptionTests/Core/Export/BurnedSubtitleExportContentSyncTests.swift
git add -A
rc="$(run_hook)"
[[ "$rc" == "0" ]] && ok "exit 0" || bad "expected exit 0, got $rc"

# --- regression cover for the naming/directory shapes this repo actually uses --

echo "== 9. a 'Tests+Extension.swift' file is blocked (does not end in Tests.swift)"
setup_repo
rm "ios/TaptionTests/Core/ContentViewModelTests+Boundary.swift"
git add -A
rc="$(run_hook)"
[[ "$rc" == "1" ]] && ok "exit 1" || bad "expected exit 1, got $rc"
grep -q "ContentViewModelTests+Boundary.swift" "$SANDBOX/err.txt" \
  && ok "names the file" || bad "did not name the file"

echo "== 10. a fixture inside a test directory is blocked"
setup_repo
rm ios/TaptionTests/Fixtures/sample.json
git add -A
rc="$(run_hook)"
[[ "$rc" == "1" ]] && ok "exit 1" || bad "expected exit 1, got $rc"

echo "== 11. an Objective-C (*Tests.m) file is blocked"
setup_repo
rm ios/TaptionTests/Core/OfflineNoiseReductionPrototypeBridgeTests.m
git add -A
rc="$(run_hook)"
[[ "$rc" == "1" ]] && ok "exit 1" || bad "expected exit 1, got $rc"

echo "== 12. a test-directory file with no test-like name is blocked"
setup_repo
rm ios/TaptionUITests/HelpCaptureScripts.swift
git add -A
rc="$(run_hook)"
[[ "$rc" == "1" ]] && ok "exit 1" || bad "expected exit 1, got $rc"

echo "== 13. 'Contests/' is not mistaken for 'tests/'"
setup_repo
rm src/Contests/index.swift
git add -A
rc="$(run_hook)"
[[ "$rc" == "0" ]] && ok "exit 0" || bad "expected exit 0, got $rc"

echo "== 14. a name containing 'Test' but not a test file is allowed"
setup_repo
rm src/AttestationHelper.swift
git add -A
rc="$(run_hook)"
[[ "$rc" == "0" ]] && ok "exit 0" || bad "expected exit 0, got $rc"

echo "== 15. a missing matcher fails closed (nothing staged, still exit 1)"
setup_repo
rm .git/hooks/lib/is_test_path.sh
rc="$(run_hook)"
# With nothing staged a healthy hook exits 0, so exit 1 here proves the missing
# lib is refused rather than silently turning the guard off.
[[ "$rc" == "1" ]] && ok "exit 1 (fails closed)" || bad "expected exit 1, got $rc"
grep -q "cannot load" "$SANDBOX/err.txt" \
  && ok "says the matcher is missing" || bad "did not explain the failure"

echo
echo "passed=$PASS failed=$FAIL"
rm -rf "$SANDBOX"
[[ "$FAIL" == "0" ]]
