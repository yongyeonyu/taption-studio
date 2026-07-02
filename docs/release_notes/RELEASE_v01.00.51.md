# RELEASE v01.00.51

Release date: 2026-07-02
Phase: IOS_EDITOR_RELEASE_V01_00_51
Base branch: `main`
Immediately previous release: `v01.00.50`
Release app version: `01.00.51`
Document version: `01.00.51-ios`
App build number: `107`

## Summary

v01.00.51 ships the high-tier STT2 public-exposure fail-closed gate to
TestFlight. The visible paid-first app path keeps single-model Recognition as
the default while high-tier STT1+STT2+VAD remains hidden/internal.

## Changes

- Hides `Use STT2` controls and compact STT2 status from public/default
  auto-caption menus and menu accessibility values unless the internal build
  gate is present.
- Rejects non-internal STT2 candidate toggles in the ViewModel with an
  `internal_only` diagnostic instead of silently enabling proof-only STT2.
- Adds a release audit gate that verifies the high-tier ensemble remains safely
  blocked until explicit owner enablement and cold Large prepare mitigation are
  both present.

## Validation

- `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
  passed.
- `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
  passed with `status=blocked`, `safely_blocked=true`, and no findings.
- `git diff --check` passed.
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  passed.
- Focused Swift tests passed on `CodexIPad`:
  `whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime`,
  `whisperMenuRejectsSTT2CandidateOutsideInternalBuild`,
  `whisperMenuStartLogsFixedSTT2CandidateWhenEnabled`, and
  `whisperMenuIgnoresBusySTT2ToggleWithNotRunDiagnostics`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.51-107.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.51-107/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `3a16eee7-422c-41f8-a712-02db6edc1c05`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.0MB`.

## Next Owner

High-tier STT1+STT2+VAD remains live until owner enablement and cold Large
prepare mitigation are complete. Current-head connected-iPad NLE behavior proof,
representative AV1 route thermal/performance/cancel/retry proof, Medium, App
Store public support URL, touch/L-handle physical XCUITest, low-end future
iPhone support, RNNoise acceptance, and full NLE completion remain separate open
gates documented in `ACTION_ITEMS.md`.
