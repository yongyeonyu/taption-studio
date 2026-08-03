# Taption 00.00.22 (23)

- Release app version: `00.00.22`
- Document version: `00.00.22-ios`
- App build number: `23`

This candidate keeps source FPS, frame boundaries, subtitle timing, project
data and export output unchanged. It updates the editor theme families and
stabilizes the retained subtitle geometry used across normal/editing mode
transitions.

## Fixed

- Reworked the persisted accent-theme slots into complete Red Bull, Mercedes,
  Aston Martin, Ferrari, Audi, McLaren, Williams, Alpine, Haas, Cadillac,
  Paper Prism and Copper Ember surface and semantic color families.
- Applied each theme's semantic colors to subtitle boundary arrows, diamonds,
  merge previews, movement and error states.
- Removed the edit-entry zoom rewrite that materialized the outgoing and
  incoming subtitle surfaces at different content widths.
- Preserved the normal timeline's logical content width in both directions of
  the normal/editing transition.
- Seeded a replacement retained subtitle host with its incoming geometry before
  attaching it to the render clock, preventing replay of the outgoing host's
  stale width.
- Kept an active editing session available at its current presentation scale
  without weakening the normal-mode detail gate.

## Evidence status

- Static version, diff and release metadata validation: required for this
  candidate.
- Focused theme, boundary-handle, edit-entry, timeline-zoom and retained-surface
  tests with a fresh xcresult: required for this candidate.
- Serialized signed iOS build: required for this candidate.
- Connected iPad install and bundle version/build readback: required for this
  candidate.
- Direct physical observation of every theme and repeated normal/editing mode
  transitions: unproved until performed by the owner on representative media.
