# RELEASE v01.01.74

Release app version: `01.01.74`
Document version: `01.01.74-ios`
App build number: `206`

## Scope

- Carries the pinned Medium artifact bootstrap and integrity diagnostics.
- Canonicalizes Darwin `/private/var` and `/private/tmp` aliases independently
  of whether a synthetic validation path already exists.

## Validation

- Focused connected-iPad tests: PASS (`3/3`).
- Generic iOS build: PASS
  (`ios/Reports/Logs/medium-gate-generic-ios-206.log`).
- Connected iPad download, checksum, prepare and recognition: PASS
  (`ios/Reports/BetaDeviceTest/medium-lifecycle-206-fixture-20260712T080615Z/`).
- Connected iPad Small/Medium/Large relaunch without redownload: PASS
  (`ios/Reports/BetaDeviceTest/medium-lifecycle-relaunch-206-20260712T080955Z/`).
