# NLE C4c Static Render Diagnostics Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C4c
phase: Render Surface / Static-Dynamic Split
lane: static render rebuild diagnostics
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: dfaf4739
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - low-frequency static render rebuild logging
  - stable diagnostics payload fields
rollback_point: dfaf4739
owner_exception: none
```

## Problem

C8 real-device proof needs render cache rebuild counts and reasons, but logging
must not repeat the older diagnostics mistake of doing file IO every playback
tick. The C4 surface signature now proves playback-only ticks are stable, so the
next step is to expose semantic rebuild events without turning diagnostics into
a hot path.

## Change

- Added `TimelineRenderPerformanceTuning.usesSubtitleStaticRenderDiagnosticsLogging`.
  - Default is enabled because logging only fires on signature changes.
  - Environment override: `AISS_SUBTITLE_STATIC_RENDER_DIAGNOSTICS`.
- Added `SegmentTimelineStaticRenderDiagnostics.fields`.
  - Stable keys: `reason`, `static_rebuild_count`, `visible_block_count`,
    `content_width`, active/selected/editing presence, merge-preview count,
    white-mode state, and `status`.
- `SubtitleFrameTrackView` now logs
  `subtitle_static_render_surface_rebuilt` only when
  `SegmentTimelineStaticRenderCachePolicy.rebuildReason` returns a semantic
  reason.

## Validation

Focused diagnostics/render tests:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c4c-static-render-diagnostics.log
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c4c-generic-ios-build.log
```

Command shape:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests \
  -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests \
  -only-testing:TaptionTests/PlaybackPerformanceMonitorTests \
  -only-testing:TaptionTests/PlayheadVisualStateTests \
  -quiet
```

## Non-Goals

This checkpoint does not claim:

- a real iPad log has already shown the new event;
- static rebuild count is already below a final threshold on device;
- blur/jitter is visually fixed;
- C4 is complete across waveform/border/chrome surfaces.

## Next Checkpoint

Run current-commit simulator/device proof when available, then continue C4 with
border/chrome ownership or move into C5 interaction transactions depending on
the freshest device evidence.
