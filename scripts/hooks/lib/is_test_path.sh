#!/usr/bin/env bash
# Single definition of "is this path a test file", shared by the pre-commit hook
# and by any audit that wants to verify the hook's coverage. Keeping it in one
# place is deliberate: a copy would drift, and a drifted copy would make a
# coverage audit report a guarantee the hook does not actually provide.
#
# Rules
# -----
#   directory : a component named `Tests`, `tests`, `test`, `__tests__`,
#               or any component ending in `Tests` / `UITests`
#               (`TaptionTests/`, `TaptionUITests/`, `.../Tests/`)
#   file name : ends in `Tests.swift`, `Test.swift`, `Tests+*.swift`,
#               `Test+*.swift`, `Tests.m`, `Tests.mm`, `_test.py`, `_tests.py`,
#               `_test.go`, `Test.kt`, `Tests.kt`; starts with `test_`/`tests_`
#
# Fixtures and support code inside a test directory count: a silently deleted
# fixture breaks tests exactly as silently as a deleted test.
#
# Usage: source this file, then `is_test_path "<repo-relative path>"`.

is_test_path() {
  local path="$1" name
  name="${path##*/}"

  # Directory convention. `?*Tests` catches `TaptionTests`, `TaptionUITests`
  # and plain `Tests` (the latter also covered by the literal arm).
  case "$path" in
    */Tests/*|*/tests/*|*/test/*|*/__tests__/*) return 0 ;;
    */?*Tests/*|*/?*UITests/*) return 0 ;;
  esac

  # File-name convention.
  case "$name" in
    *Tests.swift|*Test.swift) return 0 ;;
    *Tests+*.swift|*Test+*.swift) return 0 ;;
    *Tests.m|*Test.m|*Tests.mm|*Test.mm) return 0 ;;
    *_test.py|*_tests.py|test_*.py|tests_*.py) return 0 ;;
    *_test.go) return 0 ;;
    *Test.kt|*Tests.kt) return 0 ;;
  esac

  return 1
}
