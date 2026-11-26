# BUG6ME1126 — measure the four unmeasured BUG-006 suspicions

Request (2026-11-26): the owner chose "1) BUG-006 측정". Measure first, change
nothing. No product source changed. A temporary measurement test was added,
run and deleted.

## 1. E5RT purge at cold launch when a purge is deferred

- Path: `TaptionApp.init` checks for `.e5rt-purge-requested`. If the marker
  exists, it runs `TaptionManagedCacheWorkspace.purgeDeferredE5RTIfNeeded`
  synchronously on the main thread. The work is a usage walk, a recursive
  delete, a second walk and the marker removal.
- Measurement: a copy of a real Core ML E5RT cache (another app's simulator
  container: 248 files, 604 folders, 750,403,864 bytes). It sat on the
  external work volume and the purge was called from the simulator test host.
  Three runs:
  - 0.392 s, 0.414 s, 0.386 s;
  - all 248 files removed, the marker removed;
  - load average 25–37.
  - Log: `purge-timing.txt`.
- Without a marker, the check costs 15–30 µs. Earlier device logs show
  `e5rt_purge_ms` 0.08–1.1 ms.
- Verdict: a real launch cost of about 0.4 s on the main thread, but only on
  the one launch after "Clear cache" deferred an E5RT purge. The marker is
  removed on success, so it does not repeat. This is a Mac-disk estimate; the
  iPad timing is not measured. A fix would move the purge off the main thread
  or after the first frame. **Owner choice; no change made.**

## 2. Leaked batch worker model (`BatchCaptionQueueProcessingAdapter`)

- Source read:
  - `ContentView.configureBatchCaptionQueue` creates one adapter per
    ContentView and keeps it in `@State`, so the worker model lives as long as
    the app by design.
  - The Whisper decoder is `SpeechRuntimeDecoder.shared`, so the worker does
    not hold a second copy of the model.
  - After each item, the worker calls `exitEditorSession()`, which releases
    its media.
  - `deinit` stops the run when the adapter is released.
- Test run (`run1.xcresult`):
  `BatchCaptionQueueAdapterReleaseTests/releasingTheAdapterEndsTheWorkerRunAndFreesTheModel()`
  Passed. Releasing the adapter frees the worker model mid-run.
- Verdict: no leak. **No change warranted.**

## 3. `Task` properties not named in `ContentViewModel.deinit`

- Source audit: 42 `Task` stored properties; 16 are not cancelled in `deinit`.
  Each one is in one of these groups:
  - **Weak `self`, one shot:** it does its work and returns. Examples:
    lint refresh, the autosave backup write, the project/Luma/save export
    tasks, NLE projection hydration, launch hydration, workspace usage
    refresh, playback visual activation.
  - **Weak `self`, ends on its own:** the run-timing loop returns within 1 s
    once `self` is nil. Source-subtitle recognition stops between jobs,
    because `isCurrent()` turns false when `self` is nil.
  - **Alias of a task `deinit` already cancels:**
    `combinedAutoCaptionConcurrentCutAnalysisTask` is `cutBoundaryDetectionTask`.
    `speakerDiarizationDrainingTask` is an already-cancelled diarization task.
  - **Keeps `self` alive on purpose:** project-browser deletion captures `self`
    strongly so it finishes the deletion. `combinedAutoCaptionMenuRunTask`
    keeps the model alive for the whole run, which is accepted as
    `withKnownIssue`.
    - Re-run: `ContentViewModelReleasedModelRunTests/releasedModelDoesNotOutliveItsCombinedRun()`
      recorded its known issue, so it still reproduces.
- Verdict: no task runs unbounded after the model is released. At most the
  in-flight step finishes. **No change warranted.**

## 4. Unordered main-queue write of `localPlayheadFrame` (`TimelineViewportCanvas`)

- Source read: on the `.retainedSpineLeaf` route (playback),
  `onReceive(playTimePublisher)` defers
  `localPlayheadFrame = N; contentWindowRefreshAnchorFrame = N` with
  `DispatchQueue.main.async`. A synchronous write could race with it:
  `onChange(of: videoState.currentFrame)` writing a committed frame M in the
  same run-loop turn. The deferred block would then land after it and put back
  the older N.
- On this route `localPlayheadFrame` drives only the materialization window,
  not the visible playhead; the spine clock moves the playhead.
- While playback continues, the next refresh corrects it. The visible case is
  a seek that stops playback in the same turn as a refresh tick. The content
  window could then stay centered at N with an empty area at M until the next
  frame change.
- Verdict: plausible but narrow. It is not measured, because a measurement
  needs a diagnostic in `TimelineViewportCanvas` (timeline core). The
  diagnostic would log when the deferred block lands with
  `refreshFrame != videoState.currentFrame`, together with a device
  playback-stop + seek scenario. **Owner approval needed before touching that
  file. No change made.**

## Evidence

- `run1.xcresult`, `run1.log`: 2026-11-26.
  - HEAD `9584c9a8d` plus the dirty tree.
  - Debug build; iPad Pro 13-inch (M4) simulator on iOS 27.0, run-owned and
    deleted afterwards.
  - 3 tests, all passed, one with a known issue. Selectors:
    - `BUG6MeasureE5RTPurgeTemporaryTests/measureDeferredE5RTPurgeLaunchCost()`
      Passed. This test is temporary and now deleted.
    - `BatchCaptionQueueAdapterReleaseTests/releasingTheAdapterEndsTheWorkerRunAndFreesTheModel()`
      Passed.
    - `ContentViewModelReleasedModelRunTests/releasedModelDoesNotOutliveItsCombinedRun()`
      Expected Failure (known issue).
- The fixture copy on the work volume was deleted.

## Item 1 fix (owner chose "옮겨", 2026-11-26)

- `TaptionManagedCacheWorkspace.detachDeferredE5RTIfNeeded` runs in
  `TaptionApp.init` and does only fast work on the main thread:
  - It renames the E5RT cache to `<bundle cache>/.e5rt-detached-<UUID>` and
    removes the marker.
  - This happens before any Core ML load, so Core ML builds a fresh cache, and
    the slow delete never touches files that a model is using.
- `purgeDetachedE5RTFolders` then runs in a `Task.detached(priority: .utility)`
  and deletes every such folder. That includes a folder left behind by a launch
  that was killed mid-delete. It logs `e5rt_cache_cold_launch_purge_completed`
  with `route=detached_background`.
- If the rename is refused, the old synchronous in-place purge runs. That
  happens when a file in the cache holds active storage (the tree walk runs
  only when something is registered) or when the move or the marker removal
  fails. Its deferred and failed statuses are unchanged.
- Tests (`TaptionTemporaryWorkspaceTests`):
  - `coldLaunchE5RTDetachMovesCacheAsideAndBackgroundPurgeDeletesIt()`
  - `coldLaunchE5RTDetachWithActiveFileFallsBackAndKeepsMarker()`
  - `coldLaunchE5RTPurgeReclaimsAFolderAKilledLaunchLeftBehind()`
  - Before the fix these do not compile, because the API did not exist; they
    are new-behavior tests.
  - The first run (`fix1.xcresult`, 39/40) caught a real defect in my first
    draft: the folder prefix `.e5rt-purge-` also matched the marker
    `.e5rt-purge-requested`, so the sweep would have deleted the marker after
    a fallback. The prefix is now `.e5rt-detached-`.
- `fix2.xcresult`: the whole `TaptionTemporaryWorkspaceTests` suite (39) plus
  the adapter release test, 40 of 40 passed.
  - Debug build, iPad Pro 13-inch (M4) simulator on iOS 27.0, run-owned and
    deleted afterwards; load average 85.
  - It includes the existing `deferredE5RTPurgeRunsBeforeTheNextRuntimeLoad()`
    and the in-place purge tests.
- Not measured: the launch time on the iPad after Clear cache.

## Remaining gates

- Item 1: the iPad cold-launch timing after Clear cache. The fix is in source.
- Item 4: owner approval for a diagnostic in `TimelineViewportCanvas`, then a
  device run.
- Not committed.
