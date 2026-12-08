#!/usr/bin/env bash
#
# install_git_hooks.sh — point this clone at the versioned hooks (Q15 = A).
#
# `git config core.hooksPath` is per-clone configuration, so it cannot be
# committed; the hooks themselves can, and are, under scripts/hooks/. Run this
# once after cloning.
#
# Usage:
#   scripts/install_git_hooks.sh          # install
#   scripts/install_git_hooks.sh --check  # report without changing anything
#   scripts/install_git_hooks.sh --remove # restore git's default .git/hooks

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

HOOKS_DIR="scripts/hooks"
HOOK_LIB="$HOOKS_DIR/lib/is_test_path.sh"
MODE="${1:-install}"

# The pre-commit hook fails closed when its matcher is missing, so a green
# `--check` that ignored the lib would be a false all-clear.
missing=()
[[ -f "$HOOKS_DIR/pre-commit" ]] || missing+=("$HOOKS_DIR/pre-commit")
[[ -f "$HOOK_LIB" ]] || missing+=("$HOOK_LIB")
[[ -f "$HOOKS_DIR/check_sensitive.sh" ]] || missing+=("$HOOKS_DIR/check_sensitive.sh")

case "$MODE" in
  --check)
    current="$(git config --get core.hooksPath || true)"
    status=0
    if [[ "$current" != "$HOOKS_DIR" ]]; then
      echo "not installed: core.hooksPath = ${current:-<unset>} (expected $HOOKS_DIR)"
      status=1
    fi
    if (( ${#missing[@]} > 0 )); then
      echo "incomplete: missing ${missing[*]}"
      status=1
    fi
    if (( status == 0 )); then
      echo "installed: core.hooksPath = $HOOKS_DIR"
      echo "matcher:   $HOOK_LIB"
    fi
    exit "$status"
    ;;
  --remove)
    git config --unset core.hooksPath 2>/dev/null || true
    echo "removed core.hooksPath; git is back to .git/hooks (which has no pre-commit)"
    exit 0
    ;;
  install)
    ;;
  *)
    echo "unknown option: $MODE (use --check or --remove)" >&2
    exit 2
    ;;
esac

if (( ${#missing[@]} > 0 )); then
  echo "cannot install: missing ${missing[*]}" >&2
  exit 1
fi

[[ -x "$HOOKS_DIR/pre-commit" ]] || chmod +x "$HOOKS_DIR/pre-commit"
[[ -x "$HOOKS_DIR/check_sensitive.sh" ]] || chmod +x "$HOOKS_DIR/check_sensitive.sh"
git config core.hooksPath "$HOOKS_DIR"

echo "installed: core.hooksPath = $HOOKS_DIR"
echo "hooks:"
for hook in "$HOOKS_DIR"/*; do
  [[ -f "$hook" && -x "$hook" ]] || continue
  # Git hooks are extension-less; `test_pre_commit.sh` lives here too but is a
  # test for the hook, not a hook.
  [[ "${hook##*/}" == *.sh ]] && continue
  echo "  - ${hook##*/}"
done
echo "matcher: $HOOK_LIB"
