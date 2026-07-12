# RELEASE v01.01.70

Release date: 2026-07-12
Phase: DEVICE_BASIC_FEATURES_VERIFIED
Base branch: `main`
Latest behavior-validated candidate: `v01.01.65`
Release app version: `01.01.70`
Document version: `01.01.70-ios`
App build number: `202`

## Summary

Ship only the verified `docs/optimize.md` execution subset. Non-real-time
subtitle exports use adaptive utility/background task priority; visual snapshot
coverage, deterministic randomized XCUITest, build reuse, parallel simulator
clones and optional duration-balanced sharding are added. All experimental AV1
QoS and audio/video track-pump changes are removed after three failed device
runs; the last known-good AV1 implementation is retained.

## Validation

- version validation: PASS (`Version OK: 01.01.70`).
- automation/analyzer/runner/sharding tests: `19/19` PASS.
- focused adaptive-policy and bottom-menu snapshot tests: `18/18` PASS.
- deterministic randomized public-XCUI smoke: seed `20260712`, `32/32`
  actions, three action kinds, failures `0`, foreground retained.
- two-worker simulator proof: two independent classes on Clone 1/Clone 2,
  `2/2` PASS.
- generic iOS build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-202.log`.
- connected-iPad package resolve, device build, one-time install and
  basic-feature proof: PASS.
- installed metadata: `com.taption.app`, `01.01.70 (202)`.
- basic-feature result: `23/23` assertions, four valid visual snapshots,
  waveform/VAD idle and workflow failures `0`,
  `ios/Reports/BetaDeviceTest/optimize-final-basic-features-202/`.
- build 202 retains the pre-experiment AV1 implementation. Failed build
  199–201 AV1 artifacts remain rejection evidence and are not counted as a
  passing behavior proof.
- Final Cut validation is excluded by owner direction.

Build 202 is superseded by `01.01.71 (203)` solely to align the source fallback
build constant with the installed Info.plist build number; its passing device
proof remains valid historical evidence.
