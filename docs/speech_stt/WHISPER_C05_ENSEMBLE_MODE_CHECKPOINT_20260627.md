# Whisper C05 Ensemble Mode Checkpoint

Date: `2026-06-27`

## Result

Passed. C05 adds the safe high-tier ensemble foundation without enabling unproved
Medium/Large or concurrent dual-model runtime behavior.

## What Changed

- Added ensemble quality modes: `fast`, `balanced`, `high_quality`, and
  `desktop_like_internal`.
- Added STT lanes and compact statuses for `STT1`, `STT2`, and `VAD`.
- Added `WhisperRecognitionEnsemblePlanner` gates for:
  - internal/beta availability
  - `DeviceResourceManager` high-tier profile
  - Low Power Mode
  - serious/critical thermal state
  - battery at or below 30 percent
  - memory floor
  - benchmark proof
  - current model gate
- Kept Medium/Large blocked until their model proof/manifest work lands.
- Added local project artifact writer for:
  - `Recognition/STT1.srt`
  - `Recognition/STT2.srt`
  - `Recognition/VAD.json`
  - `Recognition/final_assembled.srt`
  - `Recognition/ensemble_manifest.json`
- Extended the subtitle-side Whisper menu state with compact lane indicators.

## User-Facing Menu

The Whisper menu is attached to the subtitle track top-right overlay. It now has
state support for the requested model selection, model download, model delete,
recognition start, recognition stop, and compact in-progress STT1/STT2/VAD
status.

## Validation

- `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu -quiet`
- `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `python3 -m json.tool docs/validation_evidence/whisper_ensemble_mode_proof.json`
- `git diff --check`

## Evidence

- Structured evidence:
  `docs/validation_evidence/whisper_ensemble_mode_proof.json`
- Jammini QA slice:
  `docs/agent_communication/sentinel/handoffs/review_whisper_c05_high_tier_ensemble_20260627.md`
- Dex disposition:
  modified adopted. The gate fields and artifact proof were adopted; actual
  dual-model runtime execution, VAD/STT timestamp sync correction, and
  real-device peak-memory logging remain deferred.

## Next Whisper Item

`docs/speech_stt/Whisper_STT.md` now continues with `Model expansion`.
