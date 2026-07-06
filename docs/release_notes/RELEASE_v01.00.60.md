# RELEASE v01.00.60

Release date: 2026-07-06
Phase: IOS_EDITOR_RELEASE_V01_00_60
Base branch: `main`
Immediately previous release: `v01.00.59`
Release app version: `01.00.60`
Document version: `01.00.60-ios`
App build number: `117`

## Summary

v01.00.60 carries the post-build-116 NLE responsiveness, waveform/VAD cache,
and long-file refactor work onto a new internal TestFlight build. It keeps
TestFlight delivery, connected-device install, and runtime behavior proof as
separate evidence surfaces.

## Changes

- Persists waveform and speech-region cache provenance so repeated media can
  report memory/disk cache sources separately from fresh extraction.
- Reuses clip-strip block planning in `WaveformPanelView` for unchanged visible
  NLE timeline signatures while still rebuilding on selection, label, frame,
  track, kind, or `totalFrames` changes.
- Splits the longest production/test Swift files so the current maximum Swift
  source length is under 3,000 lines.
- Records KPD/Claude Code support-route evidence while keeping release
  ownership, archive/export/upload, and user reporting in Codex.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.60`.
- `git diff --check` passed.
- Test target compile passed:
  `xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -quiet`.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.60-117.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.60-117/Taption.ipa`.
- TestFlight upload passed. App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY` for build `117`; delivery UUID
  `43cb503f-c925-4bd3-87dd-d6040141e4c2`.
- IPA size: `27M` (`26.9MB`); app bundle `43.3MB`; archive `99.3MB`;
  executable `42.3MB`; IPA sha256
  `098a7f205bb8f595b7c59755e72986643c4ffcfc77da4fa6830d7a5eda5207c7`.
  Size evidence:
  `docs/validation_evidence/release_binary_size_observations_01.00.60_117.json`.

## Next Owner

Fresh connected-iPad runtime proof for waveform/VAD disk-cache provenance,
physical same-direction two-finger UITouch proof, affected-workflow
keyboard-stuck closure proof, account-side App Store metadata/privacy/
screenshots/pricing closeout, Medium model lifecycle proof, and deeper retained
CALayer/Metal timeline surface migration remain separate follow-up work.
