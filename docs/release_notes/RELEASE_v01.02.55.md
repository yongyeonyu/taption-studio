# RELEASE v01.02.55

Release app version: `01.02.55`
Document version: `01.02.55-ios`
App build number: `287`

## Changes

- Keeps the green playhead bean, time/frame widget and subtitle-preview widget
  pinned to the shared fixed-center playhead during narrow playback updates.
- Prevents the global overlay from projecting a live frame through the stale
  playback-start viewport offset and moving all three widgets offscreen.
- Retains the existing moving playhead behavior when the fixed-center kill
  switch is disabled on a fit-to-view timeline.

## Validation

- Version validation, `git diff --check`, generic iOS `build-for-testing` and
  generic Release PASS.
- M5 simulator focused overlay-position/playback-boundary/panel suite:
  `25/25 PASS`.
- Connected-iPad final Debug build/install/launch/readback PASS. The
  1,800-second / 1,000-subtitle / triangle-scale-225 fixture completed 16 seconds
  of actual AVPlayer playback to frame `475` with workflow failures `0`.
- Physical XCTest was blocked before test execution by Xcode worker
  materialization, and the iPad file service did not return the generated
  snapshot files. Owner-visible widget retention remains the final direct
  visual confirmation on the installed candidate.
- Detailed evidence:
  `docs/validation_evidence/playhead_widget_sync_hotfix_20260715.md`.
- No TestFlight upload is claimed.
