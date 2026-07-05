# RELEASE v01.00.59

Release date: 2026-07-06
Phase: IOS_EDITOR_RELEASE_V01_00_59
Base branch: `main`
Immediately previous release: `v01.00.58`
Release app version: `01.00.59`
Document version: `01.00.59-ios`
App build number: `116`

## Summary

v01.00.59 carries the trackpad frame-X coordinate cache reuse slice onto a new
internal TestFlight build. It keeps touch readiness smoke, physical UITouch
closure, build delivery, and runtime behavior proof as separate evidence
surfaces.

## Changes

- Reuses the `TimelineFrameXCoordinateCache` owner/policy in
  `TimelineTrackpadView`, matching `TimelineViewportCanvas` so trackpad drag,
  double-tap, and pinch layout paths reuse precomputed frame-X coordinates.
- Keeps physical same-direction two-finger UITouch proof open: the latest build
  `115` readiness smoke proved fixture readiness and enabled surface state, but
  no physical UITouch samples reached the app.
- Refreshes live action-item gate evidence and runbook output for 2026-07-06,
  keeping all `10` live queue items accounted and safely blocked where external
  proof is still missing.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.59`.
- `git diff --check` passed.
- Focused layout/cache tests passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -only-testing:TaptionTests/TimelineViewportLayoutTests -quiet`.
- Focused drag-mapping tests passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -only-testing:TaptionTests/NLEDragSkimmingPolicyTests -quiet`.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.59-116.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.59-116/Taption.ipa`.
- TestFlight upload passed. App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY` for build `116`; delivery UUID
  `4a912ac7-9027-408e-8592-8e38db773bb0`.
- Connected-iPad install/launch passed on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; app-container logs copied to
  `ios/Reports/Automation/20260706-075947-ipad-build116-install-launch-*`
  include `app_launched`, version `01.00.59`, build `116`, session
  `C30F39FC-D4FF-4531-B4D0-D73424D011D4`.
- IPA size: `27M` (`26.8MB`); app bundle `43.2MB`; archive `98.9MB`;
  executable `42.2MB`; IPA sha256
  `3b53b634418026559b6cc6ea72ce13b3649d2debda9ebca3b2ac7a4d3d70c095`.
  Size evidence:
  `docs/validation_evidence/release_binary_size_observations_01.00.59_116.json`.

## Next Owner

Physical same-direction two-finger UITouch proof, affected-workflow
keyboard-stuck closure proof, fresh long-project waveform visual proof,
account-side App Store metadata/privacy/screenshots/pricing closeout, Medium
model lifecycle proof, and deeper retained CALayer/Metal timeline surface
migration remain separate follow-up work.
