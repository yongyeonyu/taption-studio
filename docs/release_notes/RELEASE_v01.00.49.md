# RELEASE v01.00.49

Release date: 2026-07-02
Phase: IOS_EDITOR_RELEASE_V01_00_49
Base branch: `main`
Immediately previous release: `v01.00.48`
Release app version: `01.00.49`
Document version: `01.00.49-ios`
App build number: `105`

## Summary

v01.00.49 refreshes the current-head NLE release proof after the AV1
current-path audit and connected-iPad visual proof updates. The shipped editor
path remains AV1 detection, HEVC compatibility transcode, and native AVPlayer
editing.

## Changes

- Uses the AV1 current-path audit as the NLE completion source of truth, so the
  release gate no longer depends on stale `compatibility output` wording.
- Refreshes the connected-iPad NLE visual proof at current HEAD.
- Records the AV1 wording-audit closeout in the live action queue and keeps the
  representative AV1 route thermal/performance/cancel proof as a separate open
  gate.

## Validation

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.49`.
- Focused AV1/NLE audit tests passed:
  `python3 -m unittest ios/Scripts/test_audit_av1_current_path.py ios/Scripts/test_audit_nle_goal_completion.py`.
- `python3 ios/Scripts/audit_av1_current_path.py --repo-root .` passed.
- `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --summary-only`
  reports `proved=13`, `partial=2`, `unproved=0`. Remaining partial gates are
  connected-iPad keyboard/focus proof and representative AV1 route
  thermal/performance/cancel/retry proof.
- Connected-iPad NLE visual proof passed at
  `ios/Reports/BetaDeviceTest/current-head-av1-audit-visual-proof-20260702T131309Z/`.
- Connected-iPad NLE playback matrix passed at
  `ios/Reports/NLEValidationMatrix/current-head-av1-closeout-nle-playback-proof-20260702T131546Z/manifest.json`.
- Strict real-device NLE proof gate passed with `status=proved` at
  `ios/Reports/Logs/current-head-av1-closeout-nle-real-device-proof-snapoff-20260702T131546Z-analysis.txt`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.49-105.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.49-105/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `d072d870-81c5-484b-b7f2-325646c84103`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.0MB`.

## Next Owner

Connected-iPad keyboard/focus proof and representative AV1 route
thermal/performance/cancel/retry proof remain NLE completion gates. Account-side
App Store metadata, pricing, screenshots, privacy answer, and public support URL
proof remain separate open release gates.
