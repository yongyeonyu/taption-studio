# Whisper C02 Audio Preprocessing Checkpoint

Date: 2026-06-27

## Result

- Implemented recognition-only temporary audio preprocessing for Whisper STT.
- Default extraction mode is `denoise_plus_clear_voice`.
- Source media, editor playback audio, and export audio are not modified.
- Raw and processed `WhisperRecognition*.caf` temporary files are removed after each progressive recognition window.

## Audio Policy

- Extraction output remains Whisper-compatible `16_000 Hz` mono CAF.
- Conservative denoise attenuates samples below the RMS-derived threshold.
- Clear Voice applies bounded gain toward `-21 dBFS`.
- Peak ceiling guard clamps processed samples at `-1 dBFS`.
- Runtime logs carry input/output RMS, input/output peak, gain, limiter state, and preprocessing mode.

## Device Proof

- Run id: `20260627T185800Z-whisper-audio-preprocessing-cleanup-device-proof`
- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Media: `/tmp/taption-heydealer-first180s.mp4`
- Proof log:
  `ios/Reports/WhisperProgressiveProof/20260627T185800Z-whisper-audio-preprocessing-cleanup-device-proof/whisper-progressive-proof.jsonl`
- Status: `completed`
- Snapshot count: `7`
- Subtitle count: `59`
- Protected row count: `1`
- Elapsed: `47.34395909309387`
- Completion metrics:
  - mode: `denoise_plus_clear_voice`
  - gain: `-0.9999999999999997 dB`
  - input RMS: `-13.590522749306963 dBFS`
  - output RMS: `-14.591746923904829 dBFS`
  - input peak: `0 dBFS`
  - output peak: `-1.0000002900227403 dBFS`
  - limiter guard: `true`
- Cleanup check: no `WhisperRecognition*.caf` files remained in the collected proof report.

## Validation

- Passed:
  `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -quiet`
- Passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Passed:
  `git diff --check`
- Evidence:
  `docs/validation_evidence/whisper_audio_preprocessing_cleanup_proof.json`

## Review Disposition

- Jammini/서린 handoff:
  `docs/agent_communication/sentinel/handoffs/review_whisper_c02_audio_preprocessing_20260627.md`
- Dex disposition: modified adopt.
- Adopted now: explicit raw/processed CAF cleanup seam.
- Deferred: Accelerate/vDSP vectorization, in-memory PCM feeding, additional silent-media metric guard.
