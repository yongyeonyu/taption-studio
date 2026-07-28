# Taption 01.06.17 (649)

- Release app version: `01.06.17`
- Document version: `01.06.17-ios`
- App build number: `649`

## Apple SpeechTranscriber Auto Caption model

- Auto Caption exposes Apple SpeechTranscriber as a system-managed recognition
  model. It is selectable only when the device runs iOS/iPadOS 26 or later and
  the framework reports SpeechTranscriber availability.
- The runtime resolves the selected project language to an Apple-supported
  locale, installs and reserves the required on-device Speech asset, transcribes
  time-indexed results and publishes them through the existing subtitle
  timeline pipeline.
- Apple SpeechTranscriber never appears as a downloadable or deletable Whisper
  artifact. Older OS versions keep the row visible but disabled with an iOS 26
  requirement.

## Subtitle editor drag parity

- The retained normal-mode subtitle transcript now invalidates cached row
  presentations when warning, unsaved-edit, marker, speaker or palette state
  changes, so dragging and stopped playback expose the same current UI.
- Retained rows use the shipping editor's subtitle source label, warning
  visibility, silence-row background alpha and `Row`/`Cap` controls while
  keeping the GPU-backed drag surface.

## Validation

- Focused capability, model-menu, timestamp mapping and final-packet tests
  cover the iOS 26 gate and existing subtitle publish seam.
- Focused subtitle-editor tests cover retained-row cache invalidation for
  warning, edit, marker, speaker and palette changes.
- Localization generation, version validation, generic iOS build, physical
  installation/readback and observed runtime behavior remain separate proof
  surfaces.
