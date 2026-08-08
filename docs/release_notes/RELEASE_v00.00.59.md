# Taption 00.00.59 (60)

- Release app version: `00.00.59`
- Document version: `00.00.59-ios`
- App build number: `60`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`

## Changes

- Integrated the verified waveform-stabilization branch without rewriting its
  commit history.
- Split oversized retained SwiftUI waveform pages into contiguous backing
  tiles no wider than 8,192 physical pixels while keeping the complete page in
  one synchronously translated host.
- Preserved exact page and host placement with the `0pt` correction contract;
  tiling does not change coordinates, raster resolution or waveform contrast.
- Sealed the proven raster-tiling and retained-page placement policies inside
  `TaptionWaveformRuntime.xcframework`, protected by source and binary hashes.
- Preserved the newer main-branch Canvas aspect, fit-method, resolution and
  subtitle-video export work in the merged candidate.

## Evidence status

- Commit `45c94393d` in app `00.00.58 (59)` was physically checked by the
  owner and its waveform behavior passed. That result applies only to that
  exact source candidate.
- The merge commit and app `00.00.59 (60)` require their own install, readback
  and physical interaction check; this note does not claim those gates passed.
- Source and binary hash checks, package tests, focused simulator tests,
  documentation validation and version validation are recorded separately for
  this merged candidate.
