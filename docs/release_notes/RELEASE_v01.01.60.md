# RELEASE v01.01.60

Release date: 2026-07-12
Phase: DEVICE_EXPERIMENT_REJECTED
Base branch: `codex/subtitle-editor-list-prototype-192`
Immediately previous validated release: `v01.01.59`
Release app version: `01.01.60`
Document version: `01.01.60-ios`
App build number: `192`

## Summary

Add an internal XCTest-only `List` prototype for the subtitle editor row reuse
experiment. Production remains on the existing custom `LazyVStack` unless the
prototype proves large-project scroll, selection, inline edit, and keyboard
focus parity.

## Validation

- version validation and generic iOS build: PASS.
- internal fail-closed policy tests: `5/5` PASS.
- installed measurement candidate: `01.01.60 (192)`.
- real 104-row SRT: prototype custom-scrollbar movement reached row 89.
- selection/edit-focus parity: NOT PROVEN. Nested row text/buttons were exposed
  as non-hittable by iPad XCUITest in both prototype and production baseline.
- adoption: REJECTED before performance comparison; production `LazyVStack`
  retained and prototype app code removed in `01.01.61 (193)`.
- evidence: `docs/validation_evidence/subtitle_editor_list_experiment_v01.01.60.md`.
