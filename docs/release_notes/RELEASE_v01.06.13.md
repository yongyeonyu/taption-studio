# Taption 01.06.13 (645)

- Release app version: `01.06.13`
- Document version: `01.06.13-ios`
- App build number: `645`

## Unified live GPU timeline surfaces

- Two-finger zoom now keeps ruler/waveform base artwork and clip artwork in
  separate retained pages. During the gesture, clip blocks are reprojected as
  retained GPU vector nodes from exact project frames instead of stretching a
  clip bitmap.
- Clip filenames, subtitle text, trim arrows, cut-delete marks, strokes and
  touch chrome keep fixed screen-space sizes while only time-domain segment
  bounds change.
- Every retained page, subtitle/clip vector node, cut-delete overlay and
  mini-map overlay updates inside one disabled-actions Core Animation
  transaction for each input callback.
- Playback remains the frame authority during a held pinch. A gesture callback
  carrying an older model frame cannot rewind surfaces that the AVPlayer
  timebase has already advanced.
- Clip trim destination previews render in the direct foreground and no longer
  disappear behind retained-page materialization. Subtitle and clip trim
  previews remain part of the full-surface real-time synchronization contract.

## Stable editor and feedback UI

- The main transport `I` timing-alignment control dispatches exactly once on
  touch-down rather than waiting for touch release. Its 648-row boundary index
  is prewarmed with the project and reused for the exact playhead-frame update;
  diagnostics run only after the model action.
- Normal and edit-mode timeline navigation keep the selected subtitle-editor
  row on one fixed vertical center through intermediate and final handoffs.
- Silence rows retain their normal background during drag unless they are
  explicitly highlighted.
- Bottom-center status feedback uses three fixed rows with the newest message
  on the visual center row, duplicate suppression and three-second expiry.

## Validation

- Focused GPU/vector, playback synchronization, zoom, clip, subtitle-editor,
  transport timing and bottom-menu tests pass before release. The timing
  alignment slice includes a 648-subtitle 4.167 ms action-budget gate.
- Version validation, generic iOS build, connected-iPad install/readback and
  observed physical behavior are reported as separate evidence.
