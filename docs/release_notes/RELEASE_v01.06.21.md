# Taption 01.06.21 (653)

- Release app version: `01.06.21`
- Document version: `01.06.21-ios`
- App build number: `653`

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
- A visible Metal waveform remains on screen until its replacement revision is
  fully prepared and rendered; zoom settle no longer blanks or falls back to a
  stale legacy waveform.
- Ruler, waveform, clip and subtitle retained pages now cross zoom release only
  after frame, width and total-frame identity match, then swap in one atomic
  Core Animation transaction.

## Build 653 candidate from build 652 physical-log follow-up

- Subtitle/clip vector highlighting uses one half-open project-frame owner, so
  a drag boundary cannot retain the previous highlight beside the live one.
- Clip fill and trim-arrow visuals follow the shared project frame before
  release while their fixed touch targets remain in the interaction overlay.
- Timeline drag release no longer treats a temporarily remounting text row as
  an edit-exit command.
- Playback stop force-publishes its final committed frame to every retained
  leaf surface, preventing video/clip/subtitle state from ending on different
  frames.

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
- That session did not contain a playing sample. Build 653 physical touch,
  playback, visual and newest-current-session log evidence remain separate
  owner gates after physical-device installation.
