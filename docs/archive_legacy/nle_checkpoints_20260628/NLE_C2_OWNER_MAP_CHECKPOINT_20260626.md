# NLE C2 Owner Map Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C2
phase: Owner Map And Seams
lane: docs/project_reference/CODEMAP current tree alignment
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: 86efc2f3
device_id: not used for this owner-map checkpoint
dirty_state_classification:
  - docs/project_reference/CODEMAP.md owner-map refresh
  - this C2 checkpoint ledger
rollback_point: 86efc2f3
owner_exception: none
```

## What Changed

- `docs/project_reference/CODEMAP.md` no longer points the active hot paths at stale
  `Taption/UI/Editor/*` locations.
- The map now uses the current release tree:
  - `ios/Taption/UI/Release/*`
  - `ios/Taption/UX/Release/*`
  - `ios/Taption/UX/Common/*`
  - `ios/Taption/Core/Release/*`
  - `ios/Taption/Core/Common/*`
- The map is organized by NLE owner lane:
  - `MediaSessionOwner`
  - `PlaybackClockOwner`
  - `TimelineRenderSurfaceOwner`
  - `TimelineInteractionOwner`
  - `TimelineDocumentOwner / EditorCommandOwner`
  - `TextFocusOwner`
  - `ExportRenderOwner`
  - `DiagnosticsOwner`
  - `MediaCodecRouteOwner`

## Current Owner Reality

This checkpoint is an owner-map alignment, not a completed architecture
migration. Most owners are still seams-in-progress rather than final modules.

| Owner | Current state |
| --- | --- |
| `PlaybackClockOwner` | Existing files are identifiable; C3 still needs source-FPS observer policy fix. |
| `TimelineRenderSurfaceOwner` | Current surface is split across viewport canvas, segment block, and chrome resolver. |
| `TimelineInteractionOwner` | Gesture manager split exists, but preview/commit metrics are not yet explicit. |
| `TextFocusOwner` | Keyboard/focus remains concentrated in large `EditorCanvasView` files. |
| `MediaCodecRouteOwner` | Target directory `ios/Taption/Core/Codecs/` does not exist yet; C7 will scaffold it. |

## Verification

Commands used:

```bash
rg --files ios/Taption | rg 'ContentViewModel|PlaybackRefreshClock|VideoPlaybackUXController|TimelineViewportCanvas|SegmentTimelineBlockView|SegmentTimelineChromeStyleResolver|SubtitleFrameTrackGestureManager|SubtitleBoundaryDragging|EditorCanvasView|SubtitleOverlayPresentationMetrics|AV1HEVC|Codec'
rg -n "Taption/UI/Editor|UI/Editor|UX/Editor|Taption/Core/Files" docs/project_reference/CODEMAP.md
```

Result:

- current release owner files were found and used for the map;
- no stale `Taption/UI/Editor`, `UI/Editor`, `UX/Editor`, or
  `Taption/Core/Files` active paths remain in `docs/project_reference/CODEMAP.md`;
- all test paths referenced by `docs/project_reference/CODEMAP.md` were checked against the
  filesystem after correcting:
  - `ios/TaptionTests/Core/Export/BurnedSubtitleVideoEncodingPolicyTests.swift`
  - removal of missing `SubtitleFrameTrackBlockCacheTests.swift`

## Next Checkpoint

Proceed to C3 playback clock source-FPS observer policy:

1. update `ios/Taption/UX/Release/PlaybackRefreshClock.swift`;
2. update `ios/TaptionTests/UX/PlaybackRefreshClockTests.swift`;
3. verify `VideoPlaybackUXController` still installs observers through the
   clock policy;
4. run the focused C3 playback tests.

C3 must keep visual 120Hz responsibility in the timeline visual clock and must
not rewrite subtitle chrome, text focus, gesture semantics, codec/export, or
Metal/default render paths.
