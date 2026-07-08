# NLE C20 Frame-X Cache Rebuild Diagnostics Checkpoint - 2026-06-26

## Summary

This checkpoint adds device-log visibility for the live frame-to-X cache hookup.

`TimelineFrameXCoordinateCacheOwner` now logs only when the retained cache really
rebuilds. The analyzer can separately budget all cache rebuilds and playback
cache rebuilds.

## Change

- Added `timeline_frame_x_cache_rebuild` automation events.
- Event fields include content width, total frames, display scale, rebuild count,
  and whether playback interpolation is active.
- Added analyzer field `playback_cache_rebuild_event_count`.
- Added `--max-playback-cache-rebuild-events`.
- Added focused analyzer tests proving only `is_playing=true` rebuilds count
  toward the playback budget.

## Validation

- Python analyzer tests:
  `python3 ios/Scripts/test_analyze_device_timeline_log.py`
- Focused viewport layout tests:
  `TimelineViewportLayoutTests`
- Generic iOS build:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

## Proof Boundary

This checkpoint adds observability. It does not prove the connected iPad rebuild
budget yet; the next real-device run must show playback rebuild count stays
within budget.
