# P1 / P2 device-proof checklist (cycle 1 perf overhaul)

Owner/Dex runs this on a **connected iPad** (device proof beats simulator).
Local unit/harness gates are separate and already green; this file only lists
what still needs a real device to confirm. Flags are launch-frozen, so each
flag state is a **separate app launch** (no in-process toggle).

## Preconditions

- [ ] Real iPad connected and selected as the run destination (not simulator).
- [ ] Release/optimized build (perf numbers from Debug are not authoritative).
- [ ] Same media project + same gesture script used across every run so
      before/after numbers are comparable.
- [ ] Capture the automation log (`swiftui_playback_publish_budget` +
      `interaction_frame_budget` events) for each run.

## P1 — concrete widget host → stable identity → child body skip

Flag: `AISS_EDITOR_WIDGET_HOST_CONCRETE_KIND=1` (default off).

- [ ] **Baseline (flag OFF)** launch: run the gesture script; record CPU p95
      (and mean) over steady playback + scrubbing.
- [ ] **Fixed (flag ON)** launch: same script; record CPU p95.
- [ ] **Win check:** flag-on CPU p95 is lower than flag-off by a margin that
      clears run-to-run noise (run each ≥3×, compare medians — a single pair
      is not proof).
- [ ] Child body-eval reduction confirmed at the view layer via the structural
      `EditorWidgetHostConcreteKindTests` (already green) — P1's mechanism proof
      lives there, NOT in the model-publish harness (see note below).
- [ ] No visual/behavior regression flag-on: playhead tracking, active-subtitle
      highlight, selection all unchanged.

## P2 — SubtitleFrameTrackView cache pre-gate

- [ ] **Parity:** flag-on vs flag-off rendered subtitle frames are visually
      identical across the representative set (incl. CJK + large fallback
      cases that previously failed retained-tile parity).
- [ ] **CPU/frame-time:** p95 frame time and dropped-frame count are no worse
      flag-on; ideally improved on low-end device.
- [ ] Cache invalidation correctness: editing a subtitle mid-playback updates
      its frame (no stale cached surface).

## Notes / guardrails for whoever reads the numbers

- The **model-publish fan-out harness** (`PlaybackPublishBudgetProofTests`,
  branch `kpd/perf-proof-harness`) counts `ContentViewModel.objectWillChange`
  (model publishes), **not** child body reevaluations. P1 does not reduce model
  publishes — do **not** run that harness flag-on and read boundary=1 as
  "P1 ineffective". It is a publish-frequency regression gate, not a P1 proof.
- Analyzer gate `analyze_nle_perceived_delay.py` is opt-in on thresholds — a
  green run without `--max-*` flags only proves events exist, not that latency
  is bounded. Pass the thresholds when using it as a CPU/latency gate.
- Retained-tile approach is CLOSED (negative on device: flag-on CPU p95 worse,
  CJK/large parity fail). Do not reopen without new evidence.
