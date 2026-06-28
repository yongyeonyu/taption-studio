# Whisper C03 Window Strategy Checkpoint

Date: 2026-06-27

## Result

- Added explicit Whisper window strategies:
  `whole_file`, `window_180s`, `window_600s`, and `adaptive_window`.
- `adaptive_window` is the default Recognition strategy.
- On high-tier devices, media at or below the first proof clip limit uses one
  whole-file window because the real iPad proof showed it is faster than the
  previous 7-window path for the 3-minute HeyDealer clip.
- Medium/low tiers keep first-stable windowing and bounded fixed windows.
- Progressive logs now include `window_strategy`, `planned_window_count`, and
  `effective_window_sec`.
- The device proof helper now uses a run-id-specific proof log filename by
  default to avoid stale app-container proof logs.
- Device proof disables the iOS idle timer while the proof task is active to
  avoid CoreML GPU failure from background/auto-lock state.

## Device Proof

- Run id: `20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof`
- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Media: `/tmp/taption-heydealer-first180s.mp4`
- Proof log:
  `ios/Reports/WhisperProgressiveProof/20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof/whisper-progressive-proof-20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof.jsonl`
- Status: `completed`
- Window strategy: `adaptive_window`
- Effective window: `180`
- Planned window count: `1`
- Snapshot count: `1`
- Subtitle count: `65`
- Protected row count: `1`
- First stable latency: `24.018848416686524`
- Recognition first stable latency: `18.758205791702494`
- Elapsed: `24.442721962928772`
- Cleanup check: no `WhisperRecognition*.caf` files remained in the collected proof report.

## Baseline Comparison

- C02 baseline proof:
  `20260627T185800Z-whisper-audio-preprocessing-cleanup-device-proof`
- Baseline snapshot count: `7`
- Baseline elapsed: `47.34395909309387`
- Baseline first stable latency: `31.133811125007924`
- C03 adaptive snapshot count: `1`
- C03 adaptive elapsed: `24.442721962928772`
- C03 adaptive first stable latency: `24.018848416686524`

## Validation

- Passed:
  `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -quiet`
- Passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Passed:
  `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
- Passed:
  `git diff --check`
- Evidence:
  `docs/validation_evidence/whisper_window_strategy_proof.json`

## Review Disposition

- Jammini/서린 handoff:
  `docs/agent_communication/sentinel/handoffs/review_whisper_c03_window_strategy_20260627.md`
- Dex disposition: modified adopt.
- Adopted now: strategy logs, real-device proof requirement, foreground idle-timer guard, stale proof-log filename fix.
- Deferred: memory peak logging and VAD/context-cache adaptive windowing.
