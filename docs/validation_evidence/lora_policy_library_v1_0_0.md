# LoRA Policy library 1.0.0 — source/build evidence

Date: `2026-07-13`

## Identity

- library: `TaptionSubtitlePolicy` `1.0.0`
- policy schema: `aiss_taption.subtitle_learning_policy.v1`
- profile: `korean_lora_deep_v1`
- AI Subtitle Studio source:
  `core/subtitle_policy/profiles/korean_lora_deep_v1.json`
- source SHA-256:
  interim synchronized snapshot
  `d7f8c5d7732d91c60fb221d5ddfbf2c58736136c40b5789a66000165bedb77a0`;
  final release hash pending the full-video + all independent 3-minute-window
  benchmark
- learning batch: `ready=false`; update alert and release eligibility closed
- shipping dependency: repository-local Swift Package only; no AI Subtitle
  Studio absolute path or runtime JSON dependency

## Shared behavior

- compact target `16...20`, learned target `18`, hard maximum `26`
- hard duration `3.2s`, minimum `0.3s`, maximum `10 CPS`, one display line
- natural-break minimum `9` compact characters and suffixes `, ? ! ~`
- split prefers natural boundaries, then compact-character hard limit
- short merge requires the same job/window scope and speaker, maximum gap
  `0.65s`, terminal suffix guard and hard character/duration limits
- near-contiguous exact profile disables character-only micro-merge; only
  duplicate or duration-fragment cleanup remains eligible
- learned gap bridge extends only the previous end, never pulls the next start,
  never crosses scope/window or an exact cut, and keeps overlap zero
- exact cut is the highest start/end timing priority
- timing order: `cut_exact`, source STT start, source STT end,
  line-break/split, then gap bridge; cut-aligned edges are immutable

## Validation

- Python source snapshot, update-decision, gap bridge and packaging fixture
  tests: PASS (`6` tests).
- generator verification against the common profile and fixtures: PASS.
- Swift Package test: PASS (`1` test).
- `git diff --check`: PASS.
- generic iOS build: PASS,
  `ios/Reports/Logs/lora-policy-library-generic-build-latest.log`.
- selected connected-iPad `build-for-testing`: PASS,
  `ios/Reports/Logs/lora-policy-library-build-for-testing-latest.log`. This compiled
  the Taption parity/profile/Help tests without installing a changed app.

## Open proof

- Swift fixture tests have compiled but have not executed on a device in this
  source checkpoint.
- Help `LoRA Policy v1.0.0` visual confirmation needs the next changed app
  install (`01.02.16 (248)` or later).
- A real Auto Caption run must still prove exact-cut start/end retention,
  previous-end-only bridging, source text/order preservation and overlap zero.
- The final AI Subtitle Studio source hash must be pinned after its full/chunk
  benchmark before this library is release-eligible or installed as changed
  behavior.
