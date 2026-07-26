# Taption 01.05.63 (595)

- Release app version: `01.05.63`
- Document version: `01.05.63-ios`
- App build number: `595`

## Unconditional fixed-center timeline

- Makes the complete playhead handle and tail use one fixed viewport-center X
  for playback, seek, scrub, pan and drag at every zoom level. Timeline ruler,
  waveform, clips and subtitles translate together underneath it from the same
  retained project frame.
- Removes the hidden environment switch, page-jump follow route, non-centered
  layout branches and tests or benchmarks that could restore a moving
  playhead.
- Extends the device benchmark to fail when the playhead X detaches from center
  or timeline content does not translate monotonically during playback.
- Retains the 594 sudden-slowdown fixes: stable zoom persistence, O(1)
  frame-to-X transforms, compact diagnostics and corrected memory-pressure
  budgeting.
