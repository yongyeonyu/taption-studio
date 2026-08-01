# Taption 01.06.69 (701)

- Release app version: `01.06.69`
- Document version: `01.06.69-ios`
- App build number: `701`

This candidate fixes the remaining post-700 subtitle-boundary, segment-move
and edit-entry failures found from the connected-iPad logs and interaction
follow-up.

## Subtitle boundary publication

- A source-backed boundary release suppresses its direct drag projection even
  when a newly exposed silence row exists only in the derived timeline. The
  retained subtitle lane receives one canonical post-cache presentation per
  finger-up instead of two adjacent revisions.
- If canonical source reprojection is value-identical to the direct drag
  result, the deferred canonical presentation is flushed synchronously before
  history, undo and save follow-up work.
- Live text, segment geometry and diamond state continue to update on every
  input frame; document and history state still commit once on release.

## Edit and gesture ownership

- An edit-mode boundary arrow first arms keyboard preservation, then selects
  its own segment synchronously before the first trim or whole-move preview.
  An unhighlighted subtitle can therefore be selected and resized directly by
  its arrow.
- A real subtitle block uses its UIKit recognizer as the sole long-press move
  and pan-arbitration owner. The duplicate SwiftUI long-press and surface-pan
  routes no longer finish, cancel or pan the same physical interaction twice.
  Silence blocks retain their existing SwiftUI gestures.
- The pencil action resolves from the canonical editor session. A detached or
  stale text-input registration can no longer consume the first pencil tap as
  an exit when there is no editing session to exit.
- Software-keyboard hide remains a terminal edit-mode exit condition.

## Preserved 700 behavior

- Split-draft touchpad ownership, localized chapter presentation, the 30%
  longer `x1...x6` shuttle guide and the shared subtitle-handle/diamond zoom
  gate remain unchanged.
- Overwrite confirmation, 100% zoom, marker/memo double tap, video-surface
  playback and drag ownership, and vertically centered footer diagnostics are
  preserved.

## Required gates

- Pass version and documentation validation.
- Execute the 701 release checkpoint with nonzero execution.
- Pass the boundary, edit-scene, keyboard-exit, arrow-visibility, segment-move
  and retained-surface regression suites.
- Pass a serialized signed iOS Release build and strict code-sign verification
  from the committed 701 candidate.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.69 (701)` on the connected iPad.
- Treat installation and readback separately from representative-project
  physical observation of boundary release, unselected-arrow adjustment,
  segment move, pencil entry, keyboard-hide exit and overwrite confirmation.

## Evidence status

- The 701 release checkpoint plus boundary, arrow, segment-move, pencil-entry,
  keyboard-exit and retained-surface regression executes 171 tests in 11
  suites with 171 passed, 0 failed and 0 skipped. Its 240-sample live-surface
  proxy records p95 0.0193 ms and maximum 0.0511 ms against the 4.167 ms input
  budget. Evidence:
  `ios/Reports/20260801-701-editor-release-regression.xcresult`.
- Static version and documentation validation pass for `01.06.69 (701)` and
  the independent engine contract.
- The connected-iPad build-700 log records two committed subtitle revisions
  for one boundary release, providing the pre-fix physical root-cause trace.
  Evidence:
  `ios/Reports/20260801-1243-1244-log-recovery/20260801-130518-ipad-1243-1244-recovery-latest.jsonl`.
- The signed build, commit/push equality, connected-iPad installation/readback
  and post-install physical behavior are separate remaining gates in this
  release cycle.
