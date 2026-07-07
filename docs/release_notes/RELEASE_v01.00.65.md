# RELEASE v01.00.65

Release date: 2026-07-08
Phase: IOS_EDITOR_RELEASE_V01_00_65
Base branch: `main`
Immediately previous release: `v01.00.64`
Release app version: `01.00.65`
Document version: `01.00.65-ios`
App build number: `122`

## Summary

v01.00.65 carries the fixed-center (LumaFusion-style) playhead default-on
timeline model plus a full KPD action-item hardening pass into a new internal
build. The headline runtime change is that the playhead is now pinned at the
viewport center by default and the timeline content scrolls under it; the rest
of the release is release-safety hardening (fail-closed gates, a suite crash
fix, isolated Swift seams) and the groundwork for the reactive-body re-eval
performance overhaul. Connected-iPad device proof for the runtime changes
remains a separate gate.

## Changes

### Timeline / playback (user-facing)
- Enables the fixed-center playhead as the product default: playhead pinned at
  viewport center, waveform/subtitle/ruler content translate under it, with the
  `AISS_FIXED_CENTER_PLAYHEAD=0` kill-switch retained until legacy follow paths
  are removed. Ships with updated layout/scrub/spine test contracts.
- Routes two-finger slice gestures by surface and bridges tab timing across
  silence segments; routes the upward subtitle handle to clip split.

### Release safety / test integrity
- Stops the monetization ad-retry unit tests from fatally crashing the whole
  test process: the internal-build sample-fallback tests now fail closed via
  `try #require(requests.count == 2)` instead of an out-of-bounds trap that was
  cascading ~550 unrelated failures and polluting the fixed-center A/B baseline.
- Adds seven fail-closed CI gates / proof analyzers covering the remaining
  action items: release device-family HOLD lock (keeps iPhone deferred),
  NLE undocumented-format gate, Medium-model checksum gate, STT2 regional
  fail-closed catalog, RNNoise release-surface provenance (fail-closed default +
  case-insensitive copy scan), touch-to-photon latency, and a two-scenario
  project-open timing matrix.

### Structure / performance groundwork
- Lands isolated, behavior-preserving Swift seams for keyboard/manual-VAD work:
  a pure keyboard shortcut route classifier (extraction verified byte-identical),
  a keyboard-hide context classifier, a ruler cut-boundary handle policy, and an
  AnyView type-erasure removal on the landscape editing frame host.
- Records the reactive-body re-eval CPU cost audit as the performance-overhaul
  roadmap and adds a fail-closed benchmark gate that compares flag-off vs flag-on
  device runs (cache builds per body eval + per-tick main-hop allocations).

## Validation

- Independent code review of the landed KPD diff: route-classifier extraction
  confirmed behavior-preserving, pure policies clean, two rnnoise-gate findings
  fixed before land.
- Focused tests green: 79 Swift tests across 4 suites (build succeeded) plus
  72 Python gate/analyzer unittests. The three internal-build ad-retry tests
  fail closed (not crash) in the sample-only ad configuration of the generic
  simulator/CI bundle — a pre-existing environment dependency, flagged for the
  monetization owner to inject a live-unit config or gate the tests.
- Not yet validated (device/owner-gated): connected-iPad physical proof of the
  fixed-center runtime, keyboard/manual-VAD seams wired into their views, the
  performance-overhaul hot-path fixes + instrumentation, and archive/signing/
  TestFlight submission.
