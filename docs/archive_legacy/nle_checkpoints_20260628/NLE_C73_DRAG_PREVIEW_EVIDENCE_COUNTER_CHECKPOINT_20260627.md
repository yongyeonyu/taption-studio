# NLE C73 Drag Preview Evidence Counter Checkpoint - 2026-06-27

## Scope

- Close the drag preview evidence item in the Final Cut Pro-style drag skimming
  lane.
- Keep preview-state logging separate from AVPlayer seek logging.
- Make drag-time mutation evidence explicit for document, autosave, undo, index
  rebuild, decode, and cut-analysis work.

## Change

- `timeline_drag_preview_updated` now records `index_rebuild_count=0`.
- `ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`
  now asserts this field with the existing zero counters:
  - `document_commit_count=0`
  - `autosave_count=0`
  - `undo_record_count=0`
  - `index_rebuild_count=0`
  - `video_decode_count=0`
  - `cut_analysis_count=0`
- `timeline_drag_seek_performed` remains a separate log event for seek
  coalescing and final exact seek proof.

## Validation

- `git diff --check`
  - passed
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation -quiet`
  - passed
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`
  - passed with the existing `appStoreReceiptURL` deprecation warning

## Proof Boundary

- C73 is a focused log-evidence checkpoint. It does not add new connected-iPad
  visual proof.
- Runtime playback regression remains covered by the latest C72 connected-iPad
  analyzer pass.
