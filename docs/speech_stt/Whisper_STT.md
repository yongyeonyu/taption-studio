# Whisper STT Reference

This compact reference keeps only current Recognition/STT truth. Historical
plans are available through Git history when explicitly needed.

## Live Queue

- Do not add action items here.
- All remaining Recognition / Whisper / STT / STT2 / VAD / backend benchmark
  work lives in `docs/planning_queue/ACTION_ITEMS.md`.

## Current Product Direction

- User-facing menu name: `Auto Caption` (`kor` = `자동 자막`, `LanguageCatalog.json`
  `sttMenuBottomTitle`).
- Public v1: paid-upfront app, no ads, on-device Recognition included.
- Default runtime path: one WhisperKit progressive model
  (`WhisperKitRecognitionRuntime`, `argmax-oss-swift` package).
- STT2 stays a candidate path until proved. Owner 2026-07-29: the STT popup has no
  `Use STT2` switch — picking a second model in the unified model list is what
  enables STT2, and only `Full STT2 Comparison` remains as a toggle
  (`SharedEditorBottomMenuViews.swift`). The separate `Use STT2` toggle still exists
  in the timeline panel menu (`VideoTimelinePanels.swift`); keep the two surfaces in
  mind when reading logs.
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

`ACTION_ITEMS.md` currently carries no open Recognition/STT/VAD implementation item.
The only related open owner work there is approval of the build 651
codec/Whisper/VAD notice packet. Add new Recognition work to `ACTION_ITEMS.md`, not
here.
