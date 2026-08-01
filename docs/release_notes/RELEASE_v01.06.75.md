# Taption 01.06.75 (707)

- Release app version: `01.06.75`
- Document version: `01.06.75-ios`
- App build number: `707`

This candidate carries the protected subtitle-segment interaction contract
forward and stabilizes long-press reorder, pencil edit entry, overwrite cancel,
and live selected-diamond presentation.

## Exclusive long-press reorder presentation

- Every real subtitle can enter reorder by long press regardless of its prior
  selection or highlight state.
- Activation publishes a retained `.segmentReorder` presentation immediately:
  black fill, white outline and white text while the finger remains down.
- Reorder moves the retained subtitle node itself. The canonical source body,
  SwiftUI offset copy, source ghost, boundary arrows and diamonds do not draw a
  second copy during the gesture.
- Release commits the resolved order once. Cancel restores the exact canonical
  frame range and normal presentation inline.

## Pencil entry and text integrity

- The transport button uses one press lifecycle, removing the competing
  zero-distance diagnostic recognizer that could prevent the pencil action.
- Edit entry resolves a concrete target before changing zoom, playback or
  keyboard state and rolls temporary state back on failure.
- A remounting non-edit row cannot flush stale or empty draft text into the
  subtitle model. A zero-size retained host leaves the SwiftUI text fallback
  visible until projection geometry is ready.

## Overwrite cancel and live selection chrome

- Overwrite Cancel reads the newest post-cache canonical snapshot and publishes
  explicit affected ranges synchronously instead of waiting for a later input.
- Playhead-driven active-subtitle transactions update highlight and both active
  diamonds in the same retained callback.
- Active diamond chrome remains above moving subtitle nodes and overwrite
  guides through the protected visual-contract z-order.

## Diagnostics and performance contract

- Long-press begin, update, finish and cancel retain the input route,
  correlation ID, source/target frames and mounted-consumer application result.
- User-visible state must publish before the input callback returns within the
  `4.167 ms` 240-Hz work budget. Document, undo and save state still commit once
  on release.

## Required gates

- Pass version and documentation validation.
- Execute the 707 release checkpoint with nonzero execution.
- Pass `SubtitleFrameTrackGestureManagerTests`,
  `TimelineSegmentSurfaceHostTests`,
  `SubtitleCommittedPresentationCoordinatorTests` and
  `EditorInputCallbackVisibilityContractTests`.
- Prove immediate black/white reorder activation, exactly one moved body, no
  source ghost, exact cancel restore, safe pencil failure, inline selected
  diamonds and overwrite-cancel canonical restore.
- Pass a serialized signed iOS Release build and strict code-sign verification
  from the committed 707 candidate.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.75 (707)` on the connected iPad.
- Treat installation and readback separately from representative-project
  physical observation of reorder, pencil entry, overwrite cancel, boundary
  publication and diamond synchronization.

## Evidence status

- The implementation and focused regression tests are present in the current
  worktree. The latest arm64 run executed 89 tests: 87 passed and two outdated
  source-contract expectations failed. Both expectations were corrected after
  that run; the owner explicitly skipped the final simulator rerun, so the 707
  test gate remains unproved rather than PASS or product FAIL.
- All behavior tests in that run passed, including immediate exclusive reorder,
  no source ghost, canonical cancel restore and inline selected diamonds. The
  240-sample retained-apply proxy measured p95 `0.052 ms` and maximum
  `0.140 ms`, below the `4.167 ms` input-work budget. Physical presentation is
  still a separate gate.
- Static version validation passes for `01.06.75 (707)`, documentation
  validation passes for 39 repository Markdown files and `git diff --check`
  passes. Signed candidate build, committed-SHA equality, connected-iPad
  installation/readback and representative-project physical observation remain
  pending at candidate creation time.
