# Taption 00.00.10 (11)

- Release app version: `00.00.10`
- Document version: `00.00.10-ios`
- App build number: `11`

This candidate ships the first stable local-engine package boundary while
preserving source FPS, frame boundaries, subtitle timing, project data, and
export output.

## Fixed

- `TaptionCoreEngine` now owns the UI-free waveform peak reduction,
  normalization, display downsampling, and persistence-cap calculations. The
  app keeps source-compatible bridge types while extraction, cache, logging,
  and presentation ownership stay unchanged.
- Trackpad vertical precise-scrub detents again drive the live rate from
  `0.25` through `0.5` and `0.7` to `1.0`; the rate guide and knob match the
  active gesture instead of remaining fixed at full speed.

## Evidence status

- Release-version contract validation: pending candidate run.
- `TaptionCoreEngine` package tests: pending candidate run.
- Serialized connected-device build: pending candidate run.
- Connected-iPad install and bundle readback: pending.
- Physical-device precise-scrub observation: pending owner run with the
  representative subtitle project.
