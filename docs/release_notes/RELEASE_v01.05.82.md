# Taption 01.05.82 (614)

- Release app version: `01.05.82`
- Document version: `01.05.82-ios`
- App build number: `614`

## First-frame timeline presentation optimization

- Moves retained ruler, waveform, clip and subtitle content through its backing
  `CALayer` while a timeline gesture is live, avoiding per-presentation UIKit
  geometry propagation. The settled state returns to the normal `UIView`
  transform so hit testing and coordinate conversion keep matching the visible
  timeline.
- Skips a redundant `AVPlayer.pause()` at scrub entry when the player is
  already paused, while preserving the existing pause behavior for playback
  and waiting states.
- Aligns the physical interaction gate with the documented 120 Hz contract:
  p95 presentation latency must fit one display interval, every individual
  sample must remain below the explicit stall budget, and display-interval
  drops remain reported as a separate diagnostic.
