# Fixed-center playhead widget sync hotfix — 2026-07-15

## Report and cause

Owner report on installed `01.02.54 (286)`: pressing Play caused the green bean,
time/frame widget and subtitle-preview widget to move away/disappear together.

The three surfaces share `TimelinePlayheadOverlayView`'s
`isPositionVisible` gate. Narrow `playTimePublisher` updates changed the live
frame, but `playbackPlayheadBridge(for:)` projected that frame through the
viewport offset captured at playback start. With the shipping fixed-center
timeline, the timeline content moves under a stationary playhead; the global
overlay instead travelled across the stale viewport and eventually left it.
The former per-subtitle root invalidation refreshed that offset often enough to
mask the defect. Removing the root invalidation exposed it.

Competing hypotheses were rejected:

- a missing active-subtitle bus event could hide subtitle text, but cannot hide
  the time widget and green bean together;
- a missing bean target can hide only the green bean, not both widgets.

## Fix

- Narrow live-position updates now keep the global overlay at the base bridge X
  whenever `FixedCenterPlayheadScrollPolicy` is enabled.
- With the fixed-center kill switch disabled, zoomed playback follow also keeps
  base X while legacy fit-to-view retains its moving playhead behavior.
- Time/frame text, active-subtitle bus updates and live slice-target resolution
  still use the narrow live frame; only the incorrect X projection changes.

## Verification

- Version: `01.02.55 (287)`; version validation and `git diff --check` PASS.
- Generic iOS `build-for-testing`: PASS. This compiles the app and test target.
- Generic iOS Release: PASS.
- iPad Pro 11-inch (M5) simulator focused policy/boundary/panel suite:
  `25/25 PASS`, failures `0`, skipped `0`.
  `ios/Reports/Logs/playhead-widget-sync-v287-focused-m5.xcresult`
- Connected iPad final Debug build/install/launch/readback PASS at
  `01.02.55 (287)`.
- Connected-iPad 1,800-second / 1,000-subtitle / triangle-scale-225 playback:
  actual AVPlayer ran 16 seconds to frame `475`; playback start and completion
  were `status=ok`, workflow failures `0`, and both requested 1366×1024 runtime
  snapshots were generated with `status=ok`.
  `ios/Reports/BetaDeviceTest/01.02.55-287-playhead-widget-sync/`

## Evidence boundary

- Physical focused XCTest never started: Xcode remained at `waiting for workers
  to materialize` for 282 seconds and was interrupted. This is not counted as a
  test failure; the same focused suite passed on M5 simulator.
- The iPad file service did not copy the two generated snapshot PNG files or
  the auxiliary automation log back to the Mac. Two later sentinel-copy
  attempts also stalled/failed before launching a new product run and were
  stopped. The recovered primary proof log is complete, but no Mac-side visual
  inspection or detachment-event aggregation is claimed.
- The corrected `01.02.55 (287)` binary is installed and ready for the owner's
  immediate visual confirmation. No TestFlight upload is claimed.
