# Whisper C07 Speaker Mapping Checkpoint

Date: `2026-06-27`

## Result

Passed. C07 adds local speaker id propagation from Recognition draft packets into
the existing Taption speaker presentation system without adding a new
diarization model.

## What Changed

- Added optional `speakerID` to `RecognitionDraftSubtitlePacket`.
- Added optional `speakerID` to `WhisperRecognitionDraftRow`.
- Added `WhisperRecognitionSpeakerIDMapper`.
- Local diarization-style ids such as `speaker_00`, `speaker_01`, and `spk-2`
  map to existing `SpeakerPresentation` slots.
- Finalized Recognition segments now preserve `speaker`, so existing prefix,
  avatar, crop mode, border, and color presentation paths continue to own UI.
- Subtitle packaging preserves speaker id across split rows.

## Validation

- `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/SpeakerDecoratedTextLayoutTests -quiet`
- `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `python3 -m json.tool docs/validation_evidence/whisper_speaker_mapping_proof.json`
- `git diff --check`

## Evidence

- Structured evidence:
  `docs/validation_evidence/whisper_speaker_mapping_proof.json`
- Jammini QA slice:
  `docs/agent_communication/sentinel/handoffs/review_whisper_c07_speaker_recognition_20260627.md`
- Dex disposition:
  modified adopted. Speaker override and fallback risks were accounted for;
  automatic contrast correction, speaker rename popup focus tests, and real
  diarization model integration remain deferred.

## Next Whisper Item

`docs/speech_stt/Whisper_STT.md` now continues with `Release readiness`.
