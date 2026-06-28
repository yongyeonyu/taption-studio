# Whisper C09 Post-v1 Correction Checkpoint

Date: 2026-06-27

## Scope

- Closed the remaining `Post-v1 correction` item from `docs/speech_stt/Whisper_STT.md`.
- The first correction surface is a beta-only manual SRT AI review round trip.
- Direct ChatGPT/OpenAI, Gemini, Claude, Apple on-device AI, Gemma/local LLM,
  website checks, desktop correction memory sync, structured API mode, and
  ChatGPT Apps/MCP connector mode remain hidden/deferred.

## Implementation

- Added `AIReviewIntegrationPolicy` with beta-only manual round trip and hidden
  external/cloud/provider surfaces.
- Added `AIReviewBundleBuilder` for subtitle-only review bundles:
  - `subtitles.srt`
  - `segments.json`
  - `instructions.md`
- Added checksum-based import validation for reviewed SRT text-only updates.
- Reviewed imports preserve original segment ids, timing, speaker metadata, and
  source row ownership.
- Reviewed imports reject:
  - stale project/checksum mismatch
  - subtitle count mismatch
  - unauthorized timecode changes
  - invalid timecode order
  - empty reviewed text
- Added hidden/beta `ContentViewModel` entrypoints for producing and validating
  manual AI review bundles from the current subtitle timeline.

## Evidence

- `docs/validation_evidence/whisper_post_v1_correction_proof.json`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SRTExportTests -only-testing:TaptionTests/ContentViewModelTests/manualAIReviewBundleUsesCurrentSubtitlesAndValidatesTextOnlyImport -quiet`
- `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -quiet`
- `python3 -m json.tool docs/validation_evidence/whisper_post_v1_correction_proof.json >/dev/null`
- `git diff --check`
- `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

## Next Whisper Item

No active ordered item remains in `docs/speech_stt/Whisper_STT.md`. Future correction work
requires a separate owner-approved opt-in privacy, cost, provider-key, rollback,
and UI review path.
