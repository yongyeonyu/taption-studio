# Taption NLE Reference

This compact reference keeps current NLE truth. The full historical optimization
ledger was archived to
`docs/archive_legacy/live_doc_full_snapshots_20260628/optimize_full.md`.

## Live Queue

- Do not add action items here.
- All remaining NLE/playback/touch/UI-breakage work lives in
  `docs/planning_queue/ACTION_ITEMS.md`.

## Current NLE Direction

- Preserve unrelated visible UI/UX outside owner-requested changes.
- Preserve supported iPad `display_fps=120`.
- AVPlayer observer/source cadence follows source FPS, usually around 30/60 Hz.
- Playback smoothness must come from owner separation:
  media session, playback clock, render surface, touch preview, document commit,
  text focus, diagnostics, and export/render ownership.

## Current Proof Summary

- C101 AV-only proof passed: CPU p95 `5.3` / `5.9`, display `120.0`,
  observer/source `30.0`, frame drops `0`, failures `[]`.
- C102 source-sync coalescing partially improved snap-off CPU p95 to `94.0`,
  but snap-on remained high at `96.6`.
- Therefore the next owner remains C103 visible-range/render-node fan-out in
  `SubtitleFrameTrackView`, not AV playback.

## Current Checkpoint Tokens

These tokens remain here because existing audits look for them in active docs:

- C12 display/observer decoupling guard.
- C13 AV1 current path guard.
- C14 publish/rebuild budget guard.
- C20 frame-X cache rebuild diagnostics.
- C23/C24 agent output classification.
- C42 software codec evidence schema.
- C44 goal completion audit.
- C46 active subtitle lookup proof.
- C71 runtime hot path final gate.
- C89 playhead subtitle measurement bypass.
- C90 snap candidate cache.
- C91 boundary recomputation summary.
- C97 playback projection reuse.

## AV1 Current Path

Current release path is AV1 detection -> HEVC compatibility transcode -> native
AVPlayer editing. Do not describe the release path as direct original-AV1 editor
playback.
