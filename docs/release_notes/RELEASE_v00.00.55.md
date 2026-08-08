# Taption 00.00.55 (56)

- Release app version: `00.00.55`
- Document version: `00.00.55-ios`
- App build number: `56`
- TestFlight build number: `56`
- Engine contract: `01.08.00`

## Changes

- Split an oversized retained SwiftUI waveform page into contiguous backing
  tiles no wider than 8,192 physical pixels while keeping the complete page in
  one synchronously translated host.
- Preserved the package-owned exact page/host placement and its `0pt`
  correction contract; tile boundaries do not change timeline coordinates,
  page reuse, raster resolution or waveform contrast.
- Added the complete raster-safe tiling policy to `TaptionCoreEngine` and
  advanced its public contract to `01.08.00`.
- Corrected waveform visibility telemetry so a geometrically covered but
  unallocatable Canvas is no longer reported as ready.
- Added regression coverage for the measured 13,660pt build-55 iPad page at
  2x display scale, including no-gap and maximum-raster-width checks.

## Evidence status

- Build-55 physical screenshots show waveform pixels at 0% zoom but a blank
  lane at 50% and 100%; its current app-container log records a 13,660pt page
  (27,320px at 2x), above the 8,192px raster ceiling.
- `TaptionCoreEngine` passed 87/87, including its public client contract and
  measured retained-page tiling tests.
- Focused simulator tests passed 21/21 for waveform render-window behavior and
  13/13 for the app-to-package engine boundary.
- Build-56 version validation, build/signing, connected-iPad install/readback,
  and visible 0/20/50/100% normal/edit interaction proof remain separate
  pending gates.
