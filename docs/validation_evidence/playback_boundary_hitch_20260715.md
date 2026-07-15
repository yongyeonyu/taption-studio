# Playback subtitle-boundary root-invalidation gate — 2026-07-15

## Scope

- KPD content commit `65b6065ab` was cherry-picked onto canonical `main` as
  `10abeb514`.
- The producer change removes the explicit root `objectWillChange.send()` from
  localized playback subtitle-boundary transitions. Active-subtitle visuals
  continue through `PlaybackActiveSubtitleVisualTransactionBus`.
- Dex review found that the initial panel consumer retained the root-selected
  row and root-visible target after the root update was removed. That could
  leave the old and new rows highlighted together and block playback
  auto-scroll. The final integration gives a live bus override ownership of the
  panel selection chrome and scroll target, distinguishes an active bus
  override carrying `nil`, filters transactions by media source and returns
  ownership to root state on pause or media replacement.

## Build and focused gates

- `git diff --check`: PASS.
- Generic iOS Debug: PASS.
  `ios/Reports/Logs/playback-boundary-v286-generic-debug-review.log`
- Generic iOS Release: PASS.
  `ios/Reports/Logs/playback-boundary-v286-generic-release-review.log`
- Connected-iPad focused tests: `23/23 PASS`, failures `0`, skipped `0`.
  `Reports/Logs/playback-boundary-final-device-v286.xcresult`
- The focused slice includes `PlaybackBoundaryRootInvalidationTests`,
  `PlaybackPublishBudgetProofTests` and
  `SubtitleEditorScrollFollowPolicyTests`. It proves leaf-bus delivery with root
  invalidations `0`, paused-path preservation, stale root selection/target
  replacement, the bus-`nil` transition and root re-anchoring.
- Version validation: PASS at `01.02.54 (286)`.
- Connected-iPad build/install/launch: PASS. The final reviewed Debug binary is
  installed on device `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.

## 30-minute / 1,000-subtitle / 300-clip device lane

Final source evidence:

- `ios/Reports/BetaDeviceTest/01.02.54-286-playback-boundary-final-matrix/`
- 35 expected case records / 35 recorded / missing `0`.
- D1 rebuild case IDs: none. STEP1 contract failure IDs: none.
- Maximum refresh capability remained `120Hz`; C2/C3 thermal state remained
  nominal.

| Case | v285 Tier A p95 | v286 Tier A p95 | v285 Tier B p95 | v286 Tier B p95 | dropped v285→v286 | body eval v285→v286 | CPU p95 v285→v286 |
|---|---:|---:|---:|---:|---:|---:|---:|
| C2 sustained playback | 2.97 ms | 3.01 ms | 119.02 ms | 117.14 ms | 1,100→1,099 | 3,476→3,483 | 94.9%→93.6% |
| C3 dense-cue highlight | 2.93 ms | 2.78 ms | 150.09 ms | 152.53 ms | 148→150 | 495→505 | 94.3%→93.6% |

The result is behavior-safe but not a measured frame-health improvement: C2
and C3 dropped intervals and body evaluations are effectively unchanged. Both
remain `OPEN` under the existing Tier-B gate.

The first v286 runtime collection, before the panel-consumer review hardening,
captured 45 localized playing boundary transitions: explicit root active-
subtitle publishes `0`, suppressed publishes `45`, bus publishes `45`, and
edit-mode handoff diagnostics `45/45 status=ok`. The final consumer hardening
does not alter that producer path; its final-source equivalence is covered by
the 23 focused device tests. The final long run's auxiliary automation-log copy
timed out in the iPad file service after the complete 35-case proof log had
already been recovered, so no second runtime aggregation is claimed.

## Evidence boundary

- The C2/C3 automation starts playback with
  `preservingSelectionForEditing: true`. It deliberately exercises immediate
  edit-session selection handoff, so it cannot isolate the normal-playback
  selection-deferred root-suppression benefit. This explains why whole-surface
  body-evaluation counts do not fall in this lane.
- Automated policy tests and handoff diagnostics close highlight target,
  auto-scroll ownership, pause re-anchoring and moved/cleared handoff logic.
- Physical build/install/launch and internal device automation are not
  real-finger visual proof. Continuous list-follow feel, loop feel and emitted-
  light hitch confirmation remain a short owner-observed device check; no such
  manual proof is inferred from these artifacts.
- No TestFlight upload is claimed.
