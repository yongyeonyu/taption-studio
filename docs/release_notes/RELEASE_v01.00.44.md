# RELEASE v01.00.44

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_44
Base branch: `main`
Immediately previous release: `v01.00.43`
Release app version: `01.00.44`
Document version: `01.00.44-ios`
App build number: `100`

## Summary

v01.00.44 adds the C128 playback boundary snapshot slice for dense NLE
playback. Playback active-subtitle lookup now uses a playback-session timeline
snapshot and precomputed boundary snapshot when playback is active, avoiding
repeat timeline-state reconstruction on the hot path while preserving C108,
C110, C111, and C127 boundary evidence.

## Changes

- Adds `PlaybackBoundarySnapshot` for active-subtitle projection lookup during
  normal playback.
- Keeps fallback lookup for drag sessions, pending playback selection override,
  and non-playing paths.
- Adds C128 budget fields for snapshot hit, miss, boundary count, lookup max,
  and hit ratio analyzer proof.
- Extends changed-feature and NLE matrix gates so dense playback fails without
  C128 evidence.
- Restores the text-visible playback probe coverage gate to `0.99` after the
  build-number bump accidentally changed it to `0.100`.
- Bumps the local/device checkpoint to `01.00.44 (100)`.

## Validation

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.44`.
- `bash -n ios/Scripts/run_nle_validation_matrix.sh` passed.
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
  passed: `155` tests.
- Focused Swift tests passed for playback sync, C128 snapshot reuse,
  active-subtitle projection reuse, boundary transaction context, drag-session
  bypass, and version checkpoint.
- Generic iOS build passed:
  `ios/Reports/Logs/generic-build-c128-boundary-snapshot-010044-r2.log`.
- Connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c128-boundary-snapshot-fastpath-changed-feature-20260629T1138Z/`.
  Dense NLE recorded failures `[]`, display/source/observer `120/30/30`,
  frame drops `0`, playback cache rebuilds `0`, render packet samples `16`,
  boundary crossings `70`, dense active-syncs per boundary `1.0`, projection
  reuse `300`, C127 total/full/compact payloads `71/25/46`, C128
  hit/miss/hit-ratio `25/0/1.0`, C128 steady reuse `265`, C128 fast-path ratio
  `0.914`, C128 boundary count `95`, C128 lookup max about `0.0163ms`, SwiftUI
  publish events `0`, playhead handle/grip desync `0.0/0.0`, time widget
  applied/measured `108.0/100.5`, preview widget applied/measured `240.0/227.5`,
  and widget width violations `0/0`.
- Connected iPad dense NLE snap-on/off matrix proof passed:
  `ios/Reports/NLEValidationMatrix/c128-boundary-snapshot-fastpath-nle-only-20260629T1140Z/`.
  Snap-on/off recorded failures `[]/[]`, display/source/observer
  `120/30/30` / `120/30/30`, frame drops `0/0`, playback cache rebuilds `0/0`,
  render packet samples `17/17`, boundary crossings `70/70`,
  dense active-syncs per boundary `1.0/1.0`, projection reuse `302/302`, C127
  total/full/compact payloads `71/25/46` / `71/25/46`, C128
  hit/miss/hit-ratio `25/0/1.0` / `25/0/1.0`, C128 steady reuse `267/268`,
  C128 fast-path ratio `0.914/0.915`, C128 boundary count `95/95`, C128 lookup
  max about `0.0110ms/0.0128ms`, and widget width violations `0/0`.
- STT/full validation was not run because no speech, Whisper, VAD, recognition,
  or STT interaction path changed in this slice.

## Next Owner

If C128 iPad proof passes without regressing CPU, playhead/widget placement, or
boundary correlation, continue `subtitle-boundary-playback-hitch` with the next
fresh owner from proof rather than changing visible playback behavior.
