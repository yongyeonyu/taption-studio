# RELEASE v01.01.71

Release date: 2026-07-12
Phase: DEVICE_BASIC_FEATURES_VERIFIED
Base branch: `main`
Latest behavior-validated candidate: `v01.01.65`
Release app version: `01.01.71`
Document version: `01.01.71-ios`
App build number: `203`

## Summary

Carry the verified optimize execution from build 202 while aligning
`AppVersion.initialBuildNumber` with the Xcode build. The functional code is
unchanged: non-real-time export QoS and the new snapshot/random/parallel/shard
automation remain; AV1 experiments remain removed.

## Validation

- version validation: PASS (`Version OK: 01.01.71`).
- active release snapshot audit tests: `6/6` PASS; repository audit PASS.
- automation/analyzer/runner/sharding tests: `19/19` PASS.
- focused policy and visual snapshot tests: `18/18` PASS on the unchanged
  functional optimize source.
- generic iOS build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-203.log`.
- connected-iPad package resolve, device build, one-time install and
  basic-feature proof: PASS.
- installed metadata: `com.taption.app`, `01.01.71 (203)`.
- basic-feature result: `23/23` assertions, four valid visual snapshots,
  waveform/VAD idle and workflow failures `0`,
  `ios/Reports/BetaDeviceTest/optimize-final-basic-features-203/`.
- subtitle-only changed-feature proof: `task_priority=utility`, 360 frames,
  `2060.8ms`, `174.7fps`, render `ok` and memory start/end,
  `ios/Reports/BetaDeviceTest/optimize-subtitle-only-export-qos-203/`.
- burned export remains hidden in the current product surface; its forced run
  stopped at `hidden_in_current_surface` before Task creation. Retained physical
  behavior proof is `24.118s`; current priority selection is unit/build-proven.
- final no-test-environment launch succeeded with PID `27539` and left the
  installed app open on the iPad.
- Final Cut validation is excluded by owner direction.
