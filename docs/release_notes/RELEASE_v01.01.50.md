# RELEASE v01.01.50

Release date: 2026-07-12
Phase: VALIDATED_DEVICE
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Rejected/diagnostic predecessors: `v01.01.43 (175)` through `v01.01.49 (181)`
Release app version: `01.01.50`
Document version: `01.01.50-ios`
App build number: `182`

## Summary

This release establishes trim preview state before the immediate edge tick so
consumed delta cannot be discarded. A probe-only on-device replay control
drives the production session, clock, ghost, and model commit path without
depending on XCUI's overlapping SwiftUI gesture arbitration.

## Validation

- version validation and `git diff --check`: PASS.
- generic iOS app build and generic build-for-testing: PASS.
- connected-iPad install/launch: PASS; installed `01.01.50 (182)`.
- connected-iPad edge policy/state/clock tests: `50/50` PASS.
- connected-iPad integration replay: `1/1` PASS.
  - viewport edge x=`1362/1366`, velocity `-675pt/s`;
  - repeated fixed-center consumed ticks advanced frame `900 -> 1110`;
  - ghost commit and `nle_clip_adjusted` both applied leading/shorten `210`.
- visual evidence: `docs/handoff/screenshots/v01.01.50-nle-clip-edge-auto-scroll.png`.
- proof boundary: raw physical coordinate drag/hit and deterministic replay are
  reported separately; the replay does not claim owner tactile feel.

## Additional retained verification

- connected-iPad internal STT2 surface UI: `1/1` PASS with Small/Medium/Large,
  model-file controls and `Use STT2` visible only under the explicit internal
  admin gate.
- connected-iPad internal-allow/public-reject STT2 contracts: `2/2` PASS.
- visual evidence:
  `docs/handoff/screenshots/v01.01.50-internal-stt2-surface.png`.
- Medium/public and regional STT2 models remain intentionally fail-closed until
  owner/legal artifact acceptance and complete lifecycle proof exist.
