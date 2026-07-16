# RELEASE v01.02.72

Release app version: `01.02.72`
Document version: `01.02.72-ios`
App build number: `304`

Status: `DEVICE_VALIDATION_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Hides the Subtitle Learning release UI behind a reversible feature gate while
  the menu-window UI is unified. Core models and views remain retained.
- Keeps the durable dirty-project Exit save boundary from v303.

## Validation

- `git diff --check`: PASS.
- Subtitle Learning feature tripwire: `1/1 PASS` on iPad Pro 11-inch M5
  simulator.
- Generic iOS build-for-testing: PASS.
- Connected-iPad install/runtime visual confirmation: pending.
- TestFlight upload was not requested or performed.
