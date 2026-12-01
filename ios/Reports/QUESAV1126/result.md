# QUESAV1126 — batch queue save base cost (W7, BUG-008; owner choice B)

Request (2026-11-26): "W7 큐 저장 개선", then "B 절충안".

## Cause

From `QCP1125S03`: a no-change save of a 50-item queue spends almost all of
its time in `BatchCaptionCollectionStore.publish`. On the iPad that is
~690 ms, ~14 ms per item. For every item and every save it did this:

- It resolved the same checkpoint path 3 times with `TaptionContainedPath.resolve`
  (`publishedCheckpointDirectory`, then `contained(relative)`, then the
  editing path).
- It ran `checkpointIsComplete`, which resolves containment for each of 6–7
  files and calls `memo.proof`. `memo.proof` does its own symlink resolution,
  standardization and `stat`.
- It did all of this even for items without a snapshot, which publish no path.

## Solution

All changes are in `Taption/Core/Release/BatchCaptionQueue/`:

- `BatchCaptionCollectionStore.VerifiedCheckpoints`: a per-session record of
  the checkpoints this process has verified. Each entry holds:
  - the checkpoint identity (`checkpointDirectory(item)`);
  - the group folder path;
  - the relative path and the resolved URL;
  - the change stamp (device, inode, size, mtime, ctime) of **every** file
    the verification read: the project proof files plus `captions.srt` and
    `captions.mov`.
- A save reuses an item only while its identity, folder and every stamp are
  unchanged. Then it costs one `stat` per file and no containment or proof
  work. Any rewrite, replacement or removal misses the record. The save then
  runs the full verification and, as before, copies the checkpoint again or
  fails with `outputCollision`.
- An entry is recorded only after `checkpointIsComplete` passes, and only if
  the stamps read before and after that check are equal. A file that changes
  during verification is therefore never recorded.
- The record lives with the proof memo in `BatchCaptionQueueStore.publicationProofs`,
  per job and in memory only. A new process starts with nothing recorded.
- Deduplication:
  - `publishedCheckpointDirectory` returns the URL it already resolved.
  - Items without a snapshot skip checkpoint resolution.
  - The editing path is resolved only for items with an individual project.
- This is stronger than the B proposed to the owner, which checked one
  representative file: every verified file's stamp is checked, at stat cost.
  What a reused item skips is re-checking containment, so a parent folder
  swapped for a symlink to the same files is not re-noticed until a stamp
  changes or the project is reopened. Restore and reopen still verify fully.

## Tests

- `BatchCaptionQueueStoreHygieneTests/repeatedSaveReusesUnchangedCheckpointProofsAndStillDetectsRewrite()`
  is updated to the new behavior.
  - The third save reuses the checkpoint: `publicationCheckpointReuseCount`
    goes up by 1, and no proof is read (`publicationProofReuseCount` goes up
    by 0).
  - It still detects an in-place rewrite of `captions.srt` with
    `outputCollision`.
  - On the old code the new counter does not exist, and the old expectation
    (6 proof hits per save) contradicts the new one.
- New: `BatchCaptionQueueStoreHygieneTests/reusedCheckpointThatWasDeletedIsVerifiedAndCopiedAgain()`.
  After the published checkpoint is removed (as in the Files app), the next
  save misses the record and copies the checkpoint again.

## Evidence

- `run2.xcresult`, 2026-11-26:
  - HEAD `9584c9a8d` plus the dirty tree.
  - Debug build; iPad Pro 13-inch (M4) simulator on iOS 27.0, run-owned and
    deleted afterwards.
  - Load average was 108 at the start and 253 at the end.
  - 73 of 73 passed:
    - BatchCaptionCollectionStoreTests 31
    - BatchCaptionQueueStoreTests 32
    - BatchCaptionQueueStoreHygieneTests 4
    - ProjectOperationTraceTests 5
    - temporary measurement 1
- 50-item steady save (`timing.txt`, temporary test, now deleted):
  - With the record kept (B): full `store.save` 15, 18, 16, 17, 15 ms;
    250 of 250 checkpoint reuses.
  - With a fresh record on every save (deduplication only): `publish`
    176, 212, 192, 184, 191 ms.
  - Before, from `QCP1125S03` on the simulator: `publish` 337–438 ms at load
    43–220.
  - Simulator numbers are estimates; the simulator runs these metadata calls
    about 6× slower than the host.
- `run1`: did not compile. The errors were in the temporary test only (actor
  `rootURL`, a missing `TaptionCoreEngine` import). This was not a product
  verdict.

## Remaining gates

- iPad: the 50-item steady save after the change. It was ~690 ms before.
- Not committed.

## 2026-12-01 — iPad timing (closes the device gate)

- Temporary Swift test `QUESAV1126DeviceTimingTemp/fiftyItemSteadySaveTiming()` (50 items with published projects and SRTs; two warm saves, then five timed saves), run on the iPad Pro inside the Debug FINALiER test host (`run_device.sh`, backup FINBAK1201). Deleted after the run.
- Result (`device.log`): first save 4195 ms (publishes every checkpoint), **steady no-change save 25, 26, 25, 25, 25 ms**, checkpoint reuse 250/250. Before the fix the iPad took ~690 ms per steady save.
