# Taption 01.06.73 (705)

- Release app version: `01.06.73`
- Document version: `01.06.73-ios`
- App build number: `705`

This candidate carries the 704 live selected-diamond publication fix forward
and adds the subtitle segment-move preview readability fix. Segment-move
previews now stay visually above neighbouring subtitle bodies/chrome and reject
gross coordinate-space jumps, so a relayout-sensitive long-press sample cannot
make the preview stutter to the beginning or end of the whole timeline.

## Immediate selected-diamond presentation

- `SubtitleTimelineLivePresentationPacket` now includes `selectedSegmentID`.
- Boundary drag begin publishes the selected segment chrome immediately, before
  waiting for a SwiftUI context rebuild or the first movement sample.
- Boundary trim, segment move, selection move, cancellation and overwrite
  proposal handoffs preserve the active selected segment in the live packet.
- The retained subtitle surface uses the live selected segment as a temporary
  override for diamond selection and z-order. The override is cleared when the
  normal config selection changes, preventing stale red diamonds.
- Boundary commit paths set the selected subtitle before publishing subtitle
  rows, so the synchronous committed packet carries the post-input selected ID.

## Segment-move preview readability and continuity

- `TimelineSegmentTapRecognizerOverlay` resolves long-press movement from a
  stable window-space delta instead of relayout-sensitive local view deltas.
- Segment-move preview and release target frames are bounded to the span that
  was actually previewed during the current drag. A gross out-of-span sample
  fails closed to the last visible target and logs
  `subtitle_segment_move_target_out_of_preview_span`.
- Retained timeline segment nodes assign `.segmentMove` live previews a higher
  z-position than selected diamonds and idle neighbours.
- SwiftUI fallback block and chrome overlays give the same topmost priority to
  the actively moving preview segment.

## 703 boundary presentation carried forward

- The retained subtitle surface still treats the synchronous post-cache
  committed packet as the canonical subtitle document for the completed input
  callback.
- A render-clock tick updates only frame and viewport transform. Its
  pre-commit scene snapshot cannot reseed subtitle timing and overwrite a
  boundary that was already committed and presented.
- A same-revision SwiftUI reconciliation carrying pre-commit subtitle rows is
  suppressed until SwiftUI presents a document that semantically matches the
  canonical committed packet.
- Low-zoom density-strip ownership remains explicit, so a commit does not
  materialize hidden subtitle blocks and returning to block-visible zoom
  rebuilds canonical geometry immediately.

## Boundary diagnostics

- `subtitle_segment_surface_commit_applied` now records changed segment IDs,
  previous and committed frame ranges, fixed-node counts and the canonical
  geometry verdict.
- `subtitle_segment_surface_stale_snapshot_suppressed` records whether the
  rejected document came from the render clock or SwiftUI reconciliation,
  together with revision, document versions, mismatched IDs and frame ranges.
- `subtitle_segment_surface_commit_reconciled` identifies the first matching
  SwiftUI document after the synchronous commit.
- Boundary release, terminal-preview reconciliation and model-adjustment logs
  carry the shared mutation ID, revision and mounted-consumer application
  result for one end-to-end physical trace.

## Interaction ownership

- Source-backed boundary release still publishes one canonical projection per
  finger-up, including value-identical source reprojection.
- `SubtitleFrameTrackGestureManager` and its Drag/Move/Merge extensions now own
  subtitle gesture state under `UX/Release`.
- `ContentViewModel+SubtitleDrag` now owns boundary and segment-move commits
  under `UX/Release`, while SwiftUI/UIKit render surfaces remain in `UI`.
- Unselected edit-mode arrows, segment move, pencil entry and keyboard-hide
  exit keep their existing ownership and commit semantics.
- Split-draft touchpad, localized chapters, the extended `x1...x6` shuttle
  guide, diamond zoom gating, overwrite confirmation and 100% zoom are
  unchanged.
- Live text, segment geometry and diamonds update on every input frame, while
  document, undo and save state commit once on release.

## Required gates

- Pass version and documentation validation.
- Execute the 705 release checkpoint with nonzero execution.
- Pass segment-move coordinate-jump, segment-move topmost preview,
  long-press stable-delta, retained-surface selected-diamond live override,
  stale-clock, equal-revision reconciliation, low-zoom, source-projection,
  boundary transaction and callback-visibility regressions.
- Pass a serialized signed iOS Release build and strict code-sign verification
  from the committed 705 candidate.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.73 (705)` on the connected iPad.
- Treat installation and readback separately from representative-project
  physical observation of finger-up boundary publication and the remaining
  edit-mode, overwrite, keyboard, split, chapter, shuttle and diamond gates.

## Evidence status

- The 705 source and test targets compile through serialized `xcodebuild
  build-for-testing` with 0 errors:
  `ios/Reports/20260801-705-segment-move-preview-build-for-testing.xcresult`.
  Current warnings are pre-existing actor isolation warnings and remain separate
  from this segment-move change.
- Focused 705 test execution was attempted with the Taption scheme and with
  `test-without-building`; both reached Xcode's simulator test worker and then
  stalled before named-test counts were returned. Treat this as an unproved
  execution surface, not a product PASS/FAIL. Captured logs:
  `/tmp/taption_segment_move_preview_tests.log` and
  `/tmp/taption_segment_move_preview_test_without_building.log`.
- The connected-iPad build-701 recording and current-session app log show the
  model and retained surface accepting end frame `100558` on release, followed
  by the old visible boundary until the next timeline action. They remain
  pre-fix physical failure evidence, not a 705 verdict.
- The focused 703 UX/timeline regression run executes 211 tests with 211
  passed, 0 failed and 0 skipped. Evidence:
  `/Users/u_mo_c/Library/Developer/Xcode/DerivedData/taption-eqnrshdxlcillvbnfybcyxodkgzi/Logs/Test/Test-Taption-2026.08.01_16-42-48-+0900.xcresult`.
- The prior 702 release checkpoint plus retained-surface, source-projection,
  boundary-transaction and callback-visibility regression executes 43 tests
  in seven suites with 43 passed, 0 failed and 0 skipped. Evidence:
  `ios/Reports/20260801-702-boundary-commit-regression.xcresult`.
- Static version and documentation validation, signed build, commit/push
  equality, connected-iPad installation/readback and post-install
  representative-project behavior remain separate gates for 705.
