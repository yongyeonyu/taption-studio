# Taption 01.03.97 (429)

- Release app version: `01.03.97`
- Document version: `01.03.97-ios`
- App build number: `429`
- Bundle identifier: `com.taption.app`

## Scope

- PR20 rev429. Behavior-first restoration of the broken current-iPad timeline
  motion introduced while isolating the retained-playhead render path (observed
  on installed `01.03.96 (428)`): dragging no longer updated the video/editor
  screen in real time and the playback playhead stayed stopped. This build
  restores visible motion before any performance claim, keeps the rev428
  persistent async overview selection deferral, and lands the render-data
  scaffolding for the bounded three-viewport overscan.

- Root cause — the render route keyed the interpolating-playback truth on
  `followsPlaybackCentered` (a centered-follow viewport *mode*) instead of the
  actual player `isPlaying` and actual scrub-preview state, and rev428 removed
  the only proven visual invalidation (the legacy render-clock sync / `@State`
  commit) on the assumption the retained CALayer leaf was already moving the
  playhead. On the waveform panel the SwiftUI marker is disabled and the retained
  branch drew no SwiftUI line, so a non-moving retained layer left no visible
  playhead at all.

## Changes

- `TimelineScrubPlayheadRoutePolicy` now takes explicit `isActuallyPlaying` +
  `isScrubbing` inputs and derives interpolating playback from them, never from
  centered-follow. It also gates the retained-leaf-only optimization behind
  `TimelineRenderSpinePolicy.retainedPlayheadPresentationProven` (default OFF):
  until the retained CALayer's presentation position is executable-proofed moving
  on device, the scrub/paused route commits to `localPlayheadFrame` and the legacy
  interpolating clock keeps syncing — the proven visual invalidation stays live.
- `TimelineViewportCanvas` threads the actual `isActuallyPlaying` from the model
  (`WaveformPanelView`, `SubtitleFrameTrackView`), derives the playback clock from
  it in every mode, and only lets the retained CALayer own the visible playhead
  (SwiftUI line off) once the presentation is proven. Result: the drag updates the
  timeline immediately and the playhead advances during playback in centered,
  non-centered overview, fit-to-view, editable and read-only modes.
- Adds `TimelineViewportOverscanWindow` — a bounded three-viewport render-data
  plan (left one viewport + current + right one viewport) with far-side-only
  refill after a bounded margin threshold. Pure value type; wiring it into the
  waveform / clip / subtitle render caches remains an open device-perf gate.
- Extends the D3 retained-playhead device harness with fail-closed visible-movement
  proof fields: projected retained leaf X advances over scrub ticks, no blank/
  undefined tick, release lands the exact frame, and playback advances monotonically
  in centered (content offset) and non-centered (leaf X) modes. A scale cannot pass
  if movement proof fails. Selection `0/0`, suppression `>0` and single-root-publish
  contracts are preserved.

## Verification

- Focused simulator tests and generic iOS build only; see the handoff packet for
  xcresult counts and logs.
- Physical gates remain OPEN: real-finger touch-to-photon visible motion on the
  installed build, the retained-CALayer executable presentation proof, and the
  on-device body/latency performance for the overscan render wiring. No device
  install, TestFlight, or physical PASS claim in this build.
