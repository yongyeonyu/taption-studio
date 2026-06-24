# Taption Metal Optimization Goal

이 문서는 Metal 성능 개선 목표와 측정 기준만 담는다. 완료된 패치 설명과
과거 proof 목록은 여기에 남기지 않는다.

## Objective

Metal 기본 backend에서 Taption iPad timeline을 더 가볍고 즉각적으로 만든다.

최종 상태:

- 재생 중 timeline 움직임이 부드럽다.
- 자막 경계/다이아몬드/세그먼트 이동이 첫 터치부터 바로 반응한다.
- playhead tail, subtitle chrome, waveform, ruler가 깨지지 않는다.
- keyboard hide, save/ad/project/import/export/VAD/autosave 동작은 변하지
  않는다.
- SwiftUI rollback은 유지된다.

## Non-Negotiables

- 기본 backend: `metal`
- rollback backend: `AISS_TIMELINE_RENDER_BACKEND=swiftui`
- 기본 off:
  - `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=0`
  - `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=0`
  - `AISS_TIMELINE_ON_DEMAND_HANDLES=0`
  - `AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=0`
  - `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=0`
- public UI text 변경 금지.
- TestFlight upload, commit, push는 별도 사용자 요청 전까지 금지.

## Performance Targets

### Simulator Targets

11-inch and 13-inch iPad simulator:

- default backend diagnostic reports `metal`.
- 60-second playback metric completes.
- playhead remains center locked.
- playhead tail has positive height and is visible.
- subtitle chrome and diamond chrome remain visible through SwiftUI fallback.
- frame-drop p95 must not regress against the latest recorded Metal baseline.
- no new UI smoke failure in boundary/diamond/segment move surfaces.

### Real iPad Targets

Connected iPad:

- latest installed app launches with backend `metal`.
- app/input log session ids match.
- `display_hz=120` when hardware reports 120Hz.
- playback frame-drop p95 is at or below one 120Hz frame budget where measured.
- CPU p95 is lower than SwiftUI on the same workload, or the no-regression
  exception is explicitly recorded.
- boundary drag and diamond drag do not pause when crossing neighboring segment
  boundaries.
- keyboard hide completes in edit mode.
- Apple Pencil or direct touch starts boundary preview without visible delay.

## Metrics To Capture

Playback:

- `render_backend`
- `display_hz`
- `playback_sample_count`
- `frame_drop_p95_ms`
- `frame_drop_count`
- `cpu_p95_percent`
- `process_rss_p95`
- `playhead_viewport_x`
- `playhead_tail_height`

Interaction:

- `touch_began_to_preview_ms`
- `touch_began_to_commit_ms`
- `drag_changed_delta_ms`
- `interaction_event_delta_ms`
- routed target type
- boundary/diamond/segment target frame before and after drag

Render:

- visible segment count
- packet count per second
- static geometry rebuild count
- SwiftUI overlay node estimate
- Metal drawable skip count
- command-buffer or allocation churn if Instruments is used

## Work Queue

### 1. Real iPad Metal Proof

Purpose: prove simulator results on actual hardware.

Required sequence:

1. Check latest iCloud log.
2. Install latest build on connected iPad.
3. Launch and collect app/input logs.
4. Confirm backend `metal`.
5. Run playback workload.
6. Run boundary/diamond/segment move workload.
7. Run keyboard hide workload.
8. Compare with SwiftUI rollback if Metal regresses.

Current gate:

- Latest iCloud log on `2026-06-24 14:46:35 +0900` is
  `TaptionLogs-20260624-144635.txt`, but that session launched with
  `timeline_render_backend=swiftui`, so it is not Metal proof.
- Connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` currently reports
  `unavailable`; install/launch/log collection must wait for an available
  device.

### 2. Metal Input Promotion

Only start after real iPad Metal default proof passes.

Candidate flags:

```bash
AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1
AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=0
```

Required proof:

- boundary/diamond/segment move on 11-inch simulator
- same on 13-inch simulator
- same on real iPad
- SwiftUI fallback still works

### 3. Metal Boundary Chrome Promotion

Only start after Metal input promotion passes.

Candidate flags:

```bash
AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1
AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1
```

Required proof:

- selected segment border is correct
- arrow handles are correct
- diamond handles are correct
- playhead tail is not clipped
- compressed/recent-project restore layout does not corrupt chrome

## Simulation Validation Matrix

11-inch:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetal()' \
  '-only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible()' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot()' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot()' \
  -quiet
```

13-inch:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetal()' \
  '-only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible()' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot()' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot()' \
  -quiet
```

Playback metrics:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal' \
  -quiet

cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal' \
  -quiet
```

Interaction stress:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke' \
  -quiet
```

## Real Device Validation Matrix

Find latest iCloud log:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

Install:

```bash
cd ios && Scripts/list_test_devices.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

Collect Metal default log:

```bash
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-metal-default Scripts/collect_device_automation_log.sh
```

Collect explicit Metal candidate launch if needed:

```bash
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-metal-candidate Scripts/launch_metal_candidate_on_device.sh
```

Collect SwiftUI rollback comparison:

```bash
cd ios && AISS_TIMELINE_RENDER_BACKEND=swiftui \
  DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E \
  DEVICE_LABEL=ipad-swiftui-rollback \
  Scripts/collect_device_automation_log.sh
```

## Rollback Rules

Rollback to SwiftUI only when a focused proof shows release-blocking regression:

- timeline does not render
- playback is visibly worse and narrow Metal fix is not obvious
- boundary/diamond/segment move regresses
- keyboard hide regresses
- save/ad/project/import/export/VAD/autosave regresses

Rollback patch:

- set `TimelineRenderPerformanceTuning.defaultTimelineRenderBackend` to
  `.swiftui`
- keep explicit Metal launch path available
- document rollback reason in `docs/test_result.md`

## Closeout Rule

When an item is complete:

- remove it from this file and `implementation_plan.md`
- record concrete proof in `docs/test_result.md`
- leave only the next open Metal performance target here
