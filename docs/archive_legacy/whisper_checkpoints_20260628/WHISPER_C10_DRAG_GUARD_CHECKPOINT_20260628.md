# Whisper C10 Drag Guard Checkpoint - 2026-06-28

## Scope

- Prevent progressive Whisper/STT snapshots from replacing editor subtitles while
  a timeline drag transaction is active.
- Keep the queue bounded by storing only the latest deferred progressive snapshot.
- Preserve owner edits by flushing the deferred snapshot only after the drag
  session is cleared and registered edits have refreshed protected ranges.

## Implementation

- `applyWhisperProgressiveSnapshot(...)` now checks `timelineDragSession`.
  During active boundary, segment-move, or selection-move drags, it records one
  lightweight `whisper_progressive_snapshot_deferred_for_drag` event and stores
  the latest packet without mutating `subtitles`.
- Drag finish/cancel paths call
  `flushPendingWhisperProgressiveSnapshotAfterDrag(reason:)` after the transaction
  exits. Boundary finish calls this after `registerSubtitleEdit(before:)`, so the
  dragged Whisper row range is protected before the deferred snapshot merges.
- Session exit, subtitle close, and new progressive proof/Recognition starts
  clear stale pending snapshots.

## Proof

- Focused simulator tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveSnapshotDefersWhileBoundaryDragIsActive -only-testing:TaptionTests/ContentViewModelTests/finishingBoundaryDragFlushesDeferredWhisperSnapshotWithoutOverwritingDragEdit -only-testing:TaptionTests/ContentViewModelTests/cancellingBoundaryDragFlushesLatestDeferredWhisperSnapshot -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveRecognizingRowsCanBeEditedBeforeFinalSnapshot -quiet`
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected iPad install/launch passed:
  `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
  with logs under `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.

## Boundaries

- This checkpoint protects the progressive snapshot path. The older
  `applySpeechAutoCaptionSegments(...)` full replacement path remains a separate
  merge-policy follow-up if that backend is used while a drag is active.
- This does not prove the C92 touch-drag current-session summary gate; that proof
  remains the next touch/NLE slice.
