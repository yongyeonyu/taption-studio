# Whisper C04 Backend Alternatives Micro-Spike Checkpoint

Date: 2026-06-27

## Result

- Added a backend micro-spike report catalog covering:
  `WhisperKit`, `Apple SpeechAnalyzer`, `Apple SFSpeechRecognizer On-Device`,
  `whisper.cpp`, `sherpa-onnx`, `sherpa-ncnn`, `Vosk`, `Speech Swift`, and
  `Picovoice`.
- The report records source reference, license status, OS/device blocker,
  offline/network behavior, Korean/English proof status, model size/storage
  blocker, timestamp support, recognition mode, acceleration path, real-device
  proof status, subtitle packaging compatibility, and release eligibility.
- Only `WhisperKit` remains release-candidate eligible in the current build.
- Unproved alternatives are explicitly blocked until they have same-clip
  real-device proof and integration/license/privacy gates.

## Same-Clip Baseline

- Clip: `/tmp/taption-heydealer-first180s.mp4`
- Baseline proof run:
  `20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof`
- Proof log:
  `ios/Reports/WhisperProgressiveProof/20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof/whisper-progressive-proof-20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof.jsonl`
- Strategy: `adaptive_window`
- Planned window count: `1`
- Snapshot count: `1`
- Subtitle count: `65`
- Elapsed: `24.442721962928772`
- First stable latency: `24.018848416686524`

## Backend Readiness

- `whisperkit`: `current_primary_proof_passed`
- `apple_speech_analyzer`: `requires_os_device_spike`
- `apple_sfspeech_on_device`: `requires_on_device_locale_proof`
- `whisper_cpp`: `requires_native_integration`
- `sherpa_onnx`: `requires_package_integration`
- `sherpa_ncnn`: `requires_package_integration`
- `vosk`: `requires_package_integration`
- `speech_swift`: `requires_package_integration`
- `picovoice`: `requires_commercial_approval`

## Validation

- Passed:
  `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -quiet`
- Passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Passed:
  `git diff --check`
- Evidence:
  `docs/validation_evidence/whisper_backend_spike_proof.json`

## Review Disposition

- Jammini/한결 handoff:
  `docs/agent_communication/sentinel/handoffs/review_whisper_c04_backend_alternatives_20260627.md`
- Dex disposition: modified adopt.
- Adopted now: same-clip backend proof fields, release/App Review/privacy blocker recording, no promotion of unproved alternatives.
- Deferred: Apple SpeechAnalyzer iOS 26 native API spike, memory peak logging, actual third-party package integration.
