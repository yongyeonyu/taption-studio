# RELEASE v01.02.32

Release app version: `01.02.32`
Document version: `01.02.32-ios`
App build number: `264`

## Changes

- Bounds subtitle-editor rows and edit-range timeline segments to the visible
  viewport, with stable-ID recycling, movement-time visible-only loading and
  direction-biased one-screen prewarming after settle.
- Keeps overview zoom read-only, pre-materializes the next playback subtitle,
  memoizes row layout inputs, and uses predicted touches only for transient
  preview while actual touch positions remain commit authority.
- Stores subtitle undo operations as changed-range splices, defers display
  renumbering to save/export order, and makes cut/VAD workers yield during
  drag, scrub and editor-list scrolling.
- Adds a same-binary device A/B switch for the 30-minute / 1,000-subtitle
  performance lane. The shipping default remains viewport windowing enabled.

## Validation

- Focused viewport, render-window, undo-diff, predicted-touch, resource
  governor, VAD/cut and timeline viewport tests PASS.
- Generic iOS build PASS.
- Same-device flag-off/flag-on measurements and final Release build status are
  pending in this validation batch; this note does not claim TestFlight upload
  or public App Store readiness.
