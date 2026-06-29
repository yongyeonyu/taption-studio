# RELEASE v01.00.45

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_45
Base branch: `main`
Immediately previous release: `v01.00.44`
Release app version: `01.00.45`
Document version: `01.00.45-ios`
App build number: `101`

## Summary

v01.00.45 adds the C129 playback deferral slice for dense NLE playback. Playback
keeps deferrable timeline-cache and playhead snap-candidate refresh work out of
the steady playback path, then flushes the deferred work on scrub, timeline
interaction, boundary drag, segment move, or playback stop.

## Changes

- Defers playback-session timeline cache invalidation while active playback is
  not scrubbing, dragging, looping, or applying a pending selection override.
- Defers playhead snap-candidate refresh during active playback and flushes it
  before the next scrub/snap lookup.
- Adds C129 automation fields for playback deferral policy evidence and deferred
  snap/cache/boundary counters.
- Extends dense NLE playback analyzers and runner dry-run tests so C129 evidence
  fields are required in iPad proof without forcing artificial nonzero counts in
  ordinary playback.
- Keeps v01.00.15 playhead/widget width guards unchanged.
- Bumps the local/device checkpoint to `01.00.45 (101)`.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.45`.
- `bash -n ios/Scripts/run_nle_validation_matrix.sh` and
  `bash -n ios/Scripts/run_nle_text_visible_playback_probe.sh` passed.
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
  passed: `158` tests.
- Focused Swift tests passed for C129 scrub flush, C129 playback-stop flush,
  active-subtitle projection reuse, playback-session snapshot invalidation, and
  version checkpoint.
- Generic iOS build passed:
  `ios/Reports/Logs/generic-build-c129-playback-deferral-010045.log`.
- Connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` build/install/launch
  passed:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- Connected iPad changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c129-playback-deferral-changed-feature-20260629T1219Z/`.
  Dense NLE recorded failures `[]`, app version/build `01.00.45/101`,
  display/source/observer `120/30/30`, frame drops `0`, playback cache rebuilds
  `0`, render packet samples `16`, boundary crossings `70`, dense active-syncs
  per boundary `1.0`, projection reuse `302`, C127 total/full/compact payloads
  `71/25/46`, C128 hit/miss/hit-ratio `24/0/1.0`, C128 steady reuse `266`,
  C128 fast-path ratio `0.917`, C128 boundary count `95`, C128 lookup max about
  `0.0111ms`, C129 active records `10/10`, C129 deferred snap/cache/boundary
  counts `0/0/0`, SwiftUI publish events `0`, boundary-stress tick/publish/CPU
  `62/18/55.9`, playhead handle/grip desync `0.0/0.0`, time widget
  applied/measured `108.0/100.5`, preview widget applied/measured
  `240.0/227.5`, and widget width violations `0/0`.
- Connected iPad dense NLE snap-on/off matrix proof passed:
  `ios/Reports/NLEValidationMatrix/c129-playback-deferral-nle-only-20260629T1221Z/`.
  Snap-on/off recorded failures `[]/[]`, display/source/observer
  `120/30/30` / `120/30/30`, frame drops `0/0`, playback cache rebuilds `0/0`,
  render packet samples `16/16`, boundary crossings `70/70`, dense active-syncs
  per boundary `1.0/1.0`, projection reuse `302/302`, C127
  total/full/compact payloads `71/25/46` / `71/25/46`, C128
  hit/miss/hit-ratio `25/0/1.0` / `25/0/1.0`, C128 steady reuse `268/267`,
  C128 fast-path ratio `0.915/0.914`, C128 boundary count `95/95`, C128 lookup
  max about `0.0110ms/0.0107ms`, C129 active records `10/10` / `10/10`, C129
  deferred snap/cache/boundary counts `0/0/0` / `0/0/0`, SwiftUI publish
  events `0/0`, boundary-stress tick/publish/CPU `61/17/57.3` /
  `62/18/56.5`, playhead handle/grip desync `0.0/0.0`, time widget
  applied/measured `108.0/100.5`, preview widget applied/measured
  `240.0/227.5`, and widget width violations `0/0`.
- STT/full validation was not run because no speech, Whisper, VAD, recognition,
  or STT interaction path changed in this slice.

## Next Owner

If C129 iPad proof passes without regressing C128 playback snapshot evidence,
playhead/widget placement, or boundary correlation, continue
`subtitle-boundary-playback-hitch` from fresh proof rather than changing visible
playback behavior.
