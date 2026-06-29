# RELEASE v01.00.46

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_46
Base branch: `main`
Immediately previous release: `v01.00.45`
Release app version: `01.00.46`
Document version: `01.00.46-ios`
App build number: `102`

## Summary

v01.00.46 adds the C130 boundary-stress gate hardening slice for dense NLE
playback. The runners now fail dense playback proof earlier when boundary
tick-skip bursts, playback-position publishes, or CPU p95 drift above the
post-C129 range, while preserving the v01.00.15 playhead/widget guards.

## Changes

- Tightens boundary-stress gate defaults in changed-feature and NLE matrix
  runners to tick-skip burst `70`, playback-position publish count `24`, and
  CPU p95 `65`.
- Updates runner dry-run tests so snap-on and snap-off NLE validation must carry
  the tightened C130 thresholds.
- Bumps the local/device checkpoint to `01.00.46 (102)`.
- Keeps App Store account/pricing, ads, speech, Whisper, VAD, and STT paths out
  of this slice.

## Validation

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.46`.
- `bash -n ios/Scripts/run_nle_validation_matrix.sh` and
  `bash -n ios/Scripts/run_nle_text_visible_playback_probe.sh` passed.
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
  passed: `158` tests.
- Focused Swift version test passed:
  `ios/Reports/Logs/swift-version-c130-boundary-stress-010046.log`.
- Generic iOS build passed:
  `ios/Reports/Logs/generic-build-c130-boundary-stress-010046.log`.
- Connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` build/install/launch
  passed:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- Connected iPad changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c130-boundary-stress-gate-changed-feature-20260629T1246Z/`.
  Dense NLE recorded failures `[]`, app version/build `01.00.46/102`,
  display/source/observer `120/30/30`, frame drops `0`, playback cache rebuilds
  `0`, render packet samples `17`, boundary crossings `70`, dense active-syncs
  per boundary `1.0`, projection reuse `302`, C127 total/full/compact payloads
  `71/25/46`, C128 hit/miss/hit-ratio `24/0/1.0`, C128 steady reuse `266`,
  C128 fast-path ratio `0.917`, C128 boundary count `95`, C128 lookup max about
  `0.0108ms`, C129 active records `10/10`, C129 deferred snap/cache/boundary
  counts `0/0/0`, SwiftUI publish events `0`, boundary-stress tick/publish/CPU
  `60/18/55.7`, playhead handle/grip desync `0.0/0.0`, time widget
  applied/measured `108.0/100.5`, preview widget applied/measured
  `240.0/227.5`, widget width violations `0/0`, and visual snapshots captured.
- Connected iPad dense NLE snap-on/off matrix proof passed:
  `ios/Reports/NLEValidationMatrix/c130-boundary-stress-gate-nle-only-20260629T1248Z/`.
  Snap-on/off recorded failures `[]/[]`, display/source/observer
  `120/30/30` / `120/30/30`, frame drops `0/0`, playback cache rebuilds `0/0`,
  render packet samples `16/17`, boundary crossings `70/70`, dense active-syncs
  per boundary `1.0/1.0`, projection reuse `302/300`, C127
  total/full/compact payloads `71/25/46` / `71/25/46`, C128
  hit/miss/hit-ratio `24/0/1.0` / `25/0/1.0`, C128 steady reuse `266/264`,
  C128 fast-path ratio `0.917/0.913`, C128 boundary count `95/95`, C128 lookup
  max about `0.0124ms/0.0113ms`, C129 active records `10/10` / `10/10`, C129
  deferred snap/cache/boundary counts `0/0/0` / `0/0/0`, SwiftUI publish
  events `0/0`, boundary-stress tick/publish/CPU `60/18/56.0` /
  `60/18/56.2`, playhead handle/grip desync `0.0/0.0`, time widget
  applied/measured `108.0/100.5`, preview widget applied/measured
  `240.0/227.5`, and widget width violations `0/0`.
- STT/full validation was not run because no speech, Whisper, VAD, recognition,
  or STT interaction path changed in this slice.

## Next Owner

If C130 iPad proof passes without regressing C128/C129 evidence,
playhead/widget placement, or boundary correlation, continue
`subtitle-boundary-playback-hitch` from fresh proof rather than changing visible
playback behavior.
