# RELEASE v01.00.43

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_43
Base branch: `main`
Immediately previous release: `v01.00.42`
Release app version: `01.00.43`
Document version: `01.00.43-ios`
App build number: `99`

## Summary

v01.00.43 compacts active-subtitle sync diagnostics during dense playback
without removing per-boundary C108/C110/C111 correlation records. Boundary
records remain available for analyzer proof, while full diagnostic payloads are
sampled and the compact/full split is enforced by a C127 validation gate.

## Changes

- Keeps immediate playback active-subtitle visual transactions.
- Keeps playback selection sync deferred during active playback and avoids
  repeating deferred-selection bookkeeping when the pending ID is unchanged.
- Emits compact `playback_active_subtitle_synced` records for most boundary
  transitions and full diagnostic payloads at a fixed sample stride.
- Adds C127 analyzer fields and runner gates for compact active-subtitle sync
  diagnostic payload evidence.
- Bumps the local/device checkpoint to `01.00.43 (99)`.

## Validation

- `git diff --check` passed.
- `bash -n ios/Scripts/run_nle_validation_matrix.sh` passed.
- `cd ios && Scripts/validate_version.sh` passed: `Version OK: 01.00.43`.
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
  passed: `Ran 153 tests`.
- Focused Swift tests passed:
  `ios/Reports/Logs/focused-tests-c127-active-sync-010043.log`.
- Generic iOS build passed:
  `ios/Reports/Logs/generic-build-c127-active-sync-final-010043.log`.
- Connected iPad changed-feature proof passed `basic_features` and dense
  snap-on `nle_playback`:
  `ios/Reports/BetaDeviceTest/c127-active-sync-changed-feature-20260629T1049Z/`.
- Connected iPad NLE-only snap-on/off matrix passed:
  `ios/Reports/NLEValidationMatrix/c127-active-sync-nle-only-20260629T1050Z/`.
- iPad C127 NLE proof:
  - changed snap-on failures `[]`, version/build `01.00.43/99`,
    display/source/observer `120/30/30`, frame drops `0`, playback cache
    rebuilds `0`, render packet samples `16`, boundary crossings `70`,
    dense active-syncs per boundary `1.0`, active-subtitle projection reuse
    `302`, C127 total/full/compact payloads `71/25/46`, C127 boundary count
    `70`, SwiftUI publish events `0`, boundary-stress tick/publish/CPU
    `62/17/55.1`, playhead handle/grip desync `0.0/0.0`, time widget
    applied/measured `108.0/100.5`, preview widget applied/measured
    `240.0/227.5`, and widget width violations `0/0`.
  - snap-on/off matrix failures `[]` / `[]`, display/source/observer
    `120/30/30` / `120/30/30`, frame drops `0/0`, playback cache rebuilds
    `0/0`, render packet samples `16/17`, boundary crossings `70/70`,
    dense active-syncs per boundary `1.0/1.0`, active-subtitle projection reuse
    `300/302`, C127 total/full/compact payloads `71/25/46` and `71/25/46`,
    C127 boundary count `70/70`, SwiftUI publish events `0/0`,
    boundary-stress tick max `61/59`, publish max `18/18`, CPU p95
    `56.6/56.7`, playhead handle/grip desync `0.0/0.0`, and widget width
    violations `0/0`.
- STT/full validation was not run because this slice touched playback
  diagnostics, analyzer gates, runner wiring, versioning, and proof docs only;
  no speech, Whisper, VAD, recognition lifecycle, or STT file changed.

## Next Owner

If C127 proof stays green and boundary CPU/publish gates do not regress, continue
`subtitle-boundary-playback-hitch` with the next fresh owner from iPad proof
rather than reducing playhead/widget UI behavior.
