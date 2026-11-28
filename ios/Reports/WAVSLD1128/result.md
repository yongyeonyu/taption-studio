# WAVSLD1128: volume slider rebinding and the multi-track waveform

Manager job (REVFIX1128), 2026-11-28, branch `wired/slider-waveform` from
`d933748ed`. **앱 테스트 미실행**: the manager stopped app builds in
worktrees (disk space) and runs the tests after merging.

## Cause

- REVIEW1128 #24. `VolumeSliderTrackRepresentable` set the callbacks and track
  metrics only in `makeUIView`. Both inputs they capture change while the
  slider stays mounted: `preservesKeyboardOnTouch` is
  `isEditingOrRetainingKeyboard(...)`
  (`EditorCanvasView+PrimaryPanelWidgets.swift:175`), and `player` is replaced
  on media load.
- REVIEW1128 #4, waveform half. `AudioWaveformExtractor` and
  `AudioWaveformSpeechExtractor` decoded `tracks.first`. The multisource
  reload hands the player's `AVComposition` to these loaders
  (`prefersPlayerAssetWaveformReload`), and a transition puts every other
  clip on the second lane track.

## Solution

- `bind(_:)` sets metrics and callbacks from `makeUIView` and every
  `updateUIView`.
- `AudioWaveformExtractor.audioReaderOutput(asset:tracks:outputSettings:)`
  returns `AVAssetReaderAudioMixOutput` for an `AVComposition` with more than
  one audio track, else the first track's output as before. All three decode
  paths use it. The frame mapper still takes the first track; `normalizing`
  does not read its source range.

## Evidence

- `swiftc -parse` passes on the four changed files (syntax only, no type
  check).
- macOS CoreAudio check with the same PCM settings on a two-lane 1 s + 1 s
  composition: first-track output peaks A 9830, B 0; mix output A 9830,
  B 9830, both at the source's 16 kHz mono.

## Tests to run after merge (not run)

Selectors:

- `TaptionTests/MultiTrackSpeechAudioTests/waveformKeepsTheSecondLaneOfATransitionComposition()`
- `TaptionTests/MultiTrackSpeechAudioTests/combinedWaveformKeepsTheSecondLaneOfATransitionComposition()`
- `TaptionTests/VolumeSliderRepresentableRebindTests/updateRebindsCallbacksAndMetricsOnTheMountedTrackView()`
- Regression: the `MultiTrackSpeechAudioTests` suite,
  `EditorInputCallbackVisibilityContractTests/volumeRepresentablePublishesUIKitCallbacksSynchronously()`
  (pins this file's source) and the `VolumeSliderInputExclusivityTests` suite.

Negative checks (switch off, expect failure, restore):

- Both waveform tests: in `AudioWaveformExtractor.audioReaderOutput`, change
  `if asset is AVComposition, tracks.count > 1 {` to
  `if asset is AVComposition, tracks.count > 99 {`.
- Slider test: delete `bind(uiView)` in
  `VolumeSliderTrackRepresentable.updateUIView`.

## Unproved and follow-ups

- App compile, the tests above and any device behavior.
- Not changed: `VerticalVolumeSlider.installWindowOverlay`
  (`VideoPlayerPanelVolume.swift`) binds the window-overlay callbacks only on
  appear and on a frame change, so that path can keep the same stale `player`
  and flag. Which recognizer receives a real drag was not checked.
- Not checked: a multisource waveform cached before this fix may stay flat on
  the second lane until its cache key changes.
- The parallel decode path (20 s or longer) shares the same helper but has no
  two-lane test of its own.
