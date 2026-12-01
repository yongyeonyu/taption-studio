# PLHPRB1126 — diagnostic for the deferred `localPlayheadFrame` write (BUG-006 item 4)

Request (2026-11-26): the owner chose "2) 플레이헤드 진단 로그 넣기". This
approves a diagnostic in `TimelineViewportCanvas` (timeline core). It is not a
fix.

## Suspicion (from `BUG6ME1126`)

On the `.retainedSpineLeaf` route (playback), `onReceive(playTimePublisher)`
defers `localPlayheadFrame = N; contentWindowRefreshAnchorFrame = N` with
`DispatchQueue.main.async`. If a synchronous committed-frame write of M runs
first, the deferred block puts back the older N. Two writes can do that:
`onChange(of: videoState.currentFrame)` and `onAppear`. The visible risk is a
stop plus seek in the same turn: the materialization window stays at N and the
lanes at M look empty.

## Change

Diagnostic only; no written value or order changes.

- New `Taption/Core/Engine/Policy/TimelineDeferredPlayheadWriteProbe.swift`.
  It is a `@MainActor` class with a counter of committed writes.
  - It is a reference type held in `@State`, so bumping the counter never
    invalidates the body.
  - `isReordered` is true only when a committed write happened between
    scheduling and running, and the deferred frame differs from the current
    `localPlayheadFrame`.
- `TimelineViewportCanvas`:
  - `onChange(of: videoState.currentFrame)` and `onAppear` call
    `noteCommittedWrite()`.
  - The deferred block captures the token when it is scheduled. When it runs,
    it logs `timeline_deferred_playhead_write_reordered` before its unchanged
    write. Fields: `deferred_frame`, `committed_local_frame`, `anchor_frame`,
    `reordered_count`.
  - The event appears only on a reorder, so a normal run logs nothing.

## Tests

`TimelineDeferredPlayheadWriteProbeTests` covers three cases: in order, a
reorder, and a reorder of the same frame (not reported).

## Evidence

- `run1.xcresult`, 2026-11-26:
  - HEAD `cff333b51` plus this change; the tree also had other sessions'
    uncommitted Korean copy and docs.
  - Debug build; iPad Pro 13-inch (M4) simulator on iOS 27.0, run-owned and
    deleted afterwards; load average 137.
  - 444 of 444 passed, in 12 suites, including every suite that pins
    `TimelineViewportCanvas.swift` source text:
    - TimelineRenderSpineTests 112
    - NLEClipStripTimelineLayoutTests 97
    - TimelineWaveformGPUScenePresentationTests 57
    - TimelineZoomStateTests 44
    - AdaptiveRetainedPageCapacityPolicyTests 35
    - WaveformRetainedPageRefillDirectionPolicyTests 23
    - TimelineRenderClockInstanceLifecycleTests 20
    - EditorInputCallbackVisibilityContractTests 18
    - TimelineWaveformLaneSharedProjectionTests 16
    - TaptionEngineImportBoundaryTests 14
    - TaptionArchitectureBoundaryTests 5
    - the probe tests 3

## Device scenario (remaining gate)

On the iPad, with a build that contains this change, use the owner's long
project.

1. Play. While playing, tap the ruler or a clip far from the playhead (a seek
   that stops playback). Repeat 20 times at different distances.
2. Play, then pause and immediately jump with the keyboard (frame or
   subtitle jump). Repeat 20 times.
3. Keep the screen recording and the newest `TaptionLogs-*.txt`.

Verdict:
- **No `timeline_deferred_playhead_write_reordered` event:** the race does not
  occur in practice; close item 4 without a fix.
- **Events, but no blank lane in the recording:** the race occurs and is
  harmless.
- **Events together with a blank lane:** a fix is needed. The likely fix is to
  skip the deferred write when `isReordered`. It must be checked against the
  frozen-initial-window bug that the deferral exists to avoid.

## Remaining gates

- The device run above.
- Not committed.

## 2026-12-01 — iPad UI-test evidence (IPDGAT1130 `plhprb2`)

- 20 rounds of Play → far global-canvas seek (stop and seek in one turn): 0 reordered deferred writes, every seek landed on its target half. Canvas path clear. Open: keyboard jump after pause, and ruler/clip tap by hand.
