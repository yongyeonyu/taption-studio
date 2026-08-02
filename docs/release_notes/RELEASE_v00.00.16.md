# Taption 00.00.16 (17)

- Release app version: `00.00.16`
- Document version: `00.00.16-ios`
- App build number: `17`

This candidate fixes real-time waveform presentation during a two-finger
timeline pinch without changing source FPS, frame boundaries, subtitle timing,
project data or export output.

## Fixed

- A deferred `CAMetalLayer` drawable now replays the latest transient pinch
  presentation packet instead of the last committed zoom packet. The waveform
  therefore keeps its current pinch geometry while the fingers remain down,
  even when drawable acquisition is delayed or input samples are coalesced.
- Pinch callbacks continue to keep `zoomState`, document, undo and save state
  stable until the gesture completes; only the retained waveform presentation
  is updated for each input sample.
- Added a focused regression guard for deferred drawable acquisition selecting
  the newest retained pinch geometry.

## Evidence status

- Static diff validation and release-version contract: pending for this
  candidate.
- Focused simulator tests: skipped by owner direction; no simulator is used
  for this install.
- Serialized signed generic iOS build: pending for this candidate.
- Connected-iPad install, launch and bundle readback: pending for
  `com.taption.app`, `00.00.16 (17)` on iPad Pro 12.9-inch (6th generation).
- Physical-device pinch observation: unproved until the owner performs a
  representative two-finger pinch while keeping both fingers on screen;
  build, installation, launch and bundle readback do not prove visible
  waveform motion.
