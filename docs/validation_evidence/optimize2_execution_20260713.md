# Optimize2 execution evidence — 2026-07-13

## Source outcome

- Boundary drag now captures one immutable `SubtitleBoundaryDragContext` per
  gesture, including sorted rows, frame ranges and an ID-to-row index. Preview,
  snap, merge, single-gap and release reconciliation reuse that context.
- Snap-candidate cache identity no longer includes the volatile finger frame.
  Expensive drag diagnostic fields are built only when a diagnostic signature
  will actually be emitted.
- Subtitle editor rows, interactive timeline blocks and the global canvas now
  have explicit SwiftUI equality boundaries. Playback ticks remain owned by
  the existing leaf publisher path, while idle scrubbing remains invalidating.
- Playhead subtitle and clip targeting now uses revision-cached interval/ID
  indexes instead of scanning the full subtitle/clip arrays on each live tick.
- AV1 image-generator conversion requests target-size decode and scopes each
  synchronous render/append in an autorelease pool.
- Cut-boundary image callbacks use an autorelease pool and one lock-protected
  reusable 32x18 bitmap context/buffer. Final sample sorting occurs once at
  completion instead of after every callback.
- The follow-up interaction phase keeps one immutable full frame-range context
  for boundary, segment and selection moves, but exposes only changed rows and
  directly affected neighbors to the display-link preview overlay. Release
  still performs one document reconciliation/commit; cancellation discards the
  overlay without changing document state or undo depth.

## AI Subtitle Studio visual grouping parity

Read-only inspection of AI Subtitle Studio identified its relevant behavior as
presentation-only dense aggregation, not semantic subtitle merge:

- `ui/timeline/timeline_segment_style.py` selects ultra-dense detail from
  visible-count and pixels-per-second thresholds.
- `ui/timeline/paint_passes.py` joins nearby visible spans into vector strips.
- `ui/timeline/timeline_global.py` explicitly keeps source text/timing/editor
  semantics outside minimap aggregation.

Taption now applies the same contract to the retained static timeline surface:

- ultra-dense thresholds: `180`, or `72` below `24 px/s`, or `32` below
  `10 px/s`;
- maximum aggregation gap: `4` device pixels;
- active, selected, editing, overlap, drag, merge-preview and other interaction
  critical IDs stay individual;
- aggregation is disabled throughout the triangle-to-maximum editing range;
- subtitle IDs, source order, text, timings, cut edges, hit testing and editor
  bodies remain ungrouped source truth.

## Verification

- `git diff --check`: PASS.
- Generic iOS build: PASS.
  - log: `ios/Reports/Logs/optimize2-generic-build-final.log`
- iPad Air 11-inch (M4), iOS 26.5 simulator focused suites: `156/156 PASS`,
  failures `0`, skipped `0`.
  - result: `Test-Taption-2026.07.13_15-31-58-+0900.xcresult`
  - log: `ios/Reports/Logs/optimize2-focused-tests-final.log`
- The convenience simulator build script reached link but its x86_64 route
  cannot link the arm64-only WebRTC APM XCFramework. The arm64 focused test run
  and generic iOS build are the applicable proof surfaces.
- Follow-up local-preview focused iPhone simulator tests: PASS. They cover a
  100-row localized overlay, partial overlay/source merging, segment and
  selection moves, one-commit semantics and cancellation with zero model/undo
  mutation.
  - logs: `ios/Reports/Logs/stt2-local-preview-focused-tests.log`,
    `ios/Reports/Logs/local-preview-move-adjacent-tests.log`
- Project-open/export/cache-lane local analyzer tests: `45/45 PASS`;
  `ios/Reports/Logs/optimize2-migrated-local-analyzers-tests.log`.
- Post-follow-up generic iOS build: PASS;
  `ios/Reports/Logs/stt2-optimize2-local-preview-generic-build.log`.

## Open physical evidence

- Current-session iPhone/iPad Instruments comparison for drag-tick p50/p95,
  row/block body evaluations and peak RSS.
- Real-finger popup/overwrite behavior and full representative large-project
  Clip Analysis visual/performance proof.
- Device maximum refresh must remain unchanged; no source policy in this batch
  changes the display refresh rate.

## Remaining profile-first axes

Launch/first-caption, document I/O, undo memory, export/burn-in, lifecycle,
Observation/Combine fan-out and precise cache invalidation were moved to the
sole live queue in `docs/planning_queue/ACTION_ITEMS.md`. The standalone
`docs/optimize2.md` was removed after its completed findings and device runbook
were reconciled with this evidence and the queue.
