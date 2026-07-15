# RELEASE v01.02.54

Release app version: `01.02.54`
Document version: `01.02.54-ios`
App build number: `286`

## Changes

- Removes the root `objectWillChange` invalidation previously emitted whenever
  playback crossed a subtitle boundary in localized playback mode.
- Routes the subtitle editor panel's active-row highlight and playback
  auto-scroll through the existing leaf visual transaction bus.
- Preserves paused, loop-playback and edit-session selection handoff behavior.

## Validation

- Generic iOS Debug/Release builds and version validation PASS.
- Connected-iPad focused playback/panel-policy tests: `23/23 PASS`; final
  `01.02.54 (286)` Debug build/install/launch PASS.
- The 1,800-second / 1,000-subtitle / 300-clip final matrix recorded `35/35`
  cases with no D1 rebuild or STEP1 contract regression. C2/C3 remained thermal
  nominal and exposed root active-subtitle publishes `0` through the localized
  producer contract.
- Existing Tier-B frame-health remains OPEN. The lane keeps edit-session
  selection handoff enabled, so it does not isolate the normal-playback
  root-suppression gain; real-finger list-follow and hitch feel remain a manual
  observation gate.
- Detailed evidence:
  `docs/validation_evidence/playback_boundary_hitch_20260715.md`.
- No TestFlight upload is claimed.
