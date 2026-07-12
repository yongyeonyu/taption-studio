# RELEASE v01.01.69

Release date: 2026-07-12
Phase: SUPERSEDED_AFTER_DEVICE_FAILURE
Base branch: `main`
Latest behavior-validated candidate: `v01.01.65`
Release app version: `01.01.69`
Document version: `01.01.69-ios`
App build number: `201`

## Summary

Restore inherited interactive priority for user-triggered AV1 conversion after
builds 199 and 200 proved that lowering the top-level real-time VLC frame stream
breaks its output-frame contract. Adaptive utility/background QoS remains for
non-real-time exports, and governed parallel/serial track pumping remains inside
the AVFoundation reader/writer route only.

## Validation

- version validation, focused tests, generic build and connected-iPad install:
  PASS.
- the third 4K AV1 run again failed the frame contract and its proof runner
  timed out after the app session ended. Per the three-cycle stop rule, all AV1
  QoS/parallel experiments are removed from `01.01.70 (202)` instead of being
  iterated further.
- Final Cut validation is excluded by owner direction.
