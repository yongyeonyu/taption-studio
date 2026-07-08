# NLE C91 Boundary Recompute Summary Checkpoint - 2026-06-28

## Scope

- Add one per-drag `nle_boundary_recomputation_summary` automation record for
  subtitle boundary drag/recompute paths.
- Keep hot-path logging bounded: no per-move file flush is added by this slice.
- Cover both production timeline gesture preview recomputation and
  `ContentViewModel` direct editor workflow recomputation used by beta-device
  proof.

## Implementation

- `SubtitleFrameTrackGestureManager` opens a summary at boundary-drag begin,
  accumulates update/frame-range/base-field/preview scheduling counts, and emits
  once on finish, cancel, clear, or merge proposal request.
- `ContentViewModel+SubtitleDrag` reuses the same summary type for direct
  begin/adjust/finish/cancel boundary paths and records `adjusted_rows_*`
  timings so beta `editor_workflow` proof can validate the path.
- `analyze_device_timeline_log.py` now accepts
  `--require-boundary-recomputation-summary-evidence` and
  `--max-boundary-recomputation-ms`.

## Proof

- Python analyzer tests:
  `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
  passed with `35` tests.
- Focused Swift boundary tests:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleBoundarySnappingTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/SubtitleTimelineRowsTests -only-testing:TaptionTests/SubtitleTimelineRowsSingleEdgeTests -quiet`
  passed.
- Connected iPad editor workflow proof:
  `ios/Reports/BetaDeviceTest/20260628T-c91-boundary-recomputation-editor/`
  passed with beta analyzer `failures=[]`, `assertion_failure_count=0`,
  `workflow_failure_count=0`, and visual snapshots `3`.
- NLE timeline analyzer on the same iPad report passed with `failures=[]`,
  `nle_boundary_recomputation_summary_record_count=1`,
  `boundary_adjustment_update_total=1`, `boundary_adjusted_rows_total=1`,
  `boundary_recomputation_max_ms=0.08570833597332239`, display `120.0`,
  source/observer `30.0`, and `swiftui_publish_event_count=0`.

## Follow-Up

- This checkpoint proves the summary/gate path. It does not close the remaining
  dense-boundary playback CPU p95 optimization item.
- Next NLE slice should target touch/drag publisher coalescing or another
  measured hot-path owner, using this summary as the proof gate.
