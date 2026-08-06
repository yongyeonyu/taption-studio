# Taption 00.00.39 (40)

- Release app version: `00.00.39`
- Document version: `00.00.39-ios`
- App build number: `40`
- Engine contract: `01.06.00`

This candidate combines the owner's subtitle playback, edit-mode, speaker-style
and diagnostics batch. Source FPS, frame boundaries, subtitle timing, project
data and export timing remain unchanged.

## Fixed

- Normal-mode playback now follows subtitle boundaries through the retained
  UIKit transcript. The virtualized SwiftUI list stays still during playback
  and receives one final centered handoff at pause or stop, removing the
  measured boundary-follow hitch.
- Normal and edit frame plans remain cached in memory. Pencil entry publishes
  the logical editing session and claims the software keyboard in the same
  input callback, before SwiftUI reconciles the cached edit frame; returning to
  normal mode reuses its retained frame plan.
- A software-keyboard Hide press after a completed subtitle-boundary drag now
  retires the drag's short focus-preservation shields before classifying the
  authoritative responder, so the hidden retention field cannot immediately
  raise the keyboard again.
- Subtitle Style content scrolls inside the keyboard-constrained viewport.
  Speaker recognition and voice learning remain only in the merged Auto
  Caption menu; Subtitle Style now owns presentation controls, with Speaker
  before Export and an SRT speaker-color-tag option beside icon alignment.
  The SRT option participates in the popup's shared save/cancel transaction.
- Speaker badges center the visible artwork rather than transparent PNG
  padding. Sixteen detailed pixel avatars were added through one bounded sprite
  sheet, expanding every avatar category while retaining existing tokens.
- Automatic speaker presentation slots follow first appearance within the
  current video: the first encountered voice is S1, the next is S2, and so on.
  Learned voice identity remains available for profile maintenance and
  diagnostics without reordering the visible slots.

## Diagnostics

- `waveform_presented_frame` now records the actual pixel owner, retained-page
  geometry and raster generation, live geometry, final affine transform and
  anchor, canonical and presented frame spans, Metal draw plan, and both
  independent refill trackers. State transitions emit immediately; active
  gestures sample at 5 Hz and stop after 480 records per process.
- Non-finite diagnostic doubles encode as the established unavailable sentinel
  so one invalid geometry value cannot block later log records.

## Known issues

- The owner's physical-iPad waveform defect after zoom is not declared fixed by
  this candidate. The new bounded telemetry is the deliverable needed to
  reconstruct the next reproduction from one device log.
- Edit-mode diamond-handle parity remains open; normal-mode behavior was
  previously accepted, but edit mode still requires a separate physical pass.

## Evidence status

- Code-review focused simulator run:
  `ios/Reports/2026-08-06-code-review-focused.xcresult` executed 193 tests in
  eight selected suites, all passed with zero skipped.
- Final selected simulator regression:
  `ios/Reports/2026-08-06-release-00.00.39-regression.xcresult` executed 450
  tests across the combined feature, review-fix and release-checkpoint suites;
  all passed with zero failed, skipped or expected failures.
- Version and localization validation passed. Signed device build,
  installation and bundle readback remain separate post-commit evidence.
- Simulator tests do not prove physical waveform pixels, keyboard animation
  ordering or touch behavior. Those interaction results remain unproved until
  observed on the installed iPad with representative media.
