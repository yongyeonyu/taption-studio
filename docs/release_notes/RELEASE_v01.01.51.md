# RELEASE v01.01.51

Release date: 2026-07-12
Phase: DEVICE_VALIDATION_PARTIAL
Base branch: `codex/iphone-lane`
Immediately previous validated release: `v01.01.50`
Release app version: `01.01.51`
Document version: `01.01.51-ios`
App build number: `183`

## Summary

This candidate makes the compact phone File menu accessible, preserves the
keyboard responder across vertical subtitle navigation, and clamps landscape
editor and popup budgets to the available phone viewport. The public Release
target remains iPad-only while the iPhone lane is under device validation.

## Validation

- version validation, `git diff --check`, generic iOS build and generic
  build-for-testing: PASS.
- connected-iPad policy/layout tests: `43/43` PASS.
- connected-iPad File, cursor/keyboard and popup UI contracts: `3/3` PASS;
  cursor keyboard-hide count `0 -> 0`.
- iPhone simulator File, cursor/keyboard and popup UI contracts: `3/3` PASS.
- connected-iPad AppLaunch metric: `1/1` PASS; five launches, mean `0.827s`,
  median `0.806s`, range `0.804–0.902s`.
- connected-iPhone 14 Pro proof: pending device unlock. This candidate is not
  an iPhone public-release approval and Release remains iPad-only.
- export performance proof: subtitle-only VFR `1.789s`, duration delta
  `0.0007s`, maximum cue error `3.333ms`, `3597 -> 4` frames; burned export
  `24.118s`, duration delta `0.0007s`, decode/visual/Photos PASS. QuickTime and
  AVFoundation accepted both outputs.
