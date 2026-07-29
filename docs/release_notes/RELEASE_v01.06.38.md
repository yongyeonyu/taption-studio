# Taption 01.06.38 (670)

- Release app version: `01.06.38`
- Document version: `01.06.38-ios`
- App build number: `670`

669 plus the shuttle work the owner asked for while testing 668.

## Shuttle

- The knob shows the mode: circle at rest, wide ellipse while shuttling,
  square in precise scrub. One policy decides, one writer per flag.
- Top speed is 10x through a 2/5/10 ladder; the top sits at the same
  finger distance it did at 8x.
- Sound comes from a dedicated audio player, since the editor player is
  frame-seeked every tick. Reverse is silent — AVFoundation renders no
  audio at negative rate — and the audible cutoff is one constant,
  currently 2x, raised in a line.
- Precise scrub is half speed, and it turns out never to have honored
  the direction-inversion setting at all; it now runs through the same
  inversion function as panning.

## Not verified

Audio quality and haptics are simulator-blind; on-device rows are queued
in the handoff. Status-log centering, overlay editing, and the style
footer relabel are still in flight and not in this build.
