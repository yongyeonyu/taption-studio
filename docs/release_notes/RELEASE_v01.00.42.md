# RELEASE v01.00.42

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_42
Base branch: `main`
Immediately previous release: `v01.00.41`
Release app version: `01.00.42`
Document version: `01.00.42-ios`
App build number: `98`

## Summary

v01.00.42 promotes the playback boundary projection-reuse evidence from an
observed metric to an enforced NLE validation gate. It also preserves boundary
diagnostic emission counts in analyzer summaries so future boundary-hitch work
can distinguish projection reuse from diagnostic logging pressure.

## Changes

- Adds analyzer `--min-active-subtitle-projection-reuse-count`.
- Wires changed-feature and NLE matrix `nle_playback` proof to require at least
  `100` active-subtitle projection reuses during dense playback.
- Summarizes boundary diagnostic emission counts from boundary recomputation
  logs.
- Bumps the local/device checkpoint to `01.00.42 (98)`.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- generic iOS build:
  `ios/Reports/Logs/generic-build-projection-reuse-010042.log`
- dry-run runner wiring:
  `ios/Reports/Logs/projection-reuse-gate-dry-run/manifest.json`
- connected-iPad changed-feature proof passed `basic_features` and dense
  snap-on `nle_playback`:
  `ios/Reports/BetaDeviceTest/projection-reuse-gate-changed-feature-20260629T1910Z/`
- connected-iPad NLE-only snap-on/off matrix proof passed:
  `ios/Reports/NLEValidationMatrix/projection-reuse-gate-nle-only-20260629T1912Z/`
- Key NLE fields:
  - changed snap-on failures `[]`, display/source/observer `120/30/30`,
    frame drops `0`, playback cache rebuilds `0`, render packet samples `17`,
    boundary crossings `70`, projection reuse `301`, boundary-stress tick
    max `60`, publish max `17`, CPU p95 `56.5`, SwiftUI publish events `0`,
    playhead handle/grip desync `0.0/0.0`, time widget applied/measured
    `108.0/100.5`, preview widget applied/measured `240.0/227.5`, and widget
    width violations `0/0`.
  - matrix snap-on/off failures `[]` / `[]`, display/source/observer
    `120/30/30` / `120/30/30`, frame drops `0/0`, playback cache rebuilds
    `0/0`, render packet samples `16/16`, boundary crossings `70/70`,
    projection reuse `300/301`, boundary-stress tick max `61/61`, publish max
    `18/17`, CPU p95 `56.5/55.8`, SwiftUI publish events `0/0`, playhead
    handle/grip desync `0.0/0.0`, and widget width violations `0/0`.
- STT/full validation was not run because this slice touched NLE analyzer,
  validation runner, and version/proof documentation only.

## Next Owner

If projection reuse remains high and boundary CPU/publish gates stay green, the
next production owner is coalescing nonessential `playback_active_subtitle_synced`
diagnostic emission while preserving immediate visual transactions and C108
boundary correlation proof.
