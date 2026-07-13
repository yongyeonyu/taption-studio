# Selective STT2 Turbo execution evidence

Date: `2026-07-13`

## Implemented contract

- STT1 remains the progressive visible and final authority. The mobile editor
  never exposes separate STT1/STT2 subtitle tracks.
- Runtime residency is sequential: STT2 prewarm is deferred until STT1 has
  completed, the STT1 Core ML cache is released before Turbo loads, and the
  Turbo cache is released after the postpass so both models do not remain
  resident.
- The internal/TestFlight Auto Caption menu can download or delete the
  dedicated `openai_whisper-large-v3-v20240930_turbo_632MB` model and enable
  `Use STT2` without hidden Admin Mode.
- The default STT2 lane rechecks only STT1 low-confidence rows, uncovered VAD
  speech and speech-backed long gaps. It collapses overlapping ranges and caps
  one pass at 8 ranges / 45 seconds of audio.
- Selective assembly replaces text only when confidence improves by at least
  `0.02`; the STT1 row identity and timing stay unchanged. Missing-speech rows
  may be inserted, and one final assembled snapshot is published after the
  postpass.
- `Full STT2 Comparison` is an explicit internal high-quality option. It is
  evidence-only, matching the desktop authority rule, so it does not publish a
  second mobile track or overwrite the final STT1 authority.
- Public App Store builds remain fail-closed. iPhone is selective-only even when full
  comparison is requested. Full iPad comparison requires high tier, at least
  7 GB physical memory, nominal thermal state, external power, no Low Power
  Mode and no warning/critical memory pressure.

## Desktop parity source

- Read-only reference repository:
  `/Users/u_mo_c/Downloads/ai_subtitle_studio`
- Ported selective policy values: confidence `0.64`, padding `0.45s`, missing
  speech minimum `0.55s`, replacement improvement `0.02`, maximum 8 ranges and
  maximum 45 seconds.
- Taption continues to apply the vendored LoRA/Deep packaging policy after
  recognition; exact cut-aligned edges stay immutable.

## Local proof

- Selective policy `4/4` plus model catalog and Auto Caption state/log adjacency
  `5/5`: combined `9/9 PASS`, failures `0`, skipped `0`.
  Log: `ios/Reports/Logs/stt2-selective-final-tests.log`.
  Result bundle:
  `/Users/u_mo_c/Library/Developer/Xcode/DerivedData/taption-eqnrshdxlcillvbnfybcyxodkgzi/Logs/Test/Test-Taption-2026.07.13_16-33-10-+0900.xcresult`.
- Generic iOS build: PASS.
  Log: `ios/Reports/Logs/stt2-selective-generic-build.log`.
- TestFlight visibility regression on the iPhone 16 simulator: `6/6 PASS`,
  failures `0`, skipped `0`. It proves the internal channel remains available
  after startup clears Admin Mode, while the public release stays hidden and
  rejects STT2 actions.
  Log: `ios/Reports/Logs/stt2-testflight-visibility-iphone-tests.log`.
- Post-fix generic iOS build: PASS.
  Log: `ios/Reports/Logs/stt2-testflight-visibility-generic-build.log`.
- The `01.02.20 (252)` iPhone screenshot disproved the first TestFlight
  visibility assumption: checking for an already materialized sandbox receipt
  file can be false on launch even for the TestFlight binary. Current source
  first recognizes the bundle receipt URL name without requiring the file and
  then resolves verified `StoreKit.AppTransaction.environment == .sandbox`
  asynchronously. Production transactions and public Release actions remain
  fail-closed.
- Receipt/channel plus async verified-transaction and Auto Caption visibility
  focused iPhone simulator tests: PASS.
  Log: `ios/Reports/Logs/stt2-testflight-storekit-fallback-iphone-tests.log`.

## Open physical proof

- Download/prepare the real 632 MB Turbo bundle on the current iPhone and a
  high-tier iPad.
- On one clip containing a known STT1 omission, capture selected ranges,
  latency, replacement/insertion counts and the single final mobile track.
- Confirm iPhone never runs full comparison and an eligible charging iPad can
  run it without thermal or memory-pressure failure.
- TestFlight visibility is enabled by the internal distribution channel and no
  longer depends on Admin Mode. Public App Store enablement remains a separate
  release decision.
