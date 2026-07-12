# RELEASE v01.01.61

Release date: 2026-07-12
Phase: DEVICE_VALIDATED
Base branch: `codex/subtitle-editor-list-prototype-192`
Immediately previous installed measurement candidate: `v01.01.60`
Release app version: `01.01.61`
Document version: `01.01.61-ios`
App build number: `193`

## Summary

Remove the rejected subtitle editor `List` prototype and retain the production
custom `LazyVStack`. This build restores source/device identity after the
measurement-only build 192 experiment.

## Validation

- version validation: PASS.
- generic iOS build: PASS.
- connected-iPad `SubtitleEditorFocusCenteringPolicyTests`: `3/3` PASS.
- installed app metadata: `01.01.61 (193)`.
- prototype source/test code diff against the pre-experiment baseline: empty.
- connected iPhone 14 Pro installed metadata: `01.01.61 (193)`.
- iPhone device policy tests: popup `3/3`, layout `40/40`, keyboard `52/52` PASS.
- iPhone UI tests: File menu `1/1`, cursor-left/keyboard `1/1`, landscape
  popup budgets `1/1` PASS, with visual captures inspected.
- evidence: `docs/validation_evidence/iphone_lanes_v01.01.61.md`.
