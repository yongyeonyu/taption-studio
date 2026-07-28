# Taption 01.06.20 (652)

- Release app version: `01.06.20`
- Document version: `01.06.20-ios`
- App build number: `652`

## Timeline editing hot path

- Software-keyboard timeline navigation no longer republishes an unchanged
  keyboard-retention value on every input frame.
- An already synchronized subtitle editing target no longer rewrites the same
  edit-session state. It continues to receive the exact live project frame,
  selection and highlight before touch release.
- Repeated same-target diagnostics use the compact 10 Hz proof stream instead
  of rebuilding and force-flushing the complete editor/focus schema per input.
- State transitions, final-frame handoff and failure diagnostics retain their
  complete records.

## Waveform ownership

- Completed-cache preview presentation now has a dedicated owner while partial
  waveform progress admission remains unchanged.

## Physical iPad validation bundle

- In one representative-project session, verify `I` alignment, drag in normal
  and software/external-keyboard edit modes, playback across subtitle and clip
  boundaries, paused and playing pinch from all timeline surfaces, first/last
  trim arrows, first/middle/last subtitle-editor focus, 0/50/100% round trips
  and actual `AVPlayerLayer` pixels.
- Require every synchronized surface to change before release. Report the
  4.167 ms work budget, 8.333 ms visible presentation gate, display stalls and
  decoder/materialization settle separately.

## Evidence status

- The preceding build 651 physical log measured 23/23 `I` actions inside the
  4.167 ms work budget and 22/22 paused pinch reports with equal retained
  surface frames and scales.
- That session did not contain a playing sample. Build 652 physical touch,
  playback, visual and newest-current-session log evidence remain separate
  owner gates after TestFlight delivery.
