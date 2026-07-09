# RELEASE v01.00.72

Release date: 2026-07-09
Phase: IOS_EDITOR_RELEASE_V01_00_72
Base branch: `main`
Immediately previous release: `v01.00.71`
Release app version: `01.00.72`
Document version: `01.00.72-ios`
App build number: `129`

## Summary

v01.00.72 promotes the Dex-verified KPD integration branch to the production
`main` baseline. This release packages the FCPXML project workflow slices,
subtitle/video export performance work, script-text subtitle import, trim-aware
subtitle sync, cut-boundary audio confirmation, and the remaining device-free
recognition/cache planning guards.

## Changes

### FCPXML and Project Workflow
- Adds native FCPXML save/open foundations, Taption edit-environment sidecar
  round-trip, default save routing, `.srt` timestamp backup, import model
  reconstruction, and multiclip export mapping for FCPXML/Luma paths.
- Adds focused loss-report and analysis scripts for future artifact gates.

### Export and Diagnostics
- Adds subtitle-only VFR frame append planning, export analyzer tooling, burned
  subtitle renderer fixes, forced export hooks, and memory snapshots around
  export runs.

### Editing and Timeline Behavior
- Adds trim-aware subtitle recomputation, subtitle clip sync math, low-zoom
  visibility policy, segment interaction invalidation, and related focused
  coverage.

### Recognition and Cut Detection
- Adds script text import, STT2 fail-closed language selection planning,
  RNNoise shared-cache drift bounds, and audio confirmation for visually vetoed
  talking-head cut candidates.

## Validation

- KPD branch fast-forwarded into `main`.
- Dex handoff focused build/test proofs are recorded in `docs/handoff/DEX_handoff.md`
  through DEX-064.
- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed.
- Focused `TaptionTests/versionMatchesCurrentReleaseCheckpoint` passed.
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` passed.

## Remaining Device Proof

- Real iPad proof is still required for manual-VAD talking-head `audio_confirmed`
  behavior, clip-trim subtitle movement/split/drop behavior, repeated save
  `.srt` backup behavior, keyboard regressions, and item-specific performance
  runs.
- TestFlight archive/export/upload has not been performed for build `129` in
  this release-prep commit.
