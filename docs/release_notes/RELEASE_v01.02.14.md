# RELEASE v01.02.14

Release app version: `01.02.14`
Document version: `01.02.14-ios`
App build number: `246`

## Changes

- Applies the sanitized AI Subtitle Studio caption-packaging profile to Auto
  Caption: learned split/merge limits, natural punctuation breaks and removal
  of every ASCII period from recognized text.
- Limits the iPhone subtitle-editor row surface to three visible text lines.
- Presents the merge/overwrite/delete action popup when a subtitle boundary
  drag covers another subtitle; overwrite is no longer applied automatically.
- Reconciles cut-boundary caption timing by merging compatible short captions
  before edge snapping, preventing independently snapped rows from overlapping.
- Keeps the global-canvas overview focused on the same progressively resolved
  clip boundary as the timeline/editor surfaces.
- Keeps progressive clip publication immediate while batching composition
  rebuild and undo registration once per completed analysis scan.
- Avoids copying the full subtitle array into every boundary-drag proposal;
  sorted frame ranges and existing visible-window render caches remain the
  editing hot path.

## Validation

- Generic iOS build: PASS
  (`ios/Reports/Logs/cut-snap-popup-visible-edit-generic-build-246-final.log`).
- Connected-iPad focused behavior tests: `13/13 PASS` after correcting one
  fixed-ID test assumption; the first run's host-source-file test was excluded
  because a physical iPad cannot read the Mac checkout
  (`ios/Reports/TestResults/cut-snap-popup-visible-edit-device-246.xcresult`,
  `ios/Reports/TestResults/cut-snap-device-rerun-246.xcresult`).
- Popup source guard: `1/1 PASS` in the simulator-only host-source lane
  (`ios/Reports/TestResults/boundary-overwrite-popup-source-simulator-246.xcresult`).
- Short-caption merge and long-caption edge-revert reconciliation: `2/2 PASS`
  in the simulator supplement after the connected-iPad run; the installed iPad
  was not reinstalled at the same version
  (`ios/Reports/TestResults/cut-snap-reconciliation-simulator-246.xcresult`).
- Connected iPad install/launch: PASS; installed metadata reports
  `01.02.14 (246)` (`ios/Reports/Logs/device-build-246.log`,
  `ios/Reports/Logs/device-install.log`, `ios/Reports/Logs/device-launch.log`).
- Runtime launch log confirms `version=01.02.14`, `build=246`
  (`ios/Reports/BetaDeviceTest/boundary-overwrite-popup-246/latest.jsonl`).

## Open proof boundary

- A real boundary-crossing finger drag and a full large-project clip-analysis
  rerun are still required for visual popup/global-canvas/performance proof.
  Build, install and focused tests do not substitute for those observations.
