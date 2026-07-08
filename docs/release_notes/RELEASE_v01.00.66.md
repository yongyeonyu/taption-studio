# RELEASE v01.00.66

Release date: 2026-07-08
Phase: IOS_EDITOR_RELEASE_V01_00_66
Base branch: `main`
Immediately previous release: `v01.00.65`
Release app version: `01.00.66`
Document version: `01.00.66-ios`
App build number: `123`

## Summary

v01.00.66 wires the ruler cut-boundary editing path behind a dark flag and
adds the first hot-path playback instrumentation slice for the LumaFusion-style
performance overhaul. The release keeps the ruler editing UI display-only by
default while allowing device proof with the editing flag enabled.

## Changes

### Timeline / manual-VAD editing
- Adds the `AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING` dark flag for ruler
  cut-boundary editing.
- Forwards cut-boundary store state and edit callbacks through the timeline
  waveform/ruler surfaces without changing the default display-only path.
- Adds ContentViewModel cut-boundary edit actions for drag commit, manual add,
  and delete with exact-boundary overwrite/delete protection.
- Extends the manual-VAD analyzer with ruler editing event requirements:
  committed drag, manual add, manual delete, and no-overwrite proof.

### Performance groundwork
- Adds reactive-body/per-tick playback instrumentation events for body evals,
  cache builds, playback ticks, and main-hop allocation state.
- Routes AVPlayer periodic time updates through a single-slot mailbox consumed
  by a CADisplayLink, removing the per-tick `Task { @MainActor }` allocation
  from the media preview path.
- Keeps KPD's pure performance seams on main as the next implementation base:
  interval index, single-slot mailbox, and render chunk planner.

## Validation

- Focused Python analyzer tests passed for manual-VAD cut-boundary logs and
  reactive-body re-eval cost.
- Focused Swift tests passed for ruler cut-boundary handle policy,
  VideoPlaybackUXController, and ContentViewModel ruler cut-boundary editing.
- Generic iOS build and connected-iPad install/launch are required before this
  release is treated as a fresh device checkpoint.
