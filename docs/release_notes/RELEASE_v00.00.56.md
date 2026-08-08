# Taption 00.00.56 (57)

- Release app version: `00.00.56`
- Document version: `00.00.56-ios`
- App build number: `57`
- TestFlight build number: `57`
- Engine contract: `01.08.00`

## Changes

- Split an oversized retained SwiftUI waveform page into contiguous backing
  tiles no wider than 8,192 physical pixels while keeping the complete page in
  one synchronously translated host.
- Laid those contiguous tiles out in a zero-spacing horizontal stack so the
  full 13,660pt page owns its real layout width; an offset-only shrink-wrapped
  stack can no longer center the tile group and shift waveform time mapping.
- Preserved the package-owned exact page/host placement and its `0pt`
  correction contract; tile boundaries do not change timeline coordinates,
  page reuse, raster resolution or waveform contrast.
- Kept the complete raster-safe tiling policy in `TaptionCoreEngine` under its
  `01.08.00` public contract.
- Corrected waveform visibility telemetry so a geometrically covered but
  unallocatable Canvas is no longer reported as ready.
- Added regression coverage for the measured 13,660pt build-55 iPad page at
  2x display scale, including no-gap and maximum-raster-width checks.

## Evidence status

- Build-55 physical screenshots showed waveform pixels at 0% zoom but a blank
  lane at 50% and 100%; its log recorded a 13,660pt page (27,320px at 2x),
  above the single-surface 8,192px ceiling.
- Build-56 physical evidence proved the first tile patch restored pixels at
  20% and 50% but left 100% mapped to the wrong tile: the offset-only stack was
  centered by 4,782pt inside the retained page. Build 56 is rejected.
- `TaptionCoreEngine` passed 87/87, and the focused build-56 simulator tests
  passed 21/21 for waveform windows plus 13/13 for the engine boundary.
- Build-57 version validation, focused tests, build/signing, connected-iPad
  install/readback and visible 0/20/50/100% normal/edit interaction proof
  remain separate pending gates.
