# RELEASE v01.01.67

Release date: 2026-07-12
Phase: SUPERSEDED_AFTER_DEVICE_FAILURE
Base branch: `main`
Latest behavior-validated candidate: `v01.01.65`
Release app version: `01.01.67`
Document version: `01.01.67-ios`
App build number: `199`

## Summary

Execute the runtime-performance and automation actions retained from
`docs/optimize.md`: explicit adaptive QoS for background media work, guarded
parallel AV1 audio/video track pumps, visual snapshot coverage, deterministic
randomized public-XCUI smoke, build reuse, parallel simulator clones and
optional duration-balanced test sharding.

## Validation

- version validation: pending final pass.
- focused policy and snapshot tests: `18/18` PASS.
- deterministic randomized UI smoke: `32/32` steps, three action kinds,
  foreground retained, failures `0`.
- two-class parallel simulator proof: `2/2` PASS on two Xcode clones.
- generic build and connected-iPad install: PASS.
- the 4K AV1 route exposed a QoS regression: a critical-memory launch budget
  selected background priority for the real-time VLC frame stream, which then
  failed its output-frame contract. This build is superseded and must not be
  reinstalled; the correction moves to `01.01.68 (200)`.
- Final Cut validation is excluded by owner direction.
