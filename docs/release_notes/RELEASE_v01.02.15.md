# RELEASE v01.02.15

Release app version: `01.02.15`
Document version: `01.02.15-ios`
App build number: `247`

## Changes

- Removes completed optimization checklist entries from `docs/optimize.md`
  after auditing current source, Git history and retained evidence.
- Keeps only the remaining oldest-iPad, adaptive-quality, conditional render
  surface, media scheduling and touch/Pencil performance gates.
- No product behavior or public device-support scope changes are included.

## Validation

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.15`.
- Generic iOS build: PASS
  (`ios/Reports/Logs/optimize-cleanup-generic-build-247.log`).
- Connected iPad Pro 12.9-inch (6th generation) build/install/launch: PASS;
  installed metadata reports `01.02.15 (247)`
  (`ios/Reports/Logs/device-build-ipad-247.log`,
  `ios/Reports/Logs/device-install-ipad-247.log`,
  `ios/Reports/Logs/device-launch-ipad-247.log`).
- Connected iPhone 14 Pro build/install/launch: PASS; installed metadata reports
  `01.02.15 (247)` (`ios/Reports/Logs/device-build-iphone-247.log`,
  `ios/Reports/Logs/device-install-iphone-247.log`,
  `ios/Reports/Logs/device-launch-iphone-247.log`).

## Proof boundary

- A development install on iPhone does not change the public v1 scope, which
  remains iPad-only until the iPhone release gate is explicitly approved.
- Build/install/launch evidence does not substitute for behavior or visual proof.
