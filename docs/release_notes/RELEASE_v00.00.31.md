# Taption 00.00.31 (32)

- Release app version: `00.00.31`
- Document version: `00.00.31-ios`
- App build number: `32`

This candidate stops indirect scrolls over the video from reaching the
subtitle editor, auto-creates a project on editor-to-Home exit, and lands
phase two of the iPhone portrait restructure. Source FPS, frame boundaries,
subtitle timing, project data and export output remain unchanged.

## Fixed

- Trackpad two-finger scrolls and mouse-wheel scrolls arrive as touchless
  scroll events that bypassed every touch-based ownership gate, so a scroll
  beginning over the video still scrolled the subtitle editor. The video
  stage now registers for scroll-event contention and owns scrolls that
  begin on it; scrolls beginning over the editor keep scrolling it.

## Changed

- Leaving the editor for Home with a loaded media session and no saved
  project now auto-creates the project through the canonical save path
  (owner decision), named from the media file; existing projects re-save in
  place, a failed save still blocks the exit, and the autosave flow is
  untouched.
- iPhone portrait phase two: the transport folds into one floating pill
  above the timeline, zoom controls and readouts render inline under the
  timeline, and volume becomes a video-corner toggle presenting the
  existing slider; iPad placement math is untouched.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- Combined battery 291/291 plus track batteries (video-scroll 31/31,
  home-exit 46/46, phone phase two 345/345) with fresh xcresults: required
  for this candidate.
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation remains unproved: two-finger and wheel scrolls over
  video vs editor, home-exit auto-created project appearing on Home,
  iPhone pill/zoom strip/volume toggle on an actual iPhone, and the
  build-31 items (waveform during drag, replacement line color,
  first-entry highlight) still awaiting the owner's pass.
