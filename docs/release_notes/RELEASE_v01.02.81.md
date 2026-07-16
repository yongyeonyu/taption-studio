# RELEASE v01.02.81

Release app version: `01.02.81`
Document version: `01.02.81-ios`
App build number: `313`

Status: `TIMELINE_ZOOM_SYNC_VALIDATION_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Cancels an obsolete debounced interaction-to-model zoom publish before an
  asynchronously restored project zoom is synchronized model-to-interaction.
- Prevents the pre-restore fit scale and restored detail scale from repeatedly
  driving each other and rebuilding the waveform, subtitle and touch surfaces.
- Clears a completed zoom debounce so editor-exit flush cannot publish it a
  second time.

## Validation

- Owner screen recording and connected-iPad interaction log identified the
  remaining `1 <-> 216.57` model-sync loop on `01.02.80 (312)`: session
  `491A75D9-683A-4941-8D33-7E15B063468E` recorded 81 zoom mutations, all from
  `model_sync.published_zoom_scale`, plus 174 surface cache rebuilds.
- `git diff --check`: PASS.
- `TimelineInteractionStateStoreTests`: `14/14 PASS` on the iPad Pro 11-inch
  (M5) simulator and `14/14 PASS` on the connected iPad Pro 12.9-inch
  (6th generation), including three restore-order/pending-task regressions.
- Generic iOS build: PASS.
- Connected-iPad Debug build/install/launch/readback: `01.02.81 (313)` PASS.
- Large 320-row project-browser open UI: `1/1 PASS` on the iPad Pro 11-inch
  (M5) simulator. Its 12.5-second app session recorded zero zoom mutations and
  four expected total-frame cache rebuilds; no width/scale oscillation appeared.
- The connected-iPad version of that UI test was attempted twice but the test
  runner did not initialize because Automation Mode timed out before app test
  execution. This is a host/device automation blocker, not a product failure.
- Owner-visible confirmation on the original 318-clip project remains a
  separate manual UX gate on the installed `01.02.81 (313)` build.
- TestFlight upload was not requested and was not performed.
