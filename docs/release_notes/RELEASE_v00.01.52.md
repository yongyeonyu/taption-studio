# Taption 00.01.52 (153)

- Release app version: `00.01.52`
- Document version: `00.01.52-ios`
- App build number: `153`
- Engine source contract: `TaptionCoreEngine 01.20.00`
- Frozen full-engine binary artifact: `01.18.00` (a separate tagged release is
  still required before binary consumers can adopt the new source contract)
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1 1.1.0`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Moves the reusable frame-window interval lookup into `TaptionCoreEngine` and
  keeps exact clip/transition filtering at the app boundary.
- Reuses revision-keyed clip strip, availability, transition and presentation
  caches so trackpad input does not rebuild document-sized NLE state.
- Virtualizes dense clip and subtitle nodes, and renders fit-to-view clip
  geometry as one retained compound path while keeping the active clip exact.
- Defers root clip-selection publication until scrub release while preserving
  per-input visible timeline movement.
- Lists every repository-owned Swift package, binary runtime and pinned linked
  library version in localized Help from one mechanically checked catalog.

## Evidence status

- The dependency catalog, localization, documentation, public package API and
  release-version contracts are mechanically validated before commit.
- Full package suites pass for `TaptionCoreEngine` (173),
  `TaptionCutAnalysisKit` (113), `TaptionSubtitlePolicy` (28),
  `TaptionThemeKit` (16) and `TaptionBottomMenuKit` (9).
- Focused simulator validation passed `170/170` with zero failures or skips.
  The combined 1,288-clip/1,288-subtitle 240 Hz proxy measured `0.0510 ms`
  p95 and `0.1169 ms` maximum while retaining one subtitle node; the 1,288-clip
  pinch proxy measured `0.0038 ms` p95 with one compound-path rebuild. The
  focused xcresult is recorded with request `PK9R4M2Q7L`.
- The signed Release candidate `54e19f20cc510b9fb5be6fb3ee47723c762c2584`
  was installed and launched on the connected iPad; device bundle readback
  confirmed `00.01.52 (153)` and generated provenance confirmed the full SHA.
- Direct physical trackpad smoothness remains a separate observation from the
  deterministic 240 Hz proxy and install/readback evidence.
