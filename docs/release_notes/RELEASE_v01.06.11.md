# Taption 01.06.11 (643)

- Release app version: `01.06.11`
- Document version: `01.06.11-ios`
- App build number: `643`

## Fixed continuous live synchronization across rapid pinch gestures

- The physical-iPad recording and build 642 input log exposed a dropped-start
  race: a new two-finger gesture could begin while the preceding release was
  still materializing its SwiftUI page, so that entire gesture updated only
  when the fingers lifted.
- A new pinch now synchronously inherits the still-visible GPU scale and exact
  project frame instead of being rejected. A late materialization from the
  preceding gesture cannot overwrite the active presentation.
- Ruler, waveform and clip pages, vector subtitle blocks, fixed-size subtitle
  text/arrows, selection chrome, clip delete controls and the global mini-map
  viewport are updated from one coordinator callback on every pinch input.
- During playback, the same callback fans the current AVPlayer project frame to
  every retained and vector surface while the fixed-center playhead remains
  stationary.
- Subtitle vector layers are allocated and configured while idle, indexed by
  segment ID and reused. Pinch callbacks change geometry only; they do not
  create text, arrow or segment UI.
- The final committed frame remains exact through materialization, and
  `timeline_pinch_commit_handoff` plus expanded
  `timeline_pinch_gpu_transform_budget` fields make consecutive-gesture and
  playback synchronization directly visible in the physical-device log.
- Drag diagnostics now count only release callbacks as model commits instead
  of misclassifying every visual callback.

## Validation

- Focused retained-render, zoom, vector subtitle and global viewport tests
  passed `79/79`.
- Focused timeline input/diagnostic tests passed `65/65`.
- Generic iOS build, connected-iPad install/readback and observed physical
  behavior are reported as separate evidence.
