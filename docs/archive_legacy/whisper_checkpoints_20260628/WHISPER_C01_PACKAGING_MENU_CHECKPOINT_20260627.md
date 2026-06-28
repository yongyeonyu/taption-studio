# Whisper C01 Packaging And Menu Checkpoint - 2026-06-27

## Conclusion

- Completed the first `docs/speech_stt/Whisper_STT.md` implementation item:
  desktop-derived subtitle packaging for length, line breaks, timing, CPS, and
  overlap cleanup.
- Added a subtitle-side Whisper menu with:
  - model selection
  - model download
  - model delete
  - Recognition start
  - Recognition stop
- Small Multilingual is the only enabled runtime model. Medium and Large remain
  visible but gated until their manifest/checksum/download and proof gates are
  closed.

## Code Changes

- `WhisperSubtitlePackagingPolicy` now normalizes text, splits long STT output
  into subtitle-sized chunks, wraps display text to at most two lines, enforces
  minimum/maximum duration, bounds CPS, and pushes later packets past previous
  packet end time to avoid overlap.
- `WhisperKitRecognitionRuntime.transcribeSmallModelMediaProgressively` now
  propagates cancellation through `AsyncThrowingStream.onTermination` and checks
  cancellation per window.
- `ContentViewModel` now owns `WhisperRecognitionMenuState` and menu actions for
  model selection, download, delete, start, and stop.
- `SubtitleSegmentsPanelView` exposes `button.subtitle_track.whisper_menu` as a
  compact icon menu so subtitle row width is not squeezed.

## Proof

- Real connected-iPad progressive proof passed:
  `ios/Reports/WhisperProgressiveProof/20260627T182240Z-whisper-packaging-device-proof/whisper-progressive-proof.jsonl`
  - device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  - media: `/tmp/taption-heydealer-first180s.mp4`
  - status: `completed`
  - snapshot count: `7`
  - subtitle count: `61`
  - protected row count after simulated edit: `1`
  - first stable latency: `31.36400199995842`
  - recognition first stable latency: `25.6742715833243`
  - elapsed: `46.781123995780945`
- Focused tests passed:
  - `WhisperRecognitionSkeletonTests`
  - `ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions`
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4`
    first-three-minute media plan/audio extraction tests
  - `TaptionUITests/testWhisperMenuIsAvailableBesideSubtitleTrack`
  - `git diff --check`
- Structured evidence:
  `docs/validation_evidence/whisper_packaging_menu_proof.json`

## Review Disposition

- Jammini handoff:
  `docs/agent_communication/sentinel/handoffs/review_whisper_subtitle_side_menu_ui_20260627.md`
- Disposition: `modified adopt`.
- Adopted:
  - compact icon entry instead of widening subtitle rows
  - view-model state for selected model and active recognition phase
  - protected progressive row behavior while recognition continues
  - visible model/download/delete/start/stop menu entries
- Deferred:
  - download size confirmation dialog
  - stop dialog with keep/discard draft choice
  - custom model import

## Remaining Whisper Sequence

- Audio preprocessing remains next:
  conservative denoise and Clear Voice speech gain normalization for
  recognition-only temporary audio.
