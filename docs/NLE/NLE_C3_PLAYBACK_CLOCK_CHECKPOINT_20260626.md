# NLE C3 Playback Clock Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C3
phase: Playback Clock / Timeline Hot Path
lane: source-FPS AVPlayer observer policy
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: 2e2b8f12
device_id: not used for this focused unit checkpoint
dirty_state_classification:
  - narrow code change in PlaybackRefreshClock
  - focused tests in PlaybackRefreshClockTests
rollback_point: 2e2b8f12
owner_exception: none
```

## Problem

The NLE protocol requires:

- AVPlayer observer cadence follows source media FPS.
- ProMotion / 120Hz smoothness belongs to the visual timeline clock, not to
  AVPlayer periodic callbacks.

Before this checkpoint, `PlaybackRefreshClock.observerFPS(forSourceFPS:)`
ignored `sourceFPS` and returned normalized display FPS. On a 120Hz iPad this
could drive AVPlayer observer callbacks at 120Hz for 23.976/29.97/59.94fps
media, increasing CPU pressure and SwiftUI publish risk.

## Change

- `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
  - added `minimumObserverFPS = 1`;
  - when valid `sourceFPS` exists, observer FPS now rounds source cadence and
    clamps it to `1...maximumDisplayFPS`;
  - when source FPS is unknown or invalid, observer policy explicitly falls back
    to display cadence.
- `ios/TaptionTests/UX/PlaybackRefreshClockTests.swift`
  - replaced old display-FPS observer expectation;
  - added 23.976 -> 24, 29.97 -> 30, 59.94 -> 60, 120 -> 120 cases;
  - added source-based interval proof for 29.97fps media;
  - kept unknown-source fallback explicit.

## Verification

Focused clock test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c3-playback-refresh-clock.log
```

Focused C3 playback suite:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c3-playback-focused.log
```

Command shape:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/LightweightVideoPlayerViewTests \
  -only-testing:TaptionTests/VideoPlaybackUXControllerTests \
  -only-testing:TaptionTests/PlaybackPerformanceMonitorTests \
  -only-testing:TaptionTests/PlaybackRefreshClockTests \
  -only-testing:TaptionTests/PlaybackSubtitleSyncTests \
  -quiet
```

## Non-Goals

This checkpoint does not change:

- timeline visual display-link cadence;
- subtitle chrome or render surface;
- keyboard/focus behavior;
- drag/gesture semantics;
- codec/export behavior;
- Metal/default render path.

## Remaining C3 Proof

Before C3 can be considered device-proven, a current iPad playback log must
show:

- 29.97/30fps source -> observer about 30fps;
- 59.94/60fps source -> observer about 60fps;
- true 120fps source -> observer may be 120fps;
- visual timeline remains device-max capable;
- `videoState` publish and static cache rebuild counts do not spike at display
  cadence.
