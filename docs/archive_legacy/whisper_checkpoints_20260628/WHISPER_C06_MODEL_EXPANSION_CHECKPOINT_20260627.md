# Whisper C06 Model Expansion Checkpoint

Date: `2026-06-27`

## Result

Passed. C06 adds the model expansion proof contract without prematurely enabling
unproved Medium/Large runtime recognition.

## What Changed

- Added `WhisperRecognitionSmallPipelineProof`.
- Added Taption-controlled model manifest entries with:
  - `sha256-directory-v1`
  - `downloadsExecutableCode == false`
  - expected checksum and byte count
  - archive filename and download path
- Added model download proof fields:
  - actual checksum and byte count
  - retry count
  - download duration
  - resolved local sandbox path
- Added `WhisperRecognitionModelExpansionGate`.
- Medium is download-enabled only when manifest, checksum, and download proof
  all pass.
- Large becomes expansion-eligible only after accepted Small pipeline proof, but
  actual Large download/runtime remains deferred.
- The subtitle-side Whisper menu still blocks unproved Medium/Large actions and
  now reports manifest/checksum or Small proof requirements in English.

## Validation

- `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -quiet`
- `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `python3 -m json.tool docs/validation_evidence/whisper_model_expansion_proof.json`
- `git diff --check`

## Evidence

- Structured evidence:
  `docs/validation_evidence/whisper_model_expansion_proof.json`
- Jammini QA slice:
  `docs/agent_communication/sentinel/handoffs/review_whisper_c06_model_expansion_20260627.md`
- Dex disposition:
  modified adopted. The proof fields were adopted; dynamic manifest CDN,
  offline recovery, actual Medium/Large acceleration proof, and CPU fallback
  hard-failure assertions remain deferred.

## Next Whisper Item

`docs/speech_stt/Whisper_STT.md` now continues with `Speaker recognition`.
