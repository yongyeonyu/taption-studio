# Whisper STT Reference

This compact reference keeps only current Recognition/STT truth. Historical
plans are available through Git history when explicitly needed.

## Live Queue

- Do not add action items here.
- All remaining Recognition / Whisper / STT / STT2 / VAD / backend benchmark
  work lives in `docs/planning_queue/ACTION_ITEMS.md`.

## Current Product Direction

- User-facing menu name: `Auto Caption` / `자동자막`.
- Public v1: paid-upfront app, no ads, on-device Recognition included.
- Default runtime path: one WhisperKit progressive model.
- STT2 is a fixed candidate path controlled by `Use STT2` on/off until proved.
- VAD should appear on/active for automatic Recognition; runtime fields must say
  `not_run` until a real secondary runtime executes.

## Current Proof Pointer

Use the current source revision and the matching run under `ios/Reports/`.
Historical named runs are available through Git history only.

## Required Tokens For Existing Audits

- `stt_menu_actions`
- `whisper_model_action`
- `whisper_disk_cleanup_verified`
- `stt_menu_generated_subtitle_cyan`

## Next Work

Use `ACTION_ITEMS.md` for the precise execution plan:

1. Recognition release quality gate.
2. VAD-on / fixed STT2 candidate proof.
3. Model lifecycle hardening.
4. Backend alternatives benchmark.
