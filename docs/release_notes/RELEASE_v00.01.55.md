# Taption 00.01.55 (156)

- Release app version: `00.01.55`
- Document version: `00.01.55-ios`
- App build number: `156`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1 1.1.0`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Moves clip-reorder index validation and permutation into the UI-free engine,
  reuses one uniquely owned in-place buffer, and coalesces full-order preview
  publication while keeping the visible thumbnail order synchronous.
- Moves half-open subtitle cue frame scheduling into `TaptionCoreEngine` and
  keeps the app-owned adapter as the only model conversion seam.
- Removes unused duplicate import, avatar, transcript and cut-analysis helpers
  that had no shipping caller.
- Makes long-press subtitle reorder enter the first or last real cue slot when
  the dragged cue crosses that terminal cue's midpoint, including unequal cue
  durations and outer silence.
- Routes a successful subtitle-move release through a dedicated exact-frame
  commit callback so playhead, highlight and editor settle at the canonical
  moved subtitle start.

## Evidence status

- `TaptionCoreEngine` package tests passed `179/179`.
- The final changed-owner simulator suite passed `310/310` in
  `ios/Reports/OP19K4M7Q2-SM7-PH6-final-r12.xcresult`; the zero-execution gate
  confirmed all `310` tests ran. The earlier 240 Hz performance suite passed
  `28/28`, and the release performance gate passed `1/1`.
- Release performance measurements stayed below the `4.167 ms` budget:
  document preview p95 `2.16575 ms` and density preview p95 `0.68658 ms`.
- Subtitle endpoint and release synchronization regression tests passed
  `84/84` in
  `ios/Reports/SM7K2Q9R4L-PH6M9K2Q4R-focused-r2.xcresult`; the zero-execution
  gate confirmed all `84` tests ran.
- The changed-tree broad diagnostic executed `6,794` tests and exposed `31`
  failures. A clean baseline at the pre-change main SHA executed `6,793` tests
  with `36` failures; identifier-set comparison found no changed-tree-only
  failure. These remain separate from the changed-owner passing gates above.
- Signed archive, App Store Connect upload/processing and physical iPad
  interaction remain pending release gates.
