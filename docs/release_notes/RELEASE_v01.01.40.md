# RELEASE v01.01.40

Release date: 2026-07-12
Phase: VERIFIED_MAIN_DEVICE_REALIGNMENT
Base branch: `main`
Immediately previous validated release: `v01.01.34`
Release app version: `01.01.40`
Document version: `01.01.40-ios`
App build number: `172`

## Summary

This release republishes the verified `01.01.34 (166)` main source at the next
legal device version after diagnostic builds `167` through `171` were rejected.
No rejected clip-strip edge auto-scroll experiment is included.

## Validation

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.40`.
- project timing/lane script tests: `34/34` PASS.
- generic iOS app build: PASS, `ios/Reports/Logs/dex172-generic-build.log`.
- connected iPad install: `01.01.40 (172)` confirmed.
- real production project-browser row XCUITest: `1/1` PASS.
- timing analyzer: PASS; prefetch load `14ms`, tap-to-shell `33ms`, first
  subtitle paint/media ready `39ms`, open complete `39ms`.
- evidence: `ios/Reports/BetaDeviceTest/dex172-project-browser-open/`.
- visual evidence:
  `docs/handoff/screenshots/dex172-project-browser-row.png` and
  `docs/handoff/screenshots/dex172-project-browser-opened.png`.
