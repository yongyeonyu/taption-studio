# RELEASE v01.01.68

Release date: 2026-07-12
Phase: SUPERSEDED_AFTER_DEVICE_FAILURE
Base branch: `main`
Latest behavior-validated candidate: `v01.01.65`
Release app version: `01.01.68`
Document version: `01.01.68-ios`
App build number: `200`

## Summary

Supersede build 199 after its connected-iPad AV1 proof found that background
priority can starve the real-time VLC frame-stream fallback. AV1 now keeps a
utility QoS floor while memory/thermal pressure still collapses optional
reader/writer track concurrency to one. The remaining `docs/optimize.md`
automation and snapshot work is retained unchanged.

## Validation

- version validation, focused tests, generic build and connected-iPad install:
  PASS.
- the AV1 utility floor was still too low for the real-time VLC frame-stream
  fallback and reproduced the output-frame-contract failure. Top-level AV1 work
  returns to inherited interactive priority in `01.01.69 (201)`; governed
  utility/serial execution remains limited to the AVFoundation reader/writer
  path.
- Final Cut validation is excluded by owner direction.
