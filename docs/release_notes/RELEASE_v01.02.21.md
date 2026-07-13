# RELEASE v01.02.21

Release app version: `01.02.21`
Document version: `01.02.21-ios`
App build number: `253`

## Changes

- Restores STT2 Turbo controls on iPhone TestFlight when the sandbox receipt
  file has not yet materialized. Bundle receipt URL classification is backed by
  verified StoreKit sandbox AppTransaction resolution; production/public
  Release remains fail-closed.
- Completes the accepted localized gesture-preview phase. Boundary, segment and
  selection moves retain one immutable source context and publish only changed
  rows/neighbors during the gesture, commit once on release and discard cancel
  without document or undo mutation.
- Consolidates all remaining Optimize2 work into the sole live action queue and
  removes `docs/optimize2.md`. Profile-first launch, I/O, undo, export,
  lifecycle, publisher and cache-invalidation axes remain open until measured.

## Validation

- `git diff --check`: PASS.
- StoreKit/STT2 plus localized-preview focused iPhone simulator tests:
  `9/9 PASS`; adjacent move tests `4/4 PASS`.
- Project-open/export/cache-lane local analyzer tests: `45/45 PASS`; NLE cache
  owner baseline/current `90/90`.
- Generic iOS build: PASS;
  `ios/Reports/Logs/stt2-optimize2-local-preview-generic-build.log`.
- Version validation: `Version OK: 01.02.21`; active release snapshot audit and
  its `7/7` unit tests PASS; local fixtures PASS.
- Version plus iPhone STT2/TestFlight channel focused tests: `6/6 PASS`,
  failures `0`, skipped `0`;
  `ios/Reports/XCResult/testflight-01.02.21-253-focused.xcresult`.
- Generic Release iOS build: PASS;
  `ios/Reports/Logs/testflight-generic-release-build-01.02.21-253.log`.
- Release-source checkpoint: `3af7f90ee`; functional checkpoint `a6a27ad7b`.
- Archive: PASS,
  `ios/Reports/Archives/Taption-01.02.21-253.xcarchive`.
- Export: PASS,
  `ios/Reports/TestFlightExport/01.02.21-253/Taption.ipa`.
- IPA metadata: `01.02.21 (253)`, iPhone+iPad `[1,2]`, Apple Distribution
  signed; SHA-256
  `016f6c128ca7c083a1b73d159e86d2043db8cb0aa2fc0298633d10836f5673e9`.
- Upload: PASS, delivery UUID
  `bd91d3be-76d6-4f12-bd6b-2802f0b10aaa`,
  `ios/Reports/Logs/testflight-upload-01.02.21-253.log`.
- App Store Connect: `VALID` / `INTERNAL_ONLY`, errors `0`.

## Proof boundary

- Simulator and distribution evidence do not close real Turbo download,
  recognition, finger gesture, large-project performance, refresh-rate,
  thermal or peak-RSS gates. No physical-device proof is claimed in this batch.
