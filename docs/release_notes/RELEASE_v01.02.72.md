# RELEASE v01.02.72

Release app version: `01.02.72`
Document version: `01.02.72-ios`
App build number: `304`

Status: `PHASE2_VALIDATION_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Hides the Subtitle Learning release UI behind a reversible feature gate while
  the menu-window UI is unified. Core models and views remain retained.
- Keeps the durable dirty-project Exit save boundary from v303.
- Preserves the phase2 marker, project-card, timeline, snapping, popup and
  serial-autosave changes on the validated main base.

## Validation

- `git diff --check`: PASS.
- Subtitle Learning feature tripwire: `1/1 PASS` on iPad Pro 11-inch M5
  simulator.
- Generic iOS build-for-testing: PASS.
- Connected-iPad `01.02.72 (304)` Debug install/launch/readback: PASS.
- Connected-iPad Subtitle Learning hidden-settings UI test: `1/1 PASS`.
- The test's auxiliary CoreDevice diagnostics collection emitted a tool warning;
  the UI test itself completed PASS.
- TestFlight upload was not requested and was not performed.
