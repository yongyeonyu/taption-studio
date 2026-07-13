# LoRA Policy library 1.0.0 — source/build evidence

Date: `2026-07-13`

## Identity

- library: `TaptionSubtitlePolicy` `1.0.0`
- policy schema: `aiss_taption.subtitle_learning_policy.v1`
- profile: `korean_lora_deep_v1`
- AI Subtitle Studio source:
  `core/subtitle_policy/profiles/korean_lora_deep_v1.json`
- final source SHA-256:
  `c32ba64257a9dc46c8b46e49c7a4843084872f533aa970eb809dd4e62eb68897`
- learning batch: `ready=true`; library `1.0.0` is release-eligible after the
  full-video plus all independent 3-minute-window benchmark and parity gate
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
  tests: PASS (`6` tests) against the final hash.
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
- Device Help and real Auto Caption proof remain separate OPEN gates even
  though the final source hash and release eligibility are now pinned.
