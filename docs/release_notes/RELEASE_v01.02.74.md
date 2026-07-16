# RELEASE v01.02.74

Release app version: `01.02.74`
Document version: `01.02.74-ios`
App build number: `306`

Status: `PHASE2_KEYBOARD_VALIDATION_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Hides the Subtitle Learning release UI behind a reversible feature gate while
  the menu-window UI is unified. Core models and views remain retained.
- Keeps the durable dirty-project Exit save boundary from v303.
- Fixes row-transfer keyboard flicker and makes a genuine iPad soft-keyboard
  dismiss end editing without re-acquiring focus.
- Preserves the phase2 marker, project-card, timeline, snapping, popup and
  serial-autosave changes on the validated main base.

## Validation

- `git diff --check`: PASS.
- Subtitle Learning feature tripwire: `1/1 PASS` on iPad Pro 11-inch M5
  simulator.
- Generic iOS build-for-testing: PASS.
- Connected-iPad `01.02.74 (306)` Debug install/launch/readback: PASS.
- `KeyboardUserInitiatedHidePolicyTests`: `6/6 PASS` on the M5 simulator.
- Physical keyboard/row-transfer UX proof remains OPEN because the existing
  staged UI contract stops before its keyboard assertions (`next` is absent in
  the text-editing special grid); see `docs/validation_evidence/phase2_keyboard_fix_20260716.md`.
- Connected-iPad Subtitle Learning hidden-settings UI test: `1/1 PASS`.
- The test's auxiliary CoreDevice diagnostics collection emitted a tool warning;
  the UI test itself completed PASS.
- TestFlight upload was not requested and was not performed.
