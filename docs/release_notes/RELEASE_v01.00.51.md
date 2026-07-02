# RELEASE v01.00.51

Release date: 2026-07-02
Phase: IOS_EDITOR_RELEASE_V01_00_51
Base branch: `main`
Immediately previous release: `v01.00.50`
Release app version: `01.00.51`
Document version: `01.00.51-ios`
App build number: `108`

## Summary

v01.00.51 ships the high-tier STT2 public-exposure fail-closed gate to
TestFlight. The visible paid-first app path keeps single-model Recognition as
the default while high-tier STT1+STT2+VAD remains hidden/internal.
Build `108` refreshes the same app-visible release train with the latest
RNNoise review-wording gate documented outside the public app target.

## Changes

- Hides `Use STT2` controls and compact STT2 status from public/default
  auto-caption menus and menu accessibility values unless the internal build
  gate is present.
- Rejects non-internal STT2 candidate toggles in the ViewModel with an
  `internal_only` diagnostic instead of silently enabling proof-only STT2.
- Adds a release audit gate that verifies the high-tier ensemble remains safely
  blocked until explicit owner enablement and cold Large prepare mitigation are
  both present.
- Documents the RNNoise App Review/privacy wording gate while preserving the
  hidden/internal RNNoise policy and keeping RNNoise out of the app target,
  package surface, and public copy surface.

## Validation

- `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
  passed.
- `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
  passed with `status=blocked`, `safely_blocked=true`, and no findings.
- `git diff --check` passed.
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.51`.
- Focused Swift version test passed on `CodexIPad`.
- RNNoise source/model acceptance audit passed in the expected blocked state
  with documented App Review/privacy wording, and the RNNoise release-surface
  audit passed with no app-target/package/public-copy exposure.
- Focused Swift tests passed on `CodexIPad`:
  `whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime`,
  `whisperMenuRejectsSTT2CandidateOutsideInternalBuild`,
  `whisperMenuStartLogsFixedSTT2CandidateWhenEnabled`, and
  `whisperMenuIgnoresBusySTT2ToggleWithNotRunDiagnostics`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.51-108.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.51-108/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `ff2ad44f-c769-4ad9-b472-92711c844b2d`.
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
