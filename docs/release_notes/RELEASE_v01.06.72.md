# Taption 01.06.72 (704)

- Release app version: `01.06.72`
- Document version: `01.06.72-ios`
- App build number: `704`

This candidate carries the 703 immediate subtitle-boundary presentation fix
forward and adds the live selected-diamond publication fix. Boundary, segment
move and selection move packets now carry the active subtitle ID so the
retained timeline surface can turn both diamonds red before SwiftUI selection
reconciliation catches up.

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
- Execute the 704 release checkpoint with nonzero execution.
- Pass retained-surface selected-diamond live override, stale-clock,
  equal-revision reconciliation, low-zoom, source-projection, boundary
  transaction and callback-visibility regressions.
- Pass a serialized signed iOS Release build and strict code-sign verification
  from the committed 704 candidate.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.72 (704)` on the connected iPad.
- Treat installation and readback separately from representative-project
  physical observation of finger-up boundary publication and the remaining
  edit-mode, overwrite, keyboard, split, chapter, shuttle and diamond gates.

## Evidence status

- The 704 source and test targets compile through `xcodebuild
  build-for-testing` with 0 errors and 0 warnings. Evidence:
  `ios/Reports/20260801-diamond-live-selected-build-for-testing.xcresult`.
- Focused 704 test execution was attempted with the Taption scheme, with
  `TaptionUITests` skipped, and with `test-without-building`; all attempts
  reached Xcode's simulator install/launch worker and then stalled before any
  named test executed. Treat this as an unproved execution surface, not a
  product PASS/FAIL. Evidence directories:
  `ios/Reports/20260801-diamond-live-selected-2.xcresult`,
  `ios/Reports/20260801-diamond-live-selected-unit-only.xcresult`, and
  `ios/Reports/20260801-diamond-live-selected-test-without-building.xcresult`.
- The connected-iPad build-701 recording and current-session app log show the
  model and retained surface accepting end frame `100558` on release, followed
  by the old visible boundary until the next timeline action. They remain
  pre-fix physical failure evidence, not a 704 verdict.
- The focused 703 UX/timeline regression run executes 211 tests with 211
  passed, 0 failed and 0 skipped. Evidence:
  `/Users/u_mo_c/Library/Developer/Xcode/DerivedData/taption-eqnrshdxlcillvbnfybcyxodkgzi/Logs/Test/Test-Taption-2026.08.01_16-42-48-+0900.xcresult`.
- The prior 702 release checkpoint plus retained-surface, source-projection,
  boundary-transaction and callback-visibility regression executes 43 tests
  in seven suites with 43 passed, 0 failed and 0 skipped. Evidence:
  `ios/Reports/20260801-702-boundary-commit-regression.xcresult`.
- Static version and documentation validation, signed build, commit/push
  equality, connected-iPad installation/readback and post-install
  representative-project behavior remain separate gates for 704.
