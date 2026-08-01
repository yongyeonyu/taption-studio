# Taption 01.06.71 (703)

- Release app version: `01.06.71`
- Document version: `01.06.71-ios`
- App build number: `703`

This candidate carries the immediate subtitle-boundary presentation fix and
the segment selection, diamond-handle, move-preview and zoom interaction fixes
forward while moving the gesture and boundary-commit owners into `UX/Release`.

## Immediate boundary presentation

- The retained subtitle surface treats the synchronous post-cache committed
  packet as the canonical subtitle document for the completed input callback.
- A render-clock tick now updates only the frame and viewport transform. Its
  pre-commit scene snapshot can no longer reseed subtitle timing and overwrite
  a boundary that was already committed and presented.
- A same-revision SwiftUI reconciliation carrying the pre-commit subtitle rows
  is suppressed until SwiftUI presents a document that semantically matches
  the canonical committed packet.
- Low-zoom density-strip ownership remains explicit, so a commit does not
  materialize hidden subtitle blocks and returning to block-visible zoom
  rebuilds the canonical geometry immediately.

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

## Interaction ownership refactor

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
- Execute the 703 release checkpoint with nonzero execution.
- Pass retained-surface stale-clock, equal-revision reconciliation, low-zoom,
  source-projection, boundary transaction and callback-visibility regressions.
- Pass a serialized signed iOS Release build and strict code-sign verification
  from the committed 703 candidate.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.71 (703)` on the connected iPad.
- Treat installation and readback separately from representative-project
  physical observation of finger-up boundary publication and the remaining
  edit-mode, overwrite, keyboard, split, chapter, shuttle and diamond gates.

## Evidence status

- The connected-iPad build-701 recording and current-session app log show the
  model and retained surface accepting end frame `100558` on release, followed
  by the old visible boundary until the next timeline action. They remain the
  pre-fix physical failure evidence, not a 703 verdict.
- The focused 703 UX/timeline regression run executes 211 tests with 211
  passed, 0 failed and 0 skipped. Evidence:
  `/Users/u_mo_c/Library/Developer/Xcode/DerivedData/taption-eqnrshdxlcillvbnfybcyxodkgzi/Logs/Test/Test-Taption-2026.08.01_16-42-48-+0900.xcresult`.
- The prior 702 release checkpoint plus retained-surface, source-projection,
  boundary-transaction and callback-visibility regression executes 43 tests
  in seven suites with 43 passed, 0 failed and 0 skipped. Evidence:
  `ios/Reports/20260801-702-boundary-commit-regression.xcresult`.
- Static version and documentation validation pass for `01.06.71 (703)`.
- Signed build, commit/push equality, connected-iPad installation/readback and
  post-install representative-project behavior remain separate gates.
